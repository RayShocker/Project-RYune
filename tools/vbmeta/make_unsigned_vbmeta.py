#!/usr/bin/env python3
# Turn a vbmeta into an unsigned one that keeps all its descriptors. Usage: python3 make_unsigned_vbmeta.py SRC DST
# Algorithm NONE, no authentication block, flags=1 (HASHTREE_DISABLED), padded to 64 KiB.
import struct, sys
src, dst = sys.argv[1], sys.argv[2]
d = open(src, "rb").read()
auth, aux = struct.unpack(">QQ", d[12:28])
hdr = bytearray(d[:256])
hdr[12:20] = struct.pack(">Q", 0)       # auth block size
hdr[28:32] = struct.pack(">I", 0)       # algorithm NONE
hdr[32:64] = bytes(32)                  # hash/signature offsets+sizes
hdr[120:124] = struct.pack(">I", 1)     # flags: HASHTREE_DISABLED
body = d[256 + auth : 256 + auth + aux]
assert len(body) == aux
out = bytes(hdr) + body
out += bytes(65536 - len(out))
open(dst, "wb").write(out)
print("old auth", auth, "aux", aux, "size", len(out))
