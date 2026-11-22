---
name: recon
description: Passive OSINT and external exposure review for any target - a domain, an organization, a person, an email address or a username (with image and phone checks inside the person and organization playbooks). For domains and organizations it finds and confirms owned domains, inventories subdomains, checks takeover, SPF/DKIM/DMARC, security headers, Shodan-listed ports and CVEs, secrets in public JavaScript and archived URLs, breaches, exposed documents and lookalike domains, and returns prioritized fixes. For a person, email or handle it runs a digital-footprint audit - breached accounts, where a handle is registered, impersonation, data-broker listings to opt out of - for the user or a consenting subject. Trigger on "recon", "OSINT", "attack surface", "digital footprint", "what is exposed about us/me", "has this email been breached", "where is this username used", "subdomain inventory", "security posture", "shadow IT", "harden my domain" or "data broker opt-out", even if the user does not say "recon".
---

# Recon (passive OSINT)

Finds what the public internet shows about a target and turns it into prioritized fixes or opt-outs.

## Targets

| Input | Recognize by | Playbook |
|---|---|---|
| Domain | `example.com`, a URL | Domain |
| Organization | a company or brand name: spaces, no dot, no valid TLD | Organization, then Domain on each confirmed domain |
| Person | a person's name | Person |
| Email | contains `@` | Email |
| Username | `@handle`, or the user calls it a username or handle | Username |
| Image, phone number | a photo file/URL or a number | Steps inside Person (or Organization for a logo) |

If a name could be a company or a person, ask once. Findings feed other playbooks (an address found on a site goes to Email, a handle on a profile goes to Username), but only while the new target is still within the authorization below.

## Authorization and scope

**Passive and low-touch.** Public datasets (certificate logs, the web archive, Shodan InternetDB, breach indexes, search engines, registries), DNS lookups, and plain GETs a visitor could make: the target's home page, first-party JS, `security.txt`, response headers, ports 80/443 liveness, a short fixed list of well-known paths, and one GET per public profile URL in `username_check.sh`. No wordlist brute-forcing, other ports, fuzzing, logins or exploitation. If the user asks for those, say they are outside this skill. `--no-http` on the domain scripts turns off every request to the target itself.

**Never:** create accounts or sock puppets, use fake identities, log in to anything, retrieve passwords or breach dumps, buy data, or contact the target or its people.

## Tools

Run everything yourself with bash, web_search and web_fetch. Do not hand commands back to the user or wait on them. Scripts are in `scripts/`; each writes `status.txt`.

| Script | Target | Does |
|---|---|---|
| `discover_domains.sh "<name>" [--person] [--no-http]` | Organization, person | Guesses domains from the name, resolves NS/A/MX, fetches titles. Writes `candidates.tsv` (domain, source, NS, A, MX, final_host, title, title_match, note; `note` flags parking and cross-domain redirects). |
| `passive_recon.sh <domain> [--no-http] [--browser]` | Domain | Full domain review. Outputs, sources and check details: `references/domain.md`. |
| `email_check.sh <email>` | Email | MX provider, whether others can spoof the address (DMARC/SPF), breaches (LeakCheck, HIBP), public Gravatar. Writes `findings.txt`, `breaches.tsv`. |
| `username_check.sh <handle> [--cat CATEGORY]` | Username | Checks ~700 sites from the WhatsMyName list. Writes `found.tsv`, `unclear.tsv`. |
| `manual_log.sh init\|set\|check <dir> ...` | all | Tracks the manual sources in `<dir>/manual.tsv`. See "Manual sources" below. |

Optional keys, used when set in the environment: `VT_API_KEY` (VirusTotal subdomains), `HUNTER_API_KEY` (email pattern and count), `HIBP_API_KEY` (per-address breaches). dnstwist and subfinder are used if installed. A missing key is SKIPPED, not a gap.

**Read `status.txt` first after every script.** A source marked NOT RUN has no result: say "not run", never "clean". Substitute with web_search/web_fetch where you can and label those results as coming from the web. If a host is blocked, check the proxy's `x-deny-reason` and tell the user network settings can be updated.

### Manual sources
Registries, reverse IP and WHOIS, tech fingerprinting, data brokers, reverse image search and search-engine dorks have no script. `references/sources.md` says how to query each one; read it before the first manual step. Every manual step is tracked in `manual.tsv` (source, step, status, severity, finding, evidence) so a skipped step shows up instead of disappearing:
1. **Seed.** After the playbook's scripts finish, run `manual_log.sh init <out_dir> <playbook>...` once per output directory (`recon_<domain>/`, `discover_<slug>/`, `email_<...>/`, `username_<handle>/`). Name every playbook the run covers (a person audit is usually `person email username`). It adds a pending row per manual source those playbooks name, plus a `fallback-<source>` row for each NOT RUN line in that directory's `status.txt`. The step column matches the playbook step numbers below.
2. **Record.** After each manual check run `manual_log.sh set <out_dir> <source> <status> [severity] [finding] [evidence-url]`. Status is `done`, `blocked` (the fetch failed or hit a bot wall), `not_checked` (needs an account, or the source is gone) or `n/a` (out of scope for this run, such as WiGLE without physical scope). Give a finding with a severity from the scale under Output, or `done - "nothing found"`. Repeat `set` for a source with several findings; each becomes its own row. Sources you use that were not seeded go in the same way.
3. **Gate.** Before writing the report, `manual_log.sh check <out_dir>` for each directory must print `manual: complete`. Resolve every pending row: do the check, or mark it with the reason.

## Playbooks

### Domain
Run `passive_recon.sh <domain>` without `--browser`; if `status.txt` shows `bot_challenge`, rerun with `--browser` (see `references/domain.md`).
1. **Scope**: confirm the domain and hosts to exclude. Read `security.txt` and any disclosure policy.
2. **Public footprint**: web_search for the bug bounty/VDP page, past incidents, post-mortems and breach reports; include HIBP domain breaches from findings. Run the documents, config, pastes, boards, cloud-storage and code dorks from `references/sources.md`. Cite sources.
3. **Subdomain inventory**: `subs.txt`. Diff against a DNS zone export or cloud inventory if the user supplied one; otherwise each unexpected host is shadow IT for the owner to confirm.
4. **Takeover / dangling records**: `resolve.tsv` and findings. Confirm each HIGH by viewing the host's public page for the provider's "unclaimed" message.
5. **Email and DNS**: SPF, DMARC (target `p=reject`), DKIM, MTA-STS, TLS-RPT, CAA, DNSSEC. Custom DKIM selectors may exist, so "not found" is INFO.
6. **Web and host surface**: `headers/`, well-known-path findings, `internetdb.tsv`. Note clickjacking on embeddable widgets, CORS on API hosts, cookie flags, exposed docs or health endpoints, and Shodan-listed admin/database ports or CVEs (unverified). Look up the stack on BuiltWith when versions matter.
7. **Secrets and code exposure**: review the JS, source-map and archived-URL findings (values are redacted; never paste full secrets). Run gitleaks/trufflehog on repos the user names and search GitHub for the domain.
8. **Supply chain and fraud controls** (if the business sells goods or moves money): scoped API keys, spend caps, velocity/anomaly alerts, approval gates for config and supplier changes.
9. **Brand protection**: `lookalikes.tsv` (lookalikes with MX can mail as a near-identical address), the impersonation dork, and parked or third-party candidates from discovery. Outline a takedown workflow.

### Organization
1. **Collect candidate domains.** Run `discover_domains.sh "<name>"`. Then web_search for the official website, Wikipedia/Wikidata (P856), Crunchbase/LinkedIn pages, the GitHub org, app-store listings and press pages. Look up the legal entity and its parent and subsidiaries on OpenCorporates. On the official site, read the footer, imprint, privacy policy and terms for the legal entity, sister brands and other domains. After the primary domain's recon run, search its `tracking_ids.txt` IDs (BuiltWith relationships, DNSlytics, web search) and run ViewDNS reverse WHOIS on the registrant organization; both surface sister sites.
2. **Confirm ownership.** One strong signal confirms: an official source links it, it redirects to a confirmed domain, or its own site or legal notice names the entity. Two weak signals also confirm: the same non-generic nameservers as a confirmed domain (for example `ns0.<brand>.com`, or the same Cloudflare NS pair), the same MX tenant or SPF includes, a shared analytics ID, or a matching title. Shared generic hosting alone (any Cloudflare, any Google MX) proves nothing. Parked or for-sale domains are brand-protection items, not scan targets. Domains held by a different entity with the same name are excluded.
3. **Scan.** Run the Domain playbook on the primary domain, then on up to four more confirmed domains, primary brands first. List the rest as "confirmed, not scanned". If nothing can be confirmed, stop and report the candidates with their evidence.
4. **People and phishing surface.** Email pattern and indexed address count (`email_exposure.txt` or Hunter by hand), role addresses that receive invoices or payroll, and staff named on public filings. Report counts, the pattern and roles; never a list of employees.
5. **Brand accounts.** `username_check.sh <brand> --cat social` and NameChk for unclaimed handles; search for impersonation accounts and for the logo on phishing pages (reverse image search).
6. **Physical scope** office SSIDs on WiGLE.

### Person (exposure audit)
Only for the user or a consenting subject; for anyone else run step 2 alone. Start from what the user gives (names, known emails, handles, photos, phone, city) and look only for where that data is exposed, not for new facts about the person.
1. **Search sweep**: the person-footprint dork from `references/sources.md` for each name, email and handle.
2. **Personal domains**: `discover_domains.sh "<name>" --person`, confirm ownership as for an organization, then the Domain playbook on confirmed personal domains.
3. **Emails**: `email_check.sh` on each known address.
4. **Handles**: `username_check.sh` on each known handle. Keep a hit only when it links to a confirmed profile or shares a distinctive avatar, bio or link; a matching handle alone is someone else until shown otherwise.
5. **Data brokers**: for each broker in `references/sources.md`, record listed / not listed / not checked, the data categories shown, and the opt-out page.
6. **Images**: reverse image search of profile photos for impersonation accounts; GPS and device metadata on photos the person publishes.
7. **Phone**: whether the number appears on brokers or in search results, and its caller-ID name. Note TrueCaller as not checked (needs an account).
8. **Public profiles**: what their own public profiles reveal (location tags, workplace, family, routine) and the privacy setting that hides each.

### Email
Run `email_check.sh <email>`. Then web_search the address in quotes and with the pastes and code dorks. If the domain is an organization in scope, add the Domain playbook for it. A breach that includes passwords is High while the account or a reused password is still in use.

### Username
Run `username_check.sh <handle>`; add `--cat` to narrow it. Verify a sample of hits by viewing them and drop false positives. Retry `unclear.tsv` sites by hand only when they matter. For a brand handle, report impersonation accounts (takedown) and unclaimed handles on major platforms (defensive registration).

## Output
Build the report from the files, not from memory: findings from every `findings.txt` plus the `manual.tsv` rows that carry a severity, and "Not checked" from every `status.txt` NOT RUN line plus the `manual.tsv` rows marked `blocked` or `not_checked`. Reply in chat (short, mobile-friendly) unless the user asks for a file:
- Scope line: the target, its type, exclusions, and what was scanned
- Targets table when more than one asset is involved: asset, type, status (scanned / confirmed, not scanned / unconfirmed / excluded / parked or third-party), evidence
- Findings table: ID, asset, issue, severity, evidence, fix, owner. For a person, replace owner with the action (opt-out link, password change, privacy setting)
- Not checked: every NOT RUN source and every `blocked` or `not_checked` manual source, with the reason

Severity:
- **Critical/High**: subdomain takeover, exposed secret, reachable `/.env` or `/.git`, a breached password still in use
- **Medium**: DMARC missing or `p=none`, no HSTS, insecure cookies, secret-like archived params, breach without passwords, Shodan-listed admin/database ports or CVEs (unverified), impersonation account, data-broker listing with home address or phone
- **Low**: missing CSP/CAA/DNSSEC/security.txt, lookalikes with MX, unclaimed brand handle, photo GPS metadata
- **Info**: archive-only signals, past breaches of the service, inventory notes

## Rules
- Stay within the scope above. Do not scan other ports, brute-force paths, fuzz or log in, and do not exploit anything you find.
- Report only what evidence shows. Archived URLs prove a file existed once; only the re-check shows whether it is live now. Shodan data can be stale. A matching name or handle is not the same person. Never fabricate results, and do not report a missing record as a finding when the step was blocked.
- For organization and person input, scan only confirmed domains. A domain with the same name can belong to someone else.
- Redact secrets and keep sensitive findings out of anything shared publicly.
