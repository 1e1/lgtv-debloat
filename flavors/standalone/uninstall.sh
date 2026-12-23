#!/bin/sh
# Clean uninstall of this launcher (run as root on the TV, from the app's own directory).
# Restores the Home button to LG's own Home, stops the editor server, and removes the app.
# Your other remote-key remaps (your personal Input Hook config) are kept untouched.
KB=/home/root/.config/lginputhook/keybinds.json
APP=__APP_ID__

# 1) Drop the Home (773) binding so Home -> LG Home again (keep your other remaps).
if [ -f "$KB" ]; then
  tmp=$(mktemp)
  sed -e 's/,"773":{[^}]*}//' -e 's/"773":{[^}]*},//' "$KB" > "$tmp" && cp "$tmp" "$KB"
  rm -f "$tmp"
fi
luna-send -n 1 luna://com.webos.applicationManager/launch '{"id":"org.webosbrew.inputhook"}' >/dev/null 2>&1

# 2) Stop the editor server and remove its boot autostart + arm file.
pkill -9 -f editor-server.js 2>/dev/null
rm -f /var/lib/webosbrew/init.d/55-lghome-editor /tmp/lghome-editor.pw

# 3) Uninstall the app.
luna-send -n 1 luna://com.webos.appInstallService/dev/remove '{"id":"'"$APP"'"}' >/dev/null 2>&1
echo "lghome removed. Home button restored to LG Home; your other key remaps are unchanged."
