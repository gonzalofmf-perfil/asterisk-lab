#!/bin/bash
set -euo pipefail
umask 077
cd /etc/asterisk
install -d -m 700 /etc/asterisk/privado
secretos=/etc/asterisk/privado
if [[ -e "$secretos/rol" && $(<"$secretos/rol") != "${1:-}" ]]; then
  echo 'El rol de esta máquina ya está definido.' >&2
  exit 1
fi
case "${1:-}" in
  polo) ip=10.77.0.122; peer=pbx2; address=10.77.0.123; local_prefix=100; remote_prefix=200 ;;
  pbx2) ip=10.77.0.123; peer=polo; address=10.77.0.122; local_prefix=200; remote_prefix=100 ;;
  *) exit 1 ;;
esac
printf '%s\n' "$1" > "$secretos/rol"
backup=/root/asterisk-original
if [[ ! -e $backup ]]; then cp -a /etc/asterisk "$backup"; fi
cat > pjsip.conf <<EOF
[transport-udp]
type=transport
protocol=udp
bind=${ip}:5060

[terminal](!)
type=endpoint
context=internal
disallow=all
allow=ulaw,alaw,gsm
language=es
direct_media=no
rtp_symmetric=yes
force_rport=yes
rewrite_contact=yes
dtmf_mode=rfc4733
EOF
terminal() {
  local name=$1 contacts=$2 secret
  if [[ ! -s "$secretos/$name" ]]; then
    openssl rand -hex 24 > "$secretos/$name"
  fi
  secret=$(<"$secretos/$name")
  [[ $secret =~ ^[a-f0-9]{48}$ ]] || exit 1
  cat >> pjsip.conf <<EOF

[$name](terminal)
auth=auth_$name
aors=$name
callerid=$name <$name>

[auth_$name]
type=auth
auth_type=userpass
username=$name
password=$secret

[$name]
type=aor
max_contacts=$contacts
remove_existing=yes
EOF
}
if [[ $1 == polo ]]; then
  terminal 1001 2
  terminal 1002 2
  terminal 1003 2
  terminal 1004 2
  terminal soporte 1
  terminal ventas 1
else
  terminal 2001 2
  terminal 2002 2
  terminal 2003 2
  terminal 2004 2
fi
cat >> pjsip.conf <<EOF

[$peer]
type=endpoint
context=desde-$peer
disallow=all
allow=ulaw,alaw,gsm
aors=$peer
identify_by=ip
direct_media=no
language=es

[$peer]
type=aor
contact=sip:$address:5060
qualify_frequency=30

[$peer-identify]
type=identify
endpoint=$peer
match=$address
EOF
cat > extensions.conf <<EOF
[internal]
exten => _${remote_prefix}X,1,Dial(PJSIP/\${EXTEN}@$peer,20,Tt)
 same => n,Hangup()
EOF
if [[ $1 == polo ]]; then
  cat >> extensions.conf <<'EOF'
exten => 1001,1,NoOp(Llamada entrante de ${CALLERID(num)})
 same => n,GotoIf($["${CALLERID(num)}" = "1004"]?musica)
 same => n,Dial(PJSIP/1001,20,Tt)
 same => n,VoiceMail(1001@default,u)
 same => n,Hangup()
 same => n(musica),Answer()
 same => n,Set(CHANNEL(language)=es)
 same => n,MusicOnHold(mi-musica)
 same => n,Hangup()

exten => _100[2-4],1,Dial(PJSIP/${EXTEN},20,Tt)
 same => n,VoiceMail(${EXTEN}@default,u)
 same => n,Hangup()

exten => 3000,1,VoiceMailMain(@default)
 same => n,Hangup()
exten => 600,1,Answer()
 same => n,ConfBridge(600)
 same => n,Hangup()
exten => 4000,1,Answer()
 same => n,Set(CHANNEL(language)=es)
 same => n,MusicOnHold(mi-musica)
 same => n,Hangup()
exten => 300,1,Goto(menu_ivr,s,1)
exten => 500,1,Answer()
 same => n,Wait(1)
 same => n,Read(ID_AGENTE,agent-user,3)
 same => n,AgentLogin(${ID_AGENTE})
 same => n,Hangup()
exten => _10[1-4],1,AgentRequest(${EXTEN})
 same => n,Hangup()
exten => 400,1,Queue(cola)
 same => n,Hangup()
exten => 700,1,Answer()
 same => n,Set(MENSAJE=Esta es la centralita de pruebas funcionando con voz en castellano)
 same => n,Set(VOZ=/var/lib/asterisk/sounds/ia/voz-${UNIQUEID})
 same => n,System(/var/lib/asterisk/agi-bin/tts_festival.sh "${VOZ}" "${MENSAJE}")
 same => n,Playback(${VOZ})
 same => n,System(/usr/bin/rm -f "${VOZ}.wav")
 same => n,Hangup()
exten => 800,1,Answer()
 same => n,AGI(tarifador.py,${CALLERID(num)})
 same => n,Hangup()
exten => 900,1,Answer()
 same => n,Set(CHANNEL(language)=es)
 same => n,AGI(ia_ligera.py)
 same => n,Hangup()

[menu_ivr]
exten => s,1,Answer()
 same => n,Set(CHANNEL(language)=es)
 same => n(menu_principal),Background(for-sales&press-1&digits/and&for-tech-support&press-2)
 same => n,WaitExten(5)
 same => n,Hangup()
exten => 1,1,NoOp(Conectando con Ventas)
 same => n,Dial(PJSIP/1001,20)
 same => n,Hangup()
exten => 2,1,NoOp(Conectando con Soporte)
 same => n,Dial(PJSIP/1002,20)
 same => n,Hangup()
exten => i,1,Playback(option-is-invalid)
 same => n,Goto(s,menu_principal)
exten => t,1,Playback(vm-sorry)
 same => n,Goto(s,menu_principal)
EOF
  cat > voicemail.conf <<'EOF'
[general]
format=wav49|gsm|wav
attach=yes
maxmsg=50
maxsecs=50
skipms=3000
serveremail=prueba@example.invalid
mailcmd=/var/lib/asterisk/agi-bin/correo-local.sh
language=es
[default]
EOF
  for number in 1001 1002 1003 1004; do
    pin="$secretos/pin-$number"
    if [[ ! -s $pin ]]; then
      python3 -c 'import secrets; print(f"{secrets.randbelow(10**8):08d}")' > "$pin"
    fi
    digits=$(<"$pin")
    [[ $digits =~ ^[0-9]{8}$ ]] || exit 1
    printf '%s => %s,user%s,correo@example.invalid\n' "$number" "$digits" "${number: -1}" >> voicemail.conf
  done
  cat > confbridge.conf <<'EOF'
[default_user]
type=user
[default_bridge]
type=bridge
EOF
  cat > agents.conf <<'EOF'
[general]
[101]
fullname=Agente A
[102]
fullname=Agente B
[103]
fullname=Agente C
[104]
fullname=Agente D
EOF
  cat > queues.conf <<'EOF'
[general]
persistentmembers=yes
[cola]
strategy=ringall
member => Local/101@internal/n,0,Agente A,Agent:101
member => Local/102@internal/n,0,Agente B,Agent:102
member => Local/103@internal/n,0,Agente C,Agent:103
member => Local/104@internal/n,0,Agente D,Agent:104
EOF
  cat > musiconhold.conf <<'EOF'
[default]
mode=files
directory=/var/lib/asterisk/moh
[mi-musica]
mode=files
directory=/var/lib/asterisk/moh
EOF
else
  cat >> extensions.conf <<'EOF'
exten => _200X,1,Dial(PJSIP/${EXTEN},20,Tt)
 same => n,Hangup()
EOF
fi
cat >> extensions.conf <<EOF

[desde-$peer]
exten => _${local_prefix}X,1,Dial(PJSIP/\${EXTEN},20,Tt)
 same => n,Hangup()
EOF
cat > features.conf <<'EOF'
[featuremap]
atxfer => *2
EOF
cat > modules.conf <<'EOF'
[modules]
autoload=yes
noload => chan_iax2.so
noload => chan_sip.so
noload => chan_skinny.so
noload => res_hep.so
noload => res_hep_pjsip.so
noload => res_hep_rtcp.so
noload => cel_custom.so
noload => res_clialiases.so
noload => res_http_media_cache.so
noload => res_phoneprov.so
noload => res_pjsip_phoneprov_provider.so
noload => res_config_pgsql.so
noload => res_calendar.so
noload => res_calendar_caldav.so
noload => res_calendar_ews.so
noload => res_calendar_exchange.so
noload => res_calendar_icalendar.so
noload => chan_motif.so
noload => res_parking.so
noload => res_prometheus.so
noload => res_snmp.so
noload => res_stun_monitor.so
noload => res_xmpp.so
noload => pbx_ael.so
noload => pbx_dundi.so
noload => pbx_lua.so
noload => app_alarmreceiver.so
noload => app_amd.so
noload => app_festival.so
noload => app_followme.so
noload => chan_console.so
noload => chan_unistim.so
noload => cdr_csv.so
noload => cdr_manager.so
noload => cdr_odbc.so
noload => cdr_pgsql.so
noload => cdr_radius.so
noload => cdr_sqlite3_custom.so
noload => cdr_tds.so
noload => cel_manager.so
noload => cel_pgsql.so
noload => cel_radius.so
noload => cel_sqlite3_custom.so
noload => cel_tds.so
noload => func_odbc.so
EOF
cat > rtp.conf <<'EOF'
[general]
rtpstart=10000
rtpend=20000
EOF
configs=(pjsip.conf extensions.conf features.conf modules.conf rtp.conf)
if [[ $1 == polo ]]; then
  configs+=(voicemail.conf confbridge.conf agents.conf queues.conf musiconhold.conf)
fi
chgrp asterisk "${configs[@]}"
chmod 640 "${configs[@]}"
systemctl restart asterisk
for i in {1..30}; do
    if asterisk -rx 'core show version' >/dev/null 2>&1; then break; fi
    sleep 1
done
asterisk -rx 'core show version'
asterisk -rx 'pjsip show endpoints'
asterisk -rx 'dialplan show internal'
