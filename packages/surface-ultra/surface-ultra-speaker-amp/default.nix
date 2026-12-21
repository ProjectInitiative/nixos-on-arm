# surface-ultra-speaker-amp — RT1320 SDCA speaker amp DSP FW + RAE driver (out-of-tree)
#
# From ikegam/surface-ultra-misc (speaker-amp/), commit-pinned 2026-12-13.
# Shadows the in-tree snd-soc-rt1320-sdw.ko via /lib/modules/<ver>/updates/
# and adds Windows-matching DSP FW / RAE tuning download + watchdog + DP8 DMIC fix.
{
  lib,
  pkgs,
  stdenv,
  sources,
  kernel ? pkgs.linuxPackages_latest.kernel,
  kernelModuleMakeFlags ? [ ],
}:

stdenv.mkDerivation {
  pname = "surface-ultra-speaker-amp";
  version = "unstable-2026-12-13";

  src = sources.surface-ultra-misc + "/speaker-amp";

  nativeBuildInputs = kernel.moduleBuildDependencies;

  buildPhase = ''
    runHook preBuild
    make -C ${kernel.dev}/lib/modules/${kernel.modDirVersion}/build M=$(pwd)/module \
      ARCH=${if kernel.stdenv.hostPlatform.isAarch64 then "arm64" else "x86_64"} \
      modules
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    make -C ${kernel.dev}/lib/modules/${kernel.modDirVersion}/build M=$(pwd)/module \
      ARCH=${if kernel.stdenv.hostPlatform.isAarch64 then "arm64" else "x86_64"} \
      INSTALL_MOD_PATH=$out modules_install

    install -Dm755 speaker-amp-gain $out/bin/speaker-amp-gain
    substituteInPlace $out/bin/speaker-amp-gain \
      --replace-fail '#!/bin/sh' '#!${pkgs.bash}/bin/sh' \
      --replace-fail 'amixer ' '${pkgs.alsa-utils}/bin/amixer ' \
      --replace-fail 'grep ' '${pkgs.gnugrep}/bin/grep ' \
      --replace-fail 'sleep ' '${pkgs.coreutils}/bin/sleep ' \
      --replace-fail 'seq ' '${pkgs.coreutils}/bin/seq ' \
      --replace-fail 'setsid ' '${pkgs.util-linux}/bin/setsid '

    install -Dm755 surface-ultra-amp-sleep $out/lib/systemd/system-sleep/surface-ultra-amp-sleep
    substituteInPlace $out/lib/systemd/system-sleep/surface-ultra-amp-sleep \
      --replace-fail '#!/bin/bash' '#!${pkgs.bash}/bin/bash' \
      --replace-fail 'set -u' 'set -u
export PATH=${
        lib.makeBinPath [
          pkgs.alsa-utils
          pkgs.coreutils
          pkgs.findutils
          pkgs.gnugrep
          pkgs.kmod
          pkgs.libgpiod
          pkgs.pipewire
          pkgs.procps
          pkgs.pulseaudio
          pkgs.systemd
          pkgs.util-linux
        ]
      }:/run/current-system/sw/bin:$PATH'
    runHook postInstall
  '';

  meta = with lib; {
    description = "Patched RT1320 SDW speaker amp driver + gain helper for Surface Laptop Ultra";
    license = licenses.gpl2Only;
    platforms = [ "aarch64-linux" ];
  };
}
