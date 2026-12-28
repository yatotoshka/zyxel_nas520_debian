#!/usr/bin/env bash
# Verify module tree contents and vermagic.
set -euo pipefail
MODROOT="${1:?usage: check-modules.sh modules-root}"
KERNEL_VERSION="6.12.118"
expected_vermagic="${KERNEL_VERSION} SMP mod_unload ARMv7 p2v8"
moddir="$MODROOT/lib/modules/$KERNEL_VERSION"
[[ -d "$moddir" ]] || { echo "module dir missing: $moddir" >&2; exit 1; }

failed=0
count=0
while IFS= read -r -d '' ko; do
    count=$((count + 1))
    vm="$(modinfo -F vermagic "$ko" | sed 's/[[:space:]]*$//')"
    if [[ "$vm" != "$expected_vermagic" ]]; then
        echo "BAD vermagic: ${ko#$MODROOT/}: '$vm' (expected '$expected_vermagic')" >&2
        failed=1
    fi
done < <(find "$moddir" -name '*.ko' -print0)
echo "checked $count modules"
for needed in \
    "extra/nas520_mcu_hwmon.ko" \
    "updates/ovpn-dco-v2.ko" \
    "kernel/crypto/chacha20poly1305.ko" \
    "kernel/drivers/usb/serial/cp210x.ko" \
    "kernel/drivers/net/wireguard/wireguard.ko"; do
    if [[ ! -f "$moddir/$needed" ]]; then
        echo "MISSING module: $moddir/$needed" >&2
        failed=1
    fi
done
if [[ ! -e "$moddir/modules.dep" ]]; then
    echo "MISSING modules.dep" >&2
    failed=1
fi
if [[ "$failed" -ne 0 ]]; then
    exit 1
fi
echo "module checks passed ($moddir)"
