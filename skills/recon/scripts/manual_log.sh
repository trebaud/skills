#!/usr/bin/env bash
# Tracks the manual (non-script) sources a playbook calls for, so a skipped step stays visible.
# Usage:
#   manual_log.sh init <dir> <playbook>...  add one pending row per manual source each playbook names
#                                           (domain|organization|person|email|username), plus one
#                                           fallback row per NOT RUN source in <dir>/status.txt.
#                                           Idempotent: sources already in the file are not re-added.
#   manual_log.sh set <dir> <source> <status> [severity] [finding] [evidence]
#                                           status: done | blocked | not_checked | n/a
#                                           severity: HIGH | MED | LOW | INFO | - (default -)
#                                           Fills the source's pending row; if it has none, appends a
#                                           row (one row per finding when a source has several).
#   manual_log.sh check <dir>               counts per status, lists pending rows; exit 1 while any remain.
# Writes <dir>/manual.tsv: source, step, status, severity, finding, evidence.
set -u
cmd="${1:-}"; dir="${2:-}"
[ -n "$cmd" ] && [ -n "$dir" ] || { sed -n '3,14p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }
mkdir -p "$dir"; F="$dir/manual.tsv"
[ -f "$F" ] || printf 'source\tstep\tstatus\tseverity\tfinding\tevidence\n' > "$F"
clean(){ printf '%s' "$1" | tr '\t\r\n' '   '; }

seeds(){ case "$1" in
  domain) cat <<'EOF'
bounty-vdp-incidents	2
dork-documents	2
dork-config	2
dork-pastes	2
dork-boards	2
dork-cloud-storage	2
github-code-search	7
builtwith-stack	6
dork-impersonation	9
EOF
  ;;
  organization) cat <<'EOF'
official-site-wikidata	1
legal-pages	1
opencorporates	1
builtwith-relationships	1
dnslytics-shared-ids	1
viewdns-reverse-whois	1
hunter-or-email-pattern	4
namechk-brand	5
impersonation-accounts	5
logo-reverse-image	5
wigle-office-ssids	6
EOF
  ;;
  person) cat <<'EOF'
dork-person-footprint	1
broker-whitepages	5
broker-truepeoplesearch	5
broker-fastpeoplesearch	5
broker-fastbackgroundcheck	5
broker-spokeo	5
broker-thatsthem	5
broker-voterrecords	5
broker-infobel	5
photo-reverse-image	6
photo-exif	6
phone-search	7
phone-calleridtest	7
phone-truecaller	7
public-profiles	8
EOF
  ;;
  email) printf 'dork-email\t-\ndork-email-pastes-code\t-\n';;
  username) printf 'verify-hits\t-\nretry-unclear\t-\nnamechk-availability\t-\n';;
  *) echo "manual_log: unknown playbook '$1' (domain|organization|person|email|username)" >&2; return 1;;
esac; }

case "$cmd" in
  init)
    shift 2; [ $# -gt 0 ] || { echo "manual_log: init needs a playbook" >&2; exit 2; }
    { for pb in "$@"; do seeds "$pb" || exit 2; done
      [ -f "$dir/status.txt" ] && grep 'NOT RUN' "$dir/status.txt" | cut -d: -f1 | sed 's/^/fallback-/; s/$/\t-/'
    } | while IFS=$'\t' read -r src step; do
      cut -f1 "$F" | grep -qxF "$src" || printf '%s\t%s\tpending\t-\t-\t-\n' "$src" "$step" >> "$F"
    done
    column -t -s$'\t' "$F" 2>/dev/null || cat "$F";;
  set)
    src=$(clean "${3:-}"); status="${4:-}"; sev="${5:--}"; fnd=$(clean "${6:--}"); ev=$(clean "${7:--}")
    [ -n "$src" ] || { echo "manual_log: set needs a source" >&2; exit 2; }
    case "$status" in done|blocked|not_checked|n/a) ;; *) echo "manual_log: status must be done|blocked|not_checked|n/a" >&2; exit 2;; esac
    case "$sev" in HIGH|MED|LOW|INFO|-) ;; *) echo "manual_log: severity must be HIGH|MED|LOW|INFO|-" >&2; exit 2;; esac
    awk -F'\t' -v OFS='\t' -v s="$src" -v st="$status" -v sv="$sev" -v f="$fnd" -v e="$ev" '
      NR > 1 && $1 == s { step = $2; if (!done && $3 == "pending") { $3 = st; $4 = sv; $5 = f; $6 = e; done = 1 } }
      { print }
      END { if (!done) print s, (step == "" ? "-" : step), st, sv, f, e }' "$F" > "$F.tmp" && mv "$F.tmp" "$F";;
  check)
    awk -F'\t' 'NR > 1 { c[$3]++ } END { for (k in c) printf "%s: %d\n", k, c[k] }' "$F" | sort
    p=$(awk -F'\t' 'NR > 1 && $3 == "pending" { print $1 " (step " $2 ")" }' "$F")
    [ -z "$p" ] && { echo "manual: complete"; exit 0; }
    echo "-- pending (do each, or set it to blocked / not_checked / n/a with a reason in the finding)"; echo "$p"; exit 1;;
  *) echo "manual_log: unknown command '$cmd' (init|set|check)" >&2; exit 2;;
esac
