#!/bin/sh
# Write the Homebrew Channel manifest of one flavor, next to its IPK.
#
#   usage: scripts/manifest.sh <flavor> <ipk> [tag]         (default tag: v<APP_VERSION>)
#   output: <dir of the ipk>/<app id>.manifest.json
#
# Nothing here is edited by hand: identity comes from app.env and the flavor, the URLs are pinned
# to the release tag, the hash is computed from the IPK.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FLAVOR="${1:?usage: manifest.sh <flavor> <ipk> [tag]}"
IPK="${2:?usage: manifest.sh <flavor> <ipk> [tag]}"
. "$ROOT/app.env"
. "$ROOT/flavors/$FLAVOR/flavor.env"
TAG="${3:-v$APP_VERSION}"
REPO="${GITHUB_REPOSITORY:-$APP_REPO}"
APP_ID="$APP_BASE_ID$FLAVOR_ID_SUFFIX"
[ -f "$IPK" ] || { echo "no such IPK: $IPK" >&2; exit 1; }

if command -v sha256sum >/dev/null 2>&1; then SHA="$(sha256sum "$IPK" | cut -d' ' -f1)"
else SHA="$(shasum -a 256 "$IPK" | cut -d' ' -f1)"; fi

OUT="$(dirname "$IPK")/$APP_ID.manifest.json"
cat > "$OUT" <<EOF
{
  "id": "$APP_ID",
  "version": "$APP_VERSION",
  "type": "web",
  "title": "$FLAVOR_TITLE",
  "appDescription": "$APP_DESCRIPTION",
  "iconUri": "https://raw.githubusercontent.com/$REPO/$TAG/flavors/$FLAVOR/icon.png",
  "sourceUrl": "https://github.com/$REPO",
  "rootRequired": true,
  "ipkUrl": "https://github.com/$REPO/releases/download/$TAG/$(basename "$IPK")",
  "ipkHash": {
    "sha256": "$SHA"
  }
}
EOF
echo "$OUT"
