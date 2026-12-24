# riscv64 image release pipeline

One tag builds, tests and drafts a release for both riscv64 images:

| Image | Node | Board | Registry tag |
|---|---|---|---|
| generic | [`nodes/kairos-riscv64`](../nodes/kairos-riscv64) | QEMU `virt`, any UEFI riscv64 | `ubuntu-24.04-standard-riscv64-generic-<version>-k3sv<k3s>[-img]` |
| VisionFive 2 | [`nodes/kairos-riscv64-vf2`](../nodes/kairos-riscv64-vf2) | StarFive VisionFive 2 | `ubuntu-24.04-standard-riscv64-visionfive2-<version>-<k3s\|k0s>v<k8s>` |

All tags are in `quay.io/mauromorales/kairos-riscv64`.

## Where it lives, and why

It lives here, in `mauromorales/kairos-images`, run by GitHub Actions.

- The workflows, the Dockerfiles and the Quay credentials are already here.
  A move costs nothing now and can still happen later.
- `kairos-io/kairos-factory-action` rejects every architecture except amd64 and arm64, and
  upstream has no riscv64 release pipeline
  ([kairos-io/kairos#6232](https://github.com/kairos-io/kairos/issues/6232)). Nothing
  upstream can host this today.
- A move to a community organization and registry is a separate decision. It changes the
  `quay.io/...` names and the release location in this document and nothing else.

## Inputs

| Input | Where it is pinned |
|---|---|
| Kairos version (`kairos-init`, `provider-kairos`) | `ARG KAIROS_VERSION` in each Dockerfile |
| Base OS | `ubuntu:24.04` (a tag, not a digest) |
| k3s riscv64 binary | `ARG K3S_RISCV64_RELEASE` (CARV-ICS-FORTH fork release) |
| k0s riscv64 binary (VF2) | `ARG K0S_RISCV64_*`, sha256 checked in the Dockerfile |
| Kernel (VF2) | `ARG KERNEL_TAG` plus the patch series in `kernel/` |
| AuroraBoot | `mauro-agent/AuroraBoot@fix/riscv64-raw-efi-no-shim`, built from source |
| Kubernetes version in the file name | `KUBERNETES_VERSION` (generic workflow) and the `version` matrix (VF2). Bump with the binary. |

Not pinned yet: the Ubuntu base digest, and the AuroraBoot branch (a moving ref). Both
are known gaps. Pin them when AuroraBoot has a release with the riscv64 fix.

## Triggers

| Event | Build | QEMU boot test | Publish | Draft release |
|---|---|---|---|---|
| Pull request touching a node | yes | generic only | no | no |
| Push to `main` touching a node | yes | generic only | base and VF2 images only | no |
| Push of tag `riscv64-v<version>` | yes | generic | yes | yes, one per image |
| Manual run with `release_version` | yes | generic | yes | yes, one per image |

The tag is only a trigger. A release is never named like the tag, so publishing a draft
(which creates `kairos-riscv64-v<version>`) cannot start another run.

## Release a version

1. Pick `<version>` (semver, for example `0.3.0`). Tags are never moved or reused. A failed
   release gets a new version, or a `-rcN` suffix while you iterate.
2. Check that the pins above are the ones you want.
3. `git tag riscv64-v<version> && git push origin riscv64-v<version>`.
4. Both workflows run. The generic one fails before it publishes anything if the QEMU test
   fails. The VF2 one does not depend on the QEMU test: the generic image does not prove
   the board image boots (see "Test").
5. Run the board test below on the VF2 image.
6. Read the draft releases, then publish them by hand. A draft is never public.

## Build

Two workflows stay separate. They share nothing but the tag, the AuroraBoot build and the
Quay repository, and merging them would make a VF2 kernel failure block the generic image
(the kernel stage is long).

- Generic: base image, `kairos-init`, then AuroraBoot builds an ISO and a raw disk.
- VF2: one Dockerfile, two targets (`k3s`, `k0s`), the patched kernel cross-compiled on the
  runner, an ISO built from each image.

## Test

| Test | Image | Where | When |
|---|---|---|---|
| Boot in QEMU, reach the login prompt (the recovery system) | generic raw | CI, `nodes/kairos-riscv64/test/qemu-boot.sh` | every run that builds the generic image, before any publish |
| Boot on the board, install, `Ready` node, A/B upgrade | VF2 | by hand on the VisionFive 2 `hermes` | once per release, before the draft is published |

The QEMU test boots the raw image on the `virt` machine with EDK2, with a TCG CPU, and
waits up to 40 minutes for a login prompt. A raw image first boots into the recovery
system (`cos-recovery login:`), and that prompt is the pass condition. It checks the
firmware handoff, bootloader, kernel, initramfs and systemd. It does not check the reset
into the active system, and it does not check k3s.

The VF2 image cannot run on `virt`: it needs the JH7110 device tree and the patched kernel.
The board test is the table in
[`nodes/kairos-riscv64-vf2/README.md`](../nodes/kairos-riscv64-vf2/README.md) ("What was run
on the board"). It is manual because the board is on a desk, not on a runner. A
self-hosted runner on the board's host would automate it. That is not built, and the
release notes of each VF2 draft must say whether the test ran.

## Publish and release

- **Registry**: `quay.io/mauromorales/kairos-riscv64`. One repository, descriptive tags
  (table at the top). The base and VF2 images are pushed on every non-PR run. The raw image
  is pushed only for a release.
- **Tag scheme**: trigger `riscv64-v<version>`. Release names `kairos-riscv64-v<version>`
  (generic) and `kairos-riscv64-vf2-<k3s|k0s>-v<version>` (VF2). The OCI tag carries the
  version, so images are never overwritten.
- **Notes**: written by the workflow. They name the component versions read from the
  Dockerfiles, the image reference and the ISO sha256. The generic notes also carry the
  raw image extraction steps.
- **Prerelease**: VF2 drafts are always prereleases. Generic drafts are prereleases when the
  version contains `alpha`, `beta` or `rc`.
- **Signing**: not done, and not decided here. Whether to sign with cosign is one of the
  maintainer questions on the move to a community home. Until that is decided, the only
  integrity check is the sha256 in the release notes.

## Rehearsal

A tag such as `riscv64-v0.0.0-rc1` runs the full path and leaves two drafts and some
Quay tags. Delete the drafts afterwards. The Quay tags are harmless and carry a
version no real release uses.
