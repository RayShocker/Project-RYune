# Shared helpers for the scripts tests. Source this file; it sets HERE, REPO, RT (tools), RP (patches) and W (a fresh work dir).
# The work dir is removed on exit, after unmounting anything that was mounted below it.
PASS=0; FAIL=0; SKIP=0
HERE=$(cd "$(dirname "${BASH_SOURCE[1]}")" && pwd)
REPO=$(cd "$HERE/../.." && pwd)
RT=$REPO/tools
RP=$REPO/patches
TNAME=$(basename "${BASH_SOURCE[1]}" .sh)
W=$(mktemp -d "${RYUNE_WORK:-${TMPDIR:-/tmp}}/ryune-$TNAME.XXXXXX")
cleanup() {
  local m
  for m in $(awk '{print $2}' /proc/mounts | grep "^$W" | sort -r); do umount "$m" 2>/dev/null; done
  # files made through sudo belong to root and an ordinary user cannot remove them: try again with sudo
  rm -rf "$W" 2>/dev/null
  [ -e "$W" ] && sudo -n rm -rf "$W" 2>/dev/null
  [ -e "$W" ] && echo "note: could not remove $W (files owned by root); remove it with: sudo rm -rf $W"
  return 0
}
trap cleanup EXIT
ok()   { PASS=$((PASS+1)); }
bad()  { FAIL=$((FAIL+1)); echo "  FAIL: $1"; }
skip() { SKIP=$((SKIP+1)); echo "  SKIP: $1"; }
# check "what" cmd args...   passes when the command exits 0 (output hidden)
check()     { local d=$1; shift; if "$@" >/dev/null 2>&1; then ok; else bad "$d"; fi; }
# refuse "what" cmd args...  passes when the command exits NON-zero
refuse()    { local d=$1; shift; if "$@" >/dev/null 2>&1; then bad "$d (should have been refused)"; else ok; fi; }
eq()        { if [ "$2" = "$3" ]; then ok; else bad "$1 (got '$2', want '$3')"; fi; }
# has "what" "text" "pattern"  : text matches the fixed string
has()       { if printf '%s' "$2" | grep -qF -- "$3"; then ok; else bad "$1 (missing '$3')"; fi; }
hasnt()     { if printf '%s' "$2" | grep -qF -- "$3"; then bad "$1 (unexpected '$3')"; else ok; fi; }
same()      { if cmp -s "$2" "$3"; then ok; else bad "$1 (files differ)"; fi; }
differ()    { if cmp -s "$2" "$3"; then bad "$1 (files are identical)"; else ok; fi; }
need() { local c; for c in "$@"; do command -v "$c" >/dev/null || { echo "$TNAME: SKIPPED (missing tool: $c)"; exit 0; }; done; }
finish() { echo "$TNAME: $PASS passed, $FAIL failed, $SKIP skipped"; [ "$FAIL" -eq 0 ]; }
# can we loop-mount (root or sudo without a password)?
can_mount() {
  [ "$(id -u)" = 0 ] || sudo -n true 2>/dev/null || return 1
  local d; d=$(mktemp -d "$W/cm.XXXXXX"); truncate -s 2M "$d/t.img"; mke2fs -q -t ext4 -F "$d/t.img" >/dev/null 2>&1 || return 1
  mkdir "$d/m"; sudo mount -o loop "$d/t.img" "$d/m" 2>/dev/null || return 1; sudo umount "$d/m"; return 0
}
