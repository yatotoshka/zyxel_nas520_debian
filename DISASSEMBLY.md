# NAS520 disassembly and UART access

> ⚠️ Disassemble only with the power disconnected and all cables unplugged.
> Take photos of the screw positions first; do not pull on the fan connector.

1. Remove the **4 screws on the rear side**; this separates the fan. The 4-pin
   fan connector has a **plastic latch**.
2. Using a long Phillips screwdriver, remove the **two screws on the front**
   and the **two screws on the rear**.
3. Split the plastic case into two halves. It is similar to an Xbox 360 — the
   case is very tight; unclip it by hand, confidently.
4. Unscrew the board mounting screws and lift the board out to expose the UART
   pads/header.
5. Connect a **3.3 V USB-UART adapter** (GND, TX, RX) and use:
   - `ttyS0`, **115200 8N1**;
   - no hardware flow control.

> **Note:** UART access may be possible without full disassembly, but that
> variant has not been verified. The console is useful for barebox access,
> kernel command-line recovery and observing first boot.
