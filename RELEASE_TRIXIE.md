# NAS520 image: Debian 13 (trixie) + kernel 6.12.118 (#17)

Cleaned microSD image and matching kernel for Zyxel NAS520 (Comcerto C2000).
The image is built from the hardware-verified Debian 13.8 (trixie) system
described in [SOLUTION.md](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/SOLUTION.md),
with Linux **6.12.118 #17** for NAND `kernel2` and all board fixes.

> **Testing status:** kernel 6.12.118 #17 is hardware-verified on the NAS520
> (boot, NAND, networking, zram, hwmon/`sensors`, Cockpit/PCP, NAND backups).
> The userspace image is assembled from the hardware-verified Debian 13.8
> rootfs, sanitized, and checked with `e2fsck -f -y`; **first boot of the
> freshly written image from a new SD card has not been verified on hardware
> yet**. This release is published as a pre-release until that check is done.
> The older stable release `kernel-6.12.118` (#9) is not modified.

## Release assets

[Releases: `kernel-6.12.118-trixie`](https://github.com/yatotoshka/zyxel_nas520_debian/releases/tag/kernel-6.12.118-trixie)

| File | Size | Purpose |
|---|---|---|
| `nas520_6.12-trixie.img.zst` | 551 156 938 B (≈526 MiB) | compact 8 GiB ext4 SD image: Debian 13.8 trixie, Kernel 6.12 modules, Cockpit + PCP + NAS520 Sensors, hwmon module, NAND backup tooling; grow with `resize2fs` |
| `uImage-6.12.118-nas520-zram-vpn` | 2 844 809 B | kernel 6.12.118 #17 for NAND `kernel2` (load/entry `0x0f008000`) |
| `SHA256SUMS.trixie`, `MD5SUMS.trixie` | — | checksums of the above assets |

The compressed image expands to an 8 GiB raw ext4 filesystem with **no
partition table** (`root=/dev/sda`, label `SD_SYSTEM`). After writing it to a
larger card, grow the filesystem with `resize2fs` (see Installation below).

## What is inside

### Debian userspace

- **Debian GNU/Linux 13.8 (trixie)**, armhf, upgraded from the cleaned Debian 11
  image through bookworm; OMV/Samba/Salt/nginx/PHP and old 3.2 kernels removed.
- **Cockpit 337** with `cockpit-system`, `cockpit-storaged`,
  `cockpit-networkmanager`, `cockpit-navigator`, and **PCP 6.3.8** (`pmcd` +
  `pmlogger` active; metrics history works in Cockpit).
- **NAS520 Sensors** Cockpit page (`/usr/share/cockpit/nas520/`) with helper
  `/usr/local/sbin/nas520-sensors`: MCU temperature, PWM duty, PWM-based RPM
  estimate, raw MCU tachometer, load average and uptime.
- **hwmon module** `/lib/modules/6.12.118/extra/nas520_mcu_hwmon.ko`
  (auto-loaded via `/etc/modules-load.d/nas520-mcu-hwmon.conf`), exposing
  `/sys/class/hwmon/hwmon0` (`nas520_mcu`):
  - `temp1_input` — board/CPU temperature from MCU I2C `0x0a`, reg `0x07`;
  - `fan1_input` — raw MCU tachometer register `0x08` (clearly labelled raw;
    RPM conversion is not documented).
  `sensors` works out of the box:
  ```text
  nas520_mcu-i2c-0-0a
  Adapter: i2c-ls1024a
  Fan tach raw (MCU 0x08):   51 RPM
  Board (MCU):              +38.0°C
  ```
- **zram swap**: 256 MiB `zram0` created at boot by `/etc/rc.local`
  (`lzo-rle`, priority 100); `/proc/config.gz` available (`IKCONFIG_PROC`).
- **Network**: `eth0` DHCP via `ifupdown` / `isc-dhcp-client`;
  `systemd-resolved` DNS drop-in at `/etc/systemd/resolved.conf.d/10-router-dns.conf`
  (`DNS=192.168.0.1`, fallback `77.88.8.8` — edit this file if your router uses
  another LAN address); `chrony` NTP.
- **Storage / recovery**: `/etc/fstab` clean (no disk UUIDs);
  `/srv/nand-backup` and `/srv/nand-rescue` mount points for the NAND UBI
  volumes; `nas-ubi.service`, `nand-backup.service`/`nand-backup.timer` and
  `/usr/local/sbin/nand-backup.sh` installed.
- **Security defaults**: `admin` / `lol`, passwordless `sudo` for `admin`;
  SSH host keys, `/etc/machine-id` and Cockpit TLS certificates are generated
  on first boot; old host keys, certificates, logs, shell histories, personal
  state and Prometheus/Grafana Cloud credentials are **not** present in the
  image. The shipped `prometheus.yml` only scrapes local `node_exporter`; add
  your own `remote_write` credentials if needed.
- Legacy stock leftovers with personal/device identifiers (`oldroot`, old
  `fw` kernel unpack, OMV/Salt pillar, HDD UUID mount directories) were
  removed; `/firmware/sbin` tools needed by the board scripts are kept.

### Kernel 6.12.118 #17

Built from the verified writable-NAND 6.12 port with additional features:

- `CONFIG_ZRAM=y` (+ `ZSMALLOC=y`, `lzo-rle`);
- `CONFIG_IKCONFIG=y`, `CONFIG_IKCONFIG_PROC=y` (`/proc/config.gz`);
- `CONFIG_TUN=m`, `CONFIG_WIREGUARD=m`;
- `CONFIG_NFS_FS=m`, `CONFIG_CIFS=m` — modules in `/lib/modules/6.12.118`.

The kernel is flashed into NAND `kernel2`; NAND `kernel1` keeps the 6.6
fallback. The 6.6 kernel/initrd files in `/boot` and their modules are kept
for the fallback.

## Installation

1. **Write the image to a microSD card (≥ 8 GiB, 16+ GiB recommended):**
   ```sh
   zstd -dc nas520_6.12-trixie.img.zst | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync
   sudo e2fsck -f /dev/sdX
   sudo resize2fs /dev/sdX
   ```
   `resize2fs` grows the ext4 filesystem to the card size. The image has no
   partition table; the root device is the whole card (`/dev/sda` on the NAS).
2. **Flash the kernel to NAND `kernel2`.** From Linux 6.12 `kernel2` is
   `/dev/mtd3`; resolve it by name to avoid mistakes:
   ```sh
   MTD=$(awk '$4 ~ /"kernel2"/ {gsub(":","",$1); sub("mtd","",$1); print $1; exit}' /proc/mtd)
   sudo flash_erase /dev/mtd$MTD 0 0
   sudo nandwrite -p /dev/mtd$MTD uImage-6.12.118-nas520-zram-vpn
   ```
   From barebox use `/dev/nand0.kernel2.bb` (or `update -t kernel2 ...`).
   Do not touch `config`, `kernel1`, `rootfs1`, `rootfs2` or `reserved`;
   `kernel1` keeps the 6.6 fallback kernel.
3. **Barebox environment** (only if it was not configured before). Connect
   UART per [DISASSEMBLY.md](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/DISASSEMBLY.md),
   then in barebox:
   - `/env/config`: set `rootfs_loc=sata` and `rootfs_type=ext4`;
   - `/env/bin/boot`: replace `root=/dev/sda2` with
     `root=/dev/sda rootfstype=ext4 rootwait rw noinitrd` (keep
     `console=ttyS0,115200n8` and `init=/etc/preinit`);
   - `saveenv` then `reset`.

   The effective command line starts with:
   ```text
   console=ttyS0,115200n8 clk_ignore_unused init=/etc/preinit ip=none
   root=/dev/sda rootfstype=ext4 rootwait rw noinitrd
   ```
4. **First boot:** login `admin` / `lol`; SSH host keys, machine-id and Cockpit
   certificate are created automatically. Run `apt-get update` if you need
   packages (apt lists/caches are intentionally empty). Open
   `https://<nas-ip>:9090` — **NAS520 Sensors** is in the Cockpit menu.

## Recovery

- NAND `kernel1` keeps the fallback 6.6 kernel; the bootloader falls back to it
  when `kernel2` cannot be started.
- Keep the compressed image and a spare SD card; rewriting the image to a card
  restores the userspace without touching NAND.
- UART console (`ttyS0`, 115200 8N1) and disassembly notes are in
  [DISASSEMBLY.md](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/DISASSEMBLY.md).
- The 8 GiB image is compact: after writing, `e2fsck -f /dev/sdX` and
  `resize2fs /dev/sdX` expand it to the card size.

## Checksums

`nas520_6.12-trixie.img.zst` (551 156 938 B):
- md5: `5ab29df3e499061e5847d022d1b2740d`
- sha256: `62ed1156f5c6e0842d20ec9003dcc9e67917f4ad15ac571f3e798ae5d7a17318`

Unpacked `nas520_6.12-trixie.img` (8 589 934 592 B):
- sha256: `368ef41bc43d48f35aa45343f8a18c3fb9cb4996c21772af0e77f6d738088139`

`uImage-6.12.118-nas520-zram-vpn` (2 844 809 B):
- md5: `3538d60512b523272b1b25292544d8d1`
- sha256: `95642df2d0ded5f6a697fbeddb06582e1647122f00e7985d40a07d8f6c5ed5a2`

Verify from the release assets directory:
```sh
sha256sum -c SHA256SUMS.trixie
md5sum -c MD5SUMS.trixie
```
