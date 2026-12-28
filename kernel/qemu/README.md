# QEMU smoke-test harness

The NAS520 uses a Mindspeed Comcerto C2000 SoC which is not emulated by
QEMU. To protect the kernel from generic regressions (boot, initramfs,
userspace, crypto, selected modules), CI builds a separate QEMU test kernel
from the same Linux 6.12.118 source and patches with `config.fragment`
enabled, then boots it on `qemu-system-arm -M virt`.

## Files

* `config.fragment` — extra Kconfig options for `virt` (ARCH_VIRT,
  PL011, arch timer, PSCI, initramfs, devtmpfs).
* `build-qemu-kernel.sh` — prepares a separate `build-qemu` tree from the
  already-patched source in `${WORK_DIR}` and builds `zImage` with
  `ZRELADDR=0x40008000` so the decompressed kernel lands at the QEMU virt
  RAM base (`0x40000000`) plus the ARM `TEXT_OFFSET`.
* `build-initramfs.sh` — builds BusyBox armhf initramfs with production
  modules and `tests/*.sh`; expects `BUSYBOX_ARMHF` (set by Dockerfile to
  `/opt/busybox-armhf/usr/bin/busybox`).
* `run-tests.sh` — boots QEMU, captures serial output, checks markers and
  writes the log to `qemu-test.log` in the repository root (override with
  `QEMU_LOG`); it is a CI artifact only and never a release asset.
* `tests/*.sh` — guest shell tests, executed in lexical order. Each test
  must exit 0 on success and non-zero on failure. New tests are picked up
  automatically.

## Adding tests

Create `tests/NN-name.sh` using POSIX shell (BusyBox `sh`), e.g.:

```sh
#!/bin/sh
set -eu
test -r /proc/version
echo "hello from test"
```

The init script prints `QEMU-TEST-PASS <name>` / `QEMU-TEST-FAIL <name>` for
each test. The QEMU host runner fails if `QEMU-TEST-ALL-PASS` is missing, if
`QEMU-TEST-SOME-FAIL` is present, or if the log contains a kernel panic,
Oops, BUG, or "Unable to handle kernel".

## Local run

```sh
docker build -t nas520-kernel-ci kernel/
docker run --rm -v "$PWD:/repo" -v "$PWD/.cache:/cache" nas520-kernel-ci \
  bash -c '
    set -euo pipefail
    export WORK_DIR=/tmp/nas520-build KERNEL_CACHE=/cache
    ./kernel/scripts/build.sh
    ./kernel/qemu/run-tests.sh
  '
```

The QEMU run needs `qemu-system-arm` inside the container (included in
`kernel/Dockerfile`). Typical runtime is 15–30 seconds after the test kernel
is built.
