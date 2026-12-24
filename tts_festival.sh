#!/bin/bash
set -euo pipefail
out=$1
shift
tmp=$(mktemp --suffix=.wav)
trap 'rm -f "$tmp"' EXIT
printf '%s\n' "$*" | text2wave -eval '(voice_el_diphone)' -o "$tmp"
ffmpeg -loglevel error -y -i "$tmp" -ar 8000 -ac 1 -sample_fmt s16 "$out.wav"
