#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Flatten APEX files into directories. Needs root (loop mount).
# Usage: sudo python3 apex_flatten.py APEX_DIR BACKUP_DIR WORK_DIR [manifest_name_to_skip ...]
# Each .apex / .capex in APEX_DIR is mounted, its payload copied to APEX_DIR/<manifest name>/, and the original file moved to BACKUP_DIR.
import zipfile, sys, os, shutil, subprocess

apex_dir, backup, work = sys.argv[1:4]
skip = set(sys.argv[4:])

def varint(b, i):
    v = 0; s = 0
    while True:
        c = b[i]; i += 1
        v |= (c & 0x7f) << s; s += 7
        if c < 0x80:
            return v, i

def mname(b):
    i = 0
    while i < len(b):
        tag, i = varint(b, i)
        f, w = tag >> 3, tag & 7
        if w == 0:
            _, i = varint(b, i)
        elif w == 2:
            l, i = varint(b, i); d = b[i:i+l]; i += l
            if f == 1: return d.decode()
        elif w == 1: i += 8
        elif w == 5: i += 4
        else: break
    return None

def run(*a):
    subprocess.run(a, check=True)

os.makedirs(backup, exist_ok=True)
done, skipped = [], []
for f in sorted(os.listdir(apex_dir)):
    p = os.path.join(apex_dir, f)
    if not os.path.isfile(p) or not f.endswith((".apex", ".capex")):
        continue
    tmp = os.path.join(work, "x"); shutil.rmtree(tmp, ignore_errors=True); os.makedirs(tmp)
    z = zipfile.ZipFile(p)
    if "original_apex" in z.namelist():
        ip = os.path.join(tmp, "inner.apex")
        with z.open("original_apex") as a, open(ip, "wb") as o:
            shutil.copyfileobj(a, o)
        z = zipfile.ZipFile(ip)
    manifest = z.read("apex_manifest.pb")
    name = mname(manifest)
    if name in skip:
        skipped.append((f, name)); continue
    dest = os.path.join(apex_dir, name)
    if os.path.exists(dest):
        print("SKIPPED (directory already exists):", dest); continue
    z.extract("apex_payload.img", tmp)
    mnt = os.path.join(tmp, "mnt"); os.makedirs(mnt)
    run("mount", "-o", "loop,ro", os.path.join(tmp, "apex_payload.img"), mnt)
    try:
        os.makedirs(dest)
        run("cp", "-a", mnt + "/.", dest)
    finally:
        run("umount", mnt)
    shutil.rmtree(os.path.join(dest, "lost+found"), ignore_errors=True)
    if not os.path.exists(os.path.join(dest, "apex_manifest.pb")):
        open(os.path.join(dest, "apex_manifest.pb"), "wb").write(manifest)
    if "apex_pubkey" in z.namelist():
        open(os.path.join(dest, "apex_pubkey"), "wb").write(z.read("apex_pubkey"))
    shutil.move(p, os.path.join(backup, f))
    done.append((f, name))
    print("OK  %-55s -> %s" % (f, name))
shutil.rmtree(os.path.join(work, "x"), ignore_errors=True)
print("\nFlattened: %d  Skipped: %s" % (len(done), skipped))
