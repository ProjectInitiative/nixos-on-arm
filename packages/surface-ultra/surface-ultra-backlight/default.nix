# surface-ultra-backlight — n1x-edp-backlight with automatic brightness
#
# Teo-casares' n1x-edp-backlight (gist-pinned, same file as in
# surface-ultra-tools) + ikegam's n1x-edp-backlight-auto.patch
# (surface-ultra-misc/backlight/, applied to the 2026-10-28 gist version):
#
#   - automatic brightness from the IIO "als" ambient light sensor (exposed
#     by the n1x-spi-hid module): Windows' lux -> nits curve for this machine;
#     a brightness key press is kept as an offset on top of it (saved in
#     $STATE_DIRECTORY/offset); "0" in $STATE_DIRECTORY/auto turns it off
#   - re-apply DPCD 0x720/0x721 when the panel loses luminance-control mode
#     (s2idle resume fix)
#   - fade to the target over ~0.3 s at start-up/resume; retry the NVIDIA
#     device every 2 s instead of 10 s
#
# This package SUPERSEDES surface-ultra-tools' plain n1x-edp-backlight —
# the NixOS module uses this one for the backlight service when enabled.
{
  lib,
  stdenvNoCC,
  bash,
  python3,
  makeWrapper,
  coreutils,
  gnugrep,
  gnused,
  gawk,
  sources,
}:

stdenvNoCC.mkDerivation {
  pname = "surface-ultra-backlight";
  version = "unstable-2026-12-04";

  # The patch targets the gist version of 2026-10-28. Our gist pin's
  # n1xEdpBacklight fetchurl hash drifts if teo revises the file — same
  # deliberate-sticky policy as the other gist pins.
  dontUnpack = true;

  nativeBuildInputs = [ makeWrapper ];

  buildPhase = ''
    runHook preBuild
    mkdir -p source
    cp ${sources.gist.n1xEdpBacklight} source/n1x-edp-backlight
    chmod +w source/n1x-edp-backlight
    # The patch's hunk 5 ("@@ -165,4 +283,3 @@") deletes the trailing blank
    # line of the 2026-10-28 gist version; the gist's only revision
    # (11fe32a7, byte-identical to our pin, verified 2026-12) ends directly
    # after sys.exit(main()) with no trailing blank line, so add one before
    # patching instead of drifting the pin or relying on fuzz.
    printf '\n' >> source/n1x-edp-backlight
    patch --batch --fuzz=2 source/n1x-edp-backlight \
      < ${sources.surface-ultra-misc}/backlight/n1x-edp-backlight-auto.patch
    chmod -w source/n1x-edp-backlight
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p $out/bin $out/lib/systemd/system
    install -Dm755 source/n1x-edp-backlight $out/bin/n1x-edp-backlight
    runHook postInstall
  '';

  postFixup = ''
    # The gist file is a python3 script; wrapProgram wraps the outer shim but
    # the kernel execs the inner shebang, which is /usr/bin/python3 (absent on
    # NixOS — same 203/ENOENT class as thermald). Point the shebang at the
    # store python3 and give the script the tools it needs via PATH.
    for f in $out/bin/n1x-edp-backlight $out/bin/.*-wrapped; do
      [ -f "$f" ] && substituteInPlace "$f" \
        --replace-fail "#!/usr/bin/python3" "#!${python3}/bin/python3"
    done
    wrapProgram $out/bin/n1x-edp-backlight \
      --prefix PATH : ${lib.makeBinPath [ python3 bash coreutils gnugrep gnused gawk ]}
  '';

  meta = with lib; {
    description = "n1x-edp-backlight with automatic brightness from the TCS3430 ambient light sensor (Windows lux→nits curve) + s2idle resume fix";
    platforms = [ "aarch64-linux" ];
    mainProgram = "n1x-edp-backlight";
  };
}
