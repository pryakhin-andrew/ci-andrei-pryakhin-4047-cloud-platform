#!/bin/bash
set -euo pipefail
source /opt/platform/common.sh
base_setup

PGVER=18
DB_ROLE=$(imds tags/instance/DbRole)
VOLUME_ID=$(imds tags/instance/DataVolumeId)
DATA_DIR=/var/lib/postgresql/$PGVER/main
CONF_DIR=/etc/postgresql/$PGVER/main
SERVICE=postgresql@$PGVER-main

log "installing PostgreSQL $PGVER as $DB_ROLE"
apt-get install -yq postgresql-common ssl-cert
sed -i 's/^#\?\s*create_main_cluster.*/create_main_cluster = false/' /etc/postgresql-common/createcluster.conf
/usr/share/postgresql-common/pgdg/apt.postgresql.org.sh -y

mount_data_volume "$VOLUME_ID" /var/lib/postgresql
chown postgres:postgres /var/lib/postgresql
apt-get install -yq "postgresql-$PGVER"

[ -d "$CONF_DIR" ] || pg_createcluster "$PGVER" main

cat > "$CONF_DIR/conf.d/platform.conf" <<CONF
listen_addresses = '*'
ssl = on
ssl_cert_file = '/etc/ssl/certs/ssl-cert-snakeoil.pem'
ssl_key_file = '/etc/ssl/private/ssl-cert-snakeoil.key'
password_encryption = 'scram-sha-256'
shared_preload_libraries = 'passwordcheck'
passwordcheck.min_password_length = ${PASSWORD_MIN_LENGTH}
wal_level = replica
max_wal_senders = 5
wal_keep_size = '512MB'
hot_standby = on
log_connections = on
log_disconnections = on
log_min_duration_statement = 500
log_line_prefix = '%m [%p] %q%u@%d '
CONF

{
  echo "local   all          all                          peer"
  for cidr in $APP_CIDRS; do
    echo "hostssl campus       admin,app_rw,app_ro $cidr    scram-sha-256"
  done
  for cidr in $DB_CIDRS; do
    echo "hostssl replication  replicator          $cidr    scram-sha-256"
  done
} > "$CONF_DIR/pg_hba.conf"
chown postgres:postgres "$CONF_DIR/conf.d/platform.conf" "$CONF_DIR/pg_hba.conf"
chmod 0640 "$CONF_DIR/pg_hba.conf"

if [ "$DB_ROLE" = primary ]; then
  systemctl enable "$SERVICE"
  systemctl restart "$SERVICE"
  if [ ! -f /var/lib/postgresql/.roles-initialized ]; then
    log "creating roles, database and schema"
    ADMIN_PW=$(ssm_secret db/admin) APP_RW_PW=$(ssm_secret db/app_rw) \
      APP_RO_PW=$(ssm_secret db/app_ro) REPLICATOR_PW=$(ssm_secret db/replicator) \
      runuser -u postgres -- psql -q -f /opt/platform/postgres_roles.sql
    touch /var/lib/postgresql/.roles-initialized
  fi
else
  if [ ! -f "$DATA_DIR/standby.signal" ]; then
    log "cloning the primary $PG_PRIMARY_IP with pg_basebackup"
    systemctl stop "$SERVICE" || true
    install -m 0600 -o postgres -g postgres /dev/null /var/lib/postgresql/.pgpass
    echo "$PG_PRIMARY_IP:5432:replication:replicator:$(ssm_secret db/replicator)" > /var/lib/postgresql/.pgpass
    until runuser -u postgres -- pg_isready -q -h "$PG_PRIMARY_IP"; do sleep 10; done
    rm -rf "$DATA_DIR"
    until runuser -u postgres -- pg_basebackup -h "$PG_PRIMARY_IP" -U replicator -D "$DATA_DIR" -R -X stream; do
      rm -rf "$DATA_DIR"
      sleep 15
    done
  fi
  systemctl enable --now "$SERVICE"
fi

log "installing backup and metrics timers"
for unit in pg-backup pg-metrics; do
  cat > "/etc/systemd/system/$unit.service" <<UNIT
[Unit]
Description=$unit for the campus database
After=$SERVICE.service

[Service]
Type=oneshot
User=postgres
EnvironmentFile=/etc/platform.env
Environment=PATH=/usr/local/bin:/usr/bin:/bin:/snap/bin
ExecStart=/opt/platform/$unit.sh
UNIT
done

cat > /etc/systemd/system/pg-backup.timer <<UNIT
[Unit]
Description=Logical backup every RPO interval ($BACKUP_CALENDAR)

[Timer]
OnCalendar=$BACKUP_CALENDAR
Persistent=true

[Install]
WantedBy=timers.target
UNIT

cat > /etc/systemd/system/pg-metrics.timer <<'UNIT'
[Unit]
Description=Publish PostgreSQL metrics to CloudWatch every minute

[Timer]
OnBootSec=60
OnUnitActiveSec=60

[Install]
WantedBy=timers.target
UNIT

systemctl daemon-reload
systemctl enable --now pg-backup.timer pg-metrics.timer

install_cloudwatch_agent
log "PostgreSQL $DB_ROLE is ready"
