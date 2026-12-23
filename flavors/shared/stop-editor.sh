#!/bin/sh
# Stop the ephemeral editor server when the Customize popup closes.
start-stop-daemon -K -p /tmp/lghome-editor.pid 2>/dev/null
pkill -9 -f editor-server.js 2>/dev/null
rm -f /tmp/lghome-editor.pw /tmp/lghome-editor.pid
echo stopped
