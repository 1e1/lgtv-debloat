#!/bin/sh
# tvguard.sh — kill switch for a test session on the TV. Runs ON the TV, as root.
#
# A test session starts things (helper processes, apps, a change to revert). On a TV with little
# memory a mistake does not fail cleanly: it swaps until the set freezes. The guard watches memory
# while the session runs and undoes everything the session registered — when a threshold is
# crossed, when asked to, or when the session's time is up, whichever comes first.
#
#   tvguard.sh start [minutes]      arm it in the background, for at most <minutes> (default 30)
#   tvguard.sh add-pid <pidfile>    register a helper process to stop
#   tvguard.sh add-app <app id>     register an app the session launched, to close
#   tvguard.sh add-cmd <command>    register a command that reverts a change (run first, in order)
#   tvguard.sh status               state, and the last samples
#   tvguard.sh kill                 THE KILL SWITCH: undo everything now
#   tvguard.sh stop                 normal end of the session: same undo
#   tvguard.sh watch [minutes]      the loop itself, in the foreground (what `start` runs)
#
# Trips on (defaults, each overridable through the environment):
#   GUARD_SWAP_PCT=85         swap used, in percent of the swap size
#   GUARD_AVAIL_MB=60         memory available, below this
#   GUARD_SWAP_GROWTH_MB=300  swap used since the guard started, above this
# for GUARD_STRIKES=3 samples in a row, taken every GUARD_INTERVAL=5 seconds.
# GUARD_REBOOT=1 reboots the TV if memory is still wrong a minute after the undo.
#
# States: ARMED, TRIPPED (a threshold), EXPIRED (time is up), KILLED, STOPPED.
DIR="${GUARD_DIR:-/tmp/lghome-guard}"
MEMINFO="${GUARD_MEMINFO:-/proc/meminfo}"
LOADAVG="${GUARD_LOADAVG:-/proc/loadavg}"
SWAP_PCT="${GUARD_SWAP_PCT:-85}"; AVAIL_MB="${GUARD_AVAIL_MB:-60}"; GROWTH_MB="${GUARD_SWAP_GROWTH_MB:-300}"
STRIKES="${GUARD_STRIKES:-3}"; INTERVAL="${GUARD_INTERVAL:-5}"; REBOOT="${GUARD_REBOOT:-0}"
SELF="$0"; case "$SELF" in /*) ;; *) SELF="$(pwd)/$SELF" ;; esac

log() { echo "$(date +%H:%M:%S) $*" >> "$DIR/log"; }
state() { echo "$1" > "$DIR/state"; }

# sample: sets swap_used (MB), swap_pct, avail (MB), load1, lastpid
sample() {
  st=0; sf=0; ma=0
  while read -r k v _; do
    case "$k" in SwapTotal:) st="$v" ;; SwapFree:) sf="$v" ;; MemAvailable:) ma="$v" ;; esac
  done < "$MEMINFO"
  swap_used=$(( (st - sf) / 1024 )); avail=$(( ma / 1024 ))
  if [ "$st" -gt 0 ]; then swap_pct=$(( (st - sf) * 100 / st )); else swap_pct=0; fi
  load1="?"; lastpid="?"
  [ -r "$LOADAVG" ] && read -r load1 _ _ _ lastpid < "$LOADAVG"
}

undo() {                                  # undo <why>
  log "UNDO ($1)"
  if [ -f "$DIR/cmds" ]; then
    while IFS= read -r c; do [ -n "$c" ] && { log "  revert: $c"; sh -c "$c" >> "$DIR/log" 2>&1; }; done < "$DIR/cmds"
  fi
  if [ -f "$DIR/apps" ]; then
    while IFS= read -r a; do
      [ -n "$a" ] && { log "  close app: $a"; luna-send -n 1 luna://com.webos.applicationManager/closeByAppId "{\"id\":\"$a\"}" >/dev/null 2>&1; }
    done < "$DIR/apps"
  fi
  if [ -f "$DIR/pids" ]; then
    while IFS= read -r f; do
      [ -n "$f" ] && [ -f "$f" ] && { p="$(cat "$f" 2>/dev/null)"; [ -n "$p" ] && { log "  stop process: $p ($f)"; kill "$p" 2>/dev/null; }; rm -f "$f"; }
    done < "$DIR/pids"
  fi
  rm -f "$DIR/cmds" "$DIR/apps" "$DIR/pids"     # an undo runs once
}

watch() {
  max_s="${GUARD_MAX_S:-$(( ${1:-30} * 60 ))}"
  mkdir -p "$DIR"; echo $$ > "$DIR/pid"; state ARMED
  sample; swap0="$swap_used"; t0="$(date +%s)"; strikes=0
  log "ARMED for ${max_s}s: swap ${swap_used}MB (${swap_pct}%), available ${avail}MB; trips at swap>=${SWAP_PCT}% or available<${AVAIL_MB}MB or swap +${GROWTH_MB}MB, ${STRIKES} samples in a row"
  while :; do
    sample
    why=""
    [ "$swap_pct" -ge "$SWAP_PCT" ] && why="swap ${swap_pct}%"
    [ "$avail" -lt "$AVAIL_MB" ] && why="${why:+$why, }available ${avail}MB"
    [ $(( swap_used - swap0 )) -gt "$GROWTH_MB" ] && why="${why:+$why, }swap +$(( swap_used - swap0 ))MB"
    if [ -n "$why" ]; then strikes=$(( strikes + 1 )); else strikes=0; fi
    log "swap=${swap_used}MB(${swap_pct}%) avail=${avail}MB load=${load1} lastpid=${lastpid}${why:+  !! $why (strike $strikes/$STRIKES)}"
    if [ "$strikes" -ge "$STRIKES" ]; then
      undo "memory: $why"; state TRIPPED            # the state is announced once the undo is done
      if [ "$REBOOT" = 1 ]; then
        sleep 60; sample
        if [ "$swap_pct" -ge "$SWAP_PCT" ] || [ "$avail" -lt "$AVAIL_MB" ]; then log "still wrong after the undo: REBOOT"; sync; reboot; fi
      fi
      rm -f "$DIR/pid"; exit 3
    fi
    if [ $(( $(date +%s) - t0 )) -ge "$max_s" ]; then
      undo "time is up (${max_s}s)"; state EXPIRED; rm -f "$DIR/pid"; exit 4
    fi
    sleep "$INTERVAL"
  done
}

stop_watch() { [ -f "$DIR/pid" ] && { kill "$(cat "$DIR/pid")" 2>/dev/null; rm -f "$DIR/pid"; }; }
add() { mkdir -p "$DIR"; echo "$2" >> "$DIR/$1"; }

case "${1:-}" in
  start)
    mkdir -p "$DIR"; stop_watch; : > "$DIR/log"
    if command -v start-stop-daemon >/dev/null 2>&1; then
      # detached, so it survives the shell that started it. The pid file matters: without one,
      # start-stop-daemon sees some other /bin/sh running and refuses ("already running").
      rm -f "$DIR/daemon.pid"
      start-stop-daemon -S -b -m -p "$DIR/daemon.pid" -x /bin/sh -- "$SELF" watch "${2:-30}"
    else
      ( "$SELF" watch "${2:-30}" >/dev/null 2>&1 & )
    fi
    sleep 1; echo "guard: $(cat "$DIR/state" 2>/dev/null || echo not started)" ;;
  watch)    watch "${2:-30}" ;;
  add-pid)  add pids "${2:?pidfile}" ;;
  add-app)  add apps "${2:?app id}" ;;
  add-cmd)  shift; add cmds "$*" ;;
  status)   echo "guard: $(cat "$DIR/state" 2>/dev/null || echo never started)"; tail -n "${2:-6}" "$DIR/log" 2>/dev/null ;;
  kill)     mkdir -p "$DIR"; stop_watch; undo "kill switch"; state KILLED; echo "guard: KILLED" ;;
  stop)     mkdir -p "$DIR"; stop_watch; undo "end of session"; state STOPPED; echo "guard: STOPPED" ;;
  *)        sed -n '2,24p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
