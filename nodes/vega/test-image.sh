#!/usr/bin/env bash
# Check a built vega image (Kairos Hadron for the Jetson AGX Thor) without booting it.
# Usage: test-image.sh <image>
# The image must match the board firmware (L4T r38.4, UEFI 38.4.0) and cannot change it.
# Needs docker. On an amd64 host the image runs under QEMU (binfmt); the CI runner is arm64.
# Env: K0S_VERSION (default v1.36.4+k0s.0, the k0s version of the cluster it joins), CTK_VERSION (default 1.18.1).
set -euo pipefail

image="${1:?usage: test-image.sh <image>}"
want_k0s="${K0S_VERSION:-v1.36.4+k0s.0}"
want_ctk="${CTK_VERSION:-1.18.1}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

work="$(mktemp -d "${TMPDIR:-/var/tmp}/vega-test.XXXXXX")"
work="$(cd "$work" && pwd -P)"
cid=""
cleanup() {
  [ -n "$cid" ] && docker rm -f "$cid" >/dev/null 2>&1 || true
  rm -rf "$work"
}
trap cleanup EXIT

fail=0
pass() { echo "PASS  $1"; }
miss() { echo "FAIL  $1"; fail=1; }

cid="$(docker create --platform linux/arm64 "$image" /bin/true)"

# 1. Every path in the image, for the checks that look for a name anywhere.
docker export "$cid" | tar -t > "$work/files.txt"
# Then only the files that a check reads.
docker export "$cid" | tar -x -C "$work" \
  --wildcards 'etc/nv_tegra_release' \
  'etc/nvidia-container-runtime/host-files-for-container.d/*' \
  'etc/systemd/system/multi-user.target.wants/nvidia-cdi-refresh.*' \
  'usr/share/licenses/nvidia-l4t/*' \
  'usr/lib/aarch64-linux-gnu/nvidia/*' 'usr/sbin/nvidia-smi' \
  'system/oem/60_vega_nvidia_runtime.yaml' 2>/dev/null || true

# 2. The L4T release is r38.4 (R38, revision 4.0): the same release as the board firmware 38.4.0.
rel="$work/etc/nv_tegra_release"
if [ -f "$rel" ] && head -n 1 "$rel" | grep -q '^# R38 (release), REVISION: 4\.0,'; then
  pass "etc/nv_tegra_release says R38 revision 4.0: $(head -n 1 "$rel" | cut -c1-60)"
else
  miss "etc/nv_tegra_release is missing or does not say R38 revision 4.0"
fi

# 2b. The NVIDIA firmware is in the image, in a real /usr/lib/firmware directory (not a link).
if grep -q '^usr/lib/firmware/.' "$work/files.txt"; then
  pass "usr/lib/firmware holds files: $(grep -c '^usr/lib/firmware/.' "$work/files.txt") paths"
else
  miss "usr/lib/firmware holds no files"
fi

# 3. The image cannot change the firmware: no QSPI update script, no capsule file anywhere.
if grep -q 'kairos-jetson-qspi-update' "$work/files.txt"; then
  miss "the image holds kairos-jetson-qspi-update"
else
  pass "no kairos-jetson-qspi-update in the image"
fi
if grep -qi '\.cap$' "$work/files.txt"; then
  miss "the image holds a capsule file: $(grep -i '\.cap$' "$work/files.txt" | head -n 3 | tr '\n' ' ')"
else
  pass "no *.Cap capsule file in the image"
fi

# 4. The container toolkit runs at the version the plan names.
ctk="$(docker run --rm --platform linux/arm64 --entrypoint /usr/bin/nvidia-ctk "$image" --version 2>&1 | head -n 3 || true)"
case "$ctk" in
  *"$want_ctk"*) pass "nvidia-ctk reports $want_ctk" ;;
  *) miss "nvidia-ctk did not report $want_ctk (got: ${ctk:-nothing})" ;;
esac

# 5. The CSV files that give a container the Tegra devices and libraries.
nfiles="$(find "$work/etc/nvidia-container-runtime/host-files-for-container.d" -maxdepth 1 -name '*.csv' 2>/dev/null | wc -l)"
if [ "$nfiles" -ge 2 ]; then
  pass "$nfiles CSV files are in etc/nvidia-container-runtime/host-files-for-container.d"
else
  miss "want at least 2 CSV files in etc/nvidia-container-runtime/host-files-for-container.d, found $nfiles"
fi

# 6. The CDI spec refresh is enabled at boot.
if [ -L "$work/etc/systemd/system/multi-user.target.wants/nvidia-cdi-refresh.service" ] \
   && [ -L "$work/etc/systemd/system/multi-user.target.wants/nvidia-cdi-refresh.path" ]; then
  pass "nvidia-cdi-refresh.service and .path are enabled"
else
  miss "nvidia-cdi-refresh.service or .path is not enabled"
fi

# 7. k0s is the version of the cluster it joins.
k0s_out=""
for p in /usr/local/bin/k0s /usr/bin/k0s /var/lib/k0s/bin/k0s; do
  k0s_out="$(docker run --rm --platform linux/arm64 --entrypoint "$p" "$image" version 2>/dev/null | head -n 1 || true)"
  [ -n "$k0s_out" ] && break
done
if [ "$k0s_out" = "$want_k0s" ]; then
  pass "k0s version is $k0s_out"
else
  miss "k0s version is '${k0s_out:-unknown}', want $want_k0s"
fi

# 8. No tailnet client: on the tailnet the node certificate would stay useful after the node left.
if grep -q 'tailscale' "$work/files.txt"; then
  miss "the image holds tailscale: $(grep 'tailscale' "$work/files.txt" | head -n 3 | tr '\n' ' ')"
else
  pass "no tailscale in the image"
fi

# 9. NVIDIA's licence is in the image (clause 1.1(d) of the Agreement).
if grep -q 'NVIDIA' "$work/usr/share/licenses/nvidia-l4t/Tegra_Software_License_Agreement-Tegra-Linux.txt" 2>/dev/null; then
  pass "the Tegra Software License Agreement is in the image"
else
  miss "the Tegra Software License Agreement is missing from usr/share/licenses/nvidia-l4t"
fi

# 10. The containerd handler for the nvidia runtime is the file in this directory.
if cmp -s "$work/system/oem/60_vega_nvidia_runtime.yaml" "$here/nvidia-runtime-oem.yaml"; then
  pass "the containerd nvidia handler config in the image matches nvidia-runtime-oem.yaml"
else
  miss "the containerd nvidia handler config is missing or differs from nvidia-runtime-oem.yaml"
fi

# 11. The NVIDIA binaries are the unmodified files of the L4T r38.4.0 packages (clause 1.1(d)).
# nvidia-l4t-files.sha256 lists the SHA-256 of each regular file of nvidia-l4t-core, -cuda and
# -nvml as the .deb files hold it, plus libnvidia-ptxjitcompiler from nvidia-l4t-3d-core. A file
# that is missing, or that differs, fails.
grep -v '^#' "$here/nvidia-l4t-files.sha256" > "$work/nvidia.sums"
nsums="$(wc -l < "$work/nvidia.sums")"
if [ "$nsums" -ge 30 ] && (cd "$work" && sha256sum --quiet -c nvidia.sums > "$work/nvidia.out" 2>&1); then
  pass "$nsums NVIDIA files in the image are identical to the files of the L4T r38.4.0 packages"
else
  miss "NVIDIA files in the image differ from the L4T r38.4.0 packages ($nsums listed): $(head -n 3 "$work/nvidia.out" 2>/dev/null | tr '\n' ' ')"
fi

exit "$fail"
