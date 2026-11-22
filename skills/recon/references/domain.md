# Domain playbook reference

Details for `scripts/passive_recon.sh`: what it writes, why it uses several sources, how it handles lookalikes and bot challenges, and what each check expects.

## Output files (`recon_<domain>/`)

| File | Feeds step | Contents |
|---|---|---|
| `status.txt` | all | Per-source result: OK / NOT RUN (reason) / SKIPPED (optional) |
| `findings.txt`, `counts.txt` | 3-9 | Severity-tagged findings `[HIGH] [MED] [LOW] [INFO]` and totals |
| `subs.txt`, `subs_raw.txt` | 3 | Deduplicated and raw subdomains from all sources |
| `subs_known.txt` | 3 | Every host seen across runs; hosts new since the last run become INFO findings |
| `resolve.tsv`, `dangling_candidates.tsv` | 4 | host, CNAME, A record, DNS status; CNAMEs whose target does not resolve |
| `ips.tsv`, `internetdb.tsv` | 6 | Public IPs with up to 3 hosts each; Shodan InternetDB ports, CVEs, CDN tag per IP |
| `email_dns.txt` | 5 | NS, MX, TXT, DMARC, MTA-STS, TLS-RPT, CAA, DS, DKIM selectors |
| `email_exposure.txt` | 2 | Hunter email pattern, indexed address count, departments (only with `HUNTER_API_KEY`) |
| `live_urls.txt`, `live_hosts.txt` | 6 | Subdomains answering on ports 80/443 (httprobe) |
| `headers/<host>.txt`, `security_txt.txt` | 6 | Response headers (apex, www, up to 25 live hosts); security.txt |
| `tracking_ids.txt` | org step 1 | GTM / GA / AdSense IDs from the home page, for sister-site discovery |
| `js/`, `js_map.txt`, `js_srcs.txt` | 7 | First-party JS from the home page (secrets in findings are redacted) |
| `wayback_urls.txt`, `archived_*.txt`, `wayback_hosts.txt` | 2, 7 | Archived URLs and the sensitive files, secret-like params and admin/docs paths found in them |
| `lookalikes.tsv`, `lookalikes.txt` | 9 | Registered lookalikes: domain, fuzzer, A, MX, NS (from dnstwist, or the built-in generator) |
| `lookalikes_known.txt` | 9 | Every lookalike seen across runs; ones new since the last run become INFO findings |
| `browser_status.txt` | 6, 7 | Browser fallback result (only with `--browser` on a challenged site) |

Optional keys widen coverage when set in the environment: `VT_API_KEY` (VirusTotal subdomains), `HUNTER_API_KEY` (email pattern and count). Without them the source is SKIPPED, which is not a gap to report.

## Why several subdomain sources
Each source sees different things, so the script takes the union and dedupes it. Overlap is expected; the point is coverage.

| Source | What it adds | Notes |
|---|---|---|
| crt.sh and certspotter | Hosts that ever had a TLS certificate | Two logs because each has gaps and rate limits |
| assetfinder | Non-certificate public sources (archives, passive DNS-style APIs) | No API keys; installed automatically |
| waybackurls | Hosts that appeared in archived pages, including retired or dev hosts that never had a certificate | Also supplies the archived URLs used in step 7 |
| subfinder | Extra sources that need API keys | Optional; used only if already installed |
| VirusTotal | Passive DNS from VirusTotal's resolutions | Optional; `VT_API_KEY`; first 40 results |

If both certificate sources are NOT RUN, the inventory is incomplete: say so in the report. Web substitutes: the crt.sh page, the Pentest-Tools subdomain finder, and the VirusTotal relations page (see `sources.md`).

## Shodan InternetDB
For each public IP (up to 60) the script reads `internetdb.shodan.io/<ip>`: open ports, CPEs, tags and CVEs from Shodan's last scan. No packet reaches the target. The data can be weeks old and CVEs are inferred from banners, so findings say "listed", never "vulnerable". CDN edges (Cloudflare, Akamai, Fastly, CloudFront) are recorded but not flagged, because their ports describe the CDN. Admin and database ports (FTP, Telnet, SMB, RDP, VNC, MySQL, Postgres, MSSQL, Oracle, Redis, Elasticsearch, MongoDB, Memcached, CouchDB, Docker API) on an origin are MED: tell the owner to confirm from inside and firewall them. Confirming reachability yourself means connecting to those ports, which is out of scope.

## Lookalike domains: dnstwist or built-in
dnstwist is used if the `dnstwist` command is installed (it is not installed automatically). It runs with `--registered` plus a common-TLD swap list and outputs JSON, which the script flattens into `lookalikes.tsv`. If dnstwist is not installed, `scripts/lookalikes_fallback.sh` runs instead. It is a smaller generator: omission, repetition, transposition, hyphenation, keyboard replacement, ASCII homoglyphs, vowel swap, addition, TLD swap and a few combosquats (`-login`, `-support`, `get…`, and so on). It has no IDN homoglyphs, bitsquats or dictionaries. `status.txt` names the engine that ran. When the fallback ran, say in the report that lookalike coverage is reduced and that installing dnstwist (`brew install dnstwist` or `pip install dnstwist`) gives fuller results. For full classification of what each lookalike serves (live kit, parking, lapsed), use the `typosquat-scan` skill.

## Bot challenges (Cloudflare and similar)
Sites behind a managed challenge answer curl with a 403 "Just a moment..." page (`cf-mitigated: challenge`). Without handling this, security.txt, the well-known paths and the JS scan quietly record the challenge page and produce false "missing" or "clean" results. The script detects the challenge on the home page and then:
- skips header checks for every challenged host and adds an INFO line instead (the headers belong to the challenge page, not the app);
- without `--browser`: marks `security_txt`, `well_known_paths` and `js_scan` as NOT RUN;
- with `--browser`: runs `scripts/browser_fetch.js`. It opens a **visible** Chrome window, loads the home page like a visitor, and repeats the same GETs from inside that page: it saves first-party JS (including lazy chunks), fetches security.txt and the well-known paths, compares them with a random control path to catch catch-all 200s, and checks up to 15 `.map` files. Then `scan_secrets.sh` scans the JS.

Requirements: node, Playwright reachable through `NODE_PATH` or a global install, and Google Chrome installed (`BROWSER_CHANNEL=chromium` uses Playwright's own build instead). Headless browsers usually stay challenged, so the window must be visible and the run needs a desktop session. Static assets (`/assets/*.js`) are often not challenged even when HTML pages are.

Limits:
- Do not click, solve or automate interactive challenges, and do not spoof browser fingerprints.
- Some paths, typically `/.env` and `/.git/*`, stay challenged by a path-specific WAF rule even in a cleared session. Report them as "blocked by WAF, origin unknown", never as clean, and tell the owner to verify from the Cloudflare Security Events log, a scanner skip rule (a WAF custom rule that skips challenges on a secret header), or from inside the network.
- If the browser fallback is NOT RUN or the challenge does not clear, the same "not run" rule applies.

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
