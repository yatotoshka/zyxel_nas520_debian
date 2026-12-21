# Zyxel NAS520 — upgrading Debian 11 → 12 → 13

A step-by-step upgrade of an already installed system (see `INSTALL_GUIDE.md`)
from Debian 11 (bullseye) to Debian 13 (trixie) **without reinstalling**.

Only the userspace on the SD card changes. The `6.6.84+nas5xx` kernel stays
in NAND (`mtd6`) untouched: neither `uloader`, nor `barebox`, nor
`kernel1/rootfs1`, nor `env`. Therefore a rollback at any step means
restoring the SD image, not reflashing.

All of the below was verified on a real NAS520 on 19.11.2026: bullseye →
bookworm → trixie, with a reboot and checks after each step.

> For the image with kernel **6.12.118 (#9)** (Releases, see `RELEASE_6.12.md`)
> the upgrade path is the same: kernel 6.12 stays in NAND, only the SD userspace
> changes. After installing the image you can run the steps below immediately.
>
> ⚠️ **Testing status:** the full bullseye → bookworm → trixie upgrade was
> verified on 19.11.2026 on the **original** bullseye image with kernel
> 6.6.84+nas5xx. On the **cleaned image with kernel 6.12** only the first boot,
> kernel and peripherals are verified; the full upgrade cycle has **not been
> run on it** — treat the upgrade on the 6.12 image as **partially tested**.

---

## 0. Summary

| | bullseye (start) | bookworm | trixie (final) |
|---|---|---|---|
| Packages installed | 751 | 787 | 810 |
| Used on SD | 1.9 GiB | 1.9 GiB | 2.3 GiB |
| Kernel | 6.6.84+nas5xx | 6.6.84+nas5xx | 6.6.84+nas5xx |
| Cockpit | 239 | 287 | 337 |
| 45Drives | 0.5.10 (focal) | 0.5.10 (focal) | 4.6.4 / 0.5.14 / 0.1.14 |
| Step duration | — | 49 min | 55 min |

After the finish: network/DHCP, SSH, Cockpit (`:9090`), Samba, both
watchdogs, zram, fan and NAND — all in order, `systemctl --failed` empty.

---

## 1. What you need

- SSH access to the NAS (`admin`, passwordless sudo);
- ~3 GiB of free space on the SD (we had 13 GiB);
- a laptop with `zstd` and ~15 GiB for the SD image;
- a UART console is recommended — if the network or SSH dies after the
  upgrade, it is the only way in (see `INSTALL_GUIDE.md` §7);
- time: ~2 hours for both dist-upgrades (armhf, 1 GiB RAM).

All commands below run on the NAS unless explicitly marked "on the laptop".

---

## 2. Step 0. Full SD backup

The author's image (`nas520_rootfs.img`) is "day 0", not the state right
before the upgrade. So we image the whole card.

```bash
# on the laptop
mkdir -p /opt/nas520-backup && cd /opt/nas520-backup

ssh admin@<nas> 'sync; sudo sync'
ssh admin@<nas> 'sudo dd if=/dev/sda bs=4M status=none' \
  | zstd -T0 -3 -q -o sd-bullseye-$(date +%F).img.zst

zstd -t sd-bullseye-*.img.zst
sha256sum sd-bullseye-*.img.zst | tee SHA256SUMS
```

Checking the contents without unpacking to disk:

```bash
zstd -dc sd-bullseye-*.img.zst | head -c 67108864 > prefix.bin
file prefix.bin          # Linux rev 1.0 ext4 filesystem data, label 'SD_SYSTEM'
rm prefix.bin
```

Save the metadata next to it — it is useful for diffing after the upgrade:

```bash
ssh admin@<nas> 'dpkg --get-selections'              > dpkg-selections.txt
ssh admin@<nas> "dpkg-query -W -f='\${Package} \${Version} \${Architecture}\n'" > packages.txt
ssh admin@<nas> 'sudo tar -C / -czf - etc'           > etc.tar.gz
ssh admin@<nas> '{ uname -a; cat /proc/cmdline; lsblk; cat /proc/mtd; blkid; }' > system-info.txt
```

And the packages that are in no repository:

```bash
ssh admin@<nas> 'sudo apt-get install -y dpkg-repack'
ssh admin@<nas> 'sudo mkdir -p /tmp/repack && cd /tmp/repack && \
  sudo dpkg-repack linux-image-6.6.84+nas5xx linux-bsp-nas5xx \
                  linux-bsp-nas5xx-init linux-bsp-nas5xx-boot'
scp 'admin@<nas>:/tmp/repack/*' .
```

> **About the size.** Our image came out 13 GiB instead of ~2 GiB: the free
> space on the card had not been zeroed, and `zstd` honestly compressed the
> old data. This does not hurt restoration. If you need a compact image —
> before `dd` run `sudo fstrim -av` (if the card supports discard) or remount
> the root `ro` and use `zerofree`.

**Success criteria:** `zstd -t` OK, sha256 written, `dpkg-selections.txt` and
`etc.tar.gz` in place, the NAND dumps (if you took one, see
[STOCK_BACKUP.md](STOCK_BACKUP.md)) and the author's original image not
deleted.

---

## 3. Step 1. Cleaning bullseye

The stock image drags along OpenMediaVault, PHP 7.4, Salt, nginx and the 3.2
kernel. None of it is needed and it interferes with the upgrade. Script:
[`tools/bullseye-cleanup.sh`](tools/bullseye-cleanup.sh).

```bash
ssh admin@<nas> 'curl -fsSL http://<laptop>:8000/bullseye-cleanup.sh -o /tmp/c.sh'
ssh admin@<nas> 'sudo sh /tmp/c.sh 2>&1 | tee /root/phase1.log'
```

It is useful to first look at what will be removed:

```bash
sudo apt-get -s purge openmediavault-wol salt-minion salt-common \
  php7.4-bcmath php7.4-cgi php7.4-cli php7.4-common php7.4-fpm php7.4-json \
  php7.4-mbstring php7.4-opcache php7.4-readline php7.4-xml \
  php-cgi php-cli php-common php-fpm php-pam php-yaml \
  nginx nginx-common nginx-core libnginx-mod-http-geoip \
  libnginx-mod-http-image-filter libnginx-mod-http-xslt-filter \
  libnginx-mod-mail libnginx-mod-stream libnginx-mod-stream-geoip \
  wsdd linux-image-armhf linux-image-3.2.0-6-nas5xx \
  linux-headers-armhf linux-headers-3.2.0-6-nas5xx \
  linux-headers-3.2.0-6-common linux-kbuild-3.2
```

Exactly 30 packages are removed + 4 autoremove (`geoip-database`, `libgd3`,
`libgeoip1`, `libxpm4`). **Not removed** are `linux-bsp-nas5xx*` (they contain
`/etc/preinit`, `zy-*`, LEDs, fan) and `linux-image-6.6.84+nas5xx`.

Verification and reboot:

```bash
dpkg-query -W -f='${Package} ${Version}\n' | grep -E 'openmediavault|salt-|nginx|^php|wsdd|linux-.*3\.2' || echo none
sudo systemctl reboot
```

After the reboot: SSH, Cockpit on `:9090`, Samba, `watchdog`, `nas-watchdog`
— active; ~1.7 GiB used.

---

## 4. Step 2. bookworm

```bash
sudo cp /etc/apt/sources.list /root/sources.list.bullseye
sudo tee /etc/apt/sources.list >/dev/null <<'EOF'
deb http://deb.debian.org/debian bookworm main contrib non-free non-free-firmware
deb http://deb.debian.org/debian bookworm-updates main contrib non-free non-free-firmware
deb http://security.debian.org/debian-security bookworm-security main contrib non-free non-free-firmware
EOF
sudo apt-get update
```

The upgrade itself is [`tools/dist-upgrade.sh`](tools/dist-upgrade.sh); run
it via `nohup` so that an SSH drop does not kill `apt`:

```bash
scp tools/dist-upgrade.sh admin@<nas>:/tmp/
ssh admin@<nas> 'sudo nohup sh /tmp/dist-upgrade.sh bookworm >/dev/null 2>&1 &'
ssh admin@<nas> 'sudo tail -f /root/upgrade-bookworm.log'
```

What happens inside: `apt-get upgrade --without-new-pkgs`, then
`full-upgrade`, then `autoremove --purge`. Conffiles are kept
(`--force-confdef --force-confold`), `needrestart` asks no questions.

Actual numbers: 174 packages in the minimal upgrade, then 442 upgraded /
100 newly installed / 4 removed, 26 autoremove. 49 minutes.

Then:

```bash
sudo systemctl reboot
```

### bookworm pitfalls (all of them encountered on a live system)

| Symptom | Cause | Solution |
|---|---|---|
| SSH: `Permission denied`, the log shows `none of user's groups are listed in AllowGroups` | `sshd_config` still has `AllowGroups` with an OMV group that no longer exists | `sudo sed -i 's/^AllowGroups .*/AllowGroups root users/' /etc/ssh/sshd_config && sudo sshd -t && sudo systemctl restart ssh` |
| `wd_keepalive.service` failed, `watchdog.service` inactive | both daemons claim `/dev/watchdog` | `sudo systemctl stop wd_keepalive; sudo systemctl reset-failed wd_keepalive; sudo systemctl start watchdog` |
| `ldconfig: /lib/libzy.so is not an ELF file` | the author's image contains a 512-byte Zyxel stub | harmless, ignore |
| `/etc/resolv.conf` became a symlink to `systemd-resolved` | `resolvconf` was removed during the upgrade | normal, DNS works through `systemd-resolved` |

Post-reboot check — [`tools/post-upgrade-check.sh`](tools/post-upgrade-check.sh):

```bash
scp tools/post-upgrade-check.sh admin@<nas>:/tmp/
ssh admin@<nas> 'sudo sh /tmp/post-upgrade-check.sh'
```

Expected: `Debian GNU/Linux 12`, kernel `6.6.84+nas5xx`, `eth0` with an
address, 10 MTD partitions, `/proc/mcu_wdt` = 1, `apt-get check` without
errors.

---

## 5. Step 3. trixie

Same thing, only the sources change:

```bash
sudo cp /etc/apt/sources.list /root/sources.list.bookworm
sudo tee /etc/apt/sources.list >/dev/null <<'EOF'
deb http://deb.debian.org/debian trixie main contrib non-free non-free-firmware
deb http://deb.debian.org/debian trixie-updates main contrib non-free non-free-firmware
deb http://security.debian.org/debian-security trixie-security main contrib non-free non-free-firmware
EOF
sudo apt-get update
sudo nohup sh /tmp/dist-upgrade.sh trixie >/dev/null 2>&1 &
```

Actual numbers: 379 packages in the minimal upgrade, then 237 upgraded /
140 newly installed / 74 removed, 60 autoremove. 55 minutes.

Mostly old libraries are removed (the `t64` transition) and `libpython3.11`
(3.13 is installed), `insserv`/`sysv-rc`/`startpar`. **`isc-dhcp-client` and
`ifupdown` stay** — the network in `zy-hw-init` depends on them.

After the reboot:

```bash
sudo sh /tmp/post-upgrade-check.sh
```

Expected: `Debian GNU/Linux 13`, kernel `6.6.84+nas5xx`, all units active,
`systemctl --failed` empty (except `smartmontools` — see §6.2), 2.1–2.3 GiB
used.

---

## 6. Step 4. Final OMV and Cockpit plugin leftovers

### 6.1. OpenMediaVault leftovers

After `apt purge` files remain in the system that belong to no package — the
image author installed them. The most notable:

- `monit` with `openmediavault-*.conf` configs — every 30 seconds it logs
  that it cannot start `php7.4-fpm`, `nginx`, `omv-engined`;
- `folder2ram` — duplicates the `tmpfs` on `/var/log` from `/etc/fstab`;
- `/etc/openmediavault`, `/usr/share/openmediavault`,
  `/var/lib/openmediavault`, `/var/www/openmediavault`;
- SysV scripts `/etc/init.d/openmediavault*` and `K02*` links in
  `/etc/rc?.d`;
- cron jobs `/etc/cron.d/openmediavault-*`, `openmediavault-flushmailq`,
  `openmediavault-samba-recycle`;
- `/etc/systemd/system.conf.d/openmediavault-watchdog.conf`,
  `/etc/modules-load.d/openmediavault-watchdog.conf`.

All of this is removed by [`tools/omv-cleanup.sh`](tools/omv-cleanup.sh):

```bash
sudo sh /tmp/omv-cleanup.sh
```

The script disables `folder2ram`, sets `purge` for `monit` and `cron-apt`,
deletes the listed files and directories, and runs `daemon-reload`. After it
`systemctl --failed` is empty.

### 6.2. smartd without disks

`/etc/smartd.conf` in the image references `/dev/sdb` and `/dev/sdc`. If
there are no disks, `smartd` exits with code 17 and the unit stays in
`failed`. It is more correct to scan what is actually there:

```bash
sudo cp /etc/smartd.conf /root/smartd.conf.bak
printf 'DEVICESCAN -d sat -n standby,q -a\n' | sudo tee /etc/smartd.conf
sudo mkdir -p /etc/systemd/system/smartmontools.service.d
printf '[Service]\nType=simple\nSuccessExitStatus=17\n' \
  | sudo tee /etc/systemd/system/smartmontools.service.d/no-devices.conf
sudo systemctl daemon-reload
sudo systemctl restart smartmontools
```

`Exit 17` = "no SMART devices at all". It is not an error, so the unit counts
as successful. When disks appear, `smartd` will start normally and monitor
them.

### 6.3. `comcerto_wdt` in `/etc/modules`

The watchdog driver is built into the 6.6 kernel, but `/etc/modules` tries to
load it as a module:

```
Failed to find module 'comcerto_wdt'
```

Harmless, but it is better to comment out the line:

```bash
sudo sed -i 's/^comcerto_wdt$/# comcerto_wdt (built into the 6.6 kernel)/' /etc/modules
```

Keep the `pfe` line — it is the packet forwarding engine module, it is
needed.

### 6.4. 45Drives plugins

The `repo.45drives.com` repository declares the architectures `all amd64`, so
on armhf `apt` ignores its indexes. The packages are architecture-independent
(`all`) though, so we install them manually:

```bash
# on the laptop
mkdir -p /srv/tftpboot/45drives && cd /srv/tftpboot/45drives
for p in cockpit-file-sharing/cockpit-file-sharing_4.6.4-1trixie_all.deb \
         cockpit-navigator/cockpit-navigator_0.5.14-1trixie_all.deb \
         cockpit-identities/cockpit-identities_0.1.14-1trixie_all.deb; do
  curl -fsSL --http1.1 -O "https://repo.45drives.com/enterprise/debian/pool/main/c/$p"
done
sha256sum *.deb | tee SHA256SUMS

# on the NAS
cd /tmp/45d && curl -O http://<laptop>:8000/45drives/...   # all four files
sha256sum -c SHA256SUMS
sudo apt-get install -y ./cockpit-*.deb
```

`apt` will pull in `python3-botocore`, `inotify-tools`, `psmisc`, `rsync`,
`zip`, `file` if they are missing. These packages have no maintainer scripts,
so nothing gets restarted or patched.

Check:

```bash
cockpit-bridge --packages | grep -E 'file-sharing|navigator|identities'
dpkg-query -W -f='${Package} ${Version}\n' | grep cockpit
```

Expected: `4.6.4-1trixie`, `0.5.14-1trixie`, `0.1.14-1trixie`; in the browser
at `https://<nas>:9090` File Sharing, Navigator and Identities appear.

> **Why manually and not via the repository.** If you add the repository with
> `[arch=all]`, `apt` starts complaining about an architecture mismatch on
> updates. Manual `.deb` installation is more predictable; new versions are
> downloaded and installed on top the same way.

---

## 7. Step 5. Final check

```bash
sudo sh /tmp/post-upgrade-check.sh
```

| Check | Expected value |
|---|---|
| `PRETTY_NAME` | `Debian GNU/Linux 13 (trixie)` |
| `uname -r` | `6.6.84+nas5xx` (the kernel from NAND was not changed) |
| `ip -4 addr show eth0` | a DHCP address, default route |
| `systemctl --failed` | empty |
| `cockpit.socket`, `smbd`, `watchdog`, `nas-watchdog` | active |
| `grep -c . /proc/mtd` | 10 |
| `/proc/mcu_wdt` | 1 |
| `/proc/swaps` | `/dev/zram0` 256 MiB |
| `i2cget -y 0 0x0a 0x07` | temperature, °C |
| `mmiotool -r 0x9045802C` | `0x000005dc` (fan PWM) |
| `apt-get check` | no errors |
| `dpkg --audit` | empty |

Notes:

- `systemd-analyze` will show ~50 seconds of boot, ~30 of which is waiting
  for `UUID=c660be8e-…` from `/etc/fstab` (the image author's disk in
  `/srv/nas`). If there is no such disk, the line can be commented out or
  `x-systemd.device-timeout=` reduced.
- `i2cget` lives in `/usr/sbin` and is not in the `admin` user's `PATH` —
  run it via `sudo`.
- `wsdd` is absent in trixie. If you need NAS discovery in the Windows
  "Network", install `wsdd` from bookworm (`apt-get download wsdd` on a
  bookworm machine, or the `wsdd` 0.7 package from bullseye) — it is pure
  Python with almost no dependencies.

---

## 8. Rollback

NAND was not touched in this procedure, so the rollback is the SD card only.

**From a working system** (if ssh still answers):

```bash
# on the laptop, the card in a USB card reader, /dev/sdX — exactly the card
zstd -dc /opt/nas520-backup/sd-bullseye-2026-11-19.img.zst \
  | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync
sync
```

The image was taken from the whole card, so `resize2fs` is not needed — the
FS size already matches. Check:

```bash
sudo e2fsck -fn /dev/sdX
sudo blkid /dev/sdX     # the UUID must match the old one
```

**If the system does not boot:** UART console (`INSTALL_GUIDE.md` §7), in
barebox check that `kernel2` is in place (`mtd6`), and boot from the SD
manually if needed. The kernel and `env` were not changed, so there is
nothing there to break.

**If SSH is lost but the system is alive:** log in over UART, `admin`/`lol`,
then the same commands. Most often it is `AllowGroups` (§4) or a `dhclient`
that did not come up.

---

## 9. What remains from the original image

This is not junk but a working part of the BSP — it must not be removed:

| Component | Why |
|---|---|
| `linux-bsp-nas5xx`, `-init`, `-boot` | `/etc/preinit`, `zy-*`, LEDs, buttons, fan, MCU |
| `linux-image-6.6.84+nas5xx` | modules and `/boot` of the current kernel |
| `/etc/rc.local` | `/dev/gpio`, MCU feeding, zram, LEDs, `mdadm --monitor` |
| `/etc/preinit` | `zy-hw-init`, `dhclient`, first boot |
| `nas_keep_alive.sh` | the `/dev/watchdog` feeder |
| `/sbin/setLED`, `/sbin/buzzerc` | LEDs and buzzer (dynamically linked, they work after trixie) |

All four packages are marked `manual`, so `apt autoremove` will not touch
them.

---

## 10. Further

A cleaned image with kernel **6.12.118 (#9)** (SMP/NO_HZ, LED/buzzer, safe
watchdog, fresh SSH host keys on first boot) without personal data is published
in this repository: see **[RELEASE_6.12.md](RELEASE_6.12.md)** and
[Releases (tag `kernel-6.12.118`)](https://github.com/yatotoshka/zyxel_nas520_debian/releases/tag/kernel-6.12.118).
You can use it as a ready Debian 11 + kernel 6.12 base and upgrade the userspace
to fresh Debian (bookworm → trixie) right after first boot. The full upgrade
cycle on this cleaned 6.12 image is only partially tested (see the warning
above).

Scripts used here:

| File | Purpose |
|---|---|
| `tools/bullseye-cleanup.sh` | bullseye cleanup before the upgrade |
| `tools/dist-upgrade.sh` | unattended `upgrade` + `full-upgrade` with a log |
| `tools/post-upgrade-check.sh` | check after each step |
| `tools/omv-cleanup.sh` | OMV leftovers, monit, folder2ram |
| `tools/postinstall.sh` | idempotent image fixes (watchdog, fancontrol) |
