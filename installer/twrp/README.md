# TWRP installer for release v14

Two files:

- `make_twrp_zip.sh`: the **builder**. Runs on a PC (Linux / WSL). Reads `release/v14/`, writes `release/v14_twrp/<zip>`. Never talks to a phone.
- `update-binary.in`: the **template** of the script that runs *inside TWRP*. The builder fills in the tables and the
  hashes and stores the result as `META-INF/com/google/android/update-binary`.

No edify, no `block_image_update`, no `ziptool`: a plain shell script that uses only what TWRP already has (toybox).

## Build

```sh
sudo apt install e2fsprogs python3        # debugfs reads the ROM fstab out of vendor.img
PORT=$HOME/port bash installer/twrp/make_twrp_zip.sh
```

| Variable | Default | Meaning |
| --- | --- | --- |
| `PORT` | `$HOME/port` | project folder that contains `release/v14` |
| `R` | `release/v14` | folder with the seven images and `SHA256SUMS` |
| `OUT` | `release/v14_twrp` | output folder (the build stops if it already exists) |
| `VER` | `v14-r5` | version string shown by the installer |
| `ZIPNAME` | `S10-OneUI5.1-v14-beyond1lte-TWRP-r5.zip` | file name |

The builder prints the filesystem table it found in the ROM's fstab. Read it: that table decides what the installer checks.
It **refuses to build** when it cannot be sure what to do, for example:

- `userdata` or `cache` is only available as something other than ext4 (the installer can only re-create ext4),
- the fstab has no usable `userdata` entry,
- the fstab mentions `keystorage`, or a repair row would name anything other than `userdata` / `cache`.

Zip layout: `update-binary`, an empty `updater-script`, `README.txt`, `MANIFEST.txt`, `SHA256SUMS`, `RELEASE-NOTES.txt`
(copied from the release folder), then the images from smallest to largest. Entries are **stored** (no compression),
with zip64 for the big ones, so that each entry is one contiguous byte range of the file.

## What the installer does

1. **Tools and self-tests**: checks the TWRP tools and proves the zip-reading method on the real zip.
2. **Device**: `beyond1lte`, battery ≥ 25 %, every by-name link points to the expected `sdaNN`, sizes fit.
3. **Filesystem check (read only)**: classifies `userdata`, `cache` and every other partition the ROM fstab mounts, by their first 4 KiB.
   Decides what must be repaired; stops before any write if the situation is not what the builder expected.
4. **Unmount** the image partitions (stops if one stays mounted).
5. **Hash** every image straight from the zip.
6. **Write**: compare, write only what differs, flush, read back and verify.
7. **Repair** (only if step 3 found a wrong filesystem, and only for `userdata` / `cache`): unmount, `mke2fs -t ext4 -F`, re-probe, require ext4.

Anything that fails before the first write changes nothing. Success is reported only when every row of every table was processed.

## Design constraints found the hard way

TWRP's `sh` is Android mksh and its tools are toybox 0.8.4. These all failed on a real device, so the script avoids them:

- **Redirection to a two-digit file descriptor** (`>&31`) is rejected. Output to the TWRP screen goes through `/proc/self/fd/NN`.
- **Here-documents** need a writable temp directory; TWRP has none, and the loop is silently skipped. Tables are iterated with `for … in`.
- **`unzip -p`** buffers the whole entry in RAM and aborts on the 8.9 GB `system.img`. The zip is stored, so the script reads byte ranges directly.
- **toybox `dd bs=4M` from a pipe** overflows (`Bad address`). Writes never pass through a pipe: `dd` reads from the zip with `iflag=skip_bytes,count_bytes` and separate `ibs=` / `obs=`.
  The `conv=4` line in the log is dd debug output and is harmless.
- **`mke2fs`** refuses a mounted device, so the repair step unmounts first and gives up (instead of forcing) if that fails.

## The author's own packages (not in this folder)

The v15 and v15.1 zips were made with the author's own builder, not with this one. It uses the same method (a plain shell script, hashes before the first write, a read-back after every write, only seven named partitions),
stores each image as one zstd stream with a static aarch64 `zstd` in the zip, and has no filesystem check: it never formats `userdata` / `cache` and has no `/tmp/v14_keep_data` flag.

## What the sandbox cannot prove

The tests (see [`../../tests/installer`](../../tests/installer)) run on a folder of plain files, with the real mksh and toybox
where available. Two things need a real phone:

1. **Whether `umount /data` succeeds in TWRP** while TWRP holds the zip open. The zip sits on `/sdcard`, which lives on the very
   partition that gets formatted; that is fine because everything has been written and verified by then. If the unmount fails,
   the installer stops and asks for *Wipe → Format Data* instead of forcing anything.
2. **Whether TWRP's own `mke2fs` exists and matches Format Data.** The options are `-t ext4 -F` for now; they are meant to be
   checked against `tune2fs -l /dev/block/by-name/userdata` of a partition that TWRP itself formatted.

## Safety rules enforced by the builder and by the tests

See [`../../docs/PARTITIONS.md`](../../docs/PARTITIONS.md). In short: images go to seven named partitions only, repair is limited to
`userdata` and `cache` and to ext4, and every other partition is read only.
