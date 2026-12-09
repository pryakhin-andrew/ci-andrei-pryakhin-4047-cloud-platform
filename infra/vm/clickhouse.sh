#!/bin/bash
set -euo pipefail
source /opt/platform/common.sh
base_setup

log "installing ClickHouse LTS"
apt-get install -yq apt-transport-https ca-certificates gnupg
curl -fsSL https://packages.clickhouse.com/rpm/lts/repodata/repomd.xml.key | gpg --dearmor --yes -o /usr/share/keyrings/clickhouse-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/clickhouse-keyring.gpg arch=$ARCH] https://packages.clickhouse.com/deb lts main" \
  > /etc/apt/sources.list.d/clickhouse.list
apt-get update -q
apt-get install -yq clickhouse-server clickhouse-client

cat > /etc/clickhouse-server/config.d/platform.xml <<'CONF'
<clickhouse>
    <listen_host>0.0.0.0</listen_host>
    <max_server_memory_usage_to_ram_ratio>0.7</max_server_memory_usage_to_ram_ratio>
    <mark_cache_size>268435456</mark_cache_size>
</clickhouse>
CONF

password_hash=$(printf '%s' "$(ssm_secret db/clickhouse)" | sha256sum | cut -d' ' -f1)
networks=$(for cidr in $APP_CIDRS; do printf '<ip>%s</ip>' "$cidr"; done)
cat > /etc/clickhouse-server/users.d/platform.xml <<CONF
<clickhouse>
    <users>
        <default>
            <networks replace="replace"><ip>::1</ip><ip>127.0.0.1</ip></networks>
        </default>
        <analytics>
            <password_sha256_hex>$password_hash</password_sha256_hex>
            <networks>$networks</networks>
            <profile>default</profile>
            <quota>default</quota>
            <grants>
                <query>GRANT CREATE TABLE, INSERT, SELECT ON campus.*</query>
            </grants>
        </analytics>
    </users>
</clickhouse>
CONF
chown clickhouse:clickhouse /etc/clickhouse-server/config.d/platform.xml /etc/clickhouse-server/users.d/platform.xml
chmod 0640 /etc/clickhouse-server/users.d/platform.xml

systemctl enable clickhouse-server
systemctl restart clickhouse-server
until clickhouse-client -q "SELECT 1" >/dev/null 2>&1; do sleep 3; done
clickhouse-client -q "CREATE DATABASE IF NOT EXISTS campus"

install_cloudwatch_agent clickhouse
log "ClickHouse is ready"
