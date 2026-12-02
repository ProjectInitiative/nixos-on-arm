# n1x-thermal-ssdt — \_TZ.NXTJ SoC Tj safety-net ACPI thermal zone
#
# From ikegam/surface-ultra-misc (thermal/), commit-pinned 2026-11-12.
#
# Packages the precompiled n1x-thermal.aml + a systemd unit that loads it via
# acpi_configfs at sysinit (Before=n1x-thermald.service). The AML defines
# \_TZ.NXTJ: passive trip 100 °C on all CPUs, critical 105 °C — a safety net
# behind n1x-thermald's skin-temperature PI loop (45 °C target).
#
# The ACPI table cannot be unloaded cleanly; removing it needs a reboot.
# Requires CONFIG_ACPI_CONFIGFS=m (set by the NixOS module's kernel config).
{
  lib,
  stdenvNoCC,
  kmod,
  sources,
}:

stdenvNoCC.mkDerivation {
  pname = "n1x-thermal-ssdt";
  version = "unstable-2026-11-12";

  src = sources.surface-ultra-misc + "/thermal";

  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out/lib/firmware/n1x-thermal $out/lib/systemd/system
    install -Dm644 n1x-thermal.aml $out/lib/firmware/n1x-thermal/n1x-thermal.aml
    install -Dm644 n1x-thermal-ssdt.service $out/lib/systemd/system/n1x-thermal-ssdt.service
    # Rewrite the upstream unit's absolute paths for the Nix store layout.
    substituteInPlace $out/lib/systemd/system/n1x-thermal-ssdt.service \
      --replace-fail "/usr/bin/modprobe" "${kmod}/bin/modprobe" \
      --replace-fail "/bin/sh" "${stdenvNoCC.shell}" \
      --replace-fail "/usr/local/lib/n1x-thermal/n1x-thermal.aml" "$out/lib/firmware/n1x-thermal/n1x-thermal.aml"
    runHook postInstall
  '';

  meta = with lib; {
    description = "\\_TZ.NXTJ SoC Tj safety-net ACPI thermal zone (SSDT via acpi_configfs) for the Surface Laptop Ultra";
    platforms = [ "aarch64-linux" ];
  };
}
