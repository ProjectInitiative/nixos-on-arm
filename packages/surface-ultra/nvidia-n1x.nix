# nvidia-n1x — NVIDIA 620.73.04 for the Surface Laptop Ultra (N1X, aarch64)
#
# Reuses nixpkgs' nvidia-x11/generic.nix (which supports aarch64 via
# sha256_aarch64) with the omacom/omarchy-pkgs ARM patch set 0003-0010 for
# the N1X (pinned from PR #3898 state, incl. the merged GB20B s2idle suspend
# fix — NVIDIA/open-gpu-kernel-modules #1577):
#
#   0003 set OLED/eDP brightness over AUX
#   0004 drive both displays of a dock on one N1X USB4 port
#   0005 retrain the link after the sink was unplugged
#   0006 set a mode afresh on a sink that comes back through a USB4 tunnel
#   0007 train a tunnelled link again when the sink cannot decode it
#   0008 free the semaphore surface callback when the waiter is already signalled
#   0009 report USB-C connectors as DisplayPort
#   0010 allow system suspend on GB20B (THE s2idle fix — without it every
#        s2idle attempt aborts with NVRM: PM suspend notifier failed: 0x56)
#
# The open kernel modules build from the open-gpu-kernel-modules GitHub tree
# (patch paths match); userspace comes from NVIDIA's official aarch64 .run.
# nvidia-settings and persistenced are skipped (Wayland laptop does not need
# them; powerManagement is off by default in the module).
#
# NOTE: patchesOpen is passed UNREWRITTEN (the omarchy patches target the
# github open-gpu-kernel-modules layout src/..., which is exactly the tree
# nixpkgs' kernel-modules.nix fetches for open builds).
{
  lib,
  pkgs,
  sources,
  # Kernel to build the open modules against (pass the host's patched kernel).
  kernel ? pkgs.linuxPackages_latest.kernel,
}:

let
  # kernelModuleMakeFlags as the linuxPackages scope would provide it
  # (linux-kernels.nix: kernel.commonMakeFlags ++ KBUILD_OUTPUT).
  kernelModuleMakeFlags =
    kernel.commonMakeFlags
    ++ [ "KBUILD_OUTPUT=${kernel.dev}/lib/modules/${kernel.modDirVersion}/build" ];

  # generic.nix is a two-stage function: version/hash args -> scope -> drv.
  genericN1x = import (pkgs.path + "/pkgs/os-specific/linux/nvidia-x11/generic.nix") {
    version = "620.73.04";

    # x86_64 is not a target of this package set; the attr is required but
    # never read on aarch64.
    sha256_64bit = null;
    sha256_aarch64 = "sha256-45QZFS3Hs9hN4tKRrfmripADVpZQqksB7pAEZaS+XkA=";

    # open-gpu-kernel-modules GitHub tag (kernel-modules.nix fetches by tag+hash).
    openSha256 = "sha256-+GPU2bXC/QWZTt0eH3dTvI0bMAta1GCdU2WFI4E4LWE=";

    useSettings = false;
    usePersistenced = false;

    # omarchy-pkgs ARM patch set (pinned per-file in surface-ultra-sources.nix).
    # Paths already match the ogkm source root (src/...).
    patchesOpen = with sources.nvidia; [
      patch0003
      patch0004
      patch0005
      patch0006
      patch0007
      patch0008
      patch0009
      patch0010
    ];

    broken = false;
    brokenOpen = false;
  };

  # Scope satisfying generic.nix + kernel-modules.nix (lib32 comes from
  # default.nix's pkgsi686Linux build — not needed: disable32Bit is forced
  # true on aarch64, so i686bundled=false and lib32=null).
  # callPackage must resolve from THIS scope (generic.nix's inner
  # `callPackage ./kernel-modules.nix` needs kernel/kernelModuleMakeFlags);
  # the recursive reference closes over the augmented set itself.
  nvidiaScope = pkgs // {
    inherit kernel kernelModuleMakeFlags;
    lib32 = null;
    callPackage = lib.callPackageWith nvidiaScope;
  };
in
# Second-stage args: acceptLicense = true (the aarch64 .run userspace is
# unfree; the importing host ALSO sets nixpkgs.config.nvidia.acceptLicense
# via the NixOS module for the rest of the hardware.nvidia stack).
lib.callPackageWith nvidiaScope genericN1x {
  acceptLicense = true;
}
