#!/usr/bin/env bash
# The negative runs for test-image.sh. Each one builds a copy of the image with ONE firmware
# hazard added, and test-image.sh must fail on that copy, and for that reason. One run plants only
# the QSPI update script, the other only a capsule file, so neither check can be deleted unseen.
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
}
negative "the QSPI update script only" 'touch /usr/sbin/kairos-jetson-qspi-update' 'the image holds kairos-jetson-qspi-update'
negative "a capsule file only" 'touch /boot/TEGRA.Cap' 'the image holds a capsule file'
