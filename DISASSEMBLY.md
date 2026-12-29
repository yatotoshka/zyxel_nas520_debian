# NAS520 disassembly, UART access and recovery photos

> ⚠️ **Safety first.** Disconnect power and all cables before opening the
> NAS. Work on an anti-static surface and avoid touching exposed components.
> Do not pull the fan wires — the 4-pin fan connector has a plastic latch.
> Use only a **3.3 V** USB-UART adapter; 5 V UART will damage the SoC.
> If you are only installing the maintained Debian image, you do **not** need
> to disassemble the NAS: use the USB-pivot path in
> [`INSTALL_GUIDE.md`](INSTALL_GUIDE.md).

## Photo status

Real photos are already included for the PCB, chassis overview and current
UART adapter wiring. Missing assembly/recovery stages are temporarily shown as
`PHOTO PENDING` SVG placeholders; they will be replaced with real photos.
All included photos have EXIF/GPS metadata stripped; the PCB serial/barcode
label is redacted.

## Tools

- Phillips screwdriver (PH0/PH1), long-reach Phillips screwdriver
- Plastic prying tool or guitar pick for plastic clips
- 3.3 V USB-UART adapter (CP2102, FT232, CH340 or similar)
- DuPont/jumper wires (GND, TX, RX)
- MicroSD card and/or USB flash drive for testing images
- Optional: labels/marker to record screw positions and wire orientation

## 1. Rear panel, fan screws and casing screws

Remove the **4 screws on the rear side** holding the fan, then carefully lift
the fan and disconnect its **4-pin connector** by pressing the plastic latch.
Do not pull on the wires.

Continue with the **two screws on the front** and the **two screws on the
rear** that hold the outer plastic shell.

![Rear panel screws](images/disassembly/01-rear-panel-screws.svg)

## 2. Fan connector

The 4-pin fan connector is latched. Press the latch before pulling the plug;
a close-up photo makes this step much easier.

![Fan connector latch](images/disassembly/02-fan-connector.svg)

## 3. Opening the plastic case

Split the two plastic halves by hand — the clips are tight, similar to an
Xbox 360 shell. Work around the seam with a plastic tool rather than forcing
the halves apart. Take photos of the screw positions before removal.

![Opening the plastic case](images/disassembly/03-case-open.svg)

## 4. Metal chassis and board mounting

After the plastic shell is off, the main board sits in a metal chassis. Note
the chassis/board orientation and the mounting screws before removing the
board.

![Chassis top view](images/disassembly/04-chassis-top.jpg)

![Chassis bottom view](images/disassembly/04-chassis-bottom.jpg)

Unscrew the board mounting screws and lift the board out carefully to expose
the UART pads/header.

## 5. Main PCB overview

Front side: SoC, USB/SATA connectors, microSD adapter, NAND/flash and power
components. The device barcode/serial sticker is redacted.

![Main PCB front](images/disassembly/05-main-pcb-front.jpg)

Back side: solder pads, unpopulated headers and passive components.

![Main PCB back](images/disassembly/06-main-pcb-back.jpg)

## 6. UART pads and wiring

Connect the UART adapter to the board's UART0 pads/header:

- `GND` → adapter `GND`
- board `TX` → adapter `RX`
- board `RX` → adapter `TX`
- **3.3 V logic** only; no hardware flow control

Serial settings: **115200 8N1**, Linux device typically `/dev/ttyUSB0`.

![UART pads and pinout](images/disassembly/07-uart-pads.svg)

Current reference wiring with the adapter inside the chassis:

![UART adapter wiring reference](images/disassembly/08-uart-adapter-wiring.jpg)

The existing wiring photo does not clearly show the pad-level pinout; a
close-up with pad labels and adapter pin labels will replace this placeholder:

![USB-UART wiring close-up](images/disassembly/08-uart-adapter-3v3.svg)

## 7. Barebox console

After connecting UART, open a terminal at 115200 8N1: `/dev/ttyUSB0` on Linux
(for example `picocom -b 115200 /dev/ttyUSB0`). Power on the NAS and press a
key during the 3-second `autoboot_timeout` to reach the `Barebox-C2K >/`
prompt.

![Barebox console](images/disassembly/09-barebox-console.svg)

UART is required for manual barebox/TFTP flashing and recovery; see
[`INSTALL_GUIDE.md`](INSTALL_GUIDE.md) and [`STOCK_BACKUP.md`](STOCK_BACKUP.md).

## 8. USB / microSD port for installation

The USB flash drive used by the no-disassembly USB-pivot installer goes into
the NAS USB port; a microSD card can also be used with the legacy image. See
the external port location on the chassis/casing.

![USB and microSD port](images/disassembly/10-usb-sd-port.svg)

## 9. Reassembly

Reconnect the fan connector until the latch clicks, refit the board and
chassis screws, close the plastic case until all clips engage, and refit the
four rear fan screws.

![Reassembly](images/disassembly/11-reassembly.svg)

## Photo checklist

The following real photos are still needed to replace the `PHOTO PENDING`
placeholders:

1. Rear panel with the four fan screws and fan connector.
2. Close-up of the latched 4-pin fan connector.
3. Case screws and the moment the plastic shell is opened.
4. Close-up of the UART pads/header with GND/TX/RX and board orientation.
5. Close-up of the 3.3 V USB-UART adapter wiring and pin labels.
6. Barebox console (`Barebox-C2K >/`) and first-boot log.
7. USB/microSD port location for installation.
8. Reassembly: latched fan connector and closed case.

Please redact serial numbers, MAC addresses and any personal data before
contributing photos.
