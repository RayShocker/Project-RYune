#!/bin/bash
# make_min_vbmeta.py, make_unsigned_vbmeta.py, lpunpack.py
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
need python3
python3 -I "$HERE/mkvbmeta.py" "$W/vbmeta.img"
info() { python3 -I "$RT/inspect/vbmeta_info.py" "$1"; }

out=$(python3 -I "$RT/vbmeta/make_min_vbmeta.py" "$W/vbmeta.img" "$W/v2.img" v2)
has "v2 keeps 2 descriptors" "$out" "v2 descriptors: 2"
i=$(info "$W/v2.img")
has   "v2: property kept"    "$i" "com.android.build.system.os_version"
has   "v2: cmdline kept"     "$i" "androidboot.vbmeta.device_state=locked"
hasnt "v2: no hashtree"      "$i" "hashtree"
hasnt "v2: no hash"          "$i" "descriptor hash "
hasnt "v2: no chain"         "$i" "chain_partition"
has   "v2: not signed"       "$i" "algorithm          : 0"
has   "v2: flags=1 (hashtree disabled)" "$i" "flags              : 1"
has   "v2: descriptor count" "$i" "descriptor count   : 2"
eq    "v2: size is 64 KiB" "$(stat -c %s "$W/v2.img")" 65536
has   "v2: rollback index kept" "$i" "rollback_index     : 5"

out=$(python3 -I "$RT/vbmeta/make_min_vbmeta.py" "$W/vbmeta.img" "$W/v1.img" v1)
has "v1 keeps 3 descriptors" "$out" "v1 descriptors: 3"
i=$(info "$W/v1.img")
has   "v1: chain kept"   "$i" "chain_partition partition=vbmeta_system"
hasnt "v1: no hashtree"  "$i" "hashtree"
hasnt "v1: no hash"      "$i" "descriptor hash "
refuse "an unknown mode is refused" python3 -I "$RT/vbmeta/make_min_vbmeta.py" "$W/vbmeta.img" "$W/v3.img" v3

python3 -I "$RT/vbmeta/make_unsigned_vbmeta.py" "$W/vbmeta.img" "$W/uns.img" >/dev/null
i=$(info "$W/uns.img")
has "unsigned: all 5 descriptors kept" "$i" "descriptor count   : 5"
has "unsigned: algorithm none" "$i" "algorithm          : 0"
has "unsigned: flags=1" "$i" "flags              : 1"
has "unsigned: hashtree kept" "$i" "hashtree        partition=system"
eq  "unsigned: size is 64 KiB" "$(stat -c %s "$W/uns.img")" 65536
eq  "unsigned: no authentication block" "$(python3 -I -c "import struct;print(struct.unpack('>Q',open('$W/uns.img','rb').read()[12:20])[0])")" 0
differ "the source file is not modified (different from output)" "$W/vbmeta.img" "$W/uns.img"
eq  "source still has its authentication block" "$(python3 -I -c "import struct;print(struct.unpack('>Q',open('$W/vbmeta.img','rb').read()[12:20])[0])")" 576

# ---- lpunpack.py ----
python3 -I "$HERE/mksuper.py" "$W/super.img"
out=$(python3 -I "$RT/extract/lpunpack.py" "$W/super.img" "$W/out"); rc=$?
eq  "lpunpack exits 0" "$rc" 0
has "reads the metadata" "$out" "3 partitions, 3 extents"
has "skips the empty partition" "$out" "skip empty (empty)"
check "no file for the empty partition" test ! -e "$W/out/empty.img"
eq  "system.img has 16 sectors" "$(stat -c %s "$W/out/system.img")" 8192
eq  "system.img content" "$(tr -d 'S' < "$W/out/system.img" | wc -c)" 0
eq  "vendor.img has 16 sectors (8 data + 8 zero)" "$(stat -c %s "$W/out/vendor.img")" 8192
eq  "vendor.img first half is data" "$(head -c 4096 "$W/out/vendor.img" | tr -d 'V' | wc -c)" 0
eq  "vendor.img second half is zeros" "$(tail -c 4096 "$W/out/vendor.img" | tr -d '\0' | wc -c)" 0
rm -rf "$W/out2"; python3 -I "$RT/extract/lpunpack.py" "$W/super.img" "$W/out2" vendor >/dev/null
check "only the requested partition is written" bash -c "[ -f '$W/out2/vendor.img' ] && [ ! -e '$W/out2/system.img' ]"
head -c 20000 /dev/zero > "$W/notsuper.img"
refuse "a file that is not a super image is refused" python3 -I "$RT/extract/lpunpack.py" "$W/notsuper.img" "$W/out3"
finish
