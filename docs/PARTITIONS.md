# Partition map and write rules (SM-G973F)

Pulled straight from an SM-G973F using `ls -l /dev/block/by-name`. Since the `sdaNN` numbers can vary on a different unit or partition layout, the installer never trusts this table blindly. It verifies that every by-name symlink actually points to the expected `sdaNN` block and that each partition has enough room, stopping before writing anything if something is off.

| by-name | device | by-name | device | by-name | device |
| --- | --- | --- | --- | --- | --- |
| bota0 | sda1 | nad_refer | sda17 | steady | sda9 |
| bota1 | sda2 | persistent | sda18 | system | sda25 |
| bota2 | sda8 | misc | sda19 | uh | sda10 |
| bota3 | sda24 | keyrefuge | sda20 | uhcfg | sda11 |
| boot | sda14 | keydata | sda21 | up_param | sda5 |
| cache | sda31 | dqmdbg | sda22 | userdata | sda34 |
| cp_debug | sda33 | vbmeta | sda23 | vendor | sda26 |
| cpefs | sdd1 | odm | sda28 | dtb | sda12 |
| efs | sda3 | prism | sda29 | dtbo | sda13 |
| keystorage | sda6 | optics | sda30 | recovery | sda15 |
| param | sda4 | omr | sda32 | radio | sda16 |
| product | sda27 | sec_efs | sda7 | | |

## Where this layout comes from

My phone had already been repartitioned using `Exynos9820_Repartition.zip` ("Exynos 9820/9825 Re-Partition ZIP") before I started this project. It isn't included in this repo, though you can find the full credits over in the [`README`](../README.md#credits-and-sources).
The exact copy I used: sha256 `6a2cdbf8de732fdd1f4b413ea803b8bf1975a566b63dd572ad57030bfd8322c6`, containing `repartition.sh` dated 2025-09-25.

Here is what its script does (read directly from the zip; I didn't re-measure the sizes on the phone):

1. Runs only on G970, G973, G975, G977, N970, N971, N975, and N976 (checks the bootloader name), then waits 15 seconds while warning you that it wipes all data;
2. Unmounts the partitions and deletes `vendor`, `product`, `odm`, `prism`, `optics`, `cache`, `omr`, `cp_debug`, `cp2_debug`, `spu`, and `userdata` (whichever ones exist);
3. Expands `system` up to 13000 MiB;
4. Recreates the partitions back-to-back in this exact order and size (MiB): `vendor` 1500, `product` 1500, `odm` 4, `prism` 600, `optics` 30, `cache` 600, `omr` 50, `cp_debug` 5, followed by `cp2_debug` 5 and `spu` 50 **only if they existed before**, and finally `userdata` taking up whatever space is left;
5. Reboots back into recovery and tells you to flash the Partition Cleaner ZIP ([`CLEANER.md`](CLEANER.md)).

That creation order lines up with the table above: `system` sda25, then `vendor` sda26, `product` sda27, `odm` sda28, `prism` sda29, `optics` sda30, `cache` sda31, `omr` sda32, `cp_debug` sda33, and `userdata` sda34. Since the S10 doesn't have `cp2_debug` or `spu`, they aren't listed in the table.

## What the installer is allowed to touch

| Class | Partitions | Allowed |
| --- | --- | --- |
| **Image write** | `system` sda25, `product` sda27, `vendor` sda26, `boot` sda14, `dtb` sda12, `dtbo` sda13, `vbmeta` sda23 | compare, write, and read back to verify |
| **Re-create as ext4** | `userdata` sda34, `cache` sda31 | only if the detected filesystem doesn't match what the ROM fstab expects, strictly as the final step, and only as ext4 |
| **Report only** | every other partition mounted by the ROM fstab (like `efs`, `keydata`, `keyrefuge`) | inspect the first 4 KiB, warn if something looks off, never write |
| **Never** | `keystorage` sda6 | completely omitted from the installer; the builder refuses to compile if the ROM fstab mentions it |
| **Never** | `odm` sda28, `optics` sda30, `prism` sda29, `omr` sda32 | safe to read and log, never written |

All of these rules are enforced by the test suite: the builder flat-out refuses to generate a zip that mentions `keystorage`, and the tests ensure no restricted partition sneaks outside the read-only report table while confirming only two `dd of=` write operations exist (strictly for flashing images and nothing else).

Keep in mind that the third-party cleaner running *before* the installer formats `odm`, `prism`, `optics`, and `omr` as empty ext4 partitions ([`CLEANER.md`](CLEANER.md)). That's purely the cleaner doing its job; the RYuneROM installer never writes to them.

## Where the ROM asks for these

The vendor init script `/vendor/etc/init/init.exynos9820.rc` triggers `mount_all /vendor/etc/fstab.exynos9820`, which dictates which partitions get mounted and with what filesystem. The builder extracts this file directly from `vendor.img` via `debugfs`, so the checks dynamically follow the ROM itself rather than relying on a hardcoded list.