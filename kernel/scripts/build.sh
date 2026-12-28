#!/usr/bin/env bash
# Build Linux 6.12.118 kernel, modules and release assets for Zyxel NAS520.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
KERNEL_VERSION="6.12.118"
KERNEL_TARBALL_SHA256="08308460320e852ac0745b2be3c7ae1cd81bdad713506ed7d817ba1ec9e1a5a5"
KERNEL_URL="https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-${KERNEL_VERSION}.tar.xz"

WORK_DIR="${WORK_DIR:-$ROOT/.build}"
DIST_DIR="${DIST_DIR:-$ROOT/dist}"
JOBS="${JOBS:-$(nproc)}"
BUILD_VERSION="${BUILD_VERSION:-19}"
KERNEL_CACHE="${KERNEL_CACHE:-}"

ARCH=arm
CROSS_COMPILE=arm-linux-gnueabihf-
export ARCH CROSS_COMPILE
export KBUILD_BUILD_VERSION="$BUILD_VERSION"

MODROOT="$WORK_DIR/modules-root"
BUILD="$WORK_DIR/build"
SRC="$WORK_DIR/src/linux-${KERNEL_VERSION}"

log() { echo "[build] $*"; }

mkdir -p "$WORK_DIR" "$DIST_DIR"
rm -rf "$DIST_DIR"
mkdir -p "$DIST_DIR"

# --- kernel tarball ----------------------------------------------------------
if [[ -n "$KERNEL_CACHE" ]]; then
    mkdir -p "$KERNEL_CACHE"
    tarball="$KERNEL_CACHE/linux-${KERNEL_VERSION}.tar.xz"
else
    tarball="$WORK_DIR/linux-${KERNEL_VERSION}.tar.xz"
fi
verify_tarball() {
    echo "${KERNEL_TARBALL_SHA256}  ${tarball}" | sha256sum -c --status
}
if verify_tarball 2>/dev/null; then
    log "using verified tarball: $tarball"
else
    log "downloading $KERNEL_URL"
    tmp="${tarball}.tmp.$$"
    if ! curl -fL --retry 3 --connect-timeout 20 -o "$tmp" "$KERNEL_URL"; then
        rm -f "$tmp"
        exit 1
    fi
    mv -f "$tmp" "$tarball"
    echo "${KERNEL_TARBALL_SHA256}  ${tarball}" | sha256sum -c -
fi

# --- clean source + patches --------------------------------------------------
rm -rf "$WORK_DIR/src" "$BUILD" "$MODROOT" "$WORK_DIR/external" "$WORK_DIR/zImage-dtb-nas520"
mkdir -p "$WORK_DIR/src" "$BUILD" "$WORK_DIR/external"
log "extracting kernel source"
tar -C "$WORK_DIR/src" -xf "$tarball"
for p in "$ROOT"/kernel/patches/*.patch; do
    log "applying $(basename "$p")"
    patch --batch --forward -d "$SRC" -p1 < "$p"
done
if [[ -n "$(find "$SRC" -name '*.rej' -print -quit)" ]]; then
    echo "[build] patch rejects found" >&2
    exit 1
fi

# --- config ------------------------------------------------------------------
cp -f "$ROOT/kernel/config/config-${KERNEL_VERSION}-nas520-full" "$BUILD/.config"
cp -f "$BUILD/.config" "$BUILD/.config.before-olddefconfig"
log "resolving config (olddefconfig must not change it)"
make -C "$SRC" O="$BUILD" ARCH=arm CROSS_COMPILE="$CROSS_COMPILE" olddefconfig >/dev/null
if ! cmp -s "$BUILD/.config.before-olddefconfig" "$BUILD/.config"; then
    echo "[build] config changed by olddefconfig:" >&2
    diff -u "$BUILD/.config.before-olddefconfig" "$BUILD/.config" >&2 || true
    exit 1
fi

# --- kernel build ------------------------------------------------------------
log "building zImage, modules and dtbs (jobs=$JOBS, build=#$BUILD_VERSION)"
make -C "$SRC" O="$BUILD" ARCH=arm CROSS_COMPILE="$CROSS_COMPILE" \
    -j"$JOBS" zImage modules dtbs

# --- external modules --------------------------------------------------------
cp -a "$ROOT/kernel/external/nas520_mcu_hwmon" "$WORK_DIR/external/"
cp -a "$ROOT/kernel/external/ovpn-dco" "$WORK_DIR/external/"

log "building nas520_mcu_hwmon"
make -C "$SRC" O="$BUILD" ARCH=arm CROSS_COMPILE="$CROSS_COMPILE" \
    M="$WORK_DIR/external/nas520_mcu_hwmon" modules

log "building ovpn-dco"
make -C "$WORK_DIR/external/ovpn-dco" KERNEL_SRC="$BUILD" \
    ARCH=arm CROSS_COMPILE="$CROSS_COMPILE"

# --- module tree -------------------------------------------------------------
log "installing modules"
make -C "$SRC" O="$BUILD" ARCH=arm CROSS_COMPILE="$CROSS_COMPILE" \
    modules_install INSTALL_MOD_PATH="$MODROOT"
rm -f "$MODROOT/lib/modules/$KERNEL_VERSION/build" "$MODROOT/lib/modules/$KERNEL_VERSION/source"
mkdir -p "$MODROOT/lib/modules/$KERNEL_VERSION/extra" "$MODROOT/lib/modules/$KERNEL_VERSION/updates"
cp -f "$WORK_DIR/external/nas520_mcu_hwmon/nas520_mcu_hwmon.ko" \
      "$MODROOT/lib/modules/$KERNEL_VERSION/extra/"
cp -f "$WORK_DIR/external/ovpn-dco/drivers/net/ovpn-dco/ovpn-dco-v2.ko" \
      "$MODROOT/lib/modules/$KERNEL_VERSION/updates/"
depmod -a -b "$MODROOT" "$KERNEL_VERSION"

# --- uImage ------------------------------------------------------------------
log "creating uImage"
cat "$BUILD/arch/arm/boot/zImage" \
    "$BUILD/arch/arm/boot/dts/mindspeed/zyxel-nas520.dtb" \
    > "$WORK_DIR/zImage-dtb-nas520"
uimg="$DIST_DIR/uImage-${KERNEL_VERSION}-nas520-full"
mkimage -A arm -O linux -T kernel -C none \
    -a 0x0f008000 -e 0x0f008000 \
    -n "Linux-${KERNEL_VERSION}-nas520-full-${BUILD_VERSION}" \
    -d "$WORK_DIR/zImage-dtb-nas520" "$uimg" >/dev/null
mkimage -l "$uimg"

uimg_size=$(stat -c%s "$uimg")
if (( uimg_size > 9 * 1024 * 1024 )); then
    echo "[build] uImage too large for safe NAND kernel2: $uimg_size bytes" >&2
    exit 1
fi

# --- package dist ------------------------------------------------------------
cp -f "$BUILD/.config" "$DIST_DIR/config-${KERNEL_VERSION}-nas520-full"
cp -f "$BUILD/System.map" "$DIST_DIR/System.map-${KERNEL_VERSION}"
tar -C "$MODROOT" -cJf "$DIST_DIR/modules-${KERNEL_VERSION}.tar.xz" \
    "lib/modules/${KERNEL_VERSION}"
tar -C "$ROOT/firmware" -cJf "$DIST_DIR/firmware-pfe-c2000.tar.xz" pfe-c2000

{
    echo "kernel_version=${KERNEL_VERSION}"
    echo "build_version=${BUILD_VERSION}"
    echo "kernel_tarball_sha256=${KERNEL_TARBALL_SHA256}"
    echo "uimage_bytes=${uimg_size}"
    echo "uimage_sha256=$(sha256sum "$uimg" | awk '{print $1}')"
    echo "config_sha256=$(sha256sum "$DIST_DIR/config-${KERNEL_VERSION}-nas520-full" | awk '{print $1}')"
    echo "patches:"
    for p in "$ROOT"/kernel/patches/*.patch; do
        echo "  $(basename "$p") $(sha256sum "$p" | awk '{print $1}')"
    done
    echo "firmware:"
    for f in "$ROOT"/firmware/pfe-c2000/*.elf; do
        echo "  $(basename "$f") $(sha256sum "$f" | awk '{print $1}')"
    done
    echo "compiler:"
    arm-linux-gnueabihf-gcc --version | head -1 || true
    echo "ld:"
    arm-linux-gnueabihf-ld --version | head -1 || true
    echo "git_commit: $(git -c safe.directory="$ROOT" -C "$ROOT" rev-parse HEAD 2>/dev/null || echo unknown)"
    echo "built_utc: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} > "$DIST_DIR/build-info.txt"

(
    cd "$DIST_DIR"
    assets=(
        "uImage-${KERNEL_VERSION}-nas520-full"
        "config-${KERNEL_VERSION}-nas520-full"
        "System.map-${KERNEL_VERSION}"
        "modules-${KERNEL_VERSION}.tar.xz"
        "firmware-pfe-c2000.tar.xz"
        "build-info.txt"
    )
    sha256sum "${assets[@]}" > SHA256SUMS.kernel
    md5sum "${assets[@]}" > MD5SUMS.kernel
)

log "done; assets in $DIST_DIR"
ls -lh "$DIST_DIR"
