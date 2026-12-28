#!/bin/sh
set -eu
for mod in tun wireguard nfs cifs ksmbd btrfs chacha20poly1305 ovpn_dco_v2 usbserial cp210x; do
    if ! modprobe "$mod"; then
        echo "modprobe failed: $mod"
        dmesg | tail -30
        exit 1
    fi
    if ! grep -q "^${mod} " /proc/modules; then
        echo "module not present in /proc/modules: $mod"
        exit 1
    fi
done
echo "modules ok"
