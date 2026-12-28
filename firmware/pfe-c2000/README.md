# Comcerto C2000 PFE firmware

This directory contains the PFE (Packet Forwarding Engine) microcode required
by the `mindspeed,comcerto-2000-pfe` Linux driver on the Zyxel NAS520/NAS542
(Comcerto C2000 / LS1024A SoC) via `request_firmware()`.

## Files

| File | Size | SHA-256 |
|---|---:|---|
| `class_c2000.elf` | 52 632 | `592db6d023500c6fa9acf5674a4c4f53b9f45aa9c2db61af9ddfff92b565b774` |
| `tmu_c2000.elf` | 11 516 | `ab85541bb856c4742ccb3e4b03ab13dd3a580e7df0b0f54514f64cdb72939e6c` |
| `util_c2000.elf` | 46 504 | `bee8b6242b46cd21274d978092ef32c9d222db1c94bccf49247a087a660ca383` |
| `util_c2000_revA0.elf` | 45 904 | `d662e63209311e1c31d3a369ee10235fc826a6511c0ef9efae077d2cad67db80` |

Verify with:

```sh
(cd firmware/pfe-c2000 && sha256sum -c SHA256SUMS)
```

## Origin and licensing

The files were extracted from the stock Zyxel NAS520 firmware rootfs
(`/lib/firmware/`). They are not shipped by any Debian package and are not
part of the GPL-2.0 kernel source tree or kernel patch.

**These files are proprietary vendor firmware, are NOT covered by GPL-2.0,
and are not relicensed by this project.** All rights remain with the
respective owners (Zyxel / Freescale / Mindspeed). They are included here
only for interoperability with genuine Zyxel NAS520 hardware; no warranty is
provided. If you do not have the right to redistribute them, remove this
directory.

## Runtime installation

The Linux PFE driver loads them from `/lib/firmware/` on the NAS:

```sh
sudo install -m 0644 firmware/pfe-c2000/*.elf /lib/firmware/
```

They are not required by the kernel build, the QEMU test kernel, or the CI
smoke tests. They are not loaded by the QEMU `virt` machine (the Comcerto
SoC/PFE is not emulated).
