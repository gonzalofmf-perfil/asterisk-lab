#!/bin/bash
set -e
exec /var/lib/asterisk/agi-bin/tts_festival.sh "$@"
