#!/usr/bin/env bash
# Fails if any dynamically linked ELF file in the built package has unresolved libraries.
# Usage: scripts/check-libs.sh <path-to-built-package>
#
# Uses the dynamic loader the package's main binary was patched to (the one from
# Nix), not the host's ldd, so results don't depend on the host's glibc.
# Needs patchelf on PATH. Run through `nix flake check`, which provides it.
set -euo pipefail

pkg="${1:-result}"
main="$pkg/lib/claude-desktop/claude-desktop"
loader="$(patchelf --print-interpreter "$main")"
echo "Using loader $loader"

missing=0
while IFS= read -r -d '' f; do
  head -c 4 "$f" 2>/dev/null | grep -q $'\x7fELF' || continue
  # Statically linked files have neither an interpreter nor dynamic dependencies.
  patchelf --print-needed "$f" >/dev/null 2>&1 || continue
  [[ -n "$(patchelf --print-needed "$f" 2>/dev/null)" ]] || continue

  out="$("$loader" --list "$f" 2>&1 || true)"
  if grep -qE 'not found' <<<"$out"; then
    echo "$f has unresolved libraries:"
    grep -E 'not found' <<<"$out"
    missing=1
  fi
done < <(find -L "$pkg/lib" -type f -print0)

if [[ $missing -eq 0 ]]; then
  echo "All shared library dependencies resolved."
fi
exit "$missing"
