# n1x-wake-timer — periodic s2idle wake for the Surface Laptop Ultra (N1X)
#
# Builds the out-of-tree GTDT timer module and installs its systemd sleep hook.
# The hook detects timer-originated resumes and re-suspends after six seconds
# if the lid state has not changed. This mitigates the documented long-sleep SoC
# reset; it does not fix the underlying firmware/kernel issue.
{
  lib,
  pkgs,
  stdenv,
  sources,
  kernel ? pkgs.linuxPackages_latest.kernel,
  kernelModuleMakeFlags ? [ ],
}:

stdenv.mkDerivation {
  pname = "n1x-wake-timer";
  version = "unstable-2026-12-13";

  src = sources.surface-ultra-misc + "/wake-timer";

  nativeBuildInputs = kernel.moduleBuildDependencies;

  buildPhase = ''
    runHook preBuild
    make -C ${kernel.dev}/lib/modules/${kernel.modDirVersion}/build M=$(pwd) \
      ARCH=${if kernel.stdenv.hostPlatform.isAarch64 then "arm64" else "x86_64"} \
      ${lib.escapeShellArgs kernelModuleMakeFlags} modules
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    make -C ${kernel.dev}/lib/modules/${kernel.modDirVersion}/build M=$(pwd) \
      ARCH=${if kernel.stdenv.hostPlatform.isAarch64 then "arm64" else "x86_64"} \
      ${lib.escapeShellArgs kernelModuleMakeFlags} \
      INSTALL_MOD_PATH=$out modules_install

    install -Dm755 n1x-wake-timer.sleep \
      $out/lib/systemd/system-sleep/n1x-wake-timer
    substituteInPlace $out/lib/systemd/system-sleep/n1x-wake-timer \
      --replace-fail '#!/bin/bash' '#!${pkgs.bash}/bin/bash' \
      --replace-fail 'awk ' '${pkgs.gawk}/bin/awk ' \
      --replace-fail 'cat $P/fires' '${pkgs.coreutils}/bin/cat $P/fires' \
      --replace-fail 'cat $S' '${pkgs.coreutils}/bin/cat $S' \
      --replace-fail 'date ' '${pkgs.coreutils}/bin/date ' \
      --replace-fail 'sleep ' '${pkgs.coreutils}/bin/sleep ' \
      --replace-fail 'systemd-run ' '${pkgs.systemd}/bin/systemd-run ' \
      --replace-fail 'journalctl ' '${pkgs.systemd}/bin/journalctl ' \
      --replace-fail '/usr/bin/systemctl' '${pkgs.systemd}/bin/systemctl'
    runHook postInstall
  '';

  meta = with lib; {
    description = "Periodic GTDT timer wake and re-suspend hook for Surface Laptop Ultra s2idle";
    license = licenses.gpl2Only;
    platforms = [ "aarch64-linux" ];
  };
}
