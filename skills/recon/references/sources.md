# Manual OSINT sources

Sources for the manual steps of each playbook, and web fallbacks for script sources, sorted by what they answer, with how to reach each one from web_search or web_fetch. "Script" means a bundled script already queries it; use the manual route only when that source is NOT RUN. Log every source you use, or could not use, with `scripts/manual_log.sh` (see SKILL.md, "Manual sources").

Access key: **open** = fetchable without an account; **web** = works in a browser but often blocks automated fetches (JS-heavy or bot-protected), so try web_fetch once and otherwise say "not checked"; **account** = needs a login or API key (use only a key the user supplies in the environment; never create an account).

Many of these sites change or die. If a page fails or redirects to an unrelated site, record "not checked (source unavailable)" and move on.

## Infrastructure and websites (domain, organization)

| Source | Answers | Access | Query |
|---|---|---|---|
| crt.sh | Hosts that ever had a certificate | open, script | `https://crt.sh/?q=%25.<domain>` |
| Wayback Machine | Archived pages and URLs, retired hosts, old content | open, script | `https://web.archive.org/cdx/search/cdx?url=<domain>/*&collapse=urlkey&fl=original&limit=5000` |
| Shodan | Open ports, banners, CVEs per IP | InternetDB open, script; full search account | `https://internetdb.shodan.io/<ip>`; `https://www.shodan.io/search?query=hostname:<domain>` |
| VirusTotal | Passive DNS, subdomains, URL/file reputation, sibling domains | account (script with `VT_API_KEY`); GUI web | `https://www.virustotal.com/gui/domain/<domain>/relations` |
| Pentest-Tools subdomain finder | Extra subdomains (free tier is a light scan) | web | `https://pentest-tools.com/information-gathering/find-subdomains-of-domain` |
| BuiltWith | Tech stack (CMS, CDN, analytics, payment), and sites sharing analytics/ad IDs | web | `https://builtwith.com/<domain>`; `https://builtwith.com/relationships/<domain>` |
| Domain Dossier (CentralOps) | WHOIS, DNS records, network WHOIS in one page | web | `https://centralops.net/co/DomainDossier.aspx?addr=<domain>&dom_whois=true&dom_dns=true&net_whois=true` |
| ViewDNS | Reverse IP (co-hosted domains), reverse WHOIS (domains by registrant email/name), IP history | web | `https://viewdns.info/reverseip/?host=<ip>&t=1`; `https://viewdns.info/reversewhois/?q=<email-or-org>`; `https://viewdns.info/iphistory/?domain=<domain>` |
| DNSlytics | Reverse IP, shared analytics IDs, ASN | web | `https://dnslytics.com/reverse-ip/<ip>`; `https://dnslytics.com/domain/<domain>` |
| Back Link Watch | Pages linking to a domain (forums, paste mirrors, clones) | web | `http://backlinkwatch.com/index.php` (form) |
| Visualping | Change monitoring for a page (login page, security.txt, status page) | account | Recommend to the owner as a follow-up; do not set it up |

Reverse IP on shared hosting or a CDN returns thousands of unrelated domains. Use it only on a dedicated IP (few results, same owner signals).

## Business (organization)

| Source | Answers | Access | Query |
|---|---|---|---|
| OpenCorporates | Legal entity, registration number, officers, parent and subsidiary companies, registered address (company, not personal) | web; API account | `https://opencorporates.com/companies?q=<name>` |
| AI HIT | Company profile, related companies, people listed as staff | web | search on `https://www.aihitdata.com` |

Use these to find sister brands and subsidiaries, which feed domain discovery. Report officers only by role when relevant (for example, a named finance contact on a public filing is a phishing target); do not profile them.

## Email addresses

| Source | Answers | Access | Query |
|---|---|---|---|
| Hunter.io | Address pattern at a domain, indexed addresses, sources | account (script with `HUNTER_API_KEY`) | `https://hunter.io/domain-search` |
| Phonebook.cz | Addresses, subdomains and URLs indexed for a domain (Intelligence X) | account | `https://phonebook.cz` |
| VoilaNorbert | Address for a name at a domain | account | `https://www.voilanorbert.com` |
| Email Hippo, Email Checker | Whether an address is deliverable | web | `https://tools.verifyemailaddress.io`, `https://email-checker.net/validate` |
| Have I Been Pwned | Breaches containing an address; breaches of a domain's own service | domain list open, script; per-address account (`HIBP_API_KEY`) | `https://haveibeenpwned.com/api/v3/breaches?domain=<domain>` |
| LeakCheck | Breach names and exposed field types for an address | public API open, script | `https://leakcheck.io/api/public?check=<email>` |

Verifiers (Email Hippo, Email Checker) make a third party probe the mail server with an SMTP RCPT. Use them only to confirm a corporate address format inside an organization engagement, at most a handful of times, and never on catch-all domains (results are meaningless there).

## Usernames

| Source | Answers | Access | Query |
|---|---|---|---|
| WhatsMyName | Which of ~700 sites have an account with the handle | open, script (`username_check.sh`) | `https://whatsmyname.app` |
| NameChk, NameCheckup | Handle availability on major platforms and as domains | web | `https://namechk.com`, `https://namecheckup.com` |

Use availability checkers for brand protection: an unclaimed brand handle on a major platform is a defensive-registration item.

## Social media

| Source | Answers | Access |
|---|---|---|
| Sowsearch, IntelligenceX Facebook tool | Facebook public posts, pages, groups by keyword | web (`https://www.sowsearch.info`, `https://intelx.io/tools?tab=facebook`) |
| Spoonbill, Tinfoleak | X/Twitter profile history and metadata | likely defunct since the 2023 API changes |
| InstaDP, ImgInn | Instagram profile pictures and public posts without logging in | web |
| Snapchat Map | Public Snaps by location | web (`https://map.snapchat.com`) |

Use these only for: impersonation accounts of a brand or of a consenting subject, and checking what a consenting subject's own public profiles reveal (location tags, workplace, family, travel patterns). Viewing a third party's stories anonymously or watching a location for a person is surveillance, not exposure review.

## People (personal exposure audit only)

| Source | Region | Query |
|---|---|---|
| WhitePages | US | `https://www.whitepages.com` |
| TruePeopleSearch | US | `https://www.truepeoplesearch.com` |
| FastPeopleSearch | US | `https://www.fastpeoplesearch.com` |
| FastBackgroundCheck | US | `https://www.fastbackgroundcheck.com` |
| Spokeo | US | `https://www.spokeo.com` |
| That's Them | US | `https://thatsthem.com` |
| Voter Records | US (some states) | `https://www.voterrecords.com` |
| Infobel | International directories | `https://infobel.com` |
| TrueCaller | Phone-number caller ID | account |
| CallerID Test | The caller-ID name (CNAM) shown for a number | web (`https://calleridtest.com`) |

Use only for the user themself or a consenting subject, to find listings to opt out of. Prefer `web_search` with `site:<broker> "<full name>" "<city or state>"` over fetching the brokers (they block bots). Record per broker: listed yes / no / not checked, the data categories shown (address, phone, relatives, age, email), and the broker's opt-out page. Never copy the values into the report.

## Images

| Source | Answers | Query by image URL |
|---|---|---|
| Google Images / Lens | Where else an image appears, visually similar images | `https://lens.google.com/uploadbyurl?url=<image-url>` |
| Yandex Images | Strongest face and place matching | `https://yandex.com/images/search?rpt=imageview&url=<image-url>` |
| TinEye | Exact and edited copies, with first-seen dates | `https://tineye.com/search?url=<image-url>` |

All three need a browser; web_fetch usually gets a shell page. Uses: a brand logo on phishing pages, a consenting subject's profile photo on impersonation accounts. For photos the target publishes, `exiftool -gps:all -make -model -createdate <file>` shows GPS and device metadata that leaks location.

## Wireless

| Source | Answers | Access |
|---|---|---|
| WiGLE | Wi-Fi networks mapped by location and SSID | account (`https://wigle.net`) |

Only for an organization engagement that includes physical scope: search the organization's SSIDs to see whether corporate or guest networks are mapped at its offices. Never for a person's home.

## Search engines

Engines index different things: Google has the widest index, Bing and DuckDuckGo show results Google filters, Yandex is strongest on Russian-language and image results, Baidu on Chinese. web_search uses one engine; when a target has a regional footprint, fetch the regional engine's result page (`https://yandex.com/search/?text=<q>`, `https://www.baidu.com/s?wd=<q>`).

Operators (Google; Bing and DuckDuckGo support most): `site:`, `-site:`, `inurl:`, `intitle:`, `filetype:` / `ext:`, `"exact phrase"`, `OR`, `-term`, `before:` / `after:`. Bing adds `ip:<address>` (sites on an IP). DuckDuckGo supports `site:`, `filetype:`, `intitle:`, `inurl:`.

Dorks by target (replace `<d>`, `<org>`, `<name>`, `<email>`, `<handle>`):

| Goal | Query |
|---|---|
| Public documents (metadata, internal info) | `site:<d> (filetype:pdf OR filetype:docx OR filetype:xlsx OR filetype:pptx OR filetype:csv)` |
| Exposed config, logs, backups | `site:<d> (ext:env OR ext:log OR ext:sql OR ext:bak OR ext:conf OR ext:ini)` |
| Login, admin, staging pages | `site:<d> (inurl:login OR inurl:admin OR inurl:staging OR inurl:dev OR intitle:"index of")` |
| Hosts outside the main site | `site:*.<d> -site:www.<d>` |
| Code and secrets in public repos | `"<d>" site:github.com OR site:gitlab.com`; also GitHub code search `"<d>" (password OR secret OR api_key)` |
| Pastes and dumps | `"<d>" OR "<email>" site:pastebin.com OR site:ghostbin.site OR site:rentry.co` |
| Public boards and docs | `"<org>" site:trello.com OR site:docs.google.com OR site:notion.site OR site:atlassian.net` |
| Cloud storage | `"<org>" site:s3.amazonaws.com OR site:blob.core.windows.net OR site:storage.googleapis.com` |
| Impersonation and phishing | `"<org>" (login OR "verify your account") -site:<d>` |
| Person or handle footprint | `"<name>" OR "<email>" OR "<handle>"`, then add `site:linkedin.com`, `site:github.com`, `site:reddit.com` |

Report what the result page shows (title, URL, snippet). Open a result only when it is on the target's own assets or a public paste/code site, and redact any secret it contains.
