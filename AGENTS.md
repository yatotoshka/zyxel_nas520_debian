# AGENTS.md — Zyxel NAS520 Debian repository

## Scope and rules

- This is the public repository `yatotoshka/zyxel_nas520_debian`.
  All documentation (including `INSTALL_GUIDE.md` and `UPGRADE_GUIDE.md`) and
  comments must be written in **English**.
- Never commit images, dumps, `*.zst`, `uImage`, or other large binaries to git
  (git hard limit 100 MB). Publish images and kernel assets as GitHub Release
  assets (limit 2 GiB) and update `SHA256SUMS` / `MD5SUMS` and
  `RELEASE_6.12.md`.
- Do not claim untested behavior as verified. Mark facts as verified on
  hardware, partially tested, or not tested. In particular:
  - first boot of the cleaned kernel 6.12 image is verified on hardware;
  - the full bullseye → bookworm → trixie upgrade on the cleaned 6.12 image
    is **partially tested** (verified on the original bullseye + 6.6 image).
- Use absolute GitHub links in Release notes (relative links break on Release
  pages).
- Never write personal data into a published image (logs/journal, shell
  histories, `/root/.ssh`, SSH host keys, old machine-id, OMV/Samba/Salt
  records with HDD UUIDs/serials, DHCP/NM leases, old TLS keys, apt cache).
  Public image defaults: `admin` / `lol`, `sudo` without password.
- Bootloader/NAND/SPI operations are destructive: warn explicitly and keep a
  rollback plan. Do not alter the upstream Baxi images; link to them instead.
- Taking a flash dump is **optional/legacy** and lives in `STOCK_BACKUP.md`,
  not in the main installation flow; the stock Zyxel Linux 3.2.54 firmware is
  legacy/unsupported and not usable as a working NAS. The docs must still note
  that the full stock rollback (§11) requires the user's own pre-install
  `mtd2`/`mtd6` dump (`mtd6_kernel2.bin`, `mtd2_env.bin`).
- Do not put secrets into git or logs. Qodo API keys and similar credentials
  stay in files with mode `600` outside the repository.
- The experimental f2fs image (`nas520_6.12-f2fs.img.zst`, pre-release
  `kernel-6.12.118-f2fs`, documented in `F2FS_EXPERIMENTAL.md`) does **not**
  replace the stable ext4 release `kernel-6.12.118`. Keep it explicitly marked
  as **experimental, a separate pre-release**: it is boot-tested on NAS520
  hardware (manual UART boot + persistent barebox env, 21.12.2026) and ships
  as a compact 4 GiB image expanded by `resize.f2fs`, but the upgrade path on
  f2fs is still untested. Keep the documented hardware test status accurate
  (never claim more than was verified), and never modify the stable release,
  its assets or its checksum files for it.

## Repository map

- `README.md` — overview, status matrix, quick start.
- `INSTALL_GUIDE.md` — full installation guide (flashing, NAND, env,
  rollback); §13 links to `DISASSEMBLY.md`.
- `UPGRADE_GUIDE.md` — guide: Debian 11 → 12 → 13 in place.
- `DISASSEMBLY.md` — English disassembly and UART access guide (`images/`).
- `STOCK_BACKUP.md` — legacy/optional: dumping the original SPI/NAND flash.
- `RELEASE_6.12.md` — cleaned image release notes, checksums, install and
  upgrade path (English).
- `F2FS_EXPERIMENTAL.md` — experimental f2fs-root variant of the cleaned 6.12
  image (pre-release `kernel-6.12.118-f2fs`); experimental, boot-tested on
  NAS520 hardware (manual + persistent env), upgrade on f2fs untested.
- `tools/`:
  - `bullseye-cleanup.sh`, `dist-upgrade.sh`, `post-upgrade-check.sh`,
    `omv-cleanup.sh` — upgrade helpers (tested on original bullseye + 6.6,
    not fully tested on the 6.12 image);
  - `postinstall.sh` — legacy fix for the original bullseye image; already
    applied on the cleaned 6.12 image (safe no-op);
  - `envfs.py` — optional barebox `env` extract/build utility.

## Platform facts

- Zyxel NAS520 (Mindspeed/Comcerto C2000, 2× Cortex-A9), 1 GiB RAM.
- Root filesystem is **ext4 on the whole microSD** (`root=/dev/sda`, no
  partition table); it is exposed via USB3.
- Kernel is in NAND `kernel2` (mtd6); barebox env is in SPI (`mtd2`).
  Bootargs are assembled by `/env/bin/boot`; `init=/etc/preinit` is required.
- Kernel 6.12.118 (#9) notes:
  - SMP + NO_HZ_IDLE with TWD `always-on` (no `idle=poll`);
  - `spi0` disabled + blacklist `spi_nor`, `spi_dw_mmio`, `spi_dw` (udev
    SPI-NOR probe hangs the board);
  - LEDs: `default-on`/`disk-activity` triggers, `nas-watchdog.service`;
    `nas_keep_alive.sh` must NOT write `0x904700D0` raw (shares
    `GPIO_OUT[63:32]` with LEDs), only check `/proc/mcu_wdt`;
  - PWM5 buzzer: sysfs `play`/`tone` and legacy `buzzerc`; no audio codec
    (`CONFIG_SOUND`/`MEDIA_SUPPORT` off, as in stock);
  - buttons: Power GPIO4, Reset GPIO5, Copy GPIO6; no `/dev/input` events;
  - fan: PWM4 fixed ~30%, `fancontrol` masked; MCU i2c `0x0a` reg `0x07`
    temperature, reg `0x08` tachometer.
- Release `kernel-6.12.118`:
  - `nas520_6.12.img.zst` — cleaned SD image (58.2 GiB ext4, no partitions);
  - `uImage-6.12.118-nas520-xz` — kernel 6.12.118 #9 for `kernel2`.

## Release / image checklist

1. Clean image: logs/journal, histories, `/root/.ssh`, `ssh_host_*`,
   `/etc/machine-id` (empty; generated on first boot), OMV/Samba/Salt
   personal data, DHCP/NM state, snakeoil, apt cache, new admin hash.
2. Verify `/etc/preinit` generates SSH host keys (`ssh-keygen -A`) if absent.
3. Run `e2fsck -f -y` on the image; test first boot on hardware (2 CPUs,
   0 stalls, `systemctl --failed` empty, login `admin/lol`).
4. Update `SHA256SUMS`, `MD5SUMS`, `RELEASE_6.12.md`; publish Release assets;
   keep `RELEASE_6.12.md` in sync with the Release notes and use absolute
   links.
5. Run `sh -n tools/*.sh` before committing script changes.

## Qodo Agentic Toolbox

* Use the installed Qodo skills whenever they are relevant or can provide useful context; let the skill choose the current Qodo commands and flags.
* For coding or code-review tasks, load relevant Qodo Review Standards when they can affect the work. Apply the rules that fit this repository and stack, and do not fetch them again in the same session if already loaded.
* When an answer depends on unfamiliar code, debugging or regression analysis, historical precedent, cross-repository impact, or technical documentation that describes real behavior, do not guess—check using Qodo's codebase and pull-request knowledge. Cite the repository, file/line, pull request, or commit behind important claims; distinguish verified facts from inference.
* Before opening a pull request, run Qodo's local pre-PR review with context describing what changed, why, key decisions, and links to the ticket or design. Evaluate every finding against the code and intent; fix only findings that are sound and in scope.
* After a pull request exists, use Qodo's structured PR review findings rather than scraping rendered review comments. Confirm the review is complete and covers the relevant commit, then apply the findings in the context of the code, task intent, and user direction. Explain what you fix and anything you deliberately leave unchanged.
* Perform one review-and-fix pass by default. Continue with another round when it is useful to validate meaningful fixes or when the user requests it, within an agreed limit. Finish when the applicable findings are addressed or another round would not produce meaningful progress, and report what remains.
* Use read-only Qodo discovery autonomously when relevant. When the work reveals a durable convention, offer to contribute it as a Qodo Review Standard; non-admin contributions become pending suggestions for admin review. Ask before creating a suggestion, administering standards, or performing forge mutations.
* On authentication errors, run `qodo whoami` to diagnose the current identity/session and run `qodo login` when authentication is missing or invalid. If Qodo remains unavailable, gated, or rate-limited, report that clearly and continue with local evidence when safe; do not retry in a loop.
