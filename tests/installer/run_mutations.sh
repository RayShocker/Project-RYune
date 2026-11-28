#!/bin/bash
# Mutation check: re-introduce one bug at a time into the generated update-binary and demand that test_pkg.sh FAILS.
# A mutation that the tests do not notice would mean a hole in the tests. Each mutation file is a tiny python patch.
# Needs run_all.sh to have built the fixtures first. Runs in parallel (about as long as one package test).
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export RYUNE_WORK=${RYUNE_WORK:-$HERE/work}
[ -f "$RYUNE_WORK/fx/port/release/v14_twrp/S10-OneUI5.1-v14-beyond1lte-TWRP-r5.zip" ] || { echo "run run_all.sh first"; exit 2; }
mkdir -p "$RYUNE_WORK/mut"
for m in "$HERE"/mutations/m*.py; do
  n=$(basename "$m" .py)
  ( SH=dash TDX=_$n MUTATE=$m bash "$HERE/test_pkg.sh" > "$RYUNE_WORK/mut/$n.txt" 2>&1; echo $? > "$RYUNE_WORK/mut/$n.rc" ) &
done
wait
bad=0
for m in "$HERE"/mutations/m*.py; do
  n=$(basename "$m" .py); rc=$(cat "$RYUNE_WORK/mut/$n.rc")
  if [ "$rc" != 0 ]; then printf '  caught   %-22s (%s failing checks)\n' "$n" "$(grep -c '\[FAIL\]' "$RYUNE_WORK/mut/$n.txt")"
  else printf '  MISSED   %-22s  <-- the tests did not notice this bug\n' "$n"; bad=1; fi
done
[ $bad = 0 ]
