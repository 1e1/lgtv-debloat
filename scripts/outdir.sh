#!/bin/sh
# Where the IPK of one flavor is written.
#
#   usage: scripts/outdir.sh <flavor>        prints dist, or build/unpublished
#
# dist/ is exactly what a release publishes. A flavor whose flavor.env says FLAVOR_PUBLISH=no is
# built and tested like the others, but its IPK stays under build/ and gets no manifest: that is
# for a flavor that has not run on a TV yet.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FLAVOR="${1:?usage: outdir.sh <flavor>}"
FLAVOR_PUBLISH=yes
. "$ROOT/flavors/$FLAVOR/flavor.env"
if [ "$FLAVOR_PUBLISH" = no ]; then echo build/unpublished; else echo dist; fi
