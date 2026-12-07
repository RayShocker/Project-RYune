# Troubleshooting

Each entry: what you see, why, and what to do. Most entries come from one real device (SM-G973F in TWRP 3.7.1_12-ExtremeXT_v4);
the entry on the messages of the compressed package describes what the installer is written to do, and says so.

## First boot loops, the second boot goes to TWRP
`userdata` is f2fs, but the ROM mounts `/data` only as ext4. The cleaner formats `userdata` as f2fs, so this happens whenever the cleaner ran last.
Do **TWRP → Wipe → Format Data** before the first boot. Package r5 of this repository does it by itself as its last step, when it finds the wrong filesystem.
The images on the phone are fine; after Format Data the same images boot.

## After Format Data, the phone starts once and returns to TWRP, with a message about `keydata`
Seen often on the author's phone with v16 (development), after **TWRP → Wipe → Format Data** and a reboot; in the end Android booted.
Samsung keeps the encryption keys of `/data` in the `keydata` partition (with a copy in `keyrefuge`), and Format Data in TWRP empties only `userdata`.
The likely cause is old keys that do not fit the new `/data`; that is **not proven**.
The v16 zip re-creates `keydata` and `keyrefuge` empty by itself on a clean install, before it writes the ROM; on the maintainer's phone
the first boot after it went straight into Android (2026-12-06). With the v15.1 zip, also wipe them after Format Data:
**TWRP → Wipe → Advanced Wipe**, tick **Keydata** and **Keyrefuge** (the swipe **Factory Reset** on the Wipe screen empties them too).
Do not wipe `keydata` or `keyrefuge` by hand while `/data` holds data you want: without its keys that data cannot be read again.

## Installer stops with "Nothing was written"
Every check runs before the first write, so this is a safe stop. Read the line above it, and the full log:
`adb pull /tmp/v14_install.log`. Typical causes: the device is not a `beyond1lte`, the battery is below 25 %, the partition layout is not the expected one
([`PARTITIONS.md`](PARTITIONS.md)), or a partition could not be unmounted.

## Do not repack or recompress the zip
The installer reads each image as one byte range of the zip file, because TWRP's own `unzip` cannot handle an entry that large.
A zip that was extracted and zipped again, or recompressed, will make the installer stop at its self-test. Download it again instead.

## TWRP cannot read `/data` after Android has booted
Seen once, on the author's phone: after Android had booted, TWRP could not read `/data` (`Permission denied`).
The likely reason is that this TWRP does not support the encryption Android used on `/data`; that is **not proven**.
What worked: **Wipe → Format Data**, `adb push` of the zip to `/sdcard/`, install, and only then the first boot of Android.
So put the zip on the phone before the first boot, or use a USB flash drive on an OTG adapter: one formatted exFAT worked with v16 (2026-12-06). It must be exFAT or ext4, because the zip is larger than 4 GiB. A microSD card was **not tried**.

For an update of v16, `adb sideload` also works (2026-12-07): the zip is read from the PC, not from `/sdcard`.

## TWRP is gone after the first normal boot (v15 and earlier)
On v15 and earlier, the stock vendor rewrites the recovery partition with the Samsung recovery at every boot, so TWRP disappears.
Fixed in v15.1. On v15.1, TWRP was still there after one boot; on v16 (development) it stayed through many boots (2026-12-05).

## Messages of the compressed package
Not seen on a phone; this is what the installer is written to say. Everything before the first write ends with `Nothing was written`, so it is a safe stop:
`… inside the zip is damaged or unreadable` (copy the zip again), `… decompresses to the wrong data although the zip bytes are intact` and the `zstd self-test …` messages (the embedded `zstd` does not work in this TWRP).
After the first write the installer can stop with `… decompress-and-write failed` or `… read-back does NOT match` and `Partition … is now inconsistent; run this package again.`
Do not reboot into the system then: run the package again, which hashes each partition and rewrites the ones that differ. `adb pull /tmp/v14_install.log` shows where it stopped.

## Windows `adb` does not see the phone in TWRP
If the phone is also attached to WSL through a USB bridge, the two compete for it. Detach it from WSL and use Windows `adb`.
If it still does not show up, run `setprop sys.usb.config none; setprop sys.usb.config adb` in the TWRP terminal on the phone and try again.

## Ringtone, notification and system sounds are silent, and the volume sliders are grey
Seen once (v15), right after the first boot. Do Not Disturb was on in *priority only* mode. Switch Do Not Disturb off; the sounds and the sliders came back.
What switched it on is not known.

```sh
adb shell settings get global zen_mode      # 1 = priority only, 0 = off
adb shell cmd notification set_dnd off
```

## T Scan: sometimes "Camera failed" and the result is not saved
Seen on v15 and on early v16, more often in dim light. Fixed in v16 (development): a time limit in the S20 camera's low-light processing was too tight for the S10's chip, and the limit was raised. The S20's document-scan service and the parts it needs were added to the vendor as well. Tested in dim light on 2026-12-05: 0 failures in 7 scans.

## The camera app closes after a photo with the ultra-wide lens
Seen on early v16, after HDR photos with the ultra-wide (0.5×): every time in bright, high-contrast scenes, now and then in dim light. Fixed in v16 (development): the S20's multi-frame processing expected the S20's exposure sequence and, in dim light, read past the top edge of the frame. Tested on 2026-12-05: no crash in 33 photos.

## KernelSU-Next manager says "not working" after some boots, and root grants are lost
Seen on v16 kernels before 2026-12-06: the manager only came back after being opened or force-stopped several times, modules still loaded, and `su` from `adb shell` was refused after every reboot. KernelSU could not open files in the encrypted `/data` at boot, so it did not find the manager and saved the root grants empty. Fixed in the kernel of v16 (development), 2026-12-06: tested on four boots. After updating the kernel, grant root again once where it was lost.

## Reporting a problem
Say which build you run (v15.1, …), what you did and what you saw. A boot that failed can often be read afterwards from `/proc/last_kmsg`:

```sh
adb exec-out cat /proc/last_kmsg > last_kmsg.txt
```

Logs like these can contain serial numbers and IMEI. Do not post them publicly without removing those first.
