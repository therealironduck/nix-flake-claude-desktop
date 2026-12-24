#!/usr/bin/env bash
# Fails if any dynamically linked ELF file in the built package has unresolved libraries.
# Usage: scripts/check-libs.sh <path-to-built-package>
set -euo pipefail

pkg="${1:-result}"
missing=0
while IFS= read -r -d '' f; do
  if head -c 4 "$f" 2>/dev/null | grep -q $'\x7fELF'; then
    if out="$(ldd "$f" 2>/dev/null)" && grep -q 'not found' <<<"$out"; then
      echo "::error::$f has unresolved libraries:"
      grep 'not found' <<<"$out"
      missing=1
    fi
  fi
done < <(find -L "$pkg/lib" -type f -print0)

if [[ $missing -eq 0 ]]; then
  echo "All shared library dependencies resolved."
fi
exit "$missing"
