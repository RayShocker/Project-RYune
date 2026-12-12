# Troubleshooting

Each entry breaks down what happens, why it occurs, and how to fix it. Most of these were encountered directly on my own device (SM-G973F running TWRP 3.7.1_12-ExtremeXT_v4). The section on compressed package errors simply outlines how the installer is coded to behave.

## First boot loops, and the second boot kicks back to TWRP
`userdata` is currently formatted as f2fs, whereas this ROM only mounts `/data` as ext4. Since the cleaner script formats `userdata` as f2fs, you'll hit this whenever the cleaner was the last thing you ran.
Just run **TWRP → Wipe → Format Data** before booting Android for the first time. Package r5 in this repo handles this automatically as its final step whenever it detects the wrong filesystem.
The ROM images themselves are completely fine; once you Format Data, they'll boot right up.

## After Format Data, the phone boots once and drops back to TWRP with a `keydata` error
I ran into this quite a bit during early v16 development right after doing **TWRP → Wipe → Format Data** and rebooting, though Android eventually booted up.
Samsung stores `/data` encryption keys inside the `keydata` partition (with a backup in `keyrefuge`), and TWRP's Format Data only wipes `userdata`. The likely culprit is leftover encryption keys clashing with the freshly formatted `/data`, though I haven't **100% proven** this.
On a clean install, the v16 zip automatically wipes and recreates `keydata` and `keyrefuge` before flashing anything, and on my phone (2026-12-06) it booted straight into Android on the first try. If you're flashing v15.1, wipe them manually right after Format Data: go to **TWRP → Wipe → Advanced Wipe**, check **Keydata** and **Keyrefuge** (swiping **Factory Reset** on the main Wipe screen clears them too).
Never wipe `keydata` or `keyrefuge` manually if `/data` has files you want to keep, because wiping those keys makes your data permanently unreadable.

## Clean install: the first boot stops with `enablefilecrypto_failed`
Happened once on my phone with the v16 zip (2026-12-12).
Fix: **TWRP → Wipe → Advanced Wipe**, check **Keydata** and **Keyrefuge** and swipe, then **Wipe → Format Data**.

## Installer stops with "Nothing was written"
All pre-flight checks happen before anything gets written to disk, so this is a completely safe abort. Check the message right above it, and pull the full log to see what triggered it:
`adb pull /tmp/v14_install.log`. Common culprits: wrong device (not `beyond1lte`), battery under 25%, mismatched partition layout ([`PARTITIONS.md`](PARTITIONS.md)), or a partition refusing to unmount.

## Do not repack or recompress the zip
The installer reads each image directly as a single contiguous byte range inside the zip file because TWRP's built-in `unzip` chokes on files that large.
If you extract and re-zip it, or recompress it, the installer will fail its self-test and abort. Just download a fresh copy instead.

## TWRP cannot read `/data` after Android has booted
Saw this once on my own phone: as soon as Android booted up once, TWRP lost access to `/data` (`Permission denied`).
Most likely, this TWRP build doesn't support the encryption format Android applies to `/data`, though that's **unconfirmed**.
What worked for me: **Wipe → Format Data**, push the zip to `/sdcard/` via `adb push`, flash it, and only boot into Android afterward.
Make sure to copy the zip over before your first boot, or flash from an OTG USB drive formatted as exFAT (tested and working with v16 on 2026-12-06). It has to be exFAT or ext4 since the zip exceeds 4 GiB. Haven't tested a microSD card yet.

For updating v16, `adb sideload` also works great (tested 2026-12-07) since it streams the zip straight from your PC instead of reading `/sdcard`.

## TWRP gets overwritten after the first normal boot (v15 and earlier)
On v15 and older builds, the stock vendor overwrites the recovery partition with stock Samsung recovery on every normal boot, wiping out TWRP.
This was fixed in v15.1. On v15.1, TWRP survived a reboot, and on v16 (dev builds) it stayed intact across multiple reboots (2026-12-05).

## Compressed package error messages
Haven't hit these on a real phone yet; this is just what the installer is programmed to output. Anything failing before the first write ends with `Nothing was written`, meaning your phone wasn't touched:
`… inside the zip is damaged or unreadable` (re-copy the zip), `… decompresses to the wrong data although the zip bytes are intact`, and the `zstd self-test …` errors (meaning the bundled `zstd` binary isn't happy with this TWRP).
If it stops *after* writing begins, you'll see `… decompress-and-write failed` or `… read-back does NOT match` alongside `Partition … is now inconsistent; run this package again.`
Whatever you do, don't reboot into Android if this happens. Just flash the zip again; it will re-hash each partition and only rewrite the mismatched ones. You can check `adb pull /tmp/v14_install.log` to see exact details on where it stopped.

## Windows `adb` doesn't detect the phone in TWRP
If your phone is also hooked up to WSL via a USB bridge, Windows and WSL will fight over the connection. Disconnect it from WSL so Windows `adb` can grab it.
If it still doesn't appear, open TWRP's built-in terminal on your phone and run `setprop sys.usb.config none; setprop sys.usb.config adb`, then try again.

## Ringtone, notification, and system sounds are muted, and volume sliders are greyed out
Ran into this once on v15 right after first boot. Do Not Disturb had turned itself on in *priority only* mode. Turning DND off brought all sounds and volume sliders right back.
Still not sure what toggled it on in the first place.

```sh
adb shell settings get global zen_mode      # 1 = priority only, 0 = off
adb shell cmd notification set_dnd off
```

## T Scan: occasional "Camera failed" error without saving
Happened on v15 and early v16 builds, especially in low light. Fixed in v16 development: a timeout threshold in the S20 camera's low-light processing was too strict for the S10's chipset, so I bumped it up. I also ported over the S20's document-scan service and its required libraries into vendor. Tested in dim lighting on 2026-12-05 with 0 failures out of 7 scans.

## Camera app crashes after taking an ultra-wide photo
Occurred in early v16 builds right after snapping HDR shots with the ultra-wide lens (0.5×): consistently in bright, high-contrast scenes, and occasionally in low light. Fixed in v16 development: the S20's multi-frame pipeline expected S20-specific exposure sequences and was reading out of bounds at the top edge of the frame in dim light. Tested on 2026-12-05 with zero crashes across 33 shots.

## KernelSU-Next manager shows "not working" after reboot, and root permissions vanish
Happened on v16 kernels built before 2026-12-06: the manager app only started working after opening or force-closing it a few times, modules still loaded fine, and `su` in `adb shell` got denied on every boot. KernelSU couldn't read files inside the encrypted `/data` partition early during boot, so it failed to detect the manager and wiped out saved root grants. Fixed in the v16 kernel on 2026-12-06 (verified across four reboots). Once you update the kernel, just re-grant root permissions once for any apps that lost them.

## Reporting bugs or issues
Let me know which build you're on (v15.1, v16, etc.), what steps you took, and what happened. If a boot fails, you can usually grab the kernel panic/boot log afterward from `/proc/last_kmsg`:

```sh
adb exec-out cat /proc/last_kmsg > last_kmsg.txt
```

Keep in mind these logs can contain sensitive info like your serial number and IMEI, so scrub those out before sharing logs publicly.