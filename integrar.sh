#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
umask 077
[[ $(</etc/asterisk/privado/rol) == polo ]]
key=/etc/asterisk/privado/db
if [[ ! -s $key ]]; then openssl rand -hex 32 > "$key"; fi
dbpass=$(<"$key")
[[ $dbpass =~ ^[a-f0-9]{64}$ ]] || exit 1
systemctl enable --now mariadb
mariadb < datos.sql
mariadb <<EOF
CREATE USER IF NOT EXISTS 'asterisk_lab'@'localhost' IDENTIFIED BY '$dbpass';
ALTER USER 'asterisk_lab'@'localhost' IDENTIFIED BY '$dbpass';
GRANT SELECT, INSERT, UPDATE ON asterisk.* TO 'asterisk_lab'@'localhost';
EOF
driver=$(dpkg -L odbc-mariadb | grep '/libmaodbc.so$')
cat > /etc/odbc.ini <<EOF
[asterisk-connector]
Description=MariaDB Asterisk
Driver=$driver
Database=asterisk
Server=localhost
User=asterisk_lab
Password=$dbpass
Port=3306
Socket=/var/run/mysqld/mysqld.sock
EOF
cat > /etc/asterisk/res_odbc.conf <<EOF
[asterisk]
enabled => yes
dsn => asterisk-connector
username => asterisk_lab
password => $dbpass
pre-connect => yes
EOF
cat > /etc/asterisk/cdr_adaptive_odbc.conf <<'EOF'
[log_cdr]
connection=asterisk
table=cdr
EOF
chgrp asterisk /etc/odbc.ini /etc/asterisk/{res_odbc,cdr_adaptive_odbc}.conf
chmod 640 /etc/odbc.ini /etc/asterisk/{res_odbc,cdr_adaptive_odbc}.conf
install -d -o asterisk -g asterisk /var/lib/asterisk/sounds/ia
install -m 755 correo-local.sh tts_festival.sh tts_tarifa.sh tarifador.py ia_ligera.py /var/lib/asterisk/agi-bin/
install -m 644 agi_audio.py /var/lib/asterisk/agi-bin/
if [[ -f /var/lib/asterisk/sounds/es/invalid.gsm ]]; then ln -sf invalid.gsm /var/lib/asterisk/sounds/es/option-is-invalid.gsm; fi
isql -v asterisk-connector </dev/null
systemctl restart asterisk
for i in {1..30}; do
    if asterisk -rx 'core show version' >/dev/null 2>&1; then break; fi
    sleep 1
done
asterisk -rx 'odbc show'
asterisk -rx 'cdr show status'
asterisk -rx 'queue show cola'
asterisk -rx 'agent show all'
