#!/usr/bin/env bash
# Where a username/handle is registered, from the WhatsMyName site list (one GET per site).
# Usage: username_check.sh <handle> [--cat CATEGORY] [--out DIR]
# CATEGORY is a WhatsMyName category (social, coding, gaming, finance, business, ...).
# A hit means an account with that handle exists, not that it belongs to the subject: the caller
# confirms each one (same avatar, bio, links to a confirmed site) before reporting it as theirs.
# Sites that need a POST body are skipped. The list is cached in ~/.recon and refreshed weekly.
# Writes found.tsv (site, category, url), unclear.tsv (blocked/rate-limited/timeout), status.txt.
set -u
H=""; CAT=""; OUT=""
while [ $# -gt 0 ]; do case "$1" in
  --cat) CAT="$2"; shift;; --out) OUT="$2"; shift;; *) H="$1";; esac; shift; done
H="${H#@}"
[[ "$H" =~ ^[A-Za-z0-9._-]{1,64}$ ]] || { echo "usage: $0 <handle> [--cat CATEGORY] [--out DIR]"; exit 1; }
command -v jq >/dev/null || { echo "sites: NOT RUN (jq missing)"; exit 0; }
CACHE="$HOME/.recon"; mkdir -p "$CACHE"; WMN="$CACHE/wmn-data.json"
if [ ! -s "$WMN" ] || [ -n "$(find "$WMN" -mtime +7 2>/dev/null)" ]; then
  curl -s -m 30 -o "$WMN.tmp" https://raw.githubusercontent.com/WebBreacher/WhatsMyName/main/wmn-data.json \
    && jq -e '.sites|length>0' "$WMN.tmp" >/dev/null 2>&1 && mv "$WMN.tmp" "$WMN"
  rm -f "$WMN.tmp"
fi
OUT="${OUT:-username_${H}}"; mkdir -p "$OUT"; cd "$OUT" || exit 1
[ -s "$WMN" ] || { echo "sites: NOT RUN (WhatsMyName list unreachable)" > status.txt; cat status.txt; exit 0; }

# One record per site, fields joined by \x1f (not IFS whitespace, so empty fields survive `read`).
# Strings are base64 so quotes, tabs and newlines in match strings or headers pass through intact.
jq -r --arg c "$CAT" '.sites[] | select(.post_body == null and .valid != false) | select($c == "" or .cat == $c)
  | [.name, .cat, .uri_check, (.uri_pretty // .uri_check), (.e_code|tostring), (.e_string // "" | @base64),
     (.m_code|tostring), ((.headers // {}) | to_entries | map("\(.key): \(.value)") | join("\n") | @base64),
     (.strip_bad_char // "")] | join("\u001f")' "$WMN" > sites.txt
N=$(grep -c . sites.txt)
[ "$N" -gt 0 ] || { echo "sites: NOT RUN (no sites match category '$CAT')" > status.txt; cat status.txt; exit 0; }

printf 'YQ==' | base64 -d >/dev/null 2>&1 && B64D="base64 -d" || B64D="base64 -D"
check(){ IFS=$'\x1f' read -r name cat uri pretty ecode estr mcode hdrs strip <<< "$1"
  h="$HANDLE"; [ -n "$strip" ] && h=$(printf '%s' "$h" | tr -d "$strip")
  url="${uri//\{account\}/$h}"; purl="${pretty//\{account\}/$h}"
  args=(); if [ -n "$hdrs" ]; then
    while IFS= read -r l; do [ -n "$l" ] && args+=(-H "$l"); done < <(printf '%s' "$hdrs" | $B64D); fi
  tmp=$(mktemp)
  code=$(curl -s -m 12 -L --max-redirs 3 -A "$UA" ${args[@]+"${args[@]}"} -o "$tmp" -w '%{http_code}' "$url" 2>/dev/null)
  es=$(printf '%s' "$estr" | $B64D)
  if [ "$code" = "$ecode" ] && grep -qF -- "$es" "$tmp"; then
    printf 'found\t%s\t%s\t%s\n' "$name" "$cat" "$purl"
  elif [ "$code" = 000 ] || [ "$code" = 429 ] || { [ "$code" = 403 ] && [ "$mcode" != 403 ]; }; then
    printf 'unclear\t%s\t%s\t%s\tHTTP %s\n' "$name" "$cat" "$purl" "$code"
  fi
  rm -f "$tmp"; }
export -f check; export HANDLE="$H" UA="Mozilla/5.0 (recon-passive/1.0)" B64D
tr '\n' '\0' < sites.txt | xargs -0 -n 1 -P 20 bash -c 'check "$1"' _ > results.tsv
grep '^found' results.tsv | cut -f2- | sort > found.tsv
grep '^unclear' results.tsv | cut -f2- | sort > unclear.tsv
echo "sites: OK ($N checked${CAT:+, category $CAT}; $(grep -c . found.tsv) found, $(grep -c . unclear.tsv) unclear)" > status.txt
echo "== $H: handle exists on $(grep -c . found.tsv) of $N sites (existence only; confirm each belongs to the subject)"
cat status.txt; echo "-- found (site, category, url)"; cat found.tsv
[ -s unclear.tsv ] && { echo "-- unclear (blocked, rate-limited or timed out)"; cat unclear.tsv; }
echo "Output dir: $(pwd)"
