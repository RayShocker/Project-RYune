# Project RYune changelog

Two numbering schemes are used, and they are independent:

- **`vNN`** is a ROM build. A new `NN` means a large change; a small fix to a frozen build gets a number after a dot (`v15.1`, `v15.2`, …). This rule applies from v15.1.
- **`rN`** is a revision of the TWRP installer package in this repository.

v16 is the first **stable** release; the builds before it were beta. Newest first.

# ROM builds

## v16.1 (in development)
Not released yet.
- Multi-CSC: the CSCs of all 88 countries and carriers of the S10's open-market package (`OXM`) are in the ROM, and `XID` (Indonesia)
  stays. Your phone uses its own CSC; a phone whose code is not in the list uses `BTU`. Tested on the maintainer's phone (`XID`) on
  2026-12-07: boots, SMS, mobile data and Wi-Fi work; VoLTE and other countries' codes are not tested yet

## v16
The stable release (2026-12-06). Built from v15.1 and tested on the phone from 2026-11-29 to 2026-12-06.
- Kernel: RayCore. It does not support inline encryption, so the ROM now uses software file-based encryption (one line of the vendor `fstab`)
- Samsung Health opens, and Secure Folder still works: the ROM is de-Knoxed and Knox-patched (confirmed 2026-11-30, checked again 2026-12-05). Samsung Health itself is not part of the ROM; install it separately (P21 – P24)
- Heart rate, SpO2 and stress are measured in Samsung Health (2026-12-04, checked again 2026-12-05): the S10's sensor feature files, Samsung Health Service and heart-rate algorithm were added (P25 – P27)
- Development flashes were checked before and after with `chunk_check.py` (the author's tool, not published)
- Credit: Inspired by [KnoxPatch](https://github.com/salvogiangri/KnoxPatch)
- T Scan works, also in dim light: the S20's document-scan service and the parts it needs were added to the vendor, and the occasional "Camera failed" was fixed: a time limit in the S20 camera's low-light processing was too tight for the S10's chip (tested in dim light 2026-12-05: 0 failures in 7 scans) (P29, P30)
- Camera: local tone mapping (which evens out shadows and highlights) now runs on every photo; before, it could not get its memory buffer on the S10's kernel and was skipped (2026-12-05) (P31)
- Camera: the ultra-wide lens no longer closes the camera app after an HDR photo, in bright scenes or in dim light. The S20's multi-frame processing expected the S20's exposure sequence and read past the edge of the frame; it now uses the sequence the S10 really takes (tested 2026-12-05: no crash in 33 photos, HDR on the ultra-wide and the main camera included) (P32)
- Camera: multi-frame photos (HDR, low light) are now aligned by the chip's own image-correction hardware instead of the processor, as on the S20: the S20 service for it was added to the vendor. A multi-frame photo is processed about 30 % faster in a first, small test; bright, dim, ultra-wide, telephoto and T Scan photos and RAW copies in Pro mode were saved without a failure (2026-12-05) (P34)
- A Samsung background app that only reports device data to Samsung and crashed at every boot (`svcagent`) was removed (2026-12-05) (P33)
- Checked on the phone (2026-12-05): TWRP stays through many boots; NFC reads a card; always-on display shows no specific bug; the Dolby profiles work
- Vibration works again: the RayCore kernel's vibrator driver could not read the S10's motor settings and did not start; it now does (kernel change, 2026-12-06)
- Checked (2026-12-06): Screen mode White balance and Advanced settings work; their steps are small
- The Bixby key works: single press opens Bixby, double press opens the chosen app, long press works too. The S20 has no Bixby key, so its framework passed the key to the app in front; it now hands it to the Bixby app, as the stock S10 does (2026-12-06) (P35)
- Settings → Software update is gone: on a custom ROM it can only offer Samsung firmware for another build. Samsung's firmware update client was removed, and Settings hides the entry by itself (2026-12-06) (P36)
- Settings → Display → Motion smoothness is gone: it chose between 60 Hz and 120 Hz, but the S10's screen runs only at 60 Hz. The S20's Settings had the 120 Hz mode built into its code; that one value was changed, and Settings now acts as on a 60 Hz phone (2026-12-06) (P37)
- KernelSU-Next: the manager now shows "Working" (and version v3.4.0) at every boot, without opening or force-stopping it first, and root grants are kept across reboots. KernelSU could not read encrypted files in `/data` at boot, so it missed the manager and lost the saved grants (kernel change, 2026-12-06)
- Known: face unlock does not work (known since the first builds, a common One UI porting bug, not new in v16; planned for a later update)
- Flashable zip (about 4.7 GB). Before it writes anything it decides on the phone: a clean install when `/data` holds no installation (it re-creates the encryption-key partitions `keydata` and `keyrefuge` first, so no manual keydata wipe is needed), an update that writes only the parts that changed and keeps data and keys, or a stop with nothing written when another ROM's data is there. It can be installed from `/sdcard/TWRP/`, from a USB flash drive (exFAT, OTG) or, for an update, with `adb sideload` ([FLASHING](docs/FLASHING.md#order-for-the-v16-zip)). Tested on the phone 2026-12-06: a clean install over a formatted `/data` that still held keys of v15.1, an update of v16 over v16, and the stop over an installed v15.1

## v15.1 (pre-release)
Built, installed and booted on 2026-11-24; marked as pre-release on 2026-11-28. v15 with one file changed in `vendor`.
- Custom recovery: the stock vendor rewrote the recovery partition with the Samsung recovery at boot, so TWRP was gone after the first normal boot. v15.1 switches that off; TWRP was still there after one boot (P20)
- Released as a zstd-compressed flashable zip (4.39 GB), built with the author's own builder, installed from TWRP and booted on an SM-G973F
- Not checked yet: TWRP surviving more than one boot, starting recovery with the key combination, a clean install from stock

## v15 (frozen, not released)
Frozen on 2026-11-24. v14 with `product` and `system` changed. The zstd zip of v15 was installed and booted on 2026-11-24 (no bootloop).
- Status bar: the icons no longer run under the camera hole, at WQHD+, FHD+ and HD+ (portrait checked 2026-11-23, landscape 2026-11-24) (P17, P18)
- Dolby Atmos: the S10's own Dolby libraries replace the S20's; the effect sounds like the stock S10 and the speaker sounds better (by ear, no measurement; 2026-11-24) (P19)
- Checked on 2026-11-23: mobile data, SMS (sending and receiving), sensors, fingerprint, automatic brightness
- Known: T Scan sometimes shows "Camera failed" and does not save the result (reported 2026-11-28, build not recorded); fixed in v16

## v14 (frozen, not released)
Tested on 2026-11-22. The first build worth flashing.
- Boots on the SM-G973F: One UI 5.1 (Galaxy S20 userland) on the S10's Android 12 vendor
- Fixed: a bootloop on the first boot when `userdata` is f2fs (the ROM needs ext4; see [TROUBLESHOOTING](docs/TROUBLESHOOTING.md#first-boot-loops-the-second-boot-goes-to-twrp))
- Bluetooth audio works (A2DP) (P12–P15)
- The settings that were changed only to get the bring-up builds booting were reverted, and the build was boot-tested again (P16)
- Checked on 2026-11-22: camera, CSC / OMC, Messages, USB (MTP and `adb`), Bluetooth (pairing, file transfer, A2DP audio in AAC), VoLTE calls with two-way audio (SIM XL), receiving SMS (SIM Indosat)

## v13b (candidate, not released)
Date not recorded.
- Bluetooth audio: the legacy A2DP libraries added for the S10 vendor's audio HAL, and A2DP offload switched off (P12, P13)

## v13 (candidate, not released)
Date not recorded. The first build that booted normally on the SM-G973F.
- System from the S20 (`G980FXXSNHYB1`), vendor from the S10 (`G973FXXSGHWC1`)
- Still had the settings of the bring-up builds (for example `adb` without authorisation); they were reverted in v14

## v12 (bring-up, rollback point)
Date not recorded.
- The S10's CSC applied (P05). Anything else in this build is not recorded

## v11 (bring-up, rollback point)
Date not recorded. The first stable image.
- `adb` works; Settings and Developer options no longer close by themselves
- Sound works
- Checked then: Wi-Fi, browsing, WebView, YouTube, sensors, USB, Bluetooth (no problem seen). No SIM was inserted

## v1 to v10 (bring-up)
Dates not recorded. Hand-patched builds until the phone booted; not recorded one by one.

# Installer package (this repository)

The v15 and v15.1 zips were made with the author's own builder, not with the r5 builder here. That builder has no filesystem check of its own,
so do **Wipe → Format Data** before the first boot, as in [`docs/FLASHING.md`](docs/FLASHING.md).

## r5
Sandbox-tested, not yet run on a phone.
- Installer and builder rewritten in English
- Pre-install filesystem check of `userdata`, `cache` and every other partition the ROM fstab mounts
- Last step re-creates `userdata` / `cache` as ext4 when they hold the wrong filesystem, after all images are written and verified; every other partition is warn-only
- New flag `/tmp/v14_keep_data`; `/tmp/v14_dryrun` also reports what would be formatted
- The builder refuses to build when the fstab situation is unclear
- New zip name (`…-TWRP-r5.zip`)

## r4
Flashed on a phone on 2026-11-22: all seven images were written and read back correctly. The first boot looped because `userdata` was f2fs; *Wipe → Format Data* before the first boot fixed it.

# Repository

## New layout
- `patches/`: one folder per change made by a tool; `tools/`: general tools; `installer/twrp/`: the installer; `tests/build/` and `tests/installer/`
- Development notes, the build log, investigation records and the detailed patch notes are no longer part of this repository. The patch numbers (P01–P20) stay in this changelog
- `tests/build/test_hygiene.sh` refuses development records, logs and personal data

## Tools added before the new layout
- `vendor_recovery_stub.sh` (P20), with tests
- the overlay builder and APK signing, `arsc_dump.py` and `product_overlay.sh` (P17, P18), with tests
- the author's build tools translated to English, `patch_bytes.py`, and tests on synthetic data
