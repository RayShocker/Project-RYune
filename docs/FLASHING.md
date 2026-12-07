# Flashing RYuneROM (SM-G973F)

Everything here wipes the phone, except an update from v16 to a later v16.x zip. UFS storage wears with every write, so read it all first and flash once.

## Before you start

- Recovery: **TWRP** that boots on the S10. The author's own tests used TWRP 3.7.1_12 ExtremeXT v4.
- The partition layout of [`PARTITIONS.md`](PARTITIONS.md); for v16, `system` must be at least 8500 MiB ([see below](#order-for-the-v16-zip)). Get it with the repartitioner and the cleaner from
  [RayShocker/exynos9820-repartitioner](https://github.com/RayShocker/exynos9820-repartitioner) (not part of this repository).
  The repartitioner **destroys all data** on the phone. The ROM installer does not repartition: it checks the layout and stops before writing if it is not the expected one.
- `adb` on your PC. If you also use WSL, keep the USB bridge to WSL **off** while Windows `adb` talks to TWRP, otherwise the two fight over the device.
- Battery at 25 % or more (the installer refuses to start below that).
- The ROM zip. The v16 zip is about 4.7 GB and the v15.1 zip 4.39 GB; neither fits on a FAT32 card or stick (4 GiB limit). For a clean install put
  it in `/sdcard/TWRP/` (`adb push`, or MTP from the PC); for an update of v16, with `adb sideload` or on a USB flash drive formatted exFAT, on an OTG adapter.

## Order for the v16 zip

The v16 zip decides by itself whether it installs fresh or updates, before it writes anything. It looks at `/data` and at the
partitions where Samsung keeps the encryption keys of `/data` (`keydata` and its copy `keyrefuge`), and then:

| What it finds on the phone | What it does |
| --- | --- |
| `/data` is empty (just formatted) | **clean install**: re-creates `keydata` and `keyrefuge` empty first, then writes the ROM. `/data` is kept as it is (formatted only if it is not ext4). |
| an installed v16, with its own keys | **update**: writes only the parts of the ROM that changed. Your data and keys are not touched. |
| another ROM, stock, or v15.x still installed in `/data` | **stops**, and nothing is written: this ROM cannot open that data. |
| files of a first boot that never finished | **stops**, and nothing is written. |

When it stops, back up what you need, do **TWRP → Wipe → Format Data** (type `yes`) and install the zip again.
It never erases your data by itself.

**First install.** Your data is wiped. A USB flash drive is **optional** here: the zip can simply go to `/sdcard/TWRP/`.

*From stock firmware:*

1. **TWRP → Install →** `Exynos9820_Repartitioner_Custom.zip`. **Required**: the ROM needs the layout of [`PARTITIONS.md`](PARTITIONS.md).
   It reboots to recovery by itself.
2. **TWRP → Wipe → Format Data** (type `yes`).
3. **TWRP → Install →** `Exynos9820_cleaner.zip`. It empties every partition except EFS and reboots to recovery by itself.
4. **TWRP → Wipe → Format Data** (type `yes`) once more, after that automatic reboot.
5. Copy the ROM zip to `/sdcard/TWRP/` (`adb push`, or MTP from the PC). Do it after step 4: Format Data empties `/sdcard`.
6. *(Optional, recommended)* dry run: `adb shell touch /tmp/ryune_dryrun`, then install as in step 7. Nothing is written; it should say
   `CLEAN`. Then `adb shell rm /tmp/ryune_dryrun`.
7. **TWRP → Install →** the ROM zip → swipe. Wait for `DONE (clean): …`.
8. **TWRP → Wipe → Format Data** (type `yes`).
9. **Reboot → System.** The first boot takes longer.

*From another ROM* (the layout is already there):
**Format Data → `Exynos9820_cleaner.zip`** (reboots by itself) **→ Format Data → copy the zip to `/sdcard/TWRP/` → Install the ROM zip →
Format Data → Reboot → System.**

> **Check the size of `system` first.** Many repartitioner zips that circulate make a `system` partition of about 7 GB. The `system` image
> of this ROM is 8,912,896,000 bytes (8500 MiB, about 8.9 GB), so it does not fit there. The installer then stops before it writes anything,
> with `!! STOPPED: partition system (… B) is smaller than the image (8912896000 B)`. If the install fails because a partition is too small,
> or with another layout error, flash `Exynos9820_Repartitioner_Custom.zip` from
> [RayShocker/exynos9820-repartitioner](https://github.com/RayShocker/exynos9820-repartitioner) (`system` 8500 MiB, `vendor` and `product`
> 1500 MiB each). It **wipes all data**. Then continue with the order *from stock firmware*, from step 2.

**Update** (from v16 to a later v16.x zip). Your data is kept; do **not** Format Data.

After Android has booted, TWRP cannot read `/sdcard` ([why](TROUBLESHOOTING.md#twrp-cannot-read-data-after-android-has-booted)),
so the zip comes from the PC (`adb sideload`) or from a USB flash drive.

With `adb sideload` (no flash drive needed):

1. *(Optional)* dry run: `adb shell touch /tmp/ryune_dryrun` **before** step 2 (`adb shell` does not work while sideload runs);
   it should say `UPGRADE`.
2. **TWRP → Advanced → ADB Sideload**; leave *Wipe Dalvik Cache* and *Wipe Cache* off; swipe.
3. On the PC: `adb sideload <the zip>`. Wait for `DONE (upgrade): …`, then **Reboot → System**.

With a USB flash drive:

1. Copy the zip to a USB flash drive (exFAT, on an OTG adapter; the zip is about 4.7 GB, so FAT32 does not work).
2. In TWRP's Install screen tap **Select Storage → USB OTG**.
3. *(Optional)* dry run as above; it should say `UPGRADE`.
4. **TWRP → Install →** the zip → swipe. Wait for `DONE (upgrade): …`, then **Reboot → System**.

If the installer stops after it has started writing, install the zip again until it says `DONE`; do not reboot into the system before that.

Flag files for the v16 zip (create with `adb shell touch`, before starting the install):

| File | Effect |
| --- | --- |
| `/tmp/ryune_dryrun` | check everything, write nothing, and say what it would do (wins over the other flag) |
| `/tmp/ryune_force` | rewrite every part of the seven image partitions even if it is already identical (still checked first and read back) |

Full log: `/tmp/ryune_install.log` (`adb pull /tmp/ryune_install.log`, or copy it to the flash drive before you reboot).
`/tmp` lives in RAM, so the flags and the log are gone after TWRP reboots.

Tested on the maintainer's phone (2026-12-06): a clean install over a just-formatted `/data` that still held keys of v15.1 (booted into
Android without returning to TWRP), an update of v16 over v16 (data and keys kept), and the stop over an installed v15.1. On 2026-12-07 the update of v16 over v16 also ran with `adb sideload`
(a dry run and a real run; every part was already identical, so nothing had to be written). A clean install with
`adb sideload` was not tried.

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

For the v15.1 zip and the r5 package (the v16 zip has its own flags, [see above](#order-for-the-v16-zip)):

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
- The full log is `/tmp/v14_install.log`: `adb pull /tmp/v14_install.log` (for the v16 zip: `/tmp/ryune_install.log`).
- More in [`TROUBLESHOOTING.md`](TROUBLESHOOTING.md).
