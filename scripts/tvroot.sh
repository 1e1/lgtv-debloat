#!/bin/sh
# Run a command AS ROOT on the TV, through the root telnet a rooted set exposes (port 23).
#
#   usage: TV_HOST=<ip> scripts/tvroot.sh [-w seconds] '<shell command>'
#
# -w  how long to wait for the command before leaving (default 4). The output is printed once the
#     wait is over; a command that outlives it is cut off, not killed.
#
# The TV's shell silently ignores any line longer than 1024 characters: this script refuses them.
# Longer work goes in a script sent with tvput.sh.
HOST="${TV_HOST:?set TV_HOST to your TV IP, e.g. export TV_HOST=192.168.1.50}"
WAIT=4
if [ "${1:-}" = "-w" ]; then WAIT="$2"; shift 2; fi
CMD="$*"
[ "${#CMD}" -le 1000 ] || { echo "command too long (${#CMD} chars): the TV's shell drops lines over 1024" >&2; exit 2; }
export LC_ALL=C
{ sleep 2; printf 'echo __B__\n%s\necho __E__\n' "$CMD"; sleep "$WAIT"; printf 'exit\n'; sleep 1; } \
  | nc -w $((WAIT + 8)) "$HOST" 23 2>/dev/null | strings -n 1 \
  | awk '/__B__/ && !/echo/ {f=1; next} /__E__/ && !/echo/ {f=0} f && !/^[^ ]* # /'      # drop the echoed prompt lines
