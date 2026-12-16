# AGENTS.md

Instructions for a coding agent that clones https://github.com/robert-conservaition/esprvd.git (if needed) and sets up an ESP32-S3 as a CH32V003 programmer and flashes a target. Read `esp32s3/README.md` for the details behind each step.

## Goal

Load the programmer firmware onto an ESP32-S3 DevKitC, then write a binary image to a CH32V003 over SWIO with `minichlink`, and verify it.

## Prerequisites (check, install if missing)

- git, make, a C compiler (to build `minichlink`).
- ESP-IDF 5.2 at `$IDF_PATH` (default `~/esp/esp-idf`), with its Python environment installed (`install.sh esp32s3`). If `export.sh` fails with the system Python, set `IDF_PYTHON_ENV_PATH` to the ESP-IDF Python environment.
- On Linux, `minichlink` needs hidapi/libusb and a udev rule for USB VID 0x303a, PID 0x4004 (see `99-minichlink.rules` in ch32fun).
- An image to flash (`.bin`, linked at 0x08000000). To build one, use ch32fun (`make` in a project with `TARGET_MCU := CH32V003`).

## Steps

1. **Ask the person to wire the hardware.** Do not guess; show this table:
   - S3 GPIO6 → CH32V003 SWIO (PD1)
   - S3 GPIO11 → CH32V003 VDD
   - S3 GND → CH32V003 VSS
   - 1 kΩ between SWIO and the target VDD
   - No other supply on the target. Large loads (LEDs, motors) on the target supply must stay off during programming.
2. **Ask the person to put the S3 in download mode:** hold BOOT while plugging in the native USB port. Check that a "USB JTAG/serial debug unit" device appears (`/dev/cu.usbmodem*` on macOS, `/dev/ttyACM*` on Linux).
3. **Load the programmer:** run `esp32s3/setup-programmer.sh`. It clones esp32s2-cookbook at revision 521fe4e, applies `esp32s3/esp32s3-port.patch`, builds for esp32s3 and flashes the S3.
4. **Ask the person to unplug and plug in the S3 without BOOT.** It must enumerate as "ESP32_S3 CH32V003Programmer". A RESET press is not enough on some boards.
5. **Flash the target:** run `esp32s3/flash.sh <image.bin>`. It clones ch32fun at a824204, applies `esp32s3/minichlink-s3.patch`, builds `minichlink`, halts the target at power-up, erases, writes, reads back, compares and reboots the target. Report "Readback matches." as success.

## Rules

- Always set `FUNPROG_STAGE=1` when you call `minichlink` yourself for a write. Without it, the last 8 bytes of each 64-byte page are lost.
- Do not run `swadgeterm` (the S3 debug log reader) at the same time as `minichlink`.
- Treat a long readback mismatch at 172-byte boundaries as a possible read fault: re-read those bytes in 8-byte parts before you report a failure (`flash.sh` does this).
- If you see "error -1 when sending hid feature report", the programmer stopped answering USB: ask the person to replug the S3, then retry.
- If the target does not answer ("Could not setup interface"), run `minichlink -X h` and retry. Then ask the person to measure SWIO and VDD to GND (both should be near 3.2 V at idle).
- To update the S3 later without the BOOT button: `minichlink -X R`, then run step 3 and step 4.
- Never apply 5 V to the target while the S3 powers it.
