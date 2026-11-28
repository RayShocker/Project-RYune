#!/bin/bash
# patches/P20_recovery-stub/vendor_recovery_stub.sh (P20) on small REAL ext4 images with real loop mounts and SELinux labels
# (needs root or passwordless sudo): the stub goes into the same inode, nothing else changes, and every refusal leaves nothing behind.
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
need python3 mke2fs e2fsck mountpoint sudo findmnt losetup
can_mount || { echo "$TNAME: SKIPPED (cannot loop-mount here; needs root and loop devices)"; exit 0; }

VS=$RP/P20_recovery-stub/vendor_recovery_stub.sh
LABEL=u:object_r:vendor_install_recovery_exec:s0
lab()    { sudo python3 -I -c 'import os,sys; os.setxattr(sys.argv[1],"security.selinux",sys.argv[2].encode()+b"\0",follow_symlinks=False)' "$1" "$2"; }
getlab() { sudo python3 -I -c 'import os,sys; print(os.getxattr(sys.argv[1],"security.selinux",follow_symlinks=False).decode().strip("\0"))' "$1"; }
mkimg()  { mke2fs -q -t ext4 -O ^has_journal -b 4096 -F -d "$1" "$2" "${3:-8}"M >/dev/null 2>&1; }
mnt()  { local d; d=$(mktemp -d "$W/mm.XXXXXX"); sudo mount -o loop,ro "$1" "$d" && echo "$d"; }
umnt() { sudo umount "$1" && rmdir "$1"; }
# logical content of an image, without one file: names, types, modes, owners, labels and hashes
tree_hash() { local d; d=$(mnt "$1") || return 1; local skip=${2:-nothing-is-skipped}
  ( cd "$d" && sudo find . -mindepth 1 -printf '%p|%y|%m|%u:%g\n' | sort; sudo find . -type f ! -path "./$skip" -exec sha256sum {} + | sort
    sudo python3 -I -c 'import os
for dp,dn,fn in os.walk("."):
    for n in dn+fn:
        p=os.path.join(dp,n)
        try: l=os.getxattr(p,"security.selinux",follow_symlinks=False)
        except OSError: l="(none)"
        print(p,l)' | sort ) | sha256sum
  umnt "$d"; }
vs() { ( cd "$W" && bash "$VS" "$@" ) 2>&1; }
attached() { [ -n "$(sudo losetup -j "$1" --noheadings -O NAME 2>/dev/null)" ]; }

# ---------------------------------------------------------------- fixtures
# the stock script as far as the tool looks at it: a shell script that mentions applypatch and recovery-from-boot.p
STOCK='#!/vendor/bin/sh
# fixture of the stock install-recovery.sh
if ! applypatch --check EMMC:/dev/block/by-name/recovery:67633152:0000000000000000000000000000000000000000; then
  applypatch --patch /vendor/recovery-from-boot.p --source EMMC:/dev/block/by-name/boot:57671680:1111111111111111111111111111111111111111 \
    --target EMMC:/dev/block/by-name/recovery:67633152:0000000000000000000000000000000000000000
fi
'
T=$W/tree; mkdir -p "$T/bin" "$T/etc/init" "$T/lib"
printf '%s' "$STOCK" > "$T/bin/install-recovery.sh"
printf 'service vendor_flash_recovery /vendor/bin/install-recovery.sh\n    class main\n    oneshot\n' > "$T/etc/init/vendor_flash_recovery.rc"
head -c 200000 /dev/urandom > "$T/lib/blob.so"; printf 'other' > "$T/bin/other.sh"
chmod 750 "$T/bin/install-recovery.sh"; chmod 644 "$T/etc/init/vendor_flash_recovery.rc" "$T/lib/blob.so"; chmod 755 "$T/bin/other.sh"
mkimg "$T" "$W/v.img" 8
m=$(mktemp -d "$W/lm.XXXXXX"); sudo mount -o loop "$W/v.img" "$m"
lab "$m/bin/install-recovery.sh" "$LABEL"; lab "$m/bin/other.sh" u:object_r:vendor_file:s0; lab "$m/lib/blob.so" u:object_r:vendor_file:s0
lab "$m/etc/init/vendor_flash_recovery.rc" u:object_r:vendor_file:s0
sudo chown 0:2000 "$m/bin/install-recovery.sh"      # a group that is not root's, to see that the owner is kept
sudo umount "$m"; rmdir "$m"
V0=$(sha256sum "$W/v.img" | cut -d' ' -f1); H0=$(tree_hash "$W/v.img" bin/install-recovery.sh)
EXPECT=$(printf '#!/vendor/bin/sh\n# RYuneROM (patch P20). The stock script rewrote the recovery partition with the stock recovery\n# at every boot, which removed any custom recovery. This stub does only what the stock script\n# does when the recovery is already installed, so that vendor.ota.recovery.status is still set.\nlog -t install_recovery "Recovery restore is disabled in this ROM" && setprop vendor.ota.recovery.status 200\n'; echo x)

echo "-- usage errors"
for args in "" "$W/v.img" "$W/v.img $W/o.img $W/extra"; do
  out=$(vs $args); eq "exit 2 for: ${args:-no arguments}" "$?" 2
done
check "nothing was created by the usage errors" test ! -e "$W/o.img"

echo "-- the normal case"
out=$(vs "$W/v.img" "$W/o.img"); rc=$?
eq    "exit 0" "$rc" 0
has   "reports the stock file first: mode 750, owner 0:2000" "$out" "mode 750  owner 0:2000  label $LABEL"
has   "inode, mode, owner and label are unchanged" "$out" "inode, mode, owner and label are unchanged"
has   "the file is now 412 bytes" "$out" "412 bytes"
has   "e2fsck ran" "$out" "== 5/7  e2fsck"
has   "the image is read again and the content matches" "$out" "SAME CONTENT  /vendor/bin/install-recovery.sh is the stub (412 bytes)"
has   "reports the blocks that differ" "$out" "differing blocks"
has   "ends with DONE" "$out" "DONE. Image ready:"
eq    "the source image is unchanged" "$(sha256sum < "$W/v.img" | cut -d' ' -f1)" "$V0"
check "e2fsck of the result is clean" e2fsck -fn "$W/o.img"
m=$(mnt "$W/o.img")
eq    "the file is exactly the stub" "$(sudo cat "$m/bin/install-recovery.sh"; echo x)" "${EXPECT}"
eq    "mode" "$(stat -c %a "$m/bin/install-recovery.sh")" 750
eq    "owner" "$(stat -c %u:%g "$m/bin/install-recovery.sh")" 0:2000
eq    "SELinux label" "$(getlab "$m/bin/install-recovery.sh")" "$LABEL"
umnt "$m"
eq    "every other file, mode, owner and label is as it was" "$(tree_hash "$W/o.img" bin/install-recovery.sh)" "$H0"
n=$(cmp -l "$W/v.img" "$W/o.img" | awk '{print int(($1-1)/4096)}' | sort -un | wc -l)
[ "$n" -ge 1 ] && [ "$n" -le 12 ] && ok || bad "the number of differing blocks is $n, expected a handful"
check "nothing is left mounted" bash -c "! grep -q 'vendor_recovery_stub' /proc/mounts"
check "no loop device is left on the result" bash -c "! sudo losetup -j '$W/o.img' --noheadings | grep -q ."
sha=$(printf '%s\n' "$out" | awk '/ o.img$|\/o.img$/ {print $1}' | tail -1)
eq    "the sha256 it prints is the one of the result" "$sha" "$(sha256sum < "$W/o.img" | cut -d' ' -f1)"

echo "-- hash of the source"
out=$(SRC_SHA256="$V0" vs "$W/v.img" "$W/h1.img"); eq "the right source hash is accepted" "$?" 0; rm -f "$W/h1.img"
out=$(SRC_SHA256="${V0:0:10}" vs "$W/v.img" "$W/h1.img"); eq "... also as the start of the hash" "$?" 0; rm -f "$W/h1.img"
out=$(SRC_SHA256="deadbeef" vs "$W/v.img" "$W/h1.img"); eq "a wrong source hash is refused" "$?" 1
has   "... says so" "$out" "STOPPED: sha256 of $W/v.img is"
check "... and no image was made" test ! -e "$W/h1.img"

echo "-- things that are refused, and what they leave behind"
out=$(vs "$W/v.img" "$W/o.img"); eq "an existing destination is not overwritten (exit 1)" "$?" 1
has   "... says so" "$out" "already exists; this script does not overwrite"
eq    "... and the existing destination is untouched" "$(tree_hash "$W/o.img" bin/install-recovery.sh)" "$H0"
out=$(vs "$W/missing.img" "$W/n.img"); eq "a missing source image is refused" "$?" 1
out=$(vs "$W/o.img" "$W/twice.img"); eq "the stub is not written twice (exit 1)" "$?" 1
has   "... says why" "$out" "is the stub already"
check "... and the half-made copy is deleted" test ! -e "$W/twice.img"
check "... and nothing is left mounted" bash -c "! grep -q 'vendor_recovery_stub' /proc/mounts"
check "... and no loop device on the copy" bash -c "! sudo losetup -j '$W/twice.img' --noheadings 2>/dev/null | grep -q ."
out=$(KEEP_ON_FAIL=1 vs "$W/o.img" "$W/twice.img"); eq "KEEP_ON_FAIL=1: still refused" "$?" 1
has   "... says that it kept the copy" "$out" "kept $W/twice.img because KEEP_ON_FAIL=1"
check "... and kept it" test -e "$W/twice.img"; rm -f "$W/twice.img"
# another script in that place
T2=$W/tree2; mkdir -p "$T2/bin"; printf '#!/vendor/bin/sh\necho hello\n' > "$T2/bin/install-recovery.sh"; mkimg "$T2" "$W/other.img"
out=$(vs "$W/other.img" "$W/n.img"); eq "a script that is not the stock one is refused" "$?" 1
has   "... says why" "$out" "is not the stock script"
check "... and no image is left" test ! -e "$W/n.img"
# no such file
T3=$W/tree3; mkdir -p "$T3/bin"; echo x > "$T3/bin/a"; mkimg "$T3" "$W/nofile.img"
out=$(vs "$W/nofile.img" "$W/n.img"); eq "an image without the file is refused" "$?" 1
has   "... says why" "$out" "is not a regular file in the image"
# a symbolic link in that place
T4=$W/tree4; mkdir -p "$T4/bin"; printf '%s' "$STOCK" > "$T4/bin/real.sh"; ln -s real.sh "$T4/bin/install-recovery.sh"; mkimg "$T4" "$W/link.img"
out=$(vs "$W/link.img" "$W/n.img"); eq "a symbolic link is refused" "$?" 1
check "... and no image is left" test ! -e "$W/n.img"
# e2fsck that does not like the result
mkdir -p "$W/fakebin"; printf '#!/bin/sh\necho "fake e2fsck: problems found"\nexit 4\n' > "$W/fakebin/e2fsck"; chmod 755 "$W/fakebin/e2fsck"
out=$(E2FSCK="$W/fakebin/e2fsck" vs "$W/v.img" "$W/bad.img"); eq "e2fsck exit 4: refused (exit 1)" "$?" 1
has   "... says why" "$out" "STOPPED: e2fsck reports a problem"
check "... and the image is deleted" test ! -e "$W/bad.img"
check "... and nothing is left mounted" bash -c "! grep -q 'vendor_recovery_stub' /proc/mounts"
echo "-- own mount point"
out=$(MNT="$W/mymnt" vs "$W/v.img" "$W/o2.img"); eq "MNT is used (exit 0)" "$?" 0
check "... and is not mounted afterwards" bash -c "! mountpoint -q '$W/mymnt'"

finish
