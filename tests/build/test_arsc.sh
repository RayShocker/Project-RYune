#!/bin/bash
# arsc_dump.py: reads the resource table and the manifest of an APK / overlay (on synthetic files made by mkarsc.py)
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
need python3
D=$W/f; python3 -I "$HERE/mkarsc.py" "$D"
dump() { python3 -I "$RT/apk/arsc_dump.py" "$@"; }
A=$D/a.apk; B=$D/b.apk

# ---- one table, the plain dump ----
out=$(dump "$A"); rc=$?
eq  "dump exits 0" "$rc" 0
has "package name and id"                    "$out" "# packages: com.example.rro (id 0x7f)"
has "string value"                           "$out" 'string/config_mainBuiltInDisplayCutout  [default]  = "M 0,0 H -10 V 26 H 10 V 0 H 0 Z @dp"'
has "the same name under another configuration is a separate row" "$out" 'string/config_mainBuiltInDisplayCutout  [swdp=600]  = "M 0,0 H -10 V 26 H 10 V 0 H 0 Z @dp"'
has "bool"                                   "$out" "bool/config_fillMainBuiltInDisplayCutout  [default]  = true"
has "dimension (integer)"                    "$out" "dimen/test_radius  [default]  = 20dp"
has "dimension (fraction digits)"            "$out" "dimen/test_height  [default]  = 42.5dp"
has "float"                                  "$out" "dimen/test_float  [default]  = float 1.5"
has "negative integer"                       "$out" "integer/test_int  [default]  = -5"
has "hex integer"                            "$out" "integer/test_hex  [default]  = 0x1f"
has "colour"                                 "$out" "color/test_color  [default]  = #ff112233"
has "fraction"                               "$out" "fraction/test_fraction  [default]  = 50%"
has "int array"                              "$out" "array/test_array  [default]  = [1, 2, 3]"
has "style with its parent"                  "$out" "style/test_style  [default]  = parent=@0x01030000 {0x01010098: 3}"
has "reference"                              "$out" "drawable/test_ref  [default]  = @0x7f010001"
has "attribute reference"                    "$out" "drawable/test_attr  [default]  = ?0x01010000"
has "non-ASCII text"                         "$out" 'string/only_in_a  [default]  = "héllo 日本"'
has "a string longer than 127 characters (two-byte length)" "$out" "string/long_text  [default]  = \"$(printf 'x%.0s' $(seq 200))\""
eq  "17 lines: the package line and 16 values" "$(printf '%s\n' "$out" | wc -l)" 17

# ---- every variant of the same table reads as the same list ----
for v in a a_utf16 a_sparse a_offset16 a_compact a_cfg36 a_unknown; do
  dump "$D/$v.arsc" > "$W/$v.txt" 2>&1; rc=$?
  eq   "$v.arsc: exits 0" "$rc" 0
  same "$v.arsc: same list as the UTF-8 / dense / 64-byte-config table" "$W/a.txt" "$W/$v.txt"
done
same "a bare .arsc gives the same list as the .apk that contains it" "$W/a.txt" <(printf '%s\n' "$out")

# ---- --find ----
out=$(dump --find Cutout "$A"); rc=$?
eq  "--find exits 0 when there is a hit" "$rc" 0
eq  "--find: three rows have Cutout in the name" "$(printf '%s\n' "$out" | wc -l)" 3
out=$(dump --find '@dp' "$A")
eq  "--find also looks into the values" "$(printf '%s\n' "$out" | wc -l)" 2
refuse "--find exits non-zero when nothing matches" dump --find no_such_text "$A"

# ---- --diff ----
out=$(dump --diff "$A" "$B"); rc=$?
eq  "diff exits 0" "$rc" 0
has "only in A: a name"                      "$out" "== only in A (2)"
has "only in A: the row of the other configuration" "$out" "  string/config_mainBuiltInDisplayCutout  [swdp=600]  = "
has "only in A: only_in_a"                   "$out" "  string/only_in_a  [default]  = "
has "only in B"                              "$out" '== only in B (1)'
has "only in B: only_in_b"                   "$out" '  string/only_in_b  [default]  = "only b"'
has "different: three rows"                  "$out" "== different value (3)"
has "different: the cutout, A side"          "$out" '      A = "M 0,0 H -10 V 26 H 10 V 0 H 0 Z @dp"'
has "different: the cutout, B side"          "$out" '      B = "M 0,0 H -58 V 42.5 H 0 V 0 Z @dp @right"'
has "different: an array"                    "$out" "      B = [1, 2, 4]"
has "different: a dimension"                 "$out" "      B = 3.5dp"
has "same: counted"                          "$out" "== same value in both: 11"
hasnt "a row that is the same in both is not listed as different" "$out" "test_radius"
out=$(dump --diff "$A" "$A")
has "a file against itself: nothing different" "$out" "== different value (0)"
has "a file against itself: all 16 the same"   "$out" "== same value in both: 16"

# ---- --manifest ----
out=$(dump --manifest "$A"); rc=$?
eq  "manifest exits 0" "$rc" 0
has "manifest: package"          "$out" '<manifest package="com.example.rro.a">'
has "manifest: overlay target"   "$out" 'android:targetPackage="android"'
has "manifest: priority"         "$out" "android:priority=1"
has "manifest: isStatic"         "$out" "android:isStatic=true"
has "manifest: the overlay is a child of manifest (indented)" "$out" "  <overlay "
out=$(dump --manifest "$B")
has "manifest of the other file: priority 3, not static" "$out" "android:priority=3 android:isStatic=false"
same "a bare binary xml reads the same as the one inside the apk" <(dump --manifest "$D/a_manifest.xml") <(dump --manifest "$A")

# ---- things that are not what they should be: a message and exit 1, no traceback ----
for f in "$D/junk.arsc" "$D/trunc.arsc" "$D/noarsc.apk" "$W/missing.apk"; do
  msg=$(dump "$f" 2>&1 >/dev/null); rc=$?
  eq    "$(basename "$f"): exit code 1" "$rc" 1
  has   "$(basename "$f"): a one-line message" "$msg" "arsc_dump: "
  hasnt "$(basename "$f"): no Python traceback" "$msg" "Traceback"
done
refuse "a resource table is not a manifest" dump --manifest "$D/a.arsc"
refuse "no arguments is a usage error" dump
refuse "an unknown option is refused" dump --nonsense "$A"
refuse "--diff with one file is refused" dump --diff "$A"
check  "--help prints the usage and exits 0" dump --help
# nothing was written next to the input
eq  "the tool wrote nothing into the fixture folder" "$(ls "$D" | wc -l)" 13

finish
