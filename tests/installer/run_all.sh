#!/bin/bash
# Runs every sandbox test of the TWRP installer. Touches nothing outside $RYUNE_WORK (default: ./work next to this script).
# No phone is involved: the "device" is a folder of plain files, and the ROM images are small but real ext4 filesystems.
#
#   tests/installer/run_all.sh                         # builder tests + package tests in every shell found
#   MKSH=/path/to/mksh TOYBOX=/path/to/toybox  tests/installer/run_all.sh
#       ^ optional: the very shell and toolbox TWRP uses (Android mksh + toybox 0.8.4); see docs in installer/twrp
#   tests/installer/run_all.sh --big                   # also the 4.5 + 4.7 GB zip64 test (needs ~30 GB free, MKSH and TOYBOX)
#   tests/installer/run_all.sh --mutations             # also check that the tests catch deliberately re-introduced bugs
# Needs: bash, python3, unzip, debugfs + mke2fs + e2fsck (package e2fsprogs), sha256sum.  Optional: dash.
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
TOOLS=$HERE/../../installer/twrp
export RYUNE_WORK=${RYUNE_WORK:-$HERE/work}
W=$RYUNE_WORK
BIG=0; MUT=0
for a in "$@"; do case $a in --big) BIG=1;; --mutations) MUT=1;; *) echo "unknown option $a"; exit 2;; esac; done
for c in python3 unzip debugfs mke2fs e2fsck sha256sum; do command -v $c >/dev/null || { echo "missing tool: $c (apt install e2fsprogs unzip python3)"; exit 2; }; done
mkdir -p "$W"
ZN=S10-OneUI5.1-v14-beyond1lte-TWRP-r5.zip

echo "== fixtures: a tiny fake release/v14 (7 real ext4 images, a realistic ROM fstab inside vendor.img)"
for v in fx fxalt; do
  rm -rf "$W/$v"
  if [ $v = fx ]; then bash "$HERE/mkfx.sh" "$W/$v/port" >/dev/null || exit 1
  else bash "$HERE/mkfx.sh" "$W/$v/port" "$HERE/fstab_alt.txt" >/dev/null || exit 1; fi
  PORT=$W/$v/port bash "$TOOLS/make_twrp_zip.sh" > "$W/$v.build.log" 2>&1 || { echo "builder failed for $v, see $W/$v.build.log"; exit 1; }
  [ -f "$W/$v/port/release/v14_twrp/$ZN" ] || { echo "no zip for $v"; exit 1; }
done
echo "   built: $(ls -l "$W/fx/port/release/v14_twrp/$ZN" | awk '{print $5}') bytes"

fails=0
echo; echo "== builder tests (what must be refused / accepted)"
bash "$HERE/test_builder.sh" > "$W/res_builder.txt" 2>&1 || fails=$((fails+1)); tail -n 1 "$W/res_builder.txt"

shells=()
command -v dash >/dev/null && shells+=("dash")
shells+=("bash --posix")
[ -n "${MKSH:-}" ] && [ -x "$MKSH" ] && shells+=("$MKSH")
for sh in "${shells[@]}"; do
  n=$(echo "$sh" | tr -c 'a-zA-Z0-9\n' '_')
  echo; echo "== package tests, shell: $sh"
  SH="$sh" TOYBOX="${TOYBOX:-}" bash "$HERE/test_pkg.sh" > "$W/res_$n.txt" 2>&1 || fails=$((fails+1))
  grep -F '[FAIL]' "$W/res_$n.txt" | head -n 10; tail -n 1 "$W/res_$n.txt"
done

if [ $BIG = 1 ]; then echo; echo "== big zip64 test"; bash "$HERE/big_test.sh" > "$W/res_big.txt" 2>&1; tail -n 1 "$W/res_big.txt"; grep -q 'RESULT: PASS' "$W/res_big.txt" || fails=$((fails+1)); fi
if [ $MUT = 1 ]; then echo; echo "== mutation tests"; bash "$HERE/run_mutations.sh" || fails=$((fails+1)); fi

echo; [ $fails = 0 ] && echo "ALL TESTS PASSED" || echo "$fails test group(s) FAILED (details in $W/res_*.txt)"
[ $fails = 0 ]
