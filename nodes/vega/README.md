# Kairos Hadron for the NVIDIA Jetson AGX Thor (vega)

A [Kairos](https://kairos.io) Hadron image for the Jetson AGX Thor developer kit, with the k0s
flavor, so the node can join a k0s cluster as a worker.

| | |
|---|---|
| Base | `ghcr.io/kairos-io/hadron:v0.5.1`, pinned by digest in `Dockerfile` |
| Recipe | [`examples/add-packages/Dockerfile.Thor`](https://github.com/kairos-io/hadron/blob/43e069e/examples/add-packages/Dockerfile.Thor) at commit 43e069e, then `kairos-init --model nvidia-jetson-thor --provider k0s` |
| L4T | r38.4 (the board's UEFI firmware is 38.4.0) |
| k0s | `v1.36.4+k0s.0`, the version of the cluster it joins |
| Image | `quay.io/mauromorales/kairos-arm64-thor` |

**No firmware change.** The image matches the firmware that is on the board. It holds no UEFI
capsule and no QSPI update script (`kairos-jetson-qspi-update`), so an install or an upgrade cannot
flash the board. `test-image.sh` fails if either is present, and `test-image-negative.sh` proves the
check can fail.

**NVIDIA licence.** The NVIDIA userspace files are the unmodified files of the L4T r38.4 packages.
The Tegra Software License Agreement is in the image at `/usr/share/licenses/nvidia-l4t/`. Clause
1.1(d) of the Agreement allows distribution for use with an OSI-licensed kernel when the binaries
are not modified and the Agreement goes with them. `test-image.sh` checks that the licence is there,
and that each regular file of the packages `nvidia-l4t-core`, `-cuda` and `-nvml` (38.4.0-20251230160601),
and `libnvidia-ptxjitcompiler.so.580.00` (the only file taken from `nvidia-l4t-3d-core`),
in `/usr/lib/aarch64-linux-gnu/nvidia` and `/usr/sbin` has the SHA-256 listed in `nvidia-l4t-files.sha256`.
`test-image-negative.sh` proves that each of these checks can fail.

**No Tailscale.** The image has no tailnet client on purpose.

**Runtime.** `nvidia-runtime-oem.yaml` adds the containerd runtime handler `nvidia` to k0s, as the
helios image does.

**Build.** The workflow `build-kairos-arm64-thor.yaml` builds on an arm64 runner (the kernel build takes hours).
On a pull request the image gets a tag that expires after 2 days.

**Version.** Each build gets its own Kairos version, `0.1.0+g<first 12 characters of the commit>`, so
`KAIROS_RELEASE` in `/etc/kairos-release` differs between commits. Build
metadata does not change the order of versions. Without this, an upgrade to a new build of the
same version stops at the preflight of `NodeOpUpgrade` with "node is already at v0.1.0". A build
from the Dockerfile alone (no `VERSION` build argument) still says `0.1.0`: for that one, set
`force: true` on the `NodeOpUpgrade`.
