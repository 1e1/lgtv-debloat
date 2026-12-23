#!/bin/sh
# Tests of the TV kill switch (scripts/tvguard.sh), off the TV.
#
#   usage: tests/scripts/guard.sh
#
# The guard reads memory from a file and closes apps with `luna-send`: both are faked here, so each
# case can stage a memory situation and check what the guard undid.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; G="$ROOT/scripts/tvguard.sh"
W="$(mktemp -d)"; trap 'kill $(cat "$W"/*.helper 2>/dev/null) 2>/dev/null; rm -rf "$W"' EXIT
mkdir "$W/bin"
printf '#!/bin/sh\necho "$*" >> "%s/luna.log"\necho "{\\"returnValue\\":true}"\n' "$W" > "$W/bin/luna-send"; chmod +x "$W/bin/luna-send"
PATH="$W/bin:$PATH"; export PATH
n=0; bad=0
t() { n=$((n+1)); if eval "$2" >/dev/null 2>&1; then :; else bad=$((bad+1)); echo "   FAIL $1"; fi; }
mem() { printf 'MemTotal: 1266288 kB\nMemAvailable: %s kB\nSwapTotal: 921592 kB\nSwapFree: %s kB\n' "$(( $2 * 1024 ))" "$(( 921592 - $1 * 1024 ))" > "$GUARD_MEMINFO"; }   # mem <swap used MB> <available MB>
alive() { kill -0 "$1" 2>/dev/null; }
wait_state() { i=0; while [ $i -lt 40 ]; do [ "$(cat "$GUARD_DIR/state" 2>/dev/null)" = "$1" ] && return 0; sleep 0.1; i=$((i+1)); done; return 1; }

# a fresh session: guard directory, healthy memory, one helper process, one app, one revert command
session() {
  GUARD_DIR="$W/$1"; GUARD_MEMINFO="$W/$1.meminfo"; GUARD_LOADAVG="$W/loadavg"; GUARD_INTERVAL=0.1
  export GUARD_DIR GUARD_MEMINFO GUARD_LOADAVG GUARD_INTERVAL
  echo "1.00 1.00 1.00 1/100 4242" > "$GUARD_LOADAVG"; mem 100 300; : > "$W/luna.log"; rm -f "$W/reverted"
  sleep 60 & HELPER=$!; echo "$HELPER" > "$W/$1.helper"
  sh "$G" add-pid "$W/$1.helper"; sh "$G" add-app org.example.testapp; sh "$G" add-cmd "touch $W/reverted"
}
undone() { ! alive "$HELPER" && grep -q 'closeByAppId.*org.example.testapp' "$W/luna.log" && [ -f "$W/reverted" ]; }
untouched() { alive "$HELPER" && ! grep -q closeByAppId "$W/luna.log" && [ ! -f "$W/reverted" ]; }

session s1; GUARD_MAX_S=30 sh "$G" watch & WP=$!
t "healthy memory: armed, nothing is undone"                   'wait_state ARMED && sleep 0.6 && untouched'
t "the kill switch undoes everything and stops the guard"      'sh "$G" kill && undone && [ "$(cat "$GUARD_DIR/state")" = KILLED ] && sleep 0.3 && ! alive $WP'
t "the log says what was undone"                               'grep -q "UNDO (kill switch)" "$GUARD_DIR/log" && grep -q "revert: touch" "$GUARD_DIR/log" && grep -q "close app: org.example.testapp" "$GUARD_DIR/log"'

session s2; GUARD_MAX_S=30 sh "$G" watch & WP=$!
wait_state ARMED; mem 800 300                                  # swap at 87 %
t "swap above the threshold: trips and undoes everything"      'wait_state TRIPPED && undone'
t "a tripped guard exits with status 3"                        'wait $WP; [ $? -eq 3 ]'

session s3; GUARD_MAX_S=30 GUARD_STRIKES=5 sh "$G" watch & WP=$!
wait_state ARMED; mem 800 300; sleep 0.25; mem 100 300; sleep 0.8
t "a short spike (fewer samples than the strike count) does not trip" '[ "$(cat "$GUARD_DIR/state")" = ARMED ] && untouched'
kill $WP 2>/dev/null; kill "$HELPER" 2>/dev/null

session s4; GUARD_MAX_S=30 sh "$G" watch & WP=$!
wait_state ARMED; mem 100 40                                   # available memory below 60 MB
t "available memory below the threshold: trips"                'wait_state TRIPPED && undone'

session s5; GUARD_MAX_S=30 sh "$G" watch & WP=$!
wait_state ARMED; mem 450 300                                  # +350 MB of swap, still only 49 %
t "swap growing fast since the start: trips before it is full" 'wait_state TRIPPED && undone && grep -q "swap +350MB" "$GUARD_DIR/log"'

session s6; GUARD_MAX_S=1 sh "$G" watch & WP=$!
t "time is up: undoes everything on its own"                   'wait_state EXPIRED && undone'
t "an expired guard exits with status 4"                       'wait $WP; [ $? -eq 4 ]'

session s7; GUARD_MAX_S=30 sh "$G" watch & WP=$!
wait_state ARMED
t "a normal stop undoes everything too"                        'sh "$G" stop && undone && [ "$(cat "$GUARD_DIR/state")" = STOPPED ]'
t "an undo runs once: a second kill has nothing left to do"    ': > "$W/luna.log"; sh "$G" kill && ! grep -q closeByAppId "$W/luna.log"'
t "status reports the state"                                   'sh "$G" status | grep -q "guard: KILLED"'

session s8
t "start arms the guard in the background"                     'GUARD_MAX_S=30 sh "$G" start | grep -q "guard: ARMED" && wait_state ARMED && untouched'
t "and the kill switch reaches that background guard"          'P="$(cat "$GUARD_DIR/pid")" && sh "$G" kill && undone && sleep 0.3 && ! alive "$P"'

echo "kill switch: $((n-bad))/$n$( [ "$bad" -eq 0 ] || echo '  — FAILED')"
[ "$bad" -eq 0 ]
