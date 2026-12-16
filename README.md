# ESPRVD: program a CH32V003 with an ESP32-S3

Flash a WCH CH32V003 with an ESP32-S3 DevKitC that you may already have, instead of buying a WCH-LinkE.

The CH32V003 is a small, very cheap RISC-V microcontroller that JLCPCB stocks and can assemble. It runs from 2.7 V to 5.5 V, so it can sit directly on a 5 V rail. Its only programming interface is WCH's single-wire debug pin (SWIO), which normally needs a WCH-LinkE. This repository makes an ESP32-S3 speak that protocol, so you can program the chip with `minichlink` from [ch32fun](https://github.com/cnlohr/ch32fun).

## Quick start

1. Wire the ESP32-S3 to the CH32V003:

   ![ESP32-S3 DevKitC to CH32V003 wiring](esp32s3/wiring.svg)


   | ESP32-S3 | CH32V003 |
   |---|---|
   | GPIO6 | SWIO (PD1) |
   | GPIO11 | VDD (the S3 switches the target power) |
   | GND | VSS |
   | 1 kΩ | between SWIO and the target VDD |

2. Load the programmer onto the S3: hold BOOT, plug in the native USB port, run `esp32s3/setup-programmer.sh` (needs ESP-IDF 5.2), then replug without BOOT.
3. Flash your image: `esp32s3/flash.sh image.bin`. It erases, writes, reads back, compares and reboots the target.

See [`esp32s3/README.md`](esp32s3/README.md) for wiring notes, what the port changes and troubleshooting.

### Set it up with a coding agent

Paste this one line into your coding agent (for example Claude Code). No clone needed:

```text
Clone https://github.com/robert-conservaition/esprvd.git, then follow its AGENTS.md to set up my ESP32-S3 as a CH32V003 programmer and flash <path/to/image.bin> to my CH32V003; ask me whenever I need to wire, press a button or replug hardware.
```

## How it works

The programmer firmware is the ch32fun "funprog" programmer for the ESP32-S2 (from [esp32s2-cookbook](https://github.com/cnlohr/esp32s2-cookbook)), ported to the ESP32-S3:

- SWIO is driven with the S3 dedicated GPIO instructions, fast enough to sample the target reply.
- The SWIO pad runs at 10 mA drive with tuned timing.
- Flash pages go over USB in 32-byte parts, because the S3 loses the second packet of longer USB reports.
- The S3 can power-cycle the target and halt it before its own code runs, so a target whose firmware takes the SWIO pin can still be recovered.

## Credits

- [ch32fun](https://github.com/cnlohr/ch32fun) and [esp32s2-cookbook](https://github.com/cnlohr/esp32s2-cookbook) by CNLohr (MIT): `minichlink` and the funprog programmer this port is based on.
- [PicoRVD](https://github.com/aappleby/picorvd) by aappleby (MIT): this repository is a fork of it. The original RP2040 code and README are below, unchanged.

---

# PicoRVD (original README) 

This repo contains a GDB-compatible remote debug interface for the RISC-V based CH32V003 series of chips by WinChipHead.

It allows you to program and debug a CH32V003 chip without needing the proprietary WCH-Link dongle or a modified copy of OpenOCD.

The app runs on a Raspberry Pi Pico and can communicate with the CH32V003 via WCH's semi-proprietary single-wire (SWIO) interface.

**This tool is very, very alpha - beware of bugs**

## Repo Structure

**src** is the main codebase. It compiles using the Pico SDK + CMake.

**src/singlewire.pio** is the Pico PIO code that generates SWIO waveforms on GP28

**example** contains a trivial blink example that builds using cnlohr's "ch32v003fun" library. You will need gcc-riscv64-unknown-elf installed to build. See build.sh/flash.sh/debug.sh for basic usage.

**test** contains just a simple tests to exercise aligned and unaligned reads/writes via the debug interface.

## Usage

Connect pin PD1 on your CH32V device to the Pico's SWIO pin (defaults to pin GP28), connect CH32V ground to Pico ground, and add a 1Kohm pull-up resistor from SWIO to +3.3v.

After that run "gdb-multiarch {your_binary.elf}" and type "target extended-remote /dev/ttyACM0" to connect to the debugger (replace ttyACM0 with whatever port your Pico shows up as).

Most operations should be faster than the WCH-Link by virtue of doing some basic Pico-side caching and avoiding redundant debug register read/writes.

Not all GDB remote functionality is implemented, but read/write of RAM, erasing/writing flash, setting breakpoints, and stepping should all work. The target chip can be reset via "monitor reset".

## Building:

Install the prerequisites:
```
sudo apt install cmake gcc-arm-none-eabi gcc-riscv64-unknown-elf xxd
```

Then run build.sh in the repo root. CMake should auto-fetch the Pico SDK as part of the build process.

Run "upload.sh" to upload PicoRVD to your Pico if it's connected to a Pico Debug Probe, or just use the standard hold-reset-and-reboot to mount your Pico as a flash drive and then copy bin/picorvd.uf2 to it.

## Modules

PicoRVD is broken up into a couple modules that can (in principle) be reused independently:

### PicoSWIO
Implements the WCH SWIO protocol using the Pico's PIO block. Exposes a trivial get(addr)/put(addr,data) interface. Does not currently support "fast mode", but the standard mode runs at ~800kbps and should suffice.

Spec here - https://github.com/openwch/ch32v003/blob/main/RISC-V%20QingKeV2%20Microprocessor%20Debug%20Manual.pdf

### RVDebug
Exposes the various registers in the official RISC-V debug spec along with methods to read/write memory over the main bus and halt/resume/reset the CPU.

Spec here - https://github.com/riscv/riscv-debug-spec/blob/master/riscv-debug-stable.pdf 

### WCHFlash
Methods to read/write the CH32V003's flash. Most stuff hardcoded at the moment. WCHFlash does _not_ clobber device RAM, instead it streams data directly to the flash page buffer. This means that in theory you should be able to use it to replace flash contents without needing to reset the CPU, though I haven't tested that yet.

CH32V003 reference manual here - http://www.wch-ic.com/downloads/CH32V003RM_PDF.html

### SoftBreak
The CH32V003 chip does _not_ support any hardware breakpoints. The official WCH-Link dongle simulates breakpoints by patching and unpatching flash every time it halts/resumes the processor. SoftBreak does something similar, but with optimizations to minimize the number of page updates needed. It also avoids page updates during the common 'single-step by setting breakpoints on every instruction' thing that GDB does, which makes stepping way faster.

### GDBServer
Communicates with the GDB host via the Pico's USB-to-serial port. Translates the GDB remote protocol into commands for RVDebug/WCHFlash/SoftBreak.

See "Appendix E" here for spec - https://sourceware.org/gdb/current/onlinedocs/gdb.pdf

### Console
A trivial serial console on UART0 (pins GP0/GP1) that implements methods for debugging the debugger itself and basic device inspection.
Connect via "minicom -b 1000000 -D /dev/ttyACM0" (replace ttyACM0 with your debug probe port) and type "help" to get a list of commands.
