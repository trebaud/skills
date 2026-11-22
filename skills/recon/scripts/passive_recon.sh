#!/usr/bin/env bash
# Passive recon for a domain. Usage: ./passive_recon.sh <domain> [--no-http] [--out DIR]
# Scope: passive and low-touch. Public data sources (CT logs, web archive), DNS lookups, and a
# few plain GETs a visitor could make: home page, first-party JS, security.txt, response headers,
# ports 80/443 liveness (httprobe) and a short fixed list of well-known paths. No wordlist
# brute-forcing, other ports, fuzzing or logins. --no-http disables all requests to the target.
# --browser: if the home page serves a bot challenge, repeat the page/JS/security.txt/well-known
# GETs from a visible Chrome window via scripts/browser_fetch.js (needs node + Playwright).
# Subdomain sources (union, deduped; each reports its own status): crt.sh + certspotter
# (certificate logs), assetfinder (non-certificate public sources), waybackurls (hosts seen in
# the web archive), subfinder (optional, only if already installed), VirusTotal (optional, VT_API_KEY).
# Third-party intel (no packets to the target): Shodan InternetDB per resolved IP (ports, CVEs),
# HIBP breaches of the domain's own service, Hunter email pattern/count (optional, HUNTER_API_KEY).
# Home-page tracking IDs (GTM/GA/AdSense) go to tracking_ids.txt for sister-site discovery.
# Lookalikes: dnstwist if installed, else scripts/lookalikes_fallback.sh (smaller built-in generator).
# Company/person names are not accepted here: run scripts/discover_domains.sh first (emails: email_check.sh, handles: username_check.sh).
# Writes findings.txt (severity-tagged) plus raw evidence files. Never fails hard:
# every step reports "NOT RUN" in status.txt if its data source is unreachable.
set -u
SD="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; export PATH="$PATH:${RECON_BIN:-$HOME/.recon/bin}"
D=""; HTTP=1; OUT=""; BROWSER=0
while [ $# -gt 0 ]; do case "$1" in
  --no-http) HTTP=0;; --browser) BROWSER=1;; --out) OUT="$2"; shift;; *) D="$1";; esac; shift; done
D=$(printf '%s' "$D" | tr 'A-Z' 'a-z' | sed -E 's#^https?://##; s#/.*$##')
[[ "$D" =~ ^([a-z0-9-]+\.)+[a-z]{2,}$ ]] || { echo "usage: $0 <domain> [--no-http] [--browser] [--out DIR]"
  echo "Not a domain? Company or person name: $SD/discover_domains.sh \"<name>\" [--person] first."
  echo "Email: $SD/email_check.sh <email>. Username: $SD/username_check.sh <handle>"; exit 1; }
OUT="${OUT:-recon_${D}}"; mkdir -p "$OUT"; cd "$OUT" || exit 1
: > findings.txt; : > status.txt
UA="recon-passive/1.0"; CURL="curl -s -m 12 -A $UA"
add(){ echo "[$1] $2" >> findings.txt; }
st(){ echo "$1: $2" >> status.txt; }

# --- dependencies -----------------------------------------------------------
need=""; command -v dig >/dev/null || need="$need dnsutils"; command -v jq >/dev/null || need="$need jq"
if [ -n "$need" ]; then
  (apt-get update -qq && apt-get install -y -qq $need) >/dev/null 2>&1 || \
  (sudo apt-get update -qq && sudo apt-get install -y -qq $need) >/dev/null 2>&1
fi
bash "$SD/install_tools.sh"   # assetfinder, waybackurls, httprobe, anew, gf
command -v dig >/dev/null && HAVE_DIG=1 || { HAVE_DIG=0; st dns "NOT RUN (dig missing)"; }
# connectivity probes: never report "missing" findings when the network is simply blocked
if [ $HAVE_DIG = 1 ] && [ -z "$(dig +time=3 +tries=1 +short NS "$D")" ]; then
  HAVE_DIG=0; st dns "NOT RUN (no DNS egress or domain has no NS); DNS/email/lookalike checks skipped"; fi
if [ $HTTP = 1 ] && [ "$($CURL -o /dev/null -w '%{http_code}' "https://$D")" = 000 ]; then
  HTTP=0; st http "NOT RUN (no HTTPS egress to $D)"; fi
command -v jq  >/dev/null && HAVE_JQ=1  || { HAVE_JQ=0;  st ct_parse "NOT RUN (jq missing)"; }

# --- 1. subdomains (passive) -------------------------------------------------
: > subs_raw.txt
if [ $HAVE_JQ = 1 ]; then
  for try in 1 2 3; do
    $CURL "https://crt.sh/?q=%25.${D}&output=json" | jq -r '.[].name_value' 2>/dev/null >> subs_raw.txt && [ -s subs_raw.txt ] && break; sleep 3
  done
  [ -s subs_raw.txt ] && st crtsh OK || st crtsh "NOT RUN or empty (blocked/rate-limited)"
  n=$(wc -l < subs_raw.txt)
  $CURL "https://api.certspotter.com/v1/issuances?domain=${D}&include_subdomains=true&expand=dns_names" \
    | jq -r '.[].dns_names[]?' 2>/dev/null >> subs_raw.txt
  [ "$(wc -l < subs_raw.txt)" -gt "$n" ] && st certspotter OK || st certspotter "NOT RUN or empty"
fi
if command -v assetfinder >/dev/null; then
  n=$(wc -l < subs_raw.txt); timeout 180 assetfinder --subs-only "$D" 2>/dev/null >> subs_raw.txt
  [ "$(wc -l < subs_raw.txt)" -gt "$n" ] && st assetfinder OK || st assetfinder "NOT RUN or empty (sources unreachable)"
else st assetfinder "NOT RUN (not installed)"; fi
: > wayback_urls.txt
if command -v waybackurls >/dev/null; then
  echo "$D" | timeout 240 waybackurls 2>/dev/null > wayback_urls.txt
  [ -s wayback_urls.txt ] && { awk -F/ '{print $3}' wayback_urls.txt | sed 's/:.*//' >> subs_raw.txt; st waybackurls OK; } || st waybackurls "NOT RUN or empty (archive unreachable or no captures)"
else st waybackurls "NOT RUN (not installed)"; fi
# optional extra coverage (API-key sources); skipped unless already installed
if command -v subfinder >/dev/null; then
  n=$(wc -l < subs_raw.txt); subfinder -silent -d "$D" 2>/dev/null >> subs_raw.txt
  [ "$(wc -l < subs_raw.txt)" -gt "$n" ] && st subfinder OK || st subfinder "NOT RUN or empty"
else st subfinder "SKIPPED (optional, not installed)"; fi
if [ -n "${VT_API_KEY:-}" ] && [ $HAVE_JQ = 1 ]; then
  n=$(wc -l < subs_raw.txt)
  $CURL -H "x-apikey: $VT_API_KEY" "https://www.virustotal.com/api/v3/domains/$D/subdomains?limit=40" \
    | jq -r '.data[]?.id' 2>/dev/null >> subs_raw.txt
  [ "$(wc -l < subs_raw.txt)" -gt "$n" ] && st virustotal "OK (first 40 only)" || st virustotal "NOT RUN or empty"
else st virustotal "SKIPPED (optional, set VT_API_KEY)"; fi
tr 'A-Z' 'a-z' < subs_raw.txt | tr -d '\r' | sed 's/^\*\.//' | grep -E "(^|\.)${D//./\\.}\$" | sort -u > subs.txt
echo "$D" >> subs.txt; sort -u -o subs.txt subs.txt
NS=$(wc -l < subs.txt)
if command -v anew >/dev/null; then
  first=1; [ -f subs_known.txt ] && first=0
  newhosts=$(anew subs_known.txt < subs.txt)
  [ $first = 0 ] && [ -n "$newhosts" ] && echo "$newhosts" | while read -r h; do add INFO "New subdomain since last run: $h"; done
fi
[ "$NS" -le 1 ] && add INFO "Subdomain sources returned nothing (blocked or none public). Inventory incomplete."

# --- 2. resolve + dangling/takeover -----------------------------------------
resolve_one(){ h="$1"
  c=$(dig +short CNAME "$h" | head -1 | sed 's/\.$//')
  a=$(dig +short A "$h" | grep -E '^[0-9.]+$' | head -1)
  rc=$(dig "$h" A +noall +comments | grep -o 'status: [A-Z]*' | head -1 | cut -d' ' -f2)
  printf '%s\t%s\t%s\t%s\n' "$h" "${c:--}" "${a:--}" "${rc:--}"; }
export -f resolve_one
if [ $HAVE_DIG = 1 ]; then
  xargs -P 10 -I{} bash -c 'resolve_one "$1"' _ {} < subs.txt | sort > resolve.tsv
  # CNAME whose target does not resolve
  awk -F'\t' '$2!="-" && $3=="-"{print $1"\t"$2}' resolve.tsv > dangling_candidates.tsv
  PROV='s3[.-].*amazonaws\.com|cloudfront\.net|herokuapp\.com|herokudns\.com|github\.io|azurewebsites\.net|trafficmanager\.net|cloudapp\.(net|azure\.com)|blob\.core\.windows\.net|zendesk\.com|myshopify\.com|netlify\.app|vercel\.app|fastly\.net|readme\.io|ghost\.io|pantheonsite\.io|surge\.sh|bitbucket\.io|wpengine\.com|unbouncepages\.com|helpscoutdocs\.com|statuspage\.io|cargocollective\.com'
  FP='NoSuchBucket|specified bucket does not exist|There isn.t a GitHub Pages site|No such app|Repository not found|404 Web Site not found|Do you want to register|Sorry, this shop is currently unavailable|Fastly error: unknown domain|project not found'
  while IFS=$'\t' read -r h c; do
    if echo "$c" | grep -Eq "$PROV"; then add HIGH "Dangling CNAME to takeover-prone provider: $h -> $c (target does not resolve)"
    else add MED "Dangling CNAME: $h -> $c (target does not resolve; remove record)"; fi
  done < dangling_candidates.tsv
  # CNAME to takeover-prone provider that still resolves: fingerprint check
  if [ $HTTP = 1 ]; then
    awk -F'\t' '$2!="-" && $3!="-"{print $1"\t"$2}' resolve.tsv | grep -E "$PROV" | while IFS=$'\t' read -r h c; do
      body=$($CURL -L "https://$h" 2>/dev/null; $CURL -L "http://$h" 2>/dev/null)
      echo "$body" | grep -Eqi "$FP" && add HIGH "Takeover fingerprint on $h -> $c"
    done
  fi
  st resolve OK
fi

# --- 2b. third-party intel (queries public datasets; nothing is sent to the target) ---
PRIV='^(10\.|127\.|169\.254\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.|100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\.)'
if [ $HAVE_JQ = 1 ] && [ -s resolve.tsv ]; then
  awk -F'\t' '$3!="-"{print $3"\t"$1}' resolve.tsv | grep -E "$PRIV" | while IFS=$'\t' read -r ip h; do
    add LOW "$h resolves to private address $ip in public DNS (leaks internal addressing)"; done
  # one row per public IP with up to 3 of its hosts
  awk -F'\t' '$3!="-"{print $3"\t"$1}' resolve.tsv | grep -Ev "$PRIV" | sort \
    | awk -F'\t' '{if (c[$1]++ < 3) h[$1] = h[$1] ? h[$1] "," $2 : $2} END {for (i in h) print i "\t" h[i]}' | head -60 > ips.tsv
  : > internetdb.tsv; ok=0
  while IFS=$'\t' read -r ip hosts; do
    j=$($CURL "https://internetdb.shodan.io/$ip")
    printf '%s' "$j" | jq -e '.ip' >/dev/null 2>&1 || continue   # no data: {"detail": "No information available"}
    ok=1
    ports=$(printf '%s' "$j" | jq -r '.ports | map(tostring) | join(",")'); vulns=$(printf '%s' "$j" | jq -r '.vulns | join(",")')
    cdn=$(printf '%s' "$j" | jq -r '(.tags + .cpes) | join(" ")' | grep -Eio 'cdn|cloudflare|akamai|fastly|cloudfront' | head -1)
    printf '%s\t%s\t%s\t%s\t%s\n' "$ip" "$hosts" "${ports:--}" "${vulns:--}" "${cdn:--}" >> internetdb.tsv
    [ -n "$cdn" ] && continue   # CDN edge ports and banners describe the CDN, not the origin
    risky=$(printf '%s' "$ports" | tr ',' '\n' | grep -xE '21|23|445|1433|1521|2375|3306|3389|5432|5900|5984|6379|9200|11211|27017' | paste -sd, -)
    [ -n "$risky" ] && add MED "$ip ($hosts): Shodan InternetDB lists admin/database ports $risky open (third-party data, may be stale); confirm and firewall"
    [ -n "$vulns" ] && add MED "$ip ($hosts): Shodan InternetDB lists $(printf '%s' "$vulns" | tr ',' '\n' | grep -c .) CVEs inferred from banners ($(printf '%s' "$vulns" | cut -d, -f1-4)); unverified, check versions"
  done < ips.tsv
  [ $ok = 1 ] && st internetdb OK || st internetdb "NOT RUN or empty (unreachable or no data for these IPs)"
fi
if [ $HAVE_JQ = 1 ]; then
  hb=$($CURL "https://haveibeenpwned.com/api/v3/breaches?domain=$D")
  if printf '%s' "$hb" | jq -e 'type == "array"' >/dev/null 2>&1; then
    printf '%s' "$hb" | jq -r '.[] | "[INFO] Breach of this domain'"'"'s own service listed on HIBP: \(.Title) (\(.BreachDate), \(.PwnCount) accounts; data: \(.DataClasses | join(", ")))"' >> findings.txt
    st hibp_domain OK
  else st hibp_domain "NOT RUN (HIBP unreachable)"; fi
  if [ -n "${HUNTER_API_KEY:-}" ]; then
    hj=$($CURL "https://api.hunter.io/v2/domain-search?domain=$D&limit=10&api_key=$HUNTER_API_KEY")
    if printf '%s' "$hj" | jq -e '.data' >/dev/null 2>&1; then
      printf '%s' "$hj" | jq -r '"pattern: \(.data.pattern // "-")", "indexed_addresses: \(.meta.results // 0)", "accept_all: \(.data.accept_all // "-")",
        "departments (first page): \(.data.emails | group_by(.department // "unknown") | map("\(.[0].department // "unknown")=\(length)") | join(", "))"' > email_exposure.txt
      add INFO "Hunter indexes $(printf '%s' "$hj" | jq -r '.meta.results // 0') addresses at $D (pattern: $(printf '%s' "$hj" | jq -r '.data.pattern // "unknown"')); this is the public phishing target list (email_exposure.txt)"
      st hunter OK
    else st hunter "NOT RUN ($(printf '%s' "$hj" | jq -r '.errors[0].details // "unreachable"' 2>/dev/null))"; fi
  else st hunter "SKIPPED (optional, set HUNTER_API_KEY)"; fi
fi

# --- 3. email / DNS ----------------------------------------------------------
if [ $HAVE_DIG = 1 ]; then
  { echo "== NS"; dig +short NS "$D"; echo "== MX"; dig +short MX "$D"; echo "== TXT"; dig +short TXT "$D"
    echo "== DMARC"; dig +short TXT "_dmarc.$D"; echo "== MTA-STS"; dig +short TXT "_mta-sts.$D"
    echo "== TLS-RPT"; dig +short TXT "_smtp._tls.$D"; echo "== CAA"; dig +short CAA "$D"; echo "== DS"; dig +short DS "$D"; } > email_dns.txt
  MX=$(dig +short MX "$D")
  SPF=$(dig +short TXT "$D" | tr -d '"' | grep -i '^v=spf1')
  DM=$(dig +short TXT "_dmarc.$D" | tr -d '"' | grep -i '^v=DMARC1')
  if [ -n "$MX" ] || [ -n "$SPF" ]; then
    [ -z "$SPF" ] && add MED "No SPF record" || {
      echo "$SPF" | grep -Eq '\+all|\?all' && add HIGH "SPF too permissive: $SPF"
      echo "$SPF" | grep -q '~all' && add LOW "SPF uses softfail (~all); consider -all"
      echo "$SPF" | grep -q -- '-all' || echo "$SPF" | grep -q '~all' || add MED "SPF has no -all/~all terminator"
      [ "$(echo "$SPF" | grep -o 'include:' | wc -l)" -gt 8 ] && add LOW "SPF has many includes; may exceed 10 DNS-lookup limit"; }
    if [ -z "$DM" ]; then add MED "No DMARC record"
    else p=$(echo "$DM" | grep -oi 'p=[a-z]*' | head -1 | cut -d= -f2 | tr 'A-Z' 'a-z')
      [ "$p" = none ] && add MED "DMARC policy is p=none (monitor only); move to quarantine/reject"
      [ "$p" = quarantine ] && add LOW "DMARC p=quarantine; consider p=reject"
      echo "$DM" | grep -qi 'rua=' || add LOW "DMARC has no rua= reporting address"; fi
    sel=""; for s in default google selector1 selector2 k1 k2 s1 s2 mail dkim smtp mandrill; do
      [ -n "$(dig +short TXT "$s._domainkey.$D")" ] && sel="$sel $s"; done
    [ -z "$sel" ] && add INFO "No DKIM found on common selectors (custom selectors may exist)" || echo "DKIM selectors:$sel" >> email_dns.txt
    [ -z "$(dig +short TXT "_mta-sts.$D")" ] && add LOW "No MTA-STS policy"
  fi
  [ -z "$(dig +short CAA "$D")" ] && add LOW "No CAA record (any CA may issue certificates)"
  [ -z "$(dig +short DS "$D")" ] && add LOW "DNSSEC not enabled (no DS record)"
  st email_dns OK
fi

# --- 4. live hosts, headers, well-known paths ---------------------------------
if [ $HTTP = 1 ]; then
  mkdir -p headers
  : > live_hosts.txt
  if command -v httprobe >/dev/null; then
    httprobe -c 20 -t 6000 < subs.txt 2>/dev/null | sort -u > live_urls.txt
    sed -E 's#^https?://##; s#:.*$##' live_urls.txt | sort -u > live_hosts.txt
    [ -s live_hosts.txt ] && st httprobe OK || st httprobe "NOT RUN or empty (no live hosts reachable)"
  else st httprobe "NOT RUN (not installed)"; fi
  { echo "$D"; echo "www.$D"; cat live_hosts.txt; awk -F'\t' '$3!="-"{print $1}' resolve.tsv 2>/dev/null; } | sort -u | head -25 | while read -r h; do
    $CURL -I -L --max-redirs 3 "https://$h" > "headers/$h.txt" 2>/dev/null
    [ -s "headers/$h.txt" ] || { rm -f "headers/$h.txt"; continue; }
    hd=$(tr 'A-Z' 'a-z' < "headers/$h.txt")
    # A bot-challenge page has its own (strict) headers; checking them says nothing about the app.
    echo "$hd" | grep -q '^cf-mitigated: challenge' && { add INFO "$h: served a bot challenge; header checks skipped (headers belong to the challenge page)"; continue; }
    echo "$hd" | grep -q '^strict-transport-security' || add MED "$h: missing HSTS"
    echo "$hd" | grep -q '^content-security-policy' || add LOW "$h: missing Content-Security-Policy"
    echo "$hd" | grep -q '^x-content-type-options' || add LOW "$h: missing X-Content-Type-Options"
    echo "$hd" | grep -Eq '^x-frame-options|frame-ancestors' || add LOW "$h: no clickjacking protection (X-Frame-Options / frame-ancestors)"
    echo "$hd" | grep -q '^referrer-policy' || add INFO "$h: missing Referrer-Policy"
    echo "$hd" | grep -q '^access-control-allow-origin: \*' && add LOW "$h: CORS allows any origin (*); verify no credentialed data"
    echo "$hd" | grep '^set-cookie' | grep -qiv 'secure' && add MED "$h: cookie without Secure flag"
    echo "$hd" | grep '^set-cookie' | grep -qiv 'httponly' && add LOW "$h: cookie without HttpOnly (fine if JS must read it)"
  done
  # Bot challenge on the home page (e.g. Cloudflare managed challenge) blocks every check below:
  # curl would record the challenge page and report false "missing"/"clean" results.
  CHL=0; hb=$($CURL -L --max-redirs 3 -D - -o chl_body.tmp "https://$D/" | tr 'A-Z' 'a-z')
  echo "$hb" | grep -q '^cf-mitigated: challenge' && CHL=1
  grep -qiE '<title>(just a moment|attention required|access denied)' chl_body.tmp 2>/dev/null && CHL=1
  # analytics/ad IDs are shared across a company's sites: search them to find sister domains
  if [ $CHL = 0 ]; then
    grep -oE "[\"'=/ (](GTM-[A-Z0-9]{4,9}|G-[A-Z0-9]{8,12}|UA-[0-9]{4,10}-[0-9]{1,4}|ca-pub-[0-9]{10,20})[\"'&) ]" chl_body.tmp 2>/dev/null \
      | sed -E 's/^.//; s/.$//' | sort -u > tracking_ids.txt
    [ -s tracking_ids.txt ] && add INFO "Home-page tracking IDs: $(paste -sd' ' tracking_ids.txt) (search them to find sister sites; tracking_ids.txt)"
  fi
  rm -f chl_body.tmp
  if [ $CHL = 0 ]; then
    $CURL -L --max-redirs 3 "https://$D/.well-known/security.txt" > security_txt.txt
    grep -qi 'contact:' security_txt.txt || { add LOW "No valid /.well-known/security.txt"; : > security_txt.txt; }
    for path in .git/HEAD .env server-status actuator/health swagger.json openapi.json api-docs; do
      code=$($CURL -L --max-redirs 3 -o /dev/null -w '%{http_code}' "https://$D/$path")
      case "$path:$code" in .git/HEAD:200|.env:200) add HIGH "https://$D/$path is publicly reachable (HTTP 200)";;
        *:200) add INFO "https://$D/$path returns 200; confirm it is meant to be public";; esac
    done
    bash "$SD/scan_js.sh" "$D" >> findings.txt 2>/dev/null
  elif [ $BROWSER = 1 ] && command -v node >/dev/null; then
    st bot_challenge "home page challenged curl; using headed-browser fallback"
    node "$SD/browser_fetch.js" "$D" >> findings.txt 2>/dev/null
    cat browser_status.txt >> status.txt 2>/dev/null
    [ -s js_map.txt ] && bash "$SD/scan_secrets.sh" js >> findings.txt 2>/dev/null
  else
    st bot_challenge "home page challenged curl"
    for s in security_txt well_known_paths js_scan; do st $s "NOT RUN (bot challenge; rerun with --browser)"; done
  fi
  st http OK
else grep -q "^http" status.txt || st http "SKIPPED (--no-http)"; fi

# --- 4b. archived URLs (waybackurls) ----------------------------------------
[ -s wayback_urls.txt ] && VERIFY=$HTTP bash "$SD/analyze_wayback.sh" wayback_urls.txt "$D" >> findings.txt 2>/dev/null

# --- 5. lookalike domains ----------------------------------------------------
# dnstwist when installed (full permutation engine); otherwise the smaller built-in generator.
# lookalikes.tsv: domain, fuzzer, A, MX, NS. Not installed automatically.
if [ $HAVE_DIG = 1 ]; then
  if command -v dnstwist >/dev/null && [ $HAVE_JQ = 1 ]; then
    LK="dnstwist $(dnstwist --help 2>&1 | head -1 | awk '{print $2}')"
    # dnstwist swaps TLDs only from a file; give it the common ones
    printf '%s\n' com net org io co app ai dev xyz info biz me us cc tv gg shop online site store top live pro > lk_tlds.txt
    timeout 300 dnstwist --registered --tld lk_tlds.txt --format json "$D" 2>/dev/null > lookalikes.json
    if jq -e 'type == "array"' lookalikes.json >/dev/null 2>&1; then
      jq -r 'def j: (. // []) | map(select(. != "")) | if length == 0 then "-" else join(",") end;
      .[] | select(.fuzzer != "*original") | [.domain, .fuzzer, (.dns_a|j), (.dns_mx|j), (.dns_ns|j)] | @tsv' \
        lookalikes.json | sort > lookalikes.tsv; st lookalikes "OK ($LK)"
    else st lookalikes "NOT RUN ($LK failed or timed out)"; : > lookalikes.tsv; fi
  else
    LK="built-in generator; dnstwist not installed, reduced coverage"
    bash "$SD/lookalikes_fallback.sh" "$D" > lookalikes.tsv; st lookalikes "OK ($LK)"
  fi
  cut -f1 lookalikes.tsv > lookalikes.txt
  c=$(grep -c . lookalikes.txt); m=$(awk -F'\t' '$4!="-"' lookalikes.tsv | grep -c .)
  [ "$c" -gt 0 ] && add INFO "$c registered lookalike domains ($LK; see lookalikes.tsv); review for phishing"
  [ "$m" -gt 0 ] && add LOW "$m lookalike domains have MX records (can send/receive mail as a near-identical address); see lookalikes.tsv"
  if command -v anew >/dev/null; then
    first=1; [ -f lookalikes_known.txt ] && first=0
    newlk=$(anew lookalikes_known.txt < lookalikes.txt)
    [ $first = 0 ] && [ -n "$newlk" ] && echo "$newlk" | while read -r h; do add INFO "New registered lookalike since last run: $h"; done
  fi
else st lookalikes "NOT RUN (needs DNS egress)"; fi

# --- summary -----------------------------------------------------------------
sort -u -o findings.txt findings.txt
{ for s in HIGH MED LOW INFO; do echo "$s: $(grep -c "^\[$s\]" findings.txt)"; done; } > counts.txt
echo "== $D: $NS hosts; $(tr '\n' ' ' < counts.txt)"; echo "-- status"; cat status.txt; echo "-- findings"; cat findings.txt
echo "Output dir: $(pwd)"
