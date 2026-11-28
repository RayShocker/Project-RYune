import os, sys
# usage: fsimg.py KIND OUT   -- write an 8 MiB test "partition" that looks like the given filesystem to the package's probe
kind, out = sys.argv[1], sys.argv[2]
size = 8 * 1024 * 1024
b = bytearray(size)
def rnd(off, n):
    b[off:off + n] = os.urandom(n)
if kind == 'f2fs':       # 0xF2F52010 little endian at offset 1024 (as seen in the real failing boot)
    b[1024:1028] = bytes([0x10, 0x20, 0xf5, 0xf2]); rnd(4096, 65536)
elif kind == 'fat32':
    b[0:3] = b'\xeb\x58\x90'; b[3:11] = b'MSDOS5.0'; b[82:90] = b'FAT32   '; b[510:512] = bytes([0x55, 0xaa]); rnd(4096, 65536)
elif kind == 'fat16':
    b[0:3] = b'\xeb\x3c\x90'; b[3:11] = b'MSDOS5.0'; b[54:62] = b'FAT16   '; b[510:512] = bytes([0x55, 0xaa]); rnd(4096, 65536)
elif kind == 'exfat':
    b[0:3] = b'\xeb\x76\x90'; b[3:11] = b'EXFAT   '; b[510:512] = bytes([0x55, 0xaa]); rnd(4096, 65536)
elif kind == 'ntfs':     # a filesystem the probe does not know -> "unknown"
    b[3:11] = b'NTFS    '; b[510:512] = bytes([0x55, 0xaa]); rnd(4096, 65536)
elif kind == 'blank':
    pass
elif kind == 'junk':
    b[:] = os.urandom(size)
elif kind == 'short':    # fewer than 4096 bytes: cannot be probed
    b = b[:2000]
else:
    sys.exit('unknown kind ' + kind)
open(out, 'wb').write(bytes(b))
