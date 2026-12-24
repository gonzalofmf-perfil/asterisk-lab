#!/bin/bash
set -euo pipefail
case "${1:-}" in
  polo) ip=10.77.0.122 ;;
  pbx2) ip=10.77.0.123 ;;
  *) exit 1 ;;
esac
[[ ${2:-} =~ ^[a-zA-Z0-9_-]+$ ]] || exit 1
hostnamectl set-hostname "$1"
sed -i "s/^127.0.1.1 .*/127.0.1.1 $1/" /etc/hosts
echo 'network: {config: disabled}' > /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg
if [[ ! -e /root/50-cloud-init.yaml ]]; then cp /etc/netplan/50-cloud-init.yaml /root/; fi
cat > /etc/netplan/50-cloud-init.yaml <<EOF
network:
  version: 2
  ethernets:
    $2:
      dhcp4: false
      addresses: [$ip/24]
      routes:
        - to: default
          via: 10.77.0.2
      nameservers:
        addresses: [10.77.0.2]
EOF
chmod 600 /etc/netplan/50-cloud-init.yaml
netplan generate
