# Zyxel NAS520 — installing Debian 11 (kernel in NAND, system on SD)

> A guide verified on real hardware: what is inside the device, how to flash
> the kernel, and how to make barebox boot Debian.
>
> This is the full, detailed version. The concise `README.md` serves the
> external audience; deviations from the image author's original notes are
> listed in Appendix C.

**Device:** Zyxel NAS520 (Mindspeed C2000 / `fsl,ls1024a`, 2× Cortex-A9)
**Bootloader:** barebox 2011.06.0 + uloader 2011.06.0 (SPI NOR)
**Scheme:** Debian on MicroSD (USB3), kernel — uImage in NAND
**Console:** USB-UART 3.3V, 115200 8N1

---

## 0. Verification status

Everything below was verified on a real NAS520 (not "should work"):

| Step | Status |
|-----|--------|
| Full SPI NOR + NAND dump taken and verified by md5 (optional/archival) | ✅ verified, see [STOCK_BACKUP.md](STOCK_BACKUP.md) |
| Network in barebox (`eth0`, PHY4) | ✅ verified |
| `uImage` (kernel + embedded DTB) recognized, CRC matches | ✅ verified |
| Kernel flashed to `kernel2`, read-back matched by md5 | ✅ verified |
| Booting Debian from SD (`root=/dev/sda`) | ✅ verified |
| FS expanded to the whole card (2.6 → 14.8 GiB) | ✅ verified |
| Editing `/env/config` and `/env/bin/boot`, `saveenv` | ✅ verified |
| Debian autostart without manual commands (after `reset`) | ✅ verified, twice |
| `tools/envfs.py`: assembled image accepted by `loadenv` | ✅ verified |
| `tools/postinstall.sh` | ✅ verified on a live system |
| In-place upgrade bullseye → bookworm → trixie | ✅ verified (see `UPGRADE_GUIDE.md`) |
| Watchdog (both), fan, temperature | ✅ verified (§9.4) |
| Backup kernel in `kernel1` | ⛔ not done (see Appendix E) |

Result: the Debian kernel lives in NAND (`mtd6`), the root is the SD card via
USB3, `uloader`/`barebox`/slot 1 are untouched.

---

## 1. Hardware facts (verified)

| Parameter | Value |
|----------|----------|
| SoC | Mindspeed C2000, `compatible = "fsl,ls1024a"` |
| RAM | 1 GB (per the stock Zyxel firmware boot log) |
| SPI NOR | 1 MB: uloader 256K, barebox 512K, env 256K (64K erase) |
| NAND | 256 MB, 2K page, 128K block |
| MicroSD | **via USB3** (dwc3), shows up in Linux as **`/dev/sda`** |
| LAN | 2 ports through an Atheros AR8328 switch; `eth0` = PHY4, `eth1` = PHY6 |
| Kernel | uImage, ARM, **uncompressed**, load/entry `0x0f008000`, DTB **inside** the image |
| initrd | **not needed** (ext4, USB-storage, xHCI, dwc3, sd — all `=y` in the kernel) |

You can check your hardware like this from Linux (Debian or the stock firmware
shell):

```sh
cat /proc/mtd
cat /proc/cpuinfo
free -m
```

### System image

`nas520_rootfs.img` is an **ext4 on the whole disk**, without a partition
table:

```
$ file nas520_rootfs.img
Linux rev 1.0 ext4 filesystem data, UUID=5660100c-…, volume name "SD_SYSTEM"
```

An important consequence: in Linux the card is `/dev/sda` (not `sda1` and not
`mmcblk0p1`), and `root=` must be `/dev/sda`.

The filesystem inside the image is about 2.6 GiB, so on a 16 GB card the FS
needs to be grown after writing (§5).

---

## 2. Flash memory layout

### SPI NOR (`/dev/mtd0…2`)

| mtd | Partition | Offset | Size |
|-----|--------|----------|--------|
| 0 | `uloader` | 0x000000 | 256K |
| 1 | `barebox` | 0x040000 | 512K |
| 2 | `env` | 0x0C0000 | 256K |

> **Do not touch** `uloader` and `barebox`. The barebox settings live
> separately, in the `env` partition (`/dev/mtd2`).

### NAND (`/dev/mtd3…8`)

| mtd | Partition | Offset | Size | Purpose |
|-----|--------|----------|--------|------------|
| 3 | `config` | 0x0000000 | 10M | config/UBI `ubi_config` |
| 4 | `kernel1` | 0x0A00000 | 10M | slot 1 kernel |
| 5 | `rootfs1` | 0x1400000 | 110M | slot 1 system |
| 6 | `kernel2` | 0x8200000 | 10M | **slot 2 kernel — this is where we write Debian** |
| 7 | `rootfs2` | 0x8C00000 | 110M | slot 2 system (stock Zyxel firmware) |
| 8 | `reserved` | 0xFA00000 | 6M | reserved |

A/B slots:

| Slot | Kernel | System | Stock Zyxel firmware version | env variables |
|------|------|---------|-----------|----------------|
| 1 | mtd4 | mtd5 | V5.21(AASZ.4) | `kernel_mtd_1=4`, `sysimg_mtd_1=5` |
| 2 | mtd6 | mtd7 | V5.21(AASZ.5)C0 | `kernel_mtd_2=6`, `sysimg_mtd_2=7` |

On our unit `next_bootfrom=2`, `curr_bootfrom=2`. Slot 1 remains untouched —
that is the insurance for rollback.

Bad NAND blocks: `0x0F280000` and `0x0F2A0000` — both in `reserved`.
**`kernel2` is clean.**

---

## 3. Requirements

- MicroSD of 4 GB or more (16 GB recommended, A1/A2 or Endurance)
- USB-UART **3.3V TTL** adapter (5V can kill the board)
- A TFTP server on a laptop (or an HTTP server, if flashing from Linux)
- A LAN cable into **the port that corresponds to `eth0`** (see §9.1)
- A terminal: `picocom`, `minicom`, `screen`, or Python + pyserial

---

## 4. Flash backup (optional, legacy)

A flash dump is **not required** to install Debian. The stock Zyxel firmware
(the original Zyxel Linux 3.2.54 system, NAND slot 2 / rootfs2) is legacy,
unsupported and not usable as a working NAS. If you still want an archival
dump of SPI NOR + NAND (the `dd`/`nanddump` commands, the md5 table, restore
steps; NAND is data-only, OOB omitted by default), see
**[STOCK_BACKUP.md](STOCK_BACKUP.md)**.

> ⚠️ **Rollback trade-off:** the full stock rollback in §11 restores `kernel2`
> (mtd6) and `env` (mtd2) from files from **your own pre-install dump**
> (`mtd6_kernel2.bin`, `mtd2_env.bin`). If you skip the dump and do not already
> have copies of these files from your device, that full stock rollback is not
> available. If you want to keep it, back up at least `mtd2` and `mtd6` before
> §8 / §9.3 — see **[STOCK_BACKUP.md](STOCK_BACKUP.md)**.

---

## 5. Preparing the SD card

### 5.1 Writing the image

```sh
lsblk                                   # find the card, e.g. /dev/sdX
sudo umount /dev/sdX* 2>/dev/null
sudo dd if=nas520_rootfs.img of=/dev/sdX bs=4M status=progress conv=fsync
sync
```

> ⚠️ `of=/dev/sdX` — the **whole card**, not a partition. There is no
> partition table in the image.

For the 6.12 kernel image (`nas520_6.12.img.zst` from Releases, see
[RELEASE_6.12.md](RELEASE_6.12.md)) — write the compressed copy directly:

```sh
zstd -dc nas520_6.12.img.zst | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync
sync
```

The FS in it is already 58.2 GiB (ext4, no partition table, `root=/dev/sda`).

### 5.2 Grow the FS to the whole card

The image takes 2.7 GB (the 6.12 image is already 58.2 GiB); on a 16 GB card
~12 GB would remain unused otherwise:

```sh
sudo e2fsck -f /dev/sdX
sudo resize2fs /dev/sdX
```

Verified on a 16 GB card: 2.6 GiB became **14.8 GiB** (≈13 GiB free). The
`SD_SYSTEM` label and UUID are preserved.

### 5.3 First boot

On the **very first** boot `/etc/preinit` runs `zy-nand-get`: it unpacks the
vendor initramfs into `/firmware` and extracts `/boot/uImage` (kernel 3.2)
and `/boot/bb.env` from NAND into files on the SD. This takes about a minute
and comes with noisy console output — nothing to be alarmed about. The system
kernel is already ours, from NAND; the files in `/boot` are just copies kept
for compatibility.

On subsequent boots `zy-nand-get` runs again (the marker file
`/etc/.zy-first.done` is not created in this image) but exits immediately
because the files are already in place — one or two lines in the log instead
of a minute of unpacking.

```sh
# after the first successful boot (optional)
sudo tune2fs -U random /dev/sdX
```

> Changing the UUID is safe because `root=` uses `/dev/sda`, not `UUID=`.
> If you want `root=UUID=…` — change the UUID **and** the bootargs at the
> same time.

---

## 6. TFTP server (openSUSE)

```sh
# remove the conflicting tftp package, install atftp
sudo zypper rm tftp
sudo zypper in atftp

# default directory
sudo mkdir -p /srv/tftpboot
sudo systemctl enable --now atftpd.socket

# check
echo test | sudo tee /srv/tftpboot/test.txt
atftp -g -r test.txt -l /tmp/test.txt 127.0.0.1 && cat /tmp/test.txt
```

Put the kernel into `/srv/tftpboot/`:

```sh
sudo mount -o loop,ro nas520_rootfs.img /mnt
sudo cp /mnt/boot/vmlinuz-6.6.84+nas5xx /srv/tftpboot/uImage
sudo umount /mnt
```

(or take the `uImage` from the author's archive). The file is already a
uImage with the DTB embedded — nothing needs to be built.

Checksums of our `uImage`:

```
size    7 948 950 bytes
md5     f9c83441a7f2815c0f95583a1522bdc5
CRC32   0x7c210d68
load    0x0f008000
```

### If TFTP is not needed: HTTP

For small files (scripts, the env image) plain HTTP is more convenient —
Debian uses it later as well:

```sh
python3 -m http.server 8000 --directory /srv/tftpboot
# on the NAS:
wget http://192.168.0.194:8000/postinstall.sh -O /tmp/postinstall.sh
```

TFTP in barebox remains needed only for flashing partitions
(`update … -m tftp`).

---

## 7. Console

```sh
sudo zypper in picocom
sudo picocom -b 115200 /dev/ttyUSB0
```

If your user is not in the `dialout`/`uucp` group — either use `sudo` or add
yourself to the group. On errors like `device reports readiness to read but
returned no data` — replug the adapter.

To enter barebox: press any key during `autoboot_timeout` (3 s) at power-on.
The prompt is `Barebox-C2K >/`.

---

## 8. Flashing the kernel to NAND

We write **only `kernel2`** (mtd6). `uloader`, `barebox` and slot 1 are not
touched.

> For the **6.12.118 (#9)** kernel image use `uImage-6.12.118-nas520-xz` from
> Releases (see `RELEASE_6.12.md`, md5/sha256 there as well). The expected
> CRC32 `0x7c210d68` below refers to the old 6.6 uImage.

### Option A — from barebox over TFTP (stock method)

```text
Barebox-C2K >/ ethact eth0
Barebox-C2K >/ eth0.ethaddr=5C:F4:AB:64:B7:CA
Barebox-C2K >/ eth0.serverip=192.168.0.194
Barebox-C2K >/ dhcp
Barebox-C2K >/ ping 192.168.0.194
```

> `serverip` is also set in `/env/config`; the `update` script re-reads it,
> so it is more correct to put your laptop's IP into `/env/config` right away
> (see §9.3).

Two typical mistakes at this step:

- `warning: No MAC address set. Using random address …` followed by
  `tftp failed: Network is down` — `dhcp` was not run (or `eth0.ethaddr` was
  not set). The order is exactly: `ethact` → `eth0.ethaddr` → `dhcp`.
- `dhcp` prints `T T T …` — wrong port / no link, see §9.1.

```text
Barebox-C2K >/ update -t kernel2 -d nand -m tftp -f uImage -c
```

`update` erases the partition, uploads the image, sets the write protection
and verifies the CRC itself. The expected CRC32 is `0x7c210d68`.

### Option B — from Linux (mtd-utils)

The `uImage` file is needed on the NAS itself (it will not fit into `/tmp` —
a 5 MB tmpfs there; put it on the SD). For example, fetch it over HTTP from
the laptop:

```sh
# on the laptop
python3 -m http.server 8000 --directory /srv/tftpboot

# on the NAS
cd /e-data/<uuid>
wget http://192.168.0.194:8000/uImage -O uImage
md5sum uImage        # f9c83441a7f2815c0f95583a1522bdc5

flash_erase /dev/mtd6 0 0
nandwrite -a -p /dev/mtd6 ./uImage

# verification: read back and compare
nanddump -q /dev/mtd6 | head -c 7948950 | md5sum
```

### bootm check

```text
Barebox-C2K >/ bootm /dev/nand0.kernel2.bb
```

If the image is broken, `bootm` returns with an error and `/env/bin/boot`
switches to slot 1 by itself. If the kernel **starts and panics** — there is
no automatic switch; roll back manually (§11).

---

## 9. Booting Debian

### 9.1 Network: which port works

In barebox the link status is checked like this:

```text
Barebox-C2K >/ phy stat
Barebox-C2K >/ phy read 4 1      # PHY4 = eth0
Barebox-C2K >/ phy read 6 1      # PHY6 = eth1
```

Bit `0x0004` in register 1 (BMSR) means link up. On our unit **`eth0`
(PHY4)** turned out to be the working one — the port that the stock Zyxel
firmware lists as "second". `eth1` (PHY6) showed link up but the MAC did not
transmit (`tx- carrier sense errors`) — packets did not make it through the
AR8328 switch.

If the network does not come up, initializing the switch helps:

```text
Barebox-C2K >/ switch init
```

### 9.2 What the bootargs should be

Debian boots from the SD entirely (`/dev/sda`), and `/etc/preinit` **is
present in the image** and does `zy-hw-init` + `exec /sbin/init` by itself,
so keep `init=`:

```text
Barebox-C2K >/ bootargs="console=ttyS0,115200n8 init=/etc/preinit root=/dev/sda rootwait rw rootfstype=ext4"
Barebox-C2K >/ bootm /dev/nand0.kernel2.bb
```

Test it manually, before any env changes. This is exactly how the first
Debian boot should be done.

### 9.3 Make the configuration persistent

The stock `/env/bin/boot` assembles `bootargs` itself. For SD boot it already
has a `rootfs_loc=sata` branch, but it hardcodes `root=/dev/sda2` (the image
has no partitions; the system sits on the whole disk).

The bootloader settings are not a file on disk but the `env` partition in SPI
(`mtd2`). barebox mounts it as the `/env` directory; two files are edited:
`/env/config` and `/env/bin/boot`.

#### What to change

| File | Was | Becomes |
|------|------|-------|
| `/env/config` | `rootfs_loc=nand` | `rootfs_loc=sata` |
| `/env/config` | `rootfs_type=ubifs` | `rootfs_type=ext4` |
| `/env/config` | `eth0.serverip=192.168.1.70` | your laptop's IP (TFTP) |
| `/env/bin/boot` | `root=/dev/sda2 …` | `root=/dev/sda … rootwait` |

Additionally (optional, but cleaner): in `/env/config` remove the line
`pcie_gen1_only=yes` and the line `bootargs="$bootargs mac_addr=…"`. Both
parameters were needed by the vendor 3.2 kernel; the 6.6 kernel boots without
them (verified), and in the cmdline they produced the garbage `mac_addr=,,`.

#### How to edit: the built-in editor

This barebox build has **no `setenv`**, but it does have `sedit`. Controls:

- `sedit /env/config` — open the file;
- **Ctrl-D** — save and exit, **Ctrl-C** — exit without saving.

The sequence (verified on the device):

```text
Barebox-C2K >/ mw 0x904700D0 0x010000A0     # feed the MCU watchdog
Barebox-C2K >/ sedit /env/config
Barebox-C2K >/ sedit /env/bin/boot
Barebox-C2K >/ cat /env/config              # check by eye
Barebox-C2K >/ cat /env/bin/boot
Barebox-C2K >/ saveenv
Barebox-C2K >/ reset
```

`saveenv` prints roughly:

```text
saving environment
spi_sector_erase: erase sector 12
Erasing Done.
spi_sector_erase: erase sector 13
Erasing Done.
Erasing Done.
Wrote 13568 bytes at sec 12 in 53 iterations.
```

(13568 bytes is the size of our env; yours may differ. SPI sectors 12–13 are
erased, i.e. only the `env` partition.)

#### What you should get

After `reset` Debian boots on its own, and the console shows this command
line (verified):

```text
Kernel command line: console=ttyS0,115200n8 init=/etc/preinit  ip=dhcp \
  root=/dev/sda rootfstype=ext4 rootwait rw noinitrd \
  mtdparts=spi0.0:256k(uloader)ro,512k(barebox)ro,256k(env);comcertonand:… \
  usb3_internal_clk=yes
```

The key parts: `root=/dev/sda` and `rootwait`. If you see `root=ubi0:rootfs`
— the env did not take effect (not saved, or the wrong file was edited): do
`sedit` + `saveenv` again.

> ⚠️ While the env has `rootfs_loc=sata`, the stock Zyxel firmware (Linux
> 3.2.54, NAND rootfs2) can no longer boot: its root stayed in NAND (ubifs),
> and the env now points to `/dev/sda`. Rollback — §11.

#### Method without the editor (optional)

If editing in a terminal is inconvenient (for example, "blind" serial access
only), the env can be assembled on the laptop and uploaded as a ready image:
`tools/envfs.py` (Appendix D). Verified sequence:

```text
Barebox-C2K >/ ethact eth0; eth0.ethaddr=5C:F4:AB:64:B7:CA; dhcp
Barebox-C2K >/ tftp env.bin /env.bin
Barebox-C2K >/ memcpy -s /env.bin -d /dev/mem 0 0x3008000 0x40000
Barebox-C2K >/ addpart /dev/mem 256K@0x3008000(envtest)
Barebox-C2K >/ mkdir /envtest
Barebox-C2K >/ loadenv /dev/mem.envtest /envtest
Barebox-C2K >/ cat /envtest/config
Barebox-C2K >/ saveenv /dev/env0 /envtest
Barebox-C2K >/ reset
```

`loadenv` into `/envtest` changes nothing in the working `/env` — it is a
trial run of the new image before anything is written to flash. The original
env is restored from the `mtd2_env.bin` dump the same way.

### 9.4 Watchdog and fan (in detail)

The board has **two independent watchdogs**. They are exactly why the board
"rebooted by itself" in barebox and got very hot.

| Watchdog | What it is | Timeout | Who feeds it |
|--------|---------|---------|------------|
| **SoC WDT** | C2000 hardware timer, `fsl,ls1024a-wdt`, driver `CONFIG_LS1024A_WATCHDOG=y` (built-in) | 15 s, pinged every 5 s (`/etc/watchdog.conf`) | `/usr/sbin/watchdog` (the `watchdog.service` unit) |
| **MCU watchdog** | an external MCU (`zyxel,nas-mcu`, the `wdt` line); if not "petted", it power-cycles the CPU | ~60 s (per a comment in the vendor `zy-hw-init`) | direct writes to the GPIO register `0x904700D0` (value `0x010000A0`) and `nas_keep_alive.sh` |

#### barebox

`barebox` does not feed the MCU watchdog. Hence the "spontaneous" reboots
some time after you enter the console. The fix is exactly the commands found
in the stock `/env/bin/init` / `/env/bin/boot`:

```text
mw 0x904700D0 0x010000A0     # MCU: reset/stop the watchdog
mw 0x90470058 0x05000000     # fan
mw 0x90458000 0x80000001     # PWM
mw 0x90458028 0x80001388
mw 0x9045802C 0x00000fa0
```

> The `mw` writes live in RAM only — they must be repeated after every reset.
> That is why they are written into the scripts that run at every boot.

The error branches of the vendor MFG script use a different value —
`mw 0x904700D0 0x020000A0` (in effect, a forced reset). **Do not confuse** it
with `0x010000A0`: the first "toggles" the board, the second calms the
watchdog.

#### What Debian does

1. **`/etc/preinit` → `/usr/local/bin/zy-hw-init`** (runs as `init=`, i.e.
   very early):
   - waits up to 10 s for `/dev/comcerto_wdt` **or** `/dev/watchdog0` to
     appear;
   - if the node is found — starts `/sbin/watchdog -t 8 -T 15 <node>`;
   - `echo 1 > /proc/mcu_wdt` — "stop the MCU watchdog" (`1` = stop,
     `0` = enable again). On our unit `/proc/mcu_wdt` = `1`.
2. **`/etc/rc.local`** — `busybox devmem 0x904700D0 w 0x010000A0` (feeds the
   MCU once more before multi-user).
3. **`watchdog.service`** — the stock Debian daemon with `/etc/watchdog.conf`:

   ```text
   watchdog-device   = /dev/watchdog
   watchdog-timeout  = 15
   interval          = 5
   realtime          = yes
   priority          = 1
   ```

   It is the one (PID `watchdog`, parent `watchdogd`) that holds
   `/dev/watchdog`.
4. **`nas-watchdog.service`** (`WantedBy=multi-user.target`,
   `DefaultDependencies=no`, `After=local-fs.target`, `Restart=always`,
   RT priority 99) → **`/usr/local/bin/nas_keep_alive.sh`**:

   ```sh
   dmesg -n 1
   while true; do
       echo . > /dev/watchdog
       /bin/busybox devmem 0x904700D0 w 0x010000A0 > /dev/null 2>&1
       sleep 5
   done
   ```

   The design is that one process feeds **both** watchdogs. In practice
   `/dev/watchdog` is already taken by the daemon from item 3, so
   `echo . > /dev/watchdog` produces `Device or resource busy` in the journal
   every 5 seconds. The MCU is really being fed though (the `devmem` line
   works). Fixed by a single edit — §10.1.

Enabled in the kernel:

```
CONFIG_WATCHDOG=y
CONFIG_LS1024A_WATCHDOG=y
CONFIG_WATCHDOG_HANDLE_BOOT_ENABLED=y   # if the WDT is already started by the
                                        # bootloader, the kernel feeds it until
                                        # userspace takes over
# CONFIG_WATCHDOG_NOWAYOUT is not set   # proper closing (magic close) works
CONFIG_WATCHDOG_OPEN_TIMEOUT=0          # no forced open timeout
```

What is actually on the device:

```text
$ ls -l /dev/watchdog*
crw------- 1 root root  10, 130 /dev/watchdog      # SoC WDT (misc)
crw------- 1 root root 248,   0 /dev/watchdog0     # the same WDT (cdev)

$ pgrep -a watchdog
38 watchdogd               # kernel thread
550 /usr/sbin/watchdog     # Debian daemon

$ cat /proc/mcu_wdt
1                          # MCU watchdog stopped

$ systemctl is-active watchdog nas-watchdog
active
active
```

- `zy-hw-init` looks for `/dev/comcerto_wdt` **or** `/dev/watchdog0` — the
  second node exists in 6.6, so the daemon starts normally.
- The node is opened **exclusively**, hence the `EBUSY` from
  `nas_keep_alive.sh`. To check who holds it: `sudo fuser -v /dev/watchdog`.
- `wdctl` (util-linux) reports no information on this build — see
  `dmesg | grep -i wdt`.

#### The boot race

`barebox` feeds the MCU right before `bootm` and buys ~60 s. In that time
Debian must reach `rc.local` / `nas-watchdog`. If the USB root takes long to
be detected (or the FS is being checked), a reboot loop every ~60 s is
possible.

How to tell the difference:

- a reboot about 60 s after the kernel starts, no panic → the MCU is not fed;
- a reboot ~15 s after userspace starts → the SoC WDT is open but nobody
  pings it (no `nas_keep_alive.sh`).

If you need to reliably survive a slow boot — add the following line to
`/etc/preinit` (it runs as init before systemd):

```sh
busybox devmem 0x904700D0 w 0x010000A0
```

`rootdelay=` is not suitable here: it delays mounting the root, i.e. it
widens exactly the window in which the MCU is not fed.

#### Verification

```bash
ls -l /dev/watchdog*
cat /proc/mcu_wdt 2>/dev/null      # 1 = MCU watchdog stopped
sudo fuser -v /dev/watchdog        # who holds the node
dmesg | grep -iE "wdt|watchdog|mcu"
systemctl is-active watchdog nas-watchdog
journalctl -b | grep -c "resource busy"   # must be 0 after §10.1
```

If `/proc/mcu_wdt` exists: `echo 1 > /proc/mcu_wdt` — stop (without a
reboot), `echo 0 > /proc/mcu_wdt` — enable again.

#### If the board goes into a reboot loop

1. Stop autoboot in barebox.
2. Do not boot Debian: `bootm /dev/nand0.kernel1.bb` (slot 1), or temporarily
   set `bootargs="console=ttyS0,115200 init=/bin/sh"` and in the shell:
   ```sh
   devmem 0x904700D0 w 0x010000A0
   mount -o remount,rw /
   ```
3. Fix `nas-watchdog` / `rc.local`, or add feeding to `/etc/preinit`.

If the kernel has already booted but hung (for example, a `VFS: Unable to
mount root fs` panic), the board can be rebooted over serial without the
power button:

```text
BREAK            # break condition (picocom: Ctrl-A Ctrl-B, screen: Ctrl-A B)
b                # SysRq-b = reboot
```

The kernel has `CONFIG_MAGIC_SYSRQ=y`, `CONFIG_MAGIC_SYSRQ_SERIAL=y`. After a
panic `CONFIG_PANIC_TIMEOUT=0` — i.e. the kernel does **not** reboot on its
own but hangs; after ~60 s the MCU watchdog power-cycles it anyway, and the
board returns to barebox.

#### The fan is a separate matter

The symptoms look similar (reboot/overheating), the causes differ: without
PWM the heatsink heats up; without feeding the board reboots.

What is actually in the image:

- `fancontrol.service` exists but is **always inactive**: it has
  `ConditionFileNotEmpty=/etc/fancontrol`, and there is no such file in the
  image (no `pwmconfig` config, and no `hwmon` nodes either).
- `zy-fanctrl.timer` **does not exist** (it is in neither
  `/etc/systemd/system` nor `/lib/systemd/system`).
- `/usr/local/bin/select-fan-speed.sh` — an interactive whiptail helper:
  reads the current PWM and edits a line in `/etc/rc.local`. Useless in a
  non-interactive setup.
- `/usr/local/sbin/fanctrl.sh` — an automatic temperature-based regulator
  (thresholds 40/42/45/49 °C), but nothing starts it automatically.
- `/sys/class/thermal` and `/sys/class/hwmon` are **empty** in this kernel;
  the temperature is read directly from the MCU: `sudo i2cget -y 0 0x0a 0x07`
  (value in °C, e.g. `0x1f` = 31 °C).

The fan does work: `/env/bin/boot` writes the PWM registers before `bootm`
(`0x9045802C` = `0xfa0`), but after Debian boots a different value is read —
the kernel is in control then. Check the actual state like this:

```bash
sudo mmiotool -r 0x9045802C     # PWM, 0x000005dc on our unit
sudo mmiotool -r 0x90470058     # 0x05000000
```

`0x000005dc` corresponds to roughly 1200 rpm. If the fan is noisy or, on the
contrary, stopped — set the value manually
(`sudo mmiotool -w 0x9045802C 0x00000fa0`) and check the temperature; to make
the value survive a reboot, add such a line to `/etc/rc.local`.

---

## 10. After installation

### 10.1 Optional: `tools/postinstall.sh`

The script lives in the repository, is safe and idempotent (it can be run any
number of times). Nothing it does is required for booting — these are minor
fixes "so it does not get in the way". It fixes the **already installed**
system: no need to reinstall the image, the fixes live in the SD filesystem.

```bash
# on the laptop
python3 -m http.server 8000 --directory /srv/tftpboot

# on the NAS
curl -fsSL http://192.168.0.194:8000/postinstall.sh -o /tmp/postinstall.sh
sudo sh /tmp/postinstall.sh --check   # see what will be done
sudo sh /tmp/postinstall.sh           # apply
```

The script version is printed in the first line (`nas520 postinstall
v1.1.0`); applied steps are written to
`/var/lib/nas520-postinstall/applied.log` with the version and time. This
means that after a script update it is enough to download it again and run
it — new steps are applied, old ones are skipped.

What it does:

1. In `/usr/local/bin/nas_keep_alive.sh` it comments out the line
   `echo . > /dev/watchdog` (keeping a `.orig` backup), leaves the MCU
   feeding via `0x904700D0` in place, and restarts `nas-watchdog.service`.
   Result: the journal no longer shows `Device or resource busy` every
   5 seconds.
2. Masks `fancontrol.service`, which cannot start in this image (no
   `/etc/fancontrol`). If `/etc/fancontrol` exists — it is left alone.
3. Prints the state: watchdog nodes, `/proc/mcu_wdt`, unit statuses,
   temperature (`i2cget 0 0x0a 0x07`) and the current fan PWM.

Verified output (first run after reverting the edits):

```text
nas520 postinstall v1.1.0 (apply mode)
== 1/2 watchdog keep-alive ==
   comment out 'echo . > /dev/watchdog' in /usr/local/bin/nas_keep_alive.sh
   restarted nas-watchdog.service
== 2/2 fancontrol ==
   disable and mask fancontrol.service (no /etc/fancontrol; fan runs from the SoC PWM)
== state ==
   watchdog devices : /dev/watchdog /dev/watchdog0
   /proc/mcu_wdt    : 1 (1 = MCU watchdog stopped)
   watchdog.service    : active
   nas-watchdog.service: active
   fancontrol.service  : inactive
   CPU temperature  : 28 C
   fan PWM 0x9045802C: 0x000005dc

applied by this script:
nas_keep_alive.sh: drop duplicate /dev/watchdog feeder	v1.1.0	2026-11-19T04:00:52Z
fancontrol.service: masked (no /etc/fancontrol)	v1.1.0	2026-11-19T04:01:11Z

done.
```

Second run:

```text
   already done: watchdog feeder patched
   already done: fancontrol.service masked
```

`--check` (same as `--dry-run`) changes nothing, it only prints `would …`.

Rollback: restore `nas_keep_alive.sh.orig` and run
`sudo systemctl unmask fancontrol` (optionally also
`rm -rf /var/lib/nas520-postinstall`).

### 10.2 Post-installation checks

This is not a retelling of the author's scripts, just a quick way to make
sure the image is alive:

```bash
# system and disk
uname -a                       # 6.6.84+nas5xx
lsblk                          # /dev/sda — your SD, no partitions
df -h /                        # the full card capacity (~15G)

# network (PFE)
ip -br a                       # eth0 UP with an address
lsmod | grep pfe
dmesg | grep -i pfe | tail

# Cockpit
curl -k -s -o /dev/null -w '%{http_code}\n' https://127.0.0.1:9090   # 200

# watchdog and fan
cat /proc/mcu_wdt              # 1
systemctl is-active watchdog nas-watchdog
sudo i2cget -y 0 0x0a 0x07     # temperature in °C
sudo mmiotool -r 0x9045802C    # PWM

# the image author's RAID plumbing
ls /etc/udev/rules.d/99-raid-rebuild.rules
cat /etc/mdadm/mdadm.conf
systemctl status mdmonitor --no-pager   # inactive while there are no arrays — normal
journalctl -t raid-auto -n 20 --no-pager
```

If Ethernet did not appear:

```bash
dmesg | grep -i pfe
lsmod | grep pfe
ip link
```

---

## 11. Rollback

> ⚠️ This rollback requires your own `mtd6_kernel2.bin` and `mtd2_env.bin`
> files from a dump taken before installation (see
> [STOCK_BACKUP.md](STOCK_BACKUP.md)). The dump is optional to run Debian, but
> without these files the full stock rollback is not possible.

`uloader`, `barebox`, `config`, `kernel1`, `rootfs1`, `rootfs2` and
`reserved` were not changed. Exactly two partitions were rewritten:

| Partition | What is there now | How to restore |
|--------|-----------|-------------|
| `kernel2` (mtd6) | Debian kernel | `mtd6_kernel2.bin` from the dump |
| `env` (mtd2) | `rootfs_loc=sata`, `root=/dev/sda` | `mtd2_env.bin` from the dump |

A full rollback = restoring both partitions. The order matters: **kernel
first, then env**, otherwise the board will try to boot the vendor root with
the Debian kernel. The dump files themselves are described in
[STOCK_BACKUP.md](STOCK_BACKUP.md) (optional/archival).

### From Debian (verified)

```sh
# on the laptop
python3 -m http.server 8000 --directory /home/valov/nas520-nand-dump

# on the NAS
cd /tmp
wget http://192.168.0.194:8000/mtd6_kernel2.bin -O k2.bin
wget http://192.168.0.194:8000/mtd2_env.bin     -O env.bin
md5sum k2.bin env.bin      # compare with the md5 table in STOCK_BACKUP.md

sudo flash_erase /dev/mtd6 0 0
sudo nandwrite -a -p /dev/mtd6 k2.bin

sudo flash_erase /dev/mtd2 0 0
sudo dd if=env.bin of=/dev/mtd2 bs=64k
```

`dd: fsync failed for '/dev/mtd2': Invalid argument` is normal: MTD does not
support `fsync`, but the write does happen. Verify by reading back:

```sh
sudo dd if=/dev/mtd2 of=/tmp/env-read.bin bs=64k count=4 status=none
md5sum /tmp/env-read.bin   # must match mtd2_env.bin
```

After `sudo reboot` the board boots the original stock firmware again, exactly
as it did before the installation (the stock system itself remains
legacy/unsupported as a NAS).

### From barebox (if Debian does not boot)

The env can be restored without Linux too — the same verified way as in
§9.3: `tftp` → `memcpy` → `loadenv` into a separate directory →
`saveenv /dev/env0 <directory>`. The kernel in NAND is easiest to restore
from barebox with the stock vendor command:

```text
Barebox-C2K >/ ethact eth0; eth0.ethaddr=5C:F4:AB:64:B7:CA; dhcp
Barebox-C2K >/ update -t kernel2 -d nand -m tftp -f mtd6_kernel2.bin
```

> This variant was **not verified**: `update` expects a uImage and computes
> the CRC itself. If it refuses — restore `kernel2` from Debian with
> `nandwrite` (see above): Debian boots regardless of the `kernel2` contents
> as long as the env and the SD are alive.

### If only the env is broken

`env` is a separate SPI partition; it does not affect `uloader`/`barebox`,
and the board will reach the `Barebox-C2K >/` prompt in any case. It is
enough to restore `mtd2_env.bin` by any of the methods above.

> ⚠️ After the rollback the Debian boot is gone: the env will again contain
> `rootfs_loc=nand`. To return to Debian — repeat §9.3 (the kernel in
> `kernel2` is already in place, unless you overwrote it).

---

## 12. Troubleshooting

| Symptom | Cause / solution |
|---------|-------------------|
| `bootm` → `ERROR: out of memory` | the image is loaded into a file in ramfs (~10 MB malloc). Boot from NAND (`/dev/nand0.kernel*.bb`) or from Linux |
| `tftp` of a large file → `out of memory` | same: the ramfs is small. Write straight to the partition (`update -t kernel2 …`) |
| `dhcp` prints `T T T` | no reply / wrong port. Ctrl+C, `switch init`, check `phy stat`, move the cable to another LAN port |
| `warning: No MAC address set…`, then `tftp failed: Network is down` | `dhcp` was not run or `eth0.ethaddr` was not set. Order: `ethact eth0` → `eth0.ethaddr=…` → `dhcp` (§8) |
| `addpart … cannot create : File exists` | a partition with that name already exists in ramfs; take another name (e.g. `envtest2`). `rm -r` is not supported in barebox — only `rm`/`rmdir` |
| Link up, but ping does not work | packets do not pass through the AR8328 (`gemac_stats` → `tx- carrier sense errors`). Wrong port: you need `eth0`/PHY4 |
| `Rx pkt not on expected port` | the DHCP reply arrived on another switch port; this message is not fatal, the address is assigned |
| The board reboots ~15 s into barebox | the MCU watchdog has not been reset and the fan is off: `mw 0x904700D0 0x010000A0` + the PWM commands above (§9.4) |
| Debian reboots ~60 s after the kernel starts | the MCU watchdog is not fed: no `nas-watchdog`/`rc.local`, or the boot is too slow (§9.4) |
| Debian reboots ~15 s after userspace starts | the SoC WDT is open but nobody pings it: check `pgrep -a watchdog`, `systemctl status nas-watchdog` |
| `Device or resource busy` for `/dev/watchdog` every 5 s in the journal | `/dev/watchdog` is already held by `/usr/sbin/watchdog`; harmless, fixed by `tools/postinstall.sh` (§10.1) |
| `fancontrol.service` is always `inactive` | the image has no `/etc/fancontrol` — the unit condition fails. The fan runs from the PWM; `postinstall.sh` masks the unit (§9.4, §10.1) |
| Gets very hot in barebox | the fan is not enabled (see §9.4) |
| Debian panics with `VFS: Unable to mount root fs` | wrong `root=` (`/dev/sda`, not `sda1`/`sda2`/`mmcblk0`) or the wrong `uImage`. The kernel then hangs (`PANIC_TIMEOUT=0`); after ~60 s the MCU power-cycles the board and it returns to barebox |
| The board hangs after a panic, no power button at hand | over serial: `BREAK` (picocom: `Ctrl-A Ctrl-B`), then `b` — SysRq reboot |
| `dd: fsync failed for /dev/mtd2: Invalid argument` | normal for MTD: the write happens, verify by reading back ([STOCK_BACKUP.md](STOCK_BACKUP.md), §11) |
| Debian panics with `Requested init` | remove/check `init=/etc/preinit` (the file is present in the image) |
| The SD shows up as `sda`, not `mmcblk0` | that is expected: the MicroSD slot is connected via USB3 |
| Not enough space on `/` | `resize2fs` was not done (§5.2) |

Useful barebox commands:

```text
help                 list of commands
ls / cat / printenv
phy stat             PHY status
gemac_stats eth0     MAC statistics
switch init          AR8328 initialization
crc32 -f FILE        CRC of a file/partition
md / mw              register read/write
update -t …          flashing partitions
```

---

## 13. Disassembly and UART access

See **[DISASSEMBLY.md](DISASSEMBLY.md)** (English; photos in **[images/](images/)**).

---

---

## Appendix A. env variables

Stock values from our device (from the `mtd2_env.bin` dump):

```text
ip=dhcp
eth0.serverip=192.168.1.70
kernel_loc=nand
rootfs_loc=nand
rootfs_type=ubifs
kernelimage_type=uimage
kernelimage=uImage
rootfsimage=root.$rootfs_type-128k
spi_parts=256k(uloader)ro,512k(barebox)ro,256k(env)
nand_parts=10M(config),10M(kernel1),110M(rootfs1),10M(kernel2),110M(rootfs2),-(reserved)
rootfs_mtdblock_nand=2
autoboot_timeout=3
usb3_internal_clk=yes
bootargs=console=ttyS0,115200n8, init=/etc/preinit pcie_gen1_only=yes
bootargs=$bootargs mac_addr=$eth0.ethaddr,$eth1.ethaddr,$eth2.ethaddr
next_bootfrom=2
curr_bootfrom=2
kernel_mtd_1=4
sysimg_mtd_1=5
kernel_mtd_2=6
sysimg_mtd_2=7
fwversion_1=V5.21(AASZ.4)
fwversion_2=V5.21(AASZ.5)C0
ethaddr=5C:F4:AB:64:B7:CA
eth2addr=5C:F4:AB:64:B7:CB
serial_number=S150Z29005267
```

What changes for Debian (§9.3) — line by line:

```diff
-eth0.serverip=192.168.1.70
+eth0.serverip=192.168.0.194
-rootfs_loc=nand
+rootfs_loc=sata
-rootfs_type=ubifs
+rootfs_type=ext4
-bootargs="console=ttyS0,115200n8, init=/etc/preinit pcie_gen1_only=yes "
-bootargs="$bootargs mac_addr=$eth0.ethaddr,$eth1.ethaddr,$eth2.ethaddr"
+bootargs="console=ttyS0,115200n8 init=/etc/preinit "
```

and one line in `/env/bin/boot`:

```diff
-	bootargs="$bootargs root=/dev/sda2 rootfstype=$rootfs_type rw noinitrd"
+	bootargs="$bootargs root=/dev/sda rootfstype=$rootfs_type rootwait rw noinitrd"
```

The logic of `/env/bin/boot` (briefly):

- `kernel_loc=nand` → `kdev=/dev/nand0.kernel${curr_bootfrom}.bb`
- `kernel_loc=tftp` → download `$kernelimage` into `/dev/ram0.kernel`
- `rootfs_loc=nand` + `rootfs_type=ubifs` → `root=ubi0:rootfs ubi.mtd=$rootfs_mtdblock,2048`
- `rootfs_loc=sata` → `root=/dev/sda rootfstype=$rootfs_type rootwait rw noinitrd`
- after a failed `bootm` — `curr_bootfrom` is switched 1↔2 and the boot is
  retried (a kernel panic does not trigger this)
- before `bootm` — fan/PWM/watchdog (see §9.4)

---

## Appendix B. Flash dump (moved)

The former sections 4.1–4.5 (taking a flash backup: `dd`/`nanddump`
commands, the md5 table, restore steps) and the notes on how the dump was
taken now live in **[STOCK_BACKUP.md](STOCK_BACKUP.md)** — optional/archival,
not part of the Debian installation.

---

## Appendix C. Differences from the author's original notes

The notes from the author's archive (`README.txt`) were written for an older
image. Our `README.md` and this guide already account for everything listed;
the table is here to understand why the commands differ.

| Was in `README.txt` | Actually |
|-------------|-----------|
| `root=/dev/sda1`, `tune2fs … /dev/sda1` | the image has no partitions, the system is `/dev/sda` |
| `root=/dev/mmcblk0p1` | MicroSD on USB3, the device is `/dev/sda` |
| "an initrd is needed" / booting kernel + initrd | kernel with the DTB embedded, no initrd needed |
| `setenv` / `saveenv` in barebox | there is no `setenv` in this build: variables are set by assignment (`eth0.serverip=…`), files are edited with `sedit`, the env is saved with `saveenv` (verified) |
| "edit the config" without saying with what | this build only has `sedit <file>`: **Ctrl-D** — save, **Ctrl-C** — exit |
| `nand erase.part barebox`, `nand write … barebox` | **forbidden**: barebox/uloader are not touched, only `kernel1`/`kernel2` are written |
| TFTP directory not specified | on openSUSE it is `/srv/tftpboot` for atftp |
| flashing with "`update -t kernel`" | for slot 2: `update -t kernel2 -d nand -m tftp -f uImage` |
| `bootargs` without `init=` | `init=/etc/preinit` is mandatory: the image contains `/etc/preinit` |

---

## Appendix D. tools/envfs.py (optional)

The env in SPI is an image of a barebox filesystem (`envfs`). The script can
unpack it, build it and show its contents — handy if editing the files on the
laptop is more convenient than in `sedit`.

```sh
./tools/envfs.py list    nand-dump/mtd2_env.bin
./tools/envfs.py extract nand-dump/mtd2_env.bin env/
$EDITOR env/config env/bin/boot
./tools/envfs.py build   env/ env.bin --template nand-dump/mtd2_env.bin
```

The format (barebox 2011.06.0 of this board): a 0x1C-byte header
(`0x798fba79`, priority, crc32 of the entries, length of the entries, two
zero fields, crc32 of the first 0x18 bytes), followed by records
`{stamp, size, namelen, name, data}` aligned to 4 bytes. `build` takes the
`stamp` label from the template.

Verified: an image assembled by this script is accepted by `loadenv` in
barebox without CRC errors, the contents match the original, and after
`saveenv /dev/env0` the board boots with the new settings.

> An ordinary user does not need this script: `sedit` + `saveenv` is simpler
> and does not require keeping the laptop nearby.

---

## Appendix E. Backup kernel in kernel1 (not done)

The idea: write the same Debian kernel into `kernel1` (mtd4) as well, so that
the auto-fallback in `/env/bin/boot` (switching `curr_bootfrom` 1↔2 on a
failed `bootm`) loads a working kernel instead of the vendor 3.2 one.

Why it was not done this time:

- `/env/bin/boot` sets `root=/dev/sda` regardless of the slot, so booting the
  "backup" kernel only works with a live env and SD — i.e. it protects
  against a broken `kernel2`, but not against card problems;
- the vendor kernel in `kernel1` is lost in the process (restorable from the
  `mtd4_kernel1.bin` dump), i.e. the board stops being "rollback-able to the
  stock firmware" without reflashing;
- the benefit is small: `kernel2` is the same file that sits in the
  dump/archive.

If doing it: `flash_erase /dev/mtd4 0 0 && nandwrite -a -p /dev/mtd4 uImage`
from Debian, then verify `bootm /dev/nand0.kernel1.bb` manually and only then
rely on the fallback.

---

## Appendix F. Repository contents

| File | Purpose |
|------|-----------|
| `README.md` | short project description (English), quick start, links |
| `DISASSEMBLY.md` | disassembly and UART (English) |
| `images/` | photos for section 13 "Disassembly and UART access" |
| `RELEASE_6.12.md` | image with kernel 6.12.118 (#9): links, sums, upgrade path |
| `SHA256SUMS`, `MD5SUMS` | checksums of the 6.12 release assets |
| `INSTALL_GUIDE.md` | this guide |
| `tools/envfs.py` | envfs parse/build (Appendix D) |
| `tools/postinstall.sh` | optional post-install fixes (§10.1) |
| `.gitignore` | images and dumps (`*.img`, `*.img.gz`, `uImage`, `*.bin`) are not committed |

---

## Sources

- Author's images: <https://mega.nz/folder/zwIUiaAZ#dWQR1B-A20QjlfZXmADpuQ>
- Release with kernel 6.12.118 (#9) and the cleaned image: <https://github.com/yatotoshka/zyxel_nas520_debian/releases/tag/kernel-6.12.118>
- barebox: <https://www.barebox.org/doc/latest/>
- mtd-utils (`nanddump`, `nandwrite`, `flash_erase`): the `mtd-utils` package
