#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Bluetooth audio (legacy A2DP): install audio.a2dp.default + libchrome (32-bit) into /odm/lib of the system image.
# NOTE: this edits the /odm DIRECTORY that lives inside system.img. It has nothing to do with the `odm` partition (sda28),
# which the project never writes.
# Works only on images on the PC (WSL / Linux). Does NOT write to the phone.
#
# Environment:
#   PORT      project folder (default: $HOME/port)
#   BASE_IMG  the image the working image must equal before the edit (the rollback point).
#             default: backup/system_new.v13_stageA_ok.img
#   CB, TOTAL chunk size and image size in 4 KiB blocks, used only for the "what would be written" estimate in step 4
set -u
PORT=${PORT:-$HOME/port}
cd "$PORT" || exit 1
sudo -v || exit 1
CB=${CB:-25600}; TOTAL=${TOTAL:-2176000}
BASE_IMG=${BASE_IMG:-backup/system_new.v13_stageA_ok.img}
for m in mnt/s mnt/s10vendor; do mountpoint -q $m && sudo umount $m; done
mkdir -p mnt/s mnt/s10vendor
# A second read-write mount of the same image would corrupt it: refuse if it is already attached to a loop device
# (for example because mnt/new_system is still mounted).
if [ -n "$(sudo losetup -j build/system_new.img --noheadings -O NAME 2>/dev/null)" ]; then
  echo "build/system_new.img is already attached to a loop device (is mnt/new_system still mounted?)."
  echo "Unmount it first (sudo umount mnt/new_system), then run this script again."; exit 1
fi

echo "== 0. the working image must equal the backup (rollback point)"
cmp build/system_new.img "$BASE_IMG" && echo "identical to the backup" || { echo "DIFFERENT from the backup, stopping"; exit 1; }

echo "== 1. mount"
sudo mount -o loop,noatime build/system_new.img mnt/s || exit 1
sudo mount -o loop,ro s10/vendor.img mnt/s10vendor || { sudo umount mnt/s; exit 1; }

echo "== 2. edit /odm/lib"
sudo python3 -I - mnt/s mnt/s10vendor <<'EOF'
import os,sys,shutil,hashlib
ours,s10v=sys.argv[1:3]
odm=os.path.join(ours,'odm')
def lab(p): return os.getxattr(p,'security.selinux',follow_symlinks=False)
def sha(p): return hashlib.sha256(open(p,'rb').read()).hexdigest()

# reference label / owner / mode taken from the S10 /vendor (nothing is guessed)
ref_lib=os.path.join(s10v,'lib'); ref_hw=os.path.join(s10v,'lib/hw')
ref_so=os.path.join(s10v,'lib/hw/android.hardware.audio@5.0-impl.so')
for p in (ref_lib,ref_hw,ref_so): assert os.path.exists(p),p
L_lib,L_hw,L_so=lab(ref_lib),lab(ref_hw),lab(ref_so)
print('reference labels: lib=%s hw=%s so=%s'%(L_lib.decode().strip('\0'),L_hw.decode().strip('\0'),L_so.decode().strip('\0')))
assert L_so.startswith(b'u:object_r:vendor_file:s0'),'unexpected reference label for the .so'
st_lib,st_hw=os.stat(ref_lib),os.stat(ref_hw)

# source: the S20 files that are already in our /system
src={'hw/audio.a2dp.default.so':os.path.join(ours,'system/lib/hw/audio.a2dp.default.so'),
     'libchrome.so':os.path.join(ours,'system/lib/libchrome.so')}
for p in src.values(): assert os.path.isfile(p) and not os.path.islink(p),p

# /odm/lib is currently a dangling symlink to /vendor/odm/lib -> replace it with a real directory
d=os.path.join(odm,'lib')
assert os.path.islink(d) and os.readlink(d)=='/vendor/odm/lib','not the expected symlink'
os.unlink(d); os.mkdir(d); hw=os.path.join(d,'hw'); os.mkdir(hw)
os.chown(d,st_lib.st_uid,st_lib.st_gid); os.chmod(d,0o755); os.setxattr(d,'security.selinux',L_lib)
os.chown(hw,st_hw.st_uid,st_hw.st_gid); os.chmod(hw,0o755); os.setxattr(hw,'security.selinux',L_hw)
for rel,s in src.items():
    dst=os.path.join(d,rel)
    shutil.copyfile(s,dst)
    os.chown(dst,0,0); os.chmod(dst,0o644); os.setxattr(dst,'security.selinux',L_so)
    print('%-34s %8d B  content equals source: %s'%(os.path.join('/odm/lib',rel),os.path.getsize(dst),sha(dst)==sha(s)))
print('-- result (mode owner label)')
for p in (d,hw,os.path.join(d,'libchrome.so'),os.path.join(hw,'audio.a2dp.default.so')):
    s=os.lstat(p)
    print('  %s %d:%d %s  /%s'%(oct(s.st_mode)[-4:],s.st_uid,s.st_gid,lab(p).decode().strip('\0'),os.path.relpath(p,ours)))
print('/odm/lib64 unchanged:',os.readlink(os.path.join(odm,'lib64')))
EOF
rc=$?
sync
sudo umount mnt/s10vendor mnt/s
[ $rc -eq 0 ] || { echo "edit failed (rc=$rc). Restore: cp --sparse=always $BASE_IMG build/system_new.img"; exit 1; }

echo "== 3. e2fsck (read only)"
sudo e2fsck -fn build/system_new.img; echo "e2fsck rc=$?"

echo "== 4. write estimate: chunks and blocks that differ from the backup"
python3 -I - build/system_new.img "$BASE_IMG" $CB $TOTAL <<'EOF'
import sys
a,b,cb,total=sys.argv[1],sys.argv[2],int(sys.argv[3]),int(sys.argv[4]); BS=4096
fa,fb=open(a,'rb'),open(b,'rb'); bad=[]; nb=0
for c in range((total+cb-1)//cb):
    n=min(cb,total-c*cb)*BS
    fa.seek(c*cb*BS); fb.seek(c*cb*BS)
    x=fa.read(n); y=fb.read(n)
    if x!=y:
        k=sum(1 for i in range(0,n,BS) if x[i:i+BS]!=y[i:i+BS]); bad.append((c,k)); nb+=k
print('chunks that differ:',' '.join(str(c) for c,_ in bad))
print('differing blocks per chunk:',' '.join('%d:%d'%t for t in bad))
print('total differing blocks: %d (%.0f KB)'%(nb,nb*4))
EOF
ls -l build/system_new.img "$BASE_IMG"
