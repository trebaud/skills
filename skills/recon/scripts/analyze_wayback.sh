#!/usr/bin/env bash
# Usage: [VERIFY=1] analyze_wayback.sh <urls_file> <domain>
# Reads archived URLs; with VERIFY=1 sends one GET per flagged URL (max 30) to see if it is still live.
# Prints severity-tagged findings.
U="$1"; D="$2"; [ -s "$U" ] || exit 0
SENS='\.(env|sql|bak|backup|old|orig|zip|tar|tgz|gz|7z|rar|log|conf|config|ini|pem|key|p12|pfx|swp|htpasswd|npmrc)(\?|$)|/\.(git|svn|ds_store)|wp-config|phpinfo|id_rsa'
PARAM='[?&](api[_-]?key|apikey|access[_-]?token|token|secret|password|passwd|pwd|auth|session(id)?|sig|signature|jwt|key)=[^&]{6,}'
INTR='/(admin|internal|staging|debug|console|phpmyadmin|actuator|swagger|graphql|api-docs|backup|private)(/|\?|$)'
sort -u "$U" > wayback_unique.txt
grep -Ei "$SENS" wayback_unique.txt | head -200 > archived_sensitive.txt
grep -Ei "$PARAM" wayback_unique.txt | sed -E 's/(=)[^&]*/\1[redacted]/g' | sort -u | head -200 > archived_secret_params.txt
grep -Ei "$INTR" wayback_unique.txt | head -200 > archived_interesting_paths.txt
awk -F/ '{print $3}' wayback_unique.txt | sed 's/:.*//' | sort -u > wayback_hosts.txt
c=$(grep -c . archived_secret_params.txt); [ "$c" -gt 0 ] && echo "[MED] $c archived URLs carry secret-like query params (redacted list: archived_secret_params.txt); rotate/invalidate if real and stop putting secrets in URLs"
c=$(grep -c . archived_interesting_paths.txt); [ "$c" -gt 0 ] && echo "[INFO] $c archived URLs hit admin/internal/docs-style paths (archived_interesting_paths.txt); confirm each is protected"
c=$(grep -c . archived_sensitive.txt); [ "$c" -gt 0 ] && echo "[INFO] $c archived URLs look like sensitive files (archived_sensitive.txt); the archive only proves they existed once (still-live ones are reported separately when requests are enabled)"
if [ "${VERIFY:-0}" = 1 ] && [ -s archived_sensitive.txt ]; then
  head -30 archived_sensitive.txt | while read -r u; do
    code=$(curl -s -m 8 -o /dev/null -w '%{http_code}' "$u" 2>/dev/null)
    [ "$code" = 200 ] && echo "[MED] Archived sensitive-looking URL still returns 200: ${u%%\?*}"
  done
fi
exit 0
