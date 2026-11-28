#!/usr/bin/env python3
# For every HAL in the S10 vendor manifest: does the system image (S20) have the client-side interface library?
# Usage: python3 vintf_clients.py VENDOR_DIR SYSTEM_ROOT OUTFILE
import sys, os, re, glob
import xml.etree.ElementTree as ET

vendor, sysroot, outfile = sys.argv[1:4]
libdirs = [os.path.join(sysroot, "system", d) for d in ("lib64", "lib")] + \
          [os.path.join(sysroot, "system", "system_ext", d) for d in ("lib64", "lib")]
have = set()
for d in libdirs:
    if os.path.isdir(d):
        have.update(os.listdir(d))

mfiles = glob.glob(os.path.join(vendor, "etc/vintf/manifest.xml")) + \
         glob.glob(os.path.join(vendor, "etc/vintf/manifest/*.xml"))
rows = set()
for mf in mfiles:
    try: root = ET.parse(mf).getroot()
    except Exception as e:
        rows.add(("?", mf, repr(e), "")); continue
    for hal in root.iter("hal"):
        fmt = hal.get("format", "hidl")
        name = (hal.findtext("name") or "").strip()
        vers = [v.text.strip() for v in hal.findall("version") if v.text]
        for fq in hal.iter("fqname"):
            m = re.match(r"@(\d+\.\d+)::", (fq.text or "").strip())
            if m: vers.append(m.group(1))
        if fmt == "aidl" and not vers: vers = ["1"]
        for v in sorted(set(vers)):
            if fmt == "aidl":
                cands = ["%s-V%s-%s.so" % (name, v, k) for k in ("ndk", "ndk_platform", "cpp")]
            else:
                cands = ["%s@%s.so" % (name, v)]
            ok = [c for c in cands if c in have]
            rows.add((fmt, name, v, ok[0] if ok else "MISSING"))

rows = sorted(rows, key=lambda r: (r[3] != "MISSING", r[1], r[2]))
with open(outfile, "w") as o:
    o.write("format | hal | version | client_library_in_system\n")
    for r in rows: o.write(" | ".join(map(str, r)) + "\n")
print(open(outfile).read())
