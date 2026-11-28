#!/bin/bash
# Scripts that edit images: mount_all, compare1/2, patch1, a2dp_prop, a2dp_odm, apex_flatten.
# Uses small REAL ext4 images and real loop mounts (needs root or passwordless sudo). Nothing leaves $W.
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
need python3 mke2fs e2fsck mountpoint sudo
can_mount || { echo "$TNAME: SKIPPED (cannot loop-mount here; needs root and loop devices)"; exit 0; }

PORT=$W/port; mkdir -p "$PORT"/{build,backup,mnt,s10/csc,s20/super,scratch}
# the fixtures need files owned by uid 1000, 2000 and root, which only root may create: go through sudo (also fine when already root)
chown() { sudo chown "$@"; }
chmod() { sudo chmod "$@"; }
BS=4096; MB=8; TOTAL=$((MB*1024*1024/BS))
mkimg() { mke2fs -q -t ext4 -O ^has_journal -b $BS -F -d "$1" "$2" ${3:-$MB}M >/dev/null 2>&1; }
lab()   { sudo python3 -I -c 'import os,sys; os.setxattr(sys.argv[1],"security.selinux",sys.argv[2].encode()+b"\0",follow_symlinks=False)' "$1" "$2"; }
getlab(){ sudo python3 -I -c 'import os,sys; print(os.getxattr(sys.argv[1],"security.selinux",follow_symlinks=False).decode().strip("\0"))' "$1"; }
label_tree() { # label_tree IMG LABEL PATH...   (labels the given paths inside an image)
  local img=$1 l=$2; shift 2; local m; m=$(mktemp -d "$W/lm.XXXXXX")
  sudo mount -o loop "$img" "$m" && { local p; for p in "$@"; do lab "$m/$p" "$l"; done; sudo umount "$m"; }; rmdir "$m"; }
mnt() { local d; d=$(mktemp -d "$W/mm.XXXXXX"); sudo mount -o loop,ro "$1" "$d" && echo "$d"; }
umnt() { sudo umount "$1" && rmdir "$1"; }
# logical content of an image (paths, types, modes, owners, link targets, SELinux labels, file hashes); a rw mount alone changes
# superblock fields, so "unchanged" is judged on content, not on raw bytes
tree_hash() { local d; d=$(mnt "$1") || return 1
  ( cd "$d" && sudo find . -mindepth 1 -printf '%p|%y|%m|%u:%g|%l\n' | sort; sudo find . -type f -exec sha256sum {} + | sort
    sudo python3 -I -c 'import os
for dp,dn,fn in os.walk("."):
    for n in dn+fn:
        p=os.path.join(dp,n)
        print(p,[ (k,os.getxattr(p,k,follow_symlinks=False)) for k in sorted(os.listxattr(p,follow_symlinks=False)) ])' | sort ) | sha256sum
  umnt "$d"; }

# ---------------------------------------------------------------- fixtures
T=$W/trees; mkdir -p "$T"/{ours,s20,s10,ven}
# our working system image
O=$T/ours
mkdir -p "$O"/odm "$O"/system/{lib/hw,etc/init,bin,system_ext/etc/selinux}
ln -s /vendor/odm/lib "$O/odm/lib"; ln -s /vendor/odm/lib64 "$O/odm/lib64"
printf 'ro.build.product=beyond1lte\nro.example=1\n' > "$O/system/build.prop"
printf 'a2dp' > "$O/system/lib/hw/audio.a2dp.default.so"; printf 'chrome' > "$O/system/lib/libchrome.so"
chmod 644 "$O/system/lib/hw/audio.a2dp.default.so" "$O/system/lib/libchrome.so"
printf 'on boot\n# bringup: sementara, dibuang nanti\n    setprop odsign.key.done 1\n' > "$O/system/etc/init/zz_dbglog.rc"
printf '(a)\n(typepermissive kernel)\n(b)\n(typepermissive init)\n(c)\n' > "$O/system/system_ext/etc/selinux/system_ext_sepolicy.cil"
for f in a b c d keep; do printf "$f" > "$O/system/etc/$f"; done
printf 'suid' > "$O/system/bin/su1"
printf 'cap' > "$O/system/bin/cap1"
# S20 donor system: owners for the paths above
mkdir -p "$T/s20/system/etc" "$T/s20/system/bin"
for f in a d keep; do printf x > "$T/s20/system/etc/$f"; done
printf x > "$T/s20/system/bin/su1"; printf x > "$T/s20/system/bin/cap1"
# S10 system: owner for b only
mkdir -p "$T/s10/system/etc"; printf x > "$T/s10/system/etc/b"
# S10 vendor
V=$T/ven; mkdir -p "$V/lib/hw" "$V/etc/vintf"; printf x > "$V/lib/hw/android.hardware.audio@5.0-impl.so"
printf 'ro.vendor.build.version.sdk=31\n' > "$V/build.prop"; printf '<manifest version="1.0" type="device" target-level="4"></manifest>\n' > "$V/etc/vintf/manifest.xml"
# Owners. The test expects the S20 files below to be owned by root (what root gets by creating them); say so explicitly, so that the
# test also works for an ordinary user with sudo. (The trees themselves stay owned by the user: later fixtures are written into them.)
chown 0:0 "$T/s20/system/etc/a" "$T/s20/system/etc/d" "$T/s20/system/bin/su1" "$T/s20/system/bin/cap1"
chown 1000:1000 "$O/system/etc/a" "$O/system/etc/b" "$O/system/etc/c" "$O/system/etc/keep"; chown 0:1000 "$O/system/etc/d"
chown 1000:1000 "$O/system/bin/su1"; chmod 4755 "$O/system/bin/su1"
chown 1000:1000 "$O/system/bin/cap1"; chmod 755 "$O/system/bin/cap1"
chown 1000:1000 "$T/s20/system/etc/keep"                       # the S20 really has 1000:1000 here -> stays
chown 2000:2000 "$T/s10/system/etc/b"

build_all() { # (re)create all images in $PORT from the trees
  mkimg "$O" "$PORT/build/system_new.img"
  mkimg "$T/s20" "$PORT/s20/super/system.img"; mkimg "$T/s10" "$PORT/s10/system.img"; mkimg "$V" "$PORT/s10/vendor.img"
  label_tree "$PORT/build/system_new.img" "u:object_r:system_file:s0" system/build.prop system/etc/init/zz_dbglog.rc \
      system/system_ext/etc/selinux/system_ext_sepolicy.cil system/lib/hw/audio.a2dp.default.so system/lib/libchrome.so
  label_tree "$PORT/s10/vendor.img" "u:object_r:vendor_file:s0" lib lib/hw lib/hw/android.hardware.audio@5.0-impl.so
  # a file capability on cap1 (chown clears it)
  local m; m=$(mktemp -d "$W/cap.XXXXXX"); sudo mount -o loop "$PORT/build/system_new.img" "$m"
  sudo python3 -I -c 'import os,sys; os.setxattr(sys.argv[1],"security.capability",b"\x01\x00\x00\x02"+bytes(16),follow_symlinks=False)' "$m/system/bin/cap1"
  sudo umount "$m"; rmdir "$m"; }
build_all
cp --sparse=always "$PORT/build/system_new.img" "$PORT/backup/system_new.v13_stageA_ok.img"
cp "$PORT/build/system_new.img" "$W/system_start.img"
run() { ( cd "$PORT" && PORT=$PORT CB=512 TOTAL=$TOTAL bash "$@" ) 2>&1; }

echo "-- a second read-write mount of the working image must be refused"
mkdir -p "$PORT/mnt/new_system"; rm -f "$PORT"/backup/system_new.v13b_odm_a2dp.img "$PORT"/backup/system_new.v12_csc_ok.img
sudo mount -o loop "$PORT/build/system_new.img" "$PORT/mnt/new_system"
for sc in P12-P13_a2dp/a2dp_odm.sh P12-P13_a2dp/a2dp_prop.sh; do
  out=$(run "$RP/$sc"); rc=$?
  eq   "$sc refuses while mnt/new_system is mounted" "$rc" 1
  has  "$sc explains" "$out" "already attached to a loop device"
done
check "a2dp_prop made no backup before refusing" test ! -e "$PORT/backup/system_new.v13b_odm_a2dp.img"
check "nothing mounted at mnt/s afterwards" bash -c "! mountpoint -q '$PORT/mnt/s'"
sudo umount "$PORT/mnt/new_system"
rm -rf "$PORT/mnt/new_system"
cp "$W/system_start.img" "$PORT/build/system_new.img"      # a read-write mount changes superblock fields; restore the byte-exact start state

echo "-- a2dp_odm.sh"
out=$(run "$RP/P12-P13_a2dp/a2dp_odm.sh"); rc=$?
eq   "a2dp_odm exits 0" "$rc" 0
has  "reference labels read from the S10 vendor" "$out" "reference labels: lib=u:object_r:vendor_file:s0"
has  "audio.a2dp copied with identical content" "$out" "/odm/lib/hw/audio.a2dp.default.so"; has "content check" "$out" "content equals source: True"
has  "fsck clean" "$out" "e2fsck rc=0"
has  "write estimate printed" "$out" "total differing blocks:"
m=$(mnt "$PORT/build/system_new.img")
check "/odm/lib is now a real directory" test -d "$m/odm/lib" -a ! -L "$m/odm/lib"
eq    "/odm/lib64 is still the symlink" "$(readlink "$m/odm/lib64")" /vendor/odm/lib64
eq    "audio.a2dp content" "$(cat "$m/odm/lib/hw/audio.a2dp.default.so")" a2dp
eq    "libchrome content" "$(cat "$m/odm/lib/libchrome.so")" chrome
eq    "file mode 0644" "$(stat -c %a "$m/odm/lib/libchrome.so")" 644
eq    "dir mode 0755" "$(stat -c %a "$m/odm/lib/hw")" 755
eq    "file label = the S10 vendor .so label" "$(getlab "$m/odm/lib/libchrome.so")" "u:object_r:vendor_file:s0"
eq    "dir label = the S10 vendor lib label" "$(getlab "$m/odm/lib/hw")" "u:object_r:vendor_file:s0"
umnt "$m"
cp "$PORT/build/system_new.img" "$W/system_after_odm.img"
# precondition: the working image must be the backup
cp "$W/system_start.img" "$PORT/build/system_new.img"; cp "$W/system_start.img" "$PORT/backup/system_new.v13_stageA_ok.img"
printf 'x' | dd of="$PORT/build/system_new.img" bs=1 seek=5000000 conv=notrunc 2>/dev/null
out=$(run "$RP/P12-P13_a2dp/a2dp_odm.sh"); rc=$?
eq   "refuses when the working image differs from the backup" "$rc" 1
has  "says so" "$out" "DIFFERENT from the backup"
check "image not edited after the refusal" bash -c "! sudo mount -o loop,ro '$PORT/build/system_new.img' '$W/x' 2>/dev/null"
# the odm script must also refuse when /odm/lib is not the expected symlink: run it on the already-edited image
cp "$W/system_after_odm.img" "$PORT/build/system_new.img"; cp "$W/system_after_odm.img" "$PORT/backup/system_new.v13_stageA_ok.img"
out=$(run "$RP/P12-P13_a2dp/a2dp_odm.sh"); rc=$?
eq   "second run refuses (already a directory)" "$rc" 1
has  "explains" "$out" "AssertionError: not the expected symlink"
has  "prints the restore command" "$out" "Restore: cp --sparse=always"
differ_hash=$(tree_hash "$W/system_start.img")
[ "$differ_hash" != "$(tree_hash "$W/system_after_odm.img")" ] && ok || bad "tree_hash must see the difference between the image before and after the odm edit"
eq   "image content unchanged after the refused edit" "$(tree_hash "$PORT/build/system_new.img")" "$(tree_hash "$W/system_after_odm.img")"

echo "-- a2dp_prop.sh"
build_all; cp "$PORT/build/system_new.img" "$W/system_start.img"; rm -f "$PORT"/backup/system_new.v13b_odm_a2dp.img
m=$(mnt "$PORT/build/system_new.img"); ino_before=$(stat -c %i "$m/system/build.prop"); lab_before=$(getlab "$m/system/build.prop"); umnt "$m"
out=$(run "$RP/P12-P13_a2dp/a2dp_prop.sh"); rc=$?
eq   "a2dp_prop exits 0" "$rc" 0
has  "inode and label preserved" "$out" "same inode: True | same label: True"
has  "exactly one property line" "$out" "must be 1):"
has  "fsck clean" "$out" "e2fsck rc=0"
same "backup is the state before the edit" "$PORT/backup/system_new.v13b_odm_a2dp.img" "$W/system_start.img"
eq   "backup is read-only (444)" "$(stat -c %a "$PORT/backup/system_new.v13b_odm_a2dp.img")" 444
m=$(mnt "$PORT/build/system_new.img")
eq   "one property line" "$(grep -c '^persist.bluetooth.a2dp_offload.disabled=true$' "$m/system/build.prop")" 1
eq   "old lines kept" "$(head -n 2 "$m/system/build.prop" | tr '\n' ' ')" "ro.build.product=beyond1lte ro.example=1 "
has  "comment explains why" "$(cat "$m/system/build.prop")" "DO NOT remove"
eq   "label kept" "$(getlab "$m/system/build.prop")" "$lab_before"
eq   "same inode" "$(stat -c %i "$m/system/build.prop")" "$ino_before"
umnt "$m"
out=$(run "$RP/P12-P13_a2dp/a2dp_prop.sh"); rc=$?
eq   "refuses to overwrite an existing backup" "$rc" 1
has  "says so" "$out" "already exists, stopping"
# property already present: the python step must refuse and leave the image alone
cp "$PORT/build/system_new.img" "$W/system_with_prop.img"; rm -f "$PORT/backup/system_new.v13b_odm_a2dp.img"
out=$(run "$RP/P12-P13_a2dp/a2dp_prop.sh"); rc=$?
eq   "refuses when the property is already there" "$rc" 1
has  "assertion message" "$out" "the property already exists, stopping"
eq   "image content unchanged" "$(tree_hash "$PORT/build/system_new.img")" "$(tree_hash "$W/system_with_prop.img")"

echo "-- patch1.sh"
N=$PORT/mnt/new_system; S10=$PORT/mnt/s10system; rm -rf "$N" "$S10" "$PORT/backup/orig_s20"
mkdir -p "$N/system"/{etc,cameradata,lib,lib64} "$N/persist" "$S10/system"/{etc,cameradata,lib,lib64} "$S10/persist"
printf 'ro.product.system.device=x1s\nro.build.product=x1s\n' > "$N/system/build.prop"; cp "$N/system/build.prop" "$W/build.prop.orig"
printf 'ours-ff' > "$N/system/etc/floating_feature.xml"; printf 'ours-cam' > "$N/system/cameradata/camera-feature.xml"
printf 'marker-ours' > "$N/persist/marker"
printf 'x' > "$S10/system/build.prop"; printf 's10-ff' > "$S10/system/etc/floating_feature.xml"; printf 's10-cam' > "$S10/system/cameradata/camera-feature.xml"
printf 'sribs10-32' > "$S10/system/lib/libSribStarEffect.camera.samsung.so"; printf 'sribs10-64' > "$S10/system/lib64/libSribStarEffect.camera.samsung.so"
printf 'dp' > "$S10/dpolicy"; ln -s /system/lib "$S10/lib"; printf 'pem' > "$S10/publiccert.pem"; printf 'marker-s10' > "$S10/persist/marker"
out=$(run "$RP/P01-P03_identity/patch1.sh"); rc=$?
eq   "patch1 exits 0" "$rc" 0
same "originals backed up (build.prop)" "$PORT/backup/orig_s20/system_build.prop" "$W/build.prop.orig"
eq   "originals backed up (floating_feature)" "$(cat "$PORT/backup/orig_s20/floating_feature.xml")" ours-ff
eq   "originals backed up (camera-feature)" "$(cat "$PORT/backup/orig_s20/camera-feature.xml")" ours-cam
has  "identity patched" "$(cat "$N/system/build.prop")" "ro.product.system.device=beyond1"
has  "identity patched (product)" "$(cat "$N/system/build.prop")" "ro.build.product=beyond1lte"
eq   "S10 floating_feature copied" "$(cat "$N/system/etc/floating_feature.xml")" s10-ff
eq   "S10 camera-feature copied" "$(cat "$N/system/cameradata/camera-feature.xml")" s10-cam
eq   "libSribStarEffect 32-bit" "$(cat "$N/system/lib/libSribStarEffect.camera.samsung.so")" sribs10-32
eq   "libSribStarEffect 64-bit" "$(cat "$N/system/lib64/libSribStarEffect.camera.samsung.so")" sribs10-64
eq   "dpolicy copied" "$(cat "$N/dpolicy")" dp
check "lib symlink copied as a symlink" test -L "$N/lib"
eq   "publiccert.pem copied" "$(cat "$N/publiccert.pem")" pem
eq   "existing root entry is not overwritten" "$(cat "$N/persist/marker")" marker-ours
has  "tells which entry already existed" "$out" "already there: persist"
# the backup must never be overwritten by a second run (cp -n)
printf 'changed-after' > "$N/system/etc/floating_feature.xml"
run "$RP/P01-P03_identity/patch1.sh" >/dev/null
eq   "second run keeps the first backup (cp -n)" "$(cat "$PORT/backup/orig_s20/floating_feature.xml")" ours-ff
rm -rf "$N"; out=$(run "$RP/P01-P03_identity/patch1.sh"); rc=$?
eq   "refuses when the new system is not there" "$rc" 1
has  "says FAILED" "$out" "FAILED"

echo "-- apex_flatten.py"
mkdir -p "$W/pl"; echo hello > "$W/pl/hello.txt"; mkdir -p "$W/pl/lib64"; echo so > "$W/pl/lib64/libx.so"
mkimg "$W/pl" "$W/payload.img" 2
python3 -I "$HERE/mkapex.py" "$W/apex" "$W/payload.img"; mkdir -p "$W/bk" "$W/wk"
out=$(sudo python3 -I "$RP/P04_apex-flatten/apex_flatten.py" "$W/apex" "$W/bk" "$W/wk" com.android.bar); rc=$?
eq   "apex_flatten exits 0" "$rc" 0
has  "flattened foo" "$out" "OK  com.android.foo.apex"
eq   "payload copied" "$(cat "$W/apex/com.android.foo/lib64/libx.so")" so
check "manifest present" test -s "$W/apex/com.android.foo/apex_manifest.pb"
eq   "public key written" "$(cat "$W/apex/com.android.foo/apex_pubkey")" PUBKEY
check "lost+found removed" test ! -e "$W/apex/com.android.foo/lost+found"
check "original moved to the backup folder" test -f "$W/bk/com.android.foo.apex" -a ! -e "$W/apex/com.android.foo.apex"
check "skipped module left alone" test -f "$W/apex/com.android.bar.capex" -a ! -e "$W/apex/com.android.bar"
check "non-apex file left alone" test -f "$W/apex/notes.txt"
has  "summary" "$out" "Flattened: 1  Skipped: [('com.android.bar.capex', 'com.android.bar')]"
check "nothing left mounted" bash -c "! grep -q '$W/wk' /proc/mounts"
out=$(sudo python3 -I "$RP/P04_apex-flatten/apex_flatten.py" "$W/apex" "$W/bk" "$W/wk"); 
has  "compressed apex flattened when not skipped" "$out" "OK  com.android.bar.capex"
eq   "compressed apex content" "$(cat "$W/apex/com.android.bar/hello.txt")" hello
python3 -I "$HERE/mkapex.py" "$W/apex2" "$W/payload.img"; mkdir -p "$W/apex2/com.android.foo"
out=$(sudo python3 -I "$RP/P04_apex-flatten/apex_flatten.py" "$W/apex2" "$W/bk2" "$W/wk" com.android.bar)
has  "an existing directory is not overwritten" "$out" "SKIPPED (directory already exists)"
check "its apex file stays" test -f "$W/apex2/com.android.foo.apex"

echo "-- mount_all.sh, compare1.sh, compare2.sh"
build_all
mkdir -p "$T/s20v/system" "$T/s20v/etc/vintf"; printf 'ro.vendor.build.version.sdk=30\n' > "$T/s20v/build.prop"; printf '<manifest></manifest>\n' > "$T/s20v/etc/vintf/manifest.xml"
for n in product odm; do mkdir -p "$T/e_$n"; echo x > "$T/e_$n/x"; done
mkdir -p "$T/s20/system" "$T/s10/system/cameradata" "$T/s20/system/cameradata" "$T/s10/system/etc" "$T/s20/system/etc"
printf 'ro.product.model=SM-G973F\n' > "$T/s10/system/build.prop"; printf 'ro.product.model=SM-G980F\n' > "$T/s20/system/build.prop"
printf '<a/>\n' > "$T/s10/system/etc/floating_feature.xml"; printf '<b/>\n' > "$T/s20/system/etc/floating_feature.xml"
printf 'c1\n' > "$T/s10/system/cameradata/camera-feature.xml"; printf 'c2\n' > "$T/s20/system/cameradata/camera-feature.xml"
printf 'only10' > "$T/s10/system/only10"; printf 'only20' > "$T/s20/system/only20"
mkimg "$T/s20" "$PORT/s20/super/system.img"; mkimg "$T/s10" "$PORT/s10/system.img"; mkimg "$T/s20v" "$PORT/s20/super/vendor.img"
mkimg "$T/e_product" "$PORT/s20/super/product.img"; mkimg "$T/e_odm" "$PORT/s20/super/odm.img"; mkimg "$T/e_product" "$PORT/s10/csc/product.img"
out=$(run "$RT/extract/mount_all.sh"); rc=$?
eq   "mount_all exits 0" "$rc" 0
for d in system vendor product odm s10system s10vendor s10product new_system; do check "mounted: $d" mountpoint -q "$PORT/mnt/$d"; done
check "donor images are read-only" bash -c "! sudo touch '$PORT/mnt/system/x' 2>/dev/null"
check "the working system image is writable" sudo touch "$PORT/mnt/new_system/x"
out=$(run "$RT/extract/mount_all.sh"); eq "second run (already mounted) exits 0" "$?" 0
out=$(run "$RT/inspect/compare1.sh"); has "compare1 reads the S10 vendor" "$out" "ro.vendor.build.version.sdk=31"; has "compare1 reads the S20 vendor" "$out" "ro.vendor.build.version.sdk=30"
has  "compare1 lists the vintf manifest" "$out" "target-level"
out=$(run "$RT/inspect/compare2.sh"); has "compare2 reports where it wrote" "$out" "done -> $PORT/scratch/compare2"
has  "compare2: identity of the S10" "$(cat "$PORT/scratch/compare2/compare2.txt")" "ro.product.model=SM-G973F"
has  "compare2: identity of the S20" "$(cat "$PORT/scratch/compare2/compare2.txt")" "ro.product.model=SM-G980F"
has  "compare2: file only in the S10" "$(cat "$PORT/scratch/compare2/only_s10.txt")" only10
has  "compare2: file only in the S20" "$(cat "$PORT/scratch/compare2/only_s20.txt")" only20
out=$(cd "$PORT" && PORT=$PORT OUT=$W/outdir bash "$RT/inspect/compare2.sh" 2>&1); check "compare2: OUT is honoured" test -s "$W/outdir/compare2.txt"
for d in new_system system vendor product odm s10system s10vendor s10product; do sudo umount "$PORT/mnt/$d" 2>/dev/null; done
finish
