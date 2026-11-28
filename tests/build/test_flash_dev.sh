#!/bin/bash
# write_chunks.sh and fix_blocks.py with a fake adb: they must write only system/product, verify, and report failures
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
need python3 sha256sum dd
WC=$RT/flash-dev/write_chunks.sh; FB=$RT/flash-dev/fix_blocks.py
export FAKE=$W/fake; mkdir -p "$FAKE/by-name"; : > "$FAKE/mounts"
STUB=$HERE/stub_adb.sh
N=40; BS=4096
head -c $((BS*N)) /dev/urandom > "$W/img"
reset() { local p; for p in system product vendor odm keystorage userdata boot sda28; do head -c $((BS*N)) /dev/zero > "$FAKE/by-name/$p"; done; rm -f "$FAKE/adb.log" "$FAKE/blk_fix.bin"; }
zeros() { head -c $((BS*N)) /dev/zero > "$W/zeros"; }; zeros
untouched() { local p; for p in "$@"; do cmp -s "$FAKE/by-name/$p" "$W/zeros" || return 1; done; }

echo "-- write_chunks.sh"
reset
out=$(ADB=$STUB bash "$WC" "$W/img" system 8 40); rc=$?
eq   "full write exits 0" "$rc" 0
has  "reports chunk 4 OK" "$out" "chunk 4 OK"
has  "no failed chunks" "$out" "failed:"; hasnt "no failed chunk numbers" "$out" "FAILED"
same "partition equals the image" "$W/img" "$FAKE/by-name/system"
check "other partitions untouched" untouched product vendor odm keystorage userdata boot sda28
reset
ADB=$STUB ONLY="1 3" bash "$WC" "$W/img" system 8 40 >/dev/null
check "ONLY: chunk 1 written"  cmp -s <(dd if="$W/img" bs=32768 skip=1 count=1 2>/dev/null) <(dd if="$FAKE/by-name/system" bs=32768 skip=1 count=1 2>/dev/null)
check "ONLY: chunk 3 written"  cmp -s <(dd if="$W/img" bs=32768 skip=3 count=1 2>/dev/null) <(dd if="$FAKE/by-name/system" bs=32768 skip=3 count=1 2>/dev/null)
check "ONLY: chunk 0 not written" cmp -s <(dd if="$FAKE/by-name/system" bs=32768 count=1 2>/dev/null) <(head -c 32768 /dev/zero)
check "ONLY: chunk 2 not written" cmp -s <(dd if="$FAKE/by-name/system" bs=32768 skip=2 count=1 2>/dev/null) <(head -c 32768 /dev/zero)
reset
ADB=$STUB bash "$WC" "$W/img" product 8 37 >/dev/null
eq   "partial last chunk: 37 blocks written" "$(head -c $((BS*37)) "$FAKE/by-name/product" | sha256sum)" "$(head -c $((BS*37)) "$W/img" | sha256sum)"
check "partial last chunk: block 38 and later untouched" cmp -s <(tail -c $((BS*3)) "$FAKE/by-name/product") <(head -c $((BS*3)) /dev/zero)
check "product write leaves system alone" untouched system
reset
out=$(ADB=$STUB VERIFY=1 bash "$WC" "$W/img" system 8 40)
has  "VERIFY on a mismatch reports failures" "$out" "chunk 0 FAILED"
has  "VERIFY lists failed chunks" "$out" "failed: 0 1 2 3 4"
check "VERIFY writes nothing" untouched system
cp "$W/img" "$FAKE/by-name/system"
out=$(ADB=$STUB VERIFY=1 bash "$WC" "$W/img" system 8 40); has "VERIFY on a match is clean" "$out" "chunk 0 OK"; hasnt "VERIFY on a match has no failure" "$out" "FAILED"
reset
out=$(ADB=$STUB STUB_DROP_WRITES=1 bash "$WC" "$W/img" system 8 40)
has  "lost writes are detected" "$out" "chunk 2 FAILED"
has  "lost writes are listed" "$out" "failed: 0 1 2 3 4"

echo "-- write_chunks.sh: partitions that must be refused"
for p in odm keystorage userdata vendor boot sda28 sda25 recovery efs "" "../system" "system/" "System" "system " "system;ls" "/dev/block/by-name/system"; do
  reset
  out=$(ADB=$STUB bash "$WC" "$W/img" "$p" 8 40 2>&1); rc=$?
  eq    "refused with exit 2: '$p'" "$rc" 2
  has   "says REFUSED: '$p'" "$out" "REFUSED"
  check "adb was never called: '$p'" test ! -e "$FAKE/adb.log"
  check "nothing written: '$p'" untouched system product vendor odm keystorage userdata boot sda28
done
reset
for args in "$W/img system x 40" "$W/img system 8 y" "$W/img system 0 40" "$W/img system 8 0" "$W/img system -8 40" "$W/missing system 8 40" "$W/img system 8" ""; do
  rm -f "$FAKE/adb.log"
  out=$(ADB=$STUB bash "$WC" $args 2>&1); rc=$?
  eq    "bad arguments refused with exit 2: '$args'" "$rc" 2
  check "adb never called: '$args'" test ! -e "$FAKE/adb.log"
done

echo "-- fix_blocks.py"
corrupt() { # corrupt IMAGE-COPY BLOCK...
  local f=$1; shift; local b
  for b in "$@"; do printf 'CORRUPTED' | dd of="$f" bs=1 seek=$((b*BS+100)) conv=notrunc 2>/dev/null; done
}
reset; head -c $((BS*16)) "$W/img" > "$W/img16"
cp "$W/img16" "$FAKE/by-name/system"; head -c $((BS*24)) /dev/zero >> "$FAKE/by-name/system"; head -c $((BS*40)) "$FAKE/by-name/system" > "$W/sys40" && cp "$W/sys40" "$FAKE/by-name/system"
corrupt "$FAKE/by-name/system" 2 5 9
out=$(ADB=$STUB BLK_LOCAL=$W/blk python3 -I "$FB" "$W/img16" system 8 0 1); rc=$?
eq   "fix_blocks exits 0" "$rc" 0
has  "chunk 0 has 2 bad blocks" "$out" "chunk 0 : differing blocks = 2"
has  "chunk 1 has 1 bad block"  "$out" "chunk 1 : differing blocks = 1"
has  "no failed blocks" "$out" "done, failed blocks: 0"
same "partition repaired" <(head -c $((BS*16)) "$FAKE/by-name/system") "$W/img16"
check "blocks after the repaired range untouched" cmp -s <(tail -c $((BS*24)) "$FAKE/by-name/system") <(head -c $((BS*24)) /dev/zero)
# nothing to do
out=$(ADB=$STUB BLK_LOCAL=$W/blk python3 -I "$FB" "$W/img16" system 8 0 1); has "a clean partition needs no writes" "$out" "differing blocks = 0"
# push failure: a stale scratch file must never be written to the partition
corrupt "$FAKE/by-name/system" 3 11
before=$(sha256sum < "$FAKE/by-name/system"); printf 'STALE-JUNK' > "$FAKE/blk_fix.bin"
out=$(ADB=$STUB STUB_FAIL_PUSH=1 BLK_LOCAL=$W/blk python3 -I "$FB" "$W/img16" system 8 0 1)
has  "push failure is reported" "$out" "block 3 FAILED (adb push)"
has  "failure count" "$out" "done, failed blocks: 2"
eq   "partition untouched when push fails" "$(sha256sum < "$FAKE/by-name/system")" "$before"
# Windows adb from WSL: the scratch path goes through wslpath -w
mkdir -p "$W/bin"; printf '#!/bin/sh\n[ "$1" = "-w" ] && echo "WIN:$2"\n' > "$W/bin/wslpath"; chmod +x "$W/bin/wslpath"
out=$(PATH="$W/bin:$PATH" ADB=$STUB ADB_WINDOWS=1 BLK_LOCAL=$W/blk python3 -I "$FB" "$W/img16" system 8 0 1)
has  "ADB_WINDOWS: repaired" "$out" "done, failed blocks: 0"
check "ADB_WINDOWS: push received the converted path" grep -q "push WIN:$W/blk" "$FAKE/adb.log"
same "ADB_WINDOWS: partition repaired" <(head -c $((BS*16)) "$FAKE/by-name/system") "$W/img16"
# without ADB_WINDOWS, wslpath must not be used
printf '#!/bin/sh\nexit 99\n' > "$W/bin/wslpath"; corrupt "$FAKE/by-name/system" 4
out=$(PATH="$W/bin:$PATH" ADB=$STUB BLK_LOCAL=$W/blk python3 -I "$FB" "$W/img16" system 8 0 1)
has  "wslpath not needed without ADB_WINDOWS" "$out" "done, failed blocks: 0"

echo "-- fix_blocks.py: refusals"
for p in odm keystorage userdata vendor boot sda28 "" "system/" "System"; do
  reset; rm -f "$FAKE/adb.log"
  out=$(ADB=$STUB python3 -I "$FB" "$W/img" "$p" 8 0 2>&1); rc=$?
  check "refused (non-zero exit): '$p'" test "$rc" -ne 0
  has   "says REFUSED: '$p'" "$out" "REFUSED"
  check "adb never called: '$p'" test ! -e "$FAKE/adb.log"
  check "nothing written: '$p'" untouched system product vendor odm keystorage userdata boot sda28
done
for args in "$W/img system x 0" "$W/img system 0 0" "$W/img system 8 -1" "$W/img system 8 q" "$W/missing system 8 0"; do
  rm -f "$FAKE/adb.log"
  out=$(ADB=$STUB python3 -I "$FB" $args 2>&1); rc=$?
  check "bad arguments refused: '$args'" test "$rc" -ne 0
  check "adb never called: '$args'" test ! -e "$FAKE/adb.log"
done
finish
