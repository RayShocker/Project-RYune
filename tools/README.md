# Tools

General tools of the build: they take the firmwares apart, look inside them, build `vbmeta` images and APKs, and write images during development.
The tools that make one specific change to the ROM are in [`../patches/`](../patches/README.md). All of them need your own firmware (Samsung's, not included).

> **Nothing here writes to the phone, except `flash-dev/`**, which is for development (see below).
> The phone is flashed by the TWRP installer in [`../installer/twrp`](../installer/twrp/README.md).

| Folder | Tool | What it does | Needs |
| --- | --- | --- | --- |
| `extract/` | `lpunpack.py` | Unpacks a **raw** (not sparse) `super` image into its logical partitions: `python3 lpunpack.py super.raw.img OUTDIR [name ...]` | python3 |
| | `mount_all.sh` | Loop-mounts the S20 images and the S10 images read-only and the working image read-write under `$PORT/mnt` | sudo |
| `inspect/` | `compare1.sh` | S10 vendor vs S20 vendor: VNDK / SDK levels, VINTF manifests, directory layout, sizes | mounts, sudo |
| | `compare2.sh` | S10 system vs S20 system: identity properties, `floating_feature.xml`, `camera-feature.xml`, file lists | mounts, sudo |
| | `needed.py` | Shared libraries that the ELF files of a vendor image need and that neither the vendor nor the system image provides | python3, `readelf` |
| | `vintf_clients.py` | For every HAL in the S10 vendor manifest: does the S20 system have the client-side interface library? | python3 |
| | `apex_inv.py` | Lists APEX files: compressed or not, module name and version, payload filesystem, size | python3 |
| | `scan_magic.py` | Looks for compression / archive signatures inside a file (a ramdisk, say) | python3 |
| | `vbmeta_info.py` | Prints the header and the descriptors of a `vbmeta` image | python3 |
| `vbmeta/` | `make_min_vbmeta.py` | A minimal unsigned `vbmeta` (`v1` drops the hash descriptors, `v2` keeps only property and command line) | python3 |
| | `make_unsigned_vbmeta.py` | An unsigned `vbmeta` that keeps all descriptors | python3 |
| `apk/` | `arsc_dump.py` | Reads an APK's resource table and manifest without Android tools: one line per value, `--find TEXT`, `--diff A B`, `--manifest`. Read-only | python3 |
| | `rrolib.py` | Reads and writes the `resources.arsc` of a runtime overlay the way `aapt2` does; refuses what it does not understand | python3 |
| | `apkv2.py`, `sign_apk.py` | APK signature scheme v2: `apkv2.py verify APK`, and v1 + v2 signing of a plain zip (a throw-away key if none is given) | python3, openssl |
| `bytes/` | `patch_bytes.py` | Patches a few bytes only if the file is exactly what is expected (optionally also checks the hash before and after) | python3 |
| | `sepol_fix.py` | Finds SELinux mapping lines that no longer resolve; works on **copies** and only reports | `secilc` |
| `flash-dev/` | `write_chunks.sh`, `fix_blocks.py` | Write an image to the phone in chunks over `adb` in TWRP and verify each chunk by hash. **Only `system` and `product`**; anything else is refused before `adb` is called | adb, a phone in TWRP |

Every tool starts with a comment that says what it does and how to call it.

## The working folder

The tools expect one project folder, `$PORT` (default `$HOME/port`):

```
$PORT/
  s20/super/{system,vendor,product,odm}.img   S20 logical partitions (from lpunpack.py)
  s10/{system,vendor}.img, boot.img, dt.img   S10 stock images
  s10/csc/product.img                         S10 CSC product image
  build/                                      the images being built
  backup/                                     rollback points (read-only copies)
  release/vNN/                                a frozen release: the seven images + SHA256SUMS + CATATAN.txt
  mnt/                                        mount points
  scratch/                                    reports and temporary results
```

Variables: `PORT` everywhere; the others a tool uses are explained at its top. Anything that mounts uses `sudo`, so a scratch machine or WSL is the place for it.

## `flash-dev/`: writing one image during development

Not the way to install a build; the installer is. Phone in TWRP, the partition **not mounted**, and only one `adb` talking to it (Windows or WSL, not both).

```sh
VERIFY=1 bash tools/flash-dev/write_chunks.sh IMAGE PART BLOCKS_PER_CHUNK TOTAL_BLOCKS     # compare only; ends with "failed: <chunks>"
python3 tools/flash-dev/fix_blocks.py IMAGE PART BLOCKS_PER_CHUNK CHUNK...                 # rewrite only the 4 KiB blocks that differ
VERIFY=1 bash tools/flash-dev/write_chunks.sh IMAGE PART BLOCKS_PER_CHUNK TOTAL_BLOCKS     # must end with "failed:" and nothing after it
```

The image tools in `patches/` print the chunks that differ, for this step. Rollback is the same with the previous image.
Do not reboot while a chunk is still listed as failed.

## Not included

`avbtool.py` is Google's, from the Android Open Source Project (`external/avb`); no tool here calls it.
