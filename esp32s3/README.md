# ESP32-S3 as a CH32V003 programmer

Use an ESP32-S3 DevKitC (native USB) to program a WCH CH32V003 over its single-wire debug pin (SWIO). The host tool is `minichlink` from [ch32fun](https://github.com/cnlohr/ch32fun).

The programmer firmware is the ch32fun "funprog" programmer for the ESP32-S2 from [esp32s2-cookbook](https://github.com/cnlohr/esp32s2-cookbook/tree/master/ch32v003programmer) (revision 521fe4e), ported to the S3 by `esp32s3-port.patch`. The host side needs `minichlink-s3.patch` (ch32fun revision a824204).

## What the port changes

- Adds the missing `rgb.h` and `settings.h`, and turns off RGB, UPDI, MCO (the S3 has no APLL) and the CDC UART.
- Drives SWIO with the S3 dedicated GPIO instructions (1 CPU cycle). A normal S3 GPIO register write takes about 62 ns, too slow to sample the target reply. `oen_sel` is set so that the GPIO enable register still releases the pin.
- Sets the SWIO pad to 10 mA drive with timing T1:T2:T3:T4 = 10:10:12:48. At 40 mA the target did not reply.
- Waits 30 µs after each debug register access.
- Adds commands 0x14 and 0x15: load a 64-byte flash page in two 32-byte parts, then program it. On the S3, USB feature reports from the host that are longer than 64 bytes lose their second packet, so the normal page write loses the last 8 bytes of each page. `minichlink-s3.patch` makes `minichlink` use the new commands when `FUNPROG_STAGE=1` is set.
- Adds vendor commands for `minichlink -X`:
  - `t<T1>:<T2>:<T3>:<T4>:<drive>[:<wait_us>]` sets SWIO timing, pad drive (0..3) and the wait.
  - `h` switches the target power off and on (GPIO11) and sends halt requests during start-up, so the target is halted before its own code runs. Use it when the target code reconfigures the SWIO pin.
  - `p` measures the SWIO rise time, `m` measures GPIO timing, `c` and `a` capture SWIO traffic.
  - `R` reboots the S3 into download mode, so you can update it without the BOOT button.
- Turns on the debug log. Read it with `swadgeterm` from esp32s2-cookbook. Close it before you run `minichlink`.

## Wiring

![ESP32-S3 DevKitC to CH32V003 wiring](wiring.svg)

| ESP32-S3 | CH32V003 |
|---|---|
| GPIO6 | SWIO (PD1) |
| GPIO11 | VDD. The S3 switches the target power, so `-X h` can catch the target at power-up. |
| GND | VSS |
| 1 kΩ | between SWIO and the target VDD |

- Put the pull-up on the target VDD side, not on the S3 3V3. A pull-up to the S3 3V3 back-powers the target through SWIO when its VDD is off.
- GPIO11 gives about 3.2 V and only a few tens of mA. If the target board draws more (for example LEDs), keep that load off while you program it. A load that switches on can pull the supply down and corrupt the debug traffic.
- Keep SWIO free of heavy loads. About 1 nF on SWIO (for example a MOSFET gate) stops the target reply.
- Disconnect any other supply from the target while the S3 powers it.

## Set up the programmer

1. Connect the S3 USB port that enumerates as "USB JTAG/serial" (native USB).
2. Hold BOOT while you plug in the USB cable.
3. Run `./setup-programmer.sh`. It needs ESP-IDF 5.2 (`IDF_PATH`, default `~/esp/esp-idf`).
4. Unplug and plug in the S3 again, without BOOT. It enumerates as "ESP32_S3 CH32V003Programmer".

To update it later: `minichlink -X R`, then `./setup-programmer.sh`, then replug.

## Flash a target

```sh
./flash.sh image.bin
```

The script gets ch32fun, applies `minichlink-s3.patch`, builds `minichlink`, then:

1. Power-cycles and halts the target (`-X h`) and checks that it answers.
2. Erases the flash and writes the image with the staged page writes.
3. Halts the target again and reads the image back. A long read can return a wrong byte at 172-byte boundaries, so the script re-reads each mismatch in 8-byte parts before it reports a failure.
4. Reboots the target.

To use `minichlink` directly, set `FUNPROG_STAGE=1` for every write.

## Troubleshooting

- "error -1 when sending hid feature report": the programmer stopped answering USB. Unplug the S3 and plug it in again.
- "Could not setup interface": the target did not answer. Run `minichlink -X h`, then try again. Check that SWIO idles at the target VDD level.
- If reads are not stable, try other timing, for example `minichlink -X t10:14:12:56:1`.
