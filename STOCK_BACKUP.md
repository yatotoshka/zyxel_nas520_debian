# Zyxel NAS520 — optional stock SPI/NAND backup

> ⚠️ The stock Zyxel Linux 3.2.54 firmware is legacy and unsupported. The
> backup procedure below is **optional archival work**, not required for
> installing Debian. It is easiest while the stock firmware still boots and
> exposes `/dev/mtd*` and `nanddump`. Binary dumps contain device-specific data
> and are not committed to this repository.

Take a backup **before writing NAND or changing the barebox environment**,
especially if you want a full factory restore later.

## 1. Prepare storage

Use mounted storage with enough free space for the SPI and NAND partitions
(roughly 260 MB total). Paths differ between stock firmware releases; check
`mount`/`df -h` and create a directory there, for example:

```sh
mkdir -p /path/to/backup/nas520-mtd
cd /path/to/backup/nas520-mtd
df -h .
```

## 2. SPI NOR — plain `dd`

```sh
dd if=/dev/mtd0 of=mtd0_uloader.bin bs=4096
dd if=/dev/mtd1 of=mtd1_barebox.bin bs=4096
dd if=/dev/mtd2 of=mtd2_env.bin    bs=4096
```

## 3. NAND — `nanddump` (data + bad blocks)

```sh
for p in 3 4 5 6 7 8; do
    nanddump --bb=dumpbad -q -f "mtd${p}.bin" "/dev/mtd${p}"
done
```

`--bb=dumpbad` preserves bad-block contents; OOB is omitted by default.
Partition numbering/layout may vary with firmware; check `cat /proc/mtd`
before running the loop and map the names (`config`, `kernel1`, `rootfs1`,
`kernel2`, `rootfs2`, `reserved`).

## 4. Verify and copy off the NAS

```sh
md5sum *.bin > md5sums.txt
md5sum -c md5sums.txt
```

Copy the files and `md5sums.txt` to another machine and verify again. Until
the copy is safe on another device, do not modify NAND.

## 5. Restore

Restore only the partitions you changed, using the matching tool:

```sh
# NAND example: kernel2
flash_erase /dev/mtd6 0 0
nandwrite -a -p /dev/mtd6 mtd6.bin

# SPI NOR example: env
flash_erase /dev/mtd2 0 0
dd if=mtd2_env.bin of=/dev/mtd2 bs=64k
# verify by reading back
dd if=/dev/mtd2 of=/tmp/env-read.bin bs=64k count=4 status=none
md5sum /tmp/env-read.bin
```

Do not restore `uloader`/`barebox` unless necessary; if you must, use
`flashcp` from Linux or barebox `update`, and keep an external programmer as a
fallback. Restore the kernel before the environment when rolling back, since
a mismatched environment can make the stock root fail to boot.

See [`DISASSEMBLY.md`](DISASSEMBLY.md) for UART recovery and
[`INSTALL_GUIDE.md`](INSTALL_GUIDE.md) for installation procedures.
