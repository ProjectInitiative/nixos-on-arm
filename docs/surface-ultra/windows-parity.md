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
- Current: `mem_sleep_default=s2idle`, NVIDIA S0ix + kernel suspend
  notifiers, `nvidia-suspend/resume` services masked, and the optional NVMe
  `simple_suspend` quirk (only for a verified matching SSD). `n1x-wake-timer`
  arms a spare GTDT timer every two hours; its sleep hook re-suspends after a
  timer wake if the lid state is unchanged. This is a workaround for the
  documented SoC reset after very long s2idle sleeps, not an RTC alarm or a
  root-cause fix. `n1x-sapd-lps0` is experimental and off by default. **[x]**
- Validate: first test the hook with a short `wakeTimerPeriod`, then verify
  automatic re-suspend and lid-open cancellation; finally test a long sleep
  and inspect `/var/log/n1x-sleep.log` plus `journalctl -b -u systemd-suspend`.
  Measure drain over 30 min suspended (`/sys/class/power_supply/BAT1/
  energy_now` before/after). Target: wake in <2 s, drain <1.5 %/30 min.

### Battery / smart charging
- Windows: "Smart charging" caps at ~80 %, and adaptive charge-rate
  management (slow trickle overnight / fast before typical unplugs) —
  learned-usage behaviour, similar to macOS Optimized Battery Charging.
- Current: SSAM battery client exposes BAT1; no charge-limit control wired.
  **[ ]**
- Linux route (post-boot):
  1. Probe the SSAM EC for a charge-limit subsystem:
     `ls /sys/bus/surface_aggregator/devices/` + dump battery client
     sysfs — linux-surface's SAM drivers expose
     `charge_control_start_threshold`/`_end_threshold` for some Surface
     generations; if the SLU EC (fw 6.68.102-era) supports it, it shows in
     `/sys/class/power_supply/BAT1/`.
  2. If exposed: UPower ≥ 1.90 + GNOME 47+ honour
     `charge_control_end_threshold` (Power Settings → Battery → "Maximize
     charge"). Wire = nothing; just verify.
  3. If NOT exposed: extend `n1x_ssam_clients` with an EC charge-limit
     client (reverse the SAM command from the Windows
     `surfacebatteryminiport`/`surfacebatteryclient` drivers — the
     DriverStore copies we already have are the reference), and ship an
     `n1x-charge-daemon` (stdlib Python, same shape as `n1x-thermald`):
     cap at 80 % by default, raise to 100 % when `upower` reports an
     imminent AC-unplug pattern (or on demand), trickle overnight.
- Validate: charge to cap while plugged; `upower -d` shows state;
  thresholds survive reboot.

### Adaptive charge-rate / usage learning
- Windows: learns wake/unplug patterns; pre-heats or slows charging
  accordingly.
- Current: nothing. **[ ]**
- Linux route: the EC owns charge rate directly (we don't control the
  current profile from Linux today). Practical parity = the daemon above
  adjusting the *cap* on a schedule learned from `upower` history
  (e.g. keep 100 % readiness only shortly before typical unplugs).
  Mark as polish-tier; do the simple cap first.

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
- Windows Hello face-auth parity (the recogniser): evaluate
  visage/libcamera on the IR node post-boot (gnome-shell
  `org.gnome.settings-daemon.plugins.shutdown`-style PAM integration via
  `pam_python`/`visage` module). **[ ]**
- Windows Hello animation polish (the friendly blob/ring while
  recognising): GNOME shows nothing by default. Route: small gnome-shell
  extension listening to the PAM/auth state (or a `greetd`+regreet setup
  with a themed greeter) that renders the ring/checkmark animation during
  face-auth. Pure userspace polish — no driver dependency; do it after
  visage works. **[ ]**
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
