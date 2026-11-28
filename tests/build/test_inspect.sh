#!/bin/bash
# apex_inv.py, scan_magic.py, needed.py, vintf_clients.py, vbmeta_info.py
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
need python3 mke2fs
# ---- apex_inv.py ----
mkdir -p "$W/pl"; echo hello > "$W/pl/hello.txt"
mke2fs -q -t ext4 -O ^has_journal -F -d "$W/pl" "$W/payload.img" 1M >/dev/null 2>&1
python3 -I "$HERE/mkapex.py" "$W/apex" "$W/payload.img"
out=$(python3 -I "$RT/inspect/apex_inv.py" "$W/apex" "$W/apex_inv.txt"); rc=$?
eq  "apex_inv exits 0" "$rc" 0
has "plain apex: name, version, fs" "$out" "com.android.foo.apex | no | com.android.foo | 33 | ext4"
has "compressed apex: name, version, fs" "$out" "com.android.bar.capex | yes | com.android.bar | 34 | ext4"
has "a file that is not an apex is listed, not fatal" "$out" "notes.txt | ? | ?"
check "output file written" test -s "$W/apex_inv.txt"
check "no temp directory left behind" bash -c "[ -z \"\$(ls -d '$W'/tmp* 2>/dev/null)\" ]"

# ---- scan_magic.py ----
printf 'xx070701yy\x1f\x8b\x08zz\x04\x22\x4d\x18' > "$W/magic.bin"
out=$(python3 -I "$RT/inspect/scan_magic.py" "$W/magic.bin")
has "finds cpio"  "$out" "cpio-newc (070701)   1 hit(s): [2]"
has "finds gzip"  "$out" "gzip                 1 hit(s): [10]"
has "finds lz4"   "$out" "lz4-frame            1 hit(s): [15]"
has "reports the size" "$out" "size: 19"

# ---- vbmeta_info.py ----
python3 -I "$HERE/mkvbmeta.py" "$W/vbmeta.img"
out=$(python3 -I "$RT/inspect/vbmeta_info.py" "$W/vbmeta.img"); rc=$?
eq  "vbmeta_info exits 0" "$rc" 0
has "algorithm" "$out" "algorithm          : 1"
has "rollback"  "$out" "rollback_index     : 5"
has "hashtree descriptor"  "$out" "descriptor hashtree        partition=system"
has "hash descriptor"      "$out" "descriptor hash            partition=boot"
has "chain descriptor"     "$out" "descriptor chain_partition partition=vbmeta_system location=2"
has "cmdline descriptor"   "$out" "androidboot.vbmeta.device_state=locked"
has "property descriptor"  "$out" "com.android.build.system.os_version"
has "descriptor count"     "$out" "descriptor count   : 5"
head -c 4096 /dev/zero > "$W/zero.img"
refuse "a file that is not vbmeta is refused" python3 -I "$RT/inspect/vbmeta_info.py" "$W/zero.img"

# ---- vintf_clients.py ----
V=$W/vendor; SR=$W/sysroot
mkdir -p "$V/etc/vintf" "$SR/system/lib64" "$SR/system/system_ext/lib64"
touch "$SR/system/lib64/android.hardware.audio@5.0.so" "$SR/system/system_ext/lib64/android.hardware.vibrator-V1-ndk.so"
cat > "$V/etc/vintf/manifest.xml" <<'XML'
<manifest version="1.0" type="device">
  <hal format="hidl"><name>android.hardware.audio</name><version>5.0</version></hal>
  <hal format="hidl"><name>vendor.samsung.hardware.foo</name><version>1.0</version></hal>
  <hal format="aidl"><name>android.hardware.vibrator</name><fqname>IVibrator/default</fqname></hal>
  <hal format="hidl"><name>android.hardware.camera.provider</name><transport>hwbinder</transport>
     <fqname>@2.4::ICameraProvider/internal/0</fqname></hal>
</manifest>
XML
out=$(python3 -I "$RT/inspect/vintf_clients.py" "$V" "$SR" "$W/vintf.txt")
has "present hidl client found"      "$out" "hidl | android.hardware.audio | 5.0 | android.hardware.audio@5.0.so"
has "present aidl client (V1 ndk)"   "$out" "aidl | android.hardware.vibrator | 1 | android.hardware.vibrator-V1-ndk.so"
has "missing client reported"        "$out" "hidl | vendor.samsung.hardware.foo | 1.0 | MISSING"
has "version taken from fqname"      "$out" "hidl | android.hardware.camera.provider | 2.4 | MISSING"
eq  "missing ones are listed first" "$(sed -n 2p "$W/vintf.txt" | grep -c MISSING)" 1

# ---- needed.py (needs gcc + readelf) ----
if command -v gcc >/dev/null && command -v readelf >/dev/null; then
  mkdir -p "$W/nv/lib64" "$W/nv/bin" "$W/ns/lib64"
  printf 'int foo(void){return 1;}\n' > "$W/foo.c"
  printf 'extern int foo(void);\nint main(void){return foo();}\n' > "$W/main.c"
  gcc -shared -fPIC -o "$W/nv/lib64/libfoo.so" "$W/foo.c" 2>/dev/null
  gcc -o "$W/nv/bin/prog" "$W/main.c" -L"$W/nv/lib64" -lfoo -lm 2>/dev/null
  # libc.so.6 and libm.so.6 are provided by neither fake image -> must be reported; libfoo.so is in the vendor -> must not be
  touch "$W/ns/lib64/libm.so.6"
  out=$(python3 -I "$RT/inspect/needed.py" "$W/nv" "$W/ns" "$W/needed.txt")
  has   "reports a missing library" "$out" "libc.so.6  <- 1 files: bin/prog"
  hasnt "a library the system image has is not missing" "$out" "libm.so.6  <-"
  hasnt "a library the vendor has is not missing" "$out" "libfoo.so  <-"
  has   "counts the ELF files" "$out" "ELF files checked: 2"
else
  skip "needed.py (no gcc / readelf)"
fi
finish
