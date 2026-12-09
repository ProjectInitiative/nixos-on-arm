# n1x-sapd-lps0 — Modern Standby notifications for \_SB.SAPD (out-of-tree)
#
# From ikegam/surface-ultra-misc (sapd-lps0/), commit-pinned 2026-12-04.
#
# The firmware has two LPS0 devices (_CID PNP0D80) with the Microsoft
# _DSM 11e00d56-...: \_SB.PEPD (NVDA6210, NVIDIA's — the kernel's power_wrap
# already calls it) and \_SB.SAPD (MSHW0299, Surface-specific — nothing calls
# it on Linux). SAPD's _DSM drives GIO0 pin 136: function 7 (Modern Standby
# entry) sets it low; on Windows it is low for the whole sleep, on Linux it
# stays high. This module replays the Windows sequence (3,7,5 down /
# 6,9,8,4 up) in the device noirq phases. Failures never block suspend.
{
  lib,
  pkgs,
  stdenv,
  sources,
  kernel ? pkgs.linuxPackages_latest.kernel,
  kernelModuleMakeFlags ? [ ],
}:

stdenv.mkDerivation {
  pname = "n1x-sapd-lps0";
  version = "unstable-2026-12-04";

  src = sources.surface-ultra-misc + "/sapd-lps0";

  nativeBuildInputs = kernel.moduleBuildDependencies;

  # Upstream Makefile is a DKMS shim; drive kbuild explicitly.
  buildPhase = ''
    runHook preBuild
    make -C ${kernel.dev}/lib/modules/${kernel.modDirVersion}/build M=$(pwd) \
      ARCH=${if kernel.stdenv.hostPlatform.isAarch64 then "arm64" else "x86_64"} \
      modules
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    make -C ${kernel.dev}/lib/modules/${kernel.modDirVersion}/build M=$(pwd) \
      ARCH=${if kernel.stdenv.hostPlatform.isAarch64 then "arm64" else "x86_64"} \
      INSTALL_MOD_PATH=$out modules_install
    runHook postInstall
  '';

  meta = with lib; {
    description = "Modern Standby \\_SB.SAPD LPS0 notification driver for the Surface Laptop Ultra — replays the Windows _DSM sequence around s2idle";
    license = licenses.gpl2Only;
    platforms = [ "aarch64-linux" ];
  };
}
