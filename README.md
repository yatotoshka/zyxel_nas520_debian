# Zyxel NAS520 — Debian 13 (trixie) on microSD, kernel 6.12.118 #17 in NAND

Final setup for the Zyxel NAS520 (Mindspeed/Comcerto C2000, 2× Cortex-A9): Debian
13 runs from a microSD card connected over USB3, while the custom Linux
**6.12.118 #17** kernel boots from NAND `kernel2` via the stock barebox
bootloader.

- **Release artifact:** [kernel-6.12.118-trixie](https://github.com/yatotoshka/zyxel_nas520_debian/releases/tag/kernel-6.12.118-trixie) — compact SD image + kernel uImage + checksums.
- **Release notes / checksums:** [RELEASE_TRIXIE.md](RELEASE_TRIXIE.md)
- **Full solution description:** [SOLUTION.md](SOLUTION.md)
- **Disassembly / UART console:** [DISASSEMBLY.md](DISASSEMBLY.md)

## Release

The `kernel-6.12.118-trixie` pre-release contains:

| Asset | Size | Purpose |
|---|---:|---|
| `nas520_6.12-trixie.img.zst` | 551 156 938 B | 8 GiB ext4 SD image (Debian 13.8 trixie, bootstrapped modules, Cockpit, hwmon, sensor plugin, backups); resize with `resize2fs` to fill the card |
| `uImage-6.12.118-nas520-zram-vpn` | 2 844 809 B | kernel 6.12.118 #17 for NAND `kernel2` |
| `SHA256SUMS.trixie`, `MD5SUMS.trixie` | — | checksums |

Kernel 6.12.118 #17 and the trixie userspace were hardware-verified on the
NAS520. The freshly written SD image is published as a pre-release until its
first boot from a new card is verified on hardware. The older stable
`kernel-6.12.118` (#9) release remains available on GitHub Releases.

## Quick start

1. **Write the image to a microSD card** (≥ 8 GiB, 16+ GiB recommended) and
   grow it:
   ```sh
   zstd -dc nas520_6.12-trixie.img.zst | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync
   sudo e2fsck -f /dev/sdX
   sudo resize2fs /dev/sdX
   ```
   The image has no partition table; the root device is the whole card
   (`/dev/sda` on the NAS).
2. **Flash the kernel** to NAND `kernel2` (`/dev/mtd3` under Linux 6.12; use
   the partition named `kernel2` in `/proc/mtd`):
   ```sh
   MTD=$(awk '$4 ~ /"kernel2"/ {gsub(":","",$1); sub("mtd","",$1); print $1; exit}' /proc/mtd)
   sudo flash_erase /dev/mtd$MTD 0 0
   sudo nandwrite -p /dev/mtd$MTD uImage-6.12.118-nas520-zram-vpn
   ```
   From barebox use `/dev/nand0.kernel2.bb`. `kernel1` keeps the 6.6 fallback.
3. **Barebox environment** (if not already configured): set `rootfs_loc=sata`
   and `rootfs_type=ext4` in `/env/config`; in `/env/bin/boot` use
   `root=/dev/sda rootfstype=ext4 rootwait rw noinitrd` with
   `console=ttyS0,115200n8` and `init=/etc/preinit`; then `saveenv; reset`.
4. **First boot:** login `admin` / `lol`; SSH host keys, `/etc/machine-id` and
   the Cockpit certificate are generated automatically. Open
   `https://<nas-ip>:9090`.

Detailed steps, asset checksums and recovery notes are in
[RELEASE_TRIXIE.md](RELEASE_TRIXIE.md).

## Cockpit and sensors

![Cockpit overview on Debian 13 trixie](images/cockpit_ui_nas520_main.png)

Cockpit 337 provides system overview, storage, networking, accounts, services,
logs, terminal and PCP-backed metrics history (`pcp`, `pmcd`, `pmlogger`). The
additional **NAS520 Sensors** page shows:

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

## Hardware facts

| | |
|---|---|
| SoC | Mindspeed C2000 (`fsl,ls1024a`), 2× Cortex-A9 |
| RAM | 1 GiB |
| Storage | microSD via USB3 as `/dev/sda`; 256 MiB NAND for bootloader and kernel |
| Kernel | Linux 6.12.118 #17, uImage in NAND `kernel2`, load/entry `0x0f008000` |
| Kernel features | writable NAND driver, zram (`lzo-rle`), `/proc/config.gz`, TUN, WireGuard, NFS client, CIFS |
| Management | SSH (`admin` / `lol`), Cockpit `https://<nas-ip>:9090` |
| Backups | NAND UBI volumes `backup`/`rescue`, daily `nand-backup.timer`; zram 256 MiB swap |

## Repository layout

| File | Purpose |
|---|---|
| `README.md` | this file |
| `SOLUTION.md` | final deployed solution: kernel, Cockpit, sensors, backups, rollback |
| `RELEASE_TRIXIE.md` | Debian 13 trixie release notes, installation and checksums |
| `SHA256SUMS.trixie`, `MD5SUMS.trixie` | checksums of the trixie release assets |
| `DISASSEMBLY.md` | case disassembly and UART console access |
| `images/` | Cockpit UI screenshots |

## Credits and licensing

The original community image and notes are the work of **Baxi**
(<https://mega.nz/folder/zwIUiaAZ#dWQR1B-A20QjlfZXmADpuQ>); this repository adds
the verified Debian 13 setup, custom kernel/modules, documentation and release
tooling. The documentation is provided as-is, without warranty.
