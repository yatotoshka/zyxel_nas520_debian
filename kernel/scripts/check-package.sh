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
# firmware archive: extract to a scratch dir and verify all four blobs + manifest
fw_stage="$(mktemp -d)"
trap 'rm -rf "$fw_stage"' EXIT
tar -xJf "$DIST/firmware-pfe-c2000.tar.xz" -C "$fw_stage"
for fw in class_c2000.elf tmu_c2000.elf util_c2000.elf util_c2000_revA0.elf SHA256SUMS; do
    [[ -s "$fw_stage/pfe-c2000/$fw" ]] || { echo "MISSING/empty firmware file: pfe-c2000/$fw" >&2; exit 1; }
done
(
    cd "$fw_stage/pfe-c2000"
    sha256sum -c SHA256SUMS
)
echo "package checks passed ($DIST)"
