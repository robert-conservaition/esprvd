#!/bin/sh
# Write a binary image to a CH32V003 through the ESP32-S3 programmer,
# read it back, compare, then reboot the target.
# Usage: flash.sh image.bin
set -e
here="$(cd "$(dirname "$0")" && pwd)"
firmware="${1:?usage: flash.sh image.bin}"
work="${WORK:-$here/.build}"
rev=a824204   # ch32fun revision the patches are made for (programmer protocol v5.40)

# Get minichlink and apply the host side of the S3 port.
if [ ! -d "$work/ch32fun" ]; then
  mkdir -p "$work"
  git clone -q https://github.com/cnlohr/ch32fun.git "$work/ch32fun"
  git -C "$work/ch32fun" checkout -q "$rev"
fi
mcl="$work/ch32fun/minichlink"
if ! grep -q FUNPROG_STAGE "$mcl/pgm-esp32s2-ch32xx.c"; then
  (cd "$work/ch32fun" && patch -p1 < "$here/minichlink-s3.patch")
  rm -f "$mcl/minichlink"
fi
[ -x "$mcl/minichlink" ] || make -C "$mcl" minichlink
programmer="$mcl/minichlink"
export FUNPROG_STAGE=1

# Power-cycle the target from GPIO11 and halt it before its code runs.
"$programmer" -X h > /dev/null
"$programmer" -i 2>&1 | grep -q "Detected" || { echo "No CH32V003 found. Check the wiring."; exit 1; }

bytes="$(wc -c < "$firmware" | tr -d '[:space:]')"
readback="$(mktemp -t ch32-readback)"
part="$(mktemp -t ch32-part)"
echo "Writing $firmware ($bytes bytes)"
"$programmer" -E > /dev/null
"$programmer" -w "$firmware" flash

# Halt again, then read back. A long read can return one wrong byte at
# 172-byte boundaries, so re-read any mismatch in 8-byte parts.
"$programmer" -X h > /dev/null
"$programmer" -r "$readback" flash "$bytes" > /dev/null
for off in $(cmp -l "$firmware" "$readback" | awk '{print int(($1-1)/8)*8}' | sort -un); do
  n=$((bytes - off)); [ "$n" -gt 8 ] && n=8
  "$programmer" -r "$part" "$(printf 0x%08x $((0x08000000 + off)))" "$n" > /dev/null
  dd if="$firmware" of="$part.ref" bs=1 skip="$off" count="$n" 2>/dev/null
  cmp -s "$part" "$part.ref" || { echo "Verify failed at offset $off"; exit 1; }
done
echo "Readback matches."
"$programmer" -b > /dev/null
rm -f "$readback" "$part" "$part.ref"
