#!/usr/bin/env python3
# List the APEX files in a directory: compressed or not, module name and version from the manifest, filesystem of the payload, size.
# Usage: python3 apex_inv.py APEX_DIR OUTFILE
import zipfile, sys, os, tempfile, shutil

src, out = sys.argv[1:3]

def varint(b, i):
    v = 0; s = 0
    while True:
        c = b[i]; i += 1
        v |= (c & 0x7f) << s; s += 7
        if c < 0x80:
            return v, i

def manifest(b):
    i = 0; name = None; ver = None
    while i < len(b):
        tag, i = varint(b, i)
        f, w = tag >> 3, tag & 7
        if w == 0:
            v, i = varint(b, i)
            if f == 2: ver = v
        elif w == 2:
            l, i = varint(b, i); d = b[i:i+l]; i += l
            if f == 1: name = d.decode(errors="replace")
        elif w == 1: i += 8
        elif w == 5: i += 4
        else: break
    return name, ver

def fstype(h):
    if h[1080:1082] == b"\x53\xef": return "ext4"
    if h[1024:1028] == b"\xe2\xe1\xf5\xe0": return "erofs"
    return "unknown"

tmp = tempfile.mkdtemp(dir=os.path.dirname(os.path.abspath(out)))
rows = []
for f in sorted(os.listdir(src)):
    p = os.path.join(src, f)
    if not os.path.isfile(p):
        rows.append((f, "-", "-", "-", "-", "not a file")); continue
    try:
        z = zipfile.ZipFile(p); comp = "yes" if "original_apex" in z.namelist() else "no"
        if comp == "yes":
            ip = os.path.join(tmp, "inner.apex")
            with z.open("original_apex") as a, open(ip, "wb") as o:
                shutil.copyfileobj(a, o)
            z = zipfile.ZipFile(ip)
        name, ver = manifest(z.read("apex_manifest.pb"))
        with z.open("apex_payload.img") as pl:
            fs = fstype(pl.read(2048))
        size = z.getinfo("apex_payload.img").file_size
        rows.append((f, comp, name, ver, fs, size))
    except Exception as e:
        rows.append((f, "?", "?", "?", "?", repr(e)))
shutil.rmtree(tmp, ignore_errors=True)

with open(out, "w") as o:
    o.write("file | compressed | manifest_name | version | payload_fs | payload_size\n")
    for r in rows:
        o.write(" | ".join(str(x) for x in r) + "\n")
print(open(out).read())
