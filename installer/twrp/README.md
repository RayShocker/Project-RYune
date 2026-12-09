# TWRP installer for release v14

Two main files here:

- `make_twrp_zip.sh`: the **builder**. Runs on your PC (Linux / WSL), reads from `release/v14/`, and outputs `release/v14_twrp/<zip>`. It never touches your phone directly.
- `update-binary.in`: the **template** for the script that actually runs *inside TWRP*. The builder populates the tables and hashes, then saves it as `META-INF/com/google/android/update-binary`.

No edify, no `block_image_update`, and no `ziptool` needed. It's just a plain shell script relying solely on what TWRP already includes (toybox).

## Build

```sh
sudo apt install e2fsprogs python3        # debugfs pulls the ROM fstab straight out of vendor.img
PORT=\$HOME/port bash installer/twrp/make_twrp_zip.sh
```

| Variable | Default | Meaning |
| --- | --- | --- |
| `PORT` | `$HOME/port` | project directory holding `release/v14` |
| `R` | `release/v14` | folder containing the seven images and `SHA256SUMS` |
| `OUT` | `release/v14_twrp` | output directory (the build aborts if it already exists) |
| `VER` | `v14-r5` | version string displayed by the installer |
| `ZIPNAME` | `S10-OneUI5.1-v14-beyond1lte-TWRP-r5.zip` | output file name |

The builder will print out the filesystem table it parsed from the ROM's fstab. Give it a read, because that table dictates what the installer verifies on your phone.
It **refuses to build** if anything looks ambiguous or unsafe, such as:

- `userdata` or `cache` only supporting something other than ext4 (the installer can only reformat as ext4),
- no usable `userdata` entry in the fstab,
- any mention of `keystorage` in the fstab, or a repair row targeting anything besides `userdata` / `cache`.

Zip layout: `update-binary`, an empty `updater-script`, `README.txt`, `MANIFEST.txt`, `SHA256SUMS`, `RELEASE-NOTES.txt`
(copied straight from the release folder), followed by the images ordered from smallest to largest. Everything is **stored** uncompressed (using zip64 for the huge images), meaning each file sits in one continuous byte range inside the zip.

## What the installer does

1. **Tools and self-tests**: verifies the available TWRP binaries and tests the zip-reading logic against the actual zip file.
2. **Device check**: confirms the device is `beyond1lte`, battery is at least 25%, every by-name symlink maps to the expected `sdaNN` block, and partition sizes match.
3. **Filesystem check (read-only)**: inspects the first 4 KiB of `userdata`, `cache`, and every other partition mounted by the ROM's fstab. It figures out what needs formatting and aborts before writing anything if something looks unexpected.
4. **Unmount**: unmounts the target partitions (stops immediately if any refuse to unmount).
5. **Hash**: verifies the SHA256 hash of every image directly from the zip.
6. **Flash**: compares blocks, writes only what actually changed, flushes buffers, then reads back to verify.
7. **Repair** (only runs if step 3 flagged a wrong filesystem, and strictly limited to `userdata` / `cache`): unmounts, runs `mke2fs -t ext4 -F`, re-probes, and confirms it's ext4.

If anything fails before the very first write, your phone stays completely untouched. You'll only see a success message once every single row across every table finishes cleanly.

## Design quirks learned the hard way

TWRP runs Android mksh and toybox 0.8.4 under the hood. All of these broke on a real device, so the script actively avoids them:

- **Redirecting to two-digit file descriptors** (`>&31`) gets rejected. Screen output in TWRP has to go through `/proc/self/fd/NN` instead.
- **Here-documents** require a writable temp folder. TWRP doesn't have one, causing the loop to get silently skipped. Tables are looped using `for … in` instead.
- **`unzip -p`** tries to buffer the entire file in RAM and crashes on the 8.9 GB `system.img`. Since the zip is uncompressed (stored), the script reads byte ranges directly.
- **toybox `dd bs=4M` over a pipe** triggers an overflow (`Bad address`). Writes never go through a pipe: `dd` reads directly from the zip using `iflag=skip_bytes,count_bytes` with separate `ibs=` and `obs=` flags. (The `conv=4` line you'll see in the logs is just harmless `dd` debug noise.)
- **`mke2fs`** refuses to format a mounted partition, so the repair step unmounts first and safely bails out (rather than forcing it) if unmounting fails.

## My own release packages (not in this folder)

The v15 and v15.1 zips were built using my personal builder rather than the script here. It follows the exact same core approach (plain shell script, hashes verified before writing, read-back checks after every write, strictly touching only the seven named partitions), but packs each image as a zstd stream alongside a static aarch64 `zstd` binary inside the zip. It also skips the filesystem check completely, meaning it never formats `userdata` / `cache` and doesn't use a `/tmp/v14_keep_data` flag.

## What the sandbox tests can't prove

The test suite (see [`../../tests/installer`](../../tests/installer)) runs against plain files on a PC using real mksh and toybox where possible. Two behaviors can only be proven on an actual device:

1. **Whether `umount /data` works in TWRP** while TWRP still has the zip open. Since the zip lives on `/sdcard` (which sits on `/data`), formatting it happens right at the end after all partitions are already written and verified. If unmounting fails, the installer simply stops and asks you to run *Wipe → Format Data* manually instead of forcing anything.
2. **Whether TWRP's built-in `mke2fs` exists and matches Format Data.** It uses `-t ext4 -F` right now, which still needs to be cross-checked against `tune2fs -l /dev/block/by-name/userdata` on a partition freshly formatted by TWRP itself.

## Safety rules enforced by the builder and tests

Check [`../../docs/PARTITIONS.md`](../../docs/PARTITIONS.md) for the full breakdown. To sum it up: images are only ever flashed to seven specific partitions, auto-repair is strictly restricted to formatting `userdata` and `cache` as ext4, and everything else remains strictly read-only.