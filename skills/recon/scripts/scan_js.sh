#!/usr/bin/env bash
# Usage: scan_js.sh <domain>   Downloads first-party JS from the home page, flags source maps, scans for secrets.
D="$1"; SD="$(cd "$(dirname "$0")" && pwd)"; mkdir -p js; : > js_map.txt
curl -s -m 12 -L "https://$D" | grep -oE "<script[^>]*src=[\"'][^\"']+" | sed -E "s/.*src=[\"']//" | sort -u | head -40 > js_srcs.txt
n=0
while read -r s; do
  case "$s" in //*) u="https:$s";; http*) u="$s";; /*) u="https://$D$s";; *) u="https://$D/$s";; esac
  host=$(echo "$u" | awk -F/ '{print $3}' | sed 's/:.*//')
  echo "$host" | grep -Eq "(^|\.)${D//./\\.}\$" || continue
  f="js/$(echo "$u" | md5sum | cut -c1-10).js"; curl -s -m 15 -L "$u" -o "$f"; echo "$u $f" >> js_map.txt
  [ "$(curl -s -m 8 -L "${u%%\?*}.map" | head -c1)" = "{" ] && echo "[MED] Source map publicly reachable: ${u%%\?*}.map (exposes original source)"
  n=$((n+1)); [ $n -ge 15 ] && break
done < js_srcs.txt
bash "$SD/scan_secrets.sh" js
