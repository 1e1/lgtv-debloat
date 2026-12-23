#!/bin/sh
# Re-establishes Dev Mode SSH access to the LG TV: downloads the key from the key server and decrypts it.
# Prerequisites on the TV: Developer Mode active + Key Server ON.
# Usage: PASSPHRASE=XXXXXX ./connect.sh   (6-char passphrase shown in the Developer Mode app)
set -e
D="$(cd "$(dirname "$0")" && pwd)"
HOST="${TV_HOST:?set TV_HOST to your TV IP, e.g. export TV_HOST=192.168.1.50}"
: "${PASSPHRASE:?Provide the Dev Mode passphrase: PASSPHRASE=XXXXXX ./connect.sh}"
curl -s -m 10 -o "$D/webos_rsa" "http://$HOST:9991/webos_rsa"
chmod 600 "$D/webos_rsa"
ssh-keygen -p -f "$D/webos_rsa" -P "$PASSPHRASE" -N "" >/dev/null
echo "Key ready: $D/webos_rsa"
"$D/tvssh.sh" 'id; echo "webOS:"; grep webos_release /var/run/nyx/os_info.json' 2>/dev/null | grep -v post-quantum
