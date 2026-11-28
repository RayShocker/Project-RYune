# Flashing RYuneROM (SM-G973F)

Everything here wipes the phone. UFS storage wears with every write, so read it all first and flash once.

## Before you start

- Recovery: **TWRP** that boots on the S10. The author's own tests used TWRP 3.7.1_12 ExtremeXT v4.
- The partition layout of [`PARTITIONS.md`](PARTITIONS.md). Get it with the repartitioner and the cleaner from
  [RayShocker/exynos9820-repartitioner](https://github.com/RayShocker/exynos9820-repartitioner) (not part of this repository).
  The repartitioner **destroys all data** on the phone. The ROM installer does not repartition: it checks the layout and stops before writing if it is not the expected one.
- `adb` on your PC. If you also use WSL, keep the USB bridge to WSL **off** while Windows `adb` talks to TWRP, otherwise the two fight over the device.
- Battery at 25 % or more (the installer refuses to start below that).
- The ROM zip. The v15.1 zip is 4.39 GB, which does not fit on a FAT32 card or stick (4 GiB limit); push it with `adb` as below.

## Order for the v15.1 zip (pre-release)

This is the maintainer's procedure. All data on the phone is wiped. It was installed and booted on one SM-G973F; this exact sequence, from stock to first boot, was not recorded as one run.

1. Only if you come from stock firmware: **TWRP → Wipe → Format Data** (type `yes`) → reboot to recovery. Otherwise go directly to step 2.
2. **TWRP → Install →** `Exynos9820_Repartitioner.zip`. It reboots by itself.
3. **TWRP → Wipe → Format Data** (type `yes`) → reboot to recovery.
4. **TWRP → Install →** `Exynos9820_cleaner.zip`. It reboots by itself.
5. **TWRP → Wipe → Format Data** (type `yes`). The cleaner leaves `userdata` as f2fs; Format Data makes it ext4, which the ROM needs ([why](TROUBLESHOOTING.md#first-boot-loops-the-second-boot-goes-to-twrp)).
6. `adb push` the ROM zip to `/sdcard/` **before the first Android boot** (after Android has booted, TWRP may not be able to read `/data`: [see here](TROUBLESHOOTING.md#twrp-cannot-read-data-after-android-has-booted)).
7. **TWRP → Install →** the ROM zip → swipe. When it says `DONE`: **TWRP → Wipe → Format Data** (type `yes`).
8. Reboot to system. The first boot takes a long time.

If the installer stops after it has started writing, run the package again until it says `DONE`; do not reboot into the system before that.

## Order for the r5 package of this repository

r5 has not been run on a phone yet (see the [CHANGELOG](../CHANGELOG.md#r5)).

1. **TWRP → Wipe → Format Data.** Type `yes`.
2. Flash `Exynos9820_Cleaner.zip` (not part of this repository, see [`CLEANER.md`](CLEANER.md)). It reboots into recovery by itself; wait for TWRP.
3. Push the ROM zip **before the first Android boot**: `adb push S10-OneUI5.1-v14-beyond1lte-TWRP-r5.zip /sdcard/`
4. *(Optional, recommended)* dry run: `adb shell touch /tmp/v14_dryrun`, then install the zip as in step 5.
   Nothing is written; it checks the zip, the device, every partition and the filesystems, and says what it would do.
   Read `adb pull /tmp/v14_install.log`, then `adb shell rm /tmp/v14_dryrun`.
5. **TWRP → Install →** the zip → swipe. Wait for

   ```
   DONE: 7 of 7 partitions checked; 7 written (read-back verified), 0 already identical.
   Safe to reboot into the system.
   ```

6. Reboot to system. The first boot takes a long time.

r5 formats `userdata` (and `cache`) as ext4 by itself, as the last step, only if the filesystem it finds there is wrong.
With an older package (r4 or earlier) do **TWRP → Wipe → Format Data** once more after step 5, before the first boot.

## Flag files (create with `adb shell touch`, before starting the install)

| File | Effect |
| --- | --- |
| `/tmp/v14_dryrun` | check everything, write and format nothing (wins over every other flag) |
| `/tmp/v14_force` | rewrite all seven image partitions even if they are already identical (still hashed first and read back) |
| `/tmp/v14_keep_data` | r5 only: never format `userdata` / `cache`; only warn (the summary then says `ACTION REQUIRED`) |

The names keep `v14` in every version. `/tmp` lives in RAM and disappears when TWRP reboots, so the flags never survive a reboot.

## When something goes wrong

- The installer stops with a message and **nothing is written** if any check fails before the first write
  (wrong device, low battery, partition mismatch, a hash that does not match, a partition that cannot be unmounted).
- If it stops *after* images were written, it says so and tells you not to reboot until it has finished.
- If it cannot unmount `/data` to format it, it stops and asks you to do **Wipe → Format Data** by hand. It never forces a lazy unmount.
- The full log is `/tmp/v14_install.log`: `adb pull /tmp/v14_install.log`.
- More in [`TROUBLESHOOTING.md`](TROUBLESHOOTING.md).
