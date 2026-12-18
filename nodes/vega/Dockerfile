# syntax=docker/dockerfile:1
# Kairos Hadron for the NVIDIA Jetson AGX Thor (vega). Adapted from kairos-io/hadron
# examples/add-packages/Dockerfile.Thor (commit 43e069e). Changes from the upstream example:
# the Hadron base and toolchain are pinned at v0.5.1 by digest (helios runs v0.5.1), the NVIDIA
# licence is put back into the image, the stage after it runs kairos-init with the Thor model
# and the k0s provider, and the containerd "nvidia" runtime handler for k0s is added.
#
# The image matches the board firmware, L4T r38.4 (UEFI 38.4.0). It carries no capsule and no
# QSPI update script, so an install or an upgrade cannot change the firmware.
#
# Original upstream header:
# Builds NVIDIA Tegra kernel + OOT modules using NVIDIA's official source bundle
# (Linux_for_Tegra public_sources) per Jetson Linux Developer Guide.
ARG JOBS=10
ARG BASE_IMAGE=ghcr.io/kairos-io/hadron
ARG TOOLCHAIN_IMAGE=ghcr.io/kairos-io/hadron-toolchain
# The base and the toolchain are the same release, each pinned by digest.
ARG BASE_TAG=v0.5.1@sha256:5568db99025fcca3e84ef1b16300a28299d0483e9a96ebd04bc7163fcee998de
ARG TOOLCHAIN_TAG=v0.5.1@sha256:b0deafe71a30dcf864634a9b2f583a666ca45c7a508afe86fa6f116150ac6fbb

# ── 1. Download L4T public_sources, extract 4 inner tarballs into one tree ───
FROM alpine AS nvidia-sources
RUN apk add --no-cache curl tar bzip2 patch
WORKDIR /src
RUN curl -fL \
    https://developer.download.nvidia.com/embedded/L4T/r38_Release_v4.0/source/public_sources.tbz2 \
    -o /tmp/public_sources.tbz2 \
    && echo "6c8504c5e2d90b394ec223511ff892c4854ae615a955c166d3057a8d9abe54b6  /tmp/public_sources.tbz2" | sha256sum -c -
RUN tar -xjf /tmp/public_sources.tbz2 --strip-components=2 \
      Linux_for_Tegra/source/kernel_src.tbz2 \
      Linux_for_Tegra/source/kernel_oot_modules_src.tbz2 \
      Linux_for_Tegra/source/nvidia_kernel_display_driver_source.tbz2 \
      Linux_for_Tegra/source/nvidia_unified_gpu_display_driver_source.tbz2 \
    && rm /tmp/public_sources.tbz2
# Each inner tarball unpacks into /src: kernel_src → kernel/, OOT modules →
# Makefile + nvidia-oot/ hwpm/ nvgpu/ hardware/ kernel-devicetree/,
# display drivers → nvdisplay/ + unifiedgpudisp/.
RUN for t in *.tbz2; do echo "extracting $t"; tar -xjf "$t"; done && rm *.tbz2

# Patch time! The patches are pinned to one OE4T/meta-tegra commit and checked by sha256.
# out of the box sources do not compile LMAO. So good luck. Thanks to the OE4T team for their work, becuase otherwise wow.
# patch makefile
ADD --checksum=sha256:25f419ea92a095b85b79e9b54a067a97ee3c8cf2a35e412452a06b3cc9732eda https://raw.githubusercontent.com/OE4T/meta-tegra/299d508a0f92799ac85d5e440a50686c9a4ba253/recipes-kernel/nvidia-kernel-oot/nvidia-kernel-oot/0001-Makefile-update-for-OE-builds.patch .
RUN for p in *.patch; do echo "applying $p"; patch -p1 < "$p"; done && rm *.patch
# Now patch nvidia-oot
WORKDIR /src/nvidia-oot
ADD --checksum=sha256:ab3f26173b3f53343bd299aec476693b9ee658987f7219cdd2bb915f2784d3b3 https://raw.githubusercontent.com/OE4T/meta-tegra/299d508a0f92799ac85d5e440a50686c9a4ba253/recipes-kernel/nvidia-kernel-oot/nvidia-kernel-oot/0002-Fix-build-warning-on-rtl8852ce-driver.patch .
ADD --checksum=sha256:0f80586a90003adfd1885680382e9426c9659a0637e21a47aa71f9d670c40208 https://raw.githubusercontent.com/OE4T/meta-tegra/299d508a0f92799ac85d5e440a50686c9a4ba253/recipes-kernel/nvidia-kernel-oot/nvidia-kernel-oot/0003-conftest-work-around-stringify-issue-with-__assign_s.patch .
ADD --checksum=sha256:d2a4875f9a3e282de1a8a4f4fa7394554073f3301ef3289b299858e9a4d9e0f3 https://raw.githubusercontent.com/OE4T/meta-tegra/299d508a0f92799ac85d5e440a50686c9a4ba253/recipes-kernel/nvidia-kernel-oot/nvidia-kernel-oot/0004-tegra_virt_storage-fix-build-error-for-Linux-v6.18.patch .
ADD --checksum=sha256:5f47d4ce5e737e292576811d4e40887250e88e24f5be586a5a0193ee9daf24f2 https://raw.githubusercontent.com/OE4T/meta-tegra/299d508a0f92799ac85d5e440a50686c9a4ba253/recipes-kernel/nvidia-kernel-oot/nvidia-kernel-oot/0005-ASoC-tegra-virt-alt-fix-build-error-with-Linux-v6.18.patch .
ADD --checksum=sha256:45442e0caab592c1dfcd066c28bacb4863feb3c1807449453d2e4b97af2def0e https://raw.githubusercontent.com/OE4T/meta-tegra/299d508a0f92799ac85d5e440a50686c9a4ba253/recipes-kernel/nvidia-kernel-oot/nvidia-kernel-oot/0006-ASoC-Fix-compression-build-failures-with-Linux-v6.18.patch .
ADD --checksum=sha256:16f77e6da85eaab90abeb2e99de58661953ecabf2b983350013c23c496b4499f https://raw.githubusercontent.com/OE4T/meta-tegra/299d508a0f92799ac85d5e440a50686c9a4ba253/recipes-kernel/nvidia-kernel-oot/nvidia-kernel-oot/0007-bluetooth-fix-build-issues-with-Linux-v6.18.patch .
RUN for p in *.patch; do echo "applying $p"; patch -p1 < "$p"; done && rm *.patch
# Then patch unifiedgpudisp
WORKDIR /src/unifiedgpudisp
ADD --checksum=sha256:0b89f760cfd0b0ac7cf865b4928c8c1705a15df2fdb030830a3fe1af36a19e9f https://raw.githubusercontent.com/OE4T/meta-tegra/299d508a0f92799ac85d5e440a50686c9a4ba253/recipes-kernel/nvidia-kernel-oot/nvidia-kernel-oot/0008-Fix-unifiedgpudisp-modules-builds.patch .
ADD --checksum=sha256:56ce0edb8473d363944e463b280b69b0ff10761362c9d46ba6804c2d6981d4de https://raw.githubusercontent.com/OE4T/meta-tegra/299d508a0f92799ac85d5e440a50686c9a4ba253/recipes-kernel/nvidia-kernel-oot/nvidia-kernel-oot/0009-Fix-unifiedgpudisp-conftest-gcc-14-compatibility-iss.patch .
ADD --checksum=sha256:7540e7ebd0eff17d85bdd2243d31ae263301e319a83bda12c65a0746f88c901b https://raw.githubusercontent.com/OE4T/meta-tegra/299d508a0f92799ac85d5e440a50686c9a4ba253/recipes-kernel/nvidia-kernel-oot/nvidia-kernel-oot/0010-Fix-pfn_t-references-for-Linux-6.17-compatibility.patch .
ADD --checksum=sha256:f902e9efd62b6d0a45a532530ce0c08e7effca35c93170186742aba1bc1f43e0 https://raw.githubusercontent.com/OE4T/meta-tegra/299d508a0f92799ac85d5e440a50686c9a4ba253/recipes-kernel/nvidia-kernel-oot/nvidia-kernel-oot/0011-Fix-drm-fb-builds-for-Linux-6.17.patch .
RUN for p in *.patch; do echo "applying $p"; patch -p1 < "$p"; done && rm *.patch
WORKDIR /src

# ── 2. Build kernel + OOT modules ────────────────────────────────────────────
FROM ${TOOLCHAIN_IMAGE}:${TOOLCHAIN_TAG} AS kernel-build
ARG JOBS
# CROSS_COMPILE-prefixed binutils symlinks (until Hadron toolchain ships them)
RUN for t in ld as ar nm objcopy objdump ranlib readelf strip; do \
      [ -e /usr/bin/$t ] && ln -sf $t /usr/bin/aarch64-hadron-linux-musl-$t; \
    done

COPY --from=nvidia-sources /src /src
WORKDIR /src

# Append extra Kconfig symbols to the Tegra arm64 defconfig before NVIDIA's
# top-level Makefile runs `make defconfig`. Last setting wins, so explicit
# `# CONFIG_FOO is not set` lines in the stock defconfig get overridden, and
# `make olddefconfig` (run by NVIDIA's Makefile) resolves any new symbols.
#
# - SCSI_ISCSI_ATTRS / ISCSI_TCP: register NETLINK_ISCSI socket family so
#   iscsiuio + iscsid can talk to the kernel (fixes
#   "NIC_NL can not create NETLINK_ISCSI socket [Protocol not supported]").
# - LIBNVDIMM / BLK_DEV_PMEM / DAX / DEV_DAX_PMEM / ACPI_NFIT: NVDIMM stack
#   (libnvdimm, nd_pmem, dax_pmem, nfit modules).
RUN DEFCONFIG=$(ls /src/kernel/kernel-noble/arch/arm64/configs/ \
        | grep -E '^(tegra_)?defconfig$' | head -1) \
    && echo "Patching arch/arm64/configs/${DEFCONFIG}" \
    && cat >> /src/kernel/kernel-noble/arch/arm64/configs/${DEFCONFIG} <<'EOF'

# --- Hadron additions ---
CONFIG_SCSI_ISCSI_ATTRS=m
CONFIG_ISCSI_TCP=m
CONFIG_ISCSI_BOOT_SYSFS=m
CONFIG_LIBNVDIMM=m
CONFIG_BLK_DEV_PMEM=m
CONFIG_NVDIMM_PFN=y
CONFIG_NVDIMM_DAX=y
CONFIG_DAX=y
CONFIG_DEV_DAX=m
CONFIG_DEV_DAX_PMEM=m
CONFIG_ACPI_NFIT=m
EOF

# Step 1 — kernel
RUN NPROC=${JOBS} make -C kernel

RUN mkdir -p /output

ENV KERNEL_HEADERS=/src/kernel/kernel-noble
ENV KERNEL_PATH=/src/kernel/kernel-noble
ENV KERNEL_SRC=/src/kernel/kernel-noble
ENV KBUILD_OUTPUT=/src/kernel/kernel-noble
ENV kernel_name=noble
# Toolchain image sets ARCH=x86-64. Override: we're cross-compiling to arm64.
# nvidia-display-install sub-make doesn't pass ARCH explicitly, relies on env.
ENV ARCH=arm64
ENV CC="aarch64-hadron-linux-musl-gcc -std=gnu17 -Wno-error=header-guard"
ENV CXX="aarch64-hadron-linux-musl-gcc -x c++"
# Toolchain image ENV carries LDFLAGS="-Wl,--gc-sections -Wl,--as-needed -flto=auto"
# and CFLAGS with LTO. unifiedgpudisp's Makefile invokes `ld` directly (not through
# gcc driver), so the `-Wl,` prefix trips "ld: unrecognized option '-Wl,--gc-sections'".
# Also clear AR/NM/RANLIB (gcc-ar wrappers mess with kbuild tool detection).
ENV CFLAGS=""
ENV LDFLAGS=""
ENV AR=""
ENV NM=""
ENV RANLIB=""
RUN NPROC=${JOBS} make modules
# Install kernel (Image → /output/boot/Image) + in-tree modules via NVIDIA Makefile
RUN mkdir -p /output/boot
RUN INSTALL_MOD_PATH=/output make -C kernel install
# Capture release string up front so we can pass MODLIB correctly to OOT install.
# OE4T patch 0001 passes MODLIB=$(MODLIB) (default /lib/modules) to the OOT
# modules_install sub-makes, which OVERRIDES INSTALL_MOD_PATH. Without setting
# MODLIB to the right per-kver path, OOT modules land in /lib/modules/updates/
# inside the image instead of /output/lib/modules/<kver>/updates/.
# `-s` silences make's "Entering directory" noise.
# NVIDIA's kernel/Makefile hardcodes LOCALVERSION=-tegra → kernel release is
# 6.8.12-tegra. Query must match that or OOT install lands in a different dir
# than kernel-tree install.
RUN make -s -C kernel/kernel-noble LOCALVERSION=-tegra kernelrelease > /output/kernel-release
RUN make -s -C kernel/kernel-noble LOCALVERSION=-tegra kernelversion > /output/kernel-version
# Install OOT modules (hwpm + nvidia-oot + unifiedgpudisp) to /output/lib/modules/<kver>/
RUN kver=$(cat /output/kernel-release) && MODLIB=/output/lib/modules/${kver} INSTALL_MOD_PATH=/output make modules_install
# Rename Image → vmlinuz-${kver} and create /output/boot/vmlinuz symlink
RUN kver=$(cat /output/kernel-release) && mv /output/boot/Image /output/boot/vmlinuz-${kver}
# DEBUG: ship kernel .config for inspection
RUN cp /src/kernel/kernel-noble/.config /output/kernel-config

# ── 3. Extract NVIDIA userspace libs + firmware from L4T apt repo ────────────
FROM ubuntu:24.04 AS extract
ARG L4T_RELEASE=r38.4
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && \
    apt-get install -y --no-install-recommends gnupg ca-certificates curl && \
    curl -fsSL https://repo.download.nvidia.com/jetson/jetson-ota-public.asc \
      | gpg --dearmor -o /usr/share/keyrings/nvidia-jetson.gpg && \
    echo "deb [signed-by=/usr/share/keyrings/nvidia-jetson.gpg] https://repo.download.nvidia.com/jetson/common ${L4T_RELEASE} main" \
      > /etc/apt/sources.list.d/nvidia-l4t.list && \
    echo "deb [signed-by=/usr/share/keyrings/nvidia-jetson.gpg] https://repo.download.nvidia.com/jetson/som ${L4T_RELEASE} main" \
      >> /etc/apt/sources.list.d/nvidia-l4t.list && \
    apt-get update

WORKDIR /tmp/debs
# nvidia-l4t-init ships: CSVs for nvidia-container-runtime (drivers.csv + devices.csv),
# /etc/udev/rules.d/99-tegra-devices.rules (mknod + GROUP=video on nvmap/nvhost — fixes
# non-root /dev/nvmap access), systemd jetson.preset (disables services Jetson doesn't need),
# sysctl tegra-settings, power fix scripts, hugetlbfs init, memory warning service.
#
# Container runtime stack from upstream Jetson Linux instead of building from source:
# - nvidia-container-toolkit-base: nvidia-ctk + nvidia-container-runtime + nvidia-cdi-hook
#   + /etc/systemd/system/nvidia-cdi-refresh.{service,path} (auto-generates
#   /var/run/cdi/nvidia.yaml when nvidia.ko + nvidia-smi appear, refreshes on driver
#   upgrade — this is the supported Jetson Linux mechanism for boot-time CDI registration)
# - nvidia-container-toolkit: nvidia-container-runtime-hook (legacy OCI hook)
# - libnvidia-container-tools: nvidia-container-cli
# - libnvidia-container1: libnvidia-container.so + libnvidia-container-go.so
RUN apt-get download \
      nvidia-l4t-nvml nvidia-l4t-core nvidia-l4t-cuda nvidia-l4t-firmware-openrm nvidia-l4t-init \
      nvidia-container-toolkit-base nvidia-container-toolkit \
      libnvidia-container-tools libnvidia-container1
RUN mkdir -p /output && for deb in *.deb; do dpkg-deb -x "$deb" /output; done
# The CUDA PTX compiler library ships in nvidia-l4t-3d-core, which is otherwise
# graphics files. Without it, some CUDA kernels (Conv3d, LSTM, FFT) fail. Take only that file.
# It goes in here, before the .so.1 links and ldconfig.
RUN apt-get download nvidia-l4t-3d-core=38.4.0-20251230160601 && \
    dpkg-deb --fsys-tarfile nvidia-l4t-3d-core_*.deb \
      | tar -x -C /output ./usr/lib/aarch64-linux-gnu/nvidia/libnvidia-ptxjitcompiler.so.580.00 && \
    rm nvidia-l4t-3d-core_*.deb
# NVIDIA's licence goes with the binaries (clause 1.1(d) of the Tegra Software License
# Agreement). The next line removes /usr/share, so the licence is saved first.
RUN mkdir -p /licence && \
    cp /output/usr/share/doc/nvidia-l4t-core/Tegra_Software_License_Agreement-Tegra-Linux.txt.gz /licence/ && \
    cp /output/usr/share/doc/nvidia-l4t-core/copyright /licence/copyright && \
    gzip -dc /licence/Tegra_Software_License_Agreement-Tegra-Linux.txt.gz > /licence/Tegra_Software_License_Agreement-Tegra-Linux.txt && \
    rm /licence/Tegra_Software_License_Agreement-Tegra-Linux.txt.gz && \
    test -s /licence/Tegra_Software_License_Agreement-Tegra-Linux.txt
RUN rm -rf /output/usr/share

RUN cd /output/usr/lib/aarch64-linux-gnu/nvidia && \
    for real in lib*.so.*.*; do \
      base=$(echo "$real" | sed -E 's/\.so\..*/.so.1/'); \
      ln -sf "$real" "$base"; \
    done

RUN GLIBC=/lib/aarch64-linux-gnu && \
    cp -L $GLIBC/ld-linux-aarch64.so* /output/usr/lib/ && \
    cp -L $GLIBC/libc.so.6 /output/usr/lib/aarch64-linux-gnu && \
    cp -L $GLIBC/libpthread.so.0 /output/usr/lib/aarch64-linux-gnu && \
    cp -L $GLIBC/libm.so.6 /output/usr/lib/aarch64-linux-gnu && \
    cp -L $GLIBC/libdl.so.2 /output/usr/lib/aarch64-linux-gnu && \
    cp -L $GLIBC/librt.so.1 /output/usr/lib/aarch64-linux-gnu && \
    cp -L $GLIBC/libresolv.so.2 /output/usr/lib/aarch64-linux-gnu && \
    cp -L $GLIBC/libstdc++.so.6 /output/usr/lib/aarch64-linux-gnu && \
    cp -L $GLIBC/libgcc_s.so.1 /output/usr/lib/aarch64-linux-gnu && \
    cp -L $GLIBC/libnsl.so.1 /output/usr/lib/aarch64-linux-gnu && \
    cp -L $GLIBC/libcrypt.so.1 /output/usr/lib/aarch64-linux-gnu
RUN echo "/usr/lib/aarch64-linux-gnu" > /output/etc/ld.so.conf
RUN echo "/usr/lib/aarch64-linux-gnu/nvidia" >> /output/etc/ld.so.conf
RUN ldconfig -r /output -f /etc/ld.so.conf
# Ship real glibc ldconfig so nvidia-container-toolkit hook can run it to rebuild
# /etc/ld.so.cache in CUDA containers. Hadron's /bin/ldconfig is a coreutils
# multicall that errors ("unknown program 'ldconfig'"). Ubuntu's /usr/sbin/ldconfig
# is a shell WRAPPER that execs /sbin/ldconfig.real (dpkg-divert pattern). Ship
# the real ELF binary, not the wrapper.
RUN cp /usr/sbin/ldconfig.real /output/usr/sbin/ldconfig

# ── 6. Final Hadron extension image ──────────────────────────────────────────
FROM ${BASE_IMAGE}:${BASE_TAG} AS hadron-extension
# NVIDIA Tegra kernel (replaces vanilla Hadron kernel)
RUN rm -Rf /boot/* && rm -rf /lib/modules/* && rm -rf /usr/share/kernel-misc/*
# kernel image + modules (both kernel-tree and OOT) + dtbs from kernel-build stage
COPY --from=kernel-build /output/boot/ /boot/
COPY --from=kernel-build /output/lib/modules /lib/modules/
COPY --from=kernel-build /output/kernel-release /usr/share/kernel-misc/kernel-release
COPY --from=kernel-build /output/kernel-version /usr/share/kernel-misc/kernel-version
# NVIDIA userspace libs, firmware, glibc runtime, container toolkit
COPY --from=extract /output/usr/lib /usr/lib
COPY --from=extract /output/usr/bin /usr/bin
COPY --from=extract /output/usr/sbin /usr/sbin
COPY --from=extract /output/etc/ /etc/
# In the Hadron base, /usr/lib/firmware is a link to /usr/local/lib/firmware (a path that is not
# in the image), and /lib is a link to usr/lib. A COPY of lib/firmware onto that link fails with
# "cannot copy to non-directory". The NVIDIA firmware has to be in the image, so the link becomes
# a real directory first. The NVIDIA files go in as they are.
RUN rm /usr/lib/firmware && mkdir /usr/lib/firmware
COPY --from=extract /output/lib /lib
COPY --from=extract /licence/ /usr/share/licenses/nvidia-l4t/

# Enable nvidia-cdi-refresh.{service,path} so /var/run/cdi/nvidia.yaml is generated
# at boot when nvidia.ko + nvidia-smi are present, and refreshed on driver upgrade.
RUN mkdir -p /etc/systemd/system/multi-user.target.wants && \
    ln -sf /etc/systemd/system/nvidia-cdi-refresh.service \
      /etc/systemd/system/multi-user.target.wants/nvidia-cdi-refresh.service && \
    ln -sf /etc/systemd/system/nvidia-cdi-refresh.path \
      /etc/systemd/system/multi-user.target.wants/nvidia-cdi-refresh.path

RUN printf 'options nvidia NVreg_TegraGpuPgMask=-1\noptions nvidia-drm modeset=1\nsoftdep nvidia pre: governor_pod_scaling tegra-bpmp-thermal\nsoftdep nvidia post: nvidia-uvm\n' \
    > /etc/modprobe.d/nvidia-unifiedgpudisp.conf
RUN echo "options nv-gpu-static-pg gpu_pg_mask_param=4294967295" > /etc/modprobe.d/nv-gpu-static-pg.conf
RUN echo "blacklist nouveau" > /etc/modprobe.d/blacklist-nouveau.conf
RUN printf 'blacklist tegradisp_nvkms\nblacklist tegradisp_rm\nblacklist nvmap\n' > /etc/modprobe.d/denylist-oot-modules.conf
# Remove nv-graphics.service (For weston and such, not needed in our case)
RUN systemctl disable nv-graphics.service && rm /etc/systemd/system/nv-graphics.service

# ── 7. Kairos ────────────────────────────────────────────────────────────────
# The Kairos docs' Thor flow: kairos-init with --model nvidia-jetson-thor. The provider is k0s at
# the version of the cluster it joins. No L4T_VERSION: kairos-init v0.16.2 pins L4T r38.4 for this model. Do not move to v0.16.3 or newer:
# they pin L4T 39.2, add the QSPI firmware update script, and copy display configs (from
# /opt/nvidia/nv-disp-module-configs) that the r38.4 packages do not ship, so the build fails.
FROM hadron-extension AS kairos
# The workflow passes a new VERSION for each build (0.1.0+g<commit>). The Kairos upgrade skips an
# image that has the version the node already has.
ARG VERSION=0.1.0
ARG K0S_VERSION=v1.36.4+k0s.0
RUN --mount=type=bind,from=quay.io/kairos/kairos-init@sha256:0777266d25e31b653deaaaa084d4e27d98f7a55e82e42f0648e2ba9c756b8664,src=/kairos-init,dst=/kairos-init \
    /kairos-init --version "${VERSION}" --model nvidia-jetson-thor \
      --provider k0s --provider-k0s-version "${K0S_VERSION}"
# k0s reads every *.toml in /etc/k0s/containerd.d: the "nvidia" runtime handler. Same file as
# helios; the image test checks the copy.
COPY nvidia-runtime-oem.yaml /system/oem/60_vega_nvidia_runtime.yaml
