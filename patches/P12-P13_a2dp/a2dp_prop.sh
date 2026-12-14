#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Turn off A2DP offload in the Bluetooth stack (persist.bluetooth.a2dp_offload.disabled=true) through system/build.prop.
# Works only on images on the PC (WSL / Linux). Does NOT write to the phone.
#
# The comment line that this script appends to build.prop was originally written in Indonesian in the frozen images;
# it is English here. Only the comment differs, the property line is identical.
#
# Environment:
#   PORT      project folder (default: $HOME/port)
#   B         where the "before" copy of the working image is kept (default: backup/system_new.v13b_odm_a2dp.img)
#   CB, TOTAL chunk size and image size in 4 KiB blocks, used only for the "what would be written" estimate in step 4
set -u
PORT=${PORT:-$HOME/port}
cd "$PORT" || exit 1
sudo -v || exit 1
CB=${CB:-25600}; TOTAL=${TOTAL:-2176000}
B=${B:-backup/system_new.v13b_odm_a2dp.img}
mountpoint -q mnt/s && sudo umount mnt/s
mkdir -p mnt/s
# A second read-write mount of the same image would corrupt it: refuse if it is already attached to a loop device
# (for example because mnt/new_system is still mounted).
if [ -n "$(sudo losetup -j build/system_new.img --noheadings -O NAME 2>/dev/null)" ]; then
  echo "build/system_new.img is already attached to a loop device (is mnt/new_system still mounted?)."
  echo "Unmount it first (sudo umount mnt/new_system), then run this script again."; exit 1
fi
echo "== disk space"; df -h . | tail -1

echo "== 1. back up the current state (= what is on the phone's system partition now, including /odm/lib a2dp)"
[ -e "$B" ] && { echo "$B already exists, stopping"; exit 1; }
cp --sparse=always build/system_new.img "$B" || { echo "backup failed, stopping"; rm -f "$B"; exit 1; }
cmp build/system_new.img "$B" && echo "backup identical" || { echo "backup differs, stopping"; exit 1; }
chmod 444 "$B"

echo "== 2. mount and edit system/build.prop (in place)"
sudo mount -o loop,noatime build/system_new.img mnt/s || exit 1
sudo python3 -I - mnt/s/system/build.prop <<'EOF'
import os,sys
p=sys.argv[1]
st=os.stat(p); lab=os.getxattr(p,'security.selinux')
data=open(p,'rb').read()
key=b'persist.bluetooth.a2dp_offload.disabled'
assert key not in data,'the property already exists, stopping'
add=(b'# port: A2DP offload disabled. The S20 stack needs Samsung\'s offload HAL (vendor.samsung.hardware.bluetooth.a2dp@1.0)\n'
     b'# which the S10 vendor does not have; without this the Bluetooth process aborts when A2DP connects. DO NOT remove\n'
     b'persist.bluetooth.a2dp_offload.disabled=true\n')
new=data+(b'' if data.endswith(b'\n') else b'\n')+add
with open(p,'r+b') as f:
    f.seek(0); f.write(new); f.truncate()
st2=os.stat(p)
print('same inode:',st.st_ino==st2.st_ino,'| same label:',lab==os.getxattr(p,'security.selinux'),
      '| mode',oct(st.st_mode)[-4:],'->',oct(st2.st_mode)[-4:],'| owner %d:%d -> %d:%d'%(st.st_uid,st.st_gid,st2.st_uid,st2.st_gid),
      '| size',st.st_size,'->',st2.st_size)
EOF
rc=$?
echo "-- last 6 lines:"; sudo tail -n 6 mnt/s/system/build.prop | cut -c1-140
echo "-- number of lines with this property (must be 1):"; sudo grep -c '^persist.bluetooth.a2dp_offload.disabled=true$' mnt/s/system/build.prop
sync
sudo umount mnt/s
[ $rc -eq 0 ] || { echo "edit failed (rc=$rc). Restore: cp --sparse=always $B build/system_new.img"; exit 1; }

echo "== 3. e2fsck (read only)"
sudo e2fsck -fn build/system_new.img; echo "e2fsck rc=$?"

echo "== 4. write estimate: chunks and blocks that differ from the state on the phone"
python3 -I - build/system_new.img "$B" $CB $TOTAL <<'EOF'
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
ls -l build/system_new.img "$B"
