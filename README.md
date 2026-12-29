# Zyxel NAS520 — Debian migration and hardware guide

Practical guide for replacing the stock Zyxel firmware on the **Zyxel NAS520**
(Mindspeed/Comcerto C2000 / LS1024A, 2× Cortex-A9) with Debian, including
disassembly/UART photos, backup/recovery notes and links to the maintained
upstream projects.

> **Scope:** this repository is now a documentation/guide repository and an
> archive of previously published NAS520 images. Kernel development is
> maintained in the upstream projects below.

## Screenshot

![NAS520/NAS5xx Sensors Cockpit page](images/cockpit_ui_nas5xx_sensors.png)

The **NAS5xx Sensors** Cockpit page (maintained in
[`zyxel-nas5xx-sensors`](https://github.com/yatotoshka/zyxel-nas5xx-sensors))
shows board/CPU temperature and raw MCU tach from the MCU, fan PWM duty and
PWM-based RPM estimate, plus load average and uptime.

## Current recommended stack

- **Kernel:** [`petoknm/linux`](https://github.com/petoknm/linux) — branches
  `ls1024a-7.3.y` and `ls1024a-6.18.y`, with NAS520/NAS540/NAS542 support,
  PFE Ethernet (using vendor firmware blobs), NAND BCH, USB3, SATA, PCIe,
  cpufreq, hardware crypto/XOR engines and NAS5xx platform drivers.
- **Debian images:** [`petoknm/debian-nas-build`](https://github.com/petoknm/debian-nas-build)
  — reproducible Debian 13 (trixie) + OpenMediaVault 8 image builder with
  ready-made releases and USB-pivot installation.
- **Alpine alternative:** [`petoknm/alpine-nas-build`](https://github.com/petoknm/alpine-nas-build)
  — Alpine Linux image builder using Linux 7.3.x.
- **Sensors and Cockpit:** [`zyxel-nas5xx-sensors`](https://github.com/yatotoshka/zyxel-nas5xx-sensors)
  — GPL-2.0 hwmon module (`nas5xx_mcu_hwmon`), JSON helper and Cockpit sensor
  page for NAS520/NAS540/NAS542 board MCUs; builds against the external kernel.
- **Blob-less PFE research:** [`Bonstra/pfe_tools`](https://github.com/Bonstra/pfe_tools)
  and [`Bonstra/c2000doc`](https://github.com/Bonstra/c2000doc) — unofficial
  Comcerto 2000 documentation and reverse-engineering tools. Blob-less PFE is
  still work in progress; the stock proprietary PFE microcode is still needed
  for normal networking.
- **Firmware:** the PFE microcode is extracted from the stock Zyxel firmware
  by the upstream build flow; see [`FIRMWARE.md`](FIRMWARE.md) for hashes,
  installation and verification.

- **Our documentation and legacy image:** NAS520 Sensors/Cockpit notes in
  [`SOLUTION.md`](SOLUTION.md) and the legacy trixie image notes in
  [`RELEASE_TRIXIE.md`](RELEASE_TRIXIE.md).

## Start here

| Document | What it covers |
|---|---|
| [`INSTALL_GUIDE.md`](INSTALL_GUIDE.md) | Installing or migrating to Debian: primary USB-pivot path (no disassembly) and manual UART/barebox recovery path |
| [`DISASSEMBLY.md`](DISASSEMBLY.md) | Case disassembly, board photos, UART wiring and console access |
| [`STOCK_BACKUP.md`](STOCK_BACKUP.md) | Optional SPI/NAND backup before modifying the NAS |
| [`FIRMWARE.md`](FIRMWARE.md) | Proprietary PFE firmware provenance, checksums, installation and integration with the external kernel/build |
| [`SOLUTION.md`](SOLUTION.md) | Legacy reference configuration for our Debian 13 trixie + kernel 6.12.118 #19 + Cockpit/PCP/NAS520 Sensors image |
| [`RELEASE_TRIXIE.md`](RELEASE_TRIXIE.md) | Legacy `kernel-6.12.118-trixie` release assets and checksums |
| [`NOTICE`](NOTICE) | Licensing, attribution and proprietary firmware provenance |

## Installation at a glance

### No-disassembly installation (recommended)

The Debian image from `petoknm/debian-nas-build` supports the stock Zyxel
USB-pivot boot path:

1. Download a release image from
   [`petoknm/debian-nas-build` releases](https://github.com/petoknm/debian-nas-build/releases)
   and verify its checksums.
2. Write the `.img.zst` image to a USB flash drive.
3. Insert the USB drive into a powered-off NAS and turn it on.
4. The stock barebox/USB-pivot starts first; its init script flashes the new
   kernel to the alternate NAND slot, updates the bootloader environment,
   beeps and reboots.
5. The NAS boots native Debian from the USB drive.

No UART or case disassembly is required for this path, provided the stock
USB-pivot scripts and bootloader environment are intact. See
[`INSTALL_GUIDE.md`](INSTALL_GUIDE.md) for details, safety notes and rollback.

### UART / recovery path

UART over a 3.3 V USB-UART adapter at **115200 8N1** is still useful for
recovery, manual barebox/TFTP flashing, viewing boot logs and hardware
debugging. It requires opening the case — see [`DISASSEMBLY.md`](DISASSEMBLY.md)
and [`INSTALL_GUIDE.md`](INSTALL_GUIDE.md).

## Photos

Available photos are in [`images/disassembly/`](images/disassembly/):
case/chassis overview, main PCB front/back and the current UART adapter
wiring. Missing stages are shown as clearly marked `PHOTO PENDING` SVG
placeholders and will be replaced with real photos. The PCB photo has the
device barcode/serial label redacted and all photos have EXIF metadata
stripped.

## Hardware at a glance

| | |
|---|---|
| SoC | Mindspeed/Comcerto C2000 (Freescale/NXP LS1024A), 2× Cortex-A9 |
| RAM | 1 GiB |
| Storage | Dual SATA bays, microSD via USB3 / USB3 ports, 256 MiB NAND |
| Boot | Stock barebox; NAND `kernel1` fallback and `kernel2` slot |
| Network | PFE/GEMAC Gigabit Ethernet (requires PFE firmware blobs) |
| Console | UART0 `ttyS0`, 3.3 V, 115200 8N1 |
| Sensors | Board MCU on I2C bus 0 (`0x0a`): temperature and raw fan tach |

## Legacy releases

The previously published releases in this repository — including
`kernel-6.12.118-trixie`, `kernel-6.12.118` and the experimental f2fs
image — remain available under [GitHub Releases](https://github.com/yatotoshka/zyxel_nas520_debian/releases).
Their assets and checksums are not modified. New installations should use the
maintained `petoknm` projects above.

## Credits and licensing

The original community image and notes are the work of **Baxi**
(<https://mega.nz/folder/zwIUiaAZ#dWQR1B-A20QjlfZXmADpuQ>). Kernel support for
LS1024A/NAS5xx is maintained by the upstream projects listed above;
`Bonstra/pfe_tools` and `Bonstra/c2000doc` document the PFE reverse-engineering
work. The documentation here is provided as-is, without warranty. See
[`NOTICE`](NOTICE) for attribution and proprietary firmware notes.
