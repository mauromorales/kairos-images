#!/usr/bin/env bash
# The negative runs for test-image.sh. Each one builds a copy of the image with ONE firmware
# hazard added, and test-image.sh must fail on that copy, and for that reason. Each run plants one
# hazard only, so no check can be deleted unseen: the QSPI update script, a capsule file, a wrong
# L4T release, a missing licence, a tailnet client, and a changed or missing NVIDIA binary.
# Usage: test-image-negative.sh <image>
set -euo pipefail
image="${1:?usage: test-image-negative.sh <image>}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tag="vega-negative:$$"
trap 'docker rmi -f "$tag" >/dev/null 2>&1 || true' EXIT
# negative <name> <command that plants the hazard> <text the failure line must hold>
negative() {
  local name="$1" plant="$2" reason="$3" out
  printf 'FROM %s\nRUN %s\n' "$image" "$plant" \
    | docker build --platform linux/arm64 -q -t "$tag" - >/dev/null
  if out="$("$here/test-image.sh" "$tag" 2>&1)"; then
    echo "FAIL  test-image.sh passed on an image that holds $name" >&2
    exit 1
  fi
  if ! grep -qF -- "$reason" <<<"$out"; then
    echo "FAIL  test-image.sh failed on an image that holds $name, but not for the expected reason ($reason)" >&2
    exit 1
  fi
  echo "PASS  test-image.sh fails on an image that holds $name"
  # Every run uses one tag. Remove the image now, or the next build leaves it dangling.
  docker rmi -f "$tag" >/dev/null
}
negative "the QSPI update script only" 'touch /usr/sbin/kairos-jetson-qspi-update' 'the image holds kairos-jetson-qspi-update'
negative "a capsule file only" 'touch /boot/TEGRA.Cap' 'the image holds a capsule file'
negative "a wrong L4T release (R37)" "printf '# R37 (release), REVISION: 1.0, GCID: 1, BOARD: generic\\n' > /etc/nv_tegra_release" 'does not say R38 revision 4.0'
negative "no NVIDIA licence" 'rm -f /usr/share/licenses/nvidia-l4t/Tegra_Software_License_Agreement-Tegra-Linux.txt' 'Tegra Software License Agreement is missing'
negative "a tailnet client" 'touch /usr/bin/tailscale' 'the image holds tailscale'
negative "a modified NVIDIA library" "printf 'x' >> /usr/lib/aarch64-linux-gnu/nvidia/libnvos.so" 'NVIDIA files in the image differ'
negative "a missing NVIDIA library" 'rm -f /usr/lib/aarch64-linux-gnu/nvidia/libnvos.so' 'NVIDIA files in the image differ'
