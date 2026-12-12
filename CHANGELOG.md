# Project RYune changelog

There are two numbering schemes, and they're independent:

- **`vNN`** is a ROM build. A new `NN` means a big change. From v15.1 on, a small fix to a finished build gets a number after a dot (`v15.1`, `v15.2`, …).
- **`rN`** is a revision of the TWRP installer package in this repository.

v16 is the first stable release; everything before it was beta. Newest first. Dates before v14 weren't written down, so builds v1 to v13b have none.

# ROM builds

## v16.1 (unreleased)

Built from v16, finished on 2026-12-12. Only `system`, `vendor` and `product` changed; the kernel, `dtb`, `dtbo` and `vbmeta` are the same as in v16.

- Face unlock works: enrolling a face and unlocking from the lock screen (P39).
- Multi-CSC: Added CSCs for all 88 countries and carriers from the S10's open-market package (OXM), while keeping XID (Indonesia). Your phone will automatically pick its own CSC, or fall back to BTU if your code isn't on the list (P38).
- Installer: shorter text on the TWRP screen, one line per step. The full details are still in `/tmp/ryune_install.log`.

**Flashable zip** (around 4.7 GB), with the same three install paths as v16 ([FLASHING](docs/FLASHING.md#order-for-the-v16-zip)).

Tested on my phone (XID):

- Dec 7, 2026 (multi-CSC): boots fine; SMS, mobile data and Wi-Fi work. VoLTE shows up with my XL SIM. With my Indosat SIM it doesn't, because my Indosat plan has no VoLTE (that's the carrier, not the ROM). I only tested XID, so not sure yet if other region codes behave the same.
- Dec 12, 2026 (face unlock): 7 out of 7 normal tries unlocked the phone, and 12 out of 12 deliberate wrong tries (eyes closed, head tilted down) were rejected.
- Dec 12, 2026 (zip): installed as an update over v16 with `adb sideload`; data and encryption keys were kept, and it booted normally. I haven't tried a clean install with the v16.1 zip yet.

## v16

Stable release, 2026-12-06. Built from v15.1.

- New kernel: RayCore. It doesn't support inline encryption, so the ROM now uses software file-based encryption (one line in the vendor `fstab`).
- De-Knoxed and Knox-patched, so Samsung Health opens and Secure Folder keeps working. Samsung Health itself isn't part of the ROM; install it separately (P21 – P24). Inspired by [KnoxPatch](https://github.com/salvogiangri/KnoxPatch).
- Heart rate, SpO2 and stress work in Samsung Health. I added the S10's sensor feature files, Samsung Health Service and heart-rate algorithm (P25 – P27).
- T Scan works, including in dim light, and the occasional "Camera failed" is fixed (P29, P30).
- Camera: local tone mapping now runs on every photo (P31).
- Camera: the ultra-wide no longer closes the camera app after an HDR photo (P32).
- Camera: multi-frame photos (HDR, low light) are now aligned by the chip's image-correction hardware, like on the S20. About 30 % faster in a first, small test (P34).
- Removed the `svcagent` app, which crashed at every boot and only reports device data to Samsung (P33).
- Vibration works again (kernel fix in the vibrator driver).
- The Bixby key works: single, double and long press (P35).
- Removed Settings → Software update, which is useless on a custom ROM (P36).
- Removed Settings → Display → Motion smoothness, since the S10's screen only runs at 60 Hz (P37).
- KernelSU-Next: the manager shows "Working" (v3.4.0) at every boot without help, and root grants survive reboots (kernel fix).
- Known problem: face unlock doesn't work. It's been that way since the first builds and is common in One UI ports. Fixed in v16.1 (P39).

**Flashable zip** (around 4.7 GB). Before flashing anything, the installer checks your phone and automatically picks one of three paths:

- **Clean install** if `/data` is empty. It wipes and recreates the `keydata` and `keyrefuge` encryption partitions first, so you don't have to wipe keydata manually.
- **Dirty flash / update** that only writes the changed parts while keeping all your data and encryption keys intact.
- **Abort** (without touching anything) if it detects data from another ROM.

You can flash it directly from `/sdcard/TWRP/`, a USB drive (exFAT via OTG), or via `adb sideload` for updates (check [FLASHING](docs/FLASHING.md#order-for-the-v16-zip)).

Tested this on my own phone between Nov 29 and Dec 6, 2026. On Dec 6, I tested all three scenarios: a clean install over a formatted `/data` that still had leftover v15.1 keys, dirty-flashing v16 over v16, and making sure it safely aborts over an existing v15.1 setup. I also verified the dev flashes before and after using `chunk_check.py` (a personal script I haven't published).

## v15.1 (pre-release)

Built, flashed, and booted on 2026-11-24, then marked as a pre-release on 2026-11-28. It's basically v15 with just one file tweaked in `vendor`.

- **TWRP sticks around:** Stock vendor used to overwrite the recovery partition with Samsung recovery on boot, wiping out TWRP after the first normal boot. v15.1 disables that (P20).
- Packaged as a zstd-compressed flashable zip (4.39 GB), built using my own tool.

At release, I'd only verified that TWRP survived a single reboot. Booting into recovery via button combo and doing a clean flash from stock haven't been tested yet.

## v15 (unreleased)

Wrapped up on 2026-11-24. This is v14 with changes to `product` and `system`. Flashed the zstd zip and booted up on 2026-11-24 with zero bootloops.

- Status bar icons don't overlap with the camera cutout anymore across WQHD+, FHD+, and HD+ (P17, P18).
- **Dolby Atmos:** Swapped out the S20's Dolby libraries for the S10's own. Sounds just like stock S10 now, and the speakers sound noticeably better (P19).
- **Known issue:** T Scan occasionally throws a "Camera failed" error and won't save results. Reported on 2026-11-28 (forgot to note the exact build), already fixed in v16.

Tested on 2026-11-23: mobile data, SMS (both sending and receiving), sensors, fingerprint scanner, and auto-brightness. Checked the status bar in portrait on 2026-11-23 and in landscape on 2026-11-24.

## v14 (unreleased)

The first daily-drivable build worth flashing. Tested on 2026-11-22.

- Boots on the SM-G973F: One UI 5.1 (S20 userland) running on top of the S10's Android 12 vendor.
- Fixed a first-boot loop when `userdata` is formatted as f2fs. This ROM requires ext4 (check [TROUBLESHOOTING](docs/TROUBLESHOOTING.md#first-boot-loops-and-the-second-boot-kicks-back-to-twrp)).
- Bluetooth audio works (A2DP) (P12 – P15).
- Cleaned up and reverted the temporary hacks that were only there to get early bring-up builds booting, then boot-tested it again (P16).

Tested on 2026-11-22: camera, CSC / OMC, Messages, USB (MTP and `adb`), Bluetooth (pairing, file transfers, AAC audio), two-way VoLTE calls (XL SIM), and incoming SMS (Indosat SIM).

## v13b (candidate, unreleased)

- **Bluetooth audio:** Added the legacy A2DP libraries for the S10 vendor's audio HAL and turned off A2DP offload (P12, P13).

## v13 (candidate, unreleased)

The very first build to boot normally on the SM-G973F.

- System is from the S20 (`G980FXXSNHYB1`), paired with the S10's vendor (`G973FXXSGHWC1`).
- Still had some bring-up workarounds active, like unauthorized `adb`. All of those were reverted in v14.

## v12 (bring-up, rollback point)

- Applied the S10's CSC (P05). Didn't log anything else for this build.

## v11 (bring-up, rollback point)

The first stable image.

- `adb` works, and Settings / Developer options stopped force-closing on their own.
- Audio works.
- Wi-Fi, web browsing, WebView, YouTube, sensors, USB, and Bluetooth all ran fine. Tested without a SIM card.

## v1 to v10 (bring-up)

Hand-patched builds just to get the phone to boot. Didn't keep individual notes for these.

# Installer package (this repository)

The v15, v15.1, and v16 zips were packed using my own builder, not the r5 builder in this repo. Since my builder skips the filesystem check, make sure to run **Wipe → Format Data** before your first boot, just like in [`docs/FLASHING.md`](docs/FLASHING.md).

## r4

Flashed on a phone on 2026-11-22: all seven images were written and read back correctly. The first boot looped because `userdata` was f2fs, and *Wipe → Format Data* before the first boot fixed it.

# Repository

## New layout

- `patches/`: one folder per change made by a tool. `installer/twrp/`: the installer.
- Restructure (2026-12-09): the general tools (`tools/`) and the tests on synthetic data (`tests/`) were removed. The P18 overlay builder now writes unsigned APKs, to be signed with Google's `zipalign` and `apksigner`.
- Development notes, the build log, investigation records and detailed patch notes are no longer in this repository. The patch numbers (P01 – P20) stay in this changelog.

## Tools added before the new layout

- `vendor_recovery_stub.sh` (P20), with tests
- the overlay builder and APK signing, `arsc_dump.py` and `product_overlay.sh` (P17, P18), with tests
- my build tools translated to English, `patch_bytes.py`, and tests on synthetic data
