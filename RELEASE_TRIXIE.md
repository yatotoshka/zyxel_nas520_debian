# Zyxel NAS520 — Debian 13 (trixie), kernel 6.12.118 #19 (legacy release)

Legacy release for the Zyxel NAS520 (Comcerto C2000). Debian 13 runs from a
microSD card; Linux **6.12.118 #19** boots from NAND `kernel2` via the stock
barebox bootloader. For new installations use the maintained upstream projects
listed in [README.md](README.md).

## Assets

| File | Size | Description |
|---|---:|---|
| `nas520_6.12-trixie.img.zst` | 510 085 746 B (≈486 MiB) | Compact 8 GiB ext4 SD image; write to a card and grow with `resize2fs` |
| `uImage-6.12.118-nas520-full` | 3 280 153 B | Kernel 6.12.118 #19 for NAND `kernel2` |
| `SHA256SUMS.trixie`, `MD5SUMS.trixie` | — | Checksums of the release assets |

The image has no partition table (`root=/dev/sda`, label `SD_SYSTEM`). It is
8 GiB when unpacked; after writing to a larger card, grow it with `resize2fs`.

## What's included

- Debian 13.8 (trixie), armhf, with NetworkManager and Cockpit 375
- Kernel 6.12.118 #19: writable NAND, zram, hwmon/`sensors`, USB serial
  (CP210x/CH341/FTDI/PL2303), NFS/CIFS/ksmbd, WireGuard, netfilter/nftables and
  Wi-Fi drivers
- PCP metrics, persistent logs on SD, NAND backups and board scripts
- Sanitized image: SSH host keys and `/etc/machine-id` are generated on first
  boot; default login `admin` / `lol`

## Installation

```sh
zstd -dc nas520_6.12-trixie.img.zst | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync
sudo e2fsck -f /dev/sdX
sudo resize2fs /dev/sdX
```

Flash `uImage-6.12.118-nas520-full` to NAND `kernel2` (from barebox or Linux),
insert the card and boot the NAS. Detailed first-install and update steps are
in [README.md](README.md); the full deployed configuration is described in
[SOLUTION.md](SOLUTION.md).

## Checksums

Verify the downloaded assets from the release directory:

```sh
sha256sum -c SHA256SUMS.trixie
md5sum -c MD5SUMS.trixie
```

SHA-256 of `nas520_6.12-trixie.img.zst`:
`4159d026bcd593702b0014608e80eda7879b11e8012bfc5efb207cc13bdd82b4`

SHA-256 of `uImage-6.12.118-nas520-full`:
`e79a9fb310d05f09f8c13bf5e88039fb06151e70ffbb27d5f699f57579485cc0`

## Kernel and firmware sources

This is a **legacy release**. For new installations use the maintained
upstream projects: kernel [`petoknm/linux`](https://github.com/petoknm/linux)
and Debian image builder
[`petoknm/debian-nas-build`](https://github.com/petoknm/debian-nas-build).
The proprietary PFE firmware blobs are extracted from the stock Zyxel
firmware and are not included in this repository's current tree; see
[NOTICE](NOTICE) for provenance and licensing.
