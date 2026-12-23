#!/bin/sh
# Assemble the app directory of one flavor: the common launcher + the flavor's own files.
#
#   usage: scripts/stage.sh <flavor> <outdir>        (outdir must not exist yet)
#
# What it does:
#   1. copies launcher/ (the common core);
#   2. copies the flavor's files (icon, shell scripts…), except its build-only ones;
#   3. inlines flavors/<flavor>/platform.js into index.html, so the app still loads one file —
#      preceded by the parts the flavor names in FLAVOR_INLINE (paths under flavors/), and copies
#      the files it names in FLAVOR_SHIP: that is how two flavors share code without copying it;
#   4. adds the flavor's own appinfo.json members (flavors/<flavor>/appinfo.extra), if any;
#   5. replaces the __APP_…__ tokens from app.env and the flavor's flavor.env.
# The result is exactly what gets packaged, and what the tests run against.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FLAVOR="${1:?usage: stage.sh <flavor> <outdir>}"
OUT="${2:?usage: stage.sh <flavor> <outdir>}"
F="$ROOT/flavors/$FLAVOR"
[ -f "$F/flavor.env" ] || { echo "unknown flavor '$FLAVOR' (no $F/flavor.env)" >&2; exit 1; }
[ -f "$F/platform.js" ] || { echo "flavor '$FLAVOR' is not buildable yet (no platform.js)" >&2; exit 1; }
[ ! -e "$OUT" ] || { echo "$OUT already exists: remove it first (make clean)" >&2; exit 1; }

. "$ROOT/app.env"
FLAVOR_INLINE=""; FLAVOR_SHIP=""
. "$F/flavor.env"
APP_ID="$APP_BASE_ID$FLAVOR_ID_SUFFIX"

mkdir -p "$OUT"
cp -R "$ROOT/launcher/." "$OUT/"
rm -f "$OUT/README.md"
for f in "$F"/*; do
  case "$(basename "$f")" in
    platform.js|flavor.env|appinfo.extra|README.md|*.svg) ;;      # build-only (the icon's source drawing included)
    *) cp -R "$f" "$OUT/" ;;
  esac
done
for f in $FLAVOR_SHIP; do
  [ -f "$ROOT/flavors/$f" ] || { echo "flavor '$FLAVOR': FLAVOR_SHIP names a missing file, flavors/$f" >&2; exit 1; }
  cp "$ROOT/flavors/$f" "$OUT/"
done

# 3. one <script src="platform.js"> line in the core becomes the flavor's layer, inline
grep -q '<script src="platform.js"></script>' "$ROOT/launcher/index.html" \
  || { echo "launcher/index.html has no platform.js marker" >&2; exit 1; }
PARTS=""
for f in $FLAVOR_INLINE; do
  [ -f "$ROOT/flavors/$f" ] || { echo "flavor '$FLAVOR': FLAVOR_INLINE names a missing file, flavors/$f" >&2; exit 1; }
  PARTS="$PARTS $ROOT/flavors/$f"
done
# shellcheck disable=SC2086
cat $PARTS "$F/platform.js" > "$OUT/.platform.js"
awk -v f="$OUT/.platform.js" '
  /<script src="platform.js"><\/script>/ { print "<script>"; while ((getline l < f) > 0) print l; print "</script>"; next }
  { print }' "$ROOT/launcher/index.html" > "$OUT/index.html"
rm -f "$OUT/.platform.js"

# 4. the flavor's own appinfo members, after the last common one
if [ -f "$F/appinfo.extra" ]; then
  awk -v f="$F/appinfo.extra" '
    /^}[[:space:]]*$/ { sub(/[[:space:]]*$/, "", last); print last ","; while ((getline l < f) > 0) print l; print; last = ""; done = 1; next }
    { if (NR > 1 && !done) print last; last = $0 }' "$ROOT/launcher/appinfo.json" > "$OUT/appinfo.json"
fi

# 5. tokens, in every text file that may carry one
for f in "$OUT"/*.html "$OUT"/*.js "$OUT"/*.json "$OUT"/*.sh; do
  [ -f "$f" ] || continue
  case "$f" in *.min.js) continue ;; esac
  sed -e "s|__APP_ID__|$APP_ID|g" -e "s|__APP_BASE_ID__|$APP_BASE_ID|g" \
      -e "s|__APP_VERSION__|$APP_VERSION|g" -e "s|__APP_VENDOR__|$APP_VENDOR|g" \
      -e "s|__APP_TITLE__|$FLAVOR_TITLE|g" -e "s|__FLAVOR__|$FLAVOR|g" "$f" > "$f.tmp"
  mv "$f.tmp" "$f"
done
if grep -rIl '__APP_[A-Z_]*__\|__FLAVOR__' "$OUT" >/dev/null 2>&1; then
  echo "unreplaced token left in:" >&2; grep -rIl '__APP_[A-Z_]*__\|__FLAVOR__' "$OUT" >&2; exit 1
fi
echo "$OUT ($APP_ID $APP_VERSION, \"$FLAVOR_TITLE\")"
