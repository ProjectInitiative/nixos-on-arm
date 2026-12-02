# n1x-power-button — Surface Laptop Ultra (N1X) power button driver (out-of-tree)
#
# From ikegam/surface-ultra-misc (power-button/), commit-pinned 2026-11-12.
#
# The buttons sit behind ACPI MSHW0040 (\_SB.MSBT). On x86 Surfaces,
# soc_button_array turns them into gpio-keys devices, but that driver is
# x86-only. _CRS lists three GpioInt/GpioIo pairs on \_SB.GIO0: pin 46 (power,
# the only SharedAndWake) and pins 40/41, which float and report "Volume Down"
# held forever (the reason gpio_keys is blacklisted on the cmdline). This
# driver requests ONLY pin 46 and reports KEY_POWER; presses while suspended
# only wake the system (pm_wakeup_event), so the desktop power menu does not
# pop up after resume.
#
# gpio_keys MUST stay blacklisted on the kernel cmdline (the module's default
# wiring) or the floating pins 40/41 flood the input stack with phantom
# Volume Down events.
{
  lib,
  pkgs,
  stdenv,
  sources,
  kernel ? pkgs.linuxPackages_latest.kernel,
  kernelModuleMakeFlags ? [ ],
}:

stdenv.mkDerivation {
  pname = "n1x-power-button";
  version = "unstable-2026-11-12";

  src = sources.surface-ultra-misc + "/power-button";

  nativeBuildInputs = kernel.moduleBuildDependencies;

  # Upstream Makefile is a DKMS shim (KVER ?= $(uname -r)); drive kbuild
  # explicitly like the other SLU modules.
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
    description = "Power button (MSHW0040 GPIO pin 46) driver for the Surface Laptop Ultra — takes only pin 46, ignores floating pins 40/41";
    license = licenses.gpl2Only;
    platforms = [ "aarch64-linux" ];
  };
}
