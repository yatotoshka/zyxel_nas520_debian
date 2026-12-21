# NAS520 image: Debian 11 + kernel 6.12.118 (#9)

Cleaned microSD image for Zyxel NAS520 (Comcerto C2000) based on the original
Debian 11 (bullseye) image, with Linux **6.12.118 (#9)** in NAND (`kernel2`) and
board fixes. After the first boot you can immediately upgrade the userspace to
fresh Debian (bookworm → trixie) following [UPGRADE_GUIDE.md](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/UPGRADE_GUIDE.md),
without reflashing the kernel.

> ⚠️ **Testing status:** first boot of the cleaned 6.12 image is verified on
> hardware (2 CPUs, 0 RCU stalls, services, `admin/lol`, SSH host keys,
> machine-id, LED/buzzer, watchdog). The full **bookworm → trixie upgrade on
> this 6.12 image has not been tested yet** — the upgrade path was verified on
> the original bullseye image with kernel 6.6; treat the upgrade on the 6.12
> image as **partially tested**. Disassembly and UART access:
> [DISASSEMBLY.md](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/DISASSEMBLY.md) (photos in [`images/`](https://github.com/yatotoshka/zyxel_nas520_debian/tree/main/images)).

## Release assets

[Releases: `kernel-6.12.118`](https://github.com/yatotoshka/zyxel_nas520_debian/releases/tag/kernel-6.12.118)

| File | Size | Purpose |
|------|------|---------|
| `nas520_6.12.img.zst` | 599 153 030 B (≈571 MiB) | SD rootfs image: ext4, 58.2 GiB, no partition table (`root=/dev/sda`); sanitized |
| `uImage-6.12.118-nas520-xz` | 2 801 005 B | kernel 6.12.118 #9 for NAND `kernel2` (mtd6) |
| `SHA256SUMS`, `MD5SUMS` | — | checksums of the assets |

Important: the image contains modules for kernel **6.12.118**
(`/lib/modules/6.12.118`) and PFE firmware — flash **`uImage-6.12.118-nas520-xz`**
to `kernel2` (see below), otherwise the old 6.6 uImage will not match its modules.

## What is inside

- **Debian 11 (bullseye)** userspace as in the original image (OMV/Cockpit kept),
  but sanitized:
  - removed personal data: logs and journal, `.bash_history`, `/root/.ssh`,
    SSH host keys, old `/etc/machine-id`, personal OMV/Samba/Salt records
    (HDD UUIDs/serials, shares), DHCP leases, old TLS keys; regenerated
    `ssl-cert-snakeoil` and a new `admin` password hash for the documented
    default `lol`;
  - `/etc/machine-id` is empty and generated on first boot;
  - SSH host keys are generated on first boot (`/etc/preinit`).
- **Kernel 6.12.118 #9**:
  - SMP: both Cortex-A9 cores, CPU1 bring-up fixed;
  - NO_HZ_IDLE + `always-on` TWD (WFI idle, no `idle=poll`);
  - SPI0 disabled (works around the `spi-nor` hang caused by the missing
    serial clock gate) + blacklist `spi_nor`/`spi_dw_mmio`/`spi_dw`;
  - LEDs: `default-on`/`disk-activity` triggers, `nas-watchdog.service` works;
    `nas_keep_alive.sh` no longer writes `0x904700D0` (would clobber LEDs) and
    only checks `/proc/mcu_wdt`;
  - PWM5 buzzer: sysfs `play`/`tone` and legacy `buzzerc`; there is no audio
    codec on the board (`CONFIG_SOUND`/`MEDIA_SUPPORT` not enabled, same as stock).
- SD rootfs: ext4 on the whole card, label `SD_SYSTEM`, 58.2 GiB.
- Login: **`admin` / `lol`**, `sudo` without password (as in the original image).

## Installation

1. Write the SD image to a card **≥ 58.2 GiB**:
   ```sh
   zstd -dc nas520_6.12.img.zst | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync
   sudo e2fsck -f /dev/sdX
   # resize2fs /dev/sdX — only if the card is larger than 58.2 GiB
   ```
2. Flash the kernel to NAND **`kernel2` (mtd6)** per [INSTALL_GUIDE.md §8](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/INSTALL_GUIDE.md#8-flashing-the-kernel-to-nand):
   the `uImage-6.12.118-nas520-xz` asset (from barebox via TFTP or from Linux
   `flash_erase` + `nandwrite`).
3. Configure the barebox env per [INSTALL_GUIDE.md §9](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/INSTALL_GUIDE.md#9-booting-debian):
   `rootfs_loc=sata`, `rootfs_type=ext4`, in `/env/bin/boot` change
   `root=/dev/sda2` to `root=/dev/sda ... rootwait`, then `saveenv; reset`.
   If the env was already fixed before — skip this step.
4. First boot: login `admin` / `lol`; `machine-id` and SSH host keys are
   generated automatically.

Optional / legacy: dumping the original SPI/NAND flash is not part of the
installation (the stock Zyxel Linux 3.2.54 firmware is legacy/unsupported and
not usable as a working NAS); see
[STOCK_BACKUP.md](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/STOCK_BACKUP.md)
if needed for archival purposes. Note: the full stock rollback in
`INSTALL_GUIDE.md` §11 restores `kernel2` and `env` from your own pre-install
dump — if you skip the dump, that rollback is unavailable.

## Upgrade to fresh Debian

After the first successful boot you can upgrade the userspace to fresh Debian
(bookworm → trixie) while the 6.12 kernel in NAND stays untouched — see
[UPGRADE_GUIDE.md](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/UPGRADE_GUIDE.md) and the scripts in [`tools/`](https://github.com/yatotoshka/zyxel_nas520_debian/tree/main/tools).
⚠️ The full upgrade cycle on this cleaned 6.12 image has **not been run yet** —
treat it as **partially tested** (verified on the original bullseye with 6.6):

```sh
sudo sh /tmp/bullseye-cleanup.sh
# /etc/apt/sources.list → bookworm
sudo nohup sh /tmp/dist-upgrade.sh bookworm >/dev/null 2>&1 &
# after reboot and checks: sources.list → trixie, run dist-upgrade.sh trixie
sudo sh /tmp/post-upgrade-check.sh
```

## Checksums

`nas520_6.12.img.zst`:
- md5: `bc9ec0cb2ab516fd60d704935f4385f0`
- sha256: `39d2fd9e5822127f95343b27cef182acf70ea058de0e797094da3c1f86959070`

Unpacked `nas520_6.12.img` (62 534 975 488 B):
- sha256: `a5037c3bb7d3d367f82527ad26e84fd87f829d0c449ef8bfd7afc0b3238c1773`

`uImage-6.12.118-nas520-xz` (2 801 005 B):
- md5: `70ee9526f881b383db06ada1847d5268`
- sha256: `f65f14fa52d5992852675a9f3e65f45153ee4ac30e0a0d9b423aeef6efaf0efb`

Verify:
```sh
sha256sum -c SHA256SUMS
md5sum -c MD5SUMS
```
