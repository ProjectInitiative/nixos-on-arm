# n1x-spi-hid — HID-over-SPI sensor hub driver for the Surface Laptop Ultra
#
# From ikegam/surface-ultra-misc (als/), commit-pinned 2026-11-extracted.
# One self-contained out-of-tree module (n1x-spi-hid): linux-7.3
# drivers/hid/spi-hid/ (spi-hid-core.c + spi-hid-acpi.c) with N1X fixes:
#   - spi-hid-acpi: runs _RST on the ACPI handle (device_reset() never did)
#   - spi-hid-acpi: forwards the EINT-only GpioInt (EINT 190, \_SB.SENH /
#     MSFW1111) through an irq_sim interrupt
#   - spi-hid-core: refuses GET_REPORT for input reports (would return the
#     feature report instead)
#
# This makes the SCP sensor hub enumerate, which exposes the ams TCS3430
# ambient light sensor as an IIO "als" device — consumed by
# surface-ultra-backlight's automatic brightness and (future) the proximity
# behaviour Windows applies around speakerphone/webcam use.
#
# NOTE: vanilla 7.3.x has no drivers/hid/spi-hid at all (Intel's quickspi
# lives elsewhere and is x86-only), so the module shadows nothing in-tree.
{
  lib,
  pkgs,
  stdenv,
  sources,
  kernel ? pkgs.linuxPackages_latest.kernel,
  kernelModuleMakeFlags ? [ ],
}:

stdenv.mkDerivation {
  pname = "n1x-spi-hid";
  version = "unstable-2026-12-04";

  src = sources.surface-ultra-misc + "/als";

  nativeBuildInputs = kernel.moduleBuildDependencies;

  # The vendored spi-hid-core.c sets spi_transfer.rx_dma_coherent (a newer
  # SPI-core field marking the rx_buf as dma_alloc_coherent memory); 7.3.1's
  # struct spi_transfer has no such member. Drop the line — the SPI core then
  # handles rx mapping itself (input_dma/rx_dma stay set).
  postPatch = ''
    substituteInPlace spi-hid-core.c \
      --replace-fail "shid->input_transfer[2].rx_dma_coherent = true;" \
        "/* rx_dma_coherent: not in 7.3.1 struct spi_transfer; dropped */"
  '';

  # Upstream Makefile is a DKMS shim (obj-m := n1x-spi-hid.o with KVER ?=
  # $(uname -r)); drive kbuild explicitly like the other SLU modules.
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
    description = "HID-over-SPI sensor hub (TCS3430 ambient light sensor, \\_SB.SENH) driver for the Surface Laptop Ultra";
    license = licenses.gpl2Only;
    platforms = [ "aarch64-linux" ];
  };
}
