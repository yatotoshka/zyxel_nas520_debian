# NAS520 Linux 6.12.118 kernel build and QEMU regression tests

This directory contains the source material needed to rebuild the Zyxel
NAS520 kernel:

* `config/config-6.12.118-nas520-full` — production kernel configuration.
* `patches/6.12.118-comcerto-nas520-full.patch` — Comcerto C2000 / NAS5xx
  platform support for Linux 6.12.118.
* `patches/6.12.118-license-headers.patch` — adds missing SPDX headers to
  three new files (applied after the main patch).
* `external/nas520_mcu_hwmon/` — out-of-tree MCU hwmon module.
* `external/ovpn-dco/` — pinned OpenVPN Data Channel Offload source
  (upstream commit `8b96546accd806e7616994cf79895d8a2e40b614`).
* `scripts/` — build, packaging and regression check scripts.
* `qemu/` — QEMU `virt` smoke-test configuration, initramfs builder and
  extensible tests.

The Linux 6.12.118 tarball itself is not committed. It is downloaded from
kernel.org and verified against the pinned SHA-256:

```
08308460320e852ac0745b2be3c7ae1cd81bdad713506ed7d817ba1ec9e1a5a5  linux-6.12.118.tar.xz
```

Licensing: see repository root `COPYING` (GPL-2.0) and `NOTICE`. PFE
firmware blobs in `firmware/pfe-c2000/` are non-GPL and are not needed by
this build.

## Build in Docker

```sh
docker build -t nas520-kernel-ci kernel/
docker run --rm -v "$PWD:/repo" -v "$PWD/.cache:/cache" nas520-kernel-ci \
  bash -c 'WORK_DIR=/tmp/nas520-build KERNEL_CACHE=/cache ./kernel/scripts/build.sh'
```

The build output is written to `dist/`:

* `uImage-6.12.118-nas520-full`
* `modules-6.12.118.tar.xz` (includes `updates/ovpn-dco-v2.ko` and
  `extra/nas520_mcu_hwmon.ko`)
* `config-6.12.118-nas520-full`
* `System.map-6.12.118`
* `firmware-pfe-c2000.tar.xz` (non-GPL firmware asset, separate from kernel)
* `build-info.txt`, `SHA256SUMS.kernel`, `MD5SUMS.kernel`

`BUILD_VERSION` (default `19`) controls the kernel build number (`#19`).
`KBUILD_BUILD_VERSION` is passed to Kbuild so the running kernel version is
`6.12.118 #<BUILD_VERSION>`. Bump it together with release notes when
publishing a new image.

## Local checks

Inside the build container (or any environment with the cross toolchain,
`dtc`, `modinfo`, `mkimage`):

```sh
./kernel/scripts/check-config.sh kernel/config/config-6.12.118-nas520-full
./kernel/scripts/check-dts.sh /tmp/nas520-build/build/arch/arm/boot/dts/mindspeed/zyxel-nas520.dtb
./kernel/scripts/check-modules.sh /tmp/nas520-build/modules-root
./kernel/scripts/check-firmware.sh
./kernel/scripts/check-package.sh dist
```

## QEMU smoke and regression tests

QEMU cannot emulate the Comcerto C2000 SoC (PFE, NAND, MCU, SATA, GIC
peripherals are hardware-specific). The QEMU tests therefore build a
**separate test kernel** from the same source tree and patches with a small
config fragment for QEMU `virt` (`ARCH_VIRT`, `ARM_ARCH_TIMER`, PSCI,
PL011, initramfs), then boot it with a BusyBox armhf initramfs. The
production config and `uImage` are not changed.

```sh
docker run --rm -v "$PWD:/repo" -v "$PWD/.cache:/cache" nas520-kernel-ci \
  bash -c '
    set -euo pipefail
    export WORK_DIR=/tmp/nas520-build KERNEL_CACHE=/cache
    ./kernel/scripts/build.sh
    ./kernel/qemu/run-tests.sh
  '
```

The tests live in `kernel/qemu/tests/*.sh` and are copied into the initramfs
automatically; add a new executable shell script there to extend coverage.
The host runner fails if any test fails, if a `Kernel panic`/`Oops`/`BUG:`
message appears, or if the guest does not reach the `QEMU-TEST-ALL-PASS`
marker before the timeout. See `kernel/qemu/README.md` for details.

What is covered:

* boot of the 6.12.118 kernel to userspace without panic/oops;
* `uname -m` armv7l and `/proc/version` version check;
* proc/sys/devtmpfs and tmpfs read/write;
* loading the production-built modules (including `ovpn_dco_v2`,
  `chacha20poly1305`, `wireguard`, `nfs`, `cifs`, `ksmbd`, `usbserial`
  and `cp210x`), with dependency resolution;
* loading `chacha20poly1305`, `chacha_neon` and `poly1305_arm` modules and
  checking `chacha20`/`poly1305` algorithm registration in `/proc/crypto`.

Hardware-specific drivers (PFE, NAND, MCU, Comcerto peripherals) are
validated by compile-time checks, config assertions and DTS checks; they
still require a hardware smoke test on the NAS before a release.

## GitHub Actions and releases

* `.github/workflows/kernel.yml` runs on pull requests, pushes to `main`,
  `workflow_dispatch`, and tags matching `kernel-*`: it builds the production
  kernel, runs config/DTS/module/package/firmware checks and the QEMU tests,
  and uploads artifacts.
* The same workflow's `release` job runs automatically on tags matching
  `kernel-*` (except the historical stable tag `kernel-6.12.118`): it
  publishes `dist/*` to the GitHub Release for that tag. Tags ending in
  `-rc*` (for example `kernel-6.12.119-rc1`) are published as pre-releases.
  Already published releases are never modified: if a release already exists
  for the tag, the job fails with an error instead of re-uploading assets.
  The QEMU test log (`qemu-test.log` in the repository root) is uploaded as
  a separate CI artifact and is not part of the release assets.

Workflows run only with `GITHUB_TOKEN`; pull requests cannot publish
releases. Enable branch protection and require the CI job before merging.
