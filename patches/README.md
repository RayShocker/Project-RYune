# Patches

One folder per change that is made by a tool. The number is the patch number used in the [CHANGELOG](../CHANGELOG.md).
Changes that are not made by a tool here have no folder.

Every tool works on images or mounted images on the PC (Linux / WSL) and does **not** write to the phone.
Those that edit an image work on a copy, check it with `e2fsck`, and print the 4 KiB blocks and chunks that differ (for [`tools/flash-dev`](../tools/README.md#flash-dev-writing-one-image-during-development)).
How to call each one is at the top of its file.

| Folder | Patch | Image | What it changes | Needs |
| --- | --- | --- | --- | --- |
| [`P01-P03_identity/`](P01-P03_identity/) | P01–P03 | `system` | `patch1.sh`: device identity set to the S10's (`patch_identity.py`), the S10's feature files and root entries; backs up what it replaces | mounts, sudo |
| [`P04_apex-flatten/`](P04_apex-flatten/) | P04 | `system` | `apex_flatten.py`: turns `.apex` / `.capex` files into directories | root, python3 |
| [`P12-P13_a2dp/`](P12-P13_a2dp/) | P12, P13 | `system` | `a2dp_odm.sh`: legacy A2DP libraries into `/odm/lib` of the system image (not the `odm` partition). `a2dp_prop.sh`: A2DP offload switched off by property | mounts, sudo |
| [`P17-P18_statusbar/`](P17-P18_statusbar/) | P17, P18 | `product` | `product_overlay.sh`: removes an overlay APK from, or adds one to, `/product/overlay`. `build_statusbar_rro.py`: builds `RYuneStatusBar.apk` (`final`) or the three test overlays (`bench`). `statusbar_bench.bat`: switches the test overlays on the phone and saves what it reads | mounts, sudo, python3, openssl; the bench needs Windows `adb` |
| [`P20_recovery-stub/`](P20_recovery-stub/) | P20 | `vendor` | `vendor_recovery_stub.sh`: replaces `/vendor/bin/install-recovery.sh` with a stub, so the stock recovery is no longer written back at boot | mounts, sudo |

`build_statusbar_rro.py` uses the libraries in [`tools/apk/`](../tools/apk/).
