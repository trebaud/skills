#!/usr/bin/env bash
# Built-in lookalike generator, used only when dnstwist is not installed.
# Usage: lookalikes_fallback.sh <domain>
# Prints registered lookalikes as TSV: domain, fuzzer, A, MX, NS ("-" when empty).
# Smaller than dnstwist (no IDN homoglyphs, bitsquats or dictionaries); the caller labels results as such.
D="$1"; NAME="${D%%.*}"; TLD="${D#*.}"
[ -n "$NAME" ] && [ "$NAME" != "$D" ] || exit 0
{
awk -v n="$NAME" -v t="$TLD" 'BEGIN {
  L = length(n)
  kb["q"]="wa"; kb["w"]="qes"; kb["e"]="wrd"; kb["r"]="etf"; kb["t"]="ryg"; kb["y"]="tuh"; kb["u"]="yij"
  kb["i"]="uok"; kb["o"]="ipl"; kb["p"]="ol"; kb["a"]="qsz"; kb["s"]="adwx"; kb["d"]="sfec"; kb["f"]="dgrv"
  kb["g"]="fhtb"; kb["h"]="gjyn"; kb["j"]="hkum"; kb["k"]="jlim"; kb["l"]="kop"; kb["z"]="asx"; kb["x"]="zcs"
  kb["c"]="xvd"; kb["v"]="cbf"; kb["b"]="vng"; kb["n"]="bmh"; kb["m"]="nj"
  hg["o"]="0"; hg["0"]="o"; hg["l"]="1 i"; hg["i"]="1 l"; hg["1"]="l i"; hg["e"]="3"; hg["a"]="4"; hg["s"]="5"
  hg["m"]="rn nn"; hg["w"]="vv"; hg["d"]="cl"; hg["g"]="q"; hg["q"]="g"; hg["u"]="v"; hg["v"]="u"
  for (i = 1; i <= L; i++) {
    c = substr(n, i, 1); pre = substr(n, 1, i - 1); post = substr(n, i + 1)
    print pre post "\tomission"
    print pre c c post "\trepetition"
    if (i < L) print pre substr(n, i + 1, 1) c substr(n, i + 2) "\ttransposition"
    if (i > 1) print pre "-" c post "\thyphenation"
    k = kb[c]; for (j = 1; j <= length(k); j++) print pre substr(k, j, 1) post "\treplacement"
    split(hg[c], h, " "); for (j in h) if (h[j] != "") print pre h[j] post "\thomoglyph"
    if (c ~ /[aeiou]/) { split("a e i o u", v, " "); for (j in v) if (v[j] != c) print pre v[j] post "\tvowel-swap" }
  }
  for (j = 0; j < 26; j++) print n sprintf("%c", 97 + j) "\taddition"
  split("rn:m vv:w cl:d", pr, " "); for (j in pr) { split(pr[j], ab, ":"); s = n; if (gsub(ab[1], ab[2], s)) print s "\thomoglyph" }
  split("login secure support app wallet help account verify official pay", sx, " ")
  for (j in sx) { print n "-" sx[j] "\tcombo"; print sx[j] "-" n "\tcombo" }
  split("my get go try", px, " "); for (j in px) print px[j] n "\tcombo"
}' | awk -F'\t' -v t="$TLD" '$1 ~ /^[a-z0-9]([a-z0-9-]*[a-z0-9])?$/ { print $1 "." t "\t" $2 }'
for t in com net org io co app ai dev xyz info biz me us cc tv gg shop online site store top live pro; do
  [ "$t" != "$TLD" ] && printf '%s.%s\ttld-swap\n' "$NAME" "$t"
done
} | awk -F'\t' -v d="$D" '$1 != d && !seen[$1]++' > "${TMPDIR:-/tmp}/lk_$$.tsv"

check(){ d="$1"; f="$2"
  ns=$(dig +time=3 +tries=1 +short NS "$d" | sed 's/\.$//' | head -2 | paste -sd, -)
  a=$(dig +time=3 +tries=1 +short A "$d" | grep -E '^[0-9.]+$' | head -2 | paste -sd, -)
  [ -z "$ns$a" ] && return
  mx=$(dig +time=3 +tries=1 +short MX "$d" | awk '{print $2}' | sed 's/\.$//' | grep -v '^$' | head -2 | paste -sd, -)
  printf '%s\t%s\t%s\t%s\t%s\n' "$d" "$f" "${a:--}" "${mx:--}" "${ns:--}"; }
export -f check
xargs -P 20 -L 1 bash -c 'check "$1" "$2"' _ < "${TMPDIR:-/tmp}/lk_$$.tsv" | sort
rm -f "${TMPDIR:-/tmp}/lk_$$.tsv"
