# NixOS Rockchip ARM Board Image Builder

This project creates NixOS disk images for Rockchip ARM-based boards with proper U-Boot integration, cross-compilation support, and **multiple image variants (boot-only, demo, etc.)**.
Currently supports the Radxa E52C (RK3582), Radxa Rock 5A (RK3588S), FriendlyElec NanoPi R6S (RK3588S), ROC-RK3328-CC Renegade (RK3328) and FriendlyElec NanoPi NEO3 Plus (RK3528A), with a modular design for easy addition of new boards.

## File Structure

```
.
├── flake.nix                       # Nix flake with board + variant outputs
├── boot/                           # Minimal bootable board configs
│   ├── e52c-boot.nix               # Radxa E52C (RK3582)
│   ├── rock5a-boot.nix             # Radxa Rock 5A (RK3588S)
│   ├── orange-pi-5-ultra-boot.nix  # Orange Pi 5 Ultra (RK3588)
│   ├── nanopi-r6s-boot.nix         # NanoPi R6S (RK3588S)
│   ├── renegade-boot.nix           # ROC-RK3328-CC (RK3328)
│   ├── nanopi-neo3-plus-boot.nix   # NanoPi NEO3 Plus (RK3528A)
│   └── kernels/                    # Board-specific kernel packages
│       ├── orangepi5ultra/         #   RK3588 kernel + VEPU580/HDMI-RX patches
│       └── nanopineo3plus/         #   RK3528 kernel + board DTS
├── demo/                           # Demo configs (users, network, tools)
├── modules/
│   ├── rockchip-image.nix          # Rockchip support module
│   ├── assemble-monolithic-image.nix # Image assembly function
│   └── make-fat-fs.nix             # FAT32 filesystem builder
├── overlays/
│   └── uboot/                      # U-Boot patches and board additions
└── README.md                       # This file
```

---

## How It Works

### 1. **Flake Structure (`flake.nix`)**

* Provides **board + variant** build targets with automatic cross-compilation support
* Auto-detects build platform (x86\_64 or aarch64) for optimal performance
* Supports explicit cross-compilation and native builds
* Modular design: each board can expose multiple variants (e.g. `boot`, `demo`)

### 2. **Board Configurations**

* Each board has its own config file (`e52c-configuration.nix`, `rock5a-configuration.nix`)
* Imports the `rockchip-image.nix` module
* Defines hardware-specific U-Boot, DTB, console, and image variants
* Board-specific tweaks (networking, packages, users) go here

### 3. **Modules**

* **rockchip-image.nix** → adds UKI boot, GPT partitioning, image variants
* **assemble-monolithic-image.nix** → glues together bootloader + partitions
* **make-fat-fs.nix** → helper to construct FAT32 boot partitions

---

## Supported Boards

| Board         | SoC     | Variants       | Status      |
| ------------- | ------- | -------------- | ----------- |
| Radxa E52C    | RK3582  | `demo`, `boot` | ✅ Supported |
| Radxa Rock 5A | RK3588S | `demo`, `boot` | ✅ Supported |
| Orange Pi 5 Ultra | RK3588  | `demo`, `boot` | ✅ Supported |
| NanoPi R6S    | RK3588S | `demo`, `boot` | ✅ Supported |
| ROC-RK3328-CC Renegade | RK3328 | `demo`, `boot` | ✅ Supported |
| NanoPi NEO3 Plus | RK3528A | `demo`, `boot` | ✅ Supported (USB via Armbian RK3528 backports — mainline USB still WIP) |
| Radxa E25     | RK3568  | TBD            | 🚧 Planned  |
| Radxa Rock 5B | RK3588  | TBD            | 🚧 Planned  |

---

## Building Images

### Quick Start

```bash
# Build the default (demo) image for E52C:
nix build .#e52c

# Build an explicit variant:
nix build .#e52c-demo   # demo image with extra packages
nix build .#e52c-boot   # minimal boot-only image

# Build Rock 5A:
nix build .#rock5a
nix build .#rock5a-demo
nix build .#rock5a-boot

# Build NanoPi NEO3 Plus (RK3528A):
nix build .#nanopineo3plus
nix build .#nanopineo3plus-boot
nix build .#nanopineo3plus-boot-cross   # cross-compiled, fastest on x86_64
```

### Available Build Targets

| Target          | Description                                       |
| --------------- | ------------------------------------------------- |
| `.#e52c`        | Alias → `e52c-demo`                               |
| `.#e52c-demo`   | E52C with demo config (extra packages, dev tools) |
| `.#e52c-boot`   | Minimal E52C boot-only image                      |
| `.#rock5a`      | Alias → `rock5a-demo`                             |
| `.#rock5a-demo` | Rock 5A with demo config                          |
| `.#rock5a-boot` | Minimal Rock 5A boot-only image                   |

---

## Cross-Compilation

Cross vs native is **automatic**:

* On x86\_64 → images are cross-compiled for ARM (`aarch64-linux`)
* On ARM → images build natively

Example:

```bash
# Build E52C on x86_64 (cross)
nix build .#packages.x86_64-linux.e52c

# Build E52C on aarch64 host (native)
nix build .#packages.aarch64-linux.e52c
```

---

## Flashing Images

Same as before:

```bash
# eMMC full image
sudo dd if=result/nixos-rockchip-full.img of=/dev/mmcblk0 bs=1M status=progress sync

# SD card OS-only
sudo dd if=result/nixos-rockchip-os-only.img of=/dev/sdb bs=1M status=progress sync
```

---

## Adding New Boards

1. Create a config file (`myboard-configuration.nix`) that imports `./modules/rockchip-image.nix` and sets `rockchip.*`.
2. Add your board to `flake.nix` in `bootModules` and/or `demoModules`.
3. Add build targets under `packages`:

```nix
myboard-demo = mkImg "myboard" self.demoModules.myboard;
myboard-boot = mkImg "myboard" self.bootModules.myboard;
myboard = mkImg "myboard" self.demoModules.myboard; # alias
```

4. Build:

```bash
nix build .#myboard
nix build .#myboard-demo
nix build .#myboard-boot
```

---

## Using as a flake Dependency

You can import this flake into another project’s `flake.nix` to reuse board builds:

```nix
{
  inputs = {
    nixos-on-arm.url = "github:projectinitiative/nixos-on-arm";
  };

  outputs = { self, nixpkgs, nixos-on-arm, ... }:
  let
    system = "x86_64-linux"; # or aarch64-linux
  in {
    packages.${system}.my-custom-build =
      nixos-on-arm.packages.${system}.e52c-demo;
  };
}
```

Then build with:

```bash
nix build .#my-custom-build
```

This way you can layer your own configuration on top while reusing the Rockchip base logic.

---

## Using as a config Dependency

Using in Another Configuration

You can also import the board base configs into your own NixOS configuration.
The flake provides reusable module sets under demoModules.<board> and bootModules.<board>.

Example: use the Rock5A demo setup inside your own config:

{ inputs, ... }:

{
  imports =
    inputs.nixos-on-arm.demoModules.rock5a
    ++ [
      ./my-networking.nix
      ./users.nix
    ];
}

Or, for a minimal boot-only base:

{
  imports =
    inputs.nixos-on-arm.bootModules.e52c
    ++ [
      ./my-services.nix
    ];
}

This way, you can treat the board setup as a foundation, while layering on your own modules and configs.

---

## Building Strategy (Hybrid vs. Full Cross-Compilation)

By default, this project uses a **Hybrid Building Approach** when building on `x86_64` for `aarch64`. 

### 1. **Hybrid Mode (Default)**
*   **System Binaries**: Evaluated as native `aarch64-linux` (pulls from official NixOS cache via QEMU for small tasks).
*   **Image Assembly**: Uses native `x86_64` host tools (`sfdisk`, `mtools`, `truncate`, `dd`).
*   **Benefit**: Fastest overall build. You get cache hits for the standard NixOS system while keeping disk-intensive image creation native and reliable.

### 2. **Kernel-Only Cross-Compilation (Current Best Practice)**
*  **Kernel**: Cross-compiled from `x86_64` → `aarch64` via `linuxPackagesCross` (fast, avoids QEMU for the kernel).
*  **Everything else**: Native `aarch64-linux`, pulled from official NixOS cache.
*  **Benefit**: Avoids the 6-hour QEMU kernel build without rebuilding the entire system. This is what `nix build .#e52c-boot-cross` does.

### 3. **Full Cross-Compilation (Slow initial, cached after)**
*   **System Binaries**: Formally cross-compiled from `x86_64` to `aarch64`.
*   **Image Assembly**: Uses native `x86_64` host tools.
*   **Benefit**: Every package cross-compiled once, cached forever. Good for CI pipelines.
*   **Downside**: First build rebuilds everything from source (different derivation hashes than official cache).

### Future Exploration: Content-Addressed Fallback

Nix's content-addressed derivations (CA) are an experimental feature where the output hash is derived from the **content**, not the build inputs. This would allow:

- Evaluate as full cross-compilation (all derivations use `aarch64-unknown-linux-gnu-gcc`)
- If the cross-compiled output is byte-for-byte identical to a cached native binary, Nix skips the build
- If not (e.g., a package that inlines `__DATE__` or has target-specific code), it builds from source

This gives the "try native cache first, fall back to cross-compile" behavior, but with a clean architecture. It requires:

1. Enabling `__contentAddressed` on the relevant derivations
2. Changes in nixpkgs to mark packages as CA
3. A CI pipeline that builds cross packages and seeds the cache

For now, the kernel-only cross approach (`*-boot-cross`) is the best tradeoff for individual developers. Full cross-compilation with CA is worth revisiting when Nix's CA support matures.

### Consuming the Cross-Compiled Kernel

Other flakes can use the cross-compiled kernel directly via the exported `linuxPackagesCross` output:

```nix
{
  inputs.nixos-on-arm.url = "github:kylepzak/nixos-on-arm";

  outputs = { self, nixpkgs, nixos-on-arm, ... }: {
    nixosConfigurations.myboard = nixpkgs.lib.nixosSystem {
      modules = [
        ({ pkgs, lib, ... }: {
          nixpkgs.hostPlatform = "aarch64-linux";
          # Cross-compiled kernel (x86_64 → aarch64), rest from cache
          boot.kernelPackages = lib.mkForce nixos-on-arm.linuxPackagesCross.x86_64-linux;
        })
      ];
    };
  };
}
```

Or use the pre-built configs directly:

```bash
nix build 'github:kylepzak/nixos-on-arm#e52c-boot-cross'
```

All `*-boot-cross` and `*-demo-cross` variants are available in both `packages` and `nixosConfigurations` outputs.

### How to Switch

To switch to **Full Cross-Compilation**, modify `flake.nix` in the `mkBoardConfiguration` function:

```nix
# Edit flake.nix:
nixpkgs.lib.nixosSystem {
  modules = modules ++ [
    ({ pkgs, ... }: {
      # ...
      nixpkgs.buildPlatform = buildSystem; # <--- ADD THIS LINE
      nixpkgs.hostPlatform = boards.${board}.hostPlatform;
      # ...
    })
  ];
}
```

Adding `nixpkgs.buildPlatform = buildSystem;` triggers the formal cross-compiler (full system rebuild, slow initially). Removing it (default) restores Hybrid/Emulated mode with only the kernel cross-compiled.

---

* **🚀 Cross-Platform**: Build from x86\_64 or native ARM
* **🎯 Variant System**: Boot-only vs demo images per board
* **📦 UKI Boot**: Unified kernel image booting
* **🛡️ GPT Layout**: Proper GPT partitioning
* **⚡ Hardware Support**: Rockchip-specific drivers & firmware
* **🔄 Reproducible**: Fully declarative with Nix flakes

---

## Surface Laptop Ultra (NVIDIA N1X)

NixOS hardware-enablement for the Microsoft Surface Laptop Ultra (NVIDIA
"RTX Spark" N1X, GB10 family, aarch64) — kernels, out-of-tree modules, and
quirk wiring. No image builder here: it is a real laptop booted via GRUB.

**Consumption** (from a host flake, e.g. dotfiles):

```nix
# flake.nix
inputs.nixos-on-arm.url = "github:ProjectInitiative/nixos-on-arm";

# host module
{
  imports = [ inputs.nixos-on-arm.nixosModules.surface-laptop-ultra ];
  hardware.surface-laptop-ultra = {
    enable = true;
    # kernelPackages defaults to pkgs.linuxPackages_latest (linux 7.x);
    # cameraFirmware = <path to nvCCU.img>;  # extract from Windows partition
  };
}
```

**What it wires** (all sources pinned in `packages/surface-ultra/surface-ultra-sources.nix`):

| Piece | Purpose |
|---|---|
| Kernel patches 0001-0005 | SAM EC UART clock (52 MHz), SSAM registry, touchpad palm rejection, SoundWire machine table |
| `n1x-carveout` | memmap for the EFI-hidden GPU carveout — must load before `nvidia` |
| `n1x-sdw-pads` | SoundWire GPIO66/67 8 mA pad drive — must load before `soundwire_mtk` |
| `surface-ultra-ssam-helper` | stock SSAM drivers + UART clock/client modules (update-resilient path) |
| `surface-ultra-camera` | MT8991 ISP modules (OV02C10 + VD55G1); needs `nvCCU.img` firmware |
| `n1x-thermald` | skin ≤ 45 °C via CPU freq capping (Windows MPTF parity) |
| `surface-ultra-tools` | touchpad PTP rebind, eDP/keyboard backlights, SoundWire settle |
| `n1x-power-button` | power button (MSHW0040 pin 46 → KEY_POWER; ignores floating 40/41) |
| `n1x-spi-hid` | HID-over-SPI sensor hub → TCS3430 ambient light sensor (IIO `als`) |
| `surface-ultra-audio-jack` | RT721 SDCA jack codec backport from v7.4-rc1 (7.3 kernels) |
| `n1x-sapd-lps0` | Experimental Modern Standby \_SB.SAPD _DSM sequence (off by default) |
| `n1x-wake-timer` | spare GTDT timer wakes every two hours; sleep hook re-suspends if lid state is unchanged |
| `n1x-thermal-ssdt` | \_TZ.NXTJ SoC-Tj safety-net SSDT via acpi_configfs |
| `surface-ultra-backlight` | eDP backlight + automatic brightness (als lux→nits curve) |
| `nvidia-n1x` | NVIDIA 620.85.02 (aarch64 userspace + open modules; omarchy patches 0003-0007, 0009-0011) |

GRUB (Limine resets the Project Mu firmware), proven kernel cmdline
(`acpi_osi=!`, gpio_keys blacklist, s2idle), udev/hwdb/libinput quirks, and
load-order modprobe softdeps are all set by the module.

References: [teo-casares' gist](https://gist.github.com/teo-casares/8b64949638e1952602a7f435bb34d5b8)
(full porting write-up), [ikegam/surface-ultra-camera](https://github.com/ikegam/surface-ultra-camera),
[ikegam/surface-ultra-misc](https://github.com/ikegam/surface-ultra-misc),
[NVIDIA carveout tracker](https://github.com/NVIDIA/open-gpu-kernel-modules/issues/1521),
[NVIDIA GB20B suspend issue #1577](https://github.com/NVIDIA/open-gpu-kernel-modules/issues/1577),
[latest omarchy-pkgs NVIDIA patch set](https://github.com/omacom/omarchy-pkgs/commit/c43e20d049889de9fbd0b720bf60e7b6bfdf98f5).

Kernel: vanilla 7.3.8 (nixpkgs `linuxPackages_7_3` version-bumped in-module) +
the SLU patchset; do NOT jump to 7.4 (nvidia-open breakage). The two-hour
s2idle reset mitigation is a GTDT timer plus systemd sleep hook, not an RTC
alarm or a fix for the underlying reset. The Micron 4600 NVMe quirk is
configurable and should only be enabled after verifying the installed SSD's
PCI vendor/device IDs.

Windows-parity checklist (validate after bare-metal boot):
[docs/surface-ultra/windows-parity.md](docs/surface-ultra/windows-parity.md)

Ad-hoc package builds: `nix build .#packages.aarch64-linux.surface-ultra-all`.
