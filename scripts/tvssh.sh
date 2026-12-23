#!/bin/sh
# Dev Mode access shell to the LG TV (prisoner account).
D="$(cd "$(dirname "$0")" && pwd)"
HOST="${TV_HOST:?set TV_HOST to your TV IP, e.g. export TV_HOST=192.168.1.50}"
exec ssh -i "$D/webos_rsa" -p 9922 \
  -o UserKnownHostsFile="$D/known_hosts" \
  -o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedKeyTypes=+ssh-rsa \
  -o StrictHostKeyChecking=accept-new -o BatchMode=yes -o ConnectTimeout=8 \
  prisoner@$HOST "$@"
