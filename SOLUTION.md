# Zyxel NAS520 — legacy deployed setup (Debian 13 trixie)

This document describes the hardware-tested configuration of our legacy
Debian 13 NAS520 image. It is kept as a reference for the published
`kernel-6.12.118-trixie` release: Debian 13 runs from microSD, the 6.12
kernel boots from NAND, Cockpit provides the web UI, and the board MCU is
exposed through a standard hwmon driver. For new installations see
[README.md](README.md) and the maintained upstream projects it links to.

The matching release artifact (compact 8 GiB SD image + kernel #19) is
published in the [`kernel-6.12.118-trixie`](https://github.com/yatotoshka/zyxel_nas520_debian/releases/tag/kernel-6.12.118-trixie)
release; see **[RELEASE_TRIXIE.md](RELEASE_TRIXIE.md)**. Published releases
are never modified or overwritten, so the stable `kernel-6.12.118` (#9)
release remains untouched as well.

## At a glance

| Component | Final state |
|---|---|
| Hardware | Zyxel NAS520 (Mindspeed/Comcerto C2000, 2× Cortex-A9, 1 GiB RAM, 256 MiB NAND) |
| Userspace | Debian 13.8 (trixie), OMV/Samba removed, apt-managed packages |
| Root filesystem | ext4 on the whole microSD card via USB3 (`/dev/sda`, no partitions) |
| Kernel | Linux 6.12.118 #19, uImage in NAND `kernel2` (mtd3); `kernel1` keeps the 6.6 fallback |
| Management | Cockpit 375 (trixie-backports) on `:9090`, PCP 6.3.8 metrics history, custom **NAS520 Sensors** page |
| Sensors | hwmon module `nas520_mcu_hwmon` → `/sys/class/hwmon/hwmon0`, working `sensors` |
| Memory | zram0 256 MiB compressed swap (`lzo-rle`) created at boot |
| Network | `eth0` DHCP via `NetworkManager` (profile `eth0`, `plugins=keyfile`; `/etc/network/interfaces` only `lo`); `systemd-resolved` DNS; `chrony` NTP |
| Backup | NAND UBI volumes `rescue` (ro) and `backup` (rw); daily `nand-backup.timer`; rootfs tarball and old `mtd3` image kept for rollback |
| Monitoring | PCP metrics history only (`pmcd`, `pmlogger`, `pmie`, `pmproxy`); Prometheus/node_exporter removed |
| Logs | persistent on SD: journald `Storage=persistent` (`/var/log/journal`, 200 MiB cap) + rsyslog `syslog`/`auth.log`/`kern.log`; NAND not used for logs |
| Torrent | Transmission 4.1.0~beta2 (trixie), starts only when `/data` is mounted |

## Cockpit UI

### System overview

![Cockpit overview on Debian 13 trixie](images/cockpit_ui_nas520_main.png)

Cockpit 375 (from `trixie-backports`) shows `debian-nas running Debian GNU/Linux 13 (trixie)` with the
standard navigation: Overview, Logs, Storage, Networking, Accounts, Services,
Navigator, **NAS520 Sensors**, and Terminal. PCP is installed and
`pmlogger`/`pmcd` provide metrics history from the Overview page.

### NAS520 Sensors

![NAS520 Sensors page](images/cockpit_ui_nas520_sensors.png)

The custom page (English/Russian, following the Cockpit language) shows values read from the board MCU and PWM controller:

- **Board / CPU temperature** — MCU I2C `0x0a`, register `0x07` (e.g. `38 °C`);
- **Fan PWM** — PWM4 register `0x9045802C` (`0x5dc` = 30.0% of 5000);
- **Fan speed** — PWM-based estimate (`≈ 1200 rpm` at `0x5dc`) and the raw MCU
  tachometer register (`0x08`, e.g. `0x33`);
- **Load average / uptime**.

The page refreshes every 5 seconds.

## Kernel and boot

### NAND layout and boot chain

The stock SPI/NAND partitions remain intact; only `kernel2` and the barebox
environment differ from stock:

| MTD | Size | Name | Purpose |
|---|---|---|---|
| `mtd0` | 10 MiB | `config` | board configuration |
| `mtd1` | 10 MiB | `kernel1` | fallback kernel (6.6) |
| `mtd2` | 110 MiB | `rootfs1` | rescue rootfs (UBI volume `rescue`, ro) |
| `mtd3` | 10 MiB | `kernel2` | active Linux 6.12.118 #19 uImage |
| `mtd4` | 110 MiB | `rootfs2` | local backup volume (UBI volume `backup`, rw) |
| `mtd5` | 6 MiB | `reserved` | reserved |

The bootloader starts the uImage from `kernel2` with the root filesystem on
`/dev/sda`. The uImage is built from `zImage` + `zyxel-nas520.dtb` with load
and entry address `0x0f008000`.

### Kernel 6.12.118 #19

The kernel includes the hardware-verified writable NAND driver port for the
Comcerto NAND controller, plus the following features enabled for this setup:

| Option | State | Purpose |
|---|---|---|
| `CONFIG_ZRAM` | built-in (`y`) | compressed swap in RAM, `lzo-rle` |
| `CONFIG_IKCONFIG`, `CONFIG_IKCONFIG_PROC` | built-in (`y`) | `/proc/config.gz` on the running board |
| `CONFIG_NETFILTER`, `NF_CONNTRACK`, `NF_NAT`, `NF_TABLES`, `NF_TABLES_INET` | built-in (`y`) | firewall/NAT core (`nft`/`iptables`) |
| `CONFIG_NFT_*`, `IP_NF_*`, `IP6_NF_*`, `NETFILTER_XT_*` | modules (`m`) | nftables/iptables rules, NAT, masquerade, logging, matches |
| `CONFIG_BRIDGE`, `VETH`, `MACVLAN`, `IPVLAN`, `VXLAN`, `8021Q`, `BONDING` | modules (`m`) | containers, virtual networks, VLAN/bonding |
| `CONFIG_NET_SCHED`, `IP_ADVANCED_ROUTER`, `IP_MULTIPLE_TABLES` | core (`y`), schedulers (`m`) | QoS/tc and policy routing |
| `CONFIG_TUN`, `CONFIG_WIREGUARD` | modules (`m`) | userspace VPN / WireGuard |
| `CONFIG_CFG80211`, `CONFIG_MAC80211`, `CONFIG_RFKILL` | modules/`y` | Wi-Fi stack and rfkill |
| `CONFIG_ATH9K_HTC`, `MT76x0U`, `MT76x2U`, `MT7921U`, `MT7601U`, `RT2800USB`, `RTL8XXXU`, `RTW88_*U`, `BRCMFMAC` | modules (`m`) | USB Wi-Fi adapters (firmware packages installed) |
| `CONFIG_USB_SERIAL`, `CONFIG_USB_SERIAL_CP210X`, `CONFIG_USB_SERIAL_CH341`, `CONFIG_USB_SERIAL_FTDI_SIO`, `CONFIG_USB_SERIAL_PL2303`, `CONFIG_USB_ACM` | modules (`m`) | USB serial adapters: Silicon Labs CP210x (Zigbee dongle), CH341, FTDI, PL2303, CDC ACM |
| `CONFIG_NFS_FS`, `CONFIG_CIFS`, `CONFIG_SMB_SERVER` | modules (`m`) | NFS/CIFS clients and ksmbd SMB server |
| `CONFIG_SQUASHFS`, `CONFIG_EROFS_FS` | modules (`m`) | read-only filesystems/containers |
| `CONFIG_THERMAL`, `CONFIG_THERMAL_OF`, `CONFIG_KALLSYMS` | built-in (`y`) | thermal framework and readable kernel traces |
| `CONFIG_CRYPTO_LZ4`, `CONFIG_CRYPTO_LZ4HC` | modules (`m`) | faster zram compression |

The module tree is installed in `/lib/modules/6.12.118`. Additional modules
load with `modprobe nft_*`, `modprobe bridge`, `modprobe veth`,
`modprobe cfg80211`, `modprobe ath9k_htc`, `modprobe tun`,
`modprobe wireguard`, `modprobe nfs`, `modprobe cifs`, `modprobe ksmbd`,
`modprobe usbserial`, and `modprobe cp210x` (verified on hardware: a Silicon
Labs CP2102N dongle enumerates as `/dev/ttyUSB0` with a stable
`/dev/serial/by-id/` symlink — ready for a Zigbee USB dongle).

### zram swap

`/etc/rc.local` creates a 256 MiB zram swap device at boot:

```sh
modprobe zram 2>/dev/null || true
if [ -e /sys/block/zram0/disksize ]; then
  echo 256M > /sys/block/zram0/disksize || true
  mkswap /dev/zram0 >/dev/null 2>&1 || true
  swapon -p 100 /dev/zram0 2>/dev/null || true
fi
```

The running kernel has `CONFIG_ZRAM=y`, so `zram0` is available immediately.
`swapon --show` reports `/dev/zram0` with priority 100.

## Hardware monitoring: hwmon and Cockpit

### MCU hwmon module

The board MCU is an 8051-compatible controller on I2C bus 0 at address `0x0a`:

| Register | Meaning |
|---|---|
| `0x07` | board temperature, whole degrees Celsius |
| `0x08` | fan tachometer raw register (uncalibrated) |

The out-of-tree module `nas520_mcu_hwmon` registers a read-only hwmon device
on adapter `i2c-0`:

- `/sys/class/hwmon/hwmon0/name` = `nas520_mcu`
- `/sys/class/hwmon/hwmon0/temp1_input` — millidegrees Celsius
- `/sys/class/hwmon/hwmon0/temp1_label` = `Board (MCU)`
- `/sys/class/hwmon/hwmon0/fan1_raw` — raw MCU tachometer byte (read-only
  custom attribute, not a standard hwmon fan channel)

The raw tachometer byte is deliberately not exposed as the standard hwmon
`fan1_input`: hwmon fan values are RPM, and the conversion from the raw MCU
register to RPM is not documented, so publishing the byte as RPM would be
misleading. As a result `sensors` shows only the temperature; the raw byte is
read directly from `fan1_raw`.

The module and userspace helper/Cockpit page are now maintained in the
separate GPL-2.0 repository
[`yatotoshka/nas520-sensors`](https://github.com/yatotoshka/zyxel-nas5xx-sensors).
The legacy image installs the module in
`/lib/modules/6.12.118/extra/nas520_mcu_hwmon.ko` and loads it via
`/etc/modules-load.d/nas520-mcu-hwmon.conf` (with
`MODULE_SOFTDEP("pre: i2c_ls1024a")`). The updated module exposes the raw
tachometer byte as `fan1_raw`; the helper supports both `fan1_raw` and the
legacy `fan1_input`. `sensors` output:

```text
nas520_mcu-i2c-0-0a
Adapter: i2c-ls1024a
Board (MCU):              +38.0°C
```

> The MCU `0x08` register is a raw tachometer value; its conversion to RPM is
> not documented. Read it directly from `fan1_raw` (e.g. `0x33` ≈ 51). The
> fan PWM is fixed at 30% by the kernel (`nas-pwms`, `0x9045802C = 0x5dc`),
> which corresponds to roughly 1200 rpm on this unit.

### Cockpit Sensors page

The plugin is installed in `/usr/share/cockpit/nas520/` and appears in the
Cockpit menu as **NAS520 Sensors**. Its helper
`/usr/local/sbin/nas520-sensors` prefers `/sys/class/hwmon/hwmon0` for
temperature and the raw fan tach byte (`fan1_raw`), reads PWM from
`mmiotool -r 0x9045802C`, and returns JSON for the web page. If the hwmon
module is not loaded, the helper falls back to direct I2C reads.

## Debian userspace and services

- **Release:** Debian 13.8 (trixie), upgraded in place from the cleaned
  Debian 11 image through bookworm; kernel remains in NAND.
- **Cockpit packages:** `cockpit`, `cockpit-bridge`, `cockpit-ws`,
  `cockpit-system`, `cockpit-storaged`, `cockpit-networkmanager`
  (`375-1~bpo13+1` from `trixie-backports`; source enabled at
  `/etc/apt/sources.list.d/trixie-backports.list`), `cockpit-navigator`, and
  `pcp` 6.3.8 (`pmcd` + `pmlogger` active). On Debian 13, Cockpit's metrics
  history uses the `pcp` package and `python3-pcp` rather than the former
  `cockpit-pcp` binary package.
- **Networking:** `NetworkManager` manages `eth0` with DHCP profile `eth0`
  (`/etc/NetworkManager/NetworkManager.conf` uses `plugins=keyfile`);
  `ifupdown` remains enabled only for `lo`. `wpa_supplicant` is unmasked and
  enabled for USB Wi-Fi adapters. `wireguard-tools` (`wg`, `wg-quick`) is
  installed for Cockpit WireGuard management.
- **SSH access:** `AllowGroups root users`; the `admin` account is in `users`.
- **DNS:** `/etc/systemd/resolved.conf.d/10-router-dns.conf` sets
  `DNS=192.168.0.1` and fallback `77.88.8.8`; `/etc/resolv.conf` is the
  systemd-resolved stub symlink.
- **NTP:** `chrony` synchronizes time through the router.
- **Kernel/sysctl settings:** `/etc/sysctl.d/99-ubifs-dirty.conf` sets
  `vm.dirty_writeback_centisecs = 500` and `vm.dirty_expire_centisecs = 3000`
  (required for 32-bit UBIFS); `/etc/sysctl.d/99-nas520.conf` carries the
  network/VM tuning (IPv6 disabled, `vm.swappiness = 1`, TCP buffers).
- **Smart monitoring:** `smartmontools` runs with a `TimeoutStartSec=60s`
  drop-in to tolerate slow disk probing at boot; `/etc/smartd.conf` probes
  disks with `-d removable -d sat`, and a second drop-in
  (`smartmontools.service.d/20-removable.conf`: `SuccessExitStatus=17` plus
  `ExecCondition=/bin/sh -c "test -e /dev/sdb || test -e /dev/sdc"`) keeps
  the service green when no HDDs are installed.
- **Torrent client:** `transmission-daemon` (`4.1.0~beta2+dfsg-3+deb13u2`)
  with `/etc/transmission-daemon/settings.json` preset (login `admin` /
  `lol`; download dir `/data/Media/downloads`, incomplete dir
  `/data/Media/incomplete`; no user torrent state in the image). A drop-in
  `transmission-daemon.service.d/10-require-data.conf`
  (`ConditionPathIsMountPoint=/data`) starts it only when `/data` is mounted.
- **Startup robustness:** `/etc/fstab` lists the root filesystem by UUID and
  mounts `/data`/`/backup` with `nofail,x-systemd.device-timeout=10s` (plus a
  `noauto,nofail` `/mnt/usb-backup` entry), so the NAS boots cleanly with all
  HDDs removed (`systemctl --failed` empty). `/var/log/pcp` directories are
  owned by `pcp:pcp` so PCP logs persist on the SD root.
- **Persistent logs:** the `tmpfs /var/log` mount was removed; logs live on
  the ext4 SD root. `/etc/systemd/journald.conf.d/10-persistent.conf` sets
  `Storage=persistent`, `SystemMaxUse=200M`, `SystemKeepFree=1G`,
  `SystemMaxFileSize=32M`, `MaxRetentionSec=1month`, `Compress=yes`;
  `/var/log/journal` survives reboots (`journalctl --list-boots` shows
  earlier boots) and rsyslog writes `/var/log/syslog`, `auth.log` and
  `kern.log` on the SD. NAND is used only for rescue/backup/config/uImage,
  not for continuous logs.
- **`/etc/rc.local`:** starts zram, sets LED triggers, and only starts
  `mdadm --monitor` if `mdmonitor.service` is not already running.

## Storage, backups and rollback

Two UBI volumes in NAND are used for local recovery data:

| Volume | Mount | Mode | Purpose |
|---|---|---|---|
| `rescue` | `/srv/nand-rescue` | read-only | emergency rescue rootfs |
| `backup` | `/srv/nand-backup` | read-write | local configuration backups |

`nas-ubi.service` attaches both volumes at boot. `nand-backup.timer` runs
`/usr/local/sbin/nand-backup.sh` daily; it stores compressed, mode-0600
archives under `/srv/nand-backup/backups/` and rotates to keep the two newest
archives. Each archive contains:

- `/etc` and `/boot` (including the new 6.12 uImage and config);
- `/usr/local/bin`, `/usr/local/sbin` (including the sensor helper and the
  backup script);
- `/usr/share/cockpit/nas520` (the custom Cockpit plugin);
- `/usr/lib/modules/6.12.118/extra` (the hwmon module);
- `/root`, `/home/admin` (caches/installers excluded), `/var/spool/cron`.

The restore instructions are in `/srv/nand-backup/README.txt` on the backup
volume.

### Btrfs data storage and archive backup

The board also has two 500 GB HDDs in the SATA bays:

| Device | Role | Layout / mount |
|---|---|---|
| `sdb` (ST3500320NS) | internal data | GPT, `sdb1` Btrfs label `DATA`, mounted `/data` (`noatime,compress=zstd:3,space_cache=v2`), subvolumes `archive` and `junk` |
| `sdd` (WD My Passport, external USB) | archive backup | GPT, `sdd1` Btrfs label `BACKUP`, mounted `/backup`; copy in `/backup/archive` |
| `sdc` (ST3500320NS) | retired | failing media (763 pending/uncorrectable sectors, failed self-tests, SATA resets); not used |

`archive-backup.timer` runs `/usr/local/sbin/archive-backup.sh` daily at
03:00: it creates a read-only snapshot of `/data/archive` under
`/data/.snapshots/` (keeping the 7 newest) and syncs the latest snapshot to
`/backup/archive` with `rsync -aH --delete`. In `/etc/fstab` the root
filesystem is listed by UUID, the `/data` and `/backup` entries use
`nofail,x-systemd.device-timeout=10s`, and `/mnt/usb-backup` is
`noauto,nofail` — Cockpit Storage shows the volumes when present, and the
board boots cleanly with all HDDs removed. The public SD image ships the same
entries (root UUID is image-specific) plus the backup script/units, with the
`archive-backup.timer` left disabled until `/data` and `/backup` are
configured.

Rollback material kept on the SD card and host:

- `/var/backups/rootfs-bullseye-20261222.tar.gz` — full pre-upgrade Debian 11
  rootfs archive (also copied to the laptop);
- `/var/backups/mtd3-kernel2-6.12.118-18.bin` — raw `mtd3` dump of the
  previous kernel #18;
- `/var/backups/modules-6.12.118-18` — previous #18 module tree;
- `/boot/uImage-6.12.118-nas520-full-18` — previous #18 uImage
  (`/boot/uImage-6.12.118-nas520-full` is the current #19);
- `kernel1` in NAND still holds the 6.6 fallback kernel;
- `/root/sources.list.bullseye`, `/root/sources.list.bookworm` and
  `/root/backports.list.bak-*` preserve the apt source files.

## Verification summary (hardware, 22 Dec 2026)

| Check | Result |
|---|---|
| Release / kernel | Debian 13.8 (trixie), `uname -r` = `6.12.118`, `uname -v` = `#19 SMP` |
| `systemctl --failed` | empty |
| Core services | ssh, NetworkManager, networking, wpa_supplicant, systemd-resolved, chrony, cockpit, pmcd, pmlogger, pmie, pmproxy, smartmontools, nas-ubi, nas-rtc-sync, watchdog, nas-watchdog — active |
| `/proc/config.gz` | present; netfilter/NF_TABLES=y, zram, IKCONFIG, TUN, WireGuard, NFS/CIFS, Wi-Fi stack as described |
| Firewall / networking | `nft` and `iptables` work; bridge/VETH test devices created and removed; all Wi-Fi USB driver modules load |
| Wi-Fi / VPN tools | `iw`, `rfkill`, `hostapd`, `wpa_supplicant`, `wireless-regdb`, firmware packages and `wireguard-tools` installed |
| zram | `/dev/zram0` 256 MiB swap, priority 100 |
| hwmon / `sensors` | `hwmon0` = `nas520_mcu`; `sensors` shows the temperature, raw fan tach available as `fan1_raw` |
| Cockpit | 375 (trixie-backports), HTTP 200 on `:9090`; overview and **NAS520 Sensors** pages shown in the screenshots above; `sda` shown mounted in `/` |
| PCP | `pmcd`, `pmlogger`, `pmie`, `pmproxy` active; `pminfo -f kernel.all.load` returns data |
| Network / DNS / time | `eth0` managed by NetworkManager (`connected`, DHCP); `getent hosts deb.debian.org` resolves; chrony synchronized; Cockpit Networking sees `eth0` |
| Data storage | `/data` (Btrfs `DATA`, subvolumes `archive`/`junk`) and `/backup` (Btrfs `BACKUP`) mounted; `archive-backup.timer` active and backup test passed |
| NAND / UBI | `/srv/nand-backup` (rw) and `/srv/nand-rescue` (ro) mounted; `/proc/mcu_wdt` = 1 |
| Hardware | MCU temperature `0x26`/`0x27` (38–39 °C), PWM `0x5dc` (30%), `/data` mounted |
| Backups | NAND archive contains uImage, config, hwmon module, plugin and helper |
| Boot without HDDs | all drives removed: clean boot, `systemctl --failed` empty (`nofail` fstab entries) |
| USB serial | `cp210x` loads; CP2102N dongle appears as `/dev/ttyUSB0` (`/dev/serial/by-id/usb-Silicon_Labs_CP2102N_...`) |
| Persistent logs | `/var/log/journal` on SD; `journalctl --list-boots` shows logs across reboots; rsyslog writes `syslog`/`auth.log`/`kern.log` on SD |
| Transmission | `transmission-daemon` starts only when `/data` is mounted (`ConditionPathIsMountPoint=/data`) |
