# surface-ultra-camera — MediaTek MT8991 camera ISP driver (out-of-tree modules)
#
# From ikegam/surface-ultra-camera: makes the Surface Laptop Ultra's front
# camera (OmniVision OV02C10, 1920x1080@30 via libcamera software ISP) and IR
# camera (ST VD55G1, 592x600@30) work as libcamera cameras through PipeWire.
# Tested on kernel 7.3, libcamera 0.7.2, PipeWire 1.6 (arm64).
#
# FIRMWARE: requires nvCCU.img for the CCU (camera control unit) — extract
# from the machine's Windows partition with
# vendor/surface-ultra/surface-ultra-camera/firmware/extract-from-windows.sh
# and place at /lib/firmware/nvidia/n1x/nvCCU.img (wired below via
# hardware.firmware when `withFirmware` is given the file).
#
# Runtime: PipeWire needs LIBCAMERA_SOFTISP_MODE=cpu (the GPU software ISP
# does not work on NVIDIA's EGL); wired in the NixOS module.
# Commit-pinned: e95a23202f3a1c260f4e61476d0b0d464ebfba56 (2026-11-10).
{
  lib,
  pkgs,
  stdenv,
  sources,
  kernel ? pkgs.linuxPackages_latest.kernel,
  kernelModuleMakeFlags ? [ ],
  # optional store path to nvCCU.img (accepted name: cameraFirmware/withFirmware)
  withFirmware ? null,
  cameraFirmware ? withFirmware,
}:

stdenv.mkDerivation {
  pname = "surface-ultra-camera";
  version = "unstable-2026-12-13";

  src = sources.surface-ultra-camera;

  patches = [
    ./0001-ccu-probe.patch
    ./0002-buffer-compaction.patch
    ./0003-clock-release.patch
    ./0004-surface-dmi.patch
    ./0005-front-retry.patch
    ./0006-ccu-power-sysfs.patch
  ];

  nativeBuildInputs = kernel.moduleBuildDependencies;

  # The upstream Makefile is a DKMS shim (KDIR ?= /lib/modules/$(uname -r)/build,
  # `all` target = kbuild modules). Drive kbuild explicitly like the other SLU
  # modules: M=<src kernel dir>, ARCH matching the target.
  buildPhase = ''
    runHook preBuild
    make -C ${kernel.dev}/lib/modules/${kernel.modDirVersion}/build M=$(pwd)/kernel \
      ARCH=${if kernel.stdenv.hostPlatform.isAarch64 then "arm64" else "x86_64"} \
      modules
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    make -C ${kernel.dev}/lib/modules/${kernel.modDirVersion}/build M=$(pwd)/kernel \
      ARCH=${if kernel.stdenv.hostPlatform.isAarch64 then "arm64" else "x86_64"} \
      INSTALL_MOD_PATH=$out modules_install
    runHook postInstall
  '';

  postInstall =
    lib.optionalString (cameraFirmware != null) ''
      mkdir -p $out/lib/firmware/nvidia/n1x
      cp ${cameraFirmware} $out/lib/firmware/nvidia/n1x/nvCCU.img
    ''
    + ''
      # libcamera pipeline config + IPA tuning file (from the repo's libcamera/
      # dir) — the NixOS module also symlinks these via environment.etc when
      # not installed here; keeping them in the package closure makes the
      # package self-contained.
      mkdir -p $out/share/libcamera
      cp -r $src/libcamera/* $out/share/libcamera/ 2>/dev/null || true
      chmod -R u+w $out/share/libcamera
      # Auto-estimate black level and provide balanced indoor (3000K) and
      # daylight (6500K) CCMs so shadows don't turn purple/magenta.
      cat > $out/share/libcamera/ipa/simple/ov02c10.yaml <<'EOF'
# SPDX-License-Identifier: CC0-1.0
%YAML 1.1
---
version: 1
algorithms:
  - BlackLevel:
  - Awb:
  - Ccm:
      ccms:
        - ct: 3000
          ccm: [ 1.35, -0.25, -0.10,
                -0.12,  1.22, -0.10,
                -0.15, -0.30,  1.45 ]
        - ct: 6500
          ccm: [ 1.4206, -0.3522, -0.0684,
                -0.1650,  1.2279, -0.0629,
                -0.1794, -0.3522,  1.5316 ]
  - Adjust:
  - Agc:
EOF
    '';

  meta = with lib; {
    description = "Kernel modules for the Surface Laptop Ultra (N1X) front (OV02C10) and IR (VD55G1) cameras via the MT8991 ISP";
    longDescription = ''
      Reverse-engineered driver; programs camera hardware registers directly.
      libcamera cameras "Surface Front Camera" / "Surface IR Camera" through
      PipeWire. Not both cameras at once. Not affiliated with Microsoft,
      NVIDIA or MediaTek — use at your own risk.
    '';
    license = licenses.gpl2Only;
    platforms = [ "aarch64-linux" ];
  };
}
