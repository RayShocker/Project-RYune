#!/usr/bin/env python3
"""Patch a few bytes in a binary, but only if the file is exactly what we expect.

Usage: patch_bytes.py FILE OFFSET OLD_HEX NEW_HEX [--sha256-before EXPECTED_BEFORE] [--sha256 EXPECTED_AFTER] [--dry-run]

  OFFSET   byte offset in the file, decimal or 0x-hex
  OLD_HEX  the bytes that must be there now (hex, spaces allowed); anything else = refuse, file untouched
  NEW_HEX  the replacement, same length as OLD_HEX
  --sha256-before  refuse (and leave the file untouched) unless the file, as it is now, has this sha256
  --sha256         refuse (and leave the file untouched) unless the patched file has this sha256
  --dry-run  check everything, write nothing

The file is changed in place and keeps its inode, owner, mode and SELinux label. Already patched (NEW_HEX found) is reported and is not an error.
Used for P10 (libaudiopolicymanagerdefault.so) and P14 (libbluetooth_jni.so).
"""
import hashlib, os, sys

def hexb(s):
    return bytes.fromhex(s.replace(" ", ""))

def take(argv, name):
    """Remove NAME and its value from argv and return the value (lower case), or None when NAME is not there."""
    if name not in argv:
        return None
    i = argv.index(name)
    if i + 1 >= len(argv) or argv[i + 1].startswith("--"):
        sys.exit(__doc__)
    val = argv[i + 1].lower()
    del argv[i:i + 2]
    return val

def main(argv):
    argv = list(argv)
    sha = take(argv, "--sha256")
    before = take(argv, "--sha256-before")
    dry = "--dry-run" in argv
    argv = [a for a in argv if a != "--dry-run"]
    if any(a.startswith("--") for a in argv):
        sys.exit(__doc__)                       # unknown option: refuse instead of ignoring it
    args = argv
    if len(args) != 4:
        sys.exit(__doc__)
    path, off, old, new = args[0], int(args[1], 0), hexb(args[2]), hexb(args[3])
    if len(old) != len(new) or not old:
        sys.exit("OLD_HEX and NEW_HEX must be non-empty and have the same length")
    data = open(path, "rb").read()
    if off < 0 or off + len(old) > len(data):
        sys.exit("offset outside the file")
    cur = data[off:off + len(old)]
    if cur == new:
        print("already patched, nothing to do"); return 0
    if cur != old:
        sys.exit("REFUSED: bytes at 0x%x are %s, expected %s" % (off, cur.hex(), old.hex()))
    if before and hashlib.sha256(data).hexdigest() != before:
        sys.exit("REFUSED: the file has sha256 %s, expected %s (it is not the build these offsets came from)" % (hashlib.sha256(data).hexdigest(), before))
    patched = data[:off] + new + data[off + len(old):]
    if sha and hashlib.sha256(patched).hexdigest() != sha:
        sys.exit("REFUSED: the patched file would have sha256 %s, expected %s" % (hashlib.sha256(patched).hexdigest(), sha))
    if dry:
        print("dry run: would patch %d byte(s) at 0x%x: %s -> %s" % (len(old), off, old.hex(), new.hex())); return 0
    with open(path, "r+b") as f:        # in place: same inode, owner, mode and label
        f.seek(off); f.write(new)
    chk = open(path, "rb").read()
    assert chk == patched, "verification after writing failed"
    print("patched %d byte(s) at 0x%x: %s -> %s | sha256 %s" % (len(old), off, old.hex(), new.hex(), hashlib.sha256(chk).hexdigest()))
    return 0

sys.exit(main(sys.argv[1:]))
