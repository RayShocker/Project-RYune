#!/bin/bash
# P17 / P18: remove an overlay APK from /product/overlay of a product image, or add APKs to it. Works on image FILES on the PC
# (WSL / Linux). Does NOT write to the phone. SRC.img is never changed: DST.img is a copy that is edited and checked.
#
#   product_overlay.sh remove SRC.img DST.img NAME.apk            P17: NAME.apk = framework-res__auto_generated_rro_product.apk
#   product_overlay.sh add    SRC.img DST.img FILE.apk [FILE.apk ...]    P18: FILE.apk = RYuneStatusBar.apk (build_statusbar_rro.py final)
#
# What it does, in this order: check the inputs; copy SRC to DST; loop-mount DST; switch off ext4's block reserve for this mount
# (see below); edit /product/overlay; unmount; e2fsck -fn; mount DST read-only and check the result; list the 4 KiB blocks that differ
# from SRC (and the chunks they are in, for tools/flash-dev/fix_blocks.py); print the sha256 of DST.
#   add:    each file is copied as root:root, mode 0644, with the SELinux label of SystemUI__auto_generated_rro_product.apk (which
#           must be u:object_r:system_file:s0), so it is the same as the other overlays there. An existing name is never replaced.
#   remove: the file is first copied to $BACKUP_DIR (an existing, different backup stops the script), then deleted.
# If anything fails, DST is deleted (so that a half-made image cannot be flashed); KEEP_ON_FAIL=1 keeps it for a look.
#
# Why the block reserve: the product image is almost full (about 220 free 4 KiB blocks of 308,599), and the kernel keeps
# s_resv_clusters (up to 4096 clusters) back from every write, even from root, so a copy of a 5 KB file fails with
# "No space left on device" and leaves an empty file. The reserve is a mount setting (/sys/fs/ext4/<loop>/reserved_clusters), not
# part of the image, so setting it to 0 for the mount is safe; the image is checked with e2fsck afterwards.
#
# Environment:
#   PORT         project folder (default: $HOME/port)
#   BACKUP_DIR   where `remove` keeps the file it deletes (default: $PORT/backup)
#   SRC_SHA256   refuse unless SRC.img has this sha256 (all of it, or its first characters)
#   FILE_SHA256  remove: refuse unless the file inside the image has this sha256 (the S20's overlay: 76cf1144c52854f0991c0e9b7b760b42231e09fd6abe7d5b31e36f29d39d8ce3)
#   APK_SHA256   add: sha256 of each FILE.apk, in the order given, space separated (a build with your own key has its own hash)
#   MNT          mount point (default: a temporary folder)
#   CB           chunk size in 4 KiB blocks for the estimate (default 25600)
#   E2FSCK       the e2fsck to run (default: e2fsck); the tests put a fake one here
#   KEEP_ON_FAIL set to 1 to keep DST after a failure
set -u
PORT=${PORT:-$HOME/port}
BACKUP_DIR=${BACKUP_DIR:-$PORT/backup}
CB=${CB:-25600}
E2FSCK=${E2FSCK:-e2fsck}
S=""; [ "$(id -u)" -ne 0 ] && S="sudo"
MOUNTED=0; DST=""; MADE_MNT=0; MNT=${MNT:-}

usage() { sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }
die() {
  echo; echo "STOPPED: $*"
  [ "$MOUNTED" = 1 ] && $S umount "$MNT" 2>/dev/null
  [ "$MADE_MNT" = 1 ] && rmdir "$MNT" 2>/dev/null
  if [ -n "$DST" ] && [ -e "$DST" ]; then
    if [ "${KEEP_ON_FAIL:-}" = 1 ]; then echo "(kept $DST because KEEP_ON_FAIL=1; do not flash it)"; else rm -f "$DST"; echo "($DST deleted)"; fi
  fi
  exit 1
}

[ $# -ge 4 ] || usage
MODE=$1; SRC=$2; DST_ARG=$3; shift 3
case "$MODE" in
  add)    [ $# -ge 1 ] || usage ;;
  remove) [ $# -eq 1 ] || usage ;;
  *)      usage ;;
esac
FILES=("$@")

echo "== 1/7  check the inputs"
[ -f "$SRC" ] || die "$SRC is not a file"
if [ -n "${SRC_SHA256:-}" ]; then
  h=$(sha256sum "$SRC" | cut -d' ' -f1)
  case "$h" in "$SRC_SHA256"*) echo "   OK  $SRC sha256 $h" ;; *) die "sha256 of $SRC is $h, not $SRC_SHA256" ;; esac
fi
[ -e "$DST_ARG" ] && die "$DST_ARG already exists; this script does not overwrite"
if [ "$MODE" = add ]; then
  want=(${APK_SHA256:-}); i=0
  [ -z "${APK_SHA256:-}" ] || [ ${#want[@]} -eq ${#FILES[@]} ] || die "APK_SHA256 has ${#want[@]} hashes for ${#FILES[@]} files"
  for f in "${FILES[@]}"; do
    [ -f "$f" ] || die "$f is not a file"
    case "$(basename "$f")" in *.apk) ;; *) die "$f does not end in .apk" ;; esac
    [ "$(head -c 2 "$f")" = "PK" ] || die "$f is not a zip / APK"
    h=$(sha256sum "$f" | cut -d' ' -f1)
    if [ -n "${APK_SHA256:-}" ]; then
      case "$h" in "${want[$i]}"*) ;; *) die "sha256 of $f is $h, not ${want[$i]}" ;; esac
    fi
    echo "   OK  $(basename "$f")  sha256 $h"; i=$((i+1))
  done
else
  case "${FILES[0]}" in */*|'') die "give the file name only, not a path: ${FILES[0]}" ;; *.apk) ;; *) die "${FILES[0]} does not end in .apk" ;; esac
fi

echo "== 2/7  copy $(basename "$SRC") to $(basename "$DST_ARG")"
DST=$DST_ARG
cp "$SRC" "$DST" || die "cp failed (disk space?)"
ls -l "$DST" | awk '{print "   size", $5}'

echo "== 3/7  mount and switch off the ext4 block reserve for this mount"
if [ -z "$MNT" ]; then MNT=$(mktemp -d "${TMPDIR:-/tmp}/product_overlay.XXXXXX") || die "mktemp"; MADE_MNT=1; else $S mkdir -p "$MNT" || die "mkdir $MNT"; fi
$S mount -o loop "$DST" "$MNT" || die "mount failed (not root? no loop device?)"
MOUNTED=1
LOOP=$(findmnt -no SOURCE "$MNT" | xargs basename)
RC="/sys/fs/ext4/$LOOP/reserved_clusters"
if [ -e "$RC" ]; then
  echo "   loop     : $LOOP"
  echo "   reserve  : $($S cat "$RC")  (before)"
  echo 0 | $S tee "$RC" >/dev/null
  [ "$($S cat "$RC")" = 0 ] || die "reserved_clusters did not become 0"
  echo "   reserve  : 0  (after)"
else
  echo "   WARNING: $RC does not exist; if the copy stops with 'No space left on device', this is the reason"
fi
OV="$MNT/overlay"; [ -d "$OV" ] || OV="$MNT/product/overlay"
[ -d "$OV" ] || die "no overlay folder in the image (looked for overlay/ and product/overlay/)"

echo "== 4/7  $MODE"
[ "$MODE" = remove ] && { mkdir -p "$BACKUP_DIR" || die "cannot create $BACKUP_DIR"; }
$S env BACKUP_DIR="$BACKUP_DIR" FILE_SHA256="${FILE_SHA256:-}" python3 -I - "$MODE" "$OV" "${FILES[@]}" <<'PY' || die "the edit failed (see the message above)"
import hashlib, os, shutil, sys
mode, d, files = sys.argv[1], sys.argv[2], sys.argv[3:]
n0 = len(os.listdir(d))
def sha(p):
    return hashlib.sha256(open(p, 'rb').read()).hexdigest()
if mode == 'add':
    ref = 'SystemUI__auto_generated_rro_product.apk'
    if not os.path.exists(os.path.join(d, ref)):
        raise SystemExit('the reference overlay %s is not in the image' % ref)
    lab = os.getxattr(os.path.join(d, ref), 'security.selinux')
    print('   label of %s: %r' % (ref, lab))
    if lab.rstrip(b'\0') != b'u:object_r:system_file:s0':
        raise SystemExit('that label is not system_file; stopping')
    for f in files:
        name = os.path.basename(f)
        p = os.path.join(d, name)
        if os.path.lexists(p):
            raise SystemExit('%s is already in the image' % name)
        shutil.copyfile(f, p)
        os.chmod(p, 0o644); os.chown(p, 0, 0); os.setxattr(p, 'security.selinux', lab)
        st = os.stat(p)
        print('   added %-40s %6d bytes  mode %o  %d:%d' % (name, st.st_size, st.st_mode & 0o777, st.st_uid, st.st_gid))
    want = n0 + len(files)
else:
    name = files[0]
    p = os.path.join(d, name)
    if not os.path.isfile(p) or os.path.islink(p):
        raise SystemExit('%s is not a regular file in the image' % name)
    h = sha(p)
    print('   %s sha256 %s' % (name, h))
    exp = os.environ.get('FILE_SHA256', '')
    if exp and not h.startswith(exp):
        raise SystemExit('sha256 of the file in the image is not %s' % exp)
    b = os.path.join(os.environ['BACKUP_DIR'], 'removed_' + name)
    if os.path.exists(b):
        if sha(b) != h:
            raise SystemExit('%s exists and is a different file; stopping' % b)
        print('   backup already there: %s' % b)
    else:
        shutil.copyfile(p, b)
        os.chmod(b, 0o444)
        print('   backup: %s' % b)
    os.remove(p)
    print('   removed %s' % name)
    want = n0 - 1
n1 = len(os.listdir(d))
print('   entries in the overlay folder: %d -> %d' % (n0, n1))
if n1 != want:
    raise SystemExit('expected %d entries' % want)
os.sync()
PY
$S umount "$MNT" || die "umount failed"
MOUNTED=0

echo "== 5/7  e2fsck (read only; must be clean)"
$S "$E2FSCK" -fn "$DST" | tail -3
[ "${PIPESTATUS[0]}" = 0 ] || die "e2fsck reports a problem"

echo "== 6/7  read the image again and check the result"
$S mount -o loop,ro "$DST" "$MNT" || die "second mount failed"; MOUNTED=1
OV="$MNT/overlay"; [ -d "$OV" ] || OV="$MNT/product/overlay"
if [ "$MODE" = add ]; then
  for f in "${FILES[@]}"; do
    n=$(basename "$f")
    cmp -s "$OV/$n" "$f" && echo "   SAME CONTENT  $n" || die "the content of $n in the image differs from $f"
  done
else
  [ ! -e "$OV/${FILES[0]}" ] && echo "   GONE  ${FILES[0]}" || die "${FILES[0]} is still in the image"
fi
echo "   overlay folder now:"; ls "$OV" | sed 's/^/      /'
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
