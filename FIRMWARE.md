# Comcerto C2000 PFE firmware integration

The NAS520 PFE (Packet Forwarding Engine) Ethernet driver loads four vendor
microcode blobs through `request_firmware()` at runtime. They are **proprietary
vendor firmware** extracted from the stock Zyxel NAS520 rootfs
(`/lib/firmware/`) and are **not included in this repository**.

## Files and checksums

| File | Size | SHA-256 |
|---|---:|---|
| `class_c2000.elf` | 52 632 | `592db6d023500c6fa9acf5674a4c4f53b9f45aa9c2db61af9ddfff92b565b774` |
| `tmu_c2000.elf` | 11 516 | `ab85541bb856c4742ccb3e4b03ab13dd3a580e7df0b0f54514f64cdb72939e6c` |
| `util_c2000.elf` | 46 504 | `bee8b6242b46cd21274d978092ef32c9d222db1c94bccf49247a087a660ca383` |
| `util_c2000_revA0.elf` | 45 904 | `d662e63209311e1c31d3a369ee10235fc826a6511c0ef9efae077d2cad67db80` |

## Where they come from

- The blobs are extracted verbatim from the stock Zyxel firmware image
  (`rootfs`/`/lib/firmware/` on NAS520/NAS542).
- The maintained image builder
  [`petoknm/debian-nas-build`](https://github.com/petoknm/debian-nas-build)
  extracts the needed vendor binaries and firmware from the factory Zyxel
  firmware as part of its build/boot flow; see its README and `scripts/`.
- The maintained kernel [`petoknm/linux`](https://github.com/petoknm/linux)
  contains the PFE Ethernet driver that requests these files at runtime.
- Blob-less PFE research is tracked separately in
  [`Bonstra/pfe_tools`](https://github.com/Bonstra/pfe_tools) and
  [`Bonstra/c2000doc`](https://github.com/Bonstra/c2000doc); it is not yet a
  replacement for these blobs.

If you install a custom kernel/image manually, copy the four files to
`/lib/firmware/` on the NAS:

```sh
sudo install -m 0644 class_c2000.elf tmu_c2000.elf util_c2000.elf util_c2000_revA0.elf /lib/firmware/
```

They are not needed for kernel compilation, the QEMU `virt` tests, or the
sensor module/helper. They are only needed when the PFE Ethernet driver runs
on real Comcerto hardware.

## Verify installed blobs

From this repository, point the check script at `/lib/firmware` (or another
directory containing the blobs):

```sh
./scripts/check-pfe-firmware.sh /lib/firmware
```

The script checks file presence, SHA-256 hashes and ELF magic. Do not
redistribute the blobs if you do not have the right to do so in your
jurisdiction; see [`NOTICE`](NOTICE) for licensing and provenance.

## Integration with the external kernel/build

The recommended installation path uses the maintained upstream projects:

1. Kernel: [`petoknm/linux`](https://github.com/petoknm/linux) branches
   `ls1024a-7.3.y` / `ls1024a-6.18.y`.
2. Debian image: [`petoknm/debian-nas-build`](https://github.com/petoknm/debian-nas-build)
   releases (USB-pivot install, OMV 8).
3. Firmware: extracted from the factory Zyxel firmware by the upstream build
   flow (or copied from the stock rootfs as above) and installed to
   `/lib/firmware/`.
4. Sensors: the separate
   [`zyxel-nas5xx-sensors`](https://github.com/yatotoshka/zyxel-nas5xx-sensors)
   repository contains the hwmon module, helper and Cockpit page for the
   NAS520 MCU; build its module against the external kernel tree.
