#!/bin/bash
set -euo pipefail
set -a
source /etc/platform.env
set +a
export PATH="$PATH:/snap/bin" AWS_DEFAULT_REGION="$REGION" DEBIAN_FRONTEND=noninteractive

log() { echo "[$(date -u +%FT%TZ)] $*"; }

imds() {
  local token
  token=$(curl -sfX PUT http://169.254.169.254/latest/api/token -H 'X-aws-ec2-metadata-token-ttl-seconds: 60')
  curl -sf -H "X-aws-ec2-metadata-token: $token" "http://169.254.169.254/latest/meta-data/$1"
}

ssm_secret() {
  aws ssm get-parameter --name "$SSM_PREFIX/$1" --with-decryption --query Parameter.Value --output text
}

base_setup() {
  log "base setup: no SSH listener, packages and automatic security updates"
  systemctl disable --now ssh.socket ssh.service 2>/dev/null || true
  echo 'DPkg::Lock::Timeout "600";' > /etc/apt/apt.conf.d/90lock-timeout
  apt-get update -q
  apt-get install -yq curl jq gettext-base unattended-upgrades
  cat > /etc/apt/apt.conf.d/20auto-upgrades <<'CONF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
CONF
}

install_cloudwatch_agent() {
  log "installing the CloudWatch agent with config $CW_CONFIG"
  curl -fsSLo /tmp/cwagent.deb "https://amazoncloudwatch-agent.s3.amazonaws.com/ubuntu/${ARCH}/latest/amazon-cloudwatch-agent.deb"
  dpkg -i -E /tmp/cwagent.deb
  local group
  for group in adm "$@"; do
    if getent group "$group" >/dev/null; then usermod -aG "$group" cwagent; fi
  done
  /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl -a fetch-config -m ec2 -s -c "ssm:$CW_CONFIG"
}

mount_data_volume() {
  local volume_id=$1 mountpoint=$2 device uuid
  device="/dev/disk/by-id/nvme-Amazon_Elastic_Block_Store_${volume_id//-/}"
  log "waiting for data volume $volume_id"
  for _ in $(seq 1 120); do
    [ -e "$device" ] && break
    sleep 5
  done
  [ -e "$device" ] || { log "data volume $volume_id is not attached"; exit 1; }
  blkid "$device" >/dev/null || mkfs.ext4 -q -L data "$device"
  uuid=$(blkid -s UUID -o value "$device")
  mkdir -p "$mountpoint"
  grep -q "$uuid" /etc/fstab || echo "UUID=$uuid $mountpoint ext4 defaults,nofail,noatime 0 2" >> /etc/fstab
  systemctl daemon-reload
  mountpoint -q "$mountpoint" || mount "$mountpoint"
}

install_k3s() {
  local mode=$1 zone ip dir=/var/lib/rancher/credentialprovider
  shift
  zone=$(imds placement/availability-zone)
  ip=$(imds local-ipv4)

  log "installing the ECR credential provider: kubelet pulls images with the node role"
  install -d -m 0755 "$dir/bin"
  curl -fsSLo "$dir/bin/ecr-credential-provider" \
    "https://artifacts.k8s.io/binaries/cloud-provider-aws/${ECR_PROVIDER_VERSION}/linux/${ARCH}/ecr-credential-provider-linux-${ARCH}"
  chmod 0755 "$dir/bin/ecr-credential-provider"
  cat > "$dir/config.yaml" <<'CONF'
apiVersion: kubelet.config.k8s.io/v1
kind: CredentialProviderConfig
providers:
  - name: ecr-credential-provider
    matchImages:
      - "*.dkr.ecr.*.amazonaws.com"
    defaultCacheDuration: 12h
    apiVersion: credentialprovider.kubelet.k8s.io/v1
CONF

  log "installing k3s $K3S_VERSION as $mode in $zone"
  K3S_TOKEN=$(ssm_secret k3s/token)
  export K3S_TOKEN INSTALL_K3S_VERSION="$K3S_VERSION"
  curl -sfL https://get.k3s.io | sh -s - "$mode" \
    --node-ip "$ip" \
    --node-label "topology.kubernetes.io/zone=$zone" \
    --node-label "topology.kubernetes.io/region=$REGION" \
    "$@"
  unset K3S_TOKEN
}
