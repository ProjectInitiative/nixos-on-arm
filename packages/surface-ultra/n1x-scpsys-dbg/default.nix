# n1x-scpsys-dbg — temporary debug module: SCPSYS/SPM register window via debugfs
#
# CONFIG_STRICT_DEVMEM blocks /dev/mem on this kernel, so this module ioremaps
# the SCPSYS/SPM window (default 0x1C870000, 64 KiB; override with
# n1x_scpsys_dbg.base=... size=...) and exposes it under
# /sys/kernel/debug/n1x_scpsys_dbg/{reg,dump} for read/write probing of the
# MT8901 power-domain registers (HFRP_IGPU / IGPU domains).
#
# NOT auto-loaded — `sudo modprobe n1x_scpsys_dbg`.
{
  lib,
  pkgs,
  stdenv,
  kernel ? pkgs.linuxPackages_latest.kernel,
  kernelModuleMakeFlags ? [ ],
}:

stdenv.mkDerivation {
  pname = "n1x-scpsys-dbg";
  version = "1.0";

  src = ./.;

  nativeBuildInputs = kernel.moduleBuildDependencies;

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
    description = "Debugfs window over the MT8901 SCPSYS/SPM power-domain registers";
    license = licenses.gpl2Only;
    platforms = [ "aarch64-linux" ];
  };
}
