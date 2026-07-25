# MC6850 ACIA Emulator for ATmega32A

Motorola MC6850 ACIA hardware emulator implemented in pure AVR assembly for ATmega32A @ 20 MHz. Targeted for vintage host computer buses (6800, 6502, Z80) running up to **1.0 MHz bus clocks**.

## Hardware & Board Core
- **MCU:** ATmega32 / ATmega32A
- **Clock:** 20 MHz External Crystal
- **Core:** [MightyCore](https://github.com/MCUdude/MightyCore)
- **Compiler:** AVR-GCC with GNU Assembler

## Features
- **Pre-Decode Bus Architecture:** Responds to bus read cycles in **< 100 ns** ($t_{DDR}$) using $E=0$ phase staging.
- **Hardware USART Bridging:** Maps MC6850 control register divide ratios directly to ATmega hardware baud rates.
- **Emulated Open-Drain IRQ:** Toggles data direction registers (`DDRC`) to emulate physical open-collector output.
- **Hardware Handshaking:** Full active-low hardware parsing for $\overline{CTS}$, $\overline{DCD}$, and $\overline{RTS}$.
