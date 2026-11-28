#!/bin/bash
# Tests of update-binary on a mock "device" (plain files). Sandbox only. Run with SH=dash | "bash --posix" | /path/to/mksh
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
TOOLS=$HERE/../../installer/twrp
W=${RYUNE_WORK:-$HERE/work}   # scratch space: fixtures and fake devices (git-ignored)
ZIPSRC=$W/fx/port/release/v14_twrp/S10-OneUI5.1-v14-beyond1lte-TWRP-r5.zip
ZIPALT=$W/fxalt/port/release/v14_twrp/S10-OneUI5.1-v14-beyond1lte-TWRP-r5.zip   # fstab accepts ext4 AND f2fs for userdata
REL=$W/fx/port/release/v14
SH=${SH:-dash}
TOYBOX=${TOYBOX-}   # optional: path of a real toybox 0.8.4 (what TWRP ships); its dd/tail/head are used instead of GNU ones
SHN=$(echo "$SH" | tr -c "a-zA-Z0-9\n" "_")$TDX; TD=$W/tdev_$SHN; ZIP=$TD/pkg.zip; UB=$TD/update-binary; BASE=$W/fsbase
pass=0; fail=0
chk() { local name=$1; shift; if "$@"; then pass=$((pass+1)); printf '  [OK]    %s\n' "$name"; else fail=$((fail+1)); printf '  [FAIL]  %s\n' "$name"; fi; }
sha() { sha256sum < "$1" | cut -d' ' -f1; }
declare -A B FB TL M
declare -A DEV=([system]=sda25 [product]=sda27 [vendor]=sda26 [boot]=sda14 [dtb]=sda12 [dtbo]=sda13 [vbmeta]=sda23)
declare -A FSDEV=([userdata]=sda34 [cache]=sda31 [efs]=sda3 [keydata]=sda21 [keyrefuge]=sda20)
declare -A LEN
for n in "${!DEV[@]}"; do LEN[$n]=$(stat -c %s $REL/$n.img); done
phash() { head -c ${LEN[$1]} $TD/dev/block/${DEV[$1]} | sha256sum | cut -d' ' -f1; }
ihash() { sha $REL/$1.img; }
mkbase() { # a real ext4 partition image, made once
  mkdir -p $BASE; [ -f $BASE/ext4.img ] || mke2fs -q -t ext4 -F -b 4096 $BASE/ext4.img 8M
  for k in f2fs fat32 fat16 exfat ntfs blank junk short; do python3 -I $HERE/fsimg.py $k $BASE/$k.img; done
}
mkbase

fresh() { # new device: image partitions hold old random data (+1 MB behind), filesystem partitions are valid ext4
  rm -rf $TD; mkdir -p $TD/dev/block/by-name $TD/stubs $TD/tmp
  for n in "${!DEV[@]}"; do
    head -c $(( ${LEN[$n]} + 1048576 )) /dev/urandom > $TD/dev/block/${DEV[$n]}
    ln -s $TD/dev/block/${DEV[$n]} $TD/dev/block/by-name/$n
  done
  for n in "${!FSDEV[@]}"; do
    cp $BASE/ext4.img $TD/dev/block/${FSDEV[$n]}
    ln -s $TD/dev/block/${FSDEV[$n]} $TD/dev/block/by-name/$n
  done
  : > $TD/mounts; echo 80 > $TD/batt; echo beyond1lte > $TD/prop
  cp ${PKG:-$ZIPSRC} $ZIP; chmod +w $ZIP
  unzip -q -p $ZIP META-INF/com/google/android/update-binary > $UB
  [ -z "$MUTATE" ] || python3 -I "$MUTATE" $UB   # mutation tests only: re-introduce an old bug
  printf '#!/bin/sh\ncat %s/prop\n' $TD > $TD/stubs/getprop; chmod +x $TD/stubs/getprop
  # the same tools as in TWRP: the real toybox 0.8.4 (its dd chokes on bs=4M from a pipe; GNU dd does not show that)
  if [ -x "$TOYBOX" ]; then
    for t in dd tail head cat readlink expr sync stat; do printf '#!/bin/sh\nexec %s %s "$@"\n' "$TOYBOX" $t > $TD/stubs/$t; chmod +x $TD/stubs/$t; done
  fi
  snap_before
}
setfs() { cp $BASE/$2.img $TD/dev/block/${FSDEV[$1]}; snap_before; }   # setfs NAME KIND
snap_before() {
  for n in "${!DEV[@]}"; do B[$n]=$(sha $TD/dev/block/${DEV[$n]}); done
  for n in "${!FSDEV[@]}"; do FB[$n]=$(sha $TD/dev/block/${FSDEV[$n]}); done
}
unchanged() { for n in "${!DEV[@]}"; do [ "$(sha $TD/dev/block/${DEV[$n]})" = "${B[$n]}" ] || return 1; done; }
fs_same() { for n in "$@"; do [ "$(sha $TD/dev/block/${FSDEV[$n]})" = "${FB[$n]}" ] || return 1; done; }
fs_all_same() { fs_same "${!FSDEV[@]}"; }
all_unchanged() { unchanged && fs_all_same; }
run() { # $1.. = extra environment variables; output to $TD/out.txt, exit status in $RC
  env -u TMPDIR V14_TEST=1 T_DEVROOT=$TD/dev/block T_PROCMOUNTS=$TD/mounts T_TMPD=$TD/tmp T_BATT=$TD/batt "PATH=$TD/stubs:$PATH" OUTFD=1 "$@" $SH $UB 3 1 $ZIP > $TD/out.txt 2>$TD/err.txt
  RC=$?
}
run31() { # like run, but status fd = 31 (a real pipe/file, as in TWRP); screen output goes to $TD/fd31.txt
  env -u TMPDIR V14_TEST=1 T_DEVROOT=$TD/dev/block T_PROCMOUNTS=$TD/mounts T_TMPD=$TD/tmp T_BATT=$TD/batt "PATH=$TD/stubs:$PATH" "$@" $SH $UB 3 31 $ZIP > $TD/out.txt 2>$TD/err.txt 31>$TD/fd31.txt
  RC=$?
}
rc_is() { [ "$RC" = "$1" ]; }
has() { grep -q -- "$1" $TD/out.txt; }
hasnt() { ! grep -q -- "$1" $TD/out.txt; }
cnt_is() { [ "$(grep -c -- "$1" $TD/out.txt)" = "$2" ]; }
cnt_ge() { [ "$(grep -c -- "$1" $TD/out.txt)" -ge "$2" ]; }
allwritten() { for n in "${!DEV[@]}"; do [ "$(phash $n)" = "$(ihash $n)" ] || return 1; done; }
ext4_clean() { e2fsck -fn $TD/dev/block/${FSDEV[$1]} >/dev/null 2>&1; }   # a real e2fsck: proves a real ext4 is there
imgs_and_rest_ok() { allwritten && fs_same efs keydata keyrefuge; }
fmt_after_images() { # the first "formatted as ext4 and verified" comes after the last "written and verified"
  local lw lf; lw=$(grep -n 'written and verified' $TD/out.txt | tail -1 | cut -d: -f1); lf=$(grep -n 'formatted as ext4 and verified' $TD/out.txt | head -1 | cut -d: -f1)
  [ -n "$lw" ] && [ -n "$lf" ] && [ "$lf" -gt "$lw" ]
}
mount_line() { echo "$TD/dev/block/${FSDEV[$1]} $2 $3 rw 0 0" >> $TD/mounts; }   # mount_line NAME MOUNTPOINT FSTYPE
umount_ok() { cat > $TD/stubs/umount <<EOF
#!/bin/sh
mp=\$1; [ "\$1" != -f ] || mp=\$2
grep -v " \$mp " $TD/mounts > $TD/mounts.n; mv $TD/mounts.n $TD/mounts; echo "umount \$*" >> $TD/umount.log
EOF
chmod +x $TD/stubs/umount; }
mke2fs_log() { cat > $TD/stubs/mke2fs_log <<EOF
#!/bin/sh
echo "mke2fs \$*" >> $TD/mke2fs.log
exec $(command -v mke2fs) "\$@"
EOF
chmod +x $TD/stubs/mke2fs_log; }

echo "=== shell: $SH"
echo "T1 wrong device"
fresh; echo other > $TD/prop; run
chk "exit 1" rc_is 1; chk "message 'not a beyond1lte'" has 'not a beyond1lte'; chk "nothing changed" all_unchanged

echo "T2 dry run"
fresh; touch $TD/tmp/v14_dryrun; run
chk "exit 0" rc_is 0; chk "7 partitions reported as would be written" cnt_ge 'would be written (dry run' 7; chk "nothing changed" all_unchanged
chk "dry-run summary" has 'DRY RUN'

echo "T3 real write (all filesystems already ext4)"
fresh; mke2fs_log; run T_MKE2FS=$TD/stubs/mke2fs_log
chk "exit 0" rc_is 0; chk "says DONE" has 'DONE'; chk "all partitions = images" allwritten
chk "last lines contain set_progress 1.0" bash -c "tail -3 $TD/out.txt | grep -q 'set_progress 1.0'"
chk "log is filled" test -s $TD/tmp/v14_install.log
[ ! -x "$TOYBOX" ] || chk "real toybox dd was used (log has its debug line conv=4)" grep -q "^conv=4" $TD/tmp/v14_install.log
chk "userdata/cache/efs/keydata/keyrefuge are ext4 and were NOT touched" fs_all_same
chk "5 filesystem rows reported OK" cnt_is ', OK (the ROM expects' 5
chk "mke2fs was never called" test ! -e $TD/mke2fs.log
chk "no filesystem warnings, 'Safe to reboot'" bash -c "! grep -q WARNING $TD/out.txt && grep -q 'Safe to reboot' $TD/out.txt"

echo "T3b bytes behind the image length are untouched"
fresh; for n in "${!DEV[@]}"; do TL[$n]=$(tail -c 1048576 $TD/dev/block/${DEV[$n]} | sha256sum | cut -d' ' -f1); done; run
t() { for n in "${!DEV[@]}"; do [ "$(tail -c 1048576 $TD/dev/block/${DEV[$n]} | sha256sum | cut -d' ' -f1)" = "${TL[$n]}" ] || return 1; done; }
chk "the last 1 MB of every partition is intact (nothing written beyond the image length)" t

echo "T4 run again on a correct device: nothing is written"
for n in "${!DEV[@]}"; do M[$n]=$(stat -c %Y $TD/dev/block/${DEV[$n]}); done; sleep 1.1; run
t() { for n in "${!DEV[@]}"; do [ "$(stat -c %Y $TD/dev/block/${DEV[$n]})" = "${M[$n]}" ] || return 1; done; }
chk "exit 0" rc_is 0; chk "7x 'already identical'" cnt_is 'already identical, skipped' 7; chk "partition modification times unchanged" t

echo "T5 one byte of an image inside the zip is damaged"
fresh; python3 - $ZIP <<'EOF'
import sys,zipfile,struct
p=sys.argv[1]
zf=zipfile.ZipFile(p); i=zf.getinfo('vendor.img'); off=i.header_offset; zf.close()
f=open(p,'r+b'); f.seek(off+26); nl,el=struct.unpack('<HH',f.read(4)); pos=off+30+nl+el+1234
f.seek(pos); b=f.read(1); f.seek(pos); f.write(bytes([b[0]^1])); f.close()
EOF
run
chk "exit 1" rc_is 1; chk "names vendor.img as damaged" has 'vendor.img inside the zip is damaged'; chk "NO partition changed (including those hashed earlier)" all_unchanged

echo "T6 product partition smaller than its image"
fresh; truncate -s $(( ${LEN[product]} - 4096 )) $TD/dev/block/sda27; snap_before; run
chk "exit 1" rc_is 1; chk "message 'is smaller than the image'" has 'is smaller than the image'; chk "nothing changed" all_unchanged

echo "T7 by-name points to another partition"
fresh; rm $TD/dev/block/by-name/vendor; ln -s $TD/dev/block/sda99 $TD/dev/block/by-name/vendor; touch $TD/dev/block/sda99; run
chk "exit 1" rc_is 1; chk "message 'expected'" has 'expected'; chk "nothing changed" all_unchanged

echo "T8a target partitions are mounted, umount works"
fresh
echo "$TD/dev/block/sda25 /system_root ext4 ro,relatime 0 0" > $TD/mounts; echo "$TD/dev/block/sda27 /product ext4 ro 0 0" >> $TD/mounts; echo "/dev/other /data f2fs rw 0 0" >> $TD/mounts
umount_ok; run
chk "exit 0" rc_is 0; chk "umount of /system_root and /product, not /data" test "$(sort $TD/umount.log | tr '\n' ' ')" = "umount /product umount /system_root "; chk "all partitions = images" allwritten

echo "T8b target partition mounted, umount fails"
fresh; echo "$TD/dev/block/sda25 /system_root ext4 ro 0 0" > $TD/mounts
printf '#!/bin/sh\nexit 1\n' > $TD/stubs/umount; chmod +x $TD/stubs/umount; run
chk "exit 1" rc_is 1; chk "message 'is still mounted'" has 'is still mounted'; chk "nothing changed" all_unchanged

echo "T9 the write never reaches the partition (fake dd discards data): the read-back must catch it"
fresh; cat > $TD/stubs/dd <<EOF
#!/bin/sh
case "\$*" in *v14_selftest*) exec /usr/bin/dd "\$@";; esac
case "\$*" in *of=*) exit 0;; esac
exec /usr/bin/dd "\$@"
EOF
chmod +x $TD/stubs/dd; run
chk "exit 1" rc_is 1; chk "message 'read-back does NOT match'" has 'read-back does NOT match'; chk "warning not to reboot" has 'Do not reboot'

echo "T10 low battery / unreadable battery"
fresh; echo 10 > $TD/batt; run
chk "battery 10%: exit 1, nothing changed" bash -c "[ $RC = 1 ]"; chk "message mentions 10%" has 'battery is at 10%'; chk "nothing changed" all_unchanged
fresh; rm $TD/batt; touch $TD/tmp/v14_dryrun; run
chk "unreadable battery: continues (dry run), exit 0" bash -c "[ $RC = 0 ]"; chk "message 'battery: cannot be read'" has 'battery: cannot be read'

echo "T11 tail prints a banner to stdout (odd tool in TWRP): must stop before writing"
fresh; cat > $TD/stubs/tail <<EOF
#!/bin/sh
echo "banner"
exec /usr/bin/tail "\$@"
EOF
chmod +x $TD/stubs/tail; run
chk "exit 1 at the tool step" rc_is 1; chk "mentions tail" has 'tail'; chk "nothing changed" all_unchanged

echo "T12 some partitions already identical"
fresh; for n in boot dtb dtbo vbmeta; do head -c ${LEN[$n]} $REL/$n.img | dd of=$TD/dev/block/${DEV[$n]} conv=notrunc status=none; done; run
chk "exit 0" rc_is 0; chk "4 skipped, 3 written" bash -c "[ \$(grep -c 'already identical, skipped' $TD/out.txt) = 4 ] && [ \$(grep -c 'written and verified' $TD/out.txt) = 3 ]"; chk "all partitions = images" allwritten

echo "T13 zip content removed: an entry is gone (zip rewritten, positions shift)"
fresh; zip -q -d $ZIP product.img; run
chk "exit 1, 'inside the zip is damaged', nothing changed" bash -c "[ $RC = 1 ]"; chk "message" has 'inside the zip is damaged'; chk "nothing changed" all_unchanged

echo "T13b byte position of one row is off by one (tail and dd columns consistent): hash mismatch, nothing written"
fresh; python3 - $UB <<'EOF'
import sys,re
p=sys.argv[1]; s=open(p).read()
m=re.search(r"^TABLE='([^']*)'", s, re.M); rows=m.group(1).split('\n'); f=rows[2].split('|'); f[5]=str(int(f[5])+1); f[6]=str(int(f[6])+1); rows[2]='|'.join(f)
s=s.replace(m.group(0), "TABLE='"+'\n'.join(rows)+"'"); open(p,'w').write(s)
EOF
run
chk "exit 1" rc_is 1; chk "'inside the zip is damaged'" has 'inside the zip is damaged'; chk "nothing changed" all_unchanged

echo "T13c tail and dd position columns disagree: rejected as a corrupt row before reading anything"
fresh; python3 - $UB <<'EOF'
import sys,re
p=sys.argv[1]; s=open(p).read()
m=re.search(r"^TABLE='([^']*)'", s, re.M); rows=m.group(1).split('\n'); f=rows[0].split('|'); f[6]=str(int(f[6])+7); rows[0]='|'.join(f)
s=s.replace(m.group(0), "TABLE='"+'\n'.join(rows)+"'"); open(p,'w').write(s)
EOF
run
chk "exit 1" rc_is 1; chk "'corrupt table row'" has 'corrupt table row'; chk "nothing changed" all_unchanged

echo "T15 force mode: already identical partitions are written again"
fresh; run; for n in "${!DEV[@]}"; do M[$n]=$(stat -c %Y $TD/dev/block/${DEV[$n]}); done; touch $TD/tmp/v14_force; sleep 1.1; run
t() { for n in "${!DEV[@]}"; do [ "$(stat -c %Y $TD/dev/block/${DEV[$n]})" != "${M[$n]}" ] || return 1; done; }
chk "exit 0" rc_is 0; chk "FORCE MODE announced" has 'FORCE MODE'
chk "7x 'written and verified', 0x 'already identical'" bash -c "[ \$(grep -c 'written and verified' $TD/out.txt) = 7 ] && [ \$(grep -c 'already identical, skipped' $TD/out.txt) = 0 ]"
chk "modification time of all seven partitions changed (really written)" t; chk "all partitions = images" allwritten
chk "force mode does not touch good filesystems" fs_all_same

echo "T16 force + dry run: dry run wins, nothing is written"
fresh; touch $TD/tmp/v14_force $TD/tmp/v14_dryrun; run
chk "exit 0, nothing changed" bash -c "[ $RC = 0 ]"; chk "nothing changed" all_unchanged; chk "7x 'would be written (dry run'" cnt_is 'would be written (dry run' 7; chk "DRY RUN summary" has 'DRY RUN'

echo "T17 force mode does not skip the read-back verification"
fresh; touch $TD/tmp/v14_force; cat > $TD/stubs/dd <<EOF2
#!/bin/sh
case "\$*" in *v14_selftest*) exec /usr/bin/dd "\$@";; esac
case "\$*" in *of=*) exit 0;; esac
exec /usr/bin/dd "\$@"
EOF2
chmod +x $TD/stubs/dd; run
chk "exit 1 and 'read-back does NOT match'" bash -c "[ $RC = 1 ]"; chk "message" has 'read-back does NOT match'

echo "T18 status fd = 31 (two digits, as in TWRP): screen text must arrive, writing works"
fresh; run31 OUTFD=31
chk "exit 0" rc_is 0
chk "ui_print reaches fd 31 (>=15 lines) and contains DONE" bash -c "[ \$(grep -c '^ui_print' $TD/fd31.txt) -ge 15 ] && grep -q 'DONE' $TD/fd31.txt"
chk "set_progress 1.0 reaches fd 31" grep -q '^set_progress 1.0' $TD/fd31.txt
chk "no shell errors in the log ('illegal file descriptor' / 'temporary file')" bash -c "! grep -qi 'illegal file descriptor\|temporary file' $TD/tmp/v14_install.log $TD/err.txt"
chk "all partitions = images" allwritten

echo "T18b status fd = 31 is a REAL PIPE with a reader (as in TWRP)"
fresh; ( env -u TMPDIR V14_TEST=1 T_DEVROOT=$TD/dev/block T_PROCMOUNTS=$TD/mounts T_TMPD=$TD/tmp T_BATT=$TD/batt "PATH=$TD/stubs:$PATH" $SH $UB 3 31 $ZIP 31>&1 1>$TD/out.txt 2>$TD/err.txt ) | cat > $TD/fd31p.txt; RC=${PIPESTATUS[0]}
chk "exit 0, all partitions = images" bash -c "[ $RC = 0 ]"; chk "images" allwritten
chk "the pipe reader received ui_print and DONE" bash -c "[ \$(grep -c '^ui_print' $TD/fd31p.txt) -ge 15 ] && grep -q 'DONE' $TD/fd31p.txt"

echo "T19 default TMPDIR not writable (TMPDIR=/nonexistent): the tables are still processed"
fresh; run TMPDIR=/nonexistent
chk "exit 0, 7 partitions written, all = images" bash -c "[ $RC = 0 ] && [ \$(grep -c 'written and verified' $TD/out.txt) = 7 ]"; chk "images" allwritten

echo "T20 TWRP screen cannot be opened (fd does not exist): the script still runs, the log is complete"
fresh; env -u TMPDIR V14_TEST=1 T_DEVROOT=$TD/dev/block T_PROCMOUNTS=$TD/mounts T_TMPD=$TD/tmp T_BATT=$TD/batt "PATH=$TD/stubs:$PATH" $SH $UB 3 77 $ZIP > $TD/out.txt 2>$TD/err.txt 77>&-; RC=$?
chk "exit 0 and all partitions = images" bash -c "[ $RC = 0 ]"; chk "images" allwritten
chk "log has DONE and the 'cannot be opened' note" bash -c "grep -q 'DONE' $TD/tmp/v14_install.log && grep -q 'cannot be opened' $TD/tmp/v14_install.log"

echo "T21 guards: the script must not report success if rows were not processed"
fresh; cp $UB $UB.orig
sed -i 's/^NROWS=7$/NROWS=8/' $UB; run
chk "NROWS=8: exit 1, 'processed only', nothing changed" bash -c "[ $RC = 1 ]"; chk "message" has 'processed only'; chk "nothing changed" all_unchanged
cp $UB.orig $UB; sed -i 's/^NFSROWS=5$/NFSROWS=6/' $UB; run
chk "NFSROWS=6: exit 1, 'processed only', nothing changed" bash -c "[ $RC = 1 ]"; chk "message" has 'processed only'; chk "nothing changed" all_unchanged
cp $UB.orig $UB; python3 - $UB <<'EOF'
import sys,re
p=sys.argv[1]; s=open(p).read()
s=re.sub(r"^TABLE='[^']*'", "TABLE=''", s, count=1, flags=re.M); open(p,'w').write(s)
EOF
run
chk "empty table: exit 1 and no DONE" bash -c "[ $RC = 1 ] && ! grep -q DONE $TD/out.txt"; chk "nothing changed" all_unchanged
cp $UB.orig $UB; python3 - $UB <<'EOF'
import sys,re
p=sys.argv[1]; s=open(p).read()
s=re.sub(r"^FSTABLE='[^']*'", "FSTABLE=''", s, count=1, flags=re.M); open(p,'w').write(s)
EOF
run
chk "empty filesystem table: exit 1 and no DONE" bash -c "[ $RC = 1 ] && ! grep -q DONE $TD/out.txt"; chk "nothing changed" all_unchanged
cp $UB.orig $UB; python3 - $UB <<'EOF'
import sys,re
p=sys.argv[1]; s=open(p).read()
m=re.search(r"^TABLE='([^']*)'", s, re.M); rows=m.group(1).split('\n'); rows[0]='|'.join(rows[0].split('|')[:5])
s=s.replace(m.group(0), "TABLE='"+'\n'.join(rows)+"'"); open(p,'w').write(s)
EOF
run
chk "malformed image row: exit 1, 'corrupt table row', nothing changed" bash -c "[ $RC = 1 ]"; chk "message" has 'corrupt table row'; chk "nothing changed" all_unchanged
cp $UB.orig $UB; python3 - $UB <<'EOF'
import sys,re
p=sys.argv[1]; s=open(p).read()
s=s.replace('|fix|sda34', '|fix|sdaXX', 1); open(p,'w').write(s)
EOF
run
chk "malformed filesystem row: exit 1, 'corrupt filesystem table row', nothing changed" bash -c "[ $RC = 1 ]"; chk "message" has 'corrupt filesystem table row'; chk "nothing changed" all_unchanged
cp $UB.orig $UB; python3 - $UB <<'EOF'
import sys,re
p=sys.argv[1]; s=open(p).read()
s=s.replace('userdata|/data|ext4|fix', 'userdata|/data|f2fs|fix', 1); open(p,'w').write(s)
EOF
run
chk "a fix row that does not accept ext4 is refused (exit 1, nothing changed)" bash -c "[ $RC = 1 ]"; chk "message" has 'may only be repaired to ext4'; chk "nothing changed" all_unchanged
cp $UB.orig $UB

echo "T14 audit of the script text"
audit_py() { python3 - $UB "$1" <<'EOF'
import sys,re
s=open(sys.argv[1]).read(); what=sys.argv[2]
nt=re.sub(r"(?s)\b(FSTABLE|TABLE)='[^']*'", r"\1=''", s)
code='\n'.join(l for l in s.split('\n') if not l.lstrip().startswith('#'))
if what=='forbidden':  sys.exit(1 if re.search(r'(?i)\b(odm|omr|optics|prism|keystorage)\b|sda(?:6|28|29|30|32)\b', nt) else 0)
if what=='arith':      sys.exit(1 if re.search(r'\$\(\(|let |\(\(', s) else 0)
if what=='heredoc':    sys.exit(1 if '<<' in code else 0)
if what=='fd2':        sys.exit(1 if re.search(r'[<>]&\s*(\$|[0-9]{2})', code) else 0)
if what=='ofcount':    sys.exit(0 if len(re.findall(r'\bof=', code))==2 else 1)
if what=='tools':      sys.exit(1 if re.search(r'\b(mkfs|mkfs\.\w+|blkdiscard|wipefs|make_f2fs|sload_f2fs|sgdisk|parted|fdisk|unzip|ziptool)\b', code) else 0)
if what=='mke2fs':     sys.exit(0 if code.count('"$MKE2FS"')==2 and "MKE2FS_OPTS='-t ext4 -F'" in code else 1)
if what=='fixrows':
    m=re.search(r"^FSTABLE='([^']*)'", s, re.M)
    rows=[r.split('|') for r in m.group(1).split('\n')]
    ok=all((r[3]!='fix') or (r[0] in ('userdata','cache')) for r in rows) and not any(r[0]=='keystorage' or r[4]=='sda6' for r in rows)
    sys.exit(0 if ok else 1)
EOF
}
chk "no odm/omr/optics/prism/keystorage/sda6,28,29,30,32 outside the tables" audit_py forbidden
chk "no shell arithmetic" audit_py arith
chk "shebang #!/system/bin/sh" bash -c "head -1 $UB | grep -qx '#!/system/bin/sh'"
chk "no here-document (<<) on code lines" audit_py heredoc
chk "no >&NN / >&\$VAR redirection (mksh rejects two-digit fds)" audit_py fd2
chk "exactly two dd of= (self-test to /tmp, partition write)" audit_py ofcount
chk "no mkfs/wipefs/blkdiscard/make_f2fs/fdisk/unzip/ziptool" audit_py tools
chk "mke2fs only through \"\$MKE2FS\" with fixed options" audit_py mke2fs
chk "fix rows only for userdata and cache" audit_py fixrows

echo
echo "=== filesystem scenarios"
echo "F0 classification of what is found on userdata (dry run, so nothing is changed)"
for k in f2fs fat32 fat16 exfat blank junk ntfs; do
  case $k in fat32|fat16) want=fat;; ntfs|junk) want=unknown;; *) want=$k;; esac
  fresh; setfs userdata $k; touch $TD/tmp/v14_dryrun; run
  chk "userdata=$k is recognised as '$want' and would be formatted; exit 0; nothing changed" bash -c "[ $RC = 0 ] && grep -q 'userdata (/data): found $want but the ROM expects ext4 -> will be formatted' $TD/out.txt && grep -q 'would be formatted as ext4 :  *userdata' $TD/out.txt"
  chk "  ...and nothing changed" all_unchanged
done

echo "F1 userdata is f2fs (what the cleaner makes): formatted as ext4 as the LAST step"
fresh; setfs userdata f2fs; mke2fs_log; run T_MKE2FS=$TD/stubs/mke2fs_log
chk "exit 0, DONE" bash -c "[ $RC = 0 ]"; chk "DONE" has 'DONE'
chk "all 7 images written" allwritten
chk "userdata is now a real ext4 (e2fsck -fn clean)" ext4_clean userdata
chk "formatting happened after the last image was written and verified" fmt_after_images
chk "cache/efs/keydata/keyrefuge untouched" fs_same cache efs keydata keyrefuge
chk "mke2fs called once, as '-t ext4 -F <userdata device>'" bash -c "[ \$(wc -l < $TD/mke2fs.log) = 1 ] && grep -qx 'mke2fs -t ext4 -F $TD/dev/block/sda34' $TD/mke2fs.log"
chk "summary lists userdata under 'formatted as ext4'" has 'formatted as ext4          : userdata'
chk "'Safe to reboot'" has 'Safe to reboot'
echo "F1b run the same package again: nothing is formatted any more"
snap_before; rm -f $TD/mke2fs.log; run T_MKE2FS=$TD/stubs/mke2fs_log
chk "exit 0, userdata reported ext4 OK, mke2fs not called, nothing changed" bash -c "[ $RC = 0 ] && grep -q 'userdata (/data): ext4, OK' $TD/out.txt && [ ! -e $TD/mke2fs.log ]"; chk "filesystems unchanged" fs_all_same

echo "F2 other wrong filesystems on userdata and cache"
for k in fat32 exfat blank junk ntfs fat16; do
  fresh; setfs userdata $k; setfs cache f2fs; run
  chk "userdata=$k + cache=f2fs: both formatted, exit 0" bash -c "[ $RC = 0 ] && grep -q 'userdata: formatted as ext4 and verified' $TD/out.txt && grep -q 'cache: formatted as ext4 and verified' $TD/out.txt"
  chk "  ...both are now real ext4 (e2fsck -fn clean)" bash -c "e2fsck -fn $TD/dev/block/sda34 >/dev/null 2>&1 && e2fsck -fn $TD/dev/block/sda31 >/dev/null 2>&1"
  chk "  ...all images written, efs/keydata/keyrefuge unchanged" imgs_and_rest_ok
done

echo "F3 only cache is wrong: only cache is formatted"
fresh; setfs cache f2fs; mke2fs_log; run T_MKE2FS=$TD/stubs/mke2fs_log
chk "exit 0, cache formatted, userdata not" bash -c "[ $RC = 0 ] && grep -q 'cache: formatted as ext4 and verified' $TD/out.txt && ! grep -q 'userdata: formatted' $TD/out.txt"
chk "cache ext4 clean, userdata untouched" bash -c "e2fsck -fn $TD/dev/block/sda31 >/dev/null 2>&1"; chk "userdata untouched" fs_same userdata
chk "mke2fs called once, on cache" bash -c "[ \$(wc -l < $TD/mke2fs.log) = 1 ] && grep -qx 'mke2fs -t ext4 -F $TD/dev/block/sda31' $TD/mke2fs.log"

echo "F4 dry run with a wrong userdata: reports, formats nothing"
fresh; setfs userdata f2fs; touch $TD/tmp/v14_dryrun; mke2fs_log; run T_MKE2FS=$TD/stubs/mke2fs_log
chk "exit 0, nothing changed, 'would be formatted'" bash -c "[ $RC = 0 ] && grep -q 'would be formatted as ext4 :  *userdata' $TD/out.txt"; chk "nothing changed" all_unchanged; chk "mke2fs never called" test ! -e $TD/mke2fs.log

echo "F5 keep-data flag: images are written, userdata is NOT formatted, loud ACTION REQUIRED"
fresh; setfs userdata f2fs; touch $TD/tmp/v14_keep_data; mke2fs_log; run T_MKE2FS=$TD/stubs/mke2fs_log
chk "exit 0" rc_is 0; chk "images written" allwritten; chk "userdata untouched" fs_same userdata; chk "mke2fs never called" test ! -e $TD/mke2fs.log
chk "ACTION REQUIRED printed and no 'Safe to reboot'" bash -c "grep -q 'ACTION REQUIRED' $TD/out.txt && ! grep -q 'Safe to reboot' $TD/out.txt"
chk "KEEP-DATA MODE announced in step 3" has 'KEEP-DATA MODE'

echo "F6 userdata is mounted on /data and /sdcard (like TWRP): unmounted, then formatted"
fresh; setfs userdata f2fs; mount_line userdata /data f2fs; mount_line userdata /sdcard f2fs; umount_ok; run
chk "exit 0, userdata formatted" bash -c "[ $RC = 0 ] && grep -q 'userdata: formatted as ext4 and verified' $TD/out.txt"
chk "umount called for /data and /sdcard" bash -c "grep -q 'umount /data' $TD/umount.log && grep -q 'umount /sdcard' $TD/umount.log"
chk "userdata is real ext4 and images written" bash -c "e2fsck -fn $TD/dev/block/sda34 >/dev/null 2>&1"; chk "images" allwritten
echo "F6b plain umount refuses, umount -f works (second pass)"
fresh; setfs userdata f2fs; mount_line userdata /data f2fs
cat > $TD/stubs/umount <<EOF
#!/bin/sh
[ "\$1" = -f ] || exit 1
grep -v " \$2 " $TD/mounts > $TD/mounts.n; mv $TD/mounts.n $TD/mounts; echo "umount \$*" >> $TD/umount.log
EOF
chmod +x $TD/stubs/umount; run
chk "exit 0, formatted after 'umount -f'" bash -c "[ $RC = 0 ] && grep -q 'userdata: formatted as ext4 and verified' $TD/out.txt && grep -q 'umount -f /data' $TD/umount.log"
echo "F7 userdata cannot be unmounted: it is NOT formatted, but the images are fine and the message says what to do"
fresh; setfs userdata f2fs; mount_line userdata /data f2fs; printf '#!/bin/sh\nexit 1\n' > $TD/stubs/umount; chmod +x $TD/stubs/umount; run
chk "exit 1" rc_is 1; chk "message 'cannot be unmounted' + 'Format Data'" bash -c "grep -q 'cannot be unmounted' $TD/out.txt && grep -q 'Format Data' $TD/out.txt"
chk "all 7 images written and verified" allwritten; chk "userdata NOT touched" fs_same userdata
chk "no 'Do not reboot' warning (the images are complete)" hasnt 'Do not reboot'

echo "F8 mke2fs is missing in this TWRP: stops BEFORE writing anything"
fresh; setfs userdata f2fs; run T_MKE2FS=mke2fs_does_not_exist
chk "exit 1" rc_is 1; chk "message 'is missing'" has 'is missing'; chk "nothing changed (not even the images)" all_unchanged
echo "F8b mke2fs missing but dry run / keep-data: no problem"
fresh; setfs userdata f2fs; touch $TD/tmp/v14_dryrun; run T_MKE2FS=mke2fs_does_not_exist; chk "dry run: exit 0" rc_is 0
fresh; setfs userdata f2fs; touch $TD/tmp/v14_keep_data; run T_MKE2FS=mke2fs_does_not_exist; chk "keep-data: exit 0, images written" bash -c "[ $RC = 0 ]"; chk "images" allwritten

echo "F9 mke2fs fails: the images stay written, exit 1, clear message, userdata untouched"
fresh; setfs userdata f2fs; printf '#!/bin/sh\necho boom >&2\nexit 1\n' > $TD/stubs/mke2fs_bad; chmod +x $TD/stubs/mke2fs_bad; run T_MKE2FS=$TD/stubs/mke2fs_bad
chk "exit 1, 'formatting failed'" bash -c "[ $RC = 1 ] && grep -q 'formatting failed' $TD/out.txt"; chk "images written" allwritten; chk "userdata untouched" fs_same userdata
echo "F9b mke2fs claims success but nothing is formatted: the post-check catches it"
fresh; setfs userdata f2fs; printf '#!/bin/sh\nexit 0\n' > $TD/stubs/mke2fs_noop; chmod +x $TD/stubs/mke2fs_noop; run T_MKE2FS=$TD/stubs/mke2fs_noop
chk "exit 1, 'after formatting the partition reads as'" bash -c "[ $RC = 1 ] && grep -q \"after formatting the partition reads as 'f2fs'\" $TD/out.txt"

echo "F10 a partition only reported (efs, keydata) has the wrong filesystem: warning, never written"
fresh; setfs efs f2fs; setfs keydata fat32; mke2fs_log; run T_MKE2FS=$TD/stubs/mke2fs_log
chk "exit 0, DONE" bash -c "[ $RC = 0 ] && grep -q 'DONE' $TD/out.txt"
chk "two WARNING lines and a summary line" bash -c "[ \$(grep -c 'WARNING: ' $TD/out.txt) = 2 ] && grep -q 'warnings (never written)   : efs keydata' $TD/out.txt"
chk "efs and keydata untouched, mke2fs never called" bash -c "[ ! -e $TD/mke2fs.log ]"; chk "untouched" fs_all_same; chk "images written" allwritten

echo "F11 userdata cannot be read (by-name target missing): stops before writing"
fresh; rm $TD/dev/block/sda34; run
chk "exit 1, 'cannot be read' (or the by-name check fires first)" bash -c "[ $RC = 1 ] && grep -q 'cannot be read\|expected' $TD/out.txt"; chk "images unchanged and no other partition touched" unchanged
echo "F11b by-name userdata points to the wrong partition"
fresh; rm $TD/dev/block/by-name/userdata; ln -s $TD/dev/block/sda3 $TD/dev/block/by-name/userdata; run
chk "exit 1, 'expected'" bash -c "[ $RC = 1 ] && grep -q 'expected' $TD/out.txt"; chk "nothing changed" all_unchanged
echo "F11c userdata is shorter than 4096 bytes: unknown filesystem, so it must NOT be formatted"
fresh; setfs userdata short; run
chk "exit 1, nothing changed" bash -c "[ $RC = 1 ] && grep -q 'cannot be read' $TD/out.txt"; chk "nothing changed" all_unchanged
echo "F11d efs (report-only) shorter than 4096 bytes: skipped with a note, install continues"
fresh; setfs efs short; run
chk "exit 0, efs skipped, images written" bash -c "[ $RC = 0 ] && grep -q 'efs (/mnt/vendor/efs): cannot be read, skipped' $TD/out.txt"; chk "images" allwritten; chk "efs untouched" fs_same efs
echo "F11e a report-only partition missing from by-name: skipped"
fresh; rm $TD/dev/block/by-name/keyrefuge; run
chk "exit 0, 'not found or not readable, skipped'" bash -c "[ $RC = 0 ] && grep -q 'keyrefuge (/keyrefuge): partition not found or not readable, skipped' $TD/out.txt"

echo "F12 fd 31 (like TWRP) with a formatting run: the screen text arrives"
fresh; setfs userdata f2fs; run31 OUTFD=31
chk "exit 0" rc_is 0; chk "userdata formatted" ext4_clean userdata
chk "'formatted as ext4 and verified' reached fd 31" grep -q 'formatted as ext4 and verified' $TD/fd31.txt
chk "no shell errors in the log" bash -c "! grep -qi 'illegal file descriptor\|temporary file\|not found' $TD/tmp/v14_install.log $TD/err.txt"

echo "F13 force mode with good filesystems: they are still left alone"
fresh; touch $TD/tmp/v14_force; run; chk "exit 0" rc_is 0; chk "filesystems untouched" fs_all_same; chk "images written" allwritten

echo "F14 fstab accepts ext4 AND f2fs for userdata (alternative package): an f2fs userdata is fine and left alone"
if [ -f "$ZIPALT" ]; then
  PKG=$ZIPALT; fresh; setfs userdata f2fs; mke2fs_log; run T_MKE2FS=$TD/stubs/mke2fs_log; PKG=
  chk "exit 0, 'f2fs, OK (the ROM expects f2fs,ext4)'" bash -c "[ $RC = 0 ] && grep -q 'userdata (/data): f2fs, OK (the ROM expects f2fs,ext4)' $TD/out.txt"
  chk "userdata untouched, mke2fs never called" bash -c "[ ! -e $TD/mke2fs.log ]"; chk "untouched" fs_same userdata
  PKG=$ZIPALT; fresh; setfs userdata fat32; run; PKG=
  chk "same package, userdata=FAT: formatted" bash -c "[ $RC = 0 ] && grep -q 'userdata: formatted as ext4 and verified' $TD/out.txt"
else
  echo "  (alternative package missing, skipped)"
fi

echo; echo "=== $SH: passed $pass, failed $fail"
[ $fail = 0 ]
