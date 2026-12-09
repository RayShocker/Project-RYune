# Flashing RYuneROM (SM-G973F)

Everything below wipes your phone, unless you're updating from v16 to a newer v16.x zip. UFS storage wears out with every write, so read through the whole guide first and flash once.

## Before you start

- **Recovery:** Any **TWRP** that boots on the S10. I ran all my tests on TWRP 3.7.1_12 ExtremeXT v4.
- **Partition layout:** Needs to match [`PARTITIONS.md`](PARTITIONS.md). For v16, `system` has to be at least 8500 MiB ([more on this below](#order-for-the-v16-zip)). Grab the repartitioner and cleaner zips from [RayShocker/exynos9820-repartitioner](https://github.com) (not hosted in this repo).
  Fair warning: the repartitioner **wipes everything** on your device. The ROM installer won't repartition for you; it just checks the layout and stops before writing if things don't match.
- **`adb` on your PC:** If you use WSL, keep the USB bridge to WSL **off** while Windows `adb` is talking to TWRP, otherwise they'll fight over the connection.
- **Battery:** At least 25% (the installer won't start if you're below that).
- **The ROM zip:** The v16 zip is around 4.7 GB and v15.1 is 4.39 GB, so neither will fit on a FAT32 SD card or USB stick (due to the 4 GiB file size limit). For a clean install, push it to `/sdcard/TWRP/` (`adb push` or via MTP from your PC). For updating v16, use `adb sideload` or an exFAT-formatted USB drive via OTG.

## Order for the v16 zip

Before flashing anything, the v16 zip checks your phone to decide whether to run a clean install or an update. It inspects `/data` along with the partitions where Samsung stores `/data` encryption keys (`keydata` and its backup `keyrefuge`), then does one of the following:

| What it finds on the phone | What it does |
| --- | --- |
| `/data` is empty (freshly formatted) | **Clean install:** recreates `keydata` and `keyrefuge` empty first, then flashes the ROM. Leaves `/data` alone unless it isn't ext4, in which case it reformats it. |
| An existing v16 install with its own keys | **Update (dirty flash):** writes only the parts that changed. Your personal data and keys stay completely untouched. |
| Another ROM, stock firmware, or v15.x still sitting in `/data` | **Aborts** without writing anything, since this ROM can't decrypt or use that data. |
| Leftover files from an incomplete first boot | **Aborts** without writing anything. |

Whenever it aborts, back up whatever you need, run **TWRP → Wipe → Format Data** (type `yes`), and flash the zip again. It will never wipe your data on its own.

**First install.** This wipes all your data. A USB flash drive is **optional** here since you can just put the zip in `/sdcard/TWRP/`.

*Coming from stock firmware:*

1. **TWRP → Install →** `Exynos9820_Repartitioner_Custom.zip`. **Required:** the ROM needs the layout from [`PARTITIONS.md`](PARTITIONS.md). It will reboot back into recovery on its own.
2. **TWRP → Wipe → Format Data** (type `yes`).
3. **TWRP → Install →** `Exynos9820_cleaner.zip`. This wipes every partition except EFS and automatically reboots back into recovery.
4. **TWRP → Wipe → Format Data** (type `yes`) one more time after that automatic reboot.
5. Copy the ROM zip over to `/sdcard/TWRP/` (via `adb push` or MTP from your PC). Make sure to do this after step 4, since Format Data wipes `/sdcard`.
6. *(Optional, recommended)* Dry run: run `adb shell touch /tmp/ryune_dryrun`, then flash the zip just like in step 7. Nothing gets written, and it should output `CLEAN`. Afterward, remove the flag with `adb shell rm /tmp/ryune_dryrun`.
7. **TWRP → Install →** select the ROM zip → swipe. Wait until you see `DONE (clean): …`.
8. **TWRP → Wipe → Format Data** (type `yes`).
9. **Reboot → System.** First boot takes a while, so be patient.

*Coming from another custom ROM* (you already have the right partition layout):
**Format Data → `Exynos9820_cleaner.zip`** (reboots by itself) **→ Format Data → copy zip to `/sdcard/TWRP/` → Install ROM zip → Format Data → Reboot → System.**

> **Double-check your `system` partition size first.** Plenty of repartitioner zips floating around only set `system` to about 7 GB. This ROM's `system` image is 8,912,896,000 bytes (8500 MiB, roughly 8.9 GB), so it simply won't fit there. If it's too small, the installer stops before writing anything with `!! STOPPED: partition system (… B) is smaller than the image (8912896000 B)`. If you hit this or any other layout error, flash `Exynos9820_Repartitioner_Custom.zip` from [RayShocker/exynos9820-repartitioner](https://github.com) (`system` 8500 MiB, `vendor` and `product` 1500 MiB each). Keep in mind this **wipes all data**. Once done, follow the *coming from stock firmware* steps starting from step 2.

**Updating** (from v16 to a newer v16.x zip). This keeps all your data, so do **not** Format Data.

Once Android boots up, TWRP can no longer read `/sdcard` ([here's why](TROUBLESHOOTING.md#twrp-cannot-read-data-after-android-has-booted)), so you'll need to flash from your PC (`adb sideload`) or a USB flash drive.

Using `adb sideload` (no USB drive required):

1. *(Optional)* Dry run: run `adb shell touch /tmp/ryune_dryrun` **before** step 2 (`adb shell` won't work once sideload is active). It should say `UPGRADE`.
2. **TWRP → Advanced → ADB Sideload**; leave *Wipe Dalvik Cache* and *Wipe Cache* unchecked, then swipe.
3. On your PC, run `adb sideload <zip-filename>`. Wait for `DONE (upgrade): …`, then tap **Reboot → System**.

Using a USB flash drive:

1. Copy the ROM zip onto an exFAT-formatted USB drive and plug it in via OTG (the zip is ~4.7 GB, so FAT32 won't work).
2. In TWRP's Install menu, tap **Select Storage → USB OTG**.
3. *(Optional)* Dry run just like above; it should output `UPGRADE`.
4. **TWRP → Install →** select the zip → swipe. Wait for `DONE (upgrade): …`, then tap **Reboot → System**.

If the installer happens to stop after it has already started writing, flash the zip again until you get a `DONE` message. Do not reboot into Android before that.

Flag files for the v16 zip (create these via `adb shell touch` before starting the flash):

| File | Effect |
| --- | --- |
| `/tmp/ryune_dryrun` | checks everything, writes nothing, and tells you what path it would take (overrides the other flag) |
| `/tmp/ryune_force` | rewrites every block of the seven image partitions even if they already match (still verifies and reads back) |

Full install log: `/tmp/ryune_install.log` (grab it with `adb pull /tmp/ryune_install.log` or copy it to your USB stick before rebooting).
Since `/tmp` lives in RAM, both the flags and logs disappear as soon as TWRP reboots.

Tested on my own phone (2026-12-06): ran a clean install over a freshly formatted `/data` that still had leftover v15.1 keys (booted straight into Android without kicking back to TWRP), dirty-flashed v16 over v16 (kept all data and keys), and verified it safely aborts over an existing v15.1 setup. On 2026-12-07, I also tested updating v16 over v16 via `adb sideload` (both a dry run and an actual flash; since every block already matched, nothing needed rewriting). Haven't tested a clean install over `adb sideload` yet.

## Order for the v15.1 zip (pre-release)

This is the routine I used. It wipes all data on the phone. I got it installed and booted on one SM-G973F, though I didn't log the entire run from stock to first boot in a single go.

1. Only if coming from stock firmware: **TWRP → Wipe → Format Data** (type `yes`) → reboot to recovery. Otherwise skip straight to step 2.
2. **TWRP → Install →** `Exynos9820_Repartitioner.zip`. Reboots on its own.
3. **TWRP → Wipe → Format Data** (type `yes`) → reboot to recovery.
4. **TWRP → Install →** `Exynos9820_cleaner.zip`. Reboots on its own.
5. **TWRP → Wipe → Format Data** (type `yes`). The cleaner leaves `userdata` as f2fs, and Format Data switches it back to ext4 which this ROM requires ([why](TROUBLESHOOTING.md#first-boot-loops-the-second-boot-goes-to-twrp)).
6. Push the ROM zip to `/sdcard/` using `adb push` **before booting Android for the first time** (once Android boots, TWRP probably won't be able to read `/data`: [details](TROUBLESHOOTING.md#twrp-cannot-read-data-after-android-has-booted)).
7. **TWRP → Install →** select the ROM zip → swipe. Once it prints `DONE`, go to **TWRP → Wipe → Format Data** (type `yes`).
8. Reboot to system. First boot takes quite a while.

If the installer stops mid-write, flash the zip again until it says `DONE`. Don't reboot into the system before that happens.

## Order for the r5 package of this repository

I haven't run r5 on a real phone yet (check the [CHANGELOG](../CHANGELOG.md#r5)).

1. **TWRP → Wipe → Format Data.** Type `yes`.
2. Flash `Exynos9820_Cleaner.zip` (not hosted in this repo, see [`CLEANER.md`](CLEANER.md)). It reboots back into recovery on its own, so wait for TWRP.
3. Push the ROM zip **before the first Android boot**: `adb push S10-OneUI5.1-v14-beyond1lte-TWRP-r5.zip /sdcard/`
4. *(Optional, recommended)* Dry run: run `adb shell touch /tmp/v14_dryrun`, then flash the zip like in step 5. Nothing gets written; it just checks the zip, device, partitions, and filesystems, then tells you what it would do. Check `adb pull /tmp/v14_install.log`, then clean up with `adb shell rm /tmp/v14_dryrun`.
5. **TWRP → Install →** select the zip → swipe. Wait for:

   ```
   DONE: 7 of 7 partitions checked; 7 written (read-back verified), 0 already identical.
   Safe to reboot into the system.
   ```

6. Reboot to system. First boot takes a long time.

r5 automatically formats `userdata` (and `cache`) to ext4 as its final step, only if it detects the wrong filesystem.
If you're using an older build (r4 or earlier), make sure to run **TWRP → Wipe → Format Data** one more time after step 5 before your first boot.

## Flag files (create with `adb shell touch`, before starting the install)

These apply to the v15.1 zip and the r5 package (the v16 zip uses its own flags, [listed above](#order-for-the-v16-zip)):

| File | Effect |
| --- | --- |
| `/tmp/v14_dryrun` | checks everything, writes and formats nothing (overrides every other flag) |
| `/tmp/v14_force` | rewrites all seven image partitions even if they already match (still hashes first and verifies after) |
| `/tmp/v14_keep_data` | r5 only: skips formatting `userdata` / `cache` and just warns you instead (the summary will show `ACTION REQUIRED`) |

The filenames still use `v14` across all versions. Since `/tmp` lives in RAM and clears out when TWRP reboots, these flags never stick around after a reboot.

## When something goes wrong

- If any pre-flight check fails before the first write (wrong device, low battery, partition mismatch, bad hash, or a partition that refuses to unmount), the installer stops with an error message and **nothing is touched**.
- If it stops *after* already writing some images, it will warn you clearly and tell you not to reboot until the flash completes.
- If it fails to unmount `/data` for formatting, it stops and asks you to run **Wipe → Format Data** manually. It will never force a lazy unmount.
- Full logs are saved at `/tmp/v14_install.log` (`adb pull /tmp/v14_install.log`, or `/tmp/ryune_install.log` for the v16 zip).
- Check [`TROUBLESHOOTING.md`](TROUBLESHOOTING.md) for more fixes.