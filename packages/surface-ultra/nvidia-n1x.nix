# nvidia-n1x — NVIDIA 620.85.02 for the Surface Laptop Ultra (N1X, aarch64)
#
# Reuses nixpkgs' nvidia-x11/generic.nix (which supports aarch64 via
# sha256_aarch64) with the omacom/omarchy-pkgs patch set 0003-0007,
# 0009-0016 for the N1X (pinned at 2026-12-23):
#
#   0003 set OLED/eDP brightness over AUX
#   0004 drive both displays of a dock on one N1X USB4 port
#   0005 retrain the link after the sink was unplugged
#   0006 set a mode afresh on a sink that comes back through a USB4 tunnel
#   0007 train a tunnelled link again when the sink cannot decode it
#   0009 report USB-C connectors as DisplayPort
#   0010 allow system suspend on GB20B (s2idle fix; retained by upstream's
#        620.85.02 ARM patch set)
#   0011 publish display events without waiting for DRM locks (avoids 3 s flip
#        timeouts during suspend/resume, DPMS, and hotplug)
#   0012 correct VESA DSC 1.1 RC parameter tables
#   0013 Bigscreen Beyond VR headset DP WAR
#   0014 insert DMA mapping before DevMemoryTable entry
#   0015 check sync_file_create() for NULL
#   0016 allow vmalloc fallback for atomic state (avoids false OOM on Wayland)
# NVIDIA 620.85.02 includes the former 0008 fix upstream.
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
  kernelModuleMakeFlags = kernel.commonMakeFlags ++ [
    "KBUILD_OUTPUT=${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
  ];

  # generic.nix is a two-stage function: version/hash args -> scope -> drv.
  genericN1x = import (pkgs.path + "/pkgs/os-specific/linux/nvidia-x11/generic.nix") {
    version = "620.85.02";

    # x86_64 is not a target of this package set; the attr is required but
    # never read on aarch64.
    sha256_64bit = null;
    sha256_aarch64 = "sha256-h30YwEDEoCJG7wpY3zQ9xgajWTrbn8NCvEnm/Tb4vfI=";

    # open-gpu-kernel-modules GitHub tag (kernel-modules.nix fetches by tag+hash).
    openSha256 = "sha256-pMAfJikevW482raBJdRBfqMwP9tJemA2znTVJRumPCo=";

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
      patch0009
      patch0010
      patch0011
      patch0012
      patch0013
      patch0014
      patch0015
      patch0016
      patchTeoSurfaceUltra
      # Surface Laptop Ultra (N1X/GB10Y) rail-gating bring-up harness.
      # Inert unless NVreg_EnableTegraIgpuRailGating=1 is set: forces
      # nv->supports_tegra_igpu_rg for 10de:2e03, skips the device-tree
      # 'power-domains' requirement in nv_pci_tegra_register_power_domain()
      # and guards nv_init_tegra_gpu_pg_mask() against a NULL of_node.
      # Does NOT cut the GPU rail (no genpd/SSPM provider yet).
      ./nvidia-patches/0013-n1x-rail-gating-harness.patch
      # RTD3 rail-gating gate: the chip-HAL only sets
      # PDB_PROP_GPU_RTD3_RG_SUPPORTED for GB10B/GB10C; treat the forced
      # nv->supports_tegra_igpu_rg as RG support too so RmCheckRtd3GcxSupport()
      # passes and the RG standby path can be evaluated.  Also adds a dmesg
      # diagnostic line (boot42 arch/impl + the RTD3 properties).
      ./nvidia-patches/0014-rtd3-rg-gate.patch
      # eDP PSR / Panel Replay (v7): expose nvkms module params enable_psr /
      # enable_panel_replay (default off), debounce enable by 2 s post-modeset
      # on internal eDP only (gated off while any external display is active or
      # on DPMS off), move pre-modeset disable ahead of flip-event registration,
      # sync EVO channel before/after exit, and poll DPCD 0x2022 up to 50 ms for
      # PanelReplay_Inactive. Both params default false; inert unless set.
      ./nvidia-patches/0015-edp-psr-panel-replay.patch
      # NVPCF 3.x ACPI _DSM buffer-size fix (NVIDIA/open-gpu-kernel-modules#1521):
      # cap Arg3 at 1 KiB and stop dividing the receive buffer by 4.
      ./nvidia-patches/0016-nvpcf-3x-dsm-buffer.patch
      # Defer all display/MST hotplug events (incl. nv_drm_add_encoder) off
      # the NVKMS event thread via display_event_work so mode_config.mutex
      # can never block NVKMS_EVENT_TYPE_FLIP_OCCURRED delivery (closes the
      # MST known limitation left in omarchy patch 0011).
      ./nvidia-patches/0017-nvidia-drm-defer-mst-display-events.patch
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
