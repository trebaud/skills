#!/usr/bin/env bash
# Usage: scan_secrets.sh <dir>   Prints severity-tagged findings with values redacted.
dir="${1:-.}"; SD="$(cd "$(dirname "$0")" && pwd)"; PAT="$SD/patterns/secrets.json"
# gf reads patterns from the passwd-entry home, not $HOME
# (getent does not exist on macOS: fall back to $HOME, and use grep unless gf actually has the pattern)
GH="$(getent passwd "$(id -u)" 2>/dev/null | cut -d: -f6)"; GH="${GH:-$HOME}"
mkdir -p "$GH/.gf" 2>/dev/null; cp "$PAT" "$GH/.gf/secrets.json" 2>/dev/null
if command -v gf >/dev/null && gf -list 2>/dev/null | grep -qx secrets; then
  hits=$(find "$dir" -type f | while read -r f; do gf secrets "$f" </dev/null 2>/dev/null; done)
else
  rx=$(jq -r '.patterns|join("|")' "$PAT" 2>/dev/null); hits=$([ -n "$rx" ] && grep -rHnoE "$rx" "$dir" 2>/dev/null)
fi
[ -z "$hits" ] && exit 0
echo "$hits" | sort -u | while IFS= read -r line; do
  f=${line%%:*}; rest=${line#*:}; ln=${rest%%:*}; val=${rest#*:}
  src=$(grep -F " $f" js_map.txt 2>/dev/null | head -1 | cut -d' ' -f1); src=${src:-$f}
  red="${val:0:6}…[redacted]"
  case "$val" in AIza*) echo "[MED] Google API key in client code at $src:$ln ($red); verify referrer/API restrictions";;
    *) echo "[HIGH] Possible secret in $src:$ln ($red); rotate if real";; esac
done
