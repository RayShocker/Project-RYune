# The Exynos 9820 cleaner (and why it's mentioned here)

Before flashing the ROM, the guide in [`FLASHING.md`](FLASHING.md) uses a third-party zip called `Exynos9820_Cleaner.zip`. It's **not part of this repo**, but it's worth explaining because it sets up the exact partition state your phone is in right before the ROM installer kicks off.

## Who made it

The package is called *"Exynos 9820/9825 Partition Cleaner ZIP"*, *adapted to Exynos 9820 by @ExtremeXT and @david42069*.
The script inside (`cleanup.sh`) has an Apache-2.0 header and credits *"Written by @ExtremeXT and @david42069"* with no other authors listed. It's part of the [ExtremeROM](https://github.com) installation steps. Make sure to grab it directly from its original authors, not from this repo.

## What it actually does

It only runs on Exynos 9820/9825 Galaxy S10 and Note10 models (by checking the bootloader string for `G970`, `G973`, `G975`, `G977`, `N970`, `N971`, `N975`, or `N976`). Once triggered, it:

1. Force-unmounts `/system_root`, `/vendor`, `/product`, `/odm`, `/prism`, `/optics`, `/cache`, `/omr`, `/data`, and `/sdcard`,
2. Formats `system`, `vendor`, `product`, `odm`, `prism`, `optics`, `cache`, `omr`, `cp_debug`, `cp2_debug`, and `spu` as fresh, empty **ext4** partitions,
3. Formats `userdata` as **f2fs** (with project quota, extra attributes, and casefold enabled), then runs `sload_f2fs -t /data` on it,
4. Automatically reboots back into recovery after 5 seconds.

`cp2_debug` and `spu` don't exist in the S10's partition table (check [`PARTITIONS.md`](PARTITIONS.md)), so it simply skips formatting them on this device.
The script doesn't touch `keystorage`, `efs`, `keydata`, or `keyrefuge`.

## Why this matters for RYuneROM

- It formats `userdata` to **f2fs**, whereas this ROM's fstab expects **ext4**. That filesystem mismatch is what caused the first-boot bootloop early on ([details](TROUBLESHOOTING.md#first-boot-loops-and-the-second-boot-kicks-back-to-twrp)). The r5 installer catches this automatically and reformats `userdata` to ext4 at the very end.
- It wipes `odm`, `prism`, `optics`, and `omr` completely clean. The RYuneROM installer never writes to these four partitions; it only checks and logs them when mounted by the ROM's fstab. So if they show up empty after running the cleaner, that's completely normal.
- It reboots back to recovery on its own, so just wait for TWRP to load back up before sideloading or flashing the ROM zip.

## Do I actually need to run it?

For the exact flashing routine I tested on my own phone, yes: *Format Data → cleaner → ROM*. I haven't tested whether the ROM installs fine without running the cleaner first, so I'm not making any promises there.