#!/bin/bash
# P20: replace /vendor/bin/install-recovery.sh of a vendor image with a short stub, so that the stock recovery is no longer
# written back to the recovery partition at every boot. Works on image FILES on the PC (WSL / Linux). Does NOT write to the
# phone. SRC.img is never changed: DST.img is a copy that is edited and checked.
#
#   vendor_recovery_stub.sh SRC.img DST.img
#
# What it does, in this order: check the inputs; copy SRC to DST; loop-mount DST read-write; check that the file is the stock
# script (a regular file that contains "applypatch" and "recovery-from-boot.p", and is not the stub already); print its inode,
# mode, owner and SELinux label; write the stub into THE SAME FILE (tee: same inode, so the same owner, mode and label) and print
# them again, stopping if one of them changed; unmount; e2fsck -fn; mount DST read-only and compare the file with the stub; list
# the 4 KiB blocks that differ from SRC (and the chunks they are in, for the flash-dev tools); print the sha256 of DST.
# If anything fails, DST is deleted (so that a half-made image cannot be flashed); KEEP_ON_FAIL=1 keeps it for a look.
#
# Why the stub sets the property: the stock script ends by setting vendor.ota.recovery.status (200 when the recovery is
# installed), and /system/etc/init/uncrypt.rc has "on property:vendor.ota.recovery.status=*" -> "start clear-fota". The stub does
# only what the stock script does when the recovery is already installed, so that trigger keeps working (P20).
#
# Environment:
#   SRC_SHA256   refuse unless SRC.img has this sha256 (all of it, or its first characters)
#   MNT          mount point (default: a temporary folder)
#   CB           chunk size in 4 KiB blocks for the estimate (default 25600)
#   E2FSCK       the e2fsck to run (default: e2fsck); the tests put a fake one here
#   KEEP_ON_FAIL set to 1 to keep DST after a failure
set -u
CB=${CB:-25600}
E2FSCK=${E2FSCK:-e2fsck}
TARGET=bin/install-recovery.sh
S=""; [ "$(id -u)" -ne 0 ] && S="sudo"
MOUNTED=0; DST=""; MADE_MNT=0; MNT=${MNT:-}

STUB='#!/vendor/bin/sh
# RYuneROM (patch P20). The stock script rewrote the recovery partition with the stock recovery
# at every boot, which removed any custom recovery. This stub does only what the stock script
# does when the recovery is already installed, so that vendor.ota.recovery.status is still set.
log -t install_recovery "Recovery restore is disabled in this ROM" && setprop vendor.ota.recovery.status 200
'

usage() { sed -n '2,5p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }
die() {
  echo; echo "STOPPED: $*"
  [ "$MOUNTED" = 1 ] && $S umount "$MNT" 2>/dev/null
  [ "$MADE_MNT" = 1 ] && rmdir "$MNT" 2>/dev/null
  if [ -n "$DST" ] && [ -e "$DST" ]; then
    if [ "${KEEP_ON_FAIL:-}" = 1 ]; then echo "(kept $DST because KEEP_ON_FAIL=1; do not flash it)"; else rm -f "$DST"; echo "($DST deleted)"; fi
  fi
  exit 1
}
label_of() { $S python3 -I -c 'import os,sys
try: print(os.getxattr(sys.argv[1], "security.selinux", follow_symlinks=False).decode().strip("\0"))
except OSError: print("(none)")' "$1"; }
facts() { # inode, mode, owner and label of a file, one line
  echo "$($S stat -c 'inode %i  mode %a  owner %u:%g' "$1")  label $(label_of "$1")"
}

[ $# -eq 2 ] || usage
SRC=$1; DST_ARG=$2

echo "== 1/7  check the inputs"
[ -f "$SRC" ] || die "$SRC is not a file"
if [ -n "${SRC_SHA256:-}" ]; then
  h=$(sha256sum "$SRC" | cut -d' ' -f1)
  case "$h" in "$SRC_SHA256"*) echo "   OK  $SRC sha256 $h" ;; *) die "sha256 of $SRC is $h, not $SRC_SHA256" ;; esac
fi
[ -e "$DST_ARG" ] && die "$DST_ARG already exists; this script does not overwrite"

echo "== 2/7  copy $(basename "$SRC") to $(basename "$DST_ARG")"
DST=$DST_ARG
cp "$SRC" "$DST" || die "cp failed (disk space?)"
ls -l "$DST" | awk '{print "   size", $5}'

echo "== 3/7  mount (read-write)"
if [ -z "$MNT" ]; then MNT=$(mktemp -d "${TMPDIR:-/tmp}/vendor_recovery_stub.XXXXXX") || die "mktemp"; MADE_MNT=1; else $S mkdir -p "$MNT" || die "mkdir $MNT"; fi
$S mount -o loop "$DST" "$MNT" || die "mount failed (not root? no loop device?)"
MOUNTED=1
F="$MNT/$TARGET"

echo "== 4/7  replace /vendor/$TARGET"
[ -f "$F" ] && [ ! -L "$F" ] || die "/vendor/$TARGET is not a regular file in the image"
$S grep -q 'Recovery restore is disabled' "$F" && die "/vendor/$TARGET is the stub already"
$S grep -q 'applypatch' "$F" && $S grep -q 'recovery-from-boot.p' "$F" || die "/vendor/$TARGET is not the stock script (it does not mention applypatch and recovery-from-boot.p)"
before=$(facts "$F"); echo "   before : $before  $($S stat -c %s "$F") bytes"
printf '%s' "$STUB" | $S tee "$F" >/dev/null || die "writing the stub failed"
$S sync
after=$(facts "$F"); echo "   after  : $after  $($S stat -c %s "$F") bytes"
[ "$before" = "$after" ] || die "inode, mode, owner or label changed (see above)"
echo "   inode, mode, owner and label are unchanged"
$S umount "$MNT" || die "umount failed"
MOUNTED=0

echo "== 5/7  e2fsck (read only; must be clean)"
$S "$E2FSCK" -fn "$DST" | tail -3
[ "${PIPESTATUS[0]}" = 0 ] || die "e2fsck reports a problem"

echo "== 6/7  read the image again and check the result"
$S mount -o loop,ro "$DST" "$MNT" || die "second mount failed"; MOUNTED=1
if printf '%s' "$STUB" | $S cmp -s - "$MNT/$TARGET"; then echo "   SAME CONTENT  /vendor/$TARGET is the stub ($($S stat -c %s "$MNT/$TARGET") bytes)"; else die "the file in the image is not the stub"; fi
$S umount "$MNT"; MOUNTED=0
[ "$MADE_MNT" = 1 ] && rmdir "$MNT" 2>/dev/null

echo "== 7/7  what differs from $(basename "$SRC") (4 KiB blocks, chunks of $CB blocks)"
python3 -I - "$SRC" "$DST" "$CB" <<'PY'
import sys
a, b, cb = open(sys.argv[1], 'rb'), open(sys.argv[2], 'rb'), int(sys.argv[3])
i, diff = 0, []
while True:
    x, y = a.read(4096), b.read(4096)
    if not x and not y:
        break
    if x != y:
        diff.append(i)
    i += 1
chunks = {}
for k in diff:
    chunks[k // cb] = chunks.get(k // cb, 0) + 1
print('   total blocks            :', i)
print('   differing blocks        : %d  %s' % (len(diff), ' '.join(map(str, diff[:60])) + (' ...' if len(diff) > 60 else '')))
print('   chunks that differ      :', ' '.join(map(str, sorted(chunks))))
print('   differing blocks / chunk:', ' '.join('%d:%d' % (c, chunks[c]) for c in sorted(chunks)))
PY
sha256sum "$DST"
echo
echo "DONE. Image ready: $DST (the phone was not touched). Flash only the differing chunks, see tools/README.md (flash-dev)."
