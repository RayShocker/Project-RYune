#!/usr/bin/env python3
# Find SELinux CIL lines that no longer resolve when the S20 system policy is combined with the S10 vendor policy.
# Usage: python3 sepol_fix.py SYSTEM_ROOT VENDOR_DIR PRODUCT_DIR WORK_DIR      (needs secilc)
#   SYSTEM_ROOT  the system image root (it contains system/), VENDOR_DIR the vendor image root, PRODUCT_DIR the product image root
# It works on COPIES of the policy files in WORK_DIR, never on the originals. It compiles the policy with secilc; every time
# the compiler fails with "Failed to resolve ... statement at FILE:LINE" it comments out that line, but ONLY if it is in a
# mapping file of system_ext or product. An error anywhere else stops it. The removed lines are listed in WORK_DIR/removed.txt.
import re, subprocess, os, sys, shutil
S, V, P, W = sys.argv[1:5]
EXT = f"{S}/system/system_ext/etc/selinux"
cands = [f"{S}/system/etc/selinux/plat_sepolicy.cil",
         f"{S}/system/etc/selinux/mapping/31.0.cil",
         f"{S}/system/etc/selinux/mapping/31.0.compat.cil",
         f"{EXT}/system_ext_sepolicy.cil", f"{EXT}/mapping/31.0.cil",
         f"{EXT}/mapping/31.0.compat.cil",
         f"{P}/etc/selinux/product_sepolicy.cil",
         f"{P}/etc/selinux/mapping/31.0.cil",
         f"{P}/etc/selinux/mapping/31.0.compat.cil",
         f"{V}/etc/selinux/plat_pub_versioned.cil",
         f"{V}/etc/selinux/vendor_sepolicy.cil"]
shutil.rmtree(W, ignore_errors=True); os.makedirs(W)
files, origin = [], {}
for i, f in enumerate(cands):
    if os.path.isfile(f):
        d = os.path.join(W, f"{i:02d}.cil")
        shutil.copyfile(f, d); files.append(d); origin[d] = f
removed = []
for it in range(600):
    r = subprocess.run(["secilc","-m","-M","true","-G","-N","-c","31",*files,
                        "-o","/tmp/test_sepolicy3","-f","/dev/null"],
                       capture_output=True, text=True)
    err = (r.stdout + r.stderr).strip()
    if r.returncode == 0:
        print(f"CLEAN after {len(removed)} lines removed"); break
    m = re.search(r"Failed to resolve (\S+) statement at (\S+?):(\d+)", err)
    if not m:
        print("STOPPED, error outside the expected pattern:\n", err[:600]); break
    path, ln = m.group(2), int(m.group(3))
    o = origin.get(path, "")
    if not (o.startswith(EXT + "/mapping/") or o.startswith(P + "/etc/selinux/mapping/")):
        print("STOPPED, error in a file that must not be changed:", o, ln, "\n", err[:600]); break
    L = open(path).read().split("\n")
    removed.append((o.replace(S, "S").replace(P, "P"), ln, m.group(1), L[ln-1].strip()))
    L[ln-1] = "; removed"
    open(path, "w").write("\n".join(L))
else:
    print("too many iterations")
open(os.path.join(W, "removed.txt"), "w").write(
    "\n".join(f"{a}:{b} [{c}] {d}" for a, b, c, d in removed))
print("lines removed:", len(removed))
for a, b, c, d in removed[:15]:
    print(f"  {a.split('/')[-1]}:{b} {c}  {d[:110]}")
