#!/bin/sh
set -eu
grep -qE '^[^[:space:]]+ /tmp tmpfs ' /proc/mounts || { echo "/tmp is not mounted as tmpfs"; exit 1; }
mkdir -p /tmp/smoke
echo "hello-nas520" > /tmp/smoke/file
[ "$(cat /tmp/smoke/file)" = "hello-nas520" ] || { echo "tmpfs read/write failed"; exit 1; }
grep -qw ext4 /proc/filesystems || { echo "ext4 missing"; exit 1; }
grep -qw f2fs /proc/filesystems || { echo "f2fs missing"; exit 1; }
[ -e /dev/null ] || { echo "/dev/null missing"; exit 1; }
echo "filesystem ok"
