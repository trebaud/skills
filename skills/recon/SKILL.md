---
name: recon
description: Passive OSINT and external attack-surface review for a domain. Use whenever the user wants to audit a domain or company's external security posture, enumerate subdomains, check for subdomain takeover, review SPF/DKIM/DMARC, security headers, look for exposed secrets in public JavaScript or archived URLs, check lookalike domains, or produce a prioritized remediation checklist. Trigger on "recon", "OSINT", "attack surface", "subdomain inventory", "security posture", "shadow IT", or "harden my domain", even if the user does not say "recon".
---

# Recon (passive)

Produces an external attack-surface report and prioritized fixes for ONE domain.

**Scope.** Passive and low-touch: public data sources (certificate logs, the web archive, search), DNS lookups, and a small number of plain GET requests a visitor could make: the home page, its first-party JavaScript, `security.txt`, response headers, a ports 80/443 liveness check, and a short fixed list of well-known paths (`/.git/HEAD`, `/.env`, `/server-status`, `/actuator/health`, `/swagger.json`, `/openapi.json`, `/api-docs`). No wordlist brute-forcing, other ports, fuzzing, logins or exploitation. If the user asks for those, say they are outside this skill. `--no-http` turns off every request to the target itself.

## How to run
Run everything yourself with bash, web_search and web_fetch. Do not hand commands back to the user or wait on them.

```
bash scripts/passive_recon.sh <domain> [--no-http] [--out DIR]
```
The script installs what it needs (dig, jq, dnstwist, plus assetfinder, waybackurls, httprobe, anew and gf built from source with Go via `scripts/install_tools.sh`) and writes to `recon_<domain>/`:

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
| `lookalikes.txt` | 9 | Registered lookalike domains (dnstwist) |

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

## Workflow
1. **Scope**: confirm the domain and any hosts to exclude. Read `security.txt` and any disclosure policy for scope and exclusions.
2. **Public footprint**: web_search for company overview, bug bounty/VDP page, past incidents and post-mortems, breach reports. Cite sources.
3. **Subdomain inventory**: use `subs.txt`. If the user supplied a DNS zone export or cloud inventory, diff against it; otherwise treat each unexpected host as shadow IT for the owner to confirm.
4. **Takeover / dangling records**: use `resolve.tsv` and findings. Confirm any HIGH by viewing the host's public page for the provider's "unclaimed" message. See Check reference below.
5. **Email and DNS**: SPF, DMARC (target `p=reject`), DKIM, MTA-STS, TLS-RPT, CAA, DNSSEC. Custom DKIM selectors may exist, so "not found" is INFO, not a failure.
6. **Web surface**: review `headers/` and the well-known-path findings. Note clickjacking exposure on embeddable widgets, CORS on API hosts, cookie flags, and any exposed docs or health endpoints.
7. **Secrets and code exposure**: the script scans first-party JS for key patterns (`scripts/patterns/secrets.json`), flags public source maps, and mines archived URLs for secret-like params and leaked files (it re-checks up to 30 flagged URLs to see if they are still live). Review those findings; values are redacted, so never paste full secrets into the report. Run gitleaks/trufflehog on repos the user names, and search GitHub for the domain in public code.
8. **Supply chain and fraud controls** (if the business sells goods or moves money): scoped API keys, spend caps, velocity/anomaly alerts, approval gates for config and supplier changes.
9. **Brand protection**: review `lookalikes.txt`, look for phishing pages on lookalikes, outline a takedown workflow.

## Output
Reply in chat (short, mobile-friendly) unless the user asks for a file:
- Scope line (domain and exclusions)
- Findings table: ID, asset, issue, severity, evidence, fix, owner
- Top 5 actions this week
- Not checked: every NOT RUN source from `status.txt`, with the reason

Severity: takeover, exposed secret, or reachable `/.env` or `/.git` = Critical/High; DMARC `p=none`, no HSTS, insecure cookies, secret-like archived params = Medium; missing CSP/CAA/DNSSEC/security.txt = Low; archive-only or informational notes = Info.

## Rules
- Stay within the scope above. Do not scan other ports, brute-force paths, fuzz or log in, and do not exploit anything you find.
- Report only what evidence shows. Archived URLs prove a file existed once; only the re-check shows whether it is live now. Never fabricate subdomains or results, and do not report a missing record as a finding when the DNS or HTTP step was blocked.
- Keep sensitive findings out of anything shared publicly.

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
`/.git/HEAD` and `/.env` returning 200 = High. `/server-status`, `/actuator/health`, `/swagger.json`, `/openapi.json`, `/api-docs` returning 200 = Info: confirm it is meant to be public. Beware SPAs that return 200 for every path; check the body before reporting.

### Archived-URL signals (from the web archive)
Sensitive file names (`.env`, `.sql`, `.bak`, `.git`, `wp-config`), secret-like query parameters (`token=`, `api_key=`, `password=`), and admin/docs paths (`/admin`, `/swagger`, `/actuator`). The archive shows they existed once; the script re-checks flagged URLs to see if they are still live.

### Other commands
- `gitleaks detect` / `trufflehog git <repo>` on repos the user names
- `dnstwist --registered <d>` for lookalike domains
