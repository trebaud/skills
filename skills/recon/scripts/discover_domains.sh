#!/usr/bin/env bash
# Candidate domains for a company or person name. Usage:
#   discover_domains.sh "<name>" [--person] [--no-http] [--out DIR]
# Guesses domains from the name (legal suffixes stripped; person mode adds first/last-name forms),
# resolves NS/A/MX, and for registered ones fetches the home page title and final host after
# redirects (one GET each; --no-http skips it). Guesses are NOT ownership evidence: the caller
# confirms each domain with independent sources before scanning it.
# Writes candidates.tsv: domain, source, NS, A, MX, final_host, title, title_match, note
# (note flags parking/for-sale nameservers and cross-domain redirects).
set -u
NAME=""; PERSON=0; HTTP=1; OUT=""
while [ $# -gt 0 ]; do case "$1" in
  --person) PERSON=1;; --no-http) HTTP=0;; --out) OUT="$2"; shift;; *) NAME="$NAME $1";; esac; shift; done
NAME=$(printf '%s' "$NAME" | sed -E 's/^ +| +$//g')
[ -n "$NAME" ] || { echo "usage: $0 \"<name>\" [--person] [--no-http] [--out DIR]"; exit 1; }
norm=$(printf '%s' "$NAME" | iconv -f utf-8 -t ascii//TRANSLIT 2>/dev/null || printf '%s' "$NAME")
norm=$(printf '%s' "$norm" | tr 'A-Z' 'a-z' | sed -E "s/&/ and /g; s/['\`^\"~]//g; s/[^a-z0-9]+/ /g; s/^ +| +$//g")
SLUG=$(printf '%s' "$norm" | tr -d ' ')
OUT="${OUT:-discover_${SLUG}}"; mkdir -p "$OUT"; cd "$OUT" || exit 1
command -v dig >/dev/null || { echo "discover: dig missing" > status.txt; cat status.txt; exit 0; }
# a DNS name that always resolves, to tell "no DNS egress" from "nothing registered"
[ -n "$(dig +time=3 +tries=1 +short NS com)" ] || { echo "dns: NOT RUN (no DNS egress)" > status.txt; cat status.txt; exit 0; }
: > status.txt

# --- labels ------------------------------------------------------------------
j(){ local IFS="$1"; shift; echo "$*"; }   # join words with a separator
if [ $PERSON = 0 ]; then
  core=$(printf ' %s ' "$norm" | sed -E 's/ (inc|incorporated|ltd|limited|llc|llp|plc|corp|corporation|co|company|gmbh|ag|sa|sas|sarl|srl|spa|bv|nv|ab|as|oy|oyj|pty|kk|group|holdings?|the) / /g; s/^ +| +$//g')
  [ -n "$core" ] || core="$norm"; w=($core)
  base=$(j '' "${w[@]}"); labels=("$SLUG" "$base" "$(j - "${w[@]}")")
  [ ${#w[@]} -gt 1 ] && [ ${#w[0]} -ge 4 ] && labels+=("${w[0]}")
  [ ${#w[@]} -gt 1 ] && labels+=("$(for x in "${w[@]}"; do printf '%s' "${x:0:1}"; done)")
  for x in get try use join; do labels+=("$x$base"); done
  for x in hq app; do labels+=("$base$x"); done
  TLDS="com net org io co ai app dev xyz info biz me"
else
  w=($norm); f="${w[0]}"; l="${w[${#w[@]}-1]}"; base="$SLUG"
  labels=("$SLUG" "$(j - "${w[@]}")" "$f$l" "$f-$l" "$l$f" "${f:0:1}$l" "$f${l:0:1}" "$l")
  TLDS="com net org io me dev co info xyz blog"
fi
printf '%s\n' "${labels[@]}" | grep -E '^[a-z0-9]([a-z0-9-]*[a-z0-9])?$' | awk 'length($0)>1 && !s[$0]++' > labels.txt
while read -r lb; do for t in $TLDS; do printf '%s.%s\n' "$lb" "$t"; done; done < labels.txt > guesses.txt

# --- resolve + light HTTP ----------------------------------------------------
probe(){ d="$1"; http="$2"; slug="$3"
  ns=$(dig +time=3 +tries=1 +short NS "$d" | sed 's/\.$//' | head -2 | paste -sd, -)
  a=$(dig +time=3 +tries=1 +short A "$d" | grep -E '^[0-9.]+$' | head -2 | paste -sd, -)
  [ -z "$ns$a" ] && return
  mx=$(dig +time=3 +tries=1 +short MX "$d" | awk '{print $2}' | sed 's/\.$//' | grep -v '^$' | head -2 | paste -sd, -)
  fh="-"; title="-"
  if [ "$http" = 1 ] && [ -n "$a" ]; then
    tmp=$(mktemp)
    eff=$(curl -s -m 10 -L --max-redirs 4 -A recon-passive/1.0 -o "$tmp" -w '%{url_effective}' "https://$d" 2>/dev/null) \
      || eff=$(curl -s -m 10 -L --max-redirs 4 -A recon-passive/1.0 -o "$tmp" -w '%{url_effective}' "http://$d" 2>/dev/null)
    [ -n "$eff" ] && fh=$(printf '%s' "$eff" | sed -E 's#^https?://##; s#[/:?].*$##')
    title=$(head -c 200000 "$tmp" | tr '\n\r\t' '   ' | grep -oiE '<title[^>]*>[^<]{1,150}' | head -1 | sed -E 's/<title[^>]*>//I; s/^ +| +$//g')
    rm -f "$tmp"; [ -n "$title" ] || title="-"
  fi
  tm=no; printf '%s' "$title" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9' | grep -q "$slug" && tm=yes
  note=""
  printf '%s' "$ns" | grep -Eqi "$PARK" && note="parked/for-sale NS"
  [ "$fh" != "-" ] && [ "${fh#www.}" != "$d" ] && note="${note:+$note; }redirects to $fh"
  printf '%s\tguess\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$d" "${ns:--}" "${a:--}" "${mx:--}" "$fh" "$title" "$tm" "${note:--}"; }
export -f probe
export PARK='afternic|dan\.com|sedoparking|bodis|parkingcrew|above\.com|domaincontrol\.com.*park|parklogic|uniregistrymarket|hugedomains|namebrightdns|dnsowl|undeveloped|domainmarket|4-sale|for-sale|domainrecover|parity\.domains|dns-parking|parkingcrew|smartname'
{ printf 'domain\tsource\tns\ta\tmx\tfinal_host\ttitle\ttitle_match\tnote\n'
  xargs -P 15 -I{} bash -c 'probe "$1" "$2" "$3"' _ {} "$HTTP" "$base" < guesses.txt | sort; } > candidates.tsv
n=$(($(wc -l < candidates.tsv) - 1))
echo "guesses: OK ($(wc -l < guesses.txt | tr -d " ") tried, $n registered)" >> status.txt
[ $HTTP = 1 ] && echo "http_titles: OK" >> status.txt || echo "http_titles: SKIPPED (--no-http)" >> status.txt
echo "== $NAME: $n registered candidates (guesses only; confirm ownership before scanning)"
cat status.txt; echo "-- candidates"; column -t -s$'\t' candidates.tsv 2>/dev/null || cat candidates.tsv
echo "Output dir: $(pwd)"
