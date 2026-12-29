# Zyxel NAS520 — installing or migrating to Debian

This guide covers two ways to install Debian on a Zyxel NAS520:

1. **USB-pivot installation without disassembly** (recommended) using the
   maintained image builder [`petoknm/debian-nas-build`](https://github.com/petoknm/debian-nas-build).
2. **Manual UART/barebox path** for recovery, TFTP flashing or when the stock
   USB-pivot is unavailable — requires opening the case and connecting UART, see
   [`DISASSEMBLY.md`](DISASSEMBLY.md).

> ⚠️ Back up your data and keep the stock NAND slot intact. NAND/SPI operations
> are destructive; read [`STOCK_BACKUP.md`](STOCK_BACKUP.md) before modifying
> the bootloader or flash. Never unplug power during a NAND write.

## A. Recommended: USB-pivot installation (no disassembly)

The stock Zyxel barebox on NAS520 supports a USB-pivot boot path. The
`petoknm/debian-nas-build` image uses it to run a first-boot setup script on
the temporary factory kernel, flash the new Linux kernel to the alternate NAND
slot, update the boot slot in the barebox environment, beep, and reboot into
native Debian. UART and case disassembly are not needed for this path.

### Requirements

- A USB flash drive of the size required by the upstream image release (see
  [`petoknm/debian-nas-build` releases](https://github.com/petoknm/debian-nas-build/releases)).
- A Linux host with `zstd` and `dd` (or use the upstream instructions).
- Intact stock barebox USB-pivot scripts and environment. If the NAS was
  already modified or the stock pivot scripts are missing, use path B.

### Steps

1. Download the latest Debian NAS image and verify its checksums from the
   [`petoknm/debian-nas-build` releases](https://github.com/petoknm/debian-nas-build/releases)
   page.
2. Write the compressed image to the USB drive. Identify the correct target
   device first (`lsblk`); this overwrites the whole drive:

   ```sh
   zstd -dc debian-nas-*.img.zst | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync
   sync
   ```

3. Power off the NAS, insert the USB drive, then power it on.
4. The NAS initially boots through the stock USB-pivot mechanism. The
   `debinit.sh` script detects the temporary factory kernel, flashes the new
   `uImage` to the alternate NAND slot (`kernel1` or `kernel2`), updates the
   barebox boot environment, beeps twice and reboots.
5. The second boot starts native Debian 13 (trixie) from the image. Follow the
   upstream README for first-boot credentials, OMV setup, network discovery,
   storage/RAID import and USB root expansion.

The upstream image builder extracts the vendor PFE firmware and other needed
factory files from the stock Zyxel firmware; these proprietary blobs are not
redistributed in this guide repository. For checksums, manual extraction and
verification see [`FIRMWARE.md`](FIRMWARE.md). The sensors module/helper and
Cockpit page are maintained in the separate
[`zyxel-nas5xx-sensors`](https://github.com/yatotoshka/zyxel-nas5xx-sensors) repository and
are built against the external kernel.

Record the NAS model, image release, and before/after `next_bootfrom` value
from the boot log for recovery. Do not cut power during the first boot or
NAND flash.

### Rollback

The stock kernel remains in the other NAND slot. Upstream documents rollback
via the barebox environment (`next_bootfrom`); see the
[`petoknm/debian-nas-build` README](https://github.com/petoknm/debian-nas-build).
Keep your own NAND/SPI backup if you want a complete factory restore.

## B. Manual / recovery path: UART, barebox and TFTP

Use this path only when USB-pivot is unavailable, you need to recover a
non-booting NAS, or you deliberately want manual control of the NAND slots.

1. Open the case and connect a **3.3 V USB-UART** adapter at **115200 8N1**
   (GND/TX/RX, no flow control). See photos and warnings in
   [`DISASSEMBLY.md`](DISASSEMBLY.md).
2. Power on the NAS and stop barebox at the `Barebox-C2K >/` prompt.
3. If possible, make a stock backup first — see [`STOCK_BACKUP.md`](STOCK_BACKUP.md).
4. Serve the kernel image (`uImage` from your Debian image release or from
   [`petoknm/linux`](https://github.com/petoknm/linux)) over TFTP. If you use
   the PFE Ethernet driver, make sure the four proprietary microcode blobs are
   present in `/lib/firmware/` (see [`FIRMWARE.md`](FIRMWARE.md) and
   `scripts/check-pfe-firmware.sh`). In barebox, configure the network and
   write only the inactive kernel slot, for example:

   ```text
   Barebox-C2K >/ ethact eth0
   Barebox-C2K >/ eth0.ethaddr=<NAS-LAN-MAC>
   Barebox-C2K >/ eth0.serverip=<tftp-server-ip>
   Barebox-C2K >/ dhcp
   Barebox-C2K >/ ping <tftp-server-ip>
   Barebox-C2K >/ update -t kernel2 -d nand -m tftp -f uImage -c
   ```

   Keep the other kernel slot untouched as a recovery fallback.
5. Test boot before saving the environment:

   ```text
   Barebox-C2K >/ bootargs="console=ttyS0,115200n8 init=/etc/preinit root=/dev/sda rootwait rw rootfstype=ext4"
   Barebox-C2K >/ bootm /dev/nand0.kernel2.bb
   ```

   For a USB-root image from `petoknm/debian-nas-build`, use the upstream
   `bootargs`/`rootfs_type` and first-boot instructions; the commands above
   match the legacy SD-root image.

6. Once the kernel and root filesystem boot reliably, make the environment
   persistent (`sedit /env/config`, `/env/bin/boot`, then `saveenv` and
   `reset`). After `saveenv`, the stock Zyxel firmware will no longer boot by
   default, but the preserved NAND slot still allows recovery.

### Updating an existing Linux installation

When the NAS is already running Linux/Debian with `mtd-utils`, a kernel update
can be written from Linux to the inactive NAND slot. Resolve the MTD partition
by name instead of hard-coding a number (`kernel2` may be `/dev/mtd3` under a
newer kernel or `/dev/mtd6` in older documentation):

```sh
MTD=$(awk '$4 ~ /"kernel2"/ {gsub(":", "", $1); sub("mtd", "", $1); print $1; exit}' /proc/mtd)
sudo flash_erase /dev/mtd$MTD 0 0
sudo nandwrite -p /dev/mtd$MTD uImage
```

Always leave a working kernel in the other slot until the new one has booted
and been tested.

## Legacy image and old instructions

The previously published `kernel-6.12.118-trixie` image and its older SD-root
installation notes are kept for reference in
[`RELEASE_TRIXIE.md`](RELEASE_TRIXIE.md) and [`SOLUTION.md`](SOLUTION.md).
Those releases are no longer the recommended base for new installations.

For disassembly and UART photos, continue to
[`DISASSEMBLY.md`](DISASSEMBLY.md).
