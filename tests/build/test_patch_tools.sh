#!/bin/bash
# patch_bytes.py and patch_identity.py
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
need python3 sha256sum
PB=$RT/bytes/patch_bytes.py; PI=$RP/P01-P03_identity/patch_identity.py

# ---- patch_bytes.py ----
f=$W/blob.bin
printf 'AAAA\x69\x12\x01\x78BBBB' > "$f"; chmod 640 "$f"
orig=$W/orig.bin; cp "$f" "$orig"
want=$W/want.bin; printf 'AAAA\x7f\x12\x01\x78BBBB' > "$want"
sha_want=$(sha256sum "$want" | cut -d' ' -f1)
sha_bad=$(printf 'x' | sha256sum | cut -d' ' -f1)

refuse "wrong OLD bytes are refused"        python3 -I "$PB" "$f" 4 "69 12 01 79" "7f 12 01 78"
same   "file untouched after a wrong OLD"   "$f" "$orig"
refuse "wrong sha256 is refused"            python3 -I "$PB" "$f" 4 "69120178" "7f120178" --sha256 "$sha_bad"
same   "file untouched after a wrong sha"   "$f" "$orig"
refuse "offset outside the file"            python3 -I "$PB" "$f" 100 "69120178" "7f120178"
refuse "different lengths"                  python3 -I "$PB" "$f" 4 "69120178" "7f12"
refuse "empty bytes"                        python3 -I "$PB" "$f" 4 "" ""
refuse "odd hex"                            python3 -I "$PB" "$f" 4 "6912017" "7f12017"
refuse "missing arguments"                  python3 -I "$PB" "$f" 4
same   "file untouched after all refusals"  "$f" "$orig"
out=$(python3 -I "$PB" "$f" 4 "69120178" "7f120178" --dry-run); has "dry run says so" "$out" "dry run"
same   "dry run writes nothing"             "$f" "$orig"
ino=$(stat -c %i "$f")
out=$(python3 -I "$PB" "$f" 0x4 "69 12 01 78" "7f 12 01 78" --sha256 "$sha_want"); rc=$?
eq     "patch exits 0" "$rc" 0
has    "report shows the new hash" "$out" "$sha_want"
same   "patched content is exactly what was expected" "$f" "$want"
eq     "same inode (patched in place)" "$(stat -c %i "$f")" "$ino"
eq     "mode kept" "$(stat -c %a "$f")" 640
out=$(python3 -I "$PB" "$f" 4 "69120178" "7f120178"); rc=$?
eq     "second run exits 0" "$rc" 0
has    "second run says already patched" "$out" "already patched"
same   "second run changes nothing" "$f" "$want"
# the --sha256 option may come first
cp "$orig" "$f"
check  "--sha256 before the positional arguments" python3 -I "$PB" --sha256 "$sha_want" "$f" 4 "69120178" "7f120178"
same   "result identical" "$f" "$want"

# ---- --sha256-before ----
sha_orig=$(sha256sum "$orig" | cut -d' ' -f1)
cp "$orig" "$f"
refuse "wrong --sha256-before is refused"           python3 -I "$PB" "$f" 4 "69120178" "7f120178" --sha256-before "$sha_bad"
same   "file untouched after a wrong --sha256-before" "$f" "$orig"
refuse "--sha256-before without a value"            python3 -I "$PB" "$f" 4 "69120178" "7f120178" --sha256-before
refuse "--sha256 followed by another option"        python3 -I "$PB" "$f" 4 "69120178" "7f120178" --sha256 --dry-run
refuse "unknown option is refused, not ignored"     python3 -I "$PB" "$f" 4 "69120178" "7f120178" --force
same   "file untouched after those refusals"        "$f" "$orig"
out=$(python3 -I "$PB" "$f" 4 "69120178" "7f120178" --sha256-before "$sha_orig" --sha256 "$sha_want" --dry-run); has "both hashes: dry run says so" "$out" "dry run"
same   "both hashes: dry run writes nothing"        "$f" "$orig"
check  "both hashes, upper-case --sha256-before"    python3 -I "$PB" "$f" 4 "69120178" "7f120178" --sha256-before "$(printf '%s' "$sha_orig" | tr a-f A-F)" --sha256 "$sha_want"
same   "both hashes: result is exactly what was expected" "$f" "$want"
out=$(python3 -I "$PB" "$f" 4 "69120178" "7f120178" --sha256-before "$sha_orig"); rc=$?
eq     "already patched with --sha256-before exits 0" "$rc" 0
has    "already patched is reported even though the file no longer has the original hash" "$out" "already patched"

# ---- patch_identity.py ----
p=$W/build.prop
cat > "$p" <<'PROP'
ro.product.system.device=x1s
ro.product.product.device=x1s
ro.product.system.model=SM-G980F
ro.product.product.model=SM-G980F
ro.product.system.name=x1sxx
ro.product.product.name=x1sxx
ro.build.product=x1s
ro.build.flavor=x1sxx-user
ro.system.build.fingerprint=samsung/x1sxx/essi:13/TP1A.220624.014/G980FXXSNHYB1:user/release-keys
ro.product.build.fingerprint=samsung/x1sxx/essi:13/TP1A.220624.014/G980FXXSNHYB1:user/release-keys
ro.build.description=x1sxx-user 13 TP1A.220624.014 G980FXXSNHYB1 release-keys
ro.build.system_root_image=false
ro.build.version.release=13
persist.sys.example=keep=me
# ro.build.product=commented-out line must stay as it is
PROP
cp "$p" "$W/build.prop.orig"
out=$(python3 -I "$PI" "$p"); has "reports the number of changed lines" "$out" ": 12 lines changed"
for l in ro.product.system.device=beyond1 ro.product.product.device=beyond1 ro.product.system.model=SM-G973F \
         ro.product.product.model=SM-G973F ro.product.system.name=beyond1ltexx ro.product.product.name=beyond1ltexx \
         ro.build.product=beyond1lte ro.build.flavor=beyond1ltexx-user ro.build.system_root_image=true \
         "ro.system.build.fingerprint=samsung/beyond1ltexx/beyond1:13/TP1A.220624.014/G980FXXSNHYB1:user/release-keys" \
         "ro.build.description=beyond1ltexx-user 13 TP1A.220624.014 G980FXXSNHYB1 release-keys"; do
  check "has line $l" grep -qxF -- "$l" "$p"
done
check "untouched line kept"            grep -qxF "ro.build.version.release=13" "$p"
check "value containing = kept"        grep -qxF "persist.sys.example=keep=me" "$p"
check "comment line kept"              grep -qxF "# ro.build.product=commented-out line must stay as it is" "$p"
eq    "same number of lines" "$(wc -l < "$p")" "$(wc -l < "$W/build.prop.orig")"
cp "$p" "$W/after1"
out=$(python3 -I "$PI" "$p"); has "second run changes nothing" "$out" ": 0 lines changed"
same  "second run leaves the file identical" "$p" "$W/after1"
printf 'ro.build.product=x1s' > "$W/nonl.prop"          # no trailing newline
python3 -I "$PI" "$W/nonl.prop" >/dev/null
eq    "no trailing newline is neither added nor removed" "$(cat "$W/nonl.prop")" "ro.build.product=beyond1lte"
finish
