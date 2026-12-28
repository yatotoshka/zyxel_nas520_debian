#!/usr/bin/env bash
# Build BusyBox armhf initramfs for QEMU smoke tests.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
KERNEL_VERSION="6.12.118"
WORK_DIR="${WORK_DIR:-$ROOT/.build}"
MODROOT="${MODULES_ROOT:-$WORK_DIR/modules-root}"
OUT="${1:-$WORK_DIR/initramfs.cpio.gz}"
BUSYBOX="${BUSYBOX_ARMHF:-/opt/busybox-armhf/usr/bin/busybox}"

[[ -x "$BUSYBOX" ]] || { echo "BusyBox armhf binary not found/executable: $BUSYBOX" >&2; exit 1; }
case "$(file -b "$BUSYBOX")" in
    *ARM*) ;;
    *)
        echo "BusyBox is not an ARM binary: $BUSYBOX" >&2
        file "$BUSYBOX" >&2 || true
        exit 1
        ;;
esac
[[ -d "$MODROOT/lib/modules/$KERNEL_VERSION" ]] || {
    echo "production modules tree missing: $MODROOT/lib/modules/$KERNEL_VERSION (run build.sh first)" >&2
    exit 1
}

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage"/{bin,sbin,usr/bin,usr/sbin,dev,proc,sys,tmp,lib/modules,tests,etc}

install -m 0755 "$BUSYBOX" "$stage/bin/busybox"
for app in sh mount umount mkdir rmdir mktemp cat grep egrep sed awk cut tr head tail wc sleep echo printf test [ ls dmesg uname modprobe insmod lsmod rm cp mv touch chmod chown stat ln readlink find zcat gzip sync poweroff reboot true false; do
    ln -sf busybox "$stage/bin/$app"
done

cp -a "$ROOT/kernel/qemu/tests/." "$stage/tests/"
chmod 0755 "$stage/tests/"*.sh

# Include production modules (including updates/ and extra/) with depmod metadata.
cp -a "$MODROOT/lib/modules/$KERNEL_VERSION" "$stage/lib/modules/"

cat > "$stage/init" <<'INIT'
#!/bin/sh
PATH=/bin:/sbin:/usr/bin:/usr/sbin
export PATH
mount -t proc proc /proc 2>/dev/null || true
mount -t sysfs sysfs /sys 2>/dev/null || true
mount -t devtmpfs devtmpfs /dev 2>/dev/null || true
mkdir -p /tmp
echo "QEMU-TEST-BEGIN"
pass=0
fail=0
if mount -t tmpfs tmpfs /tmp; then
    uname -a
    for t in /tests/*.sh; do
        [ -f "$t" ] || continue
        name="${t##*/}"
        echo "QEMU-TEST-RUN $name"
        if /bin/sh "$t"; then
            echo "QEMU-TEST-PASS $name"
            pass=$((pass + 1))
        else
            echo "QEMU-TEST-FAIL $name"
            fail=$((fail + 1))
        fi
    done
else
    echo "FATAL: cannot mount tmpfs on /tmp"
    fail=$((fail + 1))
fi
echo "QEMU-TEST-RESULT pass=$pass fail=$fail"
if [ "$fail" -eq 0 ]; then
    echo "QEMU-TEST-ALL-PASS"
else
    echo "QEMU-TEST-SOME-FAIL"
fi
# Keep PID 1 alive so the host can read the verdict without a kernel panic.
while true; do sleep 3600; done
INIT
chmod 0755 "$stage/init"

( cd "$stage" && find . -print0 | cpio --null -o -H newc 2>/dev/null | gzip -9 ) > "$OUT"
echo "[initramfs] wrote $OUT ($(stat -c%s "$OUT") bytes)"
