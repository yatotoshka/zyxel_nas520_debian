# NAS520 disassembly and UART access / Разборка NAS520 и доступ к UART

Photos: `images/` (see `images/README.md` for the expected file names).

## English

> ⚠️ Disassemble only with the power disconnected and all cables unplugged.
> Take photos of the screw positions first; do not pull on the fan connector.

1. Remove the **4 screws on the rear side**; this separates the fan. The 4-pin
   fan connector has a **plastic latch**.

   ![Rear side: 4 screws and fan connector](images/disassembly-01-fan-screws.jpg)

2. Using a long Phillips screwdriver, remove the **two screws on the front**

   ![Two screws on the front](images/disassembly-02-front-screws.jpg)

   and similarly the **two screws on the rear**.

   ![Two screws on the rear](images/disassembly-03-rear-screws.jpg)

3. Split the plastic case into two halves. It is similar to an Xbox 360 — don't
   be afraid. The case is very tight; prying with tools makes no sense. Just
   unclip it by hand, confidently.

4. Then you can unscrew the board.

   ![Board mounting, step 1](images/disassembly-04-board-screw-1.jpg)

5. Unscrew the board.

   ![Board mounting, step 2](images/disassembly-05-board-screw-2.jpg)

6. You now have access to the UART.

   ![UART location](images/disassembly-06-uart-access.jpg)

> **Note:** there may be a way to connect to the UART without disassembly, but
> it is more difficult; the author has not tried it — this is only an
> assumption. Console parameters: `ttyS0`, 115200 8N1 (see `INSTALL_GUIDE.md` §7).

## Русский

> ⚠️ Разбирайте только при выключенном питании и отключённых кабелях.
> Заранее сфотографируйте расположение винтов; не тяните за разъём вентилятора.

1. Открутите **4 винта с задней стороны** — это отделит вентилятор. Разъём
   4-pin вентилятора на **пластиковой защёлке**.

   ![Задняя сторона: 4 винта и разъём вентилятора](images/disassembly-01-fan-screws.jpg)

2. Длинной крестовой отвёрткой открутите **два винта спереди**

   ![Два винта спереди](images/disassembly-02-front-screws.jpg)

   и аналогично **два винта сзади**.

   ![Два винта сзади](images/disassembly-03-rear-screws.jpg)

3. Разъедините пластиковый корпус пополам. Если разбирали Xbox 360 — аналогично,
   главное не бояться. Корпус собран очень плотно, подсовывать что-то не имеет
   смысла. Нужно просто расщёлкнуть его руками, делать это уверенно.

4. После этого можно открутить плату.

   ![Крепление платы, шаг 1](images/disassembly-04-board-screw-1.jpg)

5. Открутите плату.

   ![Крепление платы, шаг 2](images/disassembly-05-board-screw-2.jpg)

6. Получаете доступ к UART.

   ![Расположение UART](images/disassembly-06-uart-access.jpg)

> **Примечание:** возможно, существует способ подключиться к UART без разборки,
> но это сложнее; автор этот способ не проверял — это предположение.
> Параметры консоли: `ttyS0`, 115200 8N1 (см. `INSTALL_GUIDE.md` §7).
