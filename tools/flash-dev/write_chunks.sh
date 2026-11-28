#!/bin/bash
# DEVELOPMENT TOOL, not the installer. Writes an image to the phone in chunks through adb (the phone must be in TWRP)
# and verifies every chunk by hashing it on the phone. It was used while the ROM was being developed, to rewrite only the
# chunks that changed instead of the whole partition. The finished builds are flashed with the TWRP installer
# (installer/twrp), which is the supported way.
#
# Usage: [ONLY="i j k"] [VERIFY=1] [ADB=/path/to/adb] write_chunks.sh FILE PARTITION BLOCKS_PER_CHUNK TOTAL_BLOCKS
#   PARTITION  by-name of the target. ONLY `system` and `product` are accepted; anything else is refused before adb is called.
#   BLOCKS_PER_CHUNK, TOTAL_BLOCKS  in 4096-byte blocks
#   ONLY="i j k"  only these chunk numbers      VERIFY=1  do not write, only compare
#   ADB  a single adb executable (default: adb). With WSL + Windows adb, point it at adb.exe, and keep the WSL USB bridge off.
# Needs a phone in TWRP with the target partition NOT mounted (the script prints the mount counts so you can see it).
ADB=${ADB:-adb}
if [ $# -ne 4 ]; then
  echo "usage: [ONLY=\"i j k\"] [VERIFY=1] [ADB=adb] $0 FILE PARTITION BLOCKS_PER_CHUNK TOTAL_BLOCKS" >&2; exit 2
fi
F=$1; PART=$2; CH=$3; TOTAL=$4
case "$PART" in
  system|product) ;;
  *) echo "REFUSED: partition '$PART' is not allowed. Only 'system' and 'product' can be written with this tool." >&2; exit 2 ;;
esac
case "$CH$TOTAL" in
  ''|*[!0-9]*) echo "REFUSED: BLOCKS_PER_CHUNK and TOTAL_BLOCKS must be positive integers" >&2; exit 2 ;;
esac
[ "$CH" -gt 0 ] && [ "$TOTAL" -gt 0 ] || { echo "REFUSED: BLOCKS_PER_CHUNK and TOTAL_BLOCKS must be positive" >&2; exit 2; }
[ -f "$F" ] || { echo "REFUSED: $F is not a file" >&2; exit 2; }
N=$(( (TOTAL + CH - 1) / CH ))
bad=""
for i in ${ONLY:-$(seq 0 $((N-1)))}; do
  S=$((i*CH)); C=$CH
  if [ $((S+C)) -gt $TOTAL ]; then C=$((TOTAL-S)); fi
  want=$(dd if="$F" bs=4096 skip=$S count=$C 2>/dev/null | sha256sum | cut -d' ' -f1)
  ok=0
  for try in 1 2 3; do
    if [ -z "${VERIFY:-}" ]; then
      dd if="$F" bs=4096 skip=$S count=$C 2>/dev/null | "$ADB" shell -T "dd of=/dev/block/by-name/$PART bs=4096 seek=$S 2>/dev/null"
    fi
    got=$("$ADB" shell -T "sync; echo 3 > /proc/sys/vm/drop_caches; dd if=/dev/block/by-name/$PART bs=4096 skip=$S count=$C 2>/dev/null | sha256sum" | tr -d '\r' | cut -d' ' -f1)
    if [ "$got" = "$want" ]; then ok=1; break; fi
    [ -n "${VERIFY:-}" ] && break
  done
  m=$("$ADB" shell -T "grep -c $PART /proc/mounts; grep -c sda25 /proc/mounts" | tr -d '\r' | tr '\n' ' ')
  if [ $ok = 1 ]; then echo "chunk $i OK (mounts: $m)"; else echo "chunk $i FAILED (mounts: $m)"; bad="$bad $i"; fi
done
echo "failed:$bad"
