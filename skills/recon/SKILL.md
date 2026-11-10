---
name: recon
description: Passive OSINT and external attack-surface review for a domain, or for a company or person name (it first finds and confirms the domains they own). Use whenever the user wants to audit a domain or company's external security posture, enumerate subdomains, check for subdomain takeover, review SPF/DKIM/DMARC, security headers, look for exposed secrets in public JavaScript or archived URLs, check lookalike domains, or produce a prioritized remediation checklist. Trigger on "recon", "OSINT", "attack surface", "subdomain inventory", "security posture", "shadow IT", or "harden my domain", even if the user does not say "recon".
---

# Recon (passive)

Produces an external attack-surface report and prioritized fixes. The target is either:
- **a domain** (`example.com`, or a URL): go straight to the recon run;
- **a company or person name** (`Acme Corp`, `Jane Doe`): first find and confirm the domains it owns (step 0 below), then run recon on each confirmed domain.

Treat input as a name when it has spaces, no dot, or does not end in a valid TLD.

**Scope.** Passive and low-touch: public data sources (certificate logs, the web archive, search), DNS lookups, and a small number of plain GET requests a visitor could make: the home page, its first-party JavaScript, `security.txt`, response headers, a ports 80/443 liveness check, and a short fixed list of well-known paths (`/.git/HEAD`, `/.env`, `/server-status`, `/actuator/health`, `/swagger.json`, `/openapi.json`, `/api-docs`). No wordlist brute-forcing, other ports, fuzzing, logins or exploitation. If the user asks for those, say they are outside this skill. `--no-http` turns off every request to the target itself. Domain discovery (name input) also sends one home-page GET to each registered guess; its `--no-http` turns that off.

## How to run
Run everything yourself with bash, web_search and web_fetch. Do not hand commands back to the user or wait on them.

Name input, domain discovery first:
```
bash scripts/discover_domains.sh "<name>" [--person] [--no-http] [--out DIR]
```
It guesses domains from the name (legal suffixes like Inc/Ltd/AB stripped; `--person` adds firstlast, first-last, flast, and similar forms), resolves NS/A/MX, and for registered ones fetches the home-page title and final host after redirects. It writes `discover_<slug>/candidates.tsv` (domain, source, NS, A, MX, final_host, title, title_match, note). The `note` column flags parking/for-sale nameservers and cross-domain redirects. A registered guess is not proof of ownership; see step 0.

Domain input, or each confirmed domain:
```
bash scripts/passive_recon.sh <domain> [--no-http] [--browser] [--out DIR]
```
Run without `--browser` first. If `status.txt` shows `bot_challenge`, rerun with `--browser` (see "Bot challenges" below).
The script installs what it needs (dig, jq, plus assetfinder, waybackurls, httprobe, anew and gf built from source with Go via `scripts/install_tools.sh`). It uses dnstwist only if already installed. It writes to `recon_<domain>/`:

| File | Feeds step | Contents |
|---|---|---|
| `status.txt` | all | Per-source result: OK / NOT RUN (reason) |
| `findings.txt`, `counts.txt` | 3-7 | Severity-tagged findings `[HIGH] [MED] [LOW] [INFO]` and totals |
| `subs.txt`, `subs_raw.txt` | 3 | Deduplicated and raw subdomains from all sources |
| `subs_known.txt` | 3 | Every host seen across runs; hosts new since the last run become INFO findings |
| `resolve.tsv`, `dangling_candidates.tsv` | 4 | host, CNAME, A record, DNS status; CNAMEs whose target does not resolve |
| `email_dns.txt` | 5 | NS, MX, TXT, DMARC, MTA-STS, TLS-RPT, CAA, DS, DKIM selectors |
| `live_urls.txt`, `live_hosts.txt` | 6 | Subdomains answering on ports 80/443 (httprobe) |
| `headers/<host>.txt`, `security_txt.txt` | 6 | Response headers (apex, www, up to 25 live hosts); security.txt |
| `js/`, `js_map.txt`, `js_srcs.txt` | 7 | First-party JS from the home page (secrets in findings are redacted) |
| `wayback_urls.txt`, `archived_*.txt`, `wayback_hosts.txt` | 2, 7 | Archived URLs and the sensitive files, secret-like params and admin/docs paths found in them |
| `lookalikes.tsv`, `lookalikes.txt` | 9 | Registered lookalikes: domain, fuzzer, A, MX, NS (from dnstwist, or the built-in generator) |
| `lookalikes_known.txt` | 9 | Every lookalike seen across runs; ones new since the last run become INFO findings |
| `browser_status.txt` | 6, 7 | Browser fallback result (only with `--browser` on a challenged site) |

After the script, read `status.txt` first. A source marked NOT RUN has no result: say "not run", never "clean". Substitute with web_search/web_fetch where you can (for example certificate-log or Censys result pages) and label those results as coming from the web. If a host is blocked, check the proxy's `x-deny-reason` and tell the user network settings can be updated.

## Why several subdomain sources
Each source sees different things, so the script takes the union and dedupes it. Overlap is expected; the point is coverage.

| Source | What it adds | Notes |
|---|---|---|
| crt.sh and certspotter | Hosts that ever had a TLS certificate | Two logs because each has gaps and rate limits |
| assetfinder | Non-certificate public sources (archives, passive DNS-style APIs) | No API keys; installed automatically |
| waybackurls | Hosts that appeared in archived pages, including retired or dev hosts that never had a certificate | Also supplies the archived URLs used in step 7 |
| subfinder | Extra sources that need API keys | Optional; used only if already installed |

If both certificate sources are NOT RUN, the inventory is incomplete: say so in the report.

## Lookalike domains: dnstwist or built-in
dnstwist is used if the `dnstwist` command is installed (it is not installed automatically). It runs with `--registered` plus a common-TLD swap list and outputs JSON, which the script flattens into `lookalikes.tsv`. If dnstwist is not installed, `scripts/lookalikes_fallback.sh` runs instead. It is a smaller generator: omission, repetition, transposition, hyphenation, keyboard replacement, ASCII homoglyphs, vowel swap, addition, TLD swap and a few combosquats (`-login`, `-support`, `get…`, and so on). It has no IDN homoglyphs, bitsquats or dictionaries. `status.txt` names the engine that ran. When the fallback ran, say in the report that lookalike coverage is reduced and that installing dnstwist (`brew install dnstwist` or `pip install dnstwist`) gives fuller results. For full classification of what each lookalike serves (live kit, parking, lapsed), use the `typosquat-scan` skill.

## Bot challenges (Cloudflare and similar)
Sites behind a managed challenge answer curl with a 403 "Just a moment..." page (`cf-mitigated: challenge`). Without handling this, security.txt, the well-known paths and the JS scan quietly record the challenge page and produce false "missing" or "clean" results. The script detects the challenge on the home page and then:
- skips header checks for every challenged host and adds an INFO line instead (the headers belong to the challenge page, not the app);
- without `--browser`: marks `security_txt`, `well_known_paths` and `js_scan` as NOT RUN;
- with `--browser`: runs `scripts/browser_fetch.js`. It opens a **visible** Chrome window, loads the home page like a visitor, and repeats the same GETs from inside that page: it saves first-party JS (including lazy chunks), fetches security.txt and the well-known paths, compares them with a random control path to catch catch-all 200s, and checks up to 15 `.map` files. Then `scan_secrets.sh` scans the JS.

Requirements: node, Playwright reachable through `NODE_PATH` or a global install, and Google Chrome installed (`BROWSER_CHANNEL=chromium` uses Playwright's own build instead). Headless browsers usually stay challenged, so the window must be visible and the run needs a desktop session. Static assets (`/assets/*.js`) are often not challenged even when HTML pages are.

Limits (scope):
- Do not click, solve or automate interactive challenges, and do not spoof browser fingerprints.
- Some paths, typically `/.env` and `/.git/*`, stay challenged by a path-specific WAF rule even in a cleared session. Report them as "blocked by WAF, origin unknown", never as clean, and tell the owner to verify from the Cloudflare Security Events log, a scanner skip rule (a WAF custom rule that skips challenges on a secret header), or from inside the network.
- If the browser fallback is NOT RUN or the challenge does not clear, the same "not run" rule applies.

## Workflow
0. **Resolve a name to domains** (name input only; skip for a domain):
   - **Authorization.** Recon on a name is for the user's own organization, a client they are engaged to assess, or the user themself. For a person, it is for the user themself, or for someone the user protects with consent, for example an executive in an exec-protection program. If the context does not show this, state the assumption in the scope line. Collect only internet-facing assets: domains, sites, mail and DNS configuration. Do not collect or report home addresses, phone numbers, relatives, private social accounts or other personal data.
   - **Collect candidates.** Run `discover_domains.sh` (add `--person` for a person). Then web_search for the official website, Wikipedia/Wikidata ("official website", P856), Crunchbase/LinkedIn company pages, the GitHub org, app-store listings, and press pages. On the official site, read the footer, imprint/legal notice, privacy policy and terms. These often name the legal entity, sister brands and other domains. For a person, look for a personal site, blog, GitHub profile or portfolio linked from their verified profiles.
   - **Confirm ownership.** A domain is *confirmed* with one strong signal: an official source links it as theirs, it redirects to a confirmed domain, or its own site or legal notice names the entity. Two weak signals also confirm it: the same non-generic nameservers as a confirmed domain (for example `ns0.<brand>.com`, or the same Cloudflare NS pair), the same MX tenant or SPF includes, or a matching page title. Shared generic hosting alone (any Cloudflare, any Google MX) proves nothing. Parked or for-sale nameservers (`note` column) mean the domain is not theirs: hand those to step 9 as brand-protection items, not scan targets. Domains held by a different entity with the same name are *excluded*.
   - **Pick scan targets.** The primary domain is the official website's domain. Run the recon script on it, then on up to four more confirmed domains, primary brands first. List any further confirmed domains as "confirmed, not scanned". If nothing can be confirmed, stop and report the candidates with their evidence. Do not scan unconfirmed domains.
1. **Scope**: confirm the domain and any hosts to exclude. Read `security.txt` and any disclosure policy for scope and exclusions.
2. **Public footprint**: web_search for company overview, bug bounty/VDP page, past incidents and post-mortems, breach reports. Cite sources.
3. **Subdomain inventory**: use `subs.txt`. If the user supplied a DNS zone export or cloud inventory, diff against it; otherwise treat each unexpected host as shadow IT for the owner to confirm.
4. **Takeover / dangling records**: use `resolve.tsv` and findings. Confirm any HIGH by viewing the host's public page for the provider's "unclaimed" message. See Check reference below.
5. **Email and DNS**: SPF, DMARC (target `p=reject`), DKIM, MTA-STS, TLS-RPT, CAA, DNSSEC. Custom DKIM selectors may exist, so "not found" is INFO, not a failure.
6. **Web surface**: review `headers/` and the well-known-path findings. Note clickjacking exposure on embeddable widgets, CORS on API hosts, cookie flags, and any exposed docs or health endpoints.
7. **Secrets and code exposure**: the script scans first-party JS for key patterns (`scripts/patterns/secrets.json`), flags public source maps, and mines archived URLs for secret-like params and leaked files (it re-checks up to 30 flagged URLs to see if they are still live). Review those findings; values are redacted, so never paste full secrets into the report. Run gitleaks/trufflehog on repos the user names, and search GitHub for the domain in public code.
8. **Supply chain and fraud controls** (if the business sells goods or moves money): scoped API keys, spend caps, velocity/anomaly alerts, approval gates for config and supplier changes.
9. **Brand protection**: review `lookalikes.tsv` (lookalikes with MX can send mail as a near-identical address) and, for name input, the parked or third-party-held candidates from step 0. Look for phishing pages on lookalikes and outline a takedown workflow.

## Output
Reply in chat (short, mobile-friendly) unless the user asks for a file:
- Scope line (domain and exclusions; for name input: the name, the authorization assumption, and the domains scanned)
- For name input: a domains table with domain, status (scanned / confirmed, not scanned / unconfirmed / excluded / parked or third-party), and evidence
- Findings table: ID, asset, issue, severity, evidence, fix, owner
- Top 5 actions this week
- Not checked: every NOT RUN source from `status.txt`, with the reason

Severity: takeover, exposed secret, or reachable `/.env` or `/.git` = Critical/High; DMARC `p=none`, no HSTS, insecure cookies, secret-like archived params = Medium; missing CSP/CAA/DNSSEC/security.txt = Low; archive-only or informational notes = Info.

## Rules
- Stay within the scope above. Do not scan other ports, brute-force paths, fuzz or log in, and do not exploit anything you find.
- Report only what evidence shows. Archived URLs prove a file existed once; only the re-check shows whether it is live now. Never fabricate subdomains or results, and do not report a missing record as a finding when the DNS or HTTP step was blocked.
- Keep sensitive findings out of anything shared publicly.
- For name input, scan only confirmed domains. Never treat a guessed domain as the target's without evidence. A domain with the same name can belong to someone else.
- For a person, stay on their internet-facing assets. No personal-data profiling.

## Check reference

### Takeover-prone CNAME targets
S3/CloudFront, Heroku, GitHub Pages, Fastly, Azure (azurewebsites, trafficmanager, blob.core.windows.net), Zendesk, Shopify, Netlify, Vercel, Pantheon, Ghost, Readme, Surge, Bitbucket, WP Engine, Statuspage. Signal: CNAME target is NXDOMAIN, or the host serves the provider's "unclaimed" page (NoSuchBucket, "There isn't a GitHub Pages site here", "No such app", "Repository not found"). Fix: delete the DNS record or reclaim the resource.

### Email
- `dig TXT <d>`: exactly one SPF record, ends `-all` or `~all`, under 10 DNS lookups, never `+all`/`?all`.
- `dig TXT _dmarc.<d>`: `p=reject` (or `quarantine`) with `rua=` reporting.
- DKIM: `<selector>._domainkey.<d>`; common selectors: default, google, selector1, selector2, k1, s1, mail.
- MTA-STS: `_mta-sts.<d>`; TLS-RPT: `_smtp._tls.<d>`.

### Headers to expect
Strict-Transport-Security (with preload), Content-Security-Policy, X-Content-Type-Options, frame-ancestors (or X-Frame-Options), Referrer-Policy, cookies Secure/HttpOnly/SameSite. CORS must not reflect arbitrary origins with credentials.

### Well-known paths the script requests (one GET each)
`/.git/HEAD` and `/.env` returning 200 = High. `/server-status`, `/actuator/health`, `/swagger.json`, `/openapi.json`, `/api-docs` returning 200 = Info: confirm it is meant to be public. Beware SPAs that return 200 for every path; check the body before reporting. The script follows redirects (an apex-to-www 301 would otherwise hide a 200). A 403 challenge on these paths means unknown, not absent.

### Archived-URL signals (from the web archive)
Sensitive file names (`.env`, `.sql`, `.bak`, `.git`, `wp-config`), secret-like query parameters (`token=`, `api_key=`, `password=`), and admin/docs paths (`/admin`, `/swagger`, `/actuator`). The archive shows they existed once; the script re-checks flagged URLs to see if they are still live.

### Other commands
- `gitleaks detect` / `trufflehog git <repo>` on repos the user names
- `dnstwist --registered <d>` for lookalike domains (the script already runs it if installed)
