#!/bin/bash
# Builder tests on small fixtures: what must be refused and what must be accepted. Sandbox only.
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
TOOLS=$HERE/../../installer/twrp
W=${RYUNE_WORK:-$HERE/work}   # scratch space: fixtures and fake devices (git-ignored)
pass=0; fail=0
chk() { local name=$1; shift; if "$@"; then pass=$((pass+1)); printf '  [OK]    %s\n' "$name"; else fail=$((fail+1)); printf '  [FAIL]  %s\n' "$name"; fi; }
D=$W/bt; rm -rf $D; mkdir -p $D
UD='/dev/block/by-name/userdata /data ext4 noatime wait,check,fileencryption=ice'
CA='/dev/block/by-name/cache /cache ext4 noatime wait,check'
build() { # $1 = name, rest of stdin = fstab text; builds in $D/$1; output in $D/$1.log, rc in $D/$1.rc
  cat > $D/$1.fstab; bash $HERE/mkfx.sh $D/$1/port $D/$1.fstab >/dev/null 2>&1
  PORT=$D/$1/port bash $TOOLS/make_twrp_zip.sh > $D/$1.log 2>&1; echo $? > $D/$1.rc
}
rcis() { [ "$(cat $D/$1.rc)" = "$2" ]; }
logh() { grep -q -- "$2" $D/$1.log; }
echo "B1 userdata only as f2fs: refused (the package can only re-create ext4)"
printf '%s\n%s\n' '/dev/block/by-name/userdata /data f2fs noatime wait,check' "$CA" | build b1
chk "build fails" rcis b1 1; chk "message 'can only re-create ext4'" logh b1 'can only re-create ext4'; chk "no output left behind" test ! -e $D/b1/port/release/v14_twrp
echo "B2 fstab missing/empty: refused"
: | build b2
chk "build fails" rcis b2 1; chk "message 'could not read'" logh b2 'could not read /etc/fstab.exynos9820'
echo "B3 userdata with a type the probe does not know: refused (no guessing)"
printf '%s\n%s\n' '/dev/block/by-name/userdata /data erofs ro wait' "$CA" | build b3
chk "build fails" rcis b3 1; chk "message" logh b3 'no userdata entry'
echo "B4 cache only as f2fs: refused"
printf '%s\n%s\n' "$UD" '/dev/block/by-name/cache /cache f2fs noatime wait' | build b4
chk "build fails" rcis b4 1; chk "message" logh b4 'wants cache as f2fs'
echo "B5 fstab also mounts odm/prism/optics/omr: accepted as report-only rows, never fix rows"
printf '%s\n%s\n%s\n%s\n%s\n%s\n' "$UD" "$CA" '/dev/block/by-name/odm /odm ext4 ro wait' '/dev/block/by-name/prism /prism ext4 ro wait' '/dev/block/by-name/optics /optics ext4 ro wait' '/dev/block/by-name/omr /omr ext4 ro wait' | build b5
chk "build succeeds" rcis b5 0
Z=$(ls $D/b5/port/release/v14_twrp/*.zip 2>/dev/null)
chk "rows odm/prism/optics/omr exist and are 'warn' with '-'" bash -c "unzip -p $Z META-INF/com/google/android/update-binary | grep -cE '^(odm|prism|optics|omr)[|]/[a-z]+[|]ext4[|]warn[|]-' | grep -qx 4"
chk "no forbidden partition name anywhere outside the tables" bash -c "unzip -p $Z META-INF/com/google/android/update-binary | python3 -c \"import sys,re; s=sys.stdin.read(); nt=re.sub(r\\\"(?s)\\\\b(FSTABLE|TABLE)='[^']*'\\\", '', s); sys.exit(1 if re.search(r'(?i)\\\\b(odm|omr|optics|prism|keystorage)\\\\b|sda(6|28|29|30|32)\\\\b', nt) else 0)\""
echo "B6 fstab mentions keystorage: refused outright (even to read it)"
printf '%s\n%s\n%s\n' "$UD" "$CA" '/dev/block/by-name/keystorage /keystorage ext4 ro wait' | build b6
chk "build fails" rcis b6 1; chk "message" logh b6 'keystorage'
echo "B7 two userdata lines (ext4 first) are merged as 'ext4,f2fs'"
printf '%s\n%s\n%s\n' "$UD" '/dev/block/by-name/userdata /data f2fs noatime wait' "$CA" | build b7
chk "build succeeds" rcis b7 0; chk "row userdata|/data|ext4,f2fs|fix|sda34" logh b7 'userdata|/data|ext4,f2fs|fix|sda34'
echo "B8 missing vendor.img content check: debugfs on a vendor.img that is not ext4"
bash $HERE/mkfx.sh $D/b8/port >/dev/null 2>&1; head -c 12582912 /dev/urandom > $D/b8/port/release/v14/vendor.img; ( cd $D/b8/port/release/v14 && sha256sum boot.img dtb.img dtbo.img product.img system.img vbmeta.img vendor.img > SHA256SUMS )
PORT=$D/b8/port bash $TOOLS/make_twrp_zip.sh > $D/b8.log 2>&1; echo $? > $D/b8.rc
chk "build fails (not ext4 / unreadable fstab)" rcis b8 1
echo; echo "=== builder tests: passed $pass, failed $fail"; [ $fail = 0 ]
