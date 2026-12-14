# Patches

One folder per change that is made by a tool. The number is the patch number used in the [CHANGELOG](../CHANGELOG.md).
Changes that are not made by a tool here have no folder.

Every tool works on images or mounted images on the PC (Linux / WSL) and does **not** write to the phone.
Those that edit an image work on a copy, check it with `e2fsck`, and print the 4 KiB blocks and chunks that differ.
How to call each one is at the top of its file.

| Folder | Patch | Image | What it changes | Needs |
| --- | --- | --- | --- | --- |
| [`P01-P03_identity/`](P01-P03_identity/) | P01–P03 | `system` | `patch1.sh`: device identity set to the S10's (`patch_identity.py`), the S10's feature files and root entries; backs up what it replaces | mounts, sudo |
| [`P04_apex-flatten/`](P04_apex-flatten/) | P04 | `system` | `apex_flatten.py`: turns `.apex` / `.capex` files into directories | root, python3 |
| [`P12-P13_a2dp/`](P12-P13_a2dp/) | P12, P13 | `system` | `a2dp_odm.sh`: legacy A2DP libraries into `/odm/lib` of the system image (not the `odm` partition). `a2dp_prop.sh`: A2DP offload switched off by property | mounts, sudo |
| [`P17-P18_statusbar/`](P17-P18_statusbar/) | P17, P18 | `product` | `product_overlay.sh`: removes an overlay APK from, or adds one to, `/product/overlay`. `build_statusbar_rro.py`: builds `RYuneStatusBar.apk` (`final`) or the three test overlays (`bench`). `statusbar_bench.bat`: switches the test overlays on the phone and saves what it reads | mounts, sudo, python3, `zipalign` and `apksigner` (Android SDK build-tools); the bench needs Windows `adb` |
| [`P20_recovery-stub/`](P20_recovery-stub/) | P20 | `vendor` | `vendor_recovery_stub.sh`: replaces `/vendor/bin/install-recovery.sh` with a stub, so the stock recovery is no longer written back at boot | mounts, sudo |
| [`P21-P24_knox/`](P21-P24_knox/) | P21–P24 | `system` | `.patch` files: `services.jar`, `samsungkeystoreutils.jar` and `knoxsdk.jar` (smali), `build.prop` (Inspired by [KnoxPatch](https://github.com/salvogiangri/KnoxPatch)) | `baksmali`, `smali` |
| [`P25-P27_hrm/`](P25-P27_hrm/) | P25–P27 | `system` | `README.md`: the files added from the S10 | – |
| [`P29_tscan/`](P29_tscan/) | P29 | `vendor` | `README.md`: the files added from the S20, the byte patches and renames, the `manifest.xml` and `vendor_sepolicy.cil` lines | – |
| [`P30-P34_camera/`](P30-P34_camera/) | P30–P32, P34 | `system`, `vendor` | `README.md`: the byte patches, the files added from the S20, the VINTF fragment, the `vendor_sepolicy.cil` line | – |
| [`P33_svcagent-removal/`](P33_svcagent-removal/) | P33 | `system` | `README.md`: the files removed | – |
| [`P35_bixby-key/`](P35_bixby-key/) | P35 | `system` | `P35_services.patch`: `services.jar` (smali), on top of `P21_services.patch` | `baksmali`, `smali` |
| [`P39_face-unlock/`](P39_face-unlock/) | P39 | `vendor`, `system` | `libsfshim.patch`: the face unlock shim. `README.md`: the files added, the byte patches and renames, the `floating_feature.xml` line | `git`, `aarch64-linux-gnu-gcc` |

`build_statusbar_rro.py` needs `rrolib.py` from the same folder and writes unsigned APKs; sign them with `zipalign` and `apksigner`.

## All patches

Every change of the ROM, in order, in one line each; the detail is kept in the maintainer's notes. P01 – P16 are in v14, P17 – P19 were added in v15, P20 in v15.1,
P21 – P37 belong to v16, and P38 – P39 to v16.1. A folder above exists only for the changes made by a published tool or patch.

| # | Build | Image | What it changes |
| --- | --- | --- | --- |
| P01 | up to v12 | `system` | device identity set to the S10 (`beyond1`, `SM-G973F`) |
| P02 | up to v12 | `system` | the S10's feature files and camera effect library replace the S20's |
| P03 | up to v12 | `system` | a few root entries copied from the S10's system image when missing |
| P04 | up to v12 | `system` | APEX modules flattened into directories |
| P05 | up to v12 | `product` | `/product/omc` taken from the S10's CSC (`XID`) |
| P06 | removed v12 → v13 | `system` | SELinux: two permissive bring-up lines removed |
| P07 | v11, rewritten v12 → v13 | `system` | the bring-up debug init script reduced to a few lines that mark on-device signing as done |
| P08 | v12 → v13 | `system` | file owners normalised to the S20's (else the S10's); special bits and capabilities put back |
| P09 | by v13 | `system` | SELinux: two policy lines kept on purpose (removing them bootloops) |
| P10 | v11 | `system` | audio policy: one instruction changed in the audio policy library |
| P11 | v13 | `vbmeta` | `vbmeta` rebuilt as a small unsigned image with verification switched off |
| P12 | v13b | `system` | legacy A2DP (Bluetooth audio) libraries in `/odm/lib` of the system image |
| P13 | v13b | `system` | A2DP offload switched off by property |
| P14 | v14 | `system` | Bluetooth: one instruction in the Bluetooth library, so the offload flag stays off |
| P15 | v14 | `system` | SELinux: one rule so Bluetooth audio reaches the audio HAL |
| P16 | v11 and v14 | `system` | bring-up settings reverted (secure, not debuggable, adb authorisation on) |
| P17 | v15 | `product` | the S20's framework overlay removed (wrong camera cutout) |
| P18 | v15 | `product` | RYune status bar overlay: the S10's camera cutout and status bar margins |
| P19 | v15 | `system` | the S10's own Dolby libraries replace the S20's |
| P20 | v15.1 | `vendor` | the stock recovery is no longer written back at boot, so TWRP stays |
| P21 | v16 | `system` | Knox patch |
| P22 | v16 | `system` | Knox patch |
| P23 | v16 | `system` | Knox patch (Inspired by [KnoxPatch](https://github.com/salvogiangri/KnoxPatch)) |
| P24 | v16 | `system` | Knox patch |
| P25 | v16 | `system` | heart rate and SpO2 declared as features (the S10's feature files) |
| P26 | v16 | `system` | Samsung Health Service from the S10 |
| P27 | v16 | `system` | the S10's heart-rate / SpO2 algorithm library |
| P28 | v16 | `vendor` | meant to put the vendor's security stack back to the S10's stock files; it changes no file (they were already there) |
| P29 | v16 | `vendor` | T Scan: the S20's document-scan (snap) service, the libraries and models it needs |
| P30 | v16 | `system` | two time limits in the S20's multi-frame camera processing raised to suit the S10's chip (T Scan "Camera failed") |
| P31 | v16 | `vendor` | local tone mapping runs again: the S10's library gets a memory heap its kernel has |
| P32 | v16 | `system` | ultra-wide multi-frame photos no longer crash: the S10's exposure sequence, plus two guards |
| P33 | v16 | `system` | the SVCAgent app removed (it crashed at every boot and only reports device data to Samsung) |
| P34 | v16 | `vendor` | the S20's hardware image-correction (GDC) service added, so multi-frame photos are aligned by the chip instead of the processor |
| P35 | v16 | `system` | the S10's Bixby key works: `services.jar` now sends the key to the Bixby app, as on the stock S10 (the S20 has no Bixby key) |
| P36 | v16 | `system` | the FotaAgent app (Samsung's firmware update client) is removed, and with it Settings → Software update, of no use on a custom ROM |
| P37 | v16 | `system` | Settings → Display → Motion smoothness removed: the S10's screen runs only at 60 Hz, so Settings now acts as on a 60 Hz phone |
| P38 | v16.1 | `product` | multi-CSC: the 88 customer codes of the S10's open-market CSC (OXM) added next to XID; default BTU |
| P39 | v16.1 | `vendor`, `system` | face unlock: the S20 face HAL works with the S10's own face engine through a shim; the face enrol screen's punch-hole type in `floating_feature.xml` |
