#!/usr/bin/env bash
# Boots a Thor live ISO in a QEMU aarch64 VM with AAVMF UEFI and waits for the Kairos GRUB menu
# on the serial console. Exit 0 only when the menu entry shows in the serial log.
#
# What it proves: the ISO is bootable UEFI media and holds our GRUB menu. It does not prove the
# Tegra kernel boots. QEMU is not a Thor, so the kernel stage is out of scope.
#
# Usage: boot-iso-vm.sh <iso>
# Env:   TIMEOUT      seconds to wait (default 300)
#        MENU_TEXT    text to wait for (default "Kairos (install)")
#        AAVMF_CODE   UEFI code image (default: Ubuntu qemu-efi-aarch64 path)
#        AAVMF_VARS   UEFI variable template (default: Ubuntu qemu-efi-aarch64 path)
#        LOG          serial log path (default: a file in a temp directory)
set -euo pipefail

iso="${1:?usage: boot-iso-vm.sh <iso>}"
timeout_s="${TIMEOUT:-300}"
menu_text="${MENU_TEXT:-Kairos (install)}"
code="${AAVMF_CODE:-/usr/share/AAVMF/AAVMF_CODE.fd}"
vars_tpl="${AAVMF_VARS:-/usr/share/AAVMF/AAVMF_VARS.fd}"

[ -f "$iso" ] || { echo "no such ISO: $iso" >&2; exit 2; }
[ -f "$code" ] || { echo "no UEFI code image: $code" >&2; exit 2; }
[ -f "$vars_tpl" ] || { echo "no UEFI vars template: $vars_tpl" >&2; exit 2; }
command -v qemu-system-aarch64 >/dev/null || { echo "qemu-system-aarch64 is missing" >&2; exit 2; }

work="$(mktemp -d)"
log="${LOG:-$work/serial.log}"
qpid=""
cleanup() {
  [ -n "$qpid" ] && kill "$qpid" 2>/dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT

# Both pflash images must be 64 MiB.
truncate -s 64M "$work/code.fd" "$work/vars.fd"
dd if="$code" of="$work/code.fd" conv=notrunc status=none
dd if="$vars_tpl" of="$work/vars.fd" conv=notrunc status=none
: > "$log"

accel=tcg
[ -w /dev/kvm ] && accel=kvm
qemu-system-aarch64 \
  -machine virt,gic-version=max -accel "$accel" -cpu max -smp 2 -m 4096 \
  -drive if=pflash,format=raw,readonly=on,file="$work/code.fd" \
  -drive if=pflash,format=raw,file="$work/vars.fd" \
  -drive if=none,id=cd,media=cdrom,readonly=on,file="$iso" \
  -device virtio-scsi-pci -device scsi-cd,drive=cd \
  -display none -monitor none -serial "file:$log" -no-reboot &
qpid=$!

deadline=$((SECONDS + timeout_s))
while [ "$SECONDS" -lt "$deadline" ]; do
  # GRUB writes terminal escape codes. Strip them before the text match.
  if sed 's/\x1b\[[0-9;?]*[A-Za-z]//g' "$log" | tr -d '\r' | grep -a -F -q -- "$menu_text"; then
    echo "PASS: the serial log shows the menu entry \"$menu_text\" (accel $accel)"
    exit 0
  fi
  if ! kill -0 "$qpid" 2>/dev/null; then
    echo "FAIL: QEMU exited before the menu showed" >&2
    break
  fi
  sleep 2
done

echo "FAIL: no menu entry \"$menu_text\" in ${timeout_s}s. Last serial lines:" >&2
tail -n 40 "$log" | sed 's/\x1b\[[0-9;?]*[A-Za-z]//g' >&2 || true
exit 1
