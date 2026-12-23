#!/bin/sh
# Copy each launch-point icon into the launcher's own directory, so the sandboxed
# web app (which can only read file:// paths inside its own folder) can display them.
# Run as root via the Homebrew Channel exec service. Idempotent: an icon already there is left
# alone, so a normal launch writes nothing to the TV's storage.
D="$(dirname "$0")/ic"
mkdir -p "$D"
luna-send -n 1 luna://com.webos.applicationManager/listLaunchPoints '{}' 2>/dev/null \
 | sed 's/},{/}\n{/g' \
 | while IFS= read -r line; do
     id=$(printf '%s' "$line" | sed -nE 's/.*"id":"([^"]+)".*/\1/p')
     ic=$(printf '%s' "$line" | sed -nE 's/.*"icon":"([^"]+)".*/\1/p')
     [ -n "$id" ] && [ -n "$ic" ] && [ -f "$ic" ] && [ ! -f "$D/$id.png" ] \
       && cp -f "$ic" "$D/$id.png" 2>/dev/null && chmod 666 "$D/$id.png" 2>/dev/null
   done
echo done
