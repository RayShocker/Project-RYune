# The Exynos 9820 cleaner (and why this project mentions it)

Before the ROM is flashed, the flashing procedure in [`FLASHING.md`](FLASHING.md) runs a third-party package called
`Exynos9820_Cleaner.zip`. It is **not part of this repository**, and it should be mentioned because it decides what state
the phone is in when the ROM installer starts.

## Who made it

The package identifies itself as *"Exynos 9820/9825 Partition Cleaner ZIP"*, *adapted to Exynos 9820 by @ExtremeXT and @david42069*.
The script inside (`cleanup.sh`) carries an Apache-2.0 header and the line *"Written by @ExtremeXT and @david42069"*; it names no other author. It is used in the
[ExtremeROM](https://github.com/ExtremeXT/ExtremeROM) installation procedure. Get it from its authors, not from this repository.

## What it does

It runs only on the Galaxy S10 / Note10 family of Exynos 9820/9825 (it checks the bootloader name for `G970`, `G973`, `G975`,
`G977`, `N970`, `N971`, `N975`, `N976`). Then it:

1. unmounts `/system_root`, `/vendor`, `/product`, `/odm`, `/prism`, `/optics`, `/cache`, `/omr`, `/data` and `/sdcard` (forced),
2. creates a fresh, empty **ext4** filesystem on `system`, `vendor`, `product`, `odm`, `prism`, `optics`, `cache`, `omr`, `cp_debug`, `cp2_debug` and `spu`,
3. creates **f2fs** on `userdata` (with project quota, extra attributes and casefold), then runs `sload_f2fs -t /data` on it,
4. reboots back into recovery after five seconds.

`cp2_debug` and `spu` are not in the S10's partition map (see [`PARTITIONS.md`](PARTITIONS.md)), so on this phone they have nothing to format.
The script does not name `keystorage`, `efs`, `keydata` or `keyrefuge`.

## Why it matters for RYune

- It leaves `userdata` as **f2fs**, but the ROM's fstab asks for **ext4**. That mismatch was the cause of the first-boot bootloop
  ([details](TROUBLESHOOTING.md#first-boot-loops-the-second-boot-goes-to-twrp)). Package r5 of the installer detects it and re-creates `userdata` as ext4 as its last step.
- It empties `odm`, `prism`, `optics` and `omr`. The RYuneROM installer never writes those four partitions; it only reads and
  reports them when the ROM fstab mounts them. If they are empty after the cleaner, that is the cleaner's doing.
- It reboots to recovery by itself, so after it finishes wait for TWRP to come back before you push the ROM zip.

## Is it required?

For the procedure used on the author's phone, yes: *Format Data → cleaner → ROM*. Whether the ROM would also install
without the cleaner has not been tested, and this documentation does not claim that it would.
