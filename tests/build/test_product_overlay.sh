#!/bin/bash
# patches/P17-P18_statusbar/product_overlay.sh (P17 remove, P18 add) on small REAL ext4 images with real loop mounts and SELinux labels
# (needs root or passwordless sudo). Includes the "No space left on device" case of the nearly full product image.
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
need python3 mke2fs e2fsck mountpoint sudo findmnt losetup
can_mount || { echo "$TNAME: SKIPPED (cannot loop-mount here; needs root and loop devices)"; exit 0; }

PO=$RP/P17-P18_statusbar/product_overlay.sh
PORT=$W/port; mkdir -p "$PORT/backup"
lab()    { sudo python3 -I -c 'import os,sys; os.setxattr(sys.argv[1],"security.selinux",sys.argv[2].encode()+b"\0",follow_symlinks=False)' "$1" "$2"; }
getlab() { sudo python3 -I -c 'import os,sys; print(os.getxattr(sys.argv[1],"security.selinux",follow_symlinks=False).decode().strip("\0"))' "$1"; }
mkimg()  { mke2fs -q -t ext4 -O ^has_journal -b 4096 -F -d "$1" "$2" "${3:-8}"M >/dev/null 2>&1; }
label_tree() { local img=$1 l=$2; shift 2; local m p; m=$(mktemp -d "$W/lm.XXXXXX"); sudo mount -o loop "$img" "$m" || return 1
  for p in "$@"; do lab "$m/$p" "$l"; done; sudo umount "$m"; rmdir "$m"; }
mnt()  { local d; d=$(mktemp -d "$W/mm.XXXXXX"); sudo mount -o loop,ro "$1" "$d" && echo "$d"; }
umnt() { sudo umount "$1" && rmdir "$1"; }
# logical content: names, types, modes, owners, labels, hashes of an image (a mount alone changes the superblock, so this is how
# "unchanged" is judged)
tree_hash() { local d; d=$(mnt "$1") || return 1
  ( cd "$d" && sudo find . -mindepth 1 -printf '%p|%y|%m|%u:%g\n' | sort; sudo find . -type f -exec sha256sum {} + | sort
    sudo python3 -I -c 'import os
for dp,dn,fn in os.walk("."):
    for n in dn+fn:
        p=os.path.join(dp,n); print(p,os.getxattr(p,"security.selinux",follow_symlinks=False))' | sort ) | sha256sum
  umnt "$d"; }
listing() { local d; d=$(mnt "$1") || return 1; ( cd "$d" && LC_ALL=C ls "${2:-overlay}" | tr '\n' ' ' ); umnt "$d"; }
po() { ( cd "$W" && PORT=$PORT bash "$PO" "$@" ) 2>&1; }
attached() { [ -n "$(sudo losetup -j "$1" --noheadings -O NAME 2>/dev/null)" ]; }

# ---------------------------------------------------------------- fixtures
FW=framework-res__auto_generated_rro_product.apk
T=$W/tree; mkdir -p "$T/overlay" "$T/omc"
head -c 3000 /dev/urandom > "$T/overlay/SystemUI__auto_generated_rro_product.apk"
head -c 4000 /dev/urandom > "$T/overlay/TeleService__auto_generated_rro_product.apk"
head -c 5000 /dev/urandom > "$T/overlay/$FW"
printf 'omc' > "$T/omc/x"; chmod 644 "$T"/overlay/*
mkimg "$T" "$W/p.img"
label_tree "$W/p.img" u:object_r:system_file:s0 overlay/SystemUI__auto_generated_rro_product.apk overlay/TeleService__auto_generated_rro_product.apk overlay/$FW
FWSHA=$(sha256sum "$T/overlay/$FW" | cut -d' ' -f1)
# two files that look like APKs (a zip start is all the script asks for)
python3 -I - "$W" <<'EOF'
import os, sys, zipfile
d = sys.argv[1]
for n, size in (('RYuneStatusBar.apk', 5149), ('Second.apk', 2000)):
    with zipfile.ZipFile(os.path.join(d, n), 'w') as z:
        z.writestr('resources.arsc', os.urandom(size))
open(os.path.join(d, 'notzip.apk'), 'w').write('this is not a zip')
open(os.path.join(d, 'plain.txt'), 'w').write('x')
EOF
APK=$W/RYuneStatusBar.apk; APK2=$W/Second.apk
P0=$(sha256sum "$W/p.img" | cut -d' ' -f1)

echo "-- usage errors"
for args in "" "add" "add $W/p.img" "add $W/p.img $W/o.img" "remove $W/p.img $W/o.img" "remove $W/p.img $W/o.img a.apk b.apk" "frobnicate $W/p.img $W/o.img $APK"; do
  out=$(po $args); eq "exit 2 for: ${args:-no arguments}" "$?" 2
done
check "nothing was created by the usage errors" test ! -e "$W/o.img"

echo "-- add (P18)"
out=$(po add "$W/p.img" "$W/a.img" "$APK"); rc=$?
eq   "add: exit 0" "$rc" 0
has  "add: reads the label of the reference overlay" "$out" "label of SystemUI__auto_generated_rro_product.apk: b'u:object_r:system_file:s0\\x00'"
has  "add: says what it added" "$out" "added RYuneStatusBar.apk"
has  "add: mode 644 and owner 0:0 are reported" "$out" "mode 644  0:0"
has  "add: entries 3 -> 4" "$out" "entries in the overlay folder: 3 -> 4"
has  "add: the image checks out" "$out" "SAME CONTENT  RYuneStatusBar.apk"
has  "add: estimate: total blocks" "$out" "total blocks            : 2048"
has  "add: estimate: chunks line" "$out" "chunks that differ      : 0"
has  "add: ends with DONE" "$out" "DONE. Image ready:"
eq   "add: the source image is unchanged" "$(sha256sum < "$W/p.img" | cut -d' ' -f1)" "$(printf '%s' "$P0")"
check "add: the e2fsck of the result is clean" e2fsck -fn "$W/a.img"
eq   "add: the overlay folder has the new file" "$(listing "$W/a.img")" "RYuneStatusBar.apk SystemUI__auto_generated_rro_product.apk TeleService__auto_generated_rro_product.apk framework-res__auto_generated_rro_product.apk "
m=$(mnt "$W/a.img"); cmp -s "$m/overlay/RYuneStatusBar.apk" "$APK" && ok || bad "add: the file in the image is the APK"
eq   "add: mode" "$(stat -c %a "$m/overlay/RYuneStatusBar.apk")" 644
eq   "add: owner" "$(stat -c %u:%g "$m/overlay/RYuneStatusBar.apk")" 0:0
eq   "add: SELinux label" "$(getlab "$m/overlay/RYuneStatusBar.apk")" u:object_r:system_file:s0
umnt "$m"
# everything else in the image is as it was: compare the two logical trees without the new file
m1=$(mnt "$W/p.img"); m2=$(mnt "$W/a.img")
same_rest=$(cd "$m1" && sudo find . -type f ! -name RYuneStatusBar.apk -exec sha256sum {} + | sort | sha256sum)
same_rest2=$(cd "$m2" && sudo find . -type f ! -name RYuneStatusBar.apk -exec sha256sum {} + | sort | sha256sum)
umnt "$m1"; umnt "$m2"
eq   "add: every other file is the same" "$same_rest" "$same_rest2"
check "add: nothing is left mounted" bash -c "! mountpoint -q '$W/a.img' && ! grep -q 'product_overlay' /proc/mounts"
check "add: no loop device is left on the result" bash -c "! sudo losetup -j '$W/a.img' --noheadings | grep -q ."

echo "-- add: two files at once, and the hash checks"
out=$(APK_SHA256="$(sha256sum < "$APK" | cut -d' ' -f1) $(sha256sum < "$APK2" | cut -c1-12)" po add "$W/p.img" "$W/a2.img" "$APK" "$APK2"); rc=$?
eq   "two files: exit 0" "$rc" 0
has  "two files: entries 3 -> 5" "$out" "entries in the overlay folder: 3 -> 5"
eq   "two files: both are in the folder" "$(listing "$W/a2.img")" "RYuneStatusBar.apk Second.apk SystemUI__auto_generated_rro_product.apk TeleService__auto_generated_rro_product.apk framework-res__auto_generated_rro_product.apk "
out=$(APK_SHA256="0000" po add "$W/p.img" "$W/a3.img" "$APK"); eq "a wrong APK hash is refused" "$?" 1
has  "... with the reason" "$out" "STOPPED: sha256 of $APK is"
check "... and no image was made" test ! -e "$W/a3.img"
out=$(APK_SHA256="aa bb" po add "$W/p.img" "$W/a3.img" "$APK"); eq "a hash list of the wrong length is refused" "$?" 1
out=$(SRC_SHA256="$P0" po add "$W/p.img" "$W/a3.img" "$APK"); eq "the right source hash is accepted" "$?" 0; rm -f "$W/a3.img"
out=$(SRC_SHA256="${P0:0:10}" po add "$W/p.img" "$W/a3.img" "$APK"); eq "... also as the start of the hash" "$?" 0; rm -f "$W/a3.img"
out=$(SRC_SHA256="deadbeef" po add "$W/p.img" "$W/a3.img" "$APK"); eq "a wrong source hash is refused" "$?" 1
check "... and no image was made (source hash)" test ! -e "$W/a3.img"

echo "-- add: things that are refused"
out=$(po add "$W/p.img" "$W/a.img" "$APK"); eq "an existing destination is not overwritten (exit 1)" "$?" 1
has  "... says so" "$out" "already exists; this script does not overwrite"
eq   "... and the existing destination is untouched" "$(listing "$W/a.img")" "RYuneStatusBar.apk SystemUI__auto_generated_rro_product.apk TeleService__auto_generated_rro_product.apk framework-res__auto_generated_rro_product.apk "
out=$(po add "$W/a.img" "$W/twice.img" "$APK"); eq "a name that is already in the image is refused" "$?" 1
has  "... says which" "$out" "RYuneStatusBar.apk is already in the image"
check "... and the half-made copy is deleted" test ! -e "$W/twice.img"
out=$(KEEP_ON_FAIL=1 po add "$W/a.img" "$W/twice.img" "$APK"); eq "KEEP_ON_FAIL=1: still refused" "$?" 1
has  "... says that it kept the copy" "$out" "kept $W/twice.img because KEEP_ON_FAIL=1"
check "... and kept it" test -e "$W/twice.img"; rm -f "$W/twice.img"
check "a failure leaves nothing mounted" bash -c "! grep -q 'product_overlay' /proc/mounts"
check "... and no loop device on the copy" bash -c "! sudo losetup -j '$W/twice.img' --noheadings 2>/dev/null | grep -q ."
out=$(po add "$W/p.img" "$W/n.img" "$W/notzip.apk"); eq "a file that is not a zip is refused" "$?" 1
out=$(po add "$W/p.img" "$W/n.img" "$W/plain.txt"); eq "a name that does not end in .apk is refused" "$?" 1
out=$(po add "$W/p.img" "$W/n.img" "$W/missing.apk"); eq "a missing file is refused" "$?" 1
out=$(po add "$W/missing.img" "$W/n.img" "$APK"); eq "a missing source image is refused" "$?" 1
check "none of these made an image" test ! -e "$W/n.img"
# an image without the reference overlay, and one whose reference has another label
T2=$W/tree2; mkdir -p "$T2/overlay"; head -c 2000 /dev/urandom > "$T2/overlay/Other.apk"; mkimg "$T2" "$W/noref.img"
label_tree "$W/noref.img" u:object_r:system_file:s0 overlay/Other.apk
out=$(po add "$W/noref.img" "$W/n.img" "$APK"); eq "no reference overlay in the image: refused" "$?" 1
has  "... says so" "$out" "the reference overlay SystemUI__auto_generated_rro_product.apk is not in the image"
T3=$W/tree3; mkdir -p "$T3/overlay"; head -c 2000 /dev/urandom > "$T3/overlay/SystemUI__auto_generated_rro_product.apk"; mkimg "$T3" "$W/badlab.img"
label_tree "$W/badlab.img" u:object_r:vendor_file:s0 overlay/SystemUI__auto_generated_rro_product.apk
out=$(po add "$W/badlab.img" "$W/n.img" "$APK"); eq "reference with another label: refused" "$?" 1
has  "... says so" "$out" "that label is not system_file"
check "... no image left" test ! -e "$W/n.img"
T4=$W/tree4; mkdir -p "$T4/etc"; echo x > "$T4/etc/a"; mkimg "$T4" "$W/noov.img"
out=$(po add "$W/noov.img" "$W/n.img" "$APK"); eq "an image without an overlay folder is refused" "$?" 1
has  "... says so" "$out" "no overlay folder in the image"
# the product/overlay layout (the image holds the whole /product as a subfolder)
T5=$W/tree5; mkdir -p "$T5/product/overlay"; head -c 2000 /dev/urandom > "$T5/product/overlay/SystemUI__auto_generated_rro_product.apk"; mkimg "$T5" "$W/sub.img"
label_tree "$W/sub.img" u:object_r:system_file:s0 product/overlay/SystemUI__auto_generated_rro_product.apk
out=$(po add "$W/sub.img" "$W/sub2.img" "$APK"); eq "product/overlay/ layout: works too" "$?" 0
eq   "... the file is in product/overlay" "$(listing "$W/sub2.img" product/overlay)" "RYuneStatusBar.apk SystemUI__auto_generated_rro_product.apk "

echo "-- remove (P17)"
BK=$PORT/backup/removed_$FW
out=$(FILE_SHA256="$FWSHA" po remove "$W/p.img" "$W/r.img" "$FW"); rc=$?
eq   "remove: exit 0" "$rc" 0
has  "remove: shows the hash of the file it removes" "$out" "$FW sha256 $FWSHA"
has  "remove: says it made the backup" "$out" "backup: $BK"
has  "remove: entries 3 -> 2" "$out" "entries in the overlay folder: 3 -> 2"
has  "remove: checks it is gone" "$out" "GONE  $FW"
eq   "remove: the other overlays stay" "$(listing "$W/r.img")" "SystemUI__auto_generated_rro_product.apk TeleService__auto_generated_rro_product.apk "
same "remove: the backup is the removed file" "$T/overlay/$FW" "$BK"
eq   "remove: the backup is read-only" "$(stat -c %a "$BK")" 444
check "remove: the e2fsck of the result is clean" e2fsck -fn "$W/r.img"
eq   "remove: the source image is unchanged" "$(sha256sum < "$W/p.img" | cut -d' ' -f1)" "$P0"
has  "remove: the estimate lists the chunk" "$out" "chunks that differ      : 0"
out=$(po remove "$W/p.img" "$W/r2.img" "$FW"); eq "a second remove with the same backup works (same content)" "$?" 0
has  "... and says the backup was already there" "$out" "backup already there"
out=$(po remove "$W/p.img" "$W/r3.img" "nothere.apk"); eq "a file that is not in the image is refused" "$?" 1
has  "... says so" "$out" "nothere.apk is not a regular file in the image"
out=$(FILE_SHA256="deadbeef" po remove "$W/p.img" "$W/r3.img" "SystemUI__auto_generated_rro_product.apk"); eq "a wrong FILE_SHA256 is refused" "$?" 1
check "... nothing was backed up" test ! -e "$PORT/backup/removed_SystemUI__auto_generated_rro_product.apk"
check "... and no image is left" test ! -e "$W/r3.img"
out=$(po remove "$W/p.img" "$W/r3.img" "overlay/$FW"); eq "a path instead of a name is refused" "$?" 1
has  "... says so" "$out" "give the file name only"
out=$(po remove "$W/p.img" "$W/r3.img" "TeleService__auto_generated_rro_product"); eq "a name without .apk is refused" "$?" 1
printf 'a different file' > "$PORT/backup/removed_TeleService__auto_generated_rro_product.apk"
out=$(po remove "$W/p.img" "$W/r3.img" "TeleService__auto_generated_rro_product.apk"); eq "a different backup of the same name stops it" "$?" 1
has  "... says so" "$out" "exists and is a different file"
eq   "... and the other file is not touched" "$(cat "$PORT/backup/removed_TeleService__auto_generated_rro_product.apk")" "a different file"
check "... and no image is left" test ! -e "$W/r3.img"
out=$(BACKUP_DIR="$W/other_backup" po remove "$W/p.img" "$W/r4.img" "$FW"); eq "BACKUP_DIR is used" "$?" 0
check "... the backup is there" test -f "$W/other_backup/removed_$FW"

echo "-- an image that e2fsck does not like is not handed over"
mkdir -p "$W/fakebin"; printf '#!/bin/sh\necho "fake e2fsck: problems found"\nexit 4\n' > "$W/fakebin/e2fsck"; chmod 755 "$W/fakebin/e2fsck"
out=$(E2FSCK="$W/fakebin/e2fsck" po add "$W/p.img" "$W/bad.img" "$APK"); eq "e2fsck exit 4: refused (exit 1)" "$?" 1
has  "... says why" "$out" "STOPPED: e2fsck reports a problem"
check "... and the image is deleted" test ! -e "$W/bad.img"
check "... and nothing is left mounted" bash -c "! grep -q 'product_overlay' /proc/mounts"

echo "-- add after remove: P17 then P18, as v15c was made"
out=$(po add "$W/r.img" "$W/v.img" "$APK"); eq "add on the image without the S20 overlay: exit 0" "$?" 0
eq   "the result has the new overlay and not the S20 one" "$(listing "$W/v.img")" "RYuneStatusBar.apk SystemUI__auto_generated_rro_product.apk TeleService__auto_generated_rro_product.apk "
check "... clean e2fsck" e2fsck -fn "$W/v.img"

echo "-- a nearly full image: 'No space left on device' without the fix"
FULL=$W/tree_full; mkdir -p "$FULL/overlay"; head -c 3000 /dev/urandom > "$FULL/overlay/SystemUI__auto_generated_rro_product.apk"
mkimg "$FULL" "$W/full.img" 4
label_tree "$W/full.img" u:object_r:system_file:s0 overlay/SystemUI__auto_generated_rro_product.apk
# fill it to the last block, then give 6 blocks back: about what the real product image has (about 220 of 308,599; its reserve is the maximum, 4096)
m=$(mktemp -d "$W/fm.XXXXXX"); sudo mount -o loop "$W/full.img" "$m"
L=$(findmnt -no SOURCE "$m" | xargs basename); echo 0 | sudo tee "/sys/fs/ext4/$L/reserved_clusters" >/dev/null
head -c 24576 /dev/zero | sudo tee "$m/keep6.bin" >/dev/null
sudo dd if=/dev/zero of="$m/filler.bin" bs=4096 2>/dev/null
sudo rm -f "$m/keep6.bin"; sync
free=$(sudo python3 -I -c 'import os,sys; s=os.statvfs(sys.argv[1]); print(s.f_bfree)' "$m")
sudo umount "$m"; rmdir "$m"
echo "   (the image has $free free blocks)"
[ "$free" -ge 4 ] && [ "$free" -le 12 ] && ok || bad "the nearly full image has $free free blocks, expected about 6"
# control: without the workaround, the kernel refuses a 5 KB file even for root
m=$(mktemp -d "$W/fm.XXXXXX"); sudo mount -o loop "$W/full.img" "$m"
if sudo cp "$APK" "$m/ctl.apk" 2>/dev/null; then
  skip "this kernel allowed the copy with the default block reserve; the control case does not apply here"
else ok; fi
sudo rm -f "$m/ctl.apk"; sudo umount "$m"; rmdir "$m"
out=$(po add "$W/full.img" "$W/full2.img" "$APK"); rc=$?
eq   "add on the nearly full image: exit 0" "$rc" 0
has  "... the reserve was switched off" "$out" "reserve  : 0  (after)"
has  "... the file is checked" "$out" "SAME CONTENT  RYuneStatusBar.apk"
check "... clean e2fsck" e2fsck -fn "$W/full2.img"
m=$(mnt "$W/full2.img"); cmp -s "$m/overlay/RYuneStatusBar.apk" "$APK" && ok || bad "the whole file is in the nearly full image"; umnt "$m"

finish
