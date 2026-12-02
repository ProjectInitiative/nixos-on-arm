# Surface Laptop Ultra — Windows extraction punch list

Live from WSL at `/mnt/c/Windows/System32/DriverStore/FileRepository/` —
re-run these whenever Windows Update lands new drivers (boot Windows, update,
boot WSL, re-extract, re-hash). Last extraction: **2026-12-02, UEFI 8.29.0**.

> **Rule**: firmware blobs are NVIDIA/Realtek property — they live in
> `sops` secrets (host-level), NOT in the public nixos-on-arm repo.
> The repo carries the *procedure* + expected hashes only.

## Status

| Item | Source (Windows) | Dest (Linux) | Status |
|---|---|---|---|
| Camera CCU firmware | `nvccu.inf_arm64_*/nvCCU.img` (newest = `4167772b`) | `/lib/firmware/nvidia/n1x/nvCCU.img` | ✅ extracted `5aa70e7d…`, wired via `cameraFirmware` option |
| NPU SROOT firmware ×2 | carve from **pinned NVIDIA 617.42 KMD** `nvlddmkm.sys` (RVA 0x1405800 / 0x13f5040, 67508 B each) | `/lib/firmware/nvidia/n1x/sroot-v{0,1}.bin` | ✅ extracted + hash-verified (`0f16911c…`, `6b1e8192…`) |
| NPU cuDLA frontend | NVIDIA CUDA redist `libcudla-linux-sbsa-13.4.92` | `libnvcudla.so` backend dep | ✅ downloaded (public URL — no Windows needed) |
| NPU t254 compiler | TensorRT 11.4 arm64 deb (`libnvdla_compiler.so`) | compiler backend | ✅ downloaded (public URL) |
| NPU ONNX demo models | ONNX Model Zoo (public) | demo inputs | ✅ downloaded |
| Audio DSP (HiFi) firmware | `nvadsp.inf_arm64_*/hifi{1,5_a,5_b}_cose_sign_image.bin` | TBU — for future MT8901 AFE audio work | ✅ extracted (2 driver versions; newer `b8bc4a3a`) |
| Dolby/RTK SDCA tuning XMLs | `dax3_ext_rtk_nv.inf_arm64_*/SOUNDWIRE_SDCAFUNCTION_*.xml`, `operator_settings*.xml`, `Speaker_*.xml` | TBU — reference for UCM/tuning work (RT1320 FUNC_1320, RT721 FUNC_0721) | ✅ extracted |
| Kernel driver sources | community (nixos-on-arm pins) | — | ✅ all packaged (see packages/surface-ultra/) |
| NPU kernel driver | github.com/johannhartmann/n1x-npu-linux (GPL-2.0) | `packages/surface-ultra/n1x-npu/` | ⬜ TODO post-first-boot: package module + firmware + compiler |
| Windows `nvdla_compiler.dll` | TensorRT Windows ARM64 install | optional — only for the Windows-side compile path; Linux path uses the `.so` | ⬜ optional (not present on this machine — not needed) |

## Re-extraction procedure (periodic, ~5 min)

1. Boot Windows; run Windows Update (incl. "System Hardware Update");
   note new UEFI version in the registry (`HKLM\HARDWARE\DESCRIPTION\System\BIOS`).
2. Boot back into WSL, then:
   - Camera: `cp "$(ls -d /mnt/c/Windows/System32/DriverStore/FileRepository/nvccu.inf_arm64_* | sort | tail -1)/nvCCU.img" extracted/nvCCU.img && sha256sum extracted/nvCCU.img`
   - Audio DSP: `cp /mnt/c/Windows/System32/DriverStore/FileRepository/nvadsp.inf_arm64_*/hifi*_cose_sign_image.bin extracted/audio-dsp/` (keep the newest dir's set)
   - Dolby tuning: `cp /mnt/c/Windows/System32/DriverStore/FileRepository/dax3_ext_rtk_nv.inf_arm64_*/{SOUNDWIRE_SDCAFUNCTION_*.xml,operator_settings*.xml} extracted/audio/`
   - NPU SROOT (only if the NVIDIA driver version changed): download the
     matching RTX Spark ARM64 driver from
     `https://us.download.nvidia.com/Windows/<ver>/<ver>-rtx-spark-notebook-win11-arm64-international-whql.exe`,
     check `johannhartmann/n1x-npu-linux` `scripts/prepare_inputs.py` for the
     new KMD SHA-256 + RVA pins, extract `Display.Driver/nvlddmkm.sys` with
     7z, and run `python3 scripts/prepare_inputs.py --extract-firmware`.
3. Update the hash table below; import new blobs into sops
   (`sops -i -r` against the surface-ultra host key); commit.

## Hash ledger (2026-12-02, UEFI 8.29.0, NVIDIA Windows driver 620.x era)

- `nvCCU.img` → `5aa70e7d4c585c0fa9b7d0ad7ca707fc3a2de6739dd586b85b8b9351d793aa1e`
- `sroot-v0.bin` → `0f16911cced7bb95773da5aff9d9a44dfd1b1a11f3c560ee698a5c99310ff2c4`
- `sroot-v1.bin` → `6b1e8192fc1e61944e9b2a84251b7d18f305025ffb2cfa1de8677f8f98b59ad4`
- KMD pin used: NVIDIA 617.42 RTX Spark ARM64
  (`425a75f54655ddcc8ee6859cec49bc431a17ef18094daaf59f205b159fb6e2bd`, exe;
  `73b3187cdf84c0306df78595e49626d096e84dfc1e6356543db57b145007f987`, nvlddmkm.sys)
- audio-dsp: hifi1 `65c5f069…` (new: 129058 B), hifi5_a `cf0fa966…` (440090 B),
  hifi5_b `80badcd8…` (133994 B) — from `nvadsp.inf_arm64_b8bc4a3a`
  (superseded set from `nvadsp.inf_arm64_082916ae`: hifi1 `65c5f069…`
  smaller variants — kept only newest)
- Dolby/RTK: FUNC_1320 `fb9c4bcc…`, FUNC_0721 `08bed805…`,
  operator_settings `050e68fa…`, Speaker_Atmos `a9294fd9…`

## Notes

- SROOT RVAs are version-pinned: when NVIDIA ships a new Windows ARM64
  driver, the n1x-npu-linux repo must publish new pins (watch its
  scripts/prepare_inputs.py) — do NOT guess offsets.
- The camera CCU image is a multi-SoC container; the mt8991 slice is used
  at load time by `surface_ccu_boot`.
- `nv_surface_woa.inf_arm64_*` dirs hold the GPU WOA driver (GSP/cubins) —
  NOT needed on Linux (nvidia-open builds from source + GSP from the .run).
