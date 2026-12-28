#!/usr/bin/env bash
# Build the QEMU virt test kernel from the already-patched source tree.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
KERNEL_VERSION="6.12.118"
WORK_DIR="${WORK_DIR:-$ROOT/.build}"
JOBS="${JOBS:-$(nproc)}"
SRC="$WORK_DIR/src/linux-${KERNEL_VERSION}"
BUILD="${QEMU_BUILD_DIR:-$WORK_DIR/build-qemu}"
CONFIG="$ROOT/kernel/config/config-${KERNEL_VERSION}-nas520-full"
FRAGMENT="$ROOT/kernel/qemu/config.fragment"

ARCH=arm
CROSS_COMPILE=arm-linux-gnueabihf-
export ARCH CROSS_COMPILE

[[ -d "$SRC" ]] || { echo "patched source tree missing: $SRC (run kernel/scripts/build.sh first)" >&2; exit 1; }
rm -rf "$BUILD"
mkdir -p "$BUILD"
cp -f "$CONFIG" "$BUILD/.config"

# Apply fragment lines (selects QEMU virt platform and PL011 console).
while IFS= read -r line; do
    case "$line" in
        CONFIG_*=y) "$SRC/scripts/config" --file "$BUILD/.config" --enable "${line%%=*}" ;;
        CONFIG_*=m) "$SRC/scripts/config" --file "$BUILD/.config" --module "${line%%=*}" ;;
        CONFIG_*=*) "$SRC/scripts/config" --file "$BUILD/.config" --set-val "${line%%=*}" "${line#*=}" ;;
    esac
done < <(grep -v '^[[:space:]]*#' "$FRAGMENT" | grep '=' || true)

make -C "$SRC" O="$BUILD" ARCH=arm CROSS_COMPILE="$CROSS_COMPILE" olddefconfig >/dev/null
for opt in CONFIG_ARCH_VIRT=y CONFIG_SERIAL_AMBA_PL011=y CONFIG_SERIAL_AMBA_PL011_CONSOLE=y; do
    grep -qx "$opt" "$BUILD/.config" || { echo "QEMU config missing: $opt" >&2; exit 1; }
done

echo "[qemu-build] building zImage (jobs=$JOBS)"
# The production config has CONFIG_PHYS_OFFSET=0, so zreladdr defaults to
# 0x8000. QEMU virt loads the image in RAM at 0x40000000, so relocate the
# decompressed kernel to 0x40008000 (2 MiB aligned, matching TEXT_OFFSET).
make -C "$SRC" O="$BUILD" ARCH=arm CROSS_COMPILE="$CROSS_COMPILE" \
    -j"$JOBS" ZRELADDR=0x40008000 zImage
