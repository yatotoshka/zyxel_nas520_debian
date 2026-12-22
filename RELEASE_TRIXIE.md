# NAS520 image: Debian 13 (trixie) + kernel 6.12.118 (#19)

Cleaned microSD image and matching kernel for Zyxel NAS520 (Comcerto C2000).
The image is built from the hardware-verified Debian 13.8 (trixie) system
described in [SOLUTION.md](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/SOLUTION.md),
with Linux **6.12.118 #19** for NAND `kernel2` and all board fixes.

> **Testing status:** kernel 6.12.118 #19 is hardware-verified on the NAS520
> (boot, NAND, networking, zram, hwmon/`sensors`, Cockpit/PCP, NAND backups,
> USB-serial CP210x, clean boot without HDDs, persistent logs on SD).
> The userspace image is assembled from the hardware-verified Debian 13.8
> rootfs, sanitized, and checked with `e2fsck -f -y`; **first boot of the
> freshly written image from a new SD card has not been verified on hardware
> yet**. This release is published as a pre-release until that check is done.
> The older stable release `kernel-6.12.118` (#9) is not modified.

## Release assets

[Releases: `kernel-6.12.118-trixie`](https://github.com/yatotoshka/zyxel_nas520_debian/releases/tag/kernel-6.12.118-trixie)

| File | Size | Purpose |
|---|---|---|
| `nas520_6.12-trixie.img.zst` | 510 085 746 B (≈486 MiB) | compact 8 GiB ext4 SD image: Debian 13.8 trixie, NetworkManager, wireguard-tools, kernel #19 modules (USB serial incl. CP210x), Cockpit 375 + PCP + NAS520 Sensors, hwmon module, Transmission, persistent logs, Wi-Fi/netfilter/container support, NAND backup tooling, optional archive-backup units; grow with `resize2fs` |
| `uImage-6.12.118-nas520-full` | 3 280 153 B | kernel 6.12.118 #19 for NAND `kernel2` (load/entry `0x0f008000`) |
| `SHA256SUMS.trixie`, `MD5SUMS.trixie` | — | checksums of the above assets |

The compressed image expands to an 8 GiB raw ext4 filesystem with **no
partition table** (`root=/dev/sda`, label `SD_SYSTEM`). After writing it to a
larger card, grow the filesystem with `resize2fs` (see Installation below).

## What is inside

### Debian userspace

- **Debian GNU/Linux 13.8 (trixie)**, armhf, upgraded from the cleaned Debian 11
  image through bookworm; OMV/Samba/Salt/nginx/PHP and old 3.2 kernels removed.
- Filesystem tools: `e2fsprogs`, `dosfstools`, `exfatprogs`, `ntfs-3g`, `xfsprogs`, `f2fs-tools`, `btrfs-progs`.
- **Cockpit 375** (`375-1~bpo13+1`, with `trixie-backports` enabled in
  `/etc/apt/sources.list.d/trixie-backports.list`) with `cockpit-system`,
  `cockpit-storaged`, `cockpit-networkmanager`, `cockpit-navigator`, and
  **PCP 6.3.8** (`pmcd` + `pmlogger` active; metrics history works in Cockpit).
- **NAS520 Sensors** Cockpit page (`/usr/share/cockpit/nas520/`, UI follows Cockpit language: English/Russian) with helper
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
- **Network**: `eth0` DHCP via **NetworkManager** (persistent profile `eth0`,
  `plugins=keyfile`; `/etc/network/interfaces` contains only `lo`);
  `wpa_supplicant` is unmasked and enabled for USB Wi-Fi adapters;
  `systemd-resolved` DNS drop-in at `/etc/systemd/resolved.conf.d/10-router-dns.conf`
  (`DNS=192.168.0.1`, fallback `77.88.8.8` — edit this file if your router uses
  another LAN address); `chrony` NTP.
- **Storage / recovery**: `/etc/fstab` lists the root filesystem by UUID
  (image-specific), the Btrfs `/data` and `/backup` mounts with
  `nofail,x-systemd.device-timeout=10s`, and a `noauto,nofail`
  `/mnt/usb-backup` entry — the NAS boots cleanly with all HDDs removed.
  `/srv/nand-backup` and `/srv/nand-rescue` mount points for the NAND UBI
  volumes; `nas-ubi.service`, `nand-backup.service`/`nand-backup.timer` and
  `/usr/local/sbin/nand-backup.sh` installed. Optional Btrfs archive backup
  script/units (`/usr/local/sbin/archive-backup.sh`,
  `archive-backup.service`, `archive-backup.timer`) are included but the timer
  is disabled until `/data` and `/backup` are populated.
- **Persistent logs**: logs live on the ext4 SD root (the `tmpfs /var/log`
  mount was removed). Journald drop-in
  `/etc/systemd/journald.conf.d/10-persistent.conf` sets
  `Storage=persistent`, `SystemMaxUse=200M`, `SystemKeepFree=1G`,
  `SystemMaxFileSize=32M`, `MaxRetentionSec=1month`, `Compress=yes`;
  `/var/log/journal` is pre-created, rsyslog writes `/var/log/syslog`,
  `auth.log` and `kern.log`, and `/var/log/pcp` directories (owned
  `pcp:pcp`) keep PCP logs across reboots. NAND is used only for
  rescue/backup/config/uImage, not for logs.
- **Smart / torrent services**: `/etc/smartd.conf` probes disks with
  `-d removable -d sat`, and a `smartmontools.service.d/20-removable.conf`
  drop-in (`SuccessExitStatus=17`, `ExecCondition` checking `/dev/sdb` or
  `/dev/sdc`) keeps the service green with no HDDs; `transmission-daemon`
  (`4.1.0~beta2+dfsg-3+deb13u2`) ships with a configured
  `/etc/transmission-daemon/settings.json` (login `admin` / `lol`, download
  dir `/data/Media/downloads`, incomplete dir `/data/Media/incomplete`; no
  user torrent state in the image) and a
  `transmission-daemon.service.d/10-require-data.conf` drop-in
  (`ConditionPathIsMountPoint=/data`) so it starts only when `/data` is
  mounted.
- **Firewall / containers / Wi-Fi**: `nftables` and `iptables` userspace
  installed; `bridge`, `veth`, `macvlan`, `ipvlan`, `vxlan`, `8021q`, `bonding`,
  `squashfs`, `erofs`, `ksmbd` modules included; `iw`, `rfkill`, `hostapd`,
  `wpa_supplicant`, `wireless-regdb` and firmware packages (`firmware-ath9k-htc`,
  `firmware-mediatek`, `firmware-misc-nonfree`, `firmware-brcm80211`,
  `firmware-realtek`) installed for USB Wi-Fi adapters; `wireguard-tools`
  (`wg`, `wg-quick`) installed for WireGuard/Cockpit.
- **Security defaults**: `admin` / `lol`, passwordless `sudo` for `admin`;
  SSH host keys, `/etc/machine-id` and Cockpit TLS certificates are generated
  on first boot; old host keys, certificates, logs, shell histories, personal
  state, VPN client profiles and Prometheus/Grafana Cloud credentials are
  **not** present in the image. Prometheus/node_exporter are not installed;
  metrics use PCP only.
- Legacy stock leftovers with personal/device identifiers (`oldroot`, old
  `fw` kernel unpack, OMV/Salt pillar, HDD UUID mount directories) were
  removed; `/firmware/sbin` tools needed by the board scripts are kept.

### Kernel 6.12.118 #19

Built from the verified writable-NAND 6.12 port with additional features:

- `CONFIG_NETFILTER=y`, `CONFIG_NF_CONNTRACK=y`, `CONFIG_NF_NAT=y`,
  `CONFIG_NF_TABLES=y`, `CONFIG_NF_TABLES_INET=y` — core firewall/NAT;
- `nft_*` and `iptables` (IPv4/IPv6) match/target modules, QoS schedulers
  (`fq_codel`, `htb`), policy routing, VLAN (`8021q`), bonding, bridge/VETH,
  MACVLAN/IPVLAN/VXLAN — `/lib/modules/6.12.118`;
- Wi-Fi stack `CFG80211=m`, `MAC80211=m`, `RFKILL=y` and USB drivers
  `ath9k_htc`, `mt76x0u`, `mt76x2u`, `mt7921u`, `mt7601u`, `rt2800usb`,
  `rtl8xxxu`, `rtw88_8822bu`/`8821cu`/`8723du`/`8822cu`, `brcmfmac`;
- USB serial: `CONFIG_USB_SERIAL=m` with `CONFIG_USB_SERIAL_CP210X=m`,
  `CONFIG_USB_SERIAL_CH341=m`, `CONFIG_USB_SERIAL_FTDI_SIO=m`,
  `CONFIG_USB_SERIAL_PL2303=m` and `CONFIG_USB_ACM=m`; hardware-verified
  with a Silicon Labs CP2102N dongle (`/dev/ttyUSB0`) — ready for a Zigbee
  USB dongle;
- `SQUASHFS=m`, `EROFS_FS=m`, `SMB_SERVER=m` (ksmbd), `NFS_FS=m`, `CIFS=m`;
- `CONFIG_ZRAM=y` (+ `ZSMALLOC=y`, `lzo-rle`), `CONFIG_IKCONFIG=y`,
  `CONFIG_IKCONFIG_PROC=y` (`/proc/config.gz`), `CONFIG_TUN=m`,
  `CONFIG_WIREGUARD=m`, `CONFIG_THERMAL=y`, `CONFIG_KALLSYMS=y`,
  `CONFIG_CRYPTO_LZ4=m`, `CONFIG_CRYPTO_LZ4HC=m`.

The kernel is flashed into NAND `kernel2`; NAND `kernel1` keeps the 6.6
fallback. The image's `/boot/uImage-6.12.118-nas520-full` and
`/boot/config-6.12.118-nas520-full` match kernel #19, with the matching
module tree installed in `/lib/modules/6.12.118` (including `usbserial`,
`cp210x`, `ch341`, `ftdi_sio`, `pl2303`, `cdc-acm`). The 6.6 kernel/initrd
files in `/boot` and their modules are kept for the fallback.

## Installation

### From stock Zyxel firmware (first installation)

The first installation is done from the **barebox console over UART**
(3.3 V USB-UART, 115200 8N1); you do not need to boot the stock Linux or log
into it. You need a microSD card, a TFTP server on your laptop/network and the
two release assets.

1. **Write and grow the SD image** (on your computer):
   ```sh
   zstd -dc nas520_6.12-trixie.img.zst | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync
   sudo e2fsck -f /dev/sdX
   sudo resize2fs /dev/sdX
   ```
   Insert the card into the NAS. The image has no partition table; the root
   device is the whole card (`/dev/sda` on the NAS).
2. **Serve the kernel over TFTP** (example for openSUSE; any TFTP server
   works):
   ```sh
   sudo zypper in atftp
   sudo mkdir -p /srv/tftpboot
   sudo cp uImage-6.12.118-nas520-full /srv/tftpboot/
   sudo systemctl enable --now atftpd.socket
   ```
   Note the laptop IP address (for example `192.168.1.10`), connect the NAS
   LAN port (`eth0`/PHY4 in barebox) to the laptop/router.
3. **Enter barebox:** connect UART (GND/TX/RX, 115200 8N1; see
   [DISASSEMBLY.md](https://github.com/yatotoshka/zyxel_nas520_debian/blob/main/DISASSEMBLY.md)),
   power on the NAS and press a key during the 3-second `autoboot_timeout`
   to stop at the `Barebox-C2K >/` prompt.
4. **Flash NAND `kernel2` from barebox:** first set the TFTP server in
   `/env/config` (`sedit /env/config`, `eth0.serverip=<laptop-ip>`, save with
   Ctrl-D), then:
   ```text
   Barebox-C2K >/ ethact eth0
   Barebox-C2K >/ eth0.ethaddr=<NAS-LAN-MAC>
   Barebox-C2K >/ eth0.serverip=<laptop-ip>
   Barebox-C2K >/ dhcp
   Barebox-C2K >/ ping <laptop-ip>
   Barebox-C2K >/ update -t kernel2 -d nand -m tftp -f uImage-6.12.118-nas520-full -c
   ```
   Use the MAC address from the NAS label/stock environment. If the link does
   not come up, run `switch init` and check `phy stat`. Only `kernel2` is
   written; `config`, `kernel1`, `rootfs1`, `rootfs2` and `reserved` are not
   touched; `kernel1` keeps the 6.6 fallback kernel.
5. **Test the first boot manually before saving a new environment:**
   ```text
   Barebox-C2K >/ bootargs="console=ttyS0,115200n8 init=/etc/preinit root=/dev/sda rootwait rw rootfstype=ext4"
   Barebox-C2K >/ bootm /dev/nand0.kernel2.bb
   ```
   Debian should start from the SD card and show a login prompt on UART. If
   `bootm` returns an error, barebox falls back to `kernel1`; if the kernel
   panics, inspect the UART log before changing the environment.
6. **Make the SD boot persistent** with `sedit` (Ctrl-D saves):
   - `/env/config`: set `rootfs_loc=sata`, `rootfs_type=ext4` (and keep
     `eth0.serverip=<laptop-ip>` if you use TFTP);
   - `/env/bin/boot`: replace `root=/dev/sda2` with
     `root=/dev/sda ... rootwait` (keep `console=ttyS0,115200n8` and
     `init=/etc/preinit`);
   - optionally remove `pcie_gen1_only=yes` and the `mac_addr=...` line from
     `bootargs` (vendor 3.2-only parameters);
   - `cat /env/config`, `cat /env/bin/boot`, then:
     ```text
     Barebox-C2K >/ saveenv
     Barebox-C2K >/ reset
     ```
   After `saveenv`, the saved environment points to SD and the stock Zyxel
   firmware in NAND will no longer boot by default. Keep a copy of the
   original env/NAND dump if a full stock restore is needed; `kernel1` still
   holds the 6.6 fallback.
7. **First boot:** login `admin` / `lol`; SSH host keys, machine-id and the
   Cockpit certificate are created automatically. Find the DHCP address in
   the router or over UART (`ip -br addr show eth0`), open
   `https://<nas-ip>:9090`, run `sensors`, and run `apt-get update` if you
   need packages (apt lists/caches are intentionally empty). If your router
   is not `192.168.0.1`, edit
   `/etc/systemd/resolved.conf.d/10-router-dns.conf`.

### Updating from an already-installed Linux/Debian

The `/dev/mtdX` path is **only** for updating the kernel when the NAS is
already running Linux/Debian with `mtd-utils` and the SD environment is
already configured. Resolve the partition by name (under Linux 6.12
`kernel2` is `/dev/mtd3`, in older 6.6 docs it was `/dev/mtd6`; do not hardcode
the number):
```sh
MTD=$(awk '$4 ~ /"kernel2"/ {gsub(":","",$1); sub("mtd","",$1); print $1; exit}' /proc/mtd)
sudo flash_erase /dev/mtd$MTD 0 0
sudo nandwrite -p /dev/mtd$MTD uImage-6.12.118-nas520-full
```
From barebox, use the `update -t kernel2 ...` command above.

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

`nas520_6.12-trixie.img.zst` (510 085 746 B):
- md5: `20fb721d82d4d0250169142961b76aa5`
- sha256: `4159d026bcd593702b0014608e80eda7879b11e8012bfc5efb207cc13bdd82b4`

Unpacked `nas520_6.12-trixie.img` (8 589 934 592 B):
- sha256: `7e0175de252e4378cd8ae4eda347897b9a2d53ab30f601025d86bfbc083ee89b`

`uImage-6.12.118-nas520-full` (3 280 153 B):
- md5: `a4b9ff74d15a844e667b00d643ff19f4`
- sha256: `e79a9fb310d05f09f8c13bf5e88039fb06151e70ffbb27d5f699f57579485cc0`

Verify from the release assets directory:
```sh
sha256sum -c SHA256SUMS.trixie
md5sum -c MD5SUMS.trixie
```
