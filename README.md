# Project RYune

Project RYune builds **RYuneROM**: a port of **One UI 5.1** (Android 13) for the **Samsung Galaxy S10 (SM-G973F, `beyond1lte`, Exynos 9820)**.
*Project RYune* is the project (this repository: build tools, installer, tests and user documentation); *RYuneROM* is the ROM it produces.

The userland comes from a Galaxy S20 (SM-G980F, One UI 5.1) and runs on top of the S10's own stock Android 12 vendor.
The project was started from scratch with its own tools. No existing ROM build, build system, files, patches or properties from other ROM projects were used.

> **v16 is the first stable release.** The builds before it were beta. Minor bugs that show up in daily use can still appear and will be fixed in later builds (v16.1 and on).

## Status

**v16** is the **stable** release (2026-12-06). It runs with the RayCore kernel, Samsung Health together with Secure Folder, and heart rate, SpO2 and stress measurements. Its zip decides by itself, on the phone and before it writes anything, between a clean install, an update that keeps your data, and a stop when another ROM's data is there ([`docs/FLASHING.md`](docs/FLASHING.md#order-for-the-v16-zip)). See [`CHANGELOG.md`](CHANGELOG.md).

**v15.1** is out as a **pre-release** (marked as such on 2026-11-28). It was installed from TWRP and booted on an SM-G973F on 2026-11-24, and it keeps a custom recovery (TWRP) after Android has booted.
v14 and v15 were frozen but not released. The builds before them are bring-up builds. See [Version history](#version-history) below, and [`CHANGELOG.md`](CHANGELOG.md) for what changed in each build.

Package **r5** of the installer in this repository passes its sandbox tests but **has not been run on a phone yet** (r4 was, on 2026-11-22).
The v15, v15.1 and v16 downloads are made with the author's own builders, not with r5.

## Version history

| Build | Date | State | In short |
| --- | --- | --- | --- |
| v1 – v10 | not recorded | bring-up, not kept | hand-patched builds until the phone booted; not recorded one by one |
| v11 | not recorded | bring-up, rollback point | the first stable image: `adb`, Settings and sound work; Wi-Fi, browsing, WebView and YouTube worked (no SIM inserted) |
| v12 | not recorded | bring-up, rollback point | the S10's CSC applied |
| v13 | not recorded | candidate, not released | the first build that booted normally; still had the bring-up settings |
| v13b | not recorded | candidate, not released | Bluetooth audio |
| v14 | tested 2026-11-22 | frozen, not released | the first build worth flashing: bring-up settings reverted, Bluetooth audio fixed, calls, camera, CSC, USB checked |
| v15 | frozen 2026-11-24 | frozen, not released | status bar clear of the camera hole (2026-11-23), the S10's own Dolby libraries (2026-11-24) |
| v15.1 | built and booted 2026-11-24; pre-release 2026-11-28 | **pre-release** | TWRP is no longer replaced by the stock recovery at boot |
| v16 | 2026-11-29 to 2026-12-06; released 2026-12-06 | **stable** | RayCore kernel (software file-based encryption); de-Knoxed and Knox-patched: Samsung Health opens and Secure Folder works; heart rate, SpO2 and stress |

The dates before v14 were not written down. The repository itself was started on 2026-11-22.

## What works, what does not, and what has not been checked

State on 2026-12-05. "Checked" means that the maintainer tried it on **one** SM-G973F. Wider testing is still thin, and "no logs kept" means that no log is behind the check.
"Reported 2026-11-25" means that the maintainer reported the check on that day without saying on which build. Expect problems that are not listed here.

### Checked, and it works

| Area | What was seen | Build | Date |
| --- | --- | --- | --- |
| Boot | boots to the home screen (after *Format Data*, see [TROUBLESHOOTING](docs/TROUBLESHOOTING.md#first-boot-loops-the-second-boot-goes-to-twrp)) | v14 | 2026-11-22 |
| | installed from TWRP and booted, no bootloop | v15, v15.1 | 2026-11-24 |
| Camera | the camera works | v14 | 2026-11-22 |
| CSC / OMC | the check passed | v14 | 2026-11-22 |
| | multi-CSC (88 codes of `OXM` + `XID`): the phone keeps its own CSC; SMS, mobile data and Wi-Fi work; VoLTE and other countries not tested | v16.1 (in development) | 2026-12-07 |
| Calls (SIM XL) | VoLTE registers; incoming and outgoing calls with sound both ways | v14 | 2026-11-22 |
| SMS | Messages app; receiving on SIM Indosat | v14 | 2026-11-22 |
| | sending and receiving (no logs kept) | v15 | 2026-11-23 |
| Mobile data | works (no logs kept) | v15 | 2026-11-23 |
| Sensors, fingerprint, automatic brightness | work normally (no logs kept) | v15 | 2026-11-23 |
| USB | MTP file transfer; `adb` with the RSA prompt | v14 | 2026-11-22 |
| Bluetooth | pairing, file transfer, audio (A2DP, AAC) | v14 | 2026-11-22 |
| Sound (speaker) | ringtone and the volume slider play | v11 (bring-up) | not recorded |
| Dolby Atmos (speaker) | the effect sounds the same as on the stock S10 and the speaker sounds better; the change in the effect itself is small (by ear, no measurement, no log) | v15 | 2026-11-24 |
| Dolby Atmos (headphones) | a change in the sound was heard (no details recorded) | not recorded | reported 2026-11-25 |
| Status bar | icons clear of the camera hole at WQHD+, FHD+ and HD+ in portrait (home screen, lock screen, notification shade) | v15 | 2026-11-23 |
| | landscape is normal, and the size of the icons and the clock at FHD+ is normal (no logs kept) | v15 | 2026-11-24 |
| Custom recovery | TWRP was still there after Android had booted once; on v15 the Samsung recovery was there instead | v15.1 | 2026-11-24 |
| Custom recovery, many boots | TWRP stayed through many boots (Android to TWRP and back several times in one day) | v16 (development) | 2026-12-05 |
| NFC | an NFC card was read when it was held to the phone | v16 (development) | 2026-12-05 |
| Always-on display | used, no specific bug seen | v16 (development) | 2026-12-05 |
| Dolby profiles | the profiles were checked and work | v16 (development) | 2026-12-05 |
| Wi-Fi hotspot | works normally (checked by the maintainer) | not recorded | reported 2026-12-05 |
| Vibration | works again after a fix in the RayCore kernel's vibrator driver | v16 (development) | 2026-12-06 |
| Screen mode | Vivid and Natural, White balance and Advanced settings work; one step of a slider is small, so the change is easiest to see on a white screen | v16 (development) | 2026-12-06 |
| Bixby key | single press opens Bixby, double press opens the chosen app, long press works too | v16 (development) | 2026-12-06 |
| KernelSU-Next (root) | the manager shows "Working" and v3.4.0 at every boot with no help; root grants are kept across reboots; modules load | v16 (development) | 2026-12-06 |
| No "Software update" in Settings | the entry is gone, no crash | v16 (development) | 2026-12-06 |
| Samsung Health and Secure Folder | Samsung Health (installed separately) opens; a Secure Folder can be created, locked with a PIN and entered | v16 (development) | 2026-11-30, checked again 2026-12-05 |
| Heart rate, SpO2, stress | measured in Samsung Health, with a normal wave while measuring | v16 (development) | 2026-12-04, checked again 2026-12-05 |
| T Scan | a document was scanned and saved; in dim light, 7 scans with no "Camera failed" | v16 (development) | 2026-12-05 |
| Camera, HDR on the ultra-wide | bright and low-light HDR photos with the ultra-wide (and the main camera): 33 photos, no crash | v16 (development) | 2026-12-05 |
| Camera, multi-frame photos on the image-correction hardware | bright, dim, ultra-wide, telephoto and T Scan photos saved, no "Camera failed" | v16 (development) | 2026-12-05 |
| Camera, RAW in Pro mode | 6 photos with RAW copies on: the RAW (DNG) and JPEG files were saved | v16 (development) | 2026-12-05 |
| GPS, video recording, the other lenses, wired headset, DeX, battery life and heat | each tried, no problem seen (no details recorded; no figures for battery life and heat) | not recorded | reported 2026-11-25 |
| Wi-Fi, browsing, WebView, YouTube | worked (no SIM inserted then); not written down again for v14 or v15 | v11 (bring-up) | not recorded |

### Known problems

| Problem | What is known |
| --- | --- |
| Face unlock does not work | a known bug since the first builds, common to One UI ports, not new in v16; not analysed yet, planned for a later update |
| A `firstBootCheck` message appears in the logs | not analysed; what it does to daily use is not known. (The `svcagent` crash listed here before is gone: the app was removed in v16.) |

### Not checked

- Bluetooth hands-free (HFP) calls
- Wi-Fi Calling (the S10 vendor has no `epdgd`; nothing in the ROM addresses it)
- starting recovery with the key combination, and a clean install of the v15.1 zip from stock (TWRP staying through many boots was checked on v16)
- installer package r5 on a phone
- v16: the areas in the table above that name an older build were not checked again on v16
- whether the HDR photos of the ultra-wide look right (no crash any more; the photos have not been compared yet)

Not written down either way (nobody recorded a check, which does **not** mean that they fail): charging (fast and wireless).

## Install

See [`docs/FLASHING.md`](docs/FLASHING.md). It wipes all data on the phone. If something goes wrong, see [`docs/TROUBLESHOOTING.md`](docs/TROUBLESHOOTING.md).

## What is in this repository

```
patches/          one folder per change made by a tool (P01–P03, P04, P12–P13, P17–P18, P20)
tools/            general build tools: extract, inspect, vbmeta, apk, bytes, flash-dev
installer/twrp/   the TWRP installer and its builder
docs/             install, troubleshooting, partition map, cleaner
tests/            build/ and installer/: tests that run without a phone or firmware
```

See [`patches/README.md`](patches/README.md), [`tools/README.md`](tools/README.md) and [`installer/twrp/README.md`](installer/twrp/README.md).

**Not** in this repository: Samsung firmware and any image made from it, the built ROM zips (they contain Samsung's code), third-party recovery,
repartition and cleaner zips, logs and device dumps, and development notes. Because the ROM contains Samsung's proprietary code, it cannot be redistributed from here.
The `.gitignore` refuses images, archives, firmware and logs so that they are not committed by accident.

## Tests (no phone needed)

```sh
sudo apt install e2fsprogs unzip python3 dash openssl     # Debian / Ubuntu / WSL
tests/run_all.sh                                          # everything
tests/build/run_all.sh                                    # patches and tools: tiny fake images, a fake adb, no firmware
tests/installer/run_all.sh                                # the installer: builds tiny fixtures and runs all tests
```

## Safety

Flashing can make a phone unusable, and you do it at your own risk. The installer is written so that it:

- changes nothing until every check has passed,
- writes only `system`, `product`, `vendor`, `boot`, `dtb`, `dtbo`, `vbmeta`, and (r5, as the very last step, ext4 only) re-creates `userdata` / `cache` if they hold the wrong filesystem,
- reads back and verifies every partition it wrote,
- never touches `keystorage`, `odm`, `optics`, `prism`, `omr` or anything else.

The v16 zip follows the same rules, writes only the parts of those seven partitions that changed, and on a clean install (only when `/data` holds no installation) re-creates `keydata` and `keyrefuge` empty before it writes the ROM; on an update it never touches them ([details](docs/FLASHING.md#order-for-the-v16-zip)).

Flash as rarely as you can; UFS storage has a limited write life.

## Credits and sources

None of the following is included in this repository.

**Firmware (Samsung's)**

| Role | Device | Firmware | Notes |
| --- | --- | --- | --- |
| Base: the S10's own vendor | Galaxy S10, SM-G973F (Exynos 9820, `beyond1lte`) | `G973FXXSGHWC1` | One UI 4.1, Android 12 |
| Donor: the userland | Galaxy S20, SM-G980F (Exynos 990) | `G980FXXSNHYB1` | One UI 5.1, Android 13, CSC `XSP` |

**Recovery, repartition and cleaner (used for flashing)**

- TWRP `3.7.1_12-ExtremeXT_v4`, used for the author's own testing: the ExtremeXT TWRP build for Exynos 9820 devices.
  Device tree: [ExtremeXT/android_device_samsung_exynos9820](https://github.com/ExtremeXT/android_device_samsung_exynos9820)
  (based on The TWRP Open Source Project, Apache-2.0).
- The repartitioner and the cleaner are published, with their original authors credited, in
  [RayShocker/exynos9820-repartitioner](https://github.com/RayShocker/exynos9820-repartitioner). The originals are the
  "Exynos 9820/9825 Re-Partition ZIP" (`repartition.sh`, Apache-2.0: "Written by @Astrako", "Adapted to 9810 by @xxmustafacooTR and @JeyKul", "Adapted to 9820 by @ExtremeXT and @david42069")
  and the "Exynos 9820/9825 Partition Cleaner ZIP" (`cleanup.sh`, Apache-2.0: "Written by @ExtremeXT and @david42069"), used in the
  [ExtremeXT/ExtremeROM](https://github.com/ExtremeXT/ExtremeROM) installation procedure. See [`docs/PARTITIONS.md`](docs/PARTITIONS.md) and [`docs/CLEANER.md`](docs/CLEANER.md).

**Kernel (v16)**

- RayCore-KRNL v2.0, GPL-2.0, built on the YuROM Ultra kernel for Exynos 9820. That kernel ships without KernelSU;
  KernelSU-Next (v3.4.0) and SUSFS were added back for RYuneROM. The source of the kernel in the v16 zip:
  [RayShocker/kernel_samsung_exynos9820_ryune, tag `ryunerom-v16`](https://github.com/RayShocker/kernel_samsung_exynos9820_ryune/tree/ryunerom-v16);
  how to build it: [`RYUNEROM_BUILD.md`](https://github.com/RayShocker/kernel_samsung_exynos9820_ryune/blob/ryunerom-v16/RYUNEROM_BUILD.md).

**Compression (inside the author's zstd zip)**

- Zstandard, `zstd` 1.5.7: [facebook/zstd](https://github.com/facebook/zstd), dual-licensed BSD-3-Clause / GPL-2.0. A static aarch64 build travels inside the author's compressed zip so that TWRP can decompress the images; the binary is not in this repository. See [`THIRD-PARTY-NOTICES.md`](THIRD-PARTY-NOTICES.md).

**Knox patches (v16)**

- Inspired by [KnoxPatch](https://github.com/salvogiangri/KnoxPatch).

**Assistance**

The author developed this project with the help of Claude (Anthropic), who assisted with scripts, log analysis, tests and documentation.

## License

See [LICENSE](LICENSE) for the scripts, tests and documentation in this repository.
It does not cover Samsung firmware, third-party recovery, repartition and cleaner packages, `zstd` ([notice](THIRD-PARTY-NOTICES.md)), or the kernel (GPL-2.0, [source linked above](#credits-and-sources)).
