# Surface Laptop Ultra (N1X) — Windows-parity checklist

Deferred until bare-metal boot: none of this can be validated inside WSL.
After the dual-boot install, walk this list top-to-bottom and update the
status markers. Status: **[x]** wired in this repo · **[ ]** not wired yet ·
**[?]** unknown / needs on-hardware investigation.

## Display

### Auto brightness (ambient light)
- Windows: TCS3430 lux → nits curve, smooth fade, proximity-assisted.
- Current: `surface-ultra-backlight` (n1x-edp-backlight + ikegam auto patch)
  follows the Windows lux→nits curve from the IIO `als` sensor exposed by
  `n1x-spi-hid`; brightness keys add an offset, `auto` file disables. **[x]**
- Validate: `cat /sys/bus/iio/devices/*/name` → `tcs3430`; cover/uncover the
  sensor and watch `brightnessctl -l` / the uleds device change.

### Proximity behaviour (speakerphone / approach)
- Windows: panel dims/locks near-face during calls (human-presence detection).
- Current: nothing wired. The TCS3430 is a plain ALS — Windows likely fuses it
  with another sensor. **[?]**
- Validate: dump the SCP sensor hub HID reports (`als/scp-peek.py` from
  surface-ultra-misc) while on a call in Windows; look for a presence channel.

### Color profiles / HDR / color correction
- Windows: ICC profiles, Dolby Vision / HDR calibration, per-app color
  (Windows Advanced Color).
- Current: nothing wired; GNOME color management works generically but no
  panel-specific ICC or HDR toggle exists for the NVIDIA eDP path. **[ ]**
- Validate: `gnome-control-center color` on a fresh boot; HDR probe via
  `wlr-screencopy`-free path: `kscreen-doctor -o` (or mutter logs) for
  HDR metadata support on `card1-eDP-1`.

## Sleep & power

### Fast sleep/wake (Modern Standby parity)
- Windows: s2idle entry <~1 s, exit <~1 s, 13 W-ish hot-sleep drain.
- Current: `mem_sleep_default=s2idle`, NVMe `1344:5428:simple_suspend` quirk,
  `NVreg_EnableS0ixPowerManagement=1` + kernel suspend notifiers,
  `nvidia-suspend/resume` services masked, `n1x-sapd-lps0` (SAPD _DSM
  sequence), lid-wakeup hook. **[x]**
- Validate: `sudo journalctl -b -u systemd-suspend` + `perf` the entry;
  measure drain over 30 min suspended (`/sys/class/power_supply/BAT1/
  energy_now` before/after). Target: wake in <2 s, drain <1.5 %/30 min.

### Battery / smart charging
- Windows: charge limiting ("Smart charging" caps at 80 %).
- Current: SSAM battery client exposes BAT1; no charge-limit control. **[ ]**
- Validate: check SSAM instance surface (`ls /sys/bus/surface_aggregator/devices/`)
  for a charge-limit-capable subsystem.

### Thermal (skin temp + fan)
- Windows: MPTF keeps skin ≤ 45 °C, EC-owned fan curves.
- Current: `n1x-thermald` (55 W/42.5 W budget + PI loop) + `\_/TZ.NXTJ`
  safety-net SSDT. **[x]**
- Validate: `sensors` (surface_thermal temps, fan RPM) under sustained load.

## Input

### Palm rejection
- Windows: hardware-assisted confidence reporting.
- Current: kernel patch 0004 (`MT_CLS_WIN_8`) + libinput pressure-axis
  stripping. **[x]**
- Validate: `libinput debug-events` while palm-resting during touch.

### Haptics (touchpad)
- Windows: ELAN haptic pad with tunable click feel (Settings → Touchpad).
- Current: nothing wired — no Linux driver surface for the actuator known. **[?]**
- Validate: dump HID feature reports of MSHW0734; check for haptic
  output/feature usages.

## Audio
- Speakers/jack/mic: RT1320 amps (UCM, gain capped −9 dB) + RT721 jack codec
  (out-of-tree backport). **[x]** — validate `wpctl status`, all four endpoints.
- Mic mute LED / privacy LED: **[?]**

## Camera & presence
- Front (OV02C10) + IR (VD55G1) via `surface-ultra-camera` + nvCCU.img.
  **[x]** (needs firmware extracted from Windows partition)
- Windows Hello face-auth parity: evaluate visage/libcamera on the IR node. **[ ]**
- Camera privacy LED/shutter behavior: **[?]**

## Connectivity
- Wi-Fi MT7925 + BT: in-kernel (MT7925E/MT7925U/BT_MTK). **[x]** — validate
  `iw dev` + `bluetoothctl list`; compare Wi-Fi power-save defaults vs Windows.
- USB4 dock display/hotplug: omarchy nvidia patches 0004–0007 + USB4 runtime
  PM udev rule. **[x]** — validate monitor hotplug through the dock.

## Keyboard
- Backlight: `surface-kbd-backlight` (uleds). **[x]**
- Fn/media keys, key repeat (500 ms): udev rule + compositor config. **[x]**
- Caps Lock LED unlinked (I2C lag fix): udev rule. **[x]**

## Firmware / dual-boot
- UEFI 7.3.0 on the machine — **below the 8.29+ recommended for this port**;
  run Windows Update (UEFI/EC) BEFORE the Linux install. **[ ]**
- Future UEFI/EC updates must go through the Windows side (no fwupd LVFS
  Surface N1X payload known). Keep the GRUB Windows entry functional. **[x]**
