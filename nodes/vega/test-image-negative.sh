#!/usr/bin/env bash
# The negative run for test-image.sh. It builds a copy of the image with the QSPI update script
# and a capsule file added, and the check must fail on that copy. If it passes, the check is blind.
# Usage: test-image-negative.sh <image>
set -euo pipefail
image="${1:?usage: test-image-negative.sh <image>}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tag="vega-negative:$$"
trap 'docker rmi -f "$tag" >/dev/null 2>&1 || true' EXIT
printf 'FROM %s\nRUN touch /usr/sbin/kairos-jetson-qspi-update /boot/TEGRA.Cap\n' "$image" \
  | docker build --platform linux/arm64 -q -t "$tag" - >/dev/null
if "$here/test-image.sh" "$tag" >/dev/null 2>&1; then
  echo "FAIL  test-image.sh passed on an image that holds the QSPI script and a capsule" >&2
  exit 1
fi
echo "PASS  test-image.sh fails on an image that holds the QSPI script and a capsule"
