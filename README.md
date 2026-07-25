# MC6850 ACIA Emulator for ATmega32A

Motorola MC6850 ACIA hardware emulator implemented in pure AVR assembly for the ATmega32A running at 20 MHz. Targeted for vintage host computer buses like the 6800, 6502, and Z80 running up to 1.0 MHz bus clocks.

## Hardware and Board Core

* **MCU**: ATmega32 or ATmega32A
* **Clock**: 20 MHz External Crystal
* **Arduino Core**: MightyCore
* **Compiler**: AVR GCC with GNU Assembler

## Key Features

* **Pre Decode Bus Architecture**: Responds to bus read cycles in under 100 ns using E low phase staging
* **Hardware USART Bridging**: Maps MC6850 control register divide ratios directly to ATmega hardware baud rates
* **Emulated Open Drain IRQ**: Toggles data direction registers to emulate physical open collector output
* **Hardware Handshaking**: Full active low hardware parsing for CTS, DCD, and RTS signals

## Repository Structure

* `src/6850.S`: Pure AVR assembly source code implementation
* `src/6850.ino`: Arduino environment wrapper for building via MightyCore
* `hex/6850.hex`: Precompiled binary firmware ready for direct flashing

## Wiring and Hardware Interface

### 1. Retro Host CPU Bus Connections

* **PB0 to PB7**: Host Data Bus lines D0 through D7 (Bidirectional)
* **PA0**: Chip Select 0 (CS0 active high)
* **PA1**: Chip Select 1 (CS1 active high)
* **PA2**: Chip Select 2 (CS2 active low)
* **PA3**: Register Select (RS input, low selects status or control, high selects data)
* **PA4**: Read or Write (RW input, high selects read, low selects write)
* **PA5**: Enable Clock (E or Phase 2 clock signal from host CPU)
* **PC1**: Interrupt Request (IRQ active low output, requires external 4.7k pullup resistor to VCC)
* **PC2**: Master Reset (Reset active low input from host system)

### 2. Serial and Modem Interface

* **PD0**: Hardware RXD (Connect to TTL serial TX line)
* **PD1**: Hardware TXD (Connect to TTL serial RX line)
* **PA6**: Request To Send (RTS active low output)
* **PA7**: Clear To Send (CTS active low input, ground if unused)
* **PC0**: Data Carrier Detect (DCD active low input, ground if unused)

## Register Mapping Summary

The host CPU addresses the emulator using the Register Select line.

* **RS = 0, Read**: Status Register (Reports receive buffer full, transmit buffer empty, carrier state, and errors)
* **RS = 0, Write**: Control Register (Configures clock dividers, word lengths, parity bits, and interrupt masking)
* **RS = 1, Read**: Receive Data Register (Reads incoming serial byte and clears receive buffer flag)
* **RS = 1, Write**: Transmit Data Register (Writes outgoing serial byte to USART and clears transmit empty flag)

## Clocking and Baud Rates

The assembly implementation calculates baud rates based on the system crystal oscillator frequency. With a 20 MHz crystal, the default initial configuration sets the serial speed to 9600 baud. You can adjust the UBRR register values in the source code if your target board uses a different crystal frequency.
