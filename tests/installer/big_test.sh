#!/bin/bash
# Big test (v5): two images > 4 GiB (zip64, byte positions > 2^32), run with the real mksh + real toybox, status fd 31.
# userdata starts as f2fs, so the format path runs AFTER the big writes. Sandbox only.
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
TOOLS=$HERE/../../installer/twrp
W=${RYUNE_WORK:-$HERE/work}
MK=${MKSH:?set MKSH=/path/to/a real mksh binary}; TOYBOX=${TOYBOX:?set TOYBOX=/path/to/toybox 0.8.4}
mkdir -p $W
F=$W/fx2; REL=$F/port/release/v14; TD=$W/bigdev
set -u
rm -rf $F $TD; mkdir -p $REL
# small fixture first: real ext4 vendor.img with etc/fstab.exynos9820 inside
[ -d $W/fx/port/release/v14 ] || { echo "run run_all.sh once first (it builds the small fixture in $W/fx)"; exit 1; }
cp $W/fx/port/release/v14/{boot,dtb,dtbo,vbmeta,product}.img $REL/
cp $W/fx/port/release/v14/vendor.img $REL/vendor.img
cp $W/fx/port/release/v14/system.img $REL/system.img
truncate -s 4500000000 $REL/vendor.img      # keeps the real ext4 at the start (fstab readable), sparse hole behind it
truncate -s 4700000000 $REL/system.img
python3 -I - $REL <<'PY'
import os, sys
rel = sys.argv[1]
for name, size in (('vendor.img', 4500000000), ('system.img', 4700000000)):
    with open('%s/%s' % (rel, name), 'r+b') as f:
        for off in (100 << 20, 2200 << 20, 3300 << 20, 4400 << 20, size - (5 << 20)):
            f.seek(off); f.write(os.urandom(1 << 20))
PY
( cd $REL && sha256sum boot.img dtb.img dtbo.img product.img system.img vbmeta.img vendor.img > SHA256SUMS && printf 'big\n' > CATATAN.txt )
echo "== build the big zip"
t0=$(date +%s)
PORT=$F/port bash $TOOLS/make_twrp_zip.sh > $W/big_build.log 2>&1; echo "   build rc=$?  ($(( $(date +%s) - t0 )) s)"
grep -iE 'fs rows|userdata|cache|refus|FAIL|!!|sha256 of zip|size' $W/big_build.log | head -n 14
ZIP=$F/port/release/v14_twrp/S10-OneUI5.1-v14-beyond1lte-TWRP-r5.zip
ls -l $ZIP | awk '{print "   zip size:", $5}'

mkdir -p $TD/dev/block/by-name $TD/stubs $TD/tmp
declare -A DEV=([system]=sda25 [product]=sda27 [vendor]=sda26 [boot]=sda14 [dtb]=sda12 [dtbo]=sda13 [vbmeta]=sda23)
declare -A FSDEV=([userdata]=sda34 [cache]=sda31 [efs]=sda3 [keydata]=sda21 [keyrefuge]=sda20)
for n in "${!DEV[@]}"; do
  sz=$(stat -c %s $REL/$n.img); truncate -s $((sz + 1048576)) $TD/dev/block/${DEV[$n]}
  ln -s $TD/dev/block/${DEV[$n]} $TD/dev/block/by-name/$n
done
mke2fs -q -t ext4 -F -b 4096 $TD/ext4.img 8M; python3 -I $HERE/fsimg.py f2fs $TD/f2fs.img
for n in "${!FSDEV[@]}"; do
  if [ $n = userdata ]; then cp $TD/f2fs.img $TD/dev/block/${FSDEV[$n]}; else cp $TD/ext4.img $TD/dev/block/${FSDEV[$n]}; fi
  ln -s $TD/dev/block/${FSDEV[$n]} $TD/dev/block/by-name/$n
done
for t in dd tail head cat readlink expr sync stat; do printf '#!/bin/sh\nexec %s %s "$@"\n' "$TOYBOX" $t > $TD/stubs/$t; chmod +x $TD/stubs/$t; done
printf '#!/bin/sh\necho "mke2fs $*" >> %s/mke2fs.log\nexec %s "$@"\n' $TD "$(command -v mke2fs)" > $TD/stubs/mke2fs_log; chmod +x $TD/stubs/mke2fs_log
: > $TD/mounts; echo 80 > $TD/batt
printf '#!/bin/sh\necho beyond1lte\n' > $TD/stubs/getprop; chmod +x $TD/stubs/getprop
UB=$TD/update-binary; unzip -q -p $ZIP META-INF/com/google/android/update-binary > $UB
fsh() { sha256sum < $1 | cut -d' ' -f1; }
runit() {
  env -u TMPDIR V14_TEST=1 T_DEVROOT=$TD/dev/block T_PROCMOUNTS=$TD/mounts T_TMPD=$TD/tmp T_BATT=$TD/batt T_MKE2FS=$TD/stubs/mke2fs_log "PATH=$TD/stubs:$PATH" "$@" $MK $UB 3 31 $ZIP 31>$TD/ui.txt 2>$TD/err.txt
  echo "   rc=$?"
}
U0=$(fsh $TD/dev/block/sda34); C0=$(fsh $TD/dev/block/sda31); E0=$(fsh $TD/dev/block/sda3)
echo "== dry run (mksh, fd 31)"; touch $TD/tmp/v14_dryrun; t0=$(date +%s); runit; echo "   ($(( $(date +%s) - t0 )) s)"
grep -E 'would be|DRY RUN|STOP|identical|DONE|f2fs' $TD/ui.txt | sed 's/^ui_print //' | grep -v '^$' | head -n 14
[ "$(fsh $TD/dev/block/sda34)" = "$U0" ] && echo "   dry run: userdata untouched" || echo "   dry run: USERDATA CHANGED (BAD)"
echo "== real write (mksh, fd 31)"; rm -f $TD/tmp/v14_dryrun; t0=$(date +%s); runit; echo "   ($(( $(date +%s) - t0 )) s)"
grep -E 'verified|DONE|STOP|formatted|f2fs|Safe to reboot|WARNING' $TD/ui.txt | sed 's/^ui_print //' | grep -v '^$' | head -n 20
echo "== compare partitions with the images"
ok=1; for n in "${!DEV[@]}"; do
  sz=$(stat -c %s $REL/$n.img)
  if cmp -n $sz $REL/$n.img $TD/dev/block/${DEV[$n]} >/dev/null; then echo "   $n: identical"; else echo "   $n: DIFFERENT"; ok=0; fi
done
echo "== filesystem partitions"
[ "$(fsh $TD/dev/block/sda34)" != "$U0" ] && e2fsck -fn $TD/dev/block/sda34 >/dev/null 2>&1 && echo "   userdata: was f2fs, is now a clean ext4" || { echo "   userdata: NOT reformatted (BAD)"; ok=0; }
[ "$(fsh $TD/dev/block/sda31)" = "$C0" ] && [ "$(fsh $TD/dev/block/sda3)" = "$E0" ] && echo "   cache/efs: untouched" || { echo "   cache/efs changed (BAD)"; ok=0; }
echo "   mke2fs calls: $(wc -l < $TD/mke2fs.log) -> $(cat $TD/mke2fs.log | sed "s|$TD/dev/block/||")"
[ "$(wc -l < $TD/mke2fs.log)" = 1 ] || ok=0
echo "   shell errors in log: $(grep -ci 'illegal\|temporary\|not found\|Aborted\|Bad address' $TD/tmp/v14_install.log)"
echo "== run again: all identical, userdata already ext4 -> no format"; rm -f $TD/mke2fs.log; t0=$(date +%s); runit; echo "   identical lines: $(grep -c 'already identical' $TD/ui.txt)  mke2fs calls: $( [ -f $TD/mke2fs.log ] && wc -l < $TD/mke2fs.log || echo 0)"
[ ! -f $TD/mke2fs.log ] || ok=0
[ $ok = 1 ] && echo "RESULT: PASS" || echo "RESULT: FAIL"
