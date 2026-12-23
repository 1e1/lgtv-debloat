#!/bin/sh
# Start the editor server ONLY for the duration of the Customize popup.
# start-stop-daemon -b double-forks (reparents to init), so the process survives the
# short-lived HBC exec that launched it — unlike nohup/setsid, which HBC reaps.
#   usage: start-editor.sh <one-time-password>
printf '%s' "$1" > /tmp/lghome-editor.pw     # arm with the one-time password
D="$(cd "$(dirname "$0")" && pwd)"
start-stop-daemon -S -b -m -p /tmp/lghome-editor.pid -x /usr/bin/node -- "$D/editor-server.js" 8600
echo started
