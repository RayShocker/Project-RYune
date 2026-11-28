#!/usr/bin/env python3
# Read the header and descriptors of a vbmeta image (AVB 2.0). Usage: python3 vbmeta_info.py vbmeta.img
import sys, struct
d = open(sys.argv[1], "rb").read()
if d[:4] != b"AVB0":
    print("NOT an AVB 2.0 vbmeta (magic=%r)" % d[:4]); sys.exit(1)
(major, minor, auth, aux, algo) = struct.unpack(">IIQQI", d[4:32])
desc_off, desc_size = struct.unpack(">QQ", d[96:112])
rollback, flags, rbloc = struct.unpack(">QII", d[112:128])
rel = d[128:176].split(b"\0")[0].decode(errors="replace")
print("file size          :", len(d))
print("libavb             : %d.%d" % (major, minor))
print("algorithm          :", algo, "(0 = not signed)")
print("flags              : %d  (bit0=HASHTREE_DISABLED, bit1=VERIFICATION_DISABLED)" % flags)
print("rollback_index     :", rollback, " location:", rbloc)
print("release_string     :", rel)
base = 256 + auth + desc_off
pos, end, n = base, base + desc_size, 0
TYPES = {0: "property", 1: "hashtree", 2: "hash", 3: "kernel_cmdline", 4: "chain_partition"}
while pos < end:
    tag, nbytes = struct.unpack(">QQ", d[pos:pos+16])
    body = d[pos:pos+16+nbytes]
    t = TYPES.get(tag, "?%d" % tag); info = ""
    if tag == 1:
        nl, sl, dl, fl = struct.unpack(">IIII", body[104:120]); info = "partition=%s flags=%d" % (body[180:180+nl].decode(), fl)
    elif tag == 2:
        nl, sl, dl, fl = struct.unpack(">IIII", body[56:72]); info = "partition=%s flags=%d" % (body[132:132+nl].decode(), fl)
    elif tag == 4:
        loc, nl, pl = struct.unpack(">III", body[16:28]); info = "partition=%s location=%d" % (body[92:92+nl].decode(), loc)
    elif tag == 3:
        fl, cl = struct.unpack(">II", body[16:24]); info = "flags=%d cmdline=%s" % (fl, body[24:24+cl].decode(errors="replace"))
    elif tag == 0:
        kl, vl = struct.unpack(">QQ", body[16:32]); info = "%s=%r" % (body[32:32+kl].decode(), body[32+kl+1:32+kl+1+vl][:40])
    print("  descriptor %-15s %s" % (t, info)); n += 1
    pos += 16 + ((nbytes + 7) & ~7)
print("descriptor count   :", n)
