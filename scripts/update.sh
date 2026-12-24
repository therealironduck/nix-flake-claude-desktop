#!/usr/bin/env nix-shell
#!nix-shell -i bash -p bash curl jq coreutils gawk
# shellcheck shell=bash
# Updates sources.json to the newest Claude Desktop release from Anthropic's apt repository.
#
# Outputs (when running in GitHub Actions, written to $GITHUB_OUTPUT):
#   updated=true|false
#   old_version=<version in sources.json before the run>
#   version=<newest version>
set -euo pipefail

REPO="https://downloads.claude.ai/claude-desktop/apt/stable"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SOURCES="$ROOT/sources.json"

declare -A ARCHES=([x86_64-linux]=amd64 [aarch64-linux]=arm64)

output() {
  echo "$1=$2"
  if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
    echo "$1=$2" >>"$GITHUB_OUTPUT"
  fi
}

# Prints "<version> <filename> <sha256>" for the newest claude-desktop entry in the index.
latest_entry() {
  local deb_arch="$1"
  curl -fsSL --retry 3 "$REPO/dists/stable/main/binary-$deb_arch/Packages" |
    awk '
      /^Package:/  { pkg = $2 }
      /^Version:/  { ver = $2 }
      /^Filename:/ { file = $2 }
      /^SHA256:/   { sha = $2 }
      /^$/ { if (pkg == "claude-desktop" && ver && file && sha) print ver, file, sha; pkg = ver = file = sha = "" }
      END  { if (pkg == "claude-desktop" && ver && file && sha) print ver, file, sha }
    ' |
    sort -V -k1,1 | tail -n1
}

old_version="$(jq -r '.version // ""' "$SOURCES" 2>/dev/null || true)"
output old_version "$old_version"

new_json='{}'
new_version=""
for system in "${!ARCHES[@]}"; do
  read -r version file sha < <(latest_entry "${ARCHES[$system]}") || true
  if [[ -z "${version:-}" ]]; then
    echo "error: could not find a claude-desktop package for ${ARCHES[$system]}" >&2
    exit 1
  fi
  if [[ -n "$new_version" && "$new_version" != "$version" ]]; then
    echo "error: architectures disagree on the latest version ($new_version vs $version)" >&2
    exit 1
  fi
  new_version="$version"
  hash="$(nix --extra-experimental-features nix-command hash convert --hash-algo sha256 --to sri "$sha")"
  new_json="$(jq --arg s "$system" --arg url "$REPO/$file" --arg hash "$hash" \
    '.[$s] = {url: $url, hash: $hash}' <<<"$new_json")"
done

output version "$new_version"

if [[ "$new_version" == "$old_version" ]]; then
  echo "claude-desktop is up to date ($new_version)"
  output updated false
  exit 0
fi

jq -S --arg v "$new_version" '.version = $v' <<<"$new_json" >"$SOURCES.tmp"
mv "$SOURCES.tmp" "$SOURCES"
echo "claude-desktop: ${old_version:-none} -> $new_version"
output updated true
