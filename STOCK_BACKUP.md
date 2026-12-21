# Zyxel NAS520 — stock firmware flash dump (optional, legacy)

> ⚠️ **The stock Zyxel firmware (the original Zyxel Linux 3.2.54 system,
> NAND slot 2 / rootfs2) is legacy, unsupported and not usable as a working
> NAS.** It still boots far enough to expose `/dev/mtd*` and `nanddump` for
> this archival dump, which is its only use here.
> The dump procedure below is **archival/optional** and is **not part of the
> Debian installation** — you do not need it to install or run Debian.
> It is kept only for those who want an archival copy of the original
> SPI NOR + NAND flash contents before modifying anything (the NAND dump is
> data-only; OOB is omitted by default).

A dump is taken **before** any writes to NAND. The only practical way is from
the stock Zyxel firmware (Linux 3.2.54, NAND slot 2 / rootfs2), which already
has `nanddump`, `/dev/mtd*` and working drivers.

> You cannot take a dump from barebox itself: `tftp` writes to a file, and
> the ramfs is limited to ~10 MB (verified: `tftp` of 22 MB → `Out of
> memory`, `bootm` of 7.6 MB → also `Out of memory`). That is why the dump is
> taken after booting the stock Zyxel Linux 3.2.54 system.

## 1. Prepare a directory

With the stock Zyxel firmware the card is mounted at `/e-data/<uuid>`:

```sh
D=/e-data/35b6074c9e7427375cef67d5406a73e8/nand-dump
mkdir -p "$D" && cd "$D"
df -h .        # ~260 MB of free space needed
```

## 2. SPI NOR — plain `dd`

```sh
dd if=/dev/mtd0 of=mtd0_uloader.bin bs=4096
dd if=/dev/mtd1 of=mtd1_barebox.bin bs=4096
dd if=/dev/mtd2 of=mtd2_env.bin    bs=4096
```

## 3. NAND — `nanddump` only (takes OOB/ECC into account)

```sh
for p in 3 4 5 6 7 8; do
    nanddump --bb=dumpbad -q -f mtd${p}.bin /dev/mtd${p}
done
```

`--bb=dumpbad` also saves the contents of bad blocks (the right thing for a
full dump). `--omitoob` is enabled by default: the file contains data only,
no OOB.

## 4. Verify and take off the card

```sh
md5sum *.bin > md5sums.txt
md5sum -c md5sums.txt
```

Our dump (reference values):

| mtd | Partition | Size, B | md5 |
|-----|--------|-----------|-----|
| 0 | uloader | 262 144 | `6dc46d70479e3a93a84969c43822a16b` |
| 1 | barebox | 524 288 | `df8a067c91be376a8b22c5081114cce9` |
| 2 | env | 262 144 | `0c86253e9a6bf403484fd9381a62e055` |
| 3 | config | 10 485 760 | `dfd028c6da6d25052775c16f97994bea` |
| 4 | kernel1 | 10 485 760 | `00eb14712dc6419ef92511b418c119c3` |
| 5 | rootfs1 | 115 343 360 | `9d52e64a596d6fc680a914ffb7474586` |
| 6 | kernel2 | 10 485 760 | `ed62b015ebfb2459e2400af061a9ea0e` |
| 7 | rootfs2 | 115 343 360 | `9992781b0a1e51785948743a632083fa` |
| 8 | reserved | 6 291 456 | `045848c1ba838010840a3d12b9e9863c` |

**Until the copy is on another storage device — do not touch NAND.**

## 5. Restoring (if ever needed)

```sh
# NAND: kernel2 — with the same tool that wrote it
flash_erase /dev/mtd6 0 0
nandwrite -a -p /dev/mtd6 mtd6_kernel2.bin

# SPI NOR: env (256 KiB) — plain dd after erasing
flash_erase /dev/mtd2 0 0
dd if=mtd2_env.bin of=/dev/mtd2 bs=64k
# dd may complain with "fsync failed" — that is normal for MTD,
# verify by reading back:
dd if=/dev/mtd2 of=/tmp/env-read.bin bs=64k count=4 status=none
md5sum /tmp/env-read.bin          # compare with the table above
```

`uloader`/`barebox` (`mtd0`/`mtd1`) do not need to be restored if they were
not touched. If it is ever needed — only `flashcp` from Linux, or
`update -t barebox`/`update -t uloader` from barebox, and **only** with a
working external programmer as a fallback.

## 6. How the dump was taken

- The stock Zyxel firmware (Linux 3.2.54) of slot 2 was booted from NAND
  (`/firmware/mnt/nand` — UBI rootfs2).
- The SD was mounted as `/dev/sda` in `/e-data/<uuid>`.
- Dumps: `dd` for `/dev/mtd0…2`, `nanddump --bb=dumpbad` for `/dev/mtd3…8`.
- Files: 257 MB, 9 files + `md5sums.txt`, all md5 matched (table above).
- The copy is kept off the NAS (on a laptop); binary dumps are not committed
  to the repository.

Note: to boot the stock Zyxel firmware again after installing Debian, follow
the rollback section of [INSTALL_GUIDE.md](INSTALL_GUIDE.md) (§11). Restore
**both** partitions, **kernel first, then env**: with `rootfs_loc=sata` or
with the Debian kernel still in `kernel2`, the stock root in NAND will not
boot correctly.
