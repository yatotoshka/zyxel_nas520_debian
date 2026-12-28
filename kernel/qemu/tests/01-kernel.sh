#!/bin/sh
set -eu
echo "uname: $(uname -a)"
[ "$(uname -r)" = "6.12.118" ] || { echo "unexpected kernel release: $(uname -r)"; exit 1; }
[ "$(uname -m)" = "armv7l" ] || { echo "unexpected arch: $(uname -m)"; exit 1; }
grep -q '^Linux version 6.12.118 ' /proc/version || { echo "bad /proc/version"; exit 1; }
zcat /proc/config.gz | grep -qx 'CONFIG_IKCONFIG_PROC=y' || { echo "missing IKCONFIG_PROC"; exit 1; }
echo "kernel ok"
