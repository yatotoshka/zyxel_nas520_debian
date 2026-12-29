# Images

## Cockpit screenshots

| File | Description |
|---|---|
| `cockpit_ui_nas520_main.png` | Cockpit overview page of the NAS520 (legacy trixie image) |
| `cockpit_ui_nas520_sensors.png` | NAS520 Sensors page, Russian UI, legacy image |
| `cockpit_ui_nas5xx_sensors.png` | NAS5xx Sensors page, English UI (current screenshot on the main README page; temperature, fan PWM, raw tach, load/uptime) |

## Disassembly and recovery photos

Directory [`disassembly/`](disassembly/) contains real NAS520 hardware photos
and clearly marked `PHOTO PENDING` SVG placeholders for stages that are still
to be photographed. All JPEG photos have EXIF/GPS metadata stripped and the
PCB barcode/serial label is redacted.

| File | Description |
|---|---|
| `04-chassis-top.jpg`, `04-chassis-bottom.jpg` | Metal chassis with main board installed (outer plastic shell removed) |
| `05-main-pcb-front.jpg` | Main PCB front side (serial label redacted) |
| `06-main-pcb-back.jpg` | Main PCB back side |
| `08-uart-adapter-wiring.jpg` | Current reference wiring with a 3.3 V USB-UART adapter |
| `*.svg` | Placeholders for missing disassembly/UART stages (see `DISASSEMBLY.md` photo checklist) |
