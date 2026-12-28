#!/bin/sh
set -eu
if dmesg | grep -E 'Kernel panic|Oops|BUG:|Unable to handle kernel|Unknown symbol' >/tmp/bad.log; then
    cat /tmp/bad.log
    exit 1
fi
echo "health ok"
