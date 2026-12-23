#!/bin/sh
# Package a staged app directory (see stage.sh) into a webOS IPK, the same way on macOS and Linux.
#
#   usage: scripts/build-ipk.sh <stage-dir> [outdir]        (default outdir: dist)
#   output: <outdir>/<app id>_<version>_all.ipk             (id and version read from its appinfo.json)
#
# The `ar` container is written by hand on purpose: GNU ar stores member names with a trailing
# slash ("debian-binary/"), which the webOS installer rejects ("IPK Extraction Failure"). Writing
# the 60-byte headers ourselves gives the plain names the TV accepts, whatever the host.
#
# The same content gives the same bytes on the same toolchain, whenever it is built: every entry
# carries one fixed date (SOURCE_DATE_EPOCH, else the default below), entries are sorted, gzip
# stores neither name nor time. A manifest pins the IPK's sha256, so a rebuild must not move it.
# Entry names and the control file follow what LG's ares-package writes (`control`, `usr/…`, a size
# in bytes): the TV takes other shapes too, the Homebrew repository's tooling does not.
set -eu
EPOCH="${SOURCE_DATE_EPOCH:-1798588800}"         # 2026-12-30 00:00 UTC

STAGE="${1:?usage: build-ipk.sh <stage-dir> [outdir]}"
OUT="${2:-dist}"
[ -f "$STAGE/appinfo.json" ] || { echo "$STAGE is not a staged app (no appinfo.json)" >&2; exit 1; }
APP_ID="$(sed -n 's/.*"id"[^"]*"\([^"]*\)".*/\1/p' "$STAGE/appinfo.json" | head -n1)"
VERSION="$(sed -n 's/.*"version"[^"]*"\([^"]*\)".*/\1/p' "$STAGE/appinfo.json" | head -n1)"
[ -n "$APP_ID" ] && [ -n "$VERSION" ] || { echo "cannot read id/version from $STAGE/appinfo.json" >&2; exit 1; }

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
mkdir -p "$OUT"
case "$OUT" in /*) ;; *) OUT="$(pwd)/$OUT" ;; esac

# root-owned entries, no macOS metadata; flags differ between GNU tar and bsdtar
if tar --version 2>/dev/null | grep -q GNU; then
  TAROWN="--owner=0 --group=0 --numeric-owner"
else
  TAROWN="--uid 0 --gid 0 --numeric-owner --no-xattrs"
fi
export COPYFILE_DISABLE=1 LC_ALL=C
STAMP="$(date -u -r "$EPOCH" +%Y%m%d%H%M.%S 2>/dev/null || date -u -d "@$EPOCH" +%Y%m%d%H%M.%S)"
# pack <dir> <top entry> <out.tar.gz> : one date on everything, entries in byte order
pack() {
  find "$1/$2" -exec env TZ=UTC touch -t "$STAMP" {} +
  ( cd "$1" && find "$2" | sort > "$WORK/list" )      # names without a leading ./, as ares-package writes them
  # shellcheck disable=SC2086
  tar $TAROWN --no-recursion -C "$1" -cf - -T "$WORK/list" | gzip -n -9 > "$3"
}

# data.tar.gz : the app under the webOS install path
APPDIR="$WORK/data/usr/palm/applications/$APP_ID"
mkdir -p "$APPDIR"
cp -R "$STAGE/." "$APPDIR/"
# what a webOS package says about itself; tools that read packages start from this file
mkdir -p "$WORK/data/usr/palm/packages/$APP_ID"
printf '{\n  "id": "%s",\n  "version": "%s",\n  "app": "%s"\n}\n' "$APP_ID" "$VERSION" "$APP_ID" > "$WORK/data/usr/palm/packages/$APP_ID/packageinfo.json"
pack "$WORK/data" usr "$WORK/data.tar.gz"

# control.tar.gz : package metadata
mkdir -p "$WORK/control"
cat > "$WORK/control/control" <<EOF
Package: $APP_ID
Version: $VERSION
Section: misc
Priority: optional
Architecture: all
Installed-Size: $(find "$WORK/data/usr" -type f -exec cat {} + | wc -c | tr -d " ")
Maintainer: 1e1
Description: Lightweight replacement Home screen for rooted LG webOS TVs.
webOS-Package-Format-Version: 2
EOF
pack "$WORK/control" control "$WORK/control.tar.gz"

printf '2.0\n' > "$WORK/debian-binary"

# ar container, members in the order the installer expects
member() {                              # member <name> <file>
  size="$(wc -c < "$2" | tr -d ' ')"
  printf '%-16s%-12s%-6s%-6s%-8s%-10s`\n' "$1" 0 0 0 100644 "$size"
  cat "$2"
  if [ $((size % 2)) -eq 1 ]; then printf '\n'; fi
}
IPK="$OUT/${APP_ID}_${VERSION}_all.ipk"
{
  printf '!<arch>\n'
  member debian-binary  "$WORK/debian-binary"
  member control.tar.gz "$WORK/control.tar.gz"
  member data.tar.gz    "$WORK/data.tar.gz"
} > "$IPK"

echo "$IPK"
