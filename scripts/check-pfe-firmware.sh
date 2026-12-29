#!/usr/bin/env bash
# Verify the four proprietary Comcerto PFE firmware blobs in a directory.
set -euo pipefail

dir="${1:-/lib/firmware}"
[[ -d "$dir" ]] || { echo "firmware directory not found: $dir" >&2; exit 1; }

expected=(
    "class_c2000.elf 592db6d023500c6fa9acf5674a4c4f53b9f45aa9c2db61af9ddfff92b565b774"
    "tmu_c2000.elf ab85541bb856c4742ccb3e4b03ab13dd3a580e7df0b0f54514f64cdb72939e6c"
    "util_c2000.elf bee8b6242b46cd21274d978092ef32c9d222db1c94bccf49247a087a660ca383"
    "util_c2000_revA0.elf d662e63209311e1c31d3a369ee10235fc826a6511c0ef9efae077d2cad67db80"
)

failed=0
for entry in "${expected[@]}"; do
    read -r name want <<<"$entry"
    path="$dir/$name"
    if [[ ! -s "$path" ]]; then
        echo "MISSING: $path" >&2
        failed=1
        continue
    fi
    got="$(sha256sum "$path" | awk '{print $1}')"
    if [[ "$got" != "$want" ]]; then
        echo "HASH MISMATCH: $path" >&2
        echo "  expected $want" >&2
        echo "  got      $got" >&2
        failed=1
        continue
    fi
    case "$(file -b "$path")" in
        *ELF*) ;;
        *) echo "NOT ELF: $path" >&2; failed=1 ;;
    esac
done

if [[ "$failed" -ne 0 ]]; then
    echo "PFE firmware check failed ($dir)" >&2
    exit 1
fi
echo "PFE firmware checks passed (4 blobs in $dir)"
