#!/usr/bin/env bash
# Regression checks for production kernel configuration.
set -euo pipefail
cfg="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)/kernel/config/config-6.12.118-nas520-full}"
[[ -r "$cfg" ]] || { echo "config not readable: $cfg" >&2; exit 1; }

required=(
    "CONFIG_ARM_APPENDED_DTB=y"
    "CONFIG_ARCH_COMCERTO=y"
    "CONFIG_ARM_GIC=y"
    "CONFIG_CPU_V7=y"
    "CONFIG_SMP=y"
    "CONFIG_NETFILTER=y"
    "CONFIG_NF_TABLES=y"
    "CONFIG_TUN=m"
    "CONFIG_WIREGUARD=m"
    "CONFIG_USB_SERIAL=m"
    "CONFIG_USB_SERIAL_CP210X=m"
    "CONFIG_USB_SERIAL_CH341=m"
    "CONFIG_USB_SERIAL_FTDI_SIO=m"
    "CONFIG_USB_SERIAL_PL2303=m"
    "CONFIG_USB_ACM=m"
    "CONFIG_BTRFS_FS=m"
    "CONFIG_F2FS_FS=y"
    "CONFIG_NFS_FS=m"
    "CONFIG_NFSD=m"
    "CONFIG_CIFS=m"
    "CONFIG_SMB_SERVER=m"
    "CONFIG_IKCONFIG_PROC=y"
    "CONFIG_CRYPTO_CHACHA20POLY1305=m"
    "CONFIG_CRYPTO_CHACHA20_NEON=m"
    "CONFIG_CRYPTO_POLY1305_ARM=m"
    "CONFIG_DEVTMPFS=y"
    "CONFIG_BLK_DEV_INITRD=y"
)
failed=0
for opt in "${required[@]}"; do
    if ! grep -qx "$opt" "$cfg"; then
        echo "MISSING config: $opt" >&2
        failed=1
    fi
done
for opt in "CONFIG_MODULE_SIG=y" "CONFIG_MODVERSIONS=y"; do
    if grep -qx "$opt" "$cfg"; then
        echo "UNEXPECTED config: $opt" >&2
        failed=1
    fi
done
if [[ "$failed" -ne 0 ]]; then
    echo "config regression check failed" >&2
    exit 1
fi
echo "config checks passed ($cfg)"
