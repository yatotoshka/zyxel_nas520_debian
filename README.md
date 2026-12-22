# Zyxel NAS520 — Debian 11 on microSD, kernel in NAND

Debian 11 (Bullseye) on a Zyxel NAS520 (Mindspeed C2000, dual Cortex-A9).
The system lives on a microSD card connected over USB3; the kernel is flashed
into NAND and started by the stock barebox bootloader.

This repository contains the **hardware-verified installation procedure** for
the community image: the kernel in `kernel2`, then the SD card as root
filesystem.

> The full, detailed guide is in **[INSTALL_GUIDE.md](INSTALL_GUIDE.md)**
> (English: flash layout, TFTP, barebox env, watchdog, fan, rollback,
> troubleshooting).
>
> Upgrade of an installed system to Debian 12 and 13 is covered in
> **[UPGRADE_GUIDE.md](UPGRADE_GUIDE.md)** (English). The upgrade keeps
> the NAND kernel untouched and changes only the userspace on the SD card.
>
> **New image (21.12.2026):** a cleaned image with Linux **6.12.118 (#9)**
> (SMP/NO_HZ, LED/buzzer, safe watchdog) is published in
> **[Releases](https://github.com/yatotoshka/zyxel_nas520_debian/releases/tag/kernel-6.12.118)**
> — see **[RELEASE_6.12.md](RELEASE_6.12.md)**. It keeps the Debian 11 base
> and can be upgraded to Debian 12/13 right after first boot using the same
> **[UPGRADE_GUIDE.md](UPGRADE_GUIDE.md)**. ⚠️ First boot of the cleaned 6.12
> image is verified on hardware; the full bookworm → trixie upgrade on that
> image is **not fully tested** (partially tested; the upgrade path itself was
> verified on the original bullseye + 6.6 image).
>
> Disassembly and UART access: **[DISASSEMBLY.md](DISASSEMBLY.md)**
> (English; photos in **[images/](images/)**; see also `INSTALL_GUIDE.md §13`).
>
> **Final deployed solution (this unit):** Debian 13.8 (trixie), kernel
> **6.12.118 #17** in NAND `kernel2`, Cockpit 337 with PCP metrics history and
> the **NAS520 Sensors** page, hwmon module + `sensors`, zram swap, DHCP,
> NAND backups and rollback images — see **[SOLUTION.md](SOLUTION.md)**.
>
> **Debian 13 trixie release artifact:** compact 8 GiB SD image
> `nas520_6.12-trixie.img.zst` + kernel `uImage-6.12.118-nas520-zram-vpn` in
> the new [`kernel-6.12.118-trixie`](https://github.com/yatotoshka/zyxel_nas520_debian/releases/tag/kernel-6.12.118-trixie)
> pre-release — see **[RELEASE_TRIXIE.md](RELEASE_TRIXIE.md)**. The older
> stable release `kernel-6.12.118` (#9) and its checksums remain unchanged.

---

## Status

Status (tested on a real NAS520 unless marked ⚠️):

| Item | State |
|------|-------|
| Kernel flashed to `kernel2` (mtd6), read back and compared | ✅ done |
| Debian boots from microSD (`root=/dev/sda`) | ✅ done |
| barebox env edited (`rootfs_loc=sata`, `root=/dev/sda`, `rootwait`) | ✅ done |
| Unattended boot after `reset` | ✅ done |
| Both watchdogs, fan and temperature | ✅ checked |
| Upgrade bullseye → bookworm → trixie in place | ✅ done (19.11.2026) |
| Cockpit 337 + 45Drives 4.6.4 / 0.5.14 / 0.1.14 on trixie | ✅ done |
| Cleaned image with kernel 6.12.118 (#9) | ✅ first boot verified (21.12.2026) |
| Full 12/13 upgrade on the cleaned 6.12 image | ⚠️ not fully tested (partial) |

`uloader`, `barebox`, `config`, `kernel1`, `rootfs1`, `rootfs2` and `reserved`
are **not** modified. Only `kernel2` and the `env` partition differ from stock.

---

## Comparison

Four ways to run a Zyxel NAS520 (as of 21.12.2026):

| | Original Zyxel firmware | Debian 11 bullseye (cleaned 6.12 image) | Updated Debian (bullseye → trixie) | ZyxelUntrash (UntrashOS 1.2.2) |
|---|---|---|---|---|
| Base system | Vendor Linux **3.2.54** + BusyBox (slot 2 firmware `V5.21(AASZ.5)C0` on our unit) | **Debian 11 (bullseye)** userspace, sanitized | **Debian 13 (trixie)** userspace (via bookworm) | **Debian 13** userspace |
| Kernel / boot | Linux **3.2.54**, NAND `kernel2` | **Linux 6.12.118 (#9)** in NAND `kernel2` ([RELEASE_6.12.md](RELEASE_6.12.md)) | **Linux 6.12.118 (#9)** in NAND `kernel2`; the upgrade changes only the SD userspace ([UPGRADE_GUIDE.md](UPGRADE_GUIDE.md)) | **Linux 6.6 LTS**; loader in `kernel2` kexecs a signed A/B system image |
| Root filesystem | NAND `rootfs2` (UBI) | **ext4 on the whole microSD** via USB3 (`/dev/sda`, no partitions) | Same ext4 microSD (`/dev/sda`) | `/.untrash` on an existing Zyxel volume (ways B/C) or its own btrfs data area (way A); erofs + dm-verity system image |
| Management UI | Zyxel vendor web UI | OpenMediaVault + Cockpit (`:9090`) kept in the cleaned image | Cockpit 337 + 45Drives 4.6.4 / 0.5.14 / 0.1.14 after OMV cleanup | Untrash Desk (browser desktop) |
| Updates / support | Legacy/unsupported; not maintained here | Debian `apt`; upgrade path in `UPGRADE_GUIDE.md` | Debian 13 `apt` | Self-update from signed GitHub releases; A/B fallback |
| Notable extras | Original vendor features (legacy) | Cockpit-based UI, RAID self-healing, CPU-friendly sparse backups, clean image (`admin` / `lol`) | Modern Debian packages, Samba/SSH/Cockpit, OMV removed | Full Zyxel feature replacement: SMB/FTP/NFS/WebDAV/DLNA/iSCSI/Time Machine, ad filter, UntrashMesh, office/media/cloud apps, smart home, USB key |
| Footprint (measured) | — | 751 packages, 1.9 GiB on SD (measured on the original bullseye + 6.6 image) | 810 packages, 2.3 GiB on SD (measured on the original bullseye + 6.6 image) | USB stick image ≈270 MB download (upstream) |
| Status on our NAS520 | ❌ legacy/unsupported, not usable as a working NAS | ✅ first boot verified (21.12.2026); full upgrade ⚠️ **partially tested** | ✅ full upgrade verified on original bullseye + 6.6 (19.11.2026); ⚠️ **partially tested** on the cleaned 6.12 image | ⚠️ upstream targets the 4-bay **NAS542** (installer/hardware reference); **not verified on NAS520** here |

[UntrashOS](https://github.com/P4R4D16M4/ZyxelUntrash) is a separate GPL-3.0
project (release 1.2.2); its data above comes from the upstream README and user
guide. It installs from a USB stick under the stock firmware and can restore the
stock firmware from the backup it takes. We have **not** tested it on the
NAS520; the upstream installer and hardware reference are written for the
NAS542.

> **Experimental f2fs variant:** an experimental build of the cleaned 6.12
> image with an **f2fs** root filesystem instead of ext4 is published as the
> pre-release
> [`kernel-6.12.118-f2fs`](https://github.com/yatotoshka/zyxel_nas520_debian/releases/tag/kernel-6.12.118-f2fs)
> — see **[F2FS_EXPERIMENTAL.md](F2FS_EXPERIMENTAL.md)**. The asset is a
> **compact 4 GiB raw image** that is grown to the card size with
> `resize.f2fs` after flashing. It is **experimental** but **boot-tested on
> NAS520 hardware** (manual UART boot + persistent barebox env,
> 21.12.2026); the upgrade path on f2fs remains untested. It does not
> replace the stable ext4 release above.

---

## Hardware facts

| | |
|---|---|
| SoC | Mindspeed C2000 (`fsl,ls1024a`), 2× Cortex-A9 |
| RAM | 1 GiB |
| SPI NOR | 1 MiB: `uloader` 256K, `barebox` 512K, `env` 256K |
| NAND | 256 MiB, 2K pages, 128K erase blocks |
| microSD | via USB3 (dwc3) → visible as **`/dev/sda`** |
| LAN | 2 ports behind an AR8328 switch; `eth0` = PHY4, `eth1` = PHY6 |
| Kernel | uImage, uncompressed, DTB built in, load/entry `0x0f008000` |
| initrd | not needed (ext4, USB, xHCI, dwc3, sd are built in) |

The image is **ext4 on the whole card**, with no partition table — that is why
`root=/dev/sda` and not `/dev/sda1` or `/dev/mmcblk0p1`.

---

## Quick start

1. **Write the image to the microSD** (`dd`/BalenaEtcher/Rufus) and grow the
   filesystem: `e2fsck -f /dev/sdX && resize2fs /dev/sdX`.
   For the 6.12 release: `zstd -dc nas520_6.12.img.zst | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync`
   (its ext4 already spans 58.2 GiB; `resize2fs` only if the card is larger).
2. **Flash the kernel to NAND** — either from barebox
   (`update -t kernel2 -d nand -m tftp -f uImage -c`) or from Linux
   (`flash_erase /dev/mtd6 0 0 && nandwrite -a -p /dev/mtd6 uImage`).
   For the 6.12 release use `uImage-6.12.118-nas520-xz` from Releases
   (rename to `uImage` or pass `-f uImage-6.12.118-nas520-xz`).
3. **Test once by hand** in barebox, before touching the saved settings:

   ```text
   bootargs="console=ttyS0,115200n8 init=/etc/preinit root=/dev/sda rootwait rw rootfstype=ext4"
   bootm /dev/nand0.kernel2.bb
   ```

4. **Make it permanent** — edit `/env/config` and `/env/bin/boot` with `sedit`,
   then `saveenv`, `reset`:

   ```text
   /env/config:      rootfs_loc=sata        (was nand)
                     rootfs_type=ext4       (was ubifs)
                     eth0.serverip=<your TFTP/HTTP host>
   /env/bin/boot:    root=/dev/sda2 → /dev/sda ... rootwait
   ```

Expected kernel command line after step 4:

```text
console=ttyS0,115200n8 init=/etc/preinit  ip=dhcp root=/dev/sda \
  rootfstype=ext4 rootwait rw noinitrd mtdparts=… usb3_internal_clk=yes
```

> **Optional / legacy:** taking a dump of the original SPI/NAND flash is not
> required for installation and lives in **[STOCK_BACKUP.md](STOCK_BACKUP.md)**.
> The stock Zyxel firmware (Linux 3.2.54) is legacy/unsupported and not usable
> as a working NAS; that document is archival only. Note: the full stock
> rollback in `INSTALL_GUIDE.md` §11 restores `kernel2` and `env` from your own
> pre-install dump — if you skip the dump, that rollback is unavailable.

---

## Upgrading an installed system

Already running the image and want Debian 12 or 13 with the same kernel in
NAND? Use **[UPGRADE_GUIDE.md](UPGRADE_GUIDE.md)**. The full upgrade path was
verified on the original bullseye image with kernel 6.6 (19.11.2026); on the
cleaned 6.12 image it is only **partially tested** (first boot verified, full
upgrade cycle not yet run). Short version:

```bash
# on the NAS, as root
# 0. take a full SD image from a laptop first (dd | zstd)
sudo sh /tmp/bullseye-cleanup.sh
# point /etc/apt/sources.list at bookworm, then:
sudo nohup sh /tmp/dist-upgrade.sh bookworm >/dev/null 2>&1 &
# reboot, check, switch sources to trixie, run it again
```

Pitfalls met on real hardware (SSH `AllowGroups`, `wd_keepalive` vs
`watchdog`, `smartd` with no disks, OMV `monit` leftovers, 45Drives packages
for armhf) are documented there with fixes.

---

## Default credentials

| | |
|---|---|
| Console / SSH | `admin` / `lol` |
| Cockpit | `https://<nas-ip>:9090` — `admin` / `lol` |

Change them after installation.

---

## What the image provides

From the upstream project:

- **Cockpit instead of OpenMediaVault** — on-demand UI, near-zero idle load.
- **RAID self-healing** — `/usr/local/bin/raid-auto-rebuild.sh`,
  udev rule `99-raid-rebuild.rules`, logging via `journalctl -t raid-auto`.
- **CPU-friendly backups** — raw dumps with `conv=sparse`.
- **Stability** — read-write enforcement after disk timeouts, action logging.

Optional post-install cleanup **for the original image** (not required to boot;
no re-flash). On the cleaned 6.12 image these fixes are already applied, so this
script is not needed there:

```bash
curl -fsSL https://raw.githubusercontent.com/yatotoshka/zyxel_nas520_debian/main/tools/postinstall.sh -o /tmp/postinstall.sh
sudo sh /tmp/postinstall.sh --check   # preview
sudo sh /tmp/postinstall.sh           # apply
```

It stops the duplicate watchdog feeder (removes `Device or resource busy`
spam), masks the never-starting `fancontrol.service`, and prints watchdog,
temperature and fan state. It is versioned, safe to re-run, records applied
fixes in `/var/lib/nas520-postinstall/applied.log`, and reverts by restoring
`nas_keep_alive.sh.orig` plus `systemctl unmask fancontrol`.

---

## Repository layout

| File | Purpose |
|------|---------|
| `README.md` | this file |
| `DISASSEMBLY.md` | disassembly & UART access guide (English) |
| `SOLUTION.md` | final deployed solution: Debian 13 trixie, kernel 6.12.118 #17, Cockpit + PCP + NAS520 Sensors, hwmon/`sensors`, zram, NAND backup/rollback |
| `RELEASE_TRIXIE.md` | Debian 13 trixie image + kernel 6.12.118 #17 release artifact (pre-release `kernel-6.12.118-trixie`) |
| `SHA256SUMS.trixie`, `MD5SUMS.trixie` | checksums of the trixie release assets |
| `images/` | photos for DISASSEMBLY.md / INSTALL_GUIDE §13 and Cockpit UI screenshots |
| `INSTALL_GUIDE.md` | complete installation guide (English): flashing, env, rollback |
| `UPGRADE_GUIDE.md` | guide (English): bullseye → bookworm → trixie, in place |
| `RELEASE_6.12.md` | cleaned image with kernel 6.12.118 (#9): download, checksums, upgrade path |
| `F2FS_EXPERIMENTAL.md` | experimental f2fs-root variant of the 6.12 image (pre-release `kernel-6.12.118-f2fs`; boot-tested on NAS520 hardware, upgrade untested) |
| `STOCK_BACKUP.md` | legacy/optional: dumping the original Zyxel flash (English; stock firmware legacy/unsupported) |
| `SHA256SUMS`, `MD5SUMS` | checksums of the 6.12 release assets |
| `tools/bullseye-cleanup.sh` | upgrade helper: removes OMV/PHP/Salt/nginx and the 3.2 kernel (Debian 11 → 12/13; tested on original 6.6 image, not on 6.12 image) |
| `tools/dist-upgrade.sh` | upgrade helper: unattended release upgrade with logging (same testing status) |
| `tools/post-upgrade-check.sh` | upgrade helper: read-only health check after a release step |
| `tools/omv-cleanup.sh` | upgrade helper: removes OMV leftovers (`monit`, `folder2ram`, cron) |
| `tools/postinstall.sh` | legacy fix for the original bullseye image; a no-op / not needed on the cleaned 6.12 image |
| `tools/envfs.py` | niche but useful for advanced users: extract/build the barebox `env` image (backup/restore/env editing) |
| `.gitignore` | images and dumps are not committed |

---

## Notes for maintainers

- `root=/dev/sda` (whole card, no partition table), `rootwait` is required.
- `init=/etc/preinit` must stay: it runs `zy-nand-get` / `zy-hw-init` and then
  `exec /sbin/init`.
- `pcie_gen1_only=yes` and the `mac_addr=…` line in `bootargs` were needed by
  the vendor 3.2 kernel only; kernel 6.6 boots without them (they just add
  noise to the command line).
- Two independent watchdogs: the SoC WDT (15 s) and an external MCU watchdog
  (~60 s) petted through `0x904700D0`. See INSTALL_GUIDE §9.4. In the 6.12
  image `/usr/local/bin/nas_keep_alive.sh` only checks `/proc/mcu_wdt` and does
  not write `0x904700D0` directly (that register shares `GPIO_OUT[63:32]` with
  the LEDs).
- Kernel panic does not reboot by itself (`PANIC_TIMEOUT=0`); the MCU watchdog
  power-cycles the board after ~60 s back into barebox. Over serial you can
  force a reboot with `BREAK` + `b` (SysRq).

---

## Credits

The system image, its scripts and the original notes are the work of **Baxi**:

<https://mega.nz/folder/zwIUiaAZ#dWQR1B-A20QjlfZXmADpuQ>

This repository adds a verified installation procedure and small tooling for
it. The original image is not modified here; the **6.12 image** in Releases is
an additional cleaned, repackaged derivative with updated kernel drivers and
board fixes, provided as-is.

## Licensing

No license was published with the original image or scripts, so they remain
the property of their author and are only referenced, not redistributed. The
documentation and helper scripts in this repository are provided as-is, without
any warranty — flashing a bootloader-adjacent device is done at your own risk.
