# Project RYune

Project RYune builds **RYuneROM**, a **One UI 5.1** (Android 13) port for the **Samsung Galaxy S10 (SM-G973F, `beyond1lte`, Exynos 9820)**.
This repo holds the patch tools, the installer, and the user docs. RYuneROM is the ROM they produce.

The userland is ported from a Galaxy S20 (SM-G980F, One UI 5.1) running on top of the S10's stock Android 12 vendor. All images are built straight from Samsung firmware using the scripts in this repo. Everything borrowed from other projects is credited below under [Credits and sources](#credits-and-sources).

> **v16 is finally my first stable release!** Everything before this was beta. Minor bugs might still pop up in daily use, and I'll squash them in v16.1 and later updates.

## Status

**v16** is the current stable release (2026-12-06). It runs the RayCore kernel, and Samsung Health works right alongside Secure Folder (including heart rate, SpO2, and stress measurements).
Before flashing anything, the zip checks your phone and either runs a clean install, does a dirty flash/update that keeps your data, or safely aborts if it detects data from another ROM ([details](docs/FLASHING.md#order-for-the-v16-zip)).

I tested everything myself on a single SM-G973F, so expect some unlisted quirks or bugs. You can check what changed in each build over in [`CHANGELOG.md`](CHANGELOG.md).

## Install

Head over to [`docs/FLASHING.md`](docs/FLASHING.md) for instructions (fair warning: a clean install wipes everything on your phone). If you run into trouble, check [`docs/TROUBLESHOOTING.md`](docs/TROUBLESHOOTING.md).

## Safety

Flashing always carries the risk of bricking your phone, so you're doing this at your own risk. The installer only writes to system, product, vendor, boot, dtb, dtbo, and vbmeta, verifies everything it flashes, and never touches keystorage, odm, optics, prism, omr, or any other partition.
The only exception is that r5 can reformat userdata / cache to ext4 at the very end if they're using the wrong filesystem.
The v16 zip only recreates keydata and keyrefuge during a clean install, and never touches them on an update.

Flash as rarely as you can, because UFS storage has a limited write life.

## Credits and sources

None of this is included in the repository.

**Firmware (Samsung's)**

| Role | Device | Firmware | Notes |
| --- | --- | --- | --- |
| Base: the S10's own vendor | Galaxy S10, SM-G973F (Exynos 9820, `beyond1lte`) | `G973FXXSGHWC1` | One UI 4.1, Android 12 |
| Donor: the userland | Galaxy S20, SM-G980F (Exynos 990) | `G980FXXSNHYB1` | One UI 5.1, Android 13, CSC `XSP` |

**Recovery, repartition and cleaner (used for flashing)**

- TWRP `3.7.1_12-ExtremeXT_v4`, the ExtremeXT build for Exynos 9820 devices.
  Device tree: [ExtremeXT/android_device_samsung_exynos9820](https://github.com/ExtremeXT/android_device_samsung_exynos9820)
  (based on The TWRP Open Source Project, Apache-2.0).
- The repartitioner and the cleaner are published, with their original authors credited, in
  [RayShocker/exynos9820-repartitioner](https://github.com/RayShocker/exynos9820-repartitioner). The originals are the
  "Exynos 9820/9825 Re-Partition ZIP" (`repartition.sh`, Apache-2.0: "Written by @Astrako", "Adapted to 9810 by @xxmustafacooTR and @JeyKul", "Adapted to 9820 by @ExtremeXT and @david42069")
  and the "Exynos 9820/9825 Partition Cleaner ZIP" (`cleanup.sh`, Apache-2.0: "Written by @ExtremeXT and @david42069"), used in the
  [ExtremeXT/ExtremeROM](https://github.com/ExtremeXT/ExtremeROM) installation procedure. See [`docs/PARTITIONS.md`](docs/PARTITIONS.md) and [`docs/CLEANER.md`](docs/CLEANER.md).

**Kernel (v16)**

- RayCore-KRNL v2.0, GPL-2.0, built on the YuROM Ultra kernel for Exynos 9820. That kernel ships without KernelSU, so I added KernelSU-Next (v3.4.0) and SUSFS back for RYuneROM.
  Source of the kernel in the v16 zip:
  [RayShocker/kernel_samsung_exynos9820_ryune, tag `ryunerom-v16`](https://github.com/RayShocker/kernel_samsung_exynos9820_ryune/tree/ryunerom-v16).
  How to build it: [`RYUNEROM_BUILD.md`](https://github.com/RayShocker/kernel_samsung_exynos9820_ryune/blob/ryunerom-v16/RYUNEROM_BUILD.md).

**Compression**

- Zstandard `zstd` 1.5.7: [facebook/zstd](https://github.com/facebook/zstd), dual-licensed BSD-3-Clause / GPL-2.0. A static aarch64 build travels inside my compressed zip so TWRP can decompress the images. See [`THIRD-PARTY-NOTICES.md`](THIRD-PARTY-NOTICES.md).

**Knox patches (v16)**

- Inspired by [KnoxPatch](https://github.com/salvogiangri/KnoxPatch).

**Assistance**

I built this project with some help from Claude (Anthropic) for scripting, log analysis, testing, and documentation.

## License

GNU GPLv3 or later (GPL-3.0-or-later) for the scripts, patches, shim source and documentation in this repository. Check [LICENSE](LICENSE) for details.
It does not cover Samsung firmware or the Samsung lines and bytes quoted in the patches, third-party recovery, repartition and cleaner packages, `zstd` ([notice](THIRD-PARTY-NOTICES.md)), or the kernel (GPL-2.0, [source linked above](#credits-and-sources)).
