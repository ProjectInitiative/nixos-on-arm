# surface-ultra-audio-jack — RT721 SDCA SoundWire jack codec (out-of-tree)
#
# From ikegam/surface-ultra-misc (audio-jack/), commit-pinned 2026-11-12.
# Upstream rt721-sdca backported from Linux v7.4-rc1, built for 7.3 kernels:
# on 7.3.x the in-tree SND_SOC_RT721_SDCA_SDW module exists but does not
# bind the Surface Laptop Ultra's jack codec (SDCA function discovery changed
# in v7.4), so headphone jack detection stays dead. This module shadows the
# in-tree snd-soc-rt721-sdca (installed under /updates/dkms order on Arch; on
# NixOS the extraModulePackages modules win because they are inserted into
# the module tree's /lib/modules/<ver>/updates/).
#
# Requires the machine-table entry for the SoundWire link (kernel patch 0005
# on the Omarchy kernel, or the mt8901 machine driver) to enumerate SDW0.
{
  lib,
  pkgs,
  stdenv,
  sources,
  kernel ? pkgs.linuxPackages_latest.kernel,
  kernelModuleMakeFlags ? [ ],
}:

stdenv.mkDerivation {
  pname = "surface-ultra-audio-jack";
  version = "unstable-2026-11-12";

  src = sources.surface-ultra-misc + "/audio-jack";

  nativeBuildInputs = kernel.moduleBuildDependencies;

  # Upstream Makefile is a DKMS shim (KDIR ?= /lib/modules/$(uname -r)/build);
  # the Kbuild file builds snd-soc-rt721-sdca.o from rt721-sdca.c +
  # rt721-sdca-sdw.c. Drive kbuild explicitly like the other SLU modules.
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
    description = "RT721 SDCA jack codec driver (backported from v7.4-rc1) for the Surface Laptop Ultra — fixes headphone jack detection on 7.3 kernels";
    license = licenses.gpl2Only;
    platforms = [ "aarch64-linux" ];
  };
}
