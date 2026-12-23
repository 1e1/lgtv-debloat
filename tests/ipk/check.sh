#!/bin/sh
# Check the IPK built from a staged app: it must be installable by a TV and carry nothing odd.
#
#   usage: tests/ipk/check.sh <stage-dir> <dist-dir>
set -u

STAGE="${1:?usage: check.sh <stage-dir> <dist-dir>}"; DIST="${2:?usage: check.sh <stage-dir> <dist-dir>}"
ID="$(sed -n 's/.*"id"[^"]*"\([^"]*\)".*/\1/p' "$STAGE/appinfo.json" | head -n1)"
VER="$(sed -n 's/.*"version"[^"]*"\([^"]*\)".*/\1/p' "$STAGE/appinfo.json" | head -n1)"
case "$DIST" in /*) ;; *) DIST="$(pwd)/$DIST" ;; esac
IPK="$DIST/${ID}_${VER}_all.ipk"
n=0; bad=0
ok()  { n=$((n+1)); }
ko()  { n=$((n+1)); bad=$((bad+1)); echo "   FAIL $*"; }
t()   { if eval "$2" >/dev/null 2>&1; then ok; else ko "$1"; fi; }

[ -f "$IPK" ] || { echo "   FAIL no IPK at $IPK"; echo "ipk: 0/1  — FAILED"; exit 1; }
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
( cd "$W" && ar x "$IPK" ) 2>/dev/null

t "the archive starts with the ar magic"                         '[ "$(head -c 7 "$IPK")" = "!<arch>" ]'
# the webOS installer refuses GNU-style member names (trailing slash): "IPK Extraction Failure"
t "member names carry no trailing slash"                         '! head -c 400 "$IPK" | grep -q "debian-binary/"'
t "the three members are present, debian-binary first"           '[ "$(dd if="$IPK" bs=1 skip=8 count=13 2>/dev/null)" = "debian-binary" ] && [ -f "$W/control.tar.gz" ] && [ -f "$W/data.tar.gz" ]'
t "debian-binary says 2.0"                                       '[ "$(cat "$W/debian-binary")" = "2.0" ]'
t "the control file names this app and version"                  'tar xzOf "$W/control.tar.gz" control | grep -q "^Package: $ID\$" && tar xzOf "$W/control.tar.gz" control | grep -q "^Version: $VER\$"'
A="usr/palm/applications/$ID"
# what ares-package writes, and what the Homebrew repository's own reader looks up by exact name
t "entries are named as the standard packager names them: control, usr/… (no leading ./)" 'python3 -c "import tarfile,sys; tarfile.open(sys.argv[1]).getmember(\"control\"); tarfile.open(sys.argv[2]).getmember(sys.argv[3]+\"/appinfo.json\")" "$W/control.tar.gz" "$W/data.tar.gz" "$A" && ! tar tzf "$W/data.tar.gz" | grep -q "^\./"'
t "the package describes itself (packageinfo.json names this app, as a standard package does)" 'tar xzOf "$W/data.tar.gz" "usr/palm/packages/$ID/packageinfo.json" | python3 -c "import json,sys; p=json.load(sys.stdin); sys.exit(0 if p.get(\"id\")==sys.argv[1] and p.get(\"app\")==sys.argv[1] and p.get(\"version\")==sys.argv[2] else 1)" "$ID" "$VER"'
t "Installed-Size is a number of bytes"                             '[ "$(tar xzOf "$W/control.tar.gz" control | sed -n "s/^Installed-Size: //p")" -gt 10000 ]'
t "the app is installed under its own id"                        'tar tzf "$W/data.tar.gz" | grep -q "^$A/index.html\$"'
t "appinfo.json inside carries the same id and version"          'tar xzOf "$W/data.tar.gz" "$A/appinfo.json" | grep -q "\"id\": \"$ID\"" && tar xzOf "$W/data.tar.gz" "$A/appinfo.json" | grep -q "\"version\": \"$VER\""'
t "the id is a GitHub namespace with at least three segments"    'echo "$ID" | grep -qE "^io\.github\.[a-z0-9-]+\.[a-z0-9.]+\$"'
t "the icon and the splash the appinfo names are shipped"        'tar tzf "$W/data.tar.gz" | grep -q "^$A/icon.png\$" && tar tzf "$W/data.tar.gz" | grep -q "^$A/splash.jpg\$"'
t "a relaunch is left to the system (no handlesRelaunch, which hides a background app until it activates itself)" '! tar xzOf "$W/data.tar.gz" "$A/appinfo.json" | grep -q handlesRelaunch'
t "the splash is the packaged image only: nothing shipped rewrites it" '! tar tzf "$W/data.tar.gz" | grep -q "splash\.sh" && ! tar xzOf "$W/data.tar.gz" "$A/index.html" | grep -q "saveSplash\|splash\.sig"'
t "the platform layer is inlined, not shipped as a file"         '! tar tzf "$W/data.tar.gz" | grep -q "platform.js" && tar xzOf "$W/data.tar.gz" "$A/index.html" | grep -q "const PLATFORM="'
t "no build-only or development file is shipped"                 '! tar tzf "$W/data.tar.gz" | grep -qE "flavor\.env|README|splash\\.html|/ic/|\.svg\$|\.DS_Store|\.tmp\$"'
t "no unreplaced token is shipped"                               '! tar xzOf "$W/data.tar.gz" | grep -aq "__APP_[A-Z_]*__"'
# owner columns differ: GNU tar prints "uid/gid" in one field, bsdtar prints two fields after the link count
t "entries are owned by root"                                    'tar --numeric-owner -tzvf "$W/data.tar.gz" | awk "{ if (\$2 ~ /\//) { if (\$2 != \"0/0\") bad=1 } else if (\$3 != \"0\" || \$4 != \"0\") bad=1 } END { exit bad }"'
t "appinfo.json is valid JSON"                                   'tar xzOf "$W/data.tar.gz" "$A/appinfo.json" | python3 -c "import json,sys; json.load(sys.stdin)"'
# what a flavor is to the Home button decides what it must and must not carry
FL="$(tar xzOf "$W/data.tar.gz" "$A/index.html" | sed -n "s/.*const PLATFORM={ *name:'\([a-z]*\)'.*/\1/p;/const PLATFORM={/{n;s/.*name:'\([a-z]*\)'.*/\1/p;}" | head -n1)"
AI() { tar xzOf "$W/data.tar.gz" "$A/appinfo.json"; }; IX() { tar xzOf "$W/data.tar.gz" "$A/index.html"; }
case "$FL" in
  legacy)
    t "legacy: declared as a home app, with Home Chooser's permission" 'AI | python3 -c "import json,sys; a=json.load(sys.stdin); sys.exit(0 if a.get(\"appCategory\")==[\"home\"] and a.get(\"requiredPermissions\")==[\"org.webosbrew.homechooser.applications\"] and \"requiredACG\" not in a else 1)"'
    t "legacy: does not take the Home button itself"               '! AI | grep -q "disableHome" && ! tar tzf "$W/data.tar.gz" | grep -q "sync-icons.sh\|uninstall.sh"'
    t "legacy: ships Home Chooser's client with its licence"       'IX | grep -q "SPDX-License-Identifier: Apache-2.0" && IX | grep -q "luna://org.webosbrew.homechooser.service" && tar tzf "$W/data.tar.gz" | grep -q "^$A/homechooser.LICENSE.txt\$"'
    ;;
  standalone)
    t "standalone: not declared as a home app, no Home Chooser permission" '! AI | grep -q "appCategory\|requiredPermissions"'
    t "standalone: carries no Home Chooser client"                 '! IX | grep -q "homechooser.service"'
    ;;
  *) ko "unknown flavor in the staged index.html: '$FL'" ;;
esac
# same content, other dates on disk, built again: the bytes must not move (a manifest pins the sha256)
mkdir -p "$W/again" && cp -R "$STAGE" "$W/stage2" && find "$W/stage2" -exec touch -t 203001010000 {} +
t "building the same content again gives the same bytes"        'sh "$(dirname "$0")/../../scripts/build-ipk.sh" "$W/stage2" "$W/again" && cmp -s "$IPK" "$W/again/${ID}_${VER}_all.ipk"'
t "no build date is stored: every entry carries one and the same date" 'python3 -c "import tarfile,sys; sys.exit(0 if len({m.mtime for f in sys.argv[1:] for m in tarfile.open(f)})==1 else 1)" "$W/data.tar.gz" "$W/control.tar.gz"'

echo "ipk: $((n-bad))/$n$( [ "$bad" -eq 0 ] || echo '  — FAILED')"
[ "$bad" -eq 0 ]
