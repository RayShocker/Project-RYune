#!/usr/bin/env python3
"""Make a synthetic raw super image (liblp metadata, slot 0) for the tests: mksuper.py OUT

Partitions: system (1 linear extent of 16 sectors filled with 'S'), vendor (linear 8 sectors 'V' + 8 zero-extent sectors),
empty (no extents).
"""
import struct, sys
SECTOR = 512
out = bytearray(4096 * 20 + 1024 * 1024)
data_sector = 1024                       # data starts at byte 512 KiB
out[data_sector * SECTOR:(data_sector + 16) * SECTOR] = b"S" * (16 * SECTOR)
out[(data_sector + 16) * SECTOR:(data_sector + 24) * SECTOR] = b"V" * (8 * SECTOR)

geom = struct.pack("<II", 0x616C4467, 52) + bytes(32) + struct.pack("<III", 65536, 1, 4096)
out[4096:4096 + len(geom)] = geom

def part(name, first, num):
    return struct.pack("<36sIIII", name, 0, first, num, 0)
parts = part(b"system", 0, 1) + part(b"vendor", 1, 2) + part(b"empty", 3, 0)
ext = (struct.pack("<QIQI", 16, 0, data_sector, 0) +                  # system: linear
       struct.pack("<QIQI", 8, 0, data_sector + 16, 0) +              # vendor: linear
       struct.pack("<QIQI", 8, 1, 0, 0))                              # vendor: zero extent
tables = parts + ext
hdr = bytearray(128)
struct.pack_into("<IHHI", hdr, 0, 0x414C5030, 10, 0, 128)
struct.pack_into("<I", hdr, 44, len(tables))
struct.pack_into("<12I", hdr, 80, 0, 3, 52, len(parts), 3, 24, 0, 0, 0, 0, 0, 0)
meta = 4096 + 2 * 4096
out[meta:meta + 128] = hdr
out[meta + 128:meta + 128 + len(tables)] = tables
open(sys.argv[1], "wb").write(bytes(out))
