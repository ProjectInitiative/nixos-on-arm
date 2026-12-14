# Surface Laptop Ultra (N1X) — pinned upstream sources
#
# Single place for every external source the SLU packages/modules build
# from. Update a pin here; every consumer follows.
#
# Sources:
#   - teo-casares gist (kernel patches, DKMS modules, services, configs):
#       https://gist.github.com/teo-casares/8b64949638e1952602a7f435bb34d5b8
#     Gists have no commit pinning, so we pin the raw per-file URLs the gist
#     API reports (revision 219814edf... recorded 2026-11-13). Upstreaming
#     any file changes its raw_url, so a drift fails the hash — deliberate:
#     SLU patches are kernel-version-sensitive and must not float silently.
#   - ikegam/surface-ultra-camera @ ab9c751 (2026-11): MT8991 camera ISP
#   - ikegam/surface-ultra-misc   @ 8941bf6 (2026-12-04): includes the tested
#     GTDT wake timer and sleep hook, plus updated platform drivers/tools
#   - omacom/omarchy-pkgs @ c43e20d (2026-12-08): NVIDIA 620.85.02 ARM patch
#     set 0003-0007, 0009-0011 (0008 is included upstream in 620.85.02)
#   - NVIDIA 620.85.02 aarch64 userspace and open-gpu-kernel-modules tree
#
# To update: `nix store prefetch-file --unpack <url> --json` to pre-compute a
# hash, or bump the pin and copy the "got: sha256-…" from the build error.
{
  fetchurl,
  fetchFromGitHub,
}:

let
  gistBase = "https://gist.githubusercontent.com/teo-casares/8b64949638e1952602a7f435bb34d5b8/raw";

  # Per-file pinned fetch of the gist artifacts.
  gistFile =
    name: hash:
    fetchurl {
      url = gistBase + "/${name}";
      inherit hash;
    };
in
{
  # --- gist artifacts -----------------------------------------------------
  gist = {
    inherit gistFile;

    n1xCarveoutMemmapC = gistFile "n1x_carveout_memmap.c" "sha256-1JDex+SliqE7QCUB9JZfP+ra8hHVaAjZcjkk+2q0PVE=";
    n1xCarveoutMemmapMakefile = gistFile "n1x_carveout_memmap.Makefile" "sha256-uWielXrD+GTCmSd8AD7eM+jfzp3B2oLh3uc/gmcPOYg=";
    n1xCarveoutMemmapModprobe = gistFile "n1x-carveout-memmap.modprobe.conf" "sha256-K0g5FID+zkW+CbpSsSQbV+MkFMmDvQL7JohrHRq77yk=";
    n1xCarveoutPatch = gistFile "nvidia-615.78.08-n1x-carveout.patch" "sha256-+AJqJqzNDMcBRuhyq4oGegcJ0ZlK442d9BGA1zFD8y8=";

    sdwPadDriveC = gistFile "sdw_pad_drive.c" "sha256-xzR0GVqMC9q1cVkxGg2T7Erwj98ZfOqjIbbmCXI1lKw=";
    n1xAudioSdwPadsConf = gistFile "n1x-audio-sdw-pads.conf" "sha256-Gd3BseoKy+lN28RgJN84syZERtByjMPxla0DV7QKykM=";
    surfaceUltraMachPatch = gistFile "surface-ultra-mach.patch" "sha256-YIPjPMSE5LI2undVvLEmK7zat9b0ItGVSpXKGtATAbs=";

    surfaceN1xSsamPatch = gistFile "surface-n1x-ssam.patch" "sha256-4fh6JdbCBgeTThXFwNn40nVfmGIKy6UJ0AaDyPg2R7U=";
    staged8250MtkPatch = gistFile "STAGED-8250_mtk-nvda0240-52mhz.patch" "sha256-QxG0XBcmfzq24a3VQ9QY2gaxJ/BwjEOcjYfZbNvJSIg=";

    ucmCardConf = gistFile "MicrosoftCorporation-MicrosoftSurfaceLaptopUltra-124I00142T000M0000000.conf" "sha256-pumgvAB7uLzhivFqTu/4I+bu3P3JWYX55S+cV4j5/Ko=";
    ucmHiFiConf = gistFile "HiFi-surface-laptop-ultra.conf" "sha256-0+LJNB04soU+gDVOS+pIj6u5TwASaqODHtGSDC548ak=";

    touchpadQuirks = gistFile "surface-laptop-ultra-touchpad.quirks" "sha256-VBvSJ367oTstPiIvmlrfpPoSjGWsZOPHPMP+jvi/6RA=";
    keyRepeatRules = gistFile "71-key-repeat-surface-kbd.rules" "sha256-IpeU0wPR5D9WUVpl5FuI0utWDXvJEla2xwNJY98K/v8=";
    kbdRepeatDelay = gistFile "kbd-repeat-delay" "sha256-rkEGF077nxcSrY/RQ/5bSCbfPhfssgRpTLl8yaDO0jU=";
    n1xTouchpadPtp = gistFile "n1x-touchpad-ptp" "sha256-FTxx04ZQQC5Xoo0830u3zJBHOxeks6QPWzDEhjhYWqw=";
    n1xTouchpadPtpService = gistFile "n1x-touchpad-ptp.service" "sha256-Ev0R5Lj+VSh8zqLi7onRB2WWJzA/Sy6F+xS7m+lZswY=";
    n1xEdpBacklight = gistFile "n1x-edp-backlight" "sha256-GZ3+VVDULnkCTEEH9oNAdvvVZhHMao9U5Usq4VVsaxA=";
    n1xEdpBacklightService = gistFile "n1x-edp-backlight.service" "sha256-K/WG3lmLUs8sjbTDmknJwnMj6S05N2ur4DbzGlZcDFs=";
    surfaceKbdBacklight = gistFile "surface-kbd-backlight" "sha256-m82g5aBMAsiaAtmmrfkc88uQrZ1FBFVUd5F1Z0oxHZc=";
    surfaceKbdBacklightService = gistFile "surface-kbd-backlight.service" "sha256-aqLLSXhDtAj9T00qKMXmR91uSOr5w2mmdvNVGKd6GtA=";
    n1xSdwSettle = gistFile "n1x-sdw-settle" "sha256-ZEjf6y1znQVPifJVFvUq7lCiUd8s+vHdZTvDk7qsnGk=";
    n1xSdwSettleService = gistFile "n1x-sdw-settle.service" "sha256-RKzl5ZI1f6dRHEVKhr7WlmureZgktftypNBqFhphAIw=";
    n1xDkmsGuard = gistFile "n1x-dkms-guard" "sha256-xeI1CB6kz+pSUozz0FfglZVUxduLffh8KwCccTor0/w=";
  };

  # --- omarchy-pkgs NVIDIA ARM patches (620.85.02, pinned 2026-12-08) ----
  # Patch paths match NVIDIA's open-gpu-kernel-modules source tree.
  nvidia = {
    inherit fetchurl;

    patch0003 = fetchurl {
      url = "https://raw.githubusercontent.com/omacom/omarchy-pkgs/c43e20d049889de9fbd0b720bf60e7b6bfdf98f5/pkgbuilds/nvidia-open-dkms/0003-set-oled-edp-brightness-over-aux.patch";
      hash = "sha256-ghB5sNOiS1fqpxh3cEBPrrpQtC3r5Bh+QyQCo1ag1WI=";
    };
    patch0004 = fetchurl {
      url = "https://raw.githubusercontent.com/omacom/omarchy-pkgs/c43e20d049889de9fbd0b720bf60e7b6bfdf98f5/pkgbuilds/nvidia-open-dkms/0004-drive-both-displays-of-a-dock-on-one-n1x-usb4-port.patch";
      hash = "sha256-nJJEojaPsTsX268W+8kuEH3VF7ji/XyA7tNhs0+AFWQ=";
    };
    patch0005 = fetchurl {
      url = "https://raw.githubusercontent.com/omacom/omarchy-pkgs/c43e20d049889de9fbd0b720bf60e7b6bfdf98f5/pkgbuilds/nvidia-open-dkms/0005-retrain-the-link-after-the-sink-was-unplugged.patch";
      hash = "sha256-bcaroKW0OJA5dYVB0BiWGjpPtc2MhEaplNHIVEJy0Ew=";
    };
    patch0006 = fetchurl {
      url = "https://raw.githubusercontent.com/omacom/omarchy-pkgs/c43e20d049889de9fbd0b720bf60e7b6bfdf98f5/pkgbuilds/nvidia-open-dkms/0006-set-a-mode-afresh-on-a-sink-that-comes-back-through-a-usb4-tunnel.patch";
      hash = "sha256-cRrcfdOiCUe9TW/G2iXLsCkXzNa4+DzVDci6ygR+MXE=";
    };
    patch0007 = fetchurl {
      url = "https://raw.githubusercontent.com/omacom/omarchy-pkgs/c43e20d049889de9fbd0b720bf60e7b6bfdf98f5/pkgbuilds/nvidia-open-dkms/0007-train-a-tunnelled-link-again-when-the-sink-cannot-decode-it.patch";
      hash = "sha256-rlcwzPSVhUutfz90Wb4et722s4t0/LsTNFHPFR+6wUs=";
    };
    patch0009 = fetchurl {
      url = "https://raw.githubusercontent.com/omacom/omarchy-pkgs/c43e20d049889de9fbd0b720bf60e7b6bfdf98f5/pkgbuilds/nvidia-open-dkms/0009-report-usb-c-connectors-as-displayport.patch";
      hash = "sha256-2JvxB7FTvo4MQnqul8AJW/maWuigxnVl5PPKtKFaPqY=";
    };
    patch0010 = fetchurl {
      url = "https://raw.githubusercontent.com/omacom/omarchy-pkgs/c43e20d049889de9fbd0b720bf60e7b6bfdf98f5/pkgbuilds/nvidia-open-dkms/0010-allow-suspend-on-gb20b.patch";
      hash = "sha256-87LfsLxShWJgclWfaix5psZYoUOtIAwXrVnpXCuBGg8=";
    };
    patch0011 = fetchurl {
      url = "https://raw.githubusercontent.com/omacom/omarchy-pkgs/c43e20d049889de9fbd0b720bf60e7b6bfdf98f5/pkgbuilds/nvidia-open-dkms/0011-publish-display-events-without-waiting-for-drm-locks.patch";
      hash = "sha256-TohH2bzZP0P/q75xblJEmF78IvnUiVeFs1ldAAeEGXA=";
    };
    patch0012 = fetchurl {
      url = "https://raw.githubusercontent.com/teo-casares/omarchy-pkgs/41111a7513ed/hardware/surface-ultra/kernel/combined/nvidia.patch";
      hash = "sha256-DpHW+Lz3CsaScw5Ut8oByP8UbJ9dwaizI5Ybv5jHg1I=";
    };

    patchesArm = [
      "patch0003"
      "patch0004"
      "patch0005"
      "patch0006"
      "patch0007"
      "patch0009"
      "patch0010"
      "patch0011"
      "patch0012"
    ];
  };

  # --- ikegam repos --------------------------------------------------------
  surface-ultra-camera = fetchFromGitHub {
    owner = "ikegam";
    repo = "surface-ultra-camera";
    rev = "ab9c7511f759e23de4c2107ea39c92f60251d85e";
    hash = "sha256-dbwTsiYhjVOZGxkta+FwO7P69JgkSoQBuRT6hLlfjQs=";
  };

  surface-ultra-misc = fetchFromGitHub {
    owner = "ikegam";
    repo = "surface-ultra-misc";
    rev = "48f05294479024a3b8d7701f0b0129db6d790cc2";
    hash = "sha256-fAzThFTKFVBpJTCe6o2wjmmZfCkAF1nYuKW8Fnk6hhU=";
  };
}
