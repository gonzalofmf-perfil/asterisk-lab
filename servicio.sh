#!/bin/bash
set -euo pipefail
if ! id asterisk >/dev/null 2>&1; then
    useradd --system --user-group --home-dir /var/lib/asterisk --shell /usr/sbin/nologin asterisk
fi
if systemctl is-active --quiet asterisk; then systemctl stop asterisk; fi
install -d -o asterisk -g asterisk /var/lib/asterisk/sounds/ia
chown -R asterisk:asterisk /var/log/asterisk /var/spool/asterisk /var/lib/asterisk/sounds/ia
chown asterisk:asterisk /var/lib/asterisk
chown -R root:asterisk /etc/asterisk
if [[ -d /etc/asterisk/privado ]]; then chown -R root:root /etc/asterisk/privado; fi
if [[ -f /etc/odbc.ini ]]; then chgrp asterisk /etc/odbc.ini; fi
if [[ -f /var/lib/asterisk/astdb.sqlite3 ]]; then chown asterisk:asterisk /var/lib/asterisk/astdb.sqlite3; fi
if [[ -d /var/lib/asterisk/sounds/es ]]; then chmod -R go-w /var/lib/asterisk/sounds/es; fi
cat > /etc/systemd/system/asterisk.service <<'EOF'
[Unit]
Description=Asterisk 22.8.1
After=network-online.target mariadb.service
Wants=network-online.target

[Service]
Type=simple
User=asterisk
Group=asterisk
RuntimeDirectory=asterisk
RuntimeDirectoryMode=0750
ExecStart=/usr/sbin/asterisk -f -g -vvv
ExecStop=/usr/sbin/asterisk -rx "core stop now"
Restart=on-failure
RestartSec=3
LimitNOFILE=65536

[Install]
WantedBy=multi-user.target
EOF
cat > /etc/asterisk/logger.conf <<'EOF'
[general]
dateformat=%F %T
[logfiles]
console = verbose,notice,warning,error
full = verbose,notice,warning,error
EOF
systemctl daemon-reload
systemctl enable --now asterisk
sleep 3
asterisk -rx 'core show version'
