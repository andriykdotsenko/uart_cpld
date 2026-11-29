# uart_cpld

UART transmitter and receiver written in SystemVerilog for the Altera MAX II EPM570 CPLD. Tested on hardware with an FT232 USB-UART adapter and PuTTY: the board prints `HELLO WORLD` to the terminal and shows digits typed in the terminal on a 7-segment display.



https://github.com/user-attachments/assets/ec310d45-2dbb-468e-be67-9ed8bc876385



## Features

- `uart_tx` and `uart_rx` as independent modules, 8N1 frame format
- Baud rate set by parameters (`CLK_FREQ`, `BAUD_RATE`), default 115200 at 50 MHz
- Transmitter: sends `HELLO WORLD\r\n`, one character per second
- Receiver: samples each bit in the middle, rejects start-bit glitches, drops frames with a bad stop bit (framing error)
- Received digit `0`–`9` is shown on a 7-segment display
- RX input passes through a 2-FF synchronizer

## UART frame (8N1)

```
idle  start  D0 D1 D2 D3 D4 D5 D6 D7  stop  idle
 1      0    ← 8 data bits, LSB first →  1     1
```

At 50 MHz and 115200 baud one bit lasts `50 000 000 / 115 200 ≈ 434` clock cycles (8.68 µs). The rounding error is about 0.006 %.

## Modules

| Module | Purpose |
|---|---|
| `uart_tx` | FSM `IDLE → START → DATA → STOP`, sends one byte on `send` pulse, `busy` while transmitting |
| `uart_rx` | waits for the falling edge, checks the start bit at half a bit, shifts 8 bits in, checks the stop bit, `rx_valid` pulse |
| `synch` | 2-FF synchronizer for the asynchronous RX line |
| `clk_div` | 50 MHz → 1 Hz tick |
| `seg7_decoder` | 4-bit digit → 7-segment pattern (common anode) |
| `uart_top` | top level: message ROM, character counter, received digit register |

## Hardware

- Board: Altera MAX II EPM570T100, 50 MHz oscillator on PIN_64
- USB-UART adapter: FT232RL, logic level jumper set to **3.3 V**
- Wiring (crossed): board `tx` → adapter `RXD`, adapter `TXD` → board `rx`, common `GND`
- The board was powered from an Arduino board, used only as a 3.3 V power source (no data connection), because a separate power cable for the CPLD board was not available at the time
- Adapter `VCC` is not connected; only `TXD`, `RXD` and `GND` go to the board
- One common-anode 7-segment display with current-limiting resistors
- `tx` and `rx` use PIN_50 and PIN_51, which also drive the on-board LEDs, so the LEDs flicker during transmission

### Pin assignments

| Signal | Pin |
|---|---|
| `clk` | PIN_64 |
| `tx` | PIN_50 |
| `rx` | PIN_51 (weak pull-up on) |
| `seg[6:0]` | PIN_58, 57, 56, 55, 54, 53, 52 (bit 6 → bit 0) |

## Terminal settings

PuTTY (or any serial terminal): connection type Serial, the adapter's COM port, **115200**, 8 data bits, no parity, 1 stop bit, flow control **None**.

## Build

1. Open `uart.qpf` in Quartus II 13.0 Web Edition
2. Top-level entity: `uart_top`
3. Compile, then program the `.sof` through the USB-Blaster

## Results on hardware

**Oscilloscope:** one TX frame of the character `O` (`0x4F` = `0100 1111`). After the start bit the bits come LSB first: `1 1 1 1 0 0 1 0`, then the stop bit. Bit width ≈ 8.7 µs.

![UART frame 0x4F](images/uart_frame.jpg)

**Terminal:** `HELLO WORLD` received by PuTTY.

![PuTTY HELLO WORLD](images/putty_hello_world.png)

## Limitations

- The message is sent one character per second; opening the terminal in the middle of the message shows the rest of it first
- The display shows the low 4 bits of the received byte, so only `0`–`9` give a readable digit
- No parity bit and no flow control (RTS/CTS)
