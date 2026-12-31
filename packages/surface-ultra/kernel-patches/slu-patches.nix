# kernel-patches — Surface Laptop Ultra (NVIDIA N1X) kernel patch set
#
# Modular boot.kernelPatches set targeting Linux 7.x (tested upstream on
# linux-omarchy 7.2.8/7.3). Sources vendored in vendor/surface-ultra/
# (gist revision 219814edf9563ba2e91f16bb0a75eea6f31cdbdb).
#
# The baseline is vanilla Linux 7.3.x. The opt-in MT8901 patch series adds
# selected N1X controller support but does not include NVDA0240/8250_mtk;
# UART transport patches remain disabled for this kernel target.
{
  lib,
  # Opt-in only when target kernel provides working NVDA0240 UART support.
  ssamUartViaAggregator ? false,
  enableMt8901Platform ? false,
}:

let
  allPatches = {
    "0001-8250_mtk-NVDA0240-52mhz-clock.patch" = {
      enable = false;
      comment = "Not applicable: 8250_mtk/NVDA0240 support is absent from vanilla Linux 7.3.x";
    };
    "0002-surface_aggregator-NVDA0240-baud-quirk.patch" = {
      enable = false;
      comment = "Not applicable: vanilla Linux 7.3.x lacks the NVDA0240/8250_mtk transport";
    };
    "0010-n1x-mediatek-xhci.patch" = {
      enable = enableMt8901Platform;
      comment = "N1X prerequisite: xHCI USB3 bulk streams and LPM";
    };
    "0011-n1x-mediatek-pinctrl-gpio-acpi.patch" = {
      enable = enableMt8901Platform;
      comment = "N1X prerequisites: MediaTek pinctrl GPIO ranges and ACPI support";
    };
    "0012-n1x-mediatek-pinctrl-mt8901.patch" = {
      enable = enableMt8901Platform;
      comment = "N1X MT8901 pinctrl/GPIO controller";
    };
    "0013-n1x-mediatek-xhci-hub.patch" = {
      enable = enableMt8901Platform;
      comment = "N1X MT89xx xHCI hub support";
    };
    "0014-n1x-mediatek-i2c-mt65xx.patch" = {
      enable = enableMt8901Platform;
      comment = "N1X ACPI/MT8901 I2C and firmware-managed clocks";
    };
    "0015-n1x-mediatek-gpiolib-acpi.patch" = {
      enable = enableMt8901Platform;
      comment = "N1X ACPI GPIO interrupt routing";
    };
    "0016-n1x-mediatek-pinctrl-eint-wake.patch" = {
      enable = enableMt8901Platform;
      comment = "N1X MT8901 ACPI wake-event EINT support";
    };
    "0017-n1x-mediatek-pinctrl-bus-hold.patch" = {
      enable = enableMt8901Platform;
      comment = "MT8901 pinconf bus-hold and GPIO programming support";
    };
    "0018-n1x-mediatek-sspm-ci.patch" = {
      enable = enableMt8901Platform;
      comment = "N1X SSPM mailbox control interface (Power Wrap excluded)";
    };
    "0019-n1x-mediatek-power-wrap.patch" = {
      enable = enableMt8901Platform;
      comment = "N1X Power Wrap ACPI device-control (prerequisite for MT8901 SoundWire/AFE)";
    };
    "0020-n1x-mt8901-eint-wake-disable.patch" = {
      enable = enableMt8901Platform;
      comment = "MT8901: disarm EINT wake_mask for touchpad/keyboard/power-button lines (s2idle flap fix)";
    };
    "0021-n1x-audio.patch" = {
      enable = enableMt8901Platform;
      comment = "N1X MT8901 SoundWire manager, AFE PCM/DAI, and legacy SoundWire machine driver";
    };
    "0022-n1x-audio-fixes.patch" = {
      enable = enableMt8901Platform;
      comment = "N1X audio fixes: HDA ACPI PM, MTK SDW quiesce IRQ gate, RT1320 regcache sync, card SSID, OmniBook X14 context";
    };
    "0023-soundwire-mtk-surface-ultra-mach.patch" = {
      enable = enableMt8901Platform;
      comment = "SoundWire MTK machine table entry for Surface Laptop Ultra (2x RT1320 + RT721 on SDW0)";
    };
    "0024-asoc-codecs-slu-rt1320-rt721.patch" = {
      enable = enableMt8901Platform;
      comment = "SLU codec fixes: RT1320 deferred capture mute, uncalibrated R0 restore, DP8-only DMIC, RT721 ADC mux cache";
    };
    "0025-surface-platform-profile-slu-alt-8.patch" = {
      enable = true;
      comment = "Surface Laptop Ultra: accept EC readback value 8 for BEST_PERFORMANCE";
    };
    "0026-pci-harden-mtk-power-wrap-sleep.patch" = {
      enable = enableMt8901Platform;
      comment = "PCI: harden MediaTek Power Wrap system sleep (disable unsafe runtime PCI host gating)";
    };
    "0027-n1x-power.patch" = {
      enable = enableMt8901Platform;
      comment = "N1X power: pmdomain/cpuidle-psci idle-state fixes, CPPC auto_sel_mode, gic-v3, sbsa_gwdt";
    };
    "0028-n1x-thunderbolt-usb4.patch" = {
      enable = enableMt8901Platform;
      comment = "N1X USB4/Thunderbolt: ACPI platform NHI driver (thunderbolt_platform) + N1x CL-state/bridge quirks";
    };
    "0029-acpi-processor-idle-s2idle-tick.patch" = {
      enable = enableMt8901Platform;
      comment = "ACPI processor_idle: freeze tick/timekeeping in s2idle on FFH LPI states (fixes >3min watchdog kills)";
    };
    "0030-acpi-processor-idle-n1x-drips.patch" = {
      enable = enableMt8901Platform;
      comment = "ACPI processor_idle: add DRIPS wake latency so s2idle reaches N1x Standby-DRIPS";
    };
    "0031-pci-n1x-nvme-l1ss.patch" = {
      enable = enableMt8901Platform;
      comment = "PCI quirks: allow ASPM L1 and PCI-PM L1.1/L1.2 on N1x NVMe link so SoC sleeps <1W";
    };
    "0032-power-wrap-lps0-mt8901.patch" = {
      enable = enableMt8901Platform;
      comment = "power_wrap: send LPS0 _DSM notifications on MT8901 for EC sleep state & lid wake";
    };
    "0033-power-wrap-default-s2idle.patch" = {
      enable = enableMt8901Platform;
      comment = "power_wrap: default to s2idle on MT8901 FADT LOW_POWER_S0 systems";
    };
    "0034-nvme-pci-slu-simple-suspend.patch" = {
      enable = true;
      comment = "nvme-pci: set NVME_QUIRK_SIMPLE_SUSPEND on Surface Laptop Ultra so s2idle shuts drive down";
    };
    "0035-iommu-arm-smmu-v3-n1x-igpu-dma.patch" = {
      enable = true;
      comment = "arm-smmu-v3: force IOMMU_DOMAIN_DMA on N1x/DGX Spark iGPU (0x2E00-0x2E3F) so PASSTHROUGH default works with NVIDIA GSP + camera";
    };
    "0037-nvme-pci-slu-ps4-d3hot.patch" = {
      enable = false;
      comment = "nvme-pci: allow PCI D3hot after NVMe PS4 on Surface Laptop Ultra so PCI-PM L1.1/L1.2 engages";
    };
    "0038-mtk-eint-silent-lid-close.patch" = {
      enable = true;
      comment = "mtk-eint: silently flip LID0 (EINT 95) polarity on lid-close in s2idle without waking userspace";
    };
    "0039-usb-xhci-mtk-v2-acpi-pm.patch" = {
      enable = enableMt8901Platform;
      comment = "usb: xhci-mtk-v2: add ACPI power management support via Power Wrap (omarchy 1092)";
    };
    "0040-usb-xhci-delay-before-crs-mtk-v2.patch" = {
      enable = enableMt8901Platform;
      comment = "usb: xhci: add XHCI_DELAY_BEFORE_CRS quirk for MediaTek v2 (omarchy 1093)";
    };
    "0041-spi-mt65xx-acpi-pm.patch" = {
      enable = enableMt8901Platform;
      comment = "spi: mt65xx: enable ACPI and Power Wrap runtime/system PM (omarchy 1094)";
    };
    "0042-i2c-mt65xx-suspend-resume.patch" = {
      enable = enableMt8901Platform;
      comment = "i2c: mt65xx: enable Power Wrap suspend and resume (omarchy 1095)";
    };
    "0043-pinctrl-mt8901-sync-wake-eint-mask.patch" = {
      enable = false;
      comment = "pinctrl: mt8901: sync wake EINT event mask (omarchy 1096) — conflicts with local 0020/0038 mtk-eint.c patches";
    };
    "0044-usb-xhci-plat-fw-managed-without-sspm.patch" = {
      enable = enableMt8901Platform;
      comment = "usb: xhci-plat: use firmware-managed USB without SSPM (omarchy 1097)";
    };
    "0045-soc-mediatek-gate-sspm-acpi-paths.patch" = {
      enable = enableMt8901Platform;
      comment = "soc: mediatek: gate SSPM-dependent ACPI paths (omarchy 1098)";
    };
    "0046-thunderbolt-platform-keep-tunnel-rps-awake.patch" = {
      enable = enableMt8901Platform;
      order = "0056z-thunderbolt-platform-keep-tunnel-rps-awake.patch";
      comment = "thunderbolt-platform: keep N1x tunnel Root Ports awake for PCIe tunnels (omarchy 1105) — requires 0056 (omarchy 1089)";
    };
    "0047-power-wrap-send-pssr.patch" = {
      enable = enableMt8901Platform;
      comment = "power_wrap: evaluate PEPD.PSSR and send its 6-word SCMI init message (matches nvpep.sys)";
    };
    "0048-power-wrap-bestperf-rmw.patch" = {
      enable = enableMt8901Platform;
      comment = "power_wrap: RMW bits [3:1] for PSLI/BestPerf (0x1C871E00) and expose sysfs attribute (matches nvpep.sys 0x14002c190)";
    };
    "0049-pci-mtk-pwrap-rp-com-idle.patch" = {
      enable = enableMt8901Platform;
      comment = "PCI: mtk-pwrap: probe root port ACPI handles and send SCMI_COM_IDLE/active in suspend/resume_noirq for comp_count>0 device_state==0 ports (PCI6.RP0_, PCI9.RP0_)";
    };
    "0050-pci-mtk-pwrap-rp-d3.patch" = {
      enable = enableMt8901Platform;
      comment = "PCI: mtk-pwrap: send dev_suspend/dev_resume for root ports with D3 constraints (PCIB.RP0_, PCIC.RP0_, PCID.RP0_)";
    };
    "0051-power-wrap-psci-osi.patch" = {
      enable = false;
      comment = "power_wrap: opt-in psci_set_osi_mode(true) + 0x12FF00=OSI; disabled pending hierarchical ACPI-to-genpd OSI support (flat acpi/processor_idle rejects CLU/PKG/DRIPS under OSI)";
    };
    "0052-pci-mtk-pwrap-com-idle-param.patch" = {
      enable = enableMt8901Platform;
      comment = "PCI: mtk-pwrap: add runtime-writable rp_com_idle and rp_com_idle_d0 module params to isolate PCI9.RP0_ (Wi-Fi) from PCI6.RP0_ (SD)";
    };
    "0053-n1x-usb4-shared-wake-irq.patch" = {
      enable = false;
      comment = "n1x: share UBF[0-2]/USB[0-2] SharedAndWake IRQ 1 (702/705/678) — disabled 2026-12-28: wake IRQ never fired on dock plug-in and waking NVDA8100 from runtime suspend with dock attached wedged host router (-ETIMEDOUT)";
    };
    "0054-thunderbolt-n1x-no-system-sleep.patch" = {
      enable = enableMt8901Platform;
      comment = "thunderbolt: keep N1x routers awake in system sleep (omarchy 1080)";
    };
    "0055-thunderbolt-keep-tunnels-awake-in-system-sleep.patch" = {
      enable = enableMt8901Platform;
      comment = "thunderbolt: keep tunnels of routers kept awake in system sleep (omarchy 1085)";
    };
    "0056-thunderbolt-platform-iommu-dma-protection.patch" = {
      enable = enableMt8901Platform;
      comment = "thunderbolt-platform: report IOMMU DMA protection for N1x (omarchy 1089, prereq for 0046/1105)";
    };
    "0057-thunderbolt-n1x-retry-dp-in-after-dprx-failure.patch" = {
      enable = enableMt8901Platform;
      comment = "thunderbolt: retry N1x host DP IN adapters after a DPRX negotiation failure (omarchy 1082)";
    };
    "0058-thunderbolt-n1x-space-out-dp-tunnel-teardowns.patch" = {
      enable = enableMt8901Platform;
      comment = "thunderbolt: space out N1x DP tunnel teardowns by 100 ms so GPU handles both HPD drops (omarchy 1086)";
    };
    "0059-pci-skip-disconnected-ext-cap-and-restore.patch" = {
      enable = true;
      comment = "PCI: break on 0xffffffff in PCI_FIND_NEXT_EXT_CAP and skip pci_restore_state when disconnected (fixes 23.1 s SCHED_FIFO irq/pciehp spin on TB4 dock unplug)";
    };
    "0060-thunderbolt-n1x-retry-dp-in-on-pci-approve.patch" = {
      enable = enableMt8901Platform;
      comment = "thunderbolt: retry dropped N1x host DP IN adapters in tb_tunnel_pci() on switch approval so stage-1 initrd thunderbolt + stage-2 displays both work without replug";
    };
    "0061-thunderbolt-n1x-fair-dual-dp-bandwidth.patch" = {
      enable = enableMt8901Platform;
      comment = "thunderbolt: split available_down when a second DP OUT is already waiting and clamp pre-DPRX consumed bandwidth by DP_LOCAL_CAP (prevents second 2560x1440 monitor dropping to HBR x4 / 1920x1080)";
    };
    "0003-surface_aggregator_registry-MSHW0733.patch" = {
      enable = !enableMt8901Platform;
      comment = "SSAM platform hub entry for Surface Laptop Ultra (battery + AC); disabled until the NVDA0240 transport is integrated";
    };
    "0004-hid-multitouch-04f3-3358-mt_cls_win_8.patch" = {
      enable = true;
      comment = "Touchpad palm rejection: bind ELAN 04F3:3358 to MT_CLS_WIN_8 (HAND-WRITTEN hunk — verify against target tree)";
    };
    # 0005 (soundwire machine table) is DISABLED: it targets
    # drivers/soundwire/mediatek/mtk-sdw-mach.c which exists only in the
    # Omarchy kernel (NVIDIA MT8901 series), not vanilla 7.3.1. Audio
    # (speakers/jack/mic) does not work on vanilla nixpkgs until this flake
    # adopts that kernel or vendors the MediaTek driver. See the patch file
    # for the preserved diff.
    # "0005-soundwire-mtk-surface-ultra-mach.patch" = {
    #   enable = true;
    #   comment = "SoundWire machine table entry: 2x RT1320 + RT721 on SDW0";
    # };
  };

  selected = lib.filterAttrs (_: meta: meta.enable) allPatches;
  ordered = lib.sort (a: b: (a.order or a.name) < (b.order or b.name)) (
    lib.mapAttrsToList (name: meta: meta // { inherit name; }) selected
  );
in
map (meta: {
  inherit (meta) name comment;
  patch = ./. + "/${meta.name}";
}) ordered
