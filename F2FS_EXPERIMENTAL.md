# Experimental F2FS root image (kernel 6.12.118 #9)

> ⚠️ **EXPERIMENTAL — boot-tested on NAS520 hardware (21.12.2026), but still a
> separate pre-release.** The image was booted on a real NAS520: first as a
> one-off manual boot over UART/barebox, then unattended after saving
> `rootfs_type=f2fs` in the barebox env (see "Tested / not tested"). It does
> **not** replace the stable ext4 release
> [`kernel-6.12.118`](https://github.com/yatotoshka/zyxel_nas520_debian/releases/tag/kernel-6.12.118)
> ([RELEASE_6.12.md](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/RELEASE_6.12.md)).
> Bootloader/NAND/SPI/env operations are destructive — read the rollback notes
> below and keep backups.

## What it is

An experimental variant of the cleaned stable 6.12 SD image with the root
filesystem in **f2fs** instead of ext4, shipped as a **compact raw image**:

- The published `nas520_6.12-f2fs.img.zst` decompresses to a **4 GiB raw
  image** (not 58.2 GiB). It is written to the card as-is and expanded to the
  card size with `resize.f2fs` after flashing (see Installation).
- Userspace is a 1:1 copy of the cleaned stable ext4 image (`rsync -aHAX
  --numeric-ids`; 49 941 files, 1.4 GiB): same sanitized Debian 11 (bullseye),
  empty `/etc/machine-id`, no SSH host keys (generated on first boot by
  `/etc/preinit`), login `admin` with the default password from
  [RELEASE_6.12.md](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/RELEASE_6.12.md),
  the same safe `nas_keep_alive.sh` and SPI blacklists in place.
- Root filesystem: **f2fs**, label `SD_SYSTEM`, created by `mkfs.f2fs` 1.17.0
  with superblock features = 0 (no compression, no encryption), no partition
  table (`root=/dev/sda`, as in the stable image). The filesystem is 4 GiB in
  the published image and is grown to the card size (58.2 GiB on the reference
  card) by `resize.f2fs`.
- Differences from the stable image:
  - the filesystem is f2fs instead of ext4;
  - the `e2scrub_all.timer` symlink and the `e2scrub_reap.service` enablement
    symlink were removed (ext4-only housekeeping; the unit files themselves
    remain installed); `fstrim.timer` is kept;
  - the leftover `/lib/modules/6.12.118/kernel/fs/f2fs/f2fs.ko` module was left
    in place (the kernel uses its built-in f2fs, so the module is unused).
- **No kernel reflash is needed**: kernel 6.12.118 #9 already has
  `CONFIG_F2FS_FS=y` (with xattr/POSIX ACL/security; compression/encryption
  off), and no initramfs is required. Use the same stable
  `uImage-6.12.118-nas520-xz` in NAND `kernel2`.
- `/etc/fstab` has no `/` entry — the root filesystem is mounted from the
  kernel command line, same as in the stable image.

Why compact: the compressed `.zst` is not smaller than the previous full-size
f2fs asset (≈525 MiB vs ≈523 MiB — f2fs metadata compresses well), but
flashing writes only 4 GiB to the card instead of ~62.5 GB, and `resize.f2fs`
grows the filesystem to the full card in seconds (image build ~3 minutes
instead of writing 62.5 GB).

## Release assets

[Pre-release: `kernel-6.12.118-f2fs`](https://github.com/yatotoshka/zyxel_nas520_debian/releases/tag/kernel-6.12.118-f2fs)

| File | Size | Purpose |
|------|------|---------|
| `nas520_6.12-f2fs.img.zst` | 550 587 280 B (≈525 MiB) | SD rootfs image: f2fs, raw 4 GiB (grows to the card size — 58.2 GiB on the reference card — via `resize.f2fs`), no partition table (`root=/dev/sda`) |
| `uImage-6.12.118-nas520-xz` | 2 801 005 B | the same kernel 6.12.118 #9 as the stable release (may also be taken from [`kernel-6.12.118`](https://github.com/yatotoshka/zyxel_nas520_debian/releases/tag/kernel-6.12.118)) |

The stable release `kernel-6.12.118` and its `nas520_6.12.img.zst` remain
unchanged. The `nas520_6.12-f2fs.img.zst` asset keeps its name; its content
was replaced by this compact image on 21.12.2026.

## Checksums

`nas520_6.12-f2fs.img.zst` (550 587 280 B):
- md5: `e62e9dd369bf58161953c97ba599e5a1`
- sha256: `44cc6ee8e0d0c59bf234d473fe2c4ca79a2d4745e8230a0d4b1eff3f1efd167d`

Unpacked `nas520_6.12-f2fs.img` (4 294 967 296 B = 4 GiB):
- sha256: `ad2fe77c8ba42b0f6706625d1812a600f0978bdf16f8b25aaa8c28fbb380c426`

## Installation

1. Write the compact image to a **separate** card (do not overwrite your
   working stable card). The card must be at least **4 GiB
   (4,294,967,296 bytes)** — a nominal "4 GB" card can be smaller, so check
   the byte size before flashing. The **58.2 GiB reference card** is the
   tested configuration; cards of other sizes have not been tested. Identify
   the card and unmount all its filesystems first; keep it unmounted for
   `fsck.f2fs`/`resize.f2fs`:
   ```sh
   lsblk -b                                # find the card, e.g. /dev/sdX; size must be >= 4294967296 bytes
   sudo umount /dev/sdX* 2>/dev/null
   zstd -dc nas520_6.12-f2fs.img.zst | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync
   sudo fsck.f2fs -f /dev/sdX
   echo y | sudo resize.f2fs /dev/sdX      # REQUIRED: grows f2fs from 4 GiB to the card size
   sudo blkid /dev/sdX; lsblk              # TYPE="f2fs"
   sudo mount -t f2fs /dev/sdX /mnt && df -h /mnt && sudo umount /mnt
   # df must show the card size (e.g. 59G), not ~4G; stop if it still shows 4G
   ```
   ⚠️ `resize.f2fs` is **required**: without it the filesystem stays 4 GiB and
   the rest of the card is unused. It asks `y/n` interactively, hence
   `echo y`. Verified on the 58.2 GiB reference card; not tested on cards of
   other sizes. The `df` check above can also be done on the NAS after first
   boot (`df -h /`).
2. Keep the kernel unchanged: the stable `uImage-6.12.118-nas520-xz` in NAND
   `kernel2` (mtd6) — see
   [INSTALL_GUIDE.md §8](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/INSTALL_GUIDE.md#8-flashing-the-kernel-to-nand).
3. ⚠️ **A UART console is required** for the first test (see
   [DISASSEMBLY.md](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/DISASSEMBLY.md)).
   This assumes the stable SD boot configuration from
   [INSTALL_GUIDE.md §9](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/INSTALL_GUIDE.md#9-booting-debian)
   is already in place: `rootfs_loc=sata`, `/env/bin/boot` uses
   `root=/dev/sda ... rootwait`, and `/env/config` currently has
   `rootfs_type=ext4`. If not, configure those first. Then do a **one-off
   manual test** in barebox (nothing is saved):
   ```text
   bootargs="console=ttyS0,115200n8 init=/etc/preinit root=/dev/sda rootfstype=f2fs rootwait rw"
   bootm /dev/nand0.kernel2.bb
   ```
4. **Only after the manual boot succeeds**, make it persistent in barebox: in
   `/env/config` change `rootfs_type=ext4` → `rootfs_type=f2fs` (`/env/bin/boot`
   passes it to the kernel as `rootfstype=$rootfs_type`), then `saveenv`,
   `reset`. (The env file can also be edited over TFTP and loaded from
   barebox, as done in the 21.12.2026 hardware test.) Do **not** run
   `saveenv` without UART access: while the env says `rootfs_type=f2fs`, the
   **stable ext4 image will not boot** either, and a failed f2fs boot would
   leave no way to change the env back without barebox.
5. ⚠️ Rollback: set `rootfs_type=ext4` back in barebox (and use the stable
   card). Editing the barebox env (SPI) is destructive — keep your own
   env/flash backups
   ([STOCK_BACKUP.md](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/STOCK_BACKUP.md)).

## Tested / not tested

**Boot-tested on a real NAS520 (21.12.2026):**

- one-off manual boot over UART/barebox with
  `bootargs="... root=/dev/sda rootfstype=f2fs rootwait rw"` + `bootm
  /dev/nand0.kernel2.bb`: login `admin` (default password from
  [RELEASE_6.12.md](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/RELEASE_6.12.md))
  successful;
- the root really is f2fs: `findmnt -no FSTYPE,SOURCE /` → `f2fs /dev/sda`;
  `dmesg`: `F2FS-fs (sda): Mounted with checkpoint version = 5c5fecb7`,
  `VFS: Mounted root (f2fs filesystem) on device 8:0`;
- `uname -r` = 6.12.118 #9; `nproc` = 2; `systemctl --failed` = 0 loaded
  units; no RCU stalls in `dmesg`;
- LEDs (`green:status` → `default-on`, `hdd1-green`/`hdd2-green` →
  `disk-activity`), `watchdog` and `nas-watchdog` services active,
  `/proc/mcu_wdt` = 1;
- SSH host keys (dsa/ecdsa/ed25519/rsa) generated on first boot;
  `/etc/machine-id` populated (33 bytes);
- `df -h /` after flashing and `resize.f2fs` to 58.2 GiB: 59G total,
  2.3G used, 56G avail;
- network: NetworkManager online, `eth0` UP (the `zram` module is absent —
  known behavior of the cleaned image, unrelated to f2fs);
- persistent env: `/env/config` with `rootfs_type=f2fs` loaded over barebox
  TFTP, `saveenv`, `reset` → **unattended boot reached the login prompt**;
  `/proc/cmdline` contains `root=/dev/sda rootfstype=f2fs rootwait rw`;
- `resize.f2fs` from 4 GiB to the 58.2 GiB card verified on hardware;
- `fstrim -v /` → `fstrim: /: the discard operation is not supported` on this
  card/card-reader combination (`fstrim.timer` is enabled;
  `e2scrub_all.timer` disabled). This is a card/reader limitation, not an
  f2fs error.

Verified **offline** (openSUSE laptop, host kernel with f2fs support):
`fsck.f2fs -f` clean; `zstd -t` OK; the image loop-mounts on the host; files
and contents checked against the stable image.

**Not tested:**

- the bullseye → bookworm → trixie upgrade on f2fs. The
  [UPGRADE_GUIDE.md](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/UPGRADE_GUIDE.md)
  backup/rollback checks assume ext4 (`file ... ext4`, `e2fsck -fn`); for an
  f2fs card expect `f2fs` there and use `fsck.f2fs` instead — not tested;
- `resize.f2fs` on cards of other sizes (only the 58.2 GiB reference card is
  verified);
- long load runs;
- the buzzer and the fan were not explicitly exercised in the 21.12.2026 run
  (LEDs and both watchdogs were);
- `fstrim`/discard on this card (unsupported by the card/reader — see above).

### Hardware test checklist

1. ✅ UART console attached; manual `bootargs` test with `rootfstype=f2fs`
   (nothing saved to the env yet) — login OK (21.12.2026).
2. ✅ Kernel mounts `/dev/sda` as f2fs: `dmesg | grep -i f2fs`,
   `findmnt -no FSTYPE,SOURCE /`.
3. ✅ Login `admin` with the default password from
   [RELEASE_6.12.md](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/RELEASE_6.12.md);
   `machine-id` and SSH host keys generated.
4. ✅ `systemctl --failed` empty; 2 CPUs online; no RCU stalls.
5. ✅ LEDs and watchdogs (`nas-watchdog.service`, `/proc/mcu_wdt`). Buzzer/fan
   not explicitly re-checked (optional).
6. ✅ Network up; `rootfs_type=f2fs` saved (`saveenv`) and unattended boot
   after `reset` verified.
7. ✅ `resize.f2fs` from 4 GiB to the 58.2 GiB card. ⚠️ `fstrim` unsupported by
   this card/reader.
8. Optional / not tested: `resize.f2fs` on other card sizes; the upgrade path
   per [UPGRADE_GUIDE.md](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/UPGRADE_GUIDE.md)
   (with the f2fs-specific checks noted above); long load runs.

Report results (success or failure) in the pre-release thread or issues so the
testing status above can be updated.
