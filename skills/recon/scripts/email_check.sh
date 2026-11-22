#!/usr/bin/env bash
# Exposure check for one email address. Usage: email_check.sh <email> [--out DIR]
# Third-party lookups only: no mail is sent and the address's mail server is never contacted.
# - domain: MX provider, and whether SPF/DMARC stop others from sending as this address
#   (skipped for freemail, whose posture is the provider's)
# - breaches: LeakCheck public API (breach names and the field types exposed, never values) and
#   HIBP breachedaccount when HIBP_API_KEY is set
# - gravatar: a public avatar/profile tied to the address
# Writes findings.txt (severity-tagged), breaches.tsv (provider, breach, date), status.txt.
set -u
E=""; OUT=""
while [ $# -gt 0 ]; do case "$1" in --out) OUT="$2"; shift;; *) E="$1";; esac; shift; done
E=$(printf '%s' "$E" | tr 'A-Z' 'a-z' | sed -E 's/^mailto://; s/^ +| +$//g')
[[ "$E" =~ ^[a-z0-9._%+-]+@([a-z0-9-]+\.)+[a-z]{2,}$ ]] || { echo "usage: $0 <email> [--out DIR]"; exit 1; }
DOM="${E#*@}"; QE=$(printf '%s' "$E" | sed 's/+/%2B/g')
OUT="${OUT:-email_$(printf '%s' "$E" | tr '@.+' '___')}"; mkdir -p "$OUT"; cd "$OUT" || exit 1
: > findings.txt; : > status.txt; : > breaches.tsv
UA="recon-passive/1.0"; CURL="curl -s -m 12 -A $UA"
add(){ echo "[$1] $2" >> findings.txt; }
st(){ echo "$1: $2" >> status.txt; }
command -v jq >/dev/null && HAVE_JQ=1 || HAVE_JQ=0

# --- domain ------------------------------------------------------------------
FREEMAIL='^(gmail|googlemail|outlook|hotmail|live|msn|yahoo|ymail|icloud|me|mac|aol|proton|protonmail|pm|gmx|web|mail|yandex|zoho|fastmail|tutanota|tuta|hey)\.'
if ! command -v dig >/dev/null; then st domain "NOT RUN (dig missing)"
elif [ -z "$(dig +time=3 +tries=1 +short NS com)" ]; then st domain "NOT RUN (no DNS egress)"
else
  mx=$(dig +short MX "$DOM" | sort -n | awk '{print $2}' | sed 's/\.$//' | grep -v '^$' | head -3 | paste -sd, -)
  case "$mx" in
    "") prov=none;; *google.com*|*googlemail.com*) prov="Google";; *outlook.com*) prov="Microsoft 365/Outlook";;
    *proton*) prov="Proton";; *zoho*) prov="Zoho";; *yahoodns*) prov="Yahoo";; *icloud.com*) prov="iCloud";;
    *mimecast*) prov="Mimecast gateway";; *pphosted*|*ppe-hosted*) prov="Proofpoint gateway";; *) prov="other or self-hosted";; esac
  echo "mx: ${mx:--} ($prov)" > domain.txt
  [ -z "$mx" ] && add MED "$DOM has no MX record: $E cannot receive mail (typo, dead domain, or a domain someone else could register)"
  if printf '%s' "$DOM" | grep -Eq "$FREEMAIL"; then
    echo "freemail: yes (sender posture is the provider's)" >> domain.txt
  else
    spf=$(dig +short TXT "$DOM" | tr -d '"' | grep -i '^v=spf1'); dm=$(dig +short TXT "_dmarc.$DOM" | tr -d '"' | grep -i '^v=DMARC1')
    p=$(printf '%s' "$dm" | grep -oi 'p=[a-z]*' | head -1 | cut -d= -f2 | tr 'A-Z' 'a-z')
    printf 'spf: %s\ndmarc: %s\n' "${spf:--}" "${dm:--}" >> domain.txt
    if [ -z "$dm" ] || [ "$p" = none ]; then
      [ -z "$dm" ] && why="missing" || why="p=none"
      add MED "$DOM: DMARC $why, so others can send mail as $E. Run passive_recon.sh $DOM for the full domain review"; fi
    [ -z "$spf" ] && add LOW "$DOM: no SPF record"
  fi
  st domain "OK ($prov)"
fi

# --- breaches ----------------------------------------------------------------
if [ $HAVE_JQ = 0 ]; then st leakcheck "NOT RUN (jq missing)"
else
  lj=$($CURL "https://leakcheck.io/api/public?check=$QE")
  if printf '%s' "$lj" | jq -e '.success == true' >/dev/null 2>&1; then
    n=$(printf '%s' "$lj" | jq -r '.found // 0'); fields=$(printf '%s' "$lj" | jq -r '.fields // [] | join(",")')
    printf '%s' "$lj" | jq -r '.sources // [] | .[] | ["leakcheck", .name, (if (.date // "") == "" then "-" else .date end)] | @tsv' >> breaches.tsv
    if printf ',%s,' "$fields" | grep -q ',password,'; then
      add HIGH "$E is in $n breach records that include passwords (LeakCheck; breaches.tsv): change every reused password and enable MFA"
    else add MED "$E is in $n breach records (LeakCheck; fields exposed: $fields)"; fi
    st leakcheck OK
  elif printf '%s' "$lj" | jq -e '.error == "Not found"' >/dev/null 2>&1; then st leakcheck "OK (not found)"
  else st leakcheck "NOT RUN (unreachable or rate-limited)"; fi
fi
if [ -z "${HIBP_API_KEY:-}" ]; then st hibp "SKIPPED (set HIBP_API_KEY, or check https://haveibeenpwned.com by hand)"
elif [ $HAVE_JQ = 1 ]; then
  code=$(curl -s -m 12 -A "$UA" -H "hibp-api-key: $HIBP_API_KEY" -o hibp.json -w '%{http_code}' \
    "https://haveibeenpwned.com/api/v3/breachedaccount/$QE?truncateResponse=false")
  case "$code" in
    200) jq -r '.[] | ["hibp", .Name, .BreachDate] | @tsv' hibp.json >> breaches.tsv
      pw=$(jq -r '[.[] | select(.DataClasses | index("Passwords")) | .Name] | join(", ")' hibp.json)
      add "$([ -n "$pw" ] && echo HIGH || echo MED)" "$E is in $(jq length hibp.json) HIBP breaches${pw:+ (passwords exposed in: $pw)}"
      st hibp OK;;
    404) st hibp "OK (not found)";;
    *) st hibp "NOT RUN (HTTP $code)";;
  esac
fi

# --- gravatar ----------------------------------------------------------------
gh=$(printf '%s' "$E" | shasum -a 256 | cut -c1-64)
case "$($CURL -o /dev/null -w '%{http_code}' "https://gravatar.com/avatar/$gh?d=404")" in
  200) add INFO "Public Gravatar tied to $E: https://gravatar.com/avatar/$gh (profile may list name, links, other accounts)"; st gravatar OK;;
  404) st gravatar "OK (none)";;
  *) st gravatar "NOT RUN (unreachable)";;
esac

sort -u -o findings.txt findings.txt
echo "== $E"; cat status.txt; echo "-- domain"; cat domain.txt 2>/dev/null
echo "-- findings"; cat findings.txt; [ -s breaches.tsv ] && { echo "-- breaches (provider, breach, date)"; cat breaches.tsv; }
echo "Output dir: $(pwd)"
