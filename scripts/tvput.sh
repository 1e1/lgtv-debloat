#!/bin/sh
# Copy a small file to the TV through the root telnet (base64, paced for the terminal), and check
# it arrived intact.
#
#   usage: TV_HOST=<ip> scripts/tvput.sh <local file> <remote path>
#
# Meant for scripts and IPKs (tens of kilobytes). Exits non-zero if the checksums differ.
HOST="${TV_HOST:?set TV_HOST to your TV IP, e.g. export TV_HOST=192.168.1.50}"
L="${1:?usage: tvput.sh <local file> <remote path>}"; R="${2:?usage: tvput.sh <local file> <remote path>}"
[ -f "$L" ] || { echo "no such file: $L" >&2; exit 2; }
if command -v sha256sum >/dev/null 2>&1; then WANT="$(sha256sum "$L" | cut -d' ' -f1)"; else WANT="$(shasum -a 256 "$L" | cut -d' ' -f1)"; fi
b64() { if base64 --help 2>&1 | grep -q -- '-w'; then base64 -w 76 < "$1"; else base64 -b 76 < "$1"; fi; }
OUT="$(mktemp)"; trap 'rm -f "$OUT"' EXIT
{
  sleep 2
  printf 'cat > %s.b64 <<"__EOF__"\n' "$R"
  b64 "$L" | awk '{print} NR%12==0{system("sleep 0.12")}'      # 12 lines, then let the TV's terminal catch up
  printf '__EOF__\n'
  sleep 1
  printf 'base64 -d %s.b64 > %s; rm -f %s.b64; echo __B__; sha256sum %s; echo __E__\n' "$R" "$R" "$R" "$R"
  sleep 3
  printf 'exit\n'; sleep 1
} | nc -w 90 "$HOST" 23 2>/dev/null | strings > "$OUT"
GOT="$(awk '/__B__/ && !/echo/ {f=1; next} /__E__/ && !/echo/ {f=0} f' "$OUT" | grep -E '^[a-f0-9]{64}' | cut -c1-64)"
if [ "$GOT" = "$WANT" ]; then echo "$R ($WANT)"; else echo "transfer failed: got '$GOT', expected $WANT" >&2; exit 1; fi
