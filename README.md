# Zyxel NAS520 — Debian 13 (trixie) on microSD, kernel 6.12.118 #19 in NAND

Final setup for the Zyxel NAS520 (Mindspeed/Comcerto C2000, 2× Cortex-A9): Debian
13 runs from a microSD card connected over USB3, while the custom Linux
**6.12.118 #19** kernel boots from NAND `kernel2` via the stock barebox
bootloader.

- **Release artifact:** [kernel-6.12.118-trixie](https://github.com/yatotoshka/zyxel_nas520_debian/releases/tag/kernel-6.12.118-trixie) — compact SD image + kernel uImage + checksums.
- **Release notes / checksums:** [RELEASE_TRIXIE.md](RELEASE_TRIXIE.md)
- **Full solution description:** [SOLUTION.md](SOLUTION.md)
- **Disassembly / UART console:** [DISASSEMBLY.md](DISASSEMBLY.md)

## Release

The `kernel-6.12.118-trixie` pre-release contains:

| Asset | Size | Purpose |
|---|---:|---|
| `nas520_6.12-trixie.img.zst` | 510 085 746 B | 8 GiB ext4 SD image (Debian 13.8 trixie, NetworkManager, wireguard-tools, kernel #19 modules with USB serial, Cockpit 375, PCP metrics, hwmon, sensor plugin, Transmission, persistent logs, backups); resize with `resize2fs` to fill the card |
| `uImage-6.12.118-nas520-full` | 3 280 153 B | kernel 6.12.118 #19 for NAND `kernel2` |
| `SHA256SUMS.trixie`, `MD5SUMS.trixie` | — | checksums |

Kernel 6.12.118 #19 and the trixie userspace were hardware-verified on the
NAS520. The freshly written SD image is published as a pre-release until its
first boot from a new card is verified on hardware. The older stable
`kernel-6.12.118` (#9) release remains available on GitHub Releases.

## Why this image

- **Independent, supported UI:** Cockpit 375 (from `trixie-backports`) is an
  upstream open-source project packaged in Debian and updated with normal
  `apt` security updates, not a custom management app maintained by a single
  firmware port. Untrash Desk is developed and maintained as part of the
  UntrashOS port itself.
- **Standard Debian 13 base:** `apt`, `systemd`, NetworkManager and standard
  Debian packages — no custom management layer; any extra service can be
  installed normally with `apt`.
- **Newer LTS kernel:** Linux **6.12.118** (the UntrashOS port uses 6.6 LTS)
  with the verified writable NAND driver and USB-serial support (CP210x,
  CH341, FTDI, PL2303, CDC ACM) ready for a Zigbee dongle; NAND `kernel1`
  keeps the 6.6 fallback.
- **NAS520 / NAS540 / NAS542 platform:** all three use the same Mindspeed
  C2000 hardware/software platform; the image is hardware-verified on the
  2-bay NAS520, not separately tested on the 4-bay NAS540/NAS542.
- **Recovery and transparency:** compact ext4 image with checksums, UART/TFTP
  install from stock barebox, NAND `rescue`/`backup` volumes, daily NAND
  backup and rollback material.
- **Trade-off:** UntrashOS integrates more ready-made NAS features
  (SMB/FTP/DLNA/iSCSI/cloud UI) and targets NAS542; this image focuses on a
  clean, standard Debian system for NAS520.

## Quick start: from stock Zyxel firmware

This is the **first installation** path for a NAS520 still running the stock
Zyxel firmware. You need:

- a **3.3 V USB-UART adapter** (115200 8N1, GND/TX/RX) — see
  [DISASSEMBLY.md](DISASSEMBLY.md);
- a microSD card (≥ 8 GiB, 16+ GiB recommended);
- an Ethernet cable from the NAS to your laptop (or a reachable router) and
  a **TFTP server** on the laptop/network;
- the release assets `nas520_6.12-trixie.img.zst` and
  `uImage-6.12.118-nas520-full`.

You do **not** boot the stock Linux or use its SSH shell. On power-on the
stock bootloader (barebox) is interrupted over UART, and the kernel and
barebox environment are configured from its console.

1. **Write and grow the SD image** (on your computer):
   ```sh
   zstd -dc nas520_6.12-trixie.img.zst | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync
   sudo e2fsck -f /dev/sdX
   sudo resize2fs /dev/sdX
   ```
   Put the card into the NAS. The image has no partition table; the root
   device is the whole card (`/dev/sda` on the NAS).

2. **Serve the kernel over TFTP** on the laptop (example for openSUSE; any
   TFTP server works):
   ```sh
   sudo zypper in atftp
   sudo mkdir -p /srv/tftpboot
   sudo cp uImage-6.12.118-nas520-full /srv/tftpboot/
   sudo systemctl enable --now atftpd.socket
   ```
   Note the laptop IP address (example: `192.168.1.10`).

3. **Enter the barebox console.** Connect UART (115200 8N1), power on the NAS
   and press a key during the 3-second `autoboot_timeout` to stop at the
   `Barebox-C2K >/` prompt.

4. **Flash the kernel to NAND `kernel2` from barebox.**
   First set the TFTP server address in `/env/config` (`sedit /env/config`,
   change `eth0.serverip=<laptop-ip>`, save with Ctrl-D), then:
   ```text
   Barebox-C2K >/ ethact eth0
   Barebox-C2K >/ eth0.ethaddr=<NAS-LAN-MAC>
   Barebox-C2K >/ eth0.serverip=<laptop-ip>
   Barebox-C2K >/ dhcp
   Barebox-C2K >/ ping <laptop-ip>
   Barebox-C2K >/ update -t kernel2 -d nand -m tftp -f uImage-6.12.118-nas520-full -c
   ```
   Use the MAC address printed on the NAS label/stock environment.
   `eth0` is the LAN port that works in barebox (`eth0`/PHY4); if the link
   does not come up, run `switch init` and check `phy stat`. Only `kernel2`
   is written; `kernel1` keeps the 6.6 fallback.

5. **Test Debian boot manually before changing the saved environment:**
   ```text
   Barebox-C2K >/ bootargs="console=ttyS0,115200n8 init=/etc/preinit root=/dev/sda rootwait rw rootfstype=ext4"
   Barebox-C2K >/ bootm /dev/nand0.kernel2.bb
   ```
   Debian should start from the SD card and eventually show a login prompt on
   UART (and obtain an IP via DHCP on `eth0` through NetworkManager). If `bootm` returns an error,
   barebox's boot script falls back to `kernel1`; if the kernel starts and
   panics, inspect the UART log before continuing.

6. **Make the SD boot persistent** — edit the barebox environment with the
   built-in editor (`sedit`; Ctrl-D saves):
   - `/env/config`: set `rootfs_loc=sata`, `rootfs_type=ext4` (and keep
     `eth0.serverip=<laptop-ip>` if you use TFTP);
   - `/env/bin/boot`: replace `root=/dev/sda2` with
     `root=/dev/sda ... rootwait` (keep `console=ttyS0,115200n8` and
     `init=/etc/preinit`);
   - optionally remove `pcie_gen1_only=yes` and the `mac_addr=...` line from
     `bootargs` (they were needed only by the vendor 3.2 kernel);
   - check with `cat /env/config`, `cat /env/bin/boot`, then:
     ```text
     Barebox-C2K >/ saveenv
     Barebox-C2K >/ reset
     ```
   After `saveenv` the saved environment points to the SD card; the stock
   Zyxel firmware in NAND will no longer boot by default. Keep a copy of the
   original env/NAND dump if you need a full stock restore; `kernel1` still
   holds the 6.6 fallback.

7. **First boot:** login `admin` / `lol`; SSH host keys, `/etc/machine-id`
   and the Cockpit certificate are created automatically. Find the DHCP
   address in the router or over UART (`ip -br addr show eth0`), open
   `https://<nas-ip>:9090`, and check `sensors`. If your router is not
   `192.168.0.1`, update `/etc/systemd/resolved.conf.d/10-router-dns.conf`.

## Updating from an already-installed Linux/Debian

The `/dev/mtdX` command is **only** for updating the kernel when the NAS is
already running Linux/Debian with `mtd-utils` and the SD boot environment is
already configured. Resolve the partition by name (in Linux 6.12 `kernel2` is
`/dev/mtd3`, in older 6.6 docs it was `/dev/mtd6` — never rely on the number):

```sh
MTD=$(awk '$4 ~ /"kernel2"/ {gsub(":","",$1); sub("mtd","",$1); print $1; exit}' /proc/mtd)
sudo flash_erase /dev/mtd$MTD 0 0
sudo nandwrite -p /dev/mtd$MTD uImage-6.12.118-nas520-full
```

From barebox, use the `update -t kernel2 ...` command from step 4 above.

Detailed steps, asset checksums and recovery notes are in
[RELEASE_TRIXIE.md](RELEASE_TRIXIE.md).

## Cockpit and sensors

![Cockpit overview on Debian 13 trixie](images/cockpit_ui_nas520_main.png)

Cockpit 375 (from `trixie-backports`) provides system overview, storage, networking (with `eth0` managed
by NetworkManager and WireGuard support via `wireguard-tools`), accounts,
services, logs, terminal and PCP-backed metrics history (`pcp`, `pmcd`,
`pmlogger`). The additional **NAS520 Sensors** page shows:

![NAS520 Sensors page](images/cockpit_ui_nas520_sensors.png)

- board/CPU temperature from the MCU (`38 °C` in this example);
- fan PWM duty (`0x5dc` = 30%) and PWM-based RPM estimate (`≈ 1200 rpm`);
- raw MCU tachometer register and system load/uptime.

The kernel module `nas520_mcu_hwmon` also exposes `/sys/class/hwmon/hwmon0`
(`nas520_mcu`) so the standard `sensors` command works:

```text
nas520_mcu-i2c-0-0a
Adapter: i2c-ls1024a
Fan tach raw (MCU 0x08):   51 RPM
Board (MCU):              +38.0°C
```

The raw tachometer register is labelled as raw; its conversion to RPM is not
documented. See [SOLUTION.md](SOLUTION.md) for the complete architecture,
network/sysctl configuration, NAND backups and rollback material.

## Comparison

Firmware options for the Zyxel NAS520 / NAS540 / NAS542 (Mindspeed C2000)
family, as of 22 December 2026:

| | Original Zyxel firmware | Baxi Debian 11 image | Our Debian 13 trixie image | UntrashOS 1.2.2 |
|---|---|---|---|---|
| Project | Zyxel vendor firmware | Community image by Baxi ([baxino/zyxel_nas520_debian](https://github.com/baxino/zyxel_nas520_debian)) | This repository ([`kernel-6.12.118-trixie`](https://github.com/yatotoshka/zyxel_nas520_debian/releases/tag/kernel-6.12.118-trixie)) | Separate GPL-3.0 project ([P4R4D16M4/ZyxelUntrash](https://github.com/P4R4D16M4/ZyxelUntrash)) |
| Base system | Vendor Linux 3.2.54 + BusyBox | Debian 11 (bullseye) userspace | Debian 13.8 (trixie) userspace | Debian 13 userspace |
| Kernel / boot | Linux 3.2.54 in NAND | Linux 6.6.84+nas5xx in NAND `kernel2` | Linux **6.12.118 #19** in NAND `kernel2` | Linux 6.6 LTS; loader in `kernel2` kexecs a signed A/B image |
| Root filesystem | NAND `rootfs2` (UBI) | ext4 on microSD via USB3 | ext4 on microSD via USB3 (`/dev/sda`, 8 GiB compact image + `resize2fs`) | Existing Zyxel volume or dedicated btrfs data area; erofs + dm-verity system image |
| Web UI | Zyxel vendor web UI | OpenMediaVault + Cockpit | Cockpit 375 (upstream project, `trixie-backports`) + PCP metrics history + **NAS520 Sensors** / hwmon | Untrash Desk (project-specific UI by the UntrashOS port project) |
| Hardware monitoring | Vendor UI only | Legacy OMV/Cockpit tools | `nas520_mcu_hwmon`, working `sensors`, Cockpit temperature / PWM / raw fan tach | Fan control, LEDs, buzzer integrated in Desk |
| Network / services | Vendor SMB/FTP/Web/… | OMV/Samba stack (legacy) | SSH, Cockpit, NFS/CIFS clients, ksmbd module, netfilter/nftables, bridge/VETH/VLAN/bonding, USB Wi-Fi drivers; OMV/Samba removed | Full Zyxel feature set: SMB/FTP/NFS/WebDAV/DLNA/iSCSI/Time Machine, mesh, ad filter, office/media/cloud apps |
| Updates / support | Legacy, unsupported | Debian 11 `apt`; upstream README links Mega image | Debian 13 `apt`; maintained release with checksums | Signed GitHub releases with A/B fallback |
| Installation | Stored in NAND | Write SD image, flash kernel, edit barebox env | Same; stock → barebox UART/TFTP steps in Quick start | USB-stick installer under stock firmware; can take over existing Zyxel disks |

Notes:

- **Baxi Debian 11** is the original community image for the NAS520; its
  upstream repository is `baxino/zyxel_nas520_debian`.
- **Our Debian 13 image** is built for the **NAS520 / NAS540 / NAS542**
  Mindspeed C2000 platform (2-bay and 4-bay models share the same hardware and
  software stack). It is hardware-verified on the 2-bay **NAS520**; the 4-bay
  NAS540/NAS542 have not been tested separately here.
- **UntrashOS** is a separate project focused on the NAS542; its README
  mentions NAS520/NAS540/NAS542 model reporting, but we have not tested it on
  any of these boards here.

## Hardware facts

| | |
|---|---|
| SoC | Mindspeed C2000 (`fsl,ls1024a`), 2× Cortex-A9 |
| RAM | 1 GiB |
| Storage | microSD via USB3 as `/dev/sda`; 256 MiB NAND for bootloader and kernel |
| Kernel | Linux 6.12.118 #19, uImage in NAND `kernel2`, load/entry `0x0f008000` |
| Kernel features | writable NAND driver, zram (`lzo-rle`), `/proc/config.gz`, netfilter/NF_TABLES + nft/iptables, bridge/VETH/VLAN/bonding/QoS, TUN/WireGuard, NFS/CIFS/ksmbd, USB Wi-Fi drivers, USB serial (CP210x/CH341/FTDI/PL2303/CDC ACM), thermal, LZ4 |
| Management | SSH (`admin` / `lol`), Cockpit `https://<nas-ip>:9090` |
| Network | NetworkManager DHCP profile `eth0`, `systemd-resolved`, `chrony`, `wireguard-tools` |
| Backups | NAND UBI volumes `backup`/`rescue`, daily `nand-backup.timer`; zram 256 MiB swap |
| Logs | persistent on the SD root: journald (`Storage=persistent`, capped) + rsyslog files; NAND keeps only rescue/backup/config/uImage |

## Kernel sources, CI and QEMU tests

Kernel build material is in `kernel/` (see `kernel/README.md`): the 6.12.118
Comcerto/NAS520 patch set, production config, external `ovpn-dco` and
`nas520_mcu_hwmon` modules, build/package scripts and QEMU `virt` smoke tests.
The Linux 6.12.118 tarball is downloaded from kernel.org by CI and verified by
SHA-256.

GitHub Actions (`.github/workflows/kernel.yml`) builds the kernel and modules
in a pinned Debian trixie container, runs config/DTS/module/package/firmware
checks and the QEMU regression tests (boot, userspace, crypto, production
module loading), and uploads artifacts. Pushing a tag matching `kernel-*`
(except the historical stable `kernel-6.12.118`) automatically publishes the
kernel assets (`uImage`, modules, config, System.map, checksums) and the
separate `firmware-pfe-c2000.tar.xz` asset to the GitHub Release.

`firmware/pfe-c2000/` contains the Comcerto PFE microcode extracted from the
stock Zyxel rootfs. These files are **proprietary and not covered by GPL-2.0**;
see `firmware/pfe-c2000/README.md`, `NOTICE`, and the root `COPYING` (GPL-2.0
for kernel code and scripts). The kernel build and QEMU tests do not require
the firmware blobs.

## Repository layout

| File | Purpose |
|---|---|
| `README.md` | this file |
| `SOLUTION.md` | final deployed solution: kernel, Cockpit, sensors, backups, rollback |
| `RELEASE_TRIXIE.md` | Debian 13 trixie release notes, installation and checksums |
| `SHA256SUMS.trixie`, `MD5SUMS.trixie` | checksums of the trixie release assets |
| `DISASSEMBLY.md` | case disassembly and UART console access |
| `images/` | Cockpit UI screenshots |
| `kernel/` | kernel patch/config, external modules, build scripts and QEMU tests |
| `firmware/pfe-c2000/` | proprietary PFE firmware blobs (non-GPL, see `NOTICE`) |
| `COPYING`, `NOTICE` | project license and third-party/proprietary firmware notices |
| `.github/workflows/kernel.yml` | CI build, QEMU regression tests and automatic release assets |

## Credits and licensing

The original community image and notes are the work of **Baxi**
(<https://mega.nz/folder/zwIUiaAZ#dWQR1B-A20QjlfZXmADpuQ>); this repository adds
the verified Debian 13 setup, custom kernel/modules, documentation and release
tooling. The documentation is provided as-is, without warranty. Kernel code and
build scripts are GPL-2.0 (`COPYING`); proprietary PFE firmware is separate
and covered by `firmware/pfe-c2000/README.md` and `NOTICE`.
