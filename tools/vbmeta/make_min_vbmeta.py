#!/usr/bin/env python3
# Build a minimal, unsigned vbmeta from an existing one. Usage: python3 make_min_vbmeta.py SRC DST v1|v2
#   v1: keep every descriptor except hashtree and hash descriptors (tags 1 and 2)
#   v2: keep ONLY property and kernel_cmdline descriptors (tags 0 and 3)   <- the mode used for release v13 and v14
# The result has no signature (algorithm NONE), flags=1 (HASHTREE_DISABLED) and is padded to 64 KiB.
import struct, sys
src, dst, mode = sys.argv[1:4]
d = open(src, "rb").read()
auth, aux = struct.unpack(">QQ", d[12:28])
doff, dsz = struct.unpack(">QQ", d[96:112])
a = d[256+auth : 256+auth+aux]
desc = a[doff:doff+dsz]
keep, p = [], 0
while p < len(desc):
    tag, n = struct.unpack(">QQ", desc[p:p+16])
    e = p + 16 + n
    # tag: 0 property, 1 hashtree, 2 hash, 3 kernel_cmdline, 4 chain_partition
    ok = {"v1": tag not in (1, 2), "v2": tag in (0, 3)}[mode]
    if ok: keep.append(desc[p:e])
    p = e
nd = b"".join(keep)
auxn = nd + bytes((-len(nd)) % 64)
h = bytearray(d[:256])
h[12:20] = struct.pack(">Q", 0)
h[20:28] = struct.pack(">Q", len(auxn))
h[28:32] = bytes(4)
h[32:96] = bytes(64)                      # hash/signature/public key/metadata offsets and sizes
h[96:112] = struct.pack(">QQ", 0, len(nd))
h[120:124] = struct.pack(">I", 1)
out = bytes(h) + auxn
out += bytes(65536 - len(out))
open(dst, "wb").write(out)
print(mode, "descriptors:", len(keep), "size", len(out))
