#!/usr/bin/env bash
# Installs assetfinder, waybackurls, httprobe, anew and gf if missing (built from source with Go).
# Builds from source with Go; idempotent; never fails hard.
BIN="${RECON_BIN:-$HOME/.recon/bin}"; mkdir -p "$BIN"; export PATH="$PATH:$BIN"
need=""; for t in assetfinder waybackurls httprobe anew gf; do command -v "$t" >/dev/null || need="$need $t"; done
[ -z "$need" ] && exit 0
command -v go >/dev/null || { apt-get install -y -qq golang-go >/dev/null 2>&1 || sudo apt-get install -y -qq golang-go >/dev/null 2>&1; }
command -v go >/dev/null || { echo "install_tools: Go unavailable; skipping$need" >&2; exit 0; }
for t in $need; do
  tmp=$(mktemp -d)
  if git clone -q --depth 1 "https://github.com/tomnomnom/$t" "$tmp/$t" 2>/dev/null; then
    ( cd "$tmp/$t" && { [ -f go.mod ] || go mod init "github.com/tomnomnom/$t" >/dev/null 2>&1; } \
      && GOPROXY=direct GOFLAGS=-mod=mod go build -o "$BIN/$t" . >/dev/null 2>&1 ) || echo "install_tools: build failed for $t" >&2
  else echo "install_tools: clone failed for $t" >&2; fi
  rm -rf "$tmp"
done
exit 0
