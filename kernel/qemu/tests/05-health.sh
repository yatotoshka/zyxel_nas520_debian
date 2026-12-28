#!/bin/sh
set -eu
dmesg > /tmp/dmesg.log || { echo "dmesg failed"; exit 1; }
if grep -E 'Kernel panic|Oops|BUG:|Unable to handle kernel|Unknown symbol' /tmp/dmesg.log; then
    echo "kernel error markers found in dmesg (see above)"
    exit 1
fi
echo "health ok"
