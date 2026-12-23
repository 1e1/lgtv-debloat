#!/bin/sh
# Static checks on the repository: syntax, and nothing private about to be published.
#
#   usage: scripts/check.sh
#
# The privacy scan looks for what must never reach a public repo: private network addresses,
# home-directory paths, e-mail addresses, and leftovers of tool markup. Put your own terms (one
# extended regex per line: device names, app ids, hostnames…) in .private-terms at the repo root;
# that file is git-ignored and is scanned for as well.
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || exit 1
fail=0
note() { echo "check: $*"; fail=1; }

# --- syntax -------------------------------------------------------------------------------------
for f in scripts/*.sh flavors/*/*.sh tests/*/*.sh; do [ -f "$f" ] && { sh -n "$f" 2>/dev/null || note "shell syntax: $f"; }; done
for f in flavors/*/flavor.env app.env; do [ -f "$f" ] && { sh -n "$f" 2>/dev/null || note "env syntax: $f"; }; done
if command -v node >/dev/null 2>&1; then
  for f in launcher/editor-server.js flavors/*/platform.js tests/*/*.js; do [ -f "$f" ] && { node --check "$f" 2>/dev/null || note "js syntax: $f"; }; done
else echo "check: node not found, JS syntax not checked"; fi
if command -v python3 >/dev/null 2>&1; then
  for f in launcher/home.example.json; do python3 -c "import json,sys;json.load(open(sys.argv[1]))" "$f" 2>/dev/null || note "json: $f"; done
  for f in tests/*/*.py; do [ -f "$f" ] && { python3 -m py_compile "$f" 2>/dev/null || note "python syntax: $f"; }; done
fi

# --- nothing private --------------------------------------------------------------------------------
LIST="$(mktemp)"; HITS="$(mktemp)"; trap 'rm -f "$LIST" "$HITS" "$HITS.2"' EXIT
# every file git would publish (tracked, or new and not ignored), minus binaries and this script,
# which has to spell out the very patterns it looks for
{ git ls-files; git ls-files --others --exclude-standard; } 2>/dev/null | sort -u \
  | grep -vE '\.(png|jpg)$|\.min\.js$|^scripts/check\.sh$' > "$LIST"
[ -s "$LIST" ] || note "no file to scan (not a git repository?)"
scan() {                                   # scan <label> <extended regex> [exclusion regex]
  : > "$HITS"
  while IFS= read -r f; do
    if [ -f "$f" ]; then grep -nIE -- "$2" "$f" /dev/null >> "$HITS" 2>/dev/null; fi
  done < "$LIST"
  if [ -n "${3:-}" ]; then grep -vE -- "$3" "$HITS" > "$HITS.2"; mv "$HITS.2" "$HITS"; fi
  if [ -s "$HITS" ]; then note "$1:"; cut -c1-160 "$HITS" | sed 's/^/    /'; fi
}
# 192.168.1.x is the documented example range; anything else private is a real device
scan "private network address" '(^|[^0-9])(10\.[0-9]+\.[0-9]+\.[0-9]+|172\.(1[6-9]|2[0-9]|3[01])\.[0-9]+\.[0-9]+|192\.168\.[0-9]+\.[0-9]+)' '192\.168\.1\.[0-9]+'
scan "home-directory path" '(/Users/|/home/)[A-Za-z0-9._-]+' '/home/root'
scan "e-mail address" '[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[a-z]{2,}'
scan "tool markup leftover" '</content>|</invoke>|antml:'
scan "unfinished placeholder" 'TODO-REPLACE|<owner>'
if [ -f .private-terms ]; then
  while IFS= read -r term; do
    case "$term" in ''|'#'*) continue ;; esac
    scan "private term /$term/" "$term"
  done < .private-terms
else echo "check: no .private-terms file (optional local list of terms that must not be published)"; fi

[ "$fail" -eq 0 ] && echo "check: ok"
exit "$fail"
