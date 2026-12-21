# Experimental F2FS root image (kernel 6.12.118 #9)

> ⚠️ **EXPERIMENTAL — NOT BOOT-TESTED ON HARDWARE.** This image has never been
> booted on a NAS520. It is published as a **pre-release** for testing only and
> does **not** replace the stable ext4 release
> [`kernel-6.12.118`](https://github.com/yatotoshka/zyxel_nas520_debian/releases/tag/kernel-6.12.118)
> ([RELEASE_6.12.md](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/RELEASE_6.12.md)).
> Bootloader/NAND/SPI/env operations are destructive — read the rollback notes
> below and keep backups.

## What it is

An experimental variant of the cleaned stable 6.12 SD image with the root
filesystem in **f2fs** instead of ext4:

- Userspace is a 1:1 copy of the cleaned stable ext4 image (`rsync -aHAX
  --numeric-ids`; 49 941 files, 1.4 GiB): same sanitized Debian 11 (bullseye),
  empty `/etc/machine-id`, no SSH host keys (generated on first boot by
  `/etc/preinit`), login `admin` with the default password from
  [RELEASE_6.12.md](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/RELEASE_6.12.md),
  the same safe `nas_keep_alive.sh` and SPI blacklists in place.
- Root filesystem: **f2fs**, label `SD_SYSTEM`, created by `mkfs.f2fs` 1.17.0
  with superblock features = 0 (no compression, no encryption), 58.2 GiB, no
  partition table (`root=/dev/sda`, as in the stable image).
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

## Release assets

[Pre-release: `kernel-6.12.118-f2fs`](https://github.com/yatotoshka/zyxel_nas520_debian/releases/tag/kernel-6.12.118-f2fs)

| File | Size | Purpose |
|------|------|---------|
| `nas520_6.12-f2fs.img.zst` | 547 775 058 B (≈523 MiB) | SD rootfs image: f2fs, 58.2 GiB, no partition table (`root=/dev/sda`) |
| `uImage-6.12.118-nas520-xz` | 2 801 005 B | the same kernel 6.12.118 #9 as the stable release (may also be taken from [`kernel-6.12.118`](https://github.com/yatotoshka/zyxel_nas520_debian/releases/tag/kernel-6.12.118)) |

The stable release `kernel-6.12.118` and its `nas520_6.12.img.zst` remain
unchanged.

## Checksums

`nas520_6.12-f2fs.img.zst`:
- md5: `bbbc513b523e12c2ff342046ba9ff314`
- sha256: `f44a42e4a3892243ef7901ef4389fb03355c9e9c8ddb31c8885deef4ffd882ea`

Unpacked `nas520_6.12-f2fs.img` (62 534 975 488 B):
- sha256: `86db74d2727eb5bc502ced2e15e9c75d7b5b2eb5e0bcb62f57317ea436780b70`

## Installation

1. Write the image to a **separate** card ≥ 58.2 GiB (do not overwrite your
   working stable card). Identify the card and unmount all its filesystems
   first; keep it unmounted for `fsck.f2fs`/`resize.f2fs`:
   ```sh
   lsblk                                   # find the card, e.g. /dev/sdX
   sudo umount /dev/sdX* 2>/dev/null
   zstd -dc nas520_6.12-f2fs.img.zst | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync
   sudo fsck.f2fs -f /dev/sdX
   # sudo resize.f2fs /dev/sdX — only if the card is larger than 58.2 GiB (not hardware-tested)
   ```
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
   `reset`. Do **not** run `saveenv` without UART access: while the env says
   `rootfs_type=f2fs`, the **stable ext4 image will not boot** either, and a
   failed f2fs boot would leave no way to change the env back without barebox.
5. ⚠️ Rollback: set `rootfs_type=ext4` back in barebox (and use the stable
   card). Editing the barebox env (SPI) is destructive — keep your own
   env/flash backups
   ([STOCK_BACKUP.md](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/STOCK_BACKUP.md)).

## Tested / not tested

Verified **offline** (openSUSE laptop, host kernel with f2fs support):
`fsck.f2fs -f` clean; `zstd -t` OK; the image loop-mounts on the host; files
and contents checked against the stable image.

**Not tested on NAS520 hardware** — everything below is unknown until the
image is booted on the board:

- first boot with the f2fs root (`init=/etc/preinit`, machine-id and SSH host
  key generation), systemd and services;
- network (PFE/eth), LEDs, watchdog, fan with an f2fs root;
- `fstrim.timer` on the USB3-attached card;
- `rootfs_type=f2fs` saved in the barebox env and unattended boot after
  `reset`;
- `resize.f2fs` on a larger card;
- the bullseye → bookworm → trixie upgrade on f2fs. The
  [UPGRADE_GUIDE.md](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/UPGRADE_GUIDE.md)
  backup/rollback checks assume ext4 (`file ... ext4`, `e2fsck -fn`); for an
  f2fs card expect `f2fs` there and use `fsck.f2fs` instead — not tested.

### Hardware test checklist

1. UART console attached; manual `bootargs` test with `rootfstype=f2fs`
   (nothing saved to the env yet).
2. Kernel mounts `/dev/sda` as f2fs: check `dmesg | grep -i f2fs` and
   `stat -f /`.
3. Login `admin` with the default password from
   [RELEASE_6.12.md](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/RELEASE_6.12.md);
   `machine-id` and SSH host keys generated.
4. `systemctl --failed` empty; 2 CPUs online; no RCU stalls.
5. LEDs, buzzer, `nas-watchdog.service`, `/proc/mcu_wdt` OK.
6. Network up; verify `rootfs_loc=sata` and `/env/bin/boot` uses
   `root=/dev/sda ... rootwait`; only then `saveenv` with `rootfs_type=f2fs`
   and verify unattended boot after `reset`.
7. Optional: `resize.f2fs` on a larger card; `fstrim -av`; the upgrade path
   per [UPGRADE_GUIDE.md](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/UPGRADE_GUIDE.md)
   (with the f2fs-specific checks noted above).

Report results (success or failure) in the pre-release thread or issues so the
testing status above can be updated.
