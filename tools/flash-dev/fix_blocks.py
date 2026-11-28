#!/usr/bin/env python3
"""DEVELOPMENT TOOL, not the installer: repair single 4 KiB blocks of a partition on a phone in TWRP, over adb.

Usage: fix_blocks.py FILE PARTITION BLOCKS_PER_CHUNK CHUNK [CHUNK ...]

For each chunk: read it back from the phone, compare with FILE block by block and rewrite only the blocks that differ,
verifying each one by hash. Used after write_chunks.sh reported a failed chunk.

  PARTITION  ONLY `system` and `product` are accepted; anything else is refused before adb is called.

Environment:
  ADB          adb executable (default: adb)
  BLK_LOCAL    local scratch file for one block (default: /tmp/blk_fix.bin)
  ADB_WINDOWS  set to 1 when ADB is the Windows adb.exe called from WSL: the scratch file path is then converted with
               `wslpath -w`. BLK_LOCAL must be on a drive Windows can see, for example /mnt/c/Users/<you>/blk_fix.bin.
Keep the WSL USB bridge off while Windows adb talks to TWRP.
"""
import hashlib
import os
import subprocess
import sys

ALLOWED = ("system", "product")
ADB = os.environ.get("ADB", "adb")
LOC = os.environ.get("BLK_LOCAL", "/tmp/blk_fix.bin")
FLUSH = "sync; echo 3 > /proc/sys/vm/drop_caches"


def die(msg):
    sys.exit("REFUSED: " + msg)


if len(sys.argv) < 5:
    sys.exit(__doc__)
F, PART = sys.argv[1], sys.argv[2]
if PART not in ALLOWED:
    die("partition '%s' is not allowed. Only %s can be written with this tool." % (PART, " and ".join(ALLOWED)))
try:
    CH = int(sys.argv[3])
    chunks = [int(x) for x in sys.argv[4:]]
except ValueError:
    die("BLOCKS_PER_CHUNK and the chunk numbers must be integers")
if CH <= 0 or any(c < 0 for c in chunks):
    die("BLOCKS_PER_CHUNK must be positive and chunk numbers must not be negative")
if not os.path.isfile(F):
    die("%s is not a file" % F)

if os.environ.get("ADB_WINDOWS") == "1":
    WIN = subprocess.run(["wslpath", "-w", LOC], capture_output=True, text=True, check=True).stdout.strip()
else:
    WIN = LOC


def dev(cmd):
    return subprocess.run([ADB, "exec-out", cmd], capture_output=True).stdout


bad_total = 0
for c in chunks:
    base = c * CH
    with open(F, "rb") as f:
        f.seek(base * 4096)
        want = f.read(CH * 4096)
    got = dev(f"{FLUSH}; dd if=/dev/block/by-name/{PART} bs=4096 skip={base} count={len(want)//4096} 2>/dev/null")
    if len(got) != len(want):
        print("chunk", c, ": read size", len(got), "!=", len(want))
        bad_total += 1
        continue
    blocks = [i for i in range(len(want) // 4096) if got[i*4096:(i+1)*4096] != want[i*4096:(i+1)*4096]]
    print("chunk", c, ": differing blocks =", len(blocks), flush=True)
    if len(blocks) > 3000:
        print("  too many, skipped")
        bad_total += 1
        continue
    for b in blocks:
        n = base + b
        data = want[b*4096:(b+1)*4096]
        with open(LOC, "wb") as out:
            out.write(data)
        push = subprocess.run([ADB, "push", WIN, "/tmp/blk_fix.bin"], capture_output=True)
        if push.returncode != 0:      # never write whatever an older push left behind
            print("  block", n, "FAILED (adb push)")
            bad_total += 1
            continue
        out = dev(f"dd if=/tmp/blk_fix.bin of=/dev/block/by-name/{PART} bs=4096 seek={n} count=1 2>/dev/null; {FLUSH}; "
                  f"dd if=/dev/block/by-name/{PART} bs=4096 skip={n} count=1 2>/dev/null | sha256sum")
        ok = bool(out.strip()) and out.decode().split()[0] == hashlib.sha256(data).hexdigest()
        if not ok:
            print("  block", n, "FAILED")
            bad_total += 1
print("done, failed blocks:", bad_total)
