#!/usr/bin/env python3
"""Make synthetic APEX files for the tests: mkapex.py OUTDIR PAYLOAD_IMG

Writes OUTDIR/com.android.foo.apex (plain, version 33), OUTDIR/com.android.bar.capex (compressed: an outer zip holding
original_apex, version 34) and OUTDIR/notes.txt (not an apex at all). PAYLOAD_IMG is a small ext4 image used as payload.
"""
import os, sys, zipfile, io

def varint(n):
    o = bytearray()
    while True:
        b = n & 0x7f; n >>= 7
        if n: o.append(b | 0x80)
        else: o.append(b); return bytes(o)

def manifest(name, ver):
    n = name.encode()
    return b"\x0a" + varint(len(n)) + n + b"\x10" + varint(ver)

out, payload = sys.argv[1], open(sys.argv[2], "rb").read()
os.makedirs(out, exist_ok=True)

def apex_bytes(name, ver, with_key=False):
    b = io.BytesIO()
    with zipfile.ZipFile(b, "w", zipfile.ZIP_STORED) as z:
        z.writestr("apex_manifest.pb", manifest(name, ver))
        z.writestr("apex_payload.img", payload)
        if with_key: z.writestr("apex_pubkey", b"PUBKEY")
    return b.getvalue()

open(os.path.join(out, "com.android.foo.apex"), "wb").write(apex_bytes("com.android.foo", 33, True))
inner = apex_bytes("com.android.bar", 34)
with zipfile.ZipFile(os.path.join(out, "com.android.bar.capex"), "w") as z:
    z.writestr("original_apex", inner)
    z.writestr("apex_manifest.pb", manifest("com.android.bar", 34))
open(os.path.join(out, "notes.txt"), "w").write("not an apex\n")
