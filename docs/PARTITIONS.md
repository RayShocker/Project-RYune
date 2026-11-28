# Partition map and write rules (SM-G973F)

Read from one SM-G973F with `ls -l /dev/block/by-name`. The `sdaNN` numbers can differ on another unit or layout,
so the installer does not trust this table blindly: it checks that every by-name link points to the expected
`sdaNN` and that the partition is big enough, and it stops before writing anything if not.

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

The phone had been repartitioned with `Exynos9820_Repartition.zip` ("Exynos 9820/9825 Re-Partition ZIP") before this project started.
It is not part of this repository; the credits are in the [`README`](../README.md#credits-and-sources).
Copy the author used: sha256 `6a2cdbf8de732fdd1f4b413ea803b8bf1975a566b63dd572ad57030bfd8322c6`, with `repartition.sh` dated 2025-09-25 inside.

What its script does (read from the zip; the sizes were not measured again on the phone):

1. only runs on G970, G973, G975, G977, N970, N971, N975, N976 (the bootloader name is checked); waits 15 seconds, warning that it destroys all data;
2. unmounts the partitions and deletes `vendor`, `product`, `odm`, `prism`, `optics`, `cache`, `omr`, `cp_debug`, `cp2_debug`, `spu` and `userdata` (those that exist);
3. grows `system` to 13000 MiB;
4. creates the partitions again, one after the other, in this order and size (MiB): `vendor` 1500, `product` 1500, `odm` 4, `prism` 600, `optics` 30, `cache` 600,
   `omr` 50, `cp_debug` 5, then `cp2_debug` 5 and `spu` 50 **only if they existed**, and `userdata` with all that is left;
5. reboots to recovery and tells you to flash the Partition Cleaner ZIP ([`CLEANER.md`](CLEANER.md)).

The order matches the table above: `system` sda25, then `vendor` sda26, `product` sda27, `odm` sda28, `prism` sda29, `optics` sda30, `cache` sda31, `omr` sda32,
`cp_debug` sda33 and `userdata` sda34. The S10 has no `cp2_debug` and no `spu`, which is why they are not in the table.

## What the installer may do with each partition

| Class | Partitions | Allowed |
| --- | --- | --- |
| **Image write** | `system` sda25, `product` sda27, `vendor` sda26, `boot` sda14, `dtb` sda12, `dtbo` sda13, `vbmeta` sda23 | compare, write, read back |
| **Re-create as ext4** | `userdata` sda34, `cache` sda31 | only if the filesystem found is not what the ROM fstab asks for, only as the last step, only to ext4 |
| **Report only** | every other partition the ROM fstab mounts (for example `efs`, `keydata`, `keyrefuge`) | read the first 4 KiB, warn if wrong, never write |
| **Never** | `keystorage` sda6 | does not appear in the installer at all; the builder refuses to build if the ROM fstab mentions it |
| **Never** | `odm` sda28, `optics` sda30, `prism` sda29, `omr` sda32 | may be read and reported, never written |

These rules are checked by the test suite: the builder refuses to produce a package that names `keystorage`, and the
tests verify that no forbidden partition appears outside the read-only report table and that exactly two `dd of=`
writes exist (images and nothing else).

The third-party cleaner that runs *before* the installer formats `odm`, `prism`, `optics` and `omr` as empty ext4 ([`CLEANER.md`](CLEANER.md)).
That is the cleaner's doing; the RYuneROM installer never writes them.

## Where the ROM asks for these

The vendor init script `/vendor/etc/init/init.exynos9820.rc` runs `mount_all /vendor/etc/fstab.exynos9820`, and that
fstab decides which partition is mounted with which filesystem. The builder reads it straight out of `vendor.img`
with `debugfs`, so the checks follow the ROM instead of a hand-typed list.
