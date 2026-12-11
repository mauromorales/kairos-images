#!/usr/bin/env bash
# Seam gate for patch-iso-grub.sh. Builds a tiny ISO with a GRUB file like the AuroraBoot one,
# patches it, and checks the result. Needs xorriso and python3.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

mk() { # <dir> <grub text>
  mkdir -p "$1/boot/grub2"
  printf '%s\n' "$2" > "$1/boot/grub2/grub.cfg"
  xorriso -as mkisofs -o "$1.iso" "$1" >/dev/null 2>&1
}
extract() { xorriso -osirrox on -indev "$1" -extract /boot/grub2/grub.cfg "$2" >/dev/null 2>&1; }

mk "$work/good" 'if [ "${model}" = "Thor" ]; then
  set thor_options="pd_ignore_unused clk_ignore_unused"
fi'
cp "$work/good.iso" "$work/good.orig"
sha256sum "$work/good.iso" > "$work/good.iso.sha256.tmp"; mv "$work/good.iso.sha256.tmp" "$work/good.iso.sha256"
"$here/patch-iso-grub.sh" "$work/good.iso" >/dev/null
extract "$work/good.iso" "$work/out.cfg"
# Each check ends the script on failure: a failing command left of && does not stop `set -e`.
ok() { echo "PASS  $1"; }
bad() { echo "FAIL  $1" >&2; exit 1; }
grep -qF 'if true; then # vega' "$work/out.cfg" || bad "the condition is not replaced"
ok "the condition is replaced"
grep -qF 'set thor_options="pd_ignore_unused clk_ignore_unused"' "$work/out.cfg" || bad "the flags line is gone"
ok "the flags line is kept"
if grep -qF '"${model}" = "Thor"' "$work/out.cfg"; then bad "the SMBIOS match is still there"; fi
ok "the SMBIOS match is gone"
(cd "$work" && sha256sum -c good.iso.sha256 >/dev/null) || bad "the sha256 file does not match the new ISO"
ok "the sha256 file matches the new ISO"
"$here/patch-iso-grub.sh" "$work/good.iso" | grep -q 'already patched' || bad "a second run changed the ISO"
ok "a second run changes nothing"
if grep -q '#[0-9]' "$work/out.cfg"; then bad "the patched grub.cfg holds a ticket number"; fi
ok "the patched grub.cfg holds no ticket number"

mk "$work/bad" 'menuentry "x" { true }'
if "$here/patch-iso-grub.sh" "$work/bad.iso" 2>/dev/null; then
  echo "FAIL  an ISO with no Thor condition was accepted" >&2; exit 1
fi
echo "PASS  an ISO without the condition is refused"
