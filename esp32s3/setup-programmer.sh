#!/bin/bash
# Build the ch32fun "funprog" programmer for an ESP32-S3 and write it to the S3.
# Usage: setup-programmer.sh [port]
# Put the S3 in download mode first: hold BOOT, push RESET, release BOOT.
# Needs ESP-IDF 5.2 at $IDF_PATH (default ~/esp/esp-idf).
set -e
here="$(cd "$(dirname "$0")" && pwd)"
work="${WORK:-$here/.build}"
upstream=https://github.com/cnlohr/esp32s2-cookbook.git
rev=521fe4e   # tested revision; its ch32fun submodule matches ours (programmer v5.40)

if [ ! -d "$work/esp32s2-cookbook" ]; then
  mkdir -p "$work"
  git clone -q "$upstream" "$work/esp32s2-cookbook"
  git -C "$work/esp32s2-cookbook" checkout -q "$rev"
  git -C "$work/esp32s2-cookbook" submodule update -q --init ch32v003programmer/ch32fun
  (cd "$work/esp32s2-cookbook" && patch -p1 < "$here/esp32s3-port.patch")
fi
cd "$work/esp32s2-cookbook/ch32v003programmer"
rm -f sdkconfig   # the upstream sdkconfig is for the S2; sdkconfig.defaults holds our settings

export IDF_PATH="${IDF_PATH:-$HOME/esp/esp-idf}"
. "$IDF_PATH/export.sh" > /dev/null
idf.py -B build_s3 set-target esp32s3 > /dev/null
idf.py -B build_s3 build
port="${1:-$(ls /dev/cu.usbmodem* 2>/dev/null | head -n 1)}"
[ -n "$port" ] || { echo "No ESP32-S3 found. Connect its USB port (not UART) in download mode."; exit 1; }
idf.py -B build_s3 -p "$port" flash
echo "Done. Push RESET on the S3 (without BOOT) to start the programmer."
