#!/bin/bash
set -euo pipefail
umask 077
folder=/var/spool/asterisk/voicemail/correo
mkdir -p "$folder"
file=$(mktemp --suffix=.eml "$folder/aviso-XXXXXX")
cat > "$file"
