# Образ NAS520: Debian 11 + ядро 6.12.118 (#9)

Очищенный образ microSD для Zyxel NAS520 (Comcerto C2000) на базе исходного
образа Debian 11 (bullseye), с ядром **6.12.118 (#9)** в NAND (`kernel2`) и
исправлениями платы. После первого запуска можно сразу обновить userspace до
свежего Debian (bookworm → trixie) по [UPGRADE_GUIDE.md](UPGRADE_GUIDE.md),
не перепрошивая ядро.

> ⚠️ **Статус тестирования:** первая загрузка очищенного образа проверена на
> железе (2 CPU, 0 stall, сервисы, `admin/lol`, SSH host keys, machine-id,
> LED/буззер, watchdog). Полный апгрейд **bookworm → trixie на этом образе с
> ядром 6.12 не проверялся** — путь обновления проверен на оригинальном
> bullseye с ядром 6.6; считайте обновление на 6.12-образе **частично
> протестированным**. Разборка корпуса и доступ к UART:
> [INSTALL_GUIDE.md §13](INSTALL_GUIDE.md#13-разборка-корпуса-и-доступ-к-uart).

## Ассеты релиза

[Releases: `kernel-6.12.118`](https://github.com/yatotoshka/zyxel_nas520_debian/releases/tag/kernel-6.12.118)

| Файл | Размер | Назначение |
|------|--------|------------|
| `nas520_6.12.img.zst` | 599 153 030 Б (≈571 МиБ) | SD-образ rootfs: ext4, 58.2 ГиБ, без таблицы разделов (`root=/dev/sda`); очищен от личных данных |
| `uImage-6.12.118-nas520-xz` | 2 801 005 Б | ядро 6.12.118 #9 для NAND `kernel2` (mtd6) |
| `SHA256SUMS`, `MD5SUMS` | — | контрольные суммы ассетов |

Важно: образ содержит модули ядра **6.12.118** (`/lib/modules/6.12.118`) и
firmware PFE — вместе с ним нужно прошить **`uImage-6.12.118-nas520-xz`** в
`kernel2` (см. ниже), иначе старый uImage 6.6 не найдёт свои модули.

## Что внутри

- **Debian 11 (bullseye)** userspace, как в оригинальном образе (OMV/Cockpit
  сохранены), но очищенный:
  - удалены личные данные: логи и журнал, `.bash_history`, `/root/.ssh`,
    SSH host keys, старые `/etc/machine-id`, личные записи OMV/Samba/Salt
    (включая UUID/серийники HDD и share-пути), DHCP-аренды, старые
    TLS-ключи; `ssl-cert-snakeoil` перегенерирован, пароль `admin` —
    новый hash для стандартного `lol`;
  - `/etc/machine-id` пуст и создаётся при первом старте;
  - SSH host keys генерируются при первом старте (`/etc/preinit`).
- **Ядро 6.12.118 #9**:
  - SMP: оба ядра Cortex-A9, исправлен bring-up CPU1;
  - NO_HZ_IDLE + `always-on` TWD (WFI в простое, без `idle=poll`);
  - SPI0 отключён (обход зависания `spi-nor` из-за отсутствующего serial
    clock gate) + blacklist `spi_nor`/`spi_dw_mmio`/`spi_dw`;
  - LED: `default-on`/`disk-activity` триггеры, `nas-watchdog.service`
    работает; `nas_keep_alive.sh` больше не пишет `0x904700D0` (не затирает
    LED) и только проверяет `/proc/mcu_wdt`;
  - буззер PWM5: sysfs `play`/`tone` и legacy `buzzerc`; аудиокодека на
    плате нет (`CONFIG_SOUND`/`MEDIA_SUPPORT` не включены, как и в стоке).
- Rootfs на SD: ext4 на всей карте, метка `SD_SYSTEM`, 58.2 ГиБ.
- Вход: **`admin` / `lol`**, `sudo` без пароля (как в оригинальном образе).

## Установка

1. Сделайте резервную копию флеша — [INSTALL_GUIDE.md §4](INSTALL_GUIDE.md#4-обязательно-резервная-копия-флеша).
2. Запишите SD-образ на карту **≥ 58.2 ГиБ**:
   ```sh
   zstd -dc nas520_6.12.img.zst | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync
   sudo e2fsck -f /dev/sdX
   # resize2fs /dev/sdX — только если карта больше 58.2 ГиБ
   ```
3. Прошейте ядро в NAND **`kernel2` (mtd6)** по [INSTALL_GUIDE.md §8](INSTALL_GUIDE.md):
   ассет `uImage-6.12.118-nas520-xz` (из barebox по TFTP или из Linux
   `flash_erase` + `nandwrite`).
4. Настройте barebox env по [INSTALL_GUIDE.md §9](INSTALL_GUIDE.md):
   `rootfs_loc=sata`, `rootfs_type=ext4`, в `/env/bin/boot` замените
   `root=/dev/sda2` на `root=/dev/sda ... rootwait`, затем `saveenv; reset`.
   Если env уже был исправлен ранее — шаг можно пропустить.
5. Первый запуск: вход `admin` / `lol`; `machine-id` и SSH host keys
   создадутся автоматически.

## Сразу обновить Debian

После первой успешной загрузки userspace можно обновить до свежего Debian
(bookworm → trixie), ядро 6.12 в NAND при этом не меняется — см.
[UPGRADE_GUIDE.md](UPGRADE_GUIDE.md) и скрипты в `tools/`.
⚠️ На очищенном 6.12-образе полный цикл обновления **не прогонялся** —
считайте этот шаг **частично протестированным** (проверен на оригинальном
bullseye с ядром 6.6):

```sh
sudo sh /tmp/bullseye-cleanup.sh
# /etc/apt/sources.list → bookworm
sudo nohup sh /tmp/dist-upgrade.sh bookworm >/dev/null 2>&1 &
# после reboot и проверки: sources.list → trixie, повторить dist-upgrade.sh trixie
sudo sh /tmp/post-upgrade-check.sh
```

## Контрольные суммы

`nas520_6.12.img.zst`:
- md5: `bc9ec0cb2ab516fd60d704935f4385f0`
- sha256: `39d2fd9e5822127f95343b27cef182acf70ea058de0e797094da3c1f86959070`

Распакованный `nas520_6.12.img` (62 534 975 488 Б):
- sha256: `a5037c3bb7d3d367f82527ad26e84fd87f829d0c449ef8bfd7afc0b3238c1773`

`uImage-6.12.118-nas520-xz` (2 801 005 Б):
- md5: `70ee9526f881b383db06ada1847d5268`
- sha256: `f65f14fa52d5992852675a9f3e65f45153ee4ac30e0a0d9b423aeef6efaf0efb`

Проверка:
```sh
sha256sum -c SHA256SUMS
md5sum -c MD5SUMS
```

---

## English summary

Cleaned microSD image for Zyxel NAS520 (Comcerto C2000): Debian 11 (bullseye)
base + Linux **6.12.118 (#9)** in NAND (`kernel2`). The image is sanitized:
logs/journal, shell histories, `/root/.ssh`, SSH host keys, old machine-id,
OMV/Samba/Salt personal data (HDD UUIDs/serials, shares), DHCP/NM leases,
old keys and apt cache removed. New SSH host keys are generated on first boot
(`/etc/preinit`), machine-id is empty and created by systemd, the `admin`
password hash was regenerated for the documented default `lol`.

- Release assets: `nas520_6.12.img.zst`, `uImage-6.12.118-nas520-xz`,
  `SHA256SUMS`, `MD5SUMS`.
- `nas520_6.12.img.zst`: 599 153 030 B; md5 `bc9ec0cb2ab516fd60d704935f4385f0`;
  sha256 `39d2fd9e5822127f95343b27cef182acf70ea058de0e797094da3c1f86959070`;
  raw image (62 534 975 488 B) sha256
  `a5037c3bb7d3d367f82527ad26e84fd87f829d0c449ef8bfd7afc0b3238c1773`.
- `uImage-6.12.118-nas520-xz`: 2 801 005 B; md5 `70ee9526f881b383db06ada1847d5268`;
  sha256 `f65f14fa52d5992852675a9f3e65f45153ee4ac30e0a0d9b423aeef6efaf0efb`.
- Install: back up flash (`INSTALL_GUIDE.md §4`), write the SD image
  (`zstd -dc nas520_6.12.img.zst | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync`),
  flash `uImage-6.12.118-nas520-xz` to `kernel2` (`INSTALL_GUIDE.md §8`),
  set barebox env `rootfs_loc=sata`, `rootfs_type=ext4`, `root=/dev/sda ... rootwait`
  (`INSTALL_GUIDE.md §9`). Login: `admin` / `lol`.
- Disassembly and UART access: [DISASSEMBLY.md](DISASSEMBLY.md) /
  [INSTALL_GUIDE.md §13](INSTALL_GUIDE.md#13-разборка-корпуса-и-доступ-к-uart)
  (photos in `images/`).
- Upgrade to fresh Debian (bookworm → trixie) after first boot:
  [UPGRADE_GUIDE.md](UPGRADE_GUIDE.md) and `tools/`.
  ⚠️ **Testing status:** first boot of the cleaned 6.12 image is verified on
  hardware; the full bookworm → trixie upgrade on this 6.12 image is **only
  partially tested** (the upgrade path was verified on the original bullseye
  image with kernel 6.6).
