# surface-laptop-ultra — NixOS hardware module for the Microsoft Surface Laptop Ultra
#
# Hardware (SKU Surface_Laptop_Ultra_2115, UEFI 7.1.0 Project Mu):
#   SoC   NVIDIA N1X "RTX Spark" (GB10 family, aarch64), MediaTek-derived blocks
#   GPU   10de:2e03 — 6144-core Blackwell RTX, unified memory (carveout 4 GiB)
#   NIC   MediaTek MT7925 Wi-Fi/BT
#   Input keyboard MSHW0794 (045E:0CC7, I2C), touchpad ELAN MSHW0734 (04F3:3358),
#         touchscreen/pen MSHW0735 (1FD2:4003) — all I2C HID
#   EC    Surface SAM MSHW0084 over UART NVDA0240 (8250_mtk), platform MSHW0733
#   Audio MT8901 AFE + SoundWire link 0 (NVDA9100): 2x RT1320 amps + RT721 jack
#   Cam   OV02C10 (RGB) + VD55G1 (IR) behind the mt8991 seninf/camsys/CCU block
#
# Everything known about this port comes from teo-casares' write-up
# (gist 8b64949638e1952602a7f435bb34d5b8) and ikegam's surface-ultra-{camera,misc}
# repos — all pinned in packages/surface-ultra/surface-ultra-sources.nix.
#
# Consumption (from another flake, e.g. a host config):
#   inputs.nixos-on-arm.nixosModules.surface-laptop-ultra
#   ${namespace}.hardware.surface-laptop-ultra = { enable = true; ... };
#
# This module does NOT touch: hostname, users, desktop environment, home-manager,
# networking, secrets — the importing flake owns those. Hardware enablement only.
#
# KNOWN CAVEATS:
#   - unplug USB4 docks before s2idle suspend (usb4_release=0 deliberately NOT
#     set; a bad SSPM USB4 power request can reset the SoC — untested upstream)
#   - nvidia-open: the memmap module is what really fixes the carveout; the
#     pinned nvidia-615.78.08 fallback patch is available in sources but not
#     wired by default
#   - UCM caps RT1320 amp gain at -9 dB: no speaker protection/calibration on
#     Linux — keep volume moderate
#   - webcam needs nvCCU.img extracted from the Windows partition
{
  config,
  lib,
  pkgs,
  ...
}:
with lib;
let
  cfg = config.hardware.surface-laptop-ultra;

  # Merged UCM2 tree: stock alsa-ucm-conf + SLU's mt8901-soundwir profile.
  # Pointing ALSA_CONFIG_UCM2 here avoids rebuilding alsa-lib's reverse deps.
  sluUcm2 = pkgs.runCommand "slu-alsa-ucm2" { } ''
    mkdir -p $out/conf.d/mt8901-soundwir
    for f in ${pkgs.alsa-ucm-conf}/share/alsa/ucm2/*; do
      [ "$(basename "$f")" = "conf.d" ] || ln -s "$f" $out/
    done
    for f in ${pkgs.alsa-ucm-conf}/share/alsa/ucm2/conf.d/*; do
      ln -s "$f" $out/conf.d/
    done
    ln -s ${slu.sources.gist.ucmCardConf} \
      $out/conf.d/mt8901-soundwir/MicrosoftCorporation-MicrosoftSurfaceLaptopUltra-124I00142T000M0000000.conf
    ln -s ${slu.sources.gist.ucmHiFiConf} \
      $out/conf.d/mt8901-soundwir/HiFi-surface-laptop-ultra.conf
  '';

  # Pinned sources + all packages. The out-of-tree modules must vermagic-match
  # the booting kernel, so build them against the PATCHED kernel from
  # boot.kernelPackages (config.kernelPackages default wraps
  # cfg.kernelPackages with the SLU patchset + config).
  slu = pkgs.callPackage ../../packages/surface-ultra {
    kernel = config.boot.kernelPackages.kernel;
    inherit (cfg) cameraFirmware ssamUartViaAggregator enableMt8901Platform;
  };
in
{
  options.hardware.surface-laptop-ultra = {
    enable = mkOption {
      type = types.bool;
      default = false;
      description = "Enable the Microsoft Surface Laptop Ultra (NVIDIA N1X) hardware enablement";
    };

    kernelPackages = mkOption {
      type = types.raw;
      # linux_7_3.override { argsOverride } re-enters mainline.nix so the
      # version bump actually applies (a plain kernel.override can't change
      # the version — mainline.nix consumed `version` before the derivation
      # existed). The result is a KERNEL derivation; config wraps it into a
      # packages set via linuxPackagesFor below.
      default = pkgs.linux_7_3.override {
        argsOverride = {
          # Patched vanilla kernel: bump 7.3.1 (nixpkgs) → current stable
          # 7.3.8 (kernel.org, 2026-12-06); ≥ 7.3.6 is required by the N1X
          # port. Do NOT jump to 7.4 — procfs/dma_fence_init breakage in
          # nvidia-open.
          version = "7.3.8";
          # mainline.nix computes modDirVersion from kernels-org.json before
          # argsOverride; keep it aligned with the kernel Makefile.
          modDirVersion = "7.3.8";
          src = pkgs.fetchurl {
            url = "https://cdn.kernel.org/pub/linux/kernel/v7.x/linux-7.3.8.tar.xz";
            hash = "sha256-kuEY837JlxuyD5EUTMWQf6xK94mfYBCWgc4kYuDiLuw=";
          };
        };
      };
      description = ''
        Kernel DERIVATION to build the SLU package set against and boot.
        Default: linux_7_3 version-bumped to 7.3.8 via argsOverride (the SLU
        patchset and NVIDIA 620.85.02 target 7.3.6+; do NOT jump to 7.4 —
        procfs/dma_fence_init breakage in nvidia-open).
'';
    };

    enableMt8901Platform = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Apply the opt-in NVIDIA/MediaTek MT8901 patch series for ACPI I2C,
        pinctrl/GPIO/EINT, xHCI and SSPM. Requires build and hardware review;
        Power Wrap and SoundWire audio are excluded.
'';
    };

    ssamUartViaAggregator = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Reserved for future use with a kernel that provides the NVDA0240
        8250_mtk transport. Vanilla Linux 7.3.x lacks that driver.
'';
    };

    useSsamHelperModules = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Use ikegam's ssam-helper out-of-tree modules (n1x_ssam_uartclk +
        n1x_ssam_clients) with STOCK in-tree SSAM drivers instead of the
        kernel-patch approach. Update-resilient: nothing in-tree is replaced.
        When true, kernel patch 0003 (platform registry) is skipped; UART
        fixes remain disabled for vanilla 7.3.x.
'';
    };

    enableCamera = mkOption {
      type = types.bool;
      default = true;
      description = "Build and wire the MT8991 camera ISP modules (needs CCU firmware for a working camera)";
    };

    cameraFirmware = mkOption {
      type = types.nullOr types.path;
      default = null;
      description = ''
        Store path to nvCCU.img (extract from the Windows partition with
        surface-ultra-camera/firmware/extract-from-windows.sh). Required for
        a working camera; the modules still build without it.
'';
    };

    rt1320Firmware = mkOption {
      type = types.nullOr types.path;
      default = null;
      description = ''
        Store path to a firmware package directory containing
        lib/firmware/realtek/rt1320/rt1320_*.dat (extracted from Windows).
        When set, enables ikegam's patched rt1320-sdw.ko and raises speaker
        gain from -9 dB to -1.5 dB with full DSP voicing.
      '';
    };

    enableThermald = mkOption {
      type = types.bool;
      default = true;
      description = "Enable n1x-thermald (skin ≤ 45 °C via CPU freq capping; emergency at 55.5/62 °C)";
    };

    enableTools = mkOption {
      type = types.bool;
      default = true;
      description = "Install the userspace service scripts (touchpad rebind, backlights, sdw settle, key repeat)";
    };

    nvmeSuspendQuirk = mkOption {
      type = types.nullOr types.str;
      default = "15b7:5050";
      description = ''
        vendor:device for nvme.quirks=<vid>:<did>:simple_suspend — fixes the
        13 W hot-sleep drain on this machine's Sandisk NVMe (15b7:5050). The
        in-kernel DMI quirk (0034) already covers the Surface Laptop Ultra, so
        this is only a fallback for hosts that need the cmdline form. null =
        don't set the quirk.
'';
    };

    enablePowerButton = mkOption {
      type = types.bool;
      default = true;
      description = ''
        n1x_power_button (MSHW0040 GPIO pin 46 -> KEY_POWER). Requires
        modprobe.blacklist=gpio_keys (default in this module's kernelParams)
        or the floating pins 40/41 flood the input stack.
'';
    };

    enableSpiHidAls = mkOption {
      type = types.bool;
      default = true;
      description = ''
        n1x-spi-hid: HID-over-SPI sensor hub (_SB.SENH, EINT 190) exposing
        the TCS3430 ambient light sensor as IIO "als" — required by the
        automatic backlight and any future proximity behaviour.
'';
    };

    enableAudioJack = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Out-of-tree snd-soc-rt721-sdca (v7.4-rc1 backport): on 7.3.x the
        in-tree jack codec does not bind this machine's SoundWire RT721.
        Shadows the in-tree module.
'';
    };

    enableSapdLps0 = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Experimental n1x_sapd_lps0: replays the Windows Modern Standby
        _SB.SAPD _DSM sequence in suspend noirq phases. Upstream reports it
        did not prevent long-sleep resets; battery lid-close wake failures
        also occurred with it disabled, so causality is unknown. Leave off
        unless explicitly testing it.
'';
    };

    enableWakeTimer = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Arm the N1X spare always-on GTDT timer on suspend and re-suspend after
        its periodic wake. This mitigates the documented SoC reset after long
        s2idle sleeps; it is not an RTC alarm or a fix for the underlying bug.
'';
    };

    wakeTimerPeriod = mkOption {
      type = types.ints.positive;
      default = 7200;
      description = "Seconds between timer wakes (default: two hours).";
    };

    enableFlapDebug = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Temporary debugging aid: capture suspend-flap evidence to
        /var/log/slu-flap.log (2 s ticker with IRQ counters + lid state,
        plus a dmesg -w stream, synced every line). Survives hard resets.
'';
    };

    enableSccache = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Build the SLU kernel through sccache with a shared cache at
        /var/cache/sccache (added to the Nix sandbox as a writable path).
        Kernel-patch iteration only recompiles the touched translation units
        instead of the full ~9 min aarch64 build.
'';
    };

    enableThermalSsdt = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Load the _TZ.NXTJ SoC-Tj safety-net SSDT via acpi_configfs at
        sysinit (needs CONFIG_ACPI_CONFIGFS=m, set below). Only removable
        by rebooting.
'';
    };

    useAutoBacklight = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Use surface-ultra-backlight (n1x-edp-backlight + ikegam's auto patch:
        lux->nits curve from the IIO als sensor, s2idle-resume DPCD re-apply)
        instead of the plain gist script. Needs enableSpiHidAls for a working
        sensor.
'';
    };

    enableNvidiaN1x = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Wire hardware.nvidia to the packaged NVIDIA 620.85.02 N1X driver set
        (aarch64 userspace + open kernel modules with omarchy patches
        0003-0007 and 0009-0011, including GB20B suspend and display-event
        fixes). Sets
        nixpkgs.config.nvidia.acceptLicense.
'';
    };

    extraKernelParams = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = "Extra kernel command line parameters appended to the SLU set";
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.useSsamHelperModules -> !cfg.ssamUartViaAggregator;
        message = "surface-laptop-ultra: ssam-helper modules replace the need for the SSAM kernel patches; useSsamHelperModules and ssamUartViaAggregator are mutually exclusive.";
      }
    ];

    hardware.firmware =
      optional (cfg.enableCamera && cfg.cameraFirmware != null) slu.surface-ultra-camera
      ++ optional (cfg.rt1320Firmware != null) cfg.rt1320Firmware;

    environment.sessionVariables = {
      ALSA_CONFIG_UCM2 = "/etc/alsa/ucm2";
      LIBCAMERA_SOFTISP_MODE = "cpu";
      LIBCAMERA_CONFIG_DIR = "${slu.surface-ultra-camera}/share/libcamera";
      LIBCAMERA_IPA_CONFIG_PATH = "${slu.surface-ultra-camera}/share/libcamera/ipa";
    };
    systemd.user.services.wireplumber.environment = {
      ALSA_CONFIG_UCM2 = "/etc/alsa/ucm2";
      LIBCAMERA_SOFTISP_MODE = "cpu";
      LIBCAMERA_CONFIG_DIR = "${slu.surface-ultra-camera}/share/libcamera";
      LIBCAMERA_IPA_CONFIG_PATH = "${slu.surface-ultra-camera}/share/libcamera/ipa";
    };

    # Boot compressed EFI_ZBOOT vmlinuz.efi (~18M vs 63M uncompressed Image)
    # so the 1 GiB ESP has generous headroom. Uses mkDefault so a host can
    # fall back to "Image" if ever needed.
    system.boot.loader.kernelFile = mkDefault "vmlinuz.efi";

    # ------------------------------------------------------------------
    # Kernel & boot
    # ------------------------------------------------------------------
    boot = {
      # Wrap the version-bumped kernel (cfg.kernelPackages is linux_7_3 with
      # argsOverride — a KERNEL derivation, not a packages set) into a full
      # packages set, then extend it with the SLU patches + config. Every
      # out-of-tree module and the NVIDIA driver build against THIS kernel
      # (vermagic match with what boots).
      kernelPackages = mkDefault (
        (pkgs.linuxPackagesFor cfg.kernelPackages).extend (
          final: prev: {
            kernel = (prev.kernel.override {
              # The vanilla 7.3.x target lacks the N1X 8250_mtk UART driver,
              # so UART patches are not applicable. 0003 is skipped when
              # ssam-helper modules replace in-tree SSAM clients.
              kernelPatches =
                (prev.kernel.passthru.kernelPatches or [ ])
                ++ slu.kernelPatches;
              structuredExtraConfig = with lib.kernel; ({
                # MT8901 ACPI-only drivers (001x series). Seeding these works
                # even though the mediatek Kconfig menu is gated on
                # ARCH_MEDIATEK (N1X does not select it); relaxing that menu
                # instead exposes ~30 prompts nixpkgs' scripted config cannot
                # answer, so the menu dependency is left untouched.
                PINCTRL_MT8901 = yes;   # GPIO/EINT controller (NVDA9221)
                MTK_SSPM_CI = yes;      # SSPM mailbox (firmware comms)
                # acpi_configfs: loads the \_TZ.NXTJ thermal safety-net SSDT
                ACPI_CONFIGFS = module;
                # Surface Aggregator Module (EC: battery, charger, thermal, fan)
                SURFACE_AGGREGATOR = module;
                SURFACE_AGGREGATOR_REGISTRY = module;
                SURFACE_PLATFORM_PROFILE = module;
                # MT7925 Wi-Fi/BT
                MT7925E = module;
                MT7925U = module;
                BT_MTK = module;
                # I2C HID (keyboard, touchpad, touchscreen)
                I2C_HID_ACPI = module;
                HID_MULTITOUCH = module;
                # SoundWire audio (MT8901 AFE + RT1320/RT721).
                SND_SOC_RT1320_SDW = module;
                SND_SOC_RT721_SDCA_SDW = module;
                # Serial: SERIAL_8250_MTK (SAM EC link UART glue) is NOT in
                # vanilla 7.3.x (Mediatek 8250 is Omarchy-kernel territory) —
                # omitted to avoid the kconfig 'unused option' hard error.
                # GPU carveout memmap (n1x_carveout_memmap) needs these:
                ZONE_DEVICE = yes;
                DEVICE_PRIVATE = yes;
                # Default to IOMMU_DEFAULT_PASSTHROUGH=y + SMMU bypass so unattached
                # platform DMA (camsv_b camera ISP) works, while 0035 forces the
                # NVIDIA iGPU (0x2E03) to IOMMU_DOMAIN_DMA for GSP contiguity.
                IOMMU_DEFAULT_DMA_STRICT = lib.mkForce no;
                IOMMU_DEFAULT_PASSTHROUGH = lib.mkForce yes;
                ARM_SMMU_DISABLE_BYPASS_BY_DEFAULT = lib.mkForce no;
                # Enable tickless idle so idle CPUs stop the scheduler tick
                # and can enter deep idle states without periodic wakeups.
                # NO_HZ_FULL only stops ticks on nohz_full= CPUs (empty here).
                NO_HZ_IDLE = lib.mkForce yes;
                NO_HZ_FULL = lib.mkForce no;
                # Use TEO cpuidle governor and 100 Hz tick to break the
                # menu + 250 Hz (4 ms) + LPI-4 (2.635 ms) feedback loop where
                # idle P-cores get woken by IPI4 timer broadcasts at 250 Hz.
                CPU_IDLE_GOV_TEO = lib.mkForce yes;
                HZ_100 = lib.mkForce yes;
                HZ_250 = lib.mkForce no;
              } // optionalAttrs cfg.enableMt8901Platform {
                # ACPI-only drivers added by the 001x/002x MT8901 series.
                PINCTRL_MT8901 = yes;   # GPIO/EINT controller (NVDA9221)
                MTK_SSPM_CI = yes;      # SSPM mailbox (firmware comms)
                MTK_POWER_WRAP = yes;   # Power Wrap (MT8901 SoundWire/AFE prerequisite)
                SOUNDWIRE_MTK = module;
                SND_SOC_MTK_SDCA = module;
                SND_SOC_MT8901 = module;
                SND_SOC_MT8901_LEGACY_SDW_MACH = module;
                USB4_PLATFORM_NHI = module;
              });
            }).overrideAttrs
              (old:
                let
                  # Build EFI_ZBOOT vmlinuz.efi alongside Image (CONFIG_EFI_ZBOOT=y
                  # + CONFIG_KERNEL_ZSTD=y are already enabled). Keeps $out/Image
                  # intact for fallback/debugging while system.boot.loader.kernelFile
                  # selects the ~18M self-decompressing vmlinuz.efi for /boot.
                  zbootAttrs = {
                    nativeBuildInputs =
                      (old.nativeBuildInputs or [ ])
                      ++ [
                        pkgs.buildPackages.util-linux
                        pkgs.buildPackages.zstd
                      ]
                      ++ optional cfg.enableSccache pkgs.ccache;
                    buildFlags = (old.buildFlags or [ ]) ++ [ "vmlinuz.efi" ];
                    preInstall = (old.preInstall or "") + ''
                      mkdir -p "$out"
                      install -m 0644 arch/arm64/boot/vmlinuz.efi "$out/vmlinuz.efi"
                    '';
                  };
                  ccacheAttrs = optionalAttrs cfg.enableSccache (let
                    # The real compiler the derivation pins (unwrapped gcc)
                    ccEntry = (lib.findFirst (f: lib.hasPrefix "CC=" f)
                      "CC=${pkgs.gcc}/bin/gcc" (old.makeFlags or [ ]));
                    realCc = lib.removePrefix "CC=" ccEntry;
                    # The kconfig as-version probe runs "$(CC) -Wa,--version -c
                    # -x assembler-with-cpp" and parses "GNU assembler ..." from
                    # stdout; ccache cannot serve that invocation. Shim: pass
                    # -Wa,--version straight to the real compiler, route
                    # everything else (real compilations) through ccache.
                    ccacheCc = pkgs.writeShellScript "ccache-cc" ''
                      for a in "$@"; do
                        case "$a" in
                          *-Wa,--version*) exec ${realCc} "$@" ;;
                        esac
                      done
                      exec ${pkgs.ccache}/bin/ccache ${realCc} "$@"
                    '';
                  in {
                    # Route the kernel's CC through ccache with a shared,
                    # sandbox-visible cache so patch-iteration rebuilds only
                    # recompile the touched translation units (a full aarch64
                    # kernel build is ~9 min; a pinctrl-only patch becomes <1 min).
                    # /var/cache/ccache is added to the sandbox below and created
                    # by tmpfiles.
                    makeFlags =
                      map
                        (f:
                          if lib.hasPrefix "CC=" f then
                            # ccache wraps the SAME compiler the derivation already
                            # pins (the unwrapped ${pkgs.gcc}/bin/gcc), so the cache
                            # key does not shift between builds.
                            "CC=${ccacheCc}"
                          else
                            f)
                        (old.makeFlags or [ ]);
                    preConfigure = (old.preConfigure or "") + ''
                      export CCACHE_DIR=/var/cache/ccache
                      export CCACHE_TEMPDIR="$TMPDIR"
                      export CCACHE_UMASK=000
                      # Nix builds run in a fresh dir every time: hash on content,
                      # not on the per-build build dir or compiler mtime.
                      export CCACHE_NOHASHDIR=1
                      export CCACHE_COMPILERCHECK=content
                      # The cache dir must be bind-mounted into the sandbox via
                      # nix.settings.extra-sandbox-paths (set by this module).
                      # If it is missing — e.g. first build on a fresh host before
                      # the tmpfiles rule has ever run — fall back to a
                      # build-local cache: the build still succeeds, only the
                      # speedup is lost.
                      if ! mkdir -p "$CCACHE_DIR" 2>/dev/null ||
                         [ ! -w "$CCACHE_DIR" ]; then
                        export CCACHE_DIR="$PWD/.ccache"
                        mkdir -p "$CCACHE_DIR"
                      fi
                    '';
                  });
                in
                zbootAttrs // ccacheAttrs);
          }
        )
      );

      # Out-of-tree modules. Load order enforced via modprobe softdeps below
      # (n1x_carveout_memmap before nvidia; sdw_pad_drive before
      # soundwire_mtk; n1x_ssam_uartclk before surface_aggregator).
      extraModulePackages =
        [
          slu.n1x-carveout
          slu.n1x-sdw-pads
          # Debug-only (not auto-loaded): SCPSYS/SPM register window via debugfs
          slu.n1x-scpsys-dbg
        ]
        ++ optional cfg.useSsamHelperModules slu.surface-ultra-ssam-helper
        ++ optional cfg.enableCamera slu.surface-ultra-camera
        ++ optional cfg.enablePowerButton slu.n1x-power-button
        ++ optional cfg.enableSpiHidAls slu.n1x-spi-hid
        ++ optional cfg.enableAudioJack slu.surface-ultra-audio-jack
        ++ optional (cfg.enableMt8901Platform && cfg.rt1320Firmware != null) slu.surface-ultra-speaker-amp
        ++ optional cfg.enableSapdLps0 slu.n1x-sapd-lps0
        ++ optional cfg.enableWakeTimer slu.n1x-wake-timer;

      # GRUB, NOT Limine: Limine 12.9.3 resets the Project Mu firmware before
      # drawing anything (likely init_memmap() + ConnectController(recursive);
      # limine #521 territory). GRUB works on this firmware.
      loader.grub = {
        enable = mkDefault true;
        efiSupport = mkDefault true;
        device = mkDefault "nodev";
        # Project Mu NVRAM writes are unreliable.
        efiInstallAsRemovable = mkDefault true;
        copyKernels = true;
      };
      loader.efi.canTouchEfiVariables = mkDefault false;

      # Proven N1X kernel command line (teo-casares, omacom/omarchy #15885):
      #   acpi_osi=!             — five ACPI devices (SVP0/SSPM/HFRP/NH1X/NMAP)
      #                            hide themselves from Windows 2022 OSI; without
      #                            this, USB/I2C/SPI (keyboard, touchpad, USB) are DEAD
      #   modprobe.blacklist=gpio_keys — phantom Volume Down from floating MSHW0040
      #                            pins 40/41 floods the console (side buttons lost
      #                            unless n1x-power-button handles pin 46)
      #   module_blacklist=nouveau — Blackwell GB10 needs nvidia-open
      #   pci=hpbussize=0x20     — Omarchy N1X support (USB4 hotplug bridge sizing)
      #   mem_sleep_default=s2idle — only supported sleep on this firmware
      #   console=tty0 acpi=nospcr — display/console plumbing quirks
      #   initramfs_async=0 zswap.enabled=0 — boot reliability
      kernelParams =
        [
          "acpi_osi=!"
          # Re-report lid state on every resume: the lid-open input event is
          # lost while userspace is frozen in s2idle, so gsd-power's cached
          # lid state stays "closed" and it re-requests suspend ~1 min after
          # every lid-open wake (observed 2026-12-10: logind "The system
          # will suspend now!" with no Lid closed event in between).
          "button.lid_init_state=open"
          "modprobe.blacklist=gpio_keys"
          "module_blacklist=nouveau"
          "pci=hpbussize=0x20"
          "mem_sleep_default=s2idle"
          "pcie_aspm.policy=default"
          "console=tty0"
          "acpi=nospcr"
          "initramfs_async=0"
          "zswap.enabled=0"
        ]
        # Micron 4600 NVMe hot-sleep drain fix (13 W): simple_suspend quirk
        # for the exact VID:DID read from the Windows PCI registry.
        ++ optionals (cfg.nvmeSuspendQuirk != null) [
          "nvme.quirks=${cfg.nvmeSuspendQuirk}:simple_suspend"
        ]
        ++ optionals cfg.enableMt8901Platform [
          "power_wrap_drv.usb4_release=0"
        ]
        ++ cfg.extraKernelParams;

      # S0ix for the NVIDIA GPU (Windows parity for s2idle) + load-order contracts.
      # NVreg_UseKernelSuspendNotifiers=1: the driver sequences suspend itself
      # via kernel notifiers — nvidia-suspend/resume SERVICES (chvt 63 dance)
      # are then redundant and masked below (avoids the 10-30 s post-resume
      # keyboard freeze).
      extraModprobeConfig = ''
        options nvidia NVreg_EnableS0ixPowerManagement=1 NVreg_UseKernelSuspendNotifiers=1
        options nvidia NVreg_OpenRmEnableUnsupportedGpus=1
        # Bring-up harness (nvidia-open patch 0013): force the Tegra iGPU
        # rail-gating path on this ACPI platform (no DT power-domains node).
        # Expected: /proc/driver/nvidia/gpus/*/power shows
        # 'Tegra iGPU Rail-Gating: Enabled'. Does NOT cut the GPU rail yet
        # (no genpd/SSPM provider). Set to 0 to revert without rebuilding.
        #
        # 2026-12-18: gen 97+ booted with =1 Oopsed the kernel at
        # nv_pci_tegra_pm_init() -> pm_runtime_enable(NULL) (dev->power.lock
        # at 0xec): the PCI host bridge has no parent device on this ACPI
        # platform. Patch 0013 now guards bridge/ctrl NULL in
        # nv_pci_tegra_pm_init()/_deinit(). See dotfiles
        # docs/surface-ultra-gpu-rail-findings.md §8/§9.
        options nvidia NVreg_EnableTegraIgpuRailGating=1
        softdep nvidia pre: n1x_carveout_memmap
        softdep soundwire_mtk pre: sdw_pad_drive
        softdep surface_aggregator pre: n1x_ssam_uartclk
        options n1x_ssam_clients profile=1
        ${optionalString cfg.enableWakeTimer "options n1x_wake_timer period=${toString cfg.wakeTimerPeriod}"}
        ${optionalString (cfg.enableCamera && cfg.cameraFirmware != null) ''
          blacklist ov02c10
          options surface_ccu_boot go=1
          options surface_ultra_cam mdev_name=mtk-seninf
          softdep surface_ultra_cam pre: surface_ccu_boot
        ''}
        ${optionalString (cfg.enableMt8901Platform && cfg.rt1320Firmware != null) ''
          options snd_soc_rt1320_sdw silence_detect=0
        ''}
'';

      kernelModules = [
        "n1x_carveout_memmap"
        "nvidia"
        "nvidia_modeset"
        "nvidia_uvm"
        "nvidia_drm"
      ]
      ++ optionals cfg.enablePowerButton [ "n1x_power_button" ]
      ++ optionals cfg.enableSpiHidAls [ "n1x_spi_hid" ]
      ++ optionals cfg.enableSapdLps0 [ "n1x_sapd_lps0" ]
      ++ optionals cfg.enableWakeTimer [ "n1x_wake_timer" ]
      ++ optionals (cfg.enableCamera && cfg.cameraFirmware != null) [ "surface_ccu_boot" "surface_ultra_cam" ]
      # acpi_configfs must be loaded before the thermal-SSDT unit runs.
      ++ optionals cfg.enableThermalSsdt [ "acpi_configfs" ];
    };

    # ccache for kernel iteration: the cache dir must be visible to the
    # build sandbox AND exist on the host before the first build. Shared
    # across rebuilds, so a one-line kernel patch change recompiles only the
    # touched translation units (~9 min full build → ~30-60 s). ccache, not
    # sccache: sccache rejects the kernel's assembler-only compiler probes
    # ("unknown assembler invoked"), ccache passes them through.
    systemd.tmpfiles.rules = mkIf cfg.enableSccache [
      "d /var/cache/ccache 0777 root root -"
    ];

    nix.settings.extra-sandbox-paths = mkIf cfg.enableSccache [
      "/var/cache/ccache"
    ];

    # ------------------------------------------------------------------
    # GPU / video
    # ------------------------------------------------------------------
    services.xserver.videoDrivers = mkDefault [ "nvidia" ];

    # NVIDIA 620.85.02 N1X driver set (aarch64 userspace + open kernel modules
    # with omarchy patches 0003-0007, 0009-0011, built against this module's
    # patched kernel). The unfree aarch64 .run userspace needs license acceptance.
    nixpkgs.config.nvidia.acceptLicense = mkIf cfg.enableNvidiaN1x true;
    hardware.nvidia = mkIf (config.hardware.nvidia ? open) (
      {
        open = mkDefault true;
        nvidiaSettings = mkDefault false;
        # Power management services are masked below; kernel suspend
        # notifiers handle the sequence (NVreg_UseKernelSuspendNotifiers=1).
        powerManagement.enable = mkDefault false;
      }
      // optionalAttrs cfg.enableNvidiaN1x {
        package = mkDefault slu.nvidia-n1x;
      }
    );
    hardware.graphics.enable = mkDefault true;

    # Mask the nvidia suspend/resume services: with kernel suspend notifiers
    # the driver sequences suspend itself; the systemd-service path (chvt 63)
    # causes the post-resume keyboard freeze on this platform.
    systemd.services.nvidia-suspend = mkIf cfg.enableNvidiaN1x { enable = false; };
    systemd.services.nvidia-resume = mkIf cfg.enableNvidiaN1x { enable = false; };

    # surface-ultra-amp-sleep needs to talk to PipeWire/WirePlumber in `pre`
    # before unbinding mtk_sdw_mc; systemd 255+ freezes user.slice before
    # system-sleep hooks, which deadlocks unbind in snd_card_disconnect_sync().
    systemd.services.systemd-suspend.environment.SYSTEMD_SLEEP_FREEZE_USER_SESSIONS =
      mkIf (cfg.enableMt8901Platform && cfg.rt1320Firmware != null) "false";

    # ------------------------------------------------------------------
    # Input: udev, libinput, hwdb
    # ------------------------------------------------------------------
    services.udev.extraRules = ''
      # [capslock-led] the keyboard LED sits behind slow HID-over-I2C writes;
      # the kbd-capslock trigger delays Caps Lock itself. Leave it unlinked.
      # (surface-ultra-misc/keyboard/73-surface-capslock-led.rules)
      ACTION=="add", SUBSYSTEM=="leds", KERNEL=="input*::capslock", ATTRS{name}=="MSHW0794:00 045E:0CC7 Keyboard", ATTR{trigger}="none"

      # [touchpad] bind the ELAN 04F3:3358 touchpad to the hid-multitouch class
      # used by Windows Precision Touchpads (palm rejection via Confidence bit).
      ACTION=="add", SUBSYSTEM=="hid", ATTRS{vendor}=="0x04f3", ATTRS{product}=="0x3358", ATTR{driver}!="hid-multitouch", RUN+="${slu.surface-ultra-tools}/bin/n1x-touchpad-ptp"

      # [key-repeat] keyboard key-release reports arrive 20-145 ms late (I2C
      # stall); raise the kernel TTY autorepeat delay to 500 ms for this device.
      ACTION=="add", SUBSYSTEM=="input", KERNEL=="event*", ENV{ID_INPUT_KEYBOARD}=="1", ATTRS{name}=="MSHW0794:00 045E:0CC7 Keyboard", RUN+="${slu.surface-ultra-tools}/bin/kbd-repeat-delay $devnode 500"

      # [s2idle-wake] the MT8901 EINT lines of the internal I2C HID devices
      # fire spuriously in s2idle and wake the SoC ~1 s after freeze
      # ("PM: Triggering wakeup from IRQ 78"/181 = MSHW0734 touchpad /
      # MSHW0794 keyboard), looping the machine into wake->resuspend cycles.
      # Disable their ACPI wakeup; the power button (n1x-power-button,
      # mt-eint 46) and lid remain wake sources. Verified live: 179 s asleep,
      # zero spurious wakes, button wake (IRQ 93) works.
      ACTION=="add", SUBSYSTEM=="i2c", ATTR{name}=="MSHW0734:00", TEST=="power/wakeup", ATTR{power/wakeup}="disabled"
      ACTION=="add", SUBSYSTEM=="i2c", ATTR{name}=="MSHW0794:00", TEST=="power/wakeup", ATTR{power/wakeup}="disabled"
      # Restart power-profiles-daemon once SSAM registers /sys/class/platform-profile
      # (PPD only probes platform-profile at startup, before SSAM loads).
      ACTION=="add", SUBSYSTEM=="platform-profile", RUN+="${pkgs.systemd}/bin/systemctl --no-block try-restart power-profiles-daemon.service"

      # [runtime-pm] enable PCIe runtime PM on NVMe (Sandisk 15b7:5050) and
      # Wi-Fi (MT7925 14c3:7925) to reduce idle battery draw.
      ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x15b7", ATTR{device}=="0x5050", TEST=="power/control", ATTR{power/control}="auto"
      ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x14c3", ATTR{device}=="0x7925", TEST=="power/control", ATTR{power/control}="auto"
    '';

    services.udev.extraHwdb = ''
      # [buttons] floating MSHW0040 pins 40/41 report "Volume Down" held forever.
      # Neutralise them; the real power button is handled separately (gpio_keys
      # is blacklisted, soc_button_array is x86-only).
      evdev:input:b0018v045Ep0CC7*
        KEYBOARD_KEY_70046 = reserved
    '';

    environment.etc."libinput/local-overrides.quirks".text = ''
      # Surface Laptop Ultra (N1X) ELAN 04F3:3358 touchpad reports physical
      # force in Tip Pressure (0-2048), not contact size, so libinput's
      # default ~10% (~204) contact-size threshold rejects real touches (~20-40).
      # Mark it as INPUT_PROP_PRESSUREPAD (matching upstream omarchy-pkgs
      # hid.patch / 99-surface-laptop8.quirks) instead of stripping pressure.
      [Surface Laptop Ultra Touchpad]
      MatchUdevType=touchpad
      MatchBus=i2c
      MatchVendor=0x04F3
      MatchProduct=0x3358
      AttrInputProp=+INPUT_PROP_PRESSUREPAD
      AttrPalmPressureThreshold=100

      # Surface Laptop Ultra (N1X) internal keyboard (MSHW0794, 045E:0CC7) is
      # attached over I2C, so libinput does not classify it as internal by
      # default and never pairs it with the touchpad for disable-while-typing.
      [Surface Laptop Ultra Keyboard]
      MatchUdevType=keyboard
      MatchBus=i2c
      MatchVendor=0x045E
      MatchProduct=0x0CC7
      AttrKeyboardIntegration=internal
    '';

    # ------------------------------------------------------------------
    # Audio: UCM profile (RT1320 gain capped at -9 dB) + SoundWire settle
    # ------------------------------------------------------------------
    # Custom UCM profile wired via /etc/alsa/ucm2/conf.d — ALSA merges this
    # over the alsa-ucm-conf package's /share/alsa/ucm2 tree. The card name
    # must match the machine-table entry from kernel patch 0005.
    environment.etc = {
      "alsa/ucm2".source = sluUcm2;
      "libcamera/configuration.yaml" = mkIf cfg.enableCamera {
        source = "${slu.surface-ultra-camera}/share/libcamera/configuration.yaml";
      };
      "systemd/system-sleep/n1x-wake-timer" = mkIf cfg.enableWakeTimer {
        source = "${slu.n1x-wake-timer}/lib/systemd/system-sleep/n1x-wake-timer";
        mode = "0755";
      };
      # Cut RT1320 speaker amp LDOs (GPIO 47/74) on s2idle and restore after
      # resume (Linux skips ACPI CNT0._PS3/_PS0). From surface-ultra-misc.
      "systemd/system-sleep/surface-ultra-amp-sleep" =
        mkIf (cfg.enableMt8901Platform && cfg.rt1320Firmware != null)
          {
            source = "${slu.surface-ultra-speaker-amp}/lib/systemd/system-sleep/surface-ultra-amp-sleep";
            mode = "0755";
          };
    };

    # eDP backlight — auto variant (lux->nits via the TCS3430 als sensor,
    # s2idle-resume DPCD re-apply) or the plain gist script.
    systemd.services.n1x-edp-backlight =
      let
        backlightPkg = if cfg.useAutoBacklight then slu.surface-ultra-backlight else slu.surface-ultra-tools;
      in
      mkIf cfg.enableTools {
        description = "Surface Laptop Ultra eDP backlight daemon" + lib.optionalString cfg.useAutoBacklight " (automatic, als lux->nits)";
        after = [ "multi-user.target" ];
        wantedBy = [ "multi-user.target" ];
        serviceConfig = {
          ExecStart = "${backlightPkg}/bin/n1x-edp-backlight";
          Restart = "on-failure";
          RestartSec = 5;
          StateDirectory = "n1x-edp-backlight";
        };
      };

    # GNOME/PPD power profile -> CPPC EPP bridge: ppd cannot drive the raw
    # `energy_performance_preference_val` register this SoC exposes, so
    # "Power Saver" was a CPU no-op. Maps power-saver 255 / balanced 127 /
    # performance 0 (ACPI CPPC EPP semantics).
    systemd.services.n1x-epp-profile = mkIf cfg.enableTools {
      description = "Surface Laptop Ultra: PPD power profile -> CPPC EPP bridge";
      after = [ "multi-user.target" "power-profiles-daemon.service" ];
      wants = [ "power-profiles-daemon.service" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        ExecStart = "${slu.surface-ultra-tools}/bin/n1x-epp-profile";
        Restart = "on-failure";
        RestartSec = 5;
      };
    };

    # Wi-Fi power save (~0.4 W savings on MT7925 on battery).
    networking.networkmanager.wifi.powersave = mkDefault true;

    # Stereo channel routing for the dual RT1320 speaker amps:
    # default sends L,R to both amps; set amp 1 = L,L (2) and amp 2 = R,R (3).
    systemd.services.n1x-rt1320-stereo = mkIf cfg.enableTools {
      description = "Surface Laptop Ultra: RT1320 L/R stereo channel routing";
      after = [ "n1x-sdw-settle.service" ];
      wants = [ "n1x-sdw-settle.service" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart =
          if (cfg.enableMt8901Platform && cfg.rt1320Firmware != null) then
            pkgs.writeShellScript "n1x-rt1320-stereo" ''
              set -u
              amixer="${pkgs.alsa-utils}/bin/amixer"
              # Retry RX Channel Select until both amps are awake and read back 2/3
              # (early boot writes to 0x41080200 fail with -EIO while DSP FW loads).
              for _ in $(${pkgs.coreutils}/bin/seq 1 30); do
                $amixer -q -c mt8901soundwire cset name="rt1320-1 RX Channel Select" 2 || true
                $amixer -q -c mt8901soundwire cset name="rt1320-2 RX Channel Select" 3 || true
                c1=$($amixer -c mt8901soundwire cget name="rt1320-1 RX Channel Select" 2>/dev/null | ${pkgs.gnugrep}/bin/grep -o 'values=[0-9]*' || true)
                c2=$($amixer -c mt8901soundwire cget name="rt1320-2 RX Channel Select" 2>/dev/null | ${pkgs.gnugrep}/bin/grep -o 'values=[0-9]*' || true)
                [ "$c1" = "values=2" ] && [ "$c2" = "values=3" ] && break
                ${pkgs.coreutils}/bin/sleep 1
              done
              exec "${slu.surface-ultra-speaker-amp}/bin/speaker-amp-gain"
            ''
          else
            pkgs.writeShellScript "n1x-rt1320-stereo" ''
              ${pkgs.alsa-utils}/bin/amixer -q -c mt8901soundwire cset name="rt1320-1 RX Channel Select" 2 || true
              ${pkgs.alsa-utils}/bin/amixer -q -c mt8901soundwire cset name="rt1320-2 RX Channel Select" 3 || true
            '';
      };
    };

    systemd.services.n1x-sdw-settle = mkIf cfg.enableTools {
      description = "One soft SoundWire link reset after the card appears";
      after = [ "sound.target" ];
      wantedBy = [ "sound.target" ];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${slu.surface-ultra-tools}/bin/n1x-sdw-settle";
      };
    };

    # ------------------------------------------------------------------
    # Power / thermal
    # ------------------------------------------------------------------
    systemd.services.n1x-thermald = mkIf cfg.enableThermald {
      description = "Surface Laptop Ultra (N1X) skin temperature / SoC power controller";
      after = [ "multi-user.target" ];
      wantedBy = [ "multi-user.target" ];
      # Give n1x-thermald access to nvidia-smi for GPU clock capping (-lgc)
      # and GPU power telemetry.
      path = lib.optional (config.hardware.nvidia.package != null)
        (lib.getOutput "bin" config.hardware.nvidia.package);
      serviceConfig = {
        ExecStart = "${slu.n1x-thermald}/bin/n1x-thermald";
        Restart = "on-failure";
        RestartSec = 5;
      };
    };

    # _TZ.NXTJ SoC-Tj safety-net SSDT, loaded via acpi_configfs at sysinit
    # (Before=n1x-thermald). systemd.packages (below) installs the upstream
    # unit from the n1x-thermal-ssdt package.
    systemd.packages = [ slu.n1x-thermal-ssdt ] ++ optionals cfg.enableTools [ slu.surface-ultra-tools ];
    systemd.services.n1x-thermal-ssdt =
      mkIf (cfg.enableThermald && cfg.enableThermalSsdt)
        {
          wantedBy = [ "sysinit.target" ];
          after = [ "systemd-modules-load.service" ];
          before = [ "n1x-thermald.service" ];
        };

    # Sleep hook: disable wakeup on the I2C keyboard / touchpad / power button
    # for lid-closed suspends (bag wakeups), restore on resume. From
    # surface-ultra-misc/suspend/surface-ultra-lid-wakeup.
    powerManagement.powerDownCommands = ''
      # NOTE: these hooks run under `set -e`; a failing last command fails
      # the unit. The grep && compound below exits 1 whenever the lid is
      # OPEN at suspend (grep finds no "closed") - which is the normal
      # case - so the unit reported failure on every non-lid suspend.
      # Guarded with || true.
      grep -qs closed /proc/acpi/button/lid/*/state && {
        for d in /sys/bus/i2c/devices/i2c-MSHW0794:00 /sys/bus/i2c/devices/i2c-MSHW0734:00 /sys/bus/platform/devices/MSHW0040:00; do
          [ -w "$d/power/wakeup" ] && echo disabled > "$d/power/wakeup"
        done
      } || true
    '';
    # Only re-enable on lid-OPEN resume: the wake-timer hook re-suspends
    # while the lid is still closed, and with wakeup re-enabled the power
    # button EINT (IRQ 93) noise flapped the machine wake->sleep until hard
    # reset (observed 2026-12-09 22:00-22:01).
    powerManagement.resumeCommands = ''
      if ! grep -qs closed /proc/acpi/button/lid/*/state; then
        for d in /sys/bus/i2c/devices/i2c-MSHW0794:00 /sys/bus/i2c/devices/i2c-MSHW0734:00 /sys/bus/platform/devices/MSHW0040:00; do
          [ -w "$d/power/wakeup" ] && echo enabled > "$d/power/wakeup"
        done
      fi
    '';

    # Keyboard backlight LED (uleds -> hidraw; F5 keys via gsd once the
    # LED exists). The packaged unit is linked but preset-ignored, so it
    # must be enabled explicitly.
    # bolt (Thunderbolt/USB4 DPM): the packaged unit is linked but
    # preset-ignored, so it never started; USB4 hotplug was dead (owner:
    # NVMe enclosure invisible). DPM mode: no device approval needed.
    systemd.services.bolt = {
      enable = true;
      wantedBy = [ "multi-user.target" ];
    };

    systemd.services."surface-kbd-backlight" = mkIf cfg.enableTools {
      wantedBy = [ "multi-user.target" ];
    };

    # ------------------------------------------------------------------
    # Tools, services & userspace
    # ------------------------------------------------------------------
    environment.systemPackages =
      optionals cfg.enableTools [ slu.surface-ultra-tools ]
      ++ optionals cfg.enableThermald [ slu.n1x-thermald ]
      ++ optionals cfg.enableCamera [ pkgs.libcamera pkgs.alsa-ucm-conf ];

    # n1x-touchpad-ptp rebind at boot (idempotent; skipped if kernel patch 0004
    # already bound the device as MT_CLS_WIN_8 — the script detects this).
    systemd.services.slu-flap-watch = mkIf cfg.enableFlapDebug {
      description = "SLU suspend-flap evidence capture (temporary)";
      wantedBy = [ "multi-user.target" ];
      path = with pkgs; [ coreutils gawk util-linux procps dbus dbus-broker systemd gnused gnugrep ];
      serviceConfig = {
        Type = "simple";
        Restart = "always";
        RestartSec = "2";
        ExecStart = pkgs.writeShellScript "slu-flap-watch" ''
          LOG=/var/log/slu-flap.log
          if [ -f "$LOG" ] && [ "$(stat -c%s "$LOG")" -gt 50000000 ]; then
            : > "$LOG"
          fi
          echo "=== watch start $(date -Is) boot=$(cut -c1-8 /proc/sys/kernel/random/boot_id) ===" >> "$LOG"
          (
            while true; do
              echo "TICK $(date +%H:%M:%S) up=$(cut -d' ' -f1 /proc/uptime) lid=$(awk '{print $2}' /proc/acpi/button/lid/LID0/state 2>/dev/null)$(awk -F: '/^ *(78|93|137|181|303):/ {n=$1; gsub(/ /,"",n); c=0; for(i=2;i<=NF;i++) if($i+0>0) c+=$i; printf " %s=%s", n, c}' /proc/interrupts)" >> "$LOG"
              sync
              sleep 2
            done
          ) &
          dmesg -w --ctime | while IFS= read -r l; do
            echo "KERN $l" >> "$LOG"
            sync
          done &
          # Catch the suspend request red-handed: log every call into
          # org.freedesktop.login1 with the sender's PID/process resolved.
          dbus-monitor --system "type='method_call',destination='org.freedesktop.login1'" 2>/dev/null \
            | while IFS= read -r l; do
                case "$l" in
                  *member=Suspend*|*member=DoSuspend*|*member=SuspendWith*|*member=Sleep*)
                    sender=$(printf '%s' "$l" | sed -n 's/.*sender=\([^ ]*\).*/\1/p')
                    info=$(/run/current-system/sw/bin/busctl status "$sender" 2>/dev/null | grep -E "^(PID|Name|Unit|PIDs)=" | tr '\n' ' ')
                    echo "DBUS-SUSPEND-CALLER $(date +%H:%M:%S) $info || $l" >> "$LOG"
                    ;;
                esac
                sync
              done
  '';
      };
    };

    systemd.services.n1x-touchpad-ptp = mkIf cfg.enableTools {
      description = "Rebind ELAN 04F3:3358 touchpad as MT_CLS_WIN_8";
      after = [ "systemd-udevd.service" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${slu.surface-ultra-tools}/bin/n1x-touchpad-ptp";
        RemainAfterExit = true;
      };
    };

  };
}
