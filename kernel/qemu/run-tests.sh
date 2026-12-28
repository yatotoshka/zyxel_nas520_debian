#!/usr/bin/env bash
# Boot QEMU virt with the test kernel + initramfs and verify test markers.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
KERNEL_VERSION="6.12.118"
WORK_DIR="${WORK_DIR:-$ROOT/.build}"
QEMU_TIMEOUT="${QEMU_TIMEOUT:-120}"
QEMU_BIN="${QEMU_BIN:-qemu-system-arm}"
# Test log lives outside dist/ so it is never uploaded as a release asset.
# In CI the default lands on the mounted repo checkout and survives the container.
QEMU_LOG="${QEMU_LOG:-$ROOT/qemu-test.log}"

command -v "$QEMU_BIN" >/dev/null || { echo "qemu-system-arm not installed" >&2; exit 1; }

log() { echo "[qemu] $*"; }

# 1. Test kernel and initramfs
WORK_DIR="$WORK_DIR" JOBS="${JOBS:-$(nproc)}" bash "$ROOT/kernel/qemu/build-qemu-kernel.sh"
initrd="$WORK_DIR/initramfs.cpio.gz"
WORK_DIR="$WORK_DIR" bash "$ROOT/kernel/qemu/build-initramfs.sh" "$initrd"
image="$WORK_DIR/build-qemu/arch/arm/boot/zImage"
[[ -f "$image" ]] || { echo "test kernel zImage missing: $image" >&2; exit 1; }

qlog="$QEMU_LOG"
: > "$qlog"

log "booting QEMU virt (timeout ${QEMU_TIMEOUT}s)"
"$QEMU_BIN" -M virt -m 512M -smp 1 -display none -monitor none -serial stdio -no-reboot \
    -kernel "$image" -initrd "$initrd" \
    -append "console=ttyAMA0 earlycon=pl011,0x09000000 rdinit=/init panic=-1 loglevel=7" \
    > "$qlog" 2>&1 &
qpid=$!
cleanup() { kill "$qpid" 2>/dev/null || true; wait "$qpid" 2>/dev/null || true; }
trap cleanup EXIT

deadline=$((SECONDS + QEMU_TIMEOUT))
result=0
while (( SECONDS < deadline )); do
    if grep -q "QEMU-TEST-ALL-PASS" "$qlog" 2>/dev/null; then result=1; break; fi
    if grep -qE "QEMU-TEST-SOME-FAIL|Kernel panic" "$qlog" 2>/dev/null; then break; fi
    if ! kill -0 "$qpid" 2>/dev/null; then break; fi
    sleep 1
done
cleanup
trap - EXIT

if [[ "$result" -ne 1 ]]; then
    cat "$qlog"
    echo "[qemu] FAIL: tests did not pass (see $qlog)" >&2
    exit 1
fi
if grep -qE "Kernel panic|Oops|BUG:|Unable to handle kernel|QEMU-TEST-SOME-FAIL|QEMU-TEST-FAIL" "$qlog"; then
    cat "$qlog"
    echo "[qemu] FAIL: error marker found in guest log" >&2
    exit 1
fi
log "PASS (log: $qlog)"
