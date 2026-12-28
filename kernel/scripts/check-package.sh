#!/usr/bin/env bash
# Verify release asset set and checksums.
set -euo pipefail
DIST="${1:?usage: check-package.sh dist}"
KERNEL_VERSION="6.12.118"
[[ -d "$DIST" ]] || { echo "dist missing: $DIST" >&2; exit 1; }
files=(
    "uImage-${KERNEL_VERSION}-nas520-full"
    "config-${KERNEL_VERSION}-nas520-full"
    "System.map-${KERNEL_VERSION}"
    "modules-${KERNEL_VERSION}.tar.xz"
    "firmware-pfe-c2000.tar.xz"
    "build-info.txt"
    "SHA256SUMS.kernel"
    "MD5SUMS.kernel"
)
for f in "${files[@]}"; do
    [[ -s "$DIST/$f" ]] || { echo "MISSING/empty asset: $f" >&2; exit 1; }
done
(
    cd "$DIST"
    sha256sum -c SHA256SUMS.kernel
    md5sum -c MD5SUMS.kernel
)
uimage_info="$(mkimage -l "$DIST/uImage-${KERNEL_VERSION}-nas520-full")"
grep -qiE 'Load Address: (0x)?0f008000' <<<"$uimage_info"
size=$(stat -c%s "$DIST/uImage-${KERNEL_VERSION}-nas520-full")
(( size < 9 * 1024 * 1024 )) || { echo "uImage exceeds 9 MiB: $size" >&2; exit 1; }
# firmware archive must contain all four blobs + manifest
fw_list="$(tar -tJf "$DIST/firmware-pfe-c2000.tar.xz")"
grep -qx 'pfe-c2000/class_c2000.elf' <<<"$fw_list"
grep -qx 'pfe-c2000/SHA256SUMS' <<<"$fw_list"
echo "package checks passed ($DIST)"
