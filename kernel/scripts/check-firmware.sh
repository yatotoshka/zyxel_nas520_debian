#!/usr/bin/env bash
# Verify non-GPL PFE firmware blobs and their manifest.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT/firmware/pfe-c2000"
sha256sum -c SHA256SUMS
count=$(find . -maxdepth 1 -name '*.elf' | wc -l)
[[ "$count" -eq 4 ]] || { echo "expected 4 firmware .elf files, got $count" >&2; exit 1; }
for f in *.elf; do
    case "$(file -b "$f")" in
        *ELF*) ;;
        *) echo "not an ELF file: $f" >&2; exit 1 ;;
    esac
done
echo "firmware checks passed ($count blobs)"
