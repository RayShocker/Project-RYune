#!/bin/bash
# A fake `adb` for the tests. $FAKE/by-name/<partition> are plain files that play the phone's block devices.
# It understands exactly what write_chunks.sh and fix_blocks.py send: `shell [-T] CMD`, `exec-out CMD` and `push SRC DST`.
# Every call is appended to $FAKE/adb.log, so a test can prove that adb was (or was not) called at all.
#   STUB_FAIL_PUSH=1     every `push` fails          STUB_DROP_WRITES=1   writes sent through `shell` are silently lost
: "${FAKE:?FAKE must point to the fake phone directory}"
echo "$*" >> "$FAKE/adb.log"
fix() {
  sed -e "s#/dev/block/by-name/#$FAKE/by-name/#g" -e "s#/proc/sys/vm/drop_caches#$FAKE/drop_caches#g" \
      -e "s#/proc/mounts#$FAKE/mounts#g" -e "s#/tmp/blk_fix.bin#$FAKE/blk_fix.bin#g" \
      -e 's# bs=4096 seek=# conv=notrunc bs=4096 seek=#g'        # a real block device is not truncated by dd; a plain file is
}
case "$1" in
  shell)
    shift; [ "${1:-}" = "-T" ] && shift
    cmd=$(printf '%s' "$1" | fix)
    if [ -n "${STUB_DROP_WRITES:-}" ] && printf '%s' "$cmd" | grep -q 'of='; then cat > /dev/null; exit 0; fi
    exec sh -c "$cmd" ;;
  exec-out)
    shift; cmd=$(printf '%s' "$1" | fix); exec sh -c "$cmd" ;;
  push)
    [ -n "${STUB_FAIL_PUSH:-}" ] && { echo "adb: push failed" >&2; exit 1; }
    src=${2#WIN:}; cp "$src" "$FAKE/blk_fix.bin" ;;
  *) echo "stub adb: unsupported call: $*" >&2; exit 1 ;;
esac
