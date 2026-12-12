#!/usr/bin/env bash
# Boot a Kairos riscv64 raw disk image in QEMU and check that it reaches a
# login prompt on the serial console. Exit 0 on a login prompt, 1 otherwise.
#
#   qemu-boot.sh <image.raw> [timeout-seconds]
#
# The image is booted from a throwaway qcow2 overlay, so the input file is
# never written. Firmware is the EDK2 build for the QEMU "virt" machine:
# RISCV_VIRT_CODE.fd and RISCV_VIRT_VARS.fd (Ubuntu package qemu-efi-riscv64,
# Fedora package edk2-riscv64). Override with FW_CODE and FW_VARS.
set -euo pipefail

image="${1:?usage: qemu-boot.sh <image.raw> [timeout-seconds]}"
timeout_s="${2:-1800}"
# A raw image's first boot lands in the recovery system ("cos-recovery
# login:") and waits there for `kairos-agent reset`. That prompt is the pass
# condition: it means firmware, bootloader, kernel, initramfs and systemd all
# worked. Override LOGIN_PATTERN to look for something else.
pattern="${LOGIN_PATTERN:- login: }"

find_fw() {
  for p in "$@"; do [ -f "$p" ] && { echo "$p"; return; }; done
  return 1
}
FW_CODE="${FW_CODE:-$(find_fw /usr/share/qemu-efi-riscv64/RISCV_VIRT_CODE.fd /usr/share/edk2/riscv/RISCV_VIRT_CODE.fd)}"
FW_VARS="${FW_VARS:-$(find_fw /usr/share/qemu-efi-riscv64/RISCV_VIRT_VARS.fd /usr/share/edk2/riscv/RISCV_VIRT_VARS.fd)}"

work="$(mktemp -d)"
trap 'kill "${qemu_pid:-0}" 2>/dev/null || true; rm -rf "$work"' EXIT

# The firmware files are padded flash images: QEMU wants exactly 32 MiB.
cp "$FW_VARS" "$work/vars.fd"
truncate -s 32M "$work/vars.fd"
cp "$FW_CODE" "$work/code.fd"
truncate -s 32M "$work/code.fd"
qemu-img create -q -f qcow2 -b "$(realpath "$image")" -F raw "$work/overlay.qcow2"

log="$work/serial.log"
qemu-system-riscv64 \
  -machine virt,pflash0=pflash0,pflash1=pflash1 \
  -cpu rv64 -smp 4 -m 4G -nographic -no-reboot \
  -blockdev "node-name=pflash0,driver=file,read-only=on,filename=$work/code.fd" \
  -blockdev "node-name=pflash1,driver=file,filename=$work/vars.fd" \
  -drive "file=$work/overlay.qcow2,if=none,format=qcow2,id=hd0" \
  -device virtio-blk-device,drive=hd0 \
  -netdev user,id=n0 -device virtio-net-device,netdev=n0 \
  -device virtio-rng-device \
  >"$log" 2>&1 </dev/null &
qemu_pid=$!

deadline=$((SECONDS + timeout_s))
while [ "$SECONDS" -lt "$deadline" ]; do
  if grep -aq -- "$pattern" "$log"; then
    echo "PASS: login prompt after ${SECONDS}s"
    grep -a -- "$pattern" "$log" | tail -1
    exit 0
  fi
  if ! kill -0 "$qemu_pid" 2>/dev/null; then
    echo "FAIL: QEMU exited before a login prompt" >&2
    tail -n 60 "$log" >&2
    exit 1
  fi
  sleep 5
done
echo "FAIL: no login prompt in ${timeout_s}s" >&2
tail -n 60 "$log" >&2
exit 1
