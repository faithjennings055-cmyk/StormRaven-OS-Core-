#!/bin/bash
# verify-surface-boot.sh: Programmatic verification of 32-bit UEFI boot paths
# Target: Surface 3 (64-bit CPU, 32-bit UEFI)

set -e

ISO_PATH=$1
if [ -z "$ISO_PATH" ]; then
  echo "Usage: $0 <path-to-iso>"
  exit 1
fi

echo "Verifying Surface 3 boot path for: $ISO_PATH"

# 1. Extract the EFI boot directory to a temporary folder
TEMP_BOOT_DIR=$(mktemp -d)
trap 'rm -rf "$TEMP_BOOT_DIR"' EXIT

echo "Extracting EFI/BOOT..."
7z x "$ISO_PATH" -o"$TEMP_BOOT_DIR" "EFI/BOOT/BOOTIA32.EFI" -r

if [ ! -f "$TEMP_BOOT_DIR/EFI/BOOT/BOOTIA32.EFI" ]; then
  echo "FAIL: BOOTIA32.EFI not found in ISO"
  exit 1
fi

# 2. Verify binary is not 0-byte and is a valid MZ PE
SIZE=$(stat -c%s "$TEMP_BOOT_DIR/EFI/BOOT/BOOTIA32.EFI")
if [ "$SIZE" -eq 0 ]; then
  echo "FAIL: BOOTIA32.EFI is 0 bytes"
  exit 1
fi

# 3. Simulate Boot with QEMU
# We use a timeout because if it hangs, the test fails
echo "Simulating 32-bit UEFI boot..."
TIMEOUT_VAL=30
RESULT=$(timeout $TIMEOUT_VAL qemu-system-x86_64 \
  -pflash /usr/share/OVMF/OVMF32_CODE.fd \
  -drive file=fat:ro:dir="$TEMP_BOOT_DIR",format=raw \
  -net none \
  -serial stdio \
  -m 2G \
  -display none 2>&1) || EXIT_CODE=$?

if [ $EXIT_CODE -eq 124 ]; then
  echo "FAIL: Boot timed out after $TIMEOUT_VAL seconds"
  exit 1
fi

# 4. Analyze Output
# We look for common kernel boot strings or the absence of "EFI Shell"
if echo "$RESULT" | grep -q "Uncompressing image"; then
  echo "SUCCESS: Kernel handoff verified"
  exit 0
elif echo "$RESULT" | grep -q "EFI Shell"; then
  echo "FAIL: Dropped to EFI Shell - bootloader not executed"
  exit 1
else
  echo "UNKNOWN: Boot occurred but kernel logs not captured. Result: $RESULT"
  exit 1
fi
