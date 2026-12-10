# Research: Firmware palm detection on Elan 04F3:3358 (Surface Laptop Ultra, MSPT touchpad)

Date: 2026 research run. Question: what feature report must Linux send so the firmware
reports palm/Confidence on the 04F3:3358 I2C-HID touchpad?

## Summary

**No palm-enabling feature report exists and none needs to be sent.** The Windows
Precision Touchpad (MSPT) spec defines Confidence (Digitizers usage 0x0D/0x47) as a
mandatory, firmware-computed input bit with no host-side enable; the only MSPT feature
reports are Device Capabilities (Contact Count Max + Button Type), the PTPHQA
certification blob, optional Latency Mode, and the Configuration-TLC Input Mode /
Surface-Button switches — all of which hid-multitouch already GETs/SETs. The reason this
pad's palms showed up as fingers on Linux is a descriptor quirk (PTPHQA blob declared on
the wrong usage page / wrong size), which mis-groups the device into generic
`HID_GROUP_MULTITOUCH` so hid-multitouch ignores Confidence. An LKML patch posted
2026-10-18 for exactly this device (same SKU) fixes it with a `MT_CLS_WIN_8` table entry
matching `HID_GROUP_MULTITOUCH`, and the author reports **"the touchpad reports
MT_TOOL_PALM for palm contacts"** on hardware after that hunk — i.e. the firmware
already emits Confidence and no SetFeature is required.

---

## Findings

### (a) MSPT feature reports: the complete list (and the absence of a palm report)

1. **Claim:** The MSPT touchpad TLC defines exactly these feature reports: Device
   Capabilities (GET: Contact Count Maximum `0x0D/0x55` 4-bit + Button Type `0x0D/0x59`
   4-bit; sample report ID `REPORTID_MAX_COUNT`), Device Certification Status (GET:
   vendor page `0xFF`, usage `0xC5`, 256 bytes; optional segmented variant via usages
   `0xC6`/`0xC7`, 32-byte segments), optional Latency Mode (SET/GET: `0x0D/0x60`,
   0 = normal, 1 = high), and the Configuration TLC (`0x0D/0x0E`) features Input Mode
   (`0x0D/0x52`, 8-bit, sample ID `REPORTID_FEATURE`) and Surface Switch (`0x0D/0x57`) +
   Button Switch (`0x0D/0x58`) bits (sample ID `REPORTID_FUNCTION_SWITCH`). Optional
   extras: Button Press Threshold (`0x0D/0xB0`, 2-bit, grams 110–190) and Haptic
   Intensity (Haptics page `0x0E/0x23`). **There is no palm-detection/confidence-enable
   feature report anywhere in the spec.**
   **Sources:**
   https://learn.microsoft.com/en-us/windows-hardware/design/component-guidelines/touchpad-windows-precision-touchpad-collection
   and https://learn.microsoft.com/en-us/windows-hardware/design/component-guidelines/touchpad-sample-report-descriptors
   **Support:** direct evidence (full page text fetched). **Confidence:** high.

2. **Claim:** Confidence is firmware-autonomous. Spec wording: Confidence is
   "Mandatory"; "Set when a contact is too large to be a finger"; "device should not
   hide any contacts in firmware processing, but should forward all contacts to the
   host, and indicate the confidence"; the host uses confidence to track the contact as
   accidental. HLK test `Test.Confidence.json`: place a 27–29 mm contact ≥5 s; the
   device must clear the confidence bit within 50 ms of contact reporting and keep it
   cleared for the contact lifetime (error "[30] confidence bit set too long").
   Windows 11 24H2 adds: a contact may transition freely between confident and
   non-confident, each segment treated as an independent contact lifetime.
   **Sources:** MSPT Collection page + Confidence Reporting test
   (https://learn.microsoft.com/en-us/windows-hardware/design/component-guidelines/touchpad-confidence-reporting).
   **Support:** direct evidence. **Confidence:** high.

3. **Claim:** Send timing in the spec: Capabilities and Certification feature reports
   "can be requested at any time after reading the report descriptor" (GETs, no init
   requirement); Latency Mode is SET by the host to trade latency for power.
   **Source:** MSPT Collection page. **Support:** direct evidence. **Confidence:** high.

4. **Claim:** What hid-multitouch already sends on kernel 7.x (drivers/hid/hid-multitouch.c):
   at probe, `mt_feature_mapping()` GETs the feature reports containing
   `HID_DG_CONTACTMAX`, `HID_DG_BUTTONTYPE`, and the Win8 blob (usage `0xff0000c5`,
   fetched once, comment "Retrieve the Win8 blob once to enable some devices") via
   `mt_get_feature()`; on probe/resume it SETs the Input Mode feature
   (`MT_INPUTMODE_TOUCHPAD = 0x03`, the "provide control of touchpad input mode"
   fixes from 2015, e.g. stable commit 9abebedb era); suspend/resume manage Latency
   Mode (`HID_LATENCY_NORMAL = 0` / `HID_LATENCY_HIGH = 1`; class quirk
   `MT_QUIRK_KEEP_LATENCY_ON_CLOSE` exists for devices that must not be switched).
   **Sources:**
   https://raw.githubusercontent.com/torvalds/linux/master/drivers/hid/hid-multitouch.c
   (verified code: `mt_get_feature`, `mt_feature_mapping`, enums/quirk list);
   https://www.spinics.net/lists/linux-input/msg70841.html (Input Mode on resume).
   **Support:** direct evidence for the feature mapping/probe code (fetched source);
   interpretation for exact resume ordering (resume code portion not in fetched excerpt).
   **Confidence:** high for probe GETs and Input Mode; medium for latency-mode send timing.

### (b) The actual root cause on 04F3:3358 — and the tested fix

5. **Claim:** An LKML patch exists for exactly this machine: Teo Casares,
   "[PATCH] HID: multitouch: use Win8 class for ELAN 04F3:3358 (Surface Laptop Ultra)",
   2026-10-18. Root cause: "The Surface Laptop Ultra touchpad declares its PTPHQA blob
   on the Digitizers usage page (0x000d00c5) instead of the vendor page (0xff0000c5),
   so it is not detected as a Win8 device and gets the generic class, which ignores
   Confidence. Palms are then reported as fingers." Descriptor excerpt (MSHW0734,
   1129 bytes): vendor page `06 00 ff` at offset 836, Digitizers page at 839, and at
   offset 1060: `85 06` (Report ID 6), `09 c5`, 256-byte FEATURE. The fix adds
   `{ .driver_data = MT_CLS_WIN_8, HID_DEVICE(BUS_I2C, HID_GROUP_MULTITOUCH,
   USB_VENDOR_ID_ELAN, 0x3358) }` to `mt_devices[]`, matching `HID_GROUP_MULTITOUCH`
   on purpose ("if the firmware is ever fixed, the generic Win8 entry takes over").
   **Tested result:** "Tested on a Surface Laptop Ultra running 7.2.8 with the same
   hunk: the touchpad reports MT_TOOL_PALM for palm contacts, and clicks, click-and-drag
   and long stationary contacts behave as before. ... Haptics are unaffected: the
   descriptor has no Auto Trigger usage." No palm feature report is involved.
   **Sources:** https://lkml.iu.edu/2610.2/05359.html (patch, fetched in full).
   **Support:** direct evidence. **Confidence:** high.

6. **Claim:** Same author's machine writeup (Omarchy discussion #15885, 2026-10-18)
   confirms on this SKU: touchpad `MSHW0734` ELAN `04F3:3358`; "no palm rejection" was
   caused by "its PTPHQA blob (usage 0xff0000c5) is 4 bytes instead of 256, so hid-core
   groups it as generic multitouch and hid-multitouch never maps Confidence →
   MT_TOOL_PALM"; fixed by `n1x-touchpad-ptp.service` which does a dynamic-id add
   (`echo "18 04f3 3358 12" > .../new_id`, 18 = `MT_CLS_WIN_8`) + rebind; upstream
   recommendation = device-table entry. Also: pressure axis is unreliable on this pad
   (advertised 0–2048, real fingers ~1–40), so the libinput quirk
   `/etc/libinput/local-overrides.quirks` removes `ABS_MT_PRESSURE`/`ABS_PRESSURE`
   (`MatchVendor=0x04F3 MatchProduct=0x3358`), with `INPUT_PROP_PRESSUREPAD`
   (as upstream uses for Elan `04F3:3355`) named as the better upstream candidate.
   **Source:** https://github.com/omacom/omarchy/discussions/15885 (fetched in full).
   **Support:** direct evidence. **Confidence:** high.

### (c) hid-multitouch confidence → MT_TOOL_PALM mechanics (kernel 7.x)

7. **Claim:** `MT_CLS_WIN_8` does not set `MT_QUIRK_CONFIDENCE` statically; it is set
   dynamically in `mt_touch_input_mapping()` when the `HID_DG_CONFIDENCE` usage is
   mapped and the class is in the Win8 family (`MT_CLS_WIN_8`,
   `MT_CLS_WIN_8_FORCE_MULTI_INPUT`, `MT_CLS_WIN_8_FORCE_MULTI_INPUT_NSMU`,
   `MT_CLS_WIN_8_DISABLE_WAKEUP`, `MT_CLS_WIN_8_KEEP_LATENCY_ON_CLOSE`) and the
   application is `HID_DG_TOUCHPAD`/`HID_DG_TOUCHSCREEN`. When set, the driver also
   calls `input_set_abs_params(ABS_MT_TOOL_TYPE, MT_TOOL_FINGER, MT_TOOL_PALM)`. In
   `mt_process_slot()`, a contact with confidence clear is reported as `MT_TOOL_PALM`
   (tool = PALM instead of FINGER; palm contacts still release slots via
   `mt_release_pending_palms()`), instead of the pre-2018 behavior of dropping the
   contact (which caused accidental clicks).
   **Sources:**
   https://raw.githubusercontent.com/torvalds/linux/master/drivers/hid/hid-multitouch.c
   (fetched; `case HID_DG_CONFIDENCE:` block verified verbatim); merged 2018 series
   https://lkml.iu.edu/1807.1/05380.html (v4 diff by Dmitry Torokhov/Benjamin
   Tissoires showing the `mt_process_slot` change). **Support:** direct evidence.
   **Confidence:** high.

8. **Claim:** Known historical causes of "confidence ignored": (a) device not in a Win8
   class (the 04F3:3358 case); (b) regression from commit 40d5bb8 ("HID: multitouch:
   enable multi-input as a quirk for some devices") switching pads to
   `MT_CLS_WIN_8_FORCE_MULTI_INPUT`, fixed by commit 794c613 (Kai-Heng Feng /
   bentiss: "Apply MT_QUIRK_CONFIDENCE quirk for multi-input devices", cc: stable);
   (c) pre-2016 kernels lacking `MT_QUIRK_CONFIDENCE` entirely (commit 6dd2e27,
   2016-06-23, "HID: multitouch: enable palm rejection for Windows Precision
   Touchpad"). No known kernel-side or firmware-side "enable palm detection" SetFeature
   appears in any of these threads.
   **Sources:**
   https://github.com/jannau/linux/commit/794c613383433ffc4fceec8eaa081b9f1962e287
   https://github.com/torvalds/linux/commit/6dd2e27a103d716921cc4a1a96a9adc0a8e3ab57
   https://lkml.iu.edu/1807.1/05380.html  **Support:** direct evidence (commit text
   fetched for 6dd2e27 summary, 794c613, and the v4 series). **Confidence:** high.

### (d) Prior art list (one-line verdicts)

- LKML [PATCH] HID: multitouch: use Win8 class for ELAN 04F3:3358 (Surface Laptop
  Ultra), Teo Casares, 2026-10-18 — https://lkml.iu.edu/2610.2/05359.html — **the**
  prior art: same device/SKU, descriptor-level root cause, hardware-tested fix, no
  feature report involved.
- Omarchy #15885 (same author, full machine writeup) —
  https://github.com/omacom/omarchy/discussions/15885 — confirms firmware reports
  Confidence (measured "Confidence = 1 in 1,602 of 1,733 reports" in raw capture) and
  documents the runtime dynamic-id workaround (`18 04f3 3358 12`) plus the libinput
  pressure quirk.
- torvalds 6dd2e27 (2016) MT_QUIRK_CONFIDENCE —
  https://github.com/torvalds/linux/commit/6dd2e27a103d716921cc4a1a96a9adc0a8e3ab57 —
  establishes that Confidence handling needs no host-initiated enable.
- jannau/linux 794c613 (Kai-Heng Feng) —
  https://github.com/jannau/linux/commit/794c613383433ffc4fceec8eaa081b9f1962e287 —
  palm ejection regression class: wrong mt_class, not a missing SetFeature.
- Dmitry/Benjamin 2018 v4 series (LKML 1807.1/05380) — merged MT_TOOL_PALM reporting
  semantics: report palms as a tool type, don't drop contacts.
- Commit 40d5bb8 "enable multi-input as a quirk" — the class-switch regression that
  794c613 fixed; cautionary tale for which class name your table entry uses.
- ChromiumOS `driver/touchpad_elan.c:735` —
  https://source.chromium.org/chromiumos/chromiumos/codesearch/+/main:src/platform/ec/driver/touchpad_elan.c;l=735
  — Elan palm logic exists in EC firmware context (different bus/protocol); weak
  relevance to the HID path, cited only as evidence Elan computes palm in firmware.
- Barton George / Dell XPS 13 (2015) "Touchpad Palm Detection – the 'confidence'
  feature" — https://bartongeorge.io/2015/10/05/touchpad-palm-detection-the-confidence-feature/
  — secondary corroboration that Confidence is an MSPT firmware feature (quotes the
  25 mm rule).
- linuxtouchpad.org docs — https://linuxtouchpad.org/docs/ — general context only.

### (e) The unmapped Sensors-page collection (usage page 0x20, ext. usage 0x4094, 16-bit cm field, usage 0x56)

9. **Claim:** No mainstream kernel driver maps a Sensor-page collection inside a
   touchpad application. In `mt_touch_input_mapping()` hid-multitouch only maps
   `HID_UP_GENDESK`, `HID_UP_DIGITIZER`, `HID_UP_BUTTON` and explicitly rejects
   `0xff000000`; unknown pages fall through (`return 0`) to hid-input, which has no
   Sensor-page mapping (hid-sensor-hub binds only `HID_GROUP_SENSOR_HUB` devices).
   So this collection is ignored by design, not by a missing quirk.
   **Source:** hid-multitouch.c (fetched). **Support:** direct evidence (code) +
   interpretation (hid-sensor-hub binding). **Confidence:** high.

10. **Claim:** The MSPT spec itself uses the Sensor page for touchpads: optional
    report-level usage "Mechanical Force — Total force applied to the touchpad sensor —
    Page 0x20, ID 0x494", required to equal the sum of contact pressures. However the
    HUT-derived kernel tables list `MechanicalForce` at Sensor-page usage `0x64` — a
    source discrepancy (see Contradictions). Sensor-page usages in the 0x4000–0x40FF
    range are outside the standard data-field ranges (0x2004xx–0x2005xx in kernel
    `hid-sensor-ids.h`), so 0x4094 is most plausibly vendor-defined "Custom Value"
    data (hid-sensor-custom handles such values only under the sensor-hub group).
    **Sources:** MSPT Collection page; torvalds hid-sensor-ids.h
    (https://raw.githubusercontent.com/torvalds/linux/master/include/linux/hid-sensor-ids.h,
    fetched; no 0x4094 definition); hid-debug HUT tables
    (https://lists.openwall.net/linux-kernel/2024/03/25/2456).
    **Support:** direct evidence for the absence of 0x4094 in kernel headers;
    interpretation that it is vendor-defined. **Confidence:** medium.

11. **Claim (researcher inference):** If that 16-bit cm-unit field is a contact
    width/size, it would be the analog of `HID_DG_WIDTH` (0x0D/0x48) which hid-multitouch
    maps to `ABS_MT_TOUCH_MAJOR` — i.e. usable for userspace palm heuristics
    (libinput contact-area palm detection) — but this is unverified: no source found
    documents an Elan "sensor area" collection of this shape, and the digitizer-page
    usage `0x56` is Scan Time, which suggests the descriptor's usage/page pairing
    needs to be re-decoded locally before relying on it. **Do not gate palm detection
    on it.**

### (f) Windows-driver side (Realtek SDCA / RtkSdcaXu.sys)

12. **Claim:** No public evidence found that the Windows driver (Realtek SDCA
    `RtkSdcaXu.sys`, Elan firmware, or haptics/force extension drivers) sends any
    palm-rejection-enabling feature report to this pad class; given the MSPT model
    above, Windows palm rejection is explained entirely by the firmware Confidence bit
    plus Win11 contact-lifetime semantics. **Support:** absence of evidence
    (searched MSPT docs, LKML, GitHub; no hits). **Confidence:** medium.

---

## Recommendation for the patched hid-multitouch on kernel 7.3

**Do not add any SetFeature for palm detection — probe-time or resume-time.** The
mechanism is: correct class binding → `MT_QUIRK_CONFIDENCE` gets set when the
Confidence usage is mapped → firmware's confidence bit → `MT_TOOL_PALM`. Concretely:

1. **Make your device-table entry match the group the device is actually in.** Your
   entry must use `HID_DEVICE(BUS_I2C, HID_GROUP_MULTITOUCH, USB_VENDOR_ID_ELAN,
   0x3358)` with `.driver_data = MT_CLS_WIN_8` (exactly the hunk in the LKML patch).
   If your local patch instead matches `HID_GROUP_MULTITOUCH_WIN_8`, it can never bind,
   because hid-core placed this device in the generic group (the PTPHQA blob is on the
   wrong usage page / wrong size). Verify binding with
   `ls /sys/bus/hid/drivers/hid-multitouch/` (expect `0005:04F3:3358.*`) and check the
   input device exposes `ABS_MT_TOOL_TYPE` with range finger..palm
   (`evemu-describe` / `libinput record --show-keycodes`).
   Alternative (no kernel rebuild), the tested runtime path: `echo "18 04f3 3358 12" >
   /sys/bus/hid/drivers/hid-multitouch/new_id && echo 0005:04F3:3358.* >
   .../bind` (18 = `MT_CLS_WIN_8`), as the Omarchy setup does.
2. **Probe vs resume:** nothing extra. hid-multitouch already GETs ContactMax /
   ButtonType / Win8 blob at probe and SETs Input Mode (touchpad mode 0x03) at
   probe/resume; the Win8 blob GET at probe ("enable some devices" comment) is the only
   quasi-init feature traffic in the driver and it happens automatically once the
   device is in the Win8 class. No device-specific SetFeature is known or needed.
3. **Keep the existing entry interacting with MT_CLS_WIN_8 defaults:** the class sets
   `MT_QUIRK_ALWAYS_VALID | IGNORE_DUPLICATES | HOVERING | CONTACT_CNT_ACCURATE |
   STICKY_FINGERS | WIN8_PTP_BUTTONS` + `export_all_inputs` (mouse TLC exported as a
   second node — expected); `MT_QUIRK_CONFIDENCE` is then OR-ed in at
   Confidence-usage mapping. Do not switch the entry to a FORCE_MULTI_INPUT class
   variant unless the kernel is new enough to include 794c613's confidence fix.
4. **If palms still show confidence=1 in *raw HID* (not evdev):** that is a firmware
   behavior question, not a missing report. Legitimate explanation: per spec the bit is
   cleared only for contacts whose dimensions exceed ~25 mm; a light palm contact may
   measure smaller. Test with a ≥27 mm firm palm contact (matches the HLK slug) and
   decode the Confidence bit from hidraw (e.g. hid-tools `hid-recorder`), not from
   evdev `ABS_MT_TOOL_TYPE` — see Contradictions.
5. **Pressure path:** unrelated to firmware palm detection; keep the libinput quirk
   (drop `ABS_MT_PRESSURE`; the `INPUT_PROP_PRESSUREPAD` variant is the upstreamable
   form, mirroring Elan 04F3:3355). Reported pressure is useless for palm vs finger
   here (palms report lower pressure than fingers).
6. **Leave the Sensors-page collection unmapped** for palm detection; if you later want
   the area data, it would be a separate experimental hid-multitouch mapping patch, not
   part of this fix.

## Open questions / risks

- **Why your live capture shows Confidence ≈ never set while the same hunk works for
  Teo:** unresolved (see Contradictions). First suspects (inference): your evdev view
  filters repeated `ABS_MT_TOOL_TYPE` values, and/or the binding in your build is not
  actually taking effect, and/or your capture's palm contacts were <25 mm.
- **Upstream status of the LKML patch:** posted 2026-10-18, no v2/maintainer reply
  found in this pass; if it isn't merged, your local table entry is the same content.
- **Exact descriptor layout** (blob page/size, the Sensors-page collection bytes)
  comes from the LKML patch excerpt + the Omarchy writeup; re-verify locally with
  `cat /sys/bus/hid/devices/*/report_descriptor` before building more logic on it.
- **Windows-side driver behavior (RtkSdcaXu.sys)** is unverifiable publicly; if the
  firmware turns out to require a vendor SetFeature on Windows only, i2c-sniffing
  under Windows (or hidraw replay of a Windows session) would be the only way to find
  it. No evidence points that way.

## Contradictions

1. **Your live capture vs the published test result:** Your context says Confidence is
   essentially never set (5 `ABS_MT_TOOL_TYPE` events in 2876 frames) and palms report
   lower pressure; Teo reports Confidence=1 in 1602/1733 raw reports and
   hardware-tested `MT_TOOL_PALM` working with the identical `MT_CLS_WIN_8` hunk on
   7.2.8. Not resolvable from here; note that evdev core emits `ABS_MT_TOOL_TYPE` only
   when the tool changes, so ~5 events could *be* the palm transitions. Record, don't
   silently resolve: re-test with raw HID capture + ≥27 mm palm.
2. **PTPHQA blob location:** LKML patch: blob declared on Digitizers page
   (0x000d00c5), report ID 6, 256 bytes; Omarchy writeup: the vendor-page (0xff0000c5)
   blob is 4 bytes instead of 256. Both can coexist (two 0xc5 features), but the exact
   layout is unverified — check the descriptor locally.
3. **Mechanical Force usage ID:** MSPT spec says Sensor page 0x20 / ID 0x494; the
   HUT-based kernel hid-debug tables list `MechanicalForce` at Sensor page usage 0x64
   (Sensor types region), and the kernel sensor headers don't define 0x494. Whichever
   is right, it does not affect the palm fix.

## Missing evidence

- No source found defining any "palm rejection enable" / "contour/rolling palm"
  MSPT feature report — searched MSPT docs, LKML, kernel commits, ChromiumOS,
  vendor blogs. Best partial info: the complete MSPT feature-report list above;
  the absence is itself the finding.
- Merged commit hash for the 2018 `MT_TOOL_PALM` change was not captured (code state
  verified in current master instead).
- No public documentation of `RtkSdcaXu.sys` behavior.
- Whether firmware palm logic has any hidden host-side trigger (e.g. the report-ID-6
  blob GET, or a Windows-only vendor report) — untested on this hardware.

## Sources — kept

- MSPT Collection page — the authoritative spec for reports/usages/timing:
  https://learn.microsoft.com/en-us/windows-hardware/design/component-guidelines/touchpad-windows-precision-touchpad-collection
- MSPT Sample Report Descriptors — exact report IDs/payload shapes:
  https://learn.microsoft.com/en-us/windows-hardware/design/component-guidelines/touchpad-sample-report-descriptors
- MSPT Confidence Reporting (HLK test) — 25/27 mm rule, 50 ms clearing:
  https://learn.microsoft.com/en-us/windows-hardware/design/component-guidelines/touchpad-confidence-reporting
- LKML patch for ELAN 04F3:3358 — device-specific root cause + tested fix:
  https://lkml.iu.edu/2610.2/05359.html
- Omarchy #15885 — full writeup of the same machine incl. pressure quirk and dynamic-id
  workaround: https://github.com/omacom/omarchy/discussions/15885
- drivers/hid/hid-multitouch.c (master) — confidence mapping + feature-report code:
  https://raw.githubusercontent.com/torvalds/linux/master/drivers/hid/hid-multitouch.c
- LKML v4 10/12 (2018) MT_TOOL_PALM series: https://lkml.iu.edu/1807.1/05380.html
- Commit 6dd2e27 (MT_QUIRK_CONFIDENCE origin): https://github.com/torvalds/linux/commit/6dd2e27a103d716921cc4a1a96a9adc0a8e3ab57
- Commit 794c613 (confidence for force-multi-input): https://github.com/jannau/linux/commit/794c613383433ffc4fceec8eaa081b9f1962e287
- hid-sensor-ids.h (absence of 0x4094): https://raw.githubusercontent.com/torvalds/linux/master/include/linux/hid-sensor-ids.h
- hid-debug HUT table patch (Sensor page usages): https://lists.openwall.net/linux-kernel/2024/03/25/2456
- Barton George blog (secondary corroboration of Confidence semantics): https://bartongeorge.io/2015/10/05/touchpad-palm-detection-the-confidence-feature/

## Sources — deprioritized/rejected

- linuxtouchpad.org — generic guidance, adds no device facts.
- ChromiumOS touchpad_elan.c — Elan palm in EC firmware, different protocol; weak
  relevance.
- NØNOS i2c-hid docs — architectural overview only.
- gist mirror (gist-github.cnmirror.space) — unreachable DNS; original gist not
  needed beyond the fetched discussion content.

## Next steps

1. On the machine: confirm the binding group of your local patch matches
   `HID_GROUP_MULTITOUCH`; verify with a ≥27 mm firm palm under `hid-recorder`
   (raw HID) whether the Confidence bit clears; compare against evdev
   `ABS_MT_TOOL_TYPE`.
2. If firmware never clears confidence in raw HID: try a probe-time GET of report
   ID 6 (Digitizers-page 0xC5 blob) as an experiment; report results to the LKML
   thread / linux-surface.
3. Watch for follow-ups to https://lkml.iu.edu/2610.2/05359.html (v2, maintainer
   acks) before diverging from the upstreamable form.
