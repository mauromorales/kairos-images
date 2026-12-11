#!/usr/bin/env bash
# Makes the live ISO set the Thor kernel flags on every boot.
#
# Why: the AuroraBoot live GRUB sets $thor_options (pd_ignore_unused clk_ignore_unused and the
# console flags) only when SMBIOS type 4, string 5 says "Thor". On the real board (seen
# 2026-12-11) the stock condition did not set the flags and the live system hung on the Tegra
# clock lock, although `smbios --type 4 --get-string 5` returns "Thor" at the GRUB prompt. The
# cause is not known. Replacing the condition by `if true` fixed the boot. The ISO is Thor-only,
# so the flags are safe to set on every boot.
# The installed system does not use this file: it takes its flags from KAIROS_MODEL in the image.
#
# Usage: patch-iso-grub.sh <iso>   (edits in place, then rewrites <iso>.sha256 if it exists)
# Exit: 0 patched or already patched; 1 the condition is not in the ISO (upstream changed).
set -euo pipefail

iso="${1:?usage: patch-iso-grub.sh <iso>}"
cfg=/boot/grub2/grub.cfg
needle='if [ "${model}" = "Thor" ]; then'
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

xorriso -osirrox on -indev "$iso" -extract "$cfg" "$work/grub.cfg" >/dev/null 2>&1
if grep -qF 'if true; then # vega' "$work/grub.cfg"; then
  echo "already patched"
  exit 0
fi
if [ "$(grep -cF "$needle" "$work/grub.cfg")" != 1 ]; then
  echo "FAIL: the Thor condition is not in $cfg exactly once; upstream GRUB changed" >&2
  exit 1
fi
# Plain string replace (no regex), so the $ and [ in the needle stay literal.
python3 -I - "$work/grub.cfg" "$needle" <<'PY'
import sys
path, needle = sys.argv[1], sys.argv[2]
text = open(path).read()
text = text.replace(needle, 'if true; then # vega: the stock Thor condition did not set the flags on the real board', 1)
open(path, "w").write(text)
PY
xorriso -indev "$iso" -outdev "$iso.new" -map "$work/grub.cfg" "$cfg" -boot_image any replay -padding 0 >/dev/null 2>&1
mv "$iso.new" "$iso"
if [ -e "$iso.sha256" ]; then
  (cd "$(dirname "$iso")" && sha256sum "$(basename "$iso")" > "$(basename "$iso").sha256")
fi
echo "patched $cfg in $iso"
