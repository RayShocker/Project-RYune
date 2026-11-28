#!/bin/bash
# tools/apk/: rrolib (resource table reader / writer), apkv2 and sign_apk (APK signing), and patches/P17-P18_statusbar/build_statusbar_rro.py (P18).
# Synthetic data only: fixtures from mkarsc.py, a throw-away key made here. No Android tools and no phone needed (openssl is).
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
need python3 openssl unzip
O=$RT/apk; SB=$RP/P17-P18_statusbar
D=$W/f; python3 -I "$HERE/mkarsc.py" "$D"
K=$W/k.pem; C=$W/c.pem
openssl req -x509 -newkey rsa:2048 -nodes -keyout "$K" -out "$C" -days 3650 -subj /CN=test >/dev/null 2>&1
K2=$W/k2.pem; C2=$W/c2.pem
openssl req -x509 -newkey rsa:2048 -nodes -keyout "$K2" -out "$C2" -days 3650 -subj /CN=other >/dev/null 2>&1
dump() { python3 -I "$RT/apk/arsc_dump.py" "$@"; }
py() { python3 -I - "$@"; }

echo "-- rrolib: read, then write again, gives the same bytes"
out=$(py "$HERE" "$O" <<'EOF'
import sys
sys.path[:0] = sys.argv[1:3]
import mkarsc, rrolib
spec = [r for r in mkarsc.SPEC_A if r[2] is None]          # default configuration only: what an overlay has
for utf8 in (True, False):
    a = mkarsc.build_arsc(spec, utf8=utf8)
    t = rrolib.read_raw(a)
    assert rrolib.build_arsc(t, rrolib.global_pool(a)) == a, utf8
    print('roundtrip', 'utf8' if utf8 else 'utf16', 'ok', len(a))
t = rrolib.read_raw(mkarsc.build_arsc(spec))
names = [n for ty in t['types'] for n, _ in ty['entries'].values()]
print('names', len(names))
print('cutout', [e for ty in t['types'] for n, e in ty['entries'].values() if n == 'config_mainBuiltInDisplayCutout'][0][1][1])
EOF
)
has "UTF-8 pools round trip"   "$out" "roundtrip utf8 ok"
has "UTF-16 pools round trip"  "$out" "roundtrip utf16 ok"
has "the reader finds the values" "$out" "names 15"
has "a string value is read as text" "$out" "cutout M 0,0 H -10 V 26 H 10 V 0 H 0 Z @dp"
echo "-- rrolib: whatever it does not understand is refused, never half read"
for v in a a_sparse a_offset16 a_compact a_cfg36; do
  out=$(py "$HERE" "$O" "$D/$v.arsc" <<'EOF' 2>&1
import sys
sys.path[:0] = sys.argv[1:3]
import rrolib
try:
    rrolib.read_raw(open(sys.argv[3], 'rb').read()); print('ACCEPTED')
except ValueError as e:
    print('refused:', e)
EOF
)
  case $v in a_cfg36) has "$v.arsc is refused (old config size)" "$out" "refused:";; *) has "$v.arsc is refused" "$out" "refused:";; esac
done
out=$(py "$HERE" "$O" "$D/junk.arsc" <<'EOF' 2>&1
import sys
sys.path[:0] = sys.argv[1:3]
import rrolib
try: rrolib.read_raw(open(sys.argv[3], 'rb').read()); print('ACCEPTED')
except ValueError as e: print('refused:', e)
EOF
)
has "junk is refused" "$out" "refused: not a resource table"

echo "-- apkv2 and sign_apk"
py "$HERE" "$D" <<'EOF'
import sys, zipfile
sys.path.insert(0, sys.argv[1])
import mkarsc
mkarsc.apk(sys.argv[2] + '/plain.zip', mkarsc.build_arsc([r for r in mkarsc.SPEC_A if r[2] is None]), mkarsc.build_manifest('com.example.p', 'android', 1, True))
with zipfile.ZipFile(sys.argv[2] + '/plain_nometa.zip', 'w') as z:                      # sign_apk wants a zip without META-INF
    z.writestr('AndroidManifest.xml', b'x'); z.writestr('resources.arsc', b'y' * 3000)
EOF
SG=$W/signed.apk
python3 -I "$O/sign_apk.py" "$D/plain_nometa.zip" "$SG" "$K" "$C"; rc=$?
eq  "sign_apk exits 0" "$rc" 0
out=$(python3 -I "$O/apkv2.py" verify "$SG" 2>&1); rc=$?
eq  "the v2 signature of the result verifies" "$rc" 0
has "verify says OK" "$out" "v2 signature OK (1 signer)"
names=$(unzip -Z1 "$SG" | sort | tr '\n' ' ')
eq  "entries: the two files and the v1 signature" "$names" "AndroidManifest.xml META-INF/CERT.RSA META-INF/CERT.SF META-INF/MANIFEST.MF resources.arsc "
mkdir "$W/x"; (cd "$W/x" && unzip -q "$SG")
check "v1: the signature file is signed by the key" openssl smime -verify -inform DER -binary -noverify -in "$W/x/META-INF/CERT.RSA" -content "$W/x/META-INF/CERT.SF" -out /dev/null
has "v1: the signature file says it also has a v2 signature" "$(cat "$W/x/META-INF/CERT.SF")" "X-Android-APK-Signed: 2"
py "$W/x" <<'EOF' && ok || bad "v1: the digests in MANIFEST.MF match the files"
import base64, hashlib, sys
d = sys.argv[1]
mf = open(d + '/META-INF/MANIFEST.MF', newline='').read()      # keep the \r\n line ends
for name in ('AndroidManifest.xml', 'resources.arsc'):
    want = base64.b64encode(hashlib.sha256(open(d + '/' + name, 'rb').read()).digest()).decode()
    assert 'Name: %s\r\nSHA-256-Digest: %s\r\n' % (name, want) in mf, name
sf = open(d + '/META-INF/CERT.SF', newline='').read()
assert 'SHA-256-Digest-Manifest: ' + base64.b64encode(hashlib.sha256(mf.encode()).digest()).decode() in sf
EOF
# a changed byte anywhere in the file must break it
cp "$SG" "$W/tamper.apk"; printf 'Z' | dd of="$W/tamper.apk" bs=1 seek=100 conv=notrunc 2>/dev/null
out=$(python3 -I "$O/apkv2.py" verify "$W/tamper.apk" 2>&1); rc=$?
eq  "a changed byte fails verification (exit 1)" "$rc" 1
has "... with a one-line message" "$out" "apkv2: "
hasnt "... and no traceback" "$out" "Traceback"
# the signature of another key does not verify with this certificate: swap the certificate block by re-signing with key 2
python3 -I "$O/sign_apk.py" "$D/plain_nometa.zip" "$W/signed2.apk" "$K2" "$C2"
differ "another key gives another file" "$SG" "$W/signed2.apk"
python3 -I "$O/apkv2.py" verify "$W/signed2.apk" >/dev/null 2>&1; eq "the other file verifies as well" "$?" 0
refuse "verify without a signing block is refused" python3 -I "$O/apkv2.py" verify "$D/plain_nometa.zip"
refuse "signing a file that is already signed is refused" python3 -I "$O/apkv2.py" sign "$SG" "$W/twice.apk" "$K" "$C"
refuse "sign_apk refuses an input that has META-INF entries" python3 -I "$O/sign_apk.py" "$D/plain.zip" "$W/m.apk" "$K" "$C"
refuse "apkv2 with no arguments is a usage error" python3 -I "$O/apkv2.py"
python3 -I "$O/sign_apk.py" "$D/plain_nometa.zip" "$W/auto.apk" >/dev/null 2>&1
check "without a key, sign_apk makes one next to the output" test -s "$W/auto.apk.key.pem" -a -s "$W/auto.apk.cert.pem"
python3 -I "$O/apkv2.py" verify "$W/auto.apk" >/dev/null 2>&1; eq "... and the result verifies" "$?" 0

echo "-- build_statusbar_rro.py: the templates"
py "$HERE" "$D" <<'EOF'
import sys, zipfile
sys.path.insert(0, sys.argv[1])
import mkarsc
d = sys.argv[2]
def tpl(name, manifest):
    with zipfile.ZipFile(d + '/' + name, 'w') as z:
        z.writestr('AndroidManifest.xml', manifest); z.writestr('resources.arsc', b'ignored')
tpl('tpl.apk', mkarsc.build_manifest('android.auto_generated_rro_product__', 'android', 1, True))
tpl('tpl_mutable.apk', mkarsc.build_manifest('android.auto_generated_rro_product__', 'android', 1, False))
tpl('tpl_other.apk', mkarsc.build_manifest('com.example.other', 'android', 1, True))
open(d + '/tpl_notzip.apk', 'w').write('not a zip')
EOF
B=$SB/build_statusbar_rro.py
bld() { python3 -I "$B" "$@"; }

out=$(bld final "$W/o1" "$D/tpl.apk" "$K" "$C" 2>&1); rc=$?
eq  "final: exits 0" "$rc" 0
has "final: says what it made" "$out" "final  org.ryune.statusbar.overlay"
F=$W/o1/RYuneStatusBar.apk
check "final: the APK is there" test -s "$F"
python3 -I "$O/apkv2.py" verify "$F" >/dev/null 2>&1; eq "final: it is signed (v2)" "$?" 0
check "final: no unsigned leftover" test ! -e "$F.unsigned.zip"
rows=$(dump "$F")
has "final: package"      "$rows" "# packages: org.ryune.statusbar.overlay (id 0x7f)"
has "final: side padding 1.65 mm (36 px at 554.181 dpi)"  "$rows" "dimen/status_bar_camera_side_padding  [default]  = 1.649994mm"
has "final: top margin 1.5125 mm (33 px)"                  "$rows" "dimen/status_bar_camera_top_margin  [default]  = 1.512512mm"
has "final: corner padding 4.0333 mm (88 px)"              "$rows" "dimen/status_bar_indicator_corner_padding  [default]  = 4.033325mm"
has "final: the cutout text, byte for byte" "$rows" 'string/config_mainBuiltInDisplayCutout  [default]  = "@right @cutout M 353.42857142857144,0 H 411.42857142857144 V 42.57142857142857 H 353.42857142857144 V 0 Z @dp @left @cutout @right"'
eq  "final: nothing else in the table (package line + 4 values)" "$(printf '%s\n' "$rows" | wc -l)" 5
man=$(dump --manifest "$F")
has "final: manifest package"   "$man" 'package="org.ryune.statusbar.overlay"'
has "final: targets android"    "$man" 'android:targetPackage="android"'
has "final: priority 1 and static" "$man" "android:priority=1 android:isStatic=true"
# the resource table is the very one that was flashed on the phone (sha256 of resources.arsc inside RYuneStatusBar.apk of v15c)
unzip -p "$F" resources.arsc > "$W/final.arsc"
eq  "final: resources.arsc is byte for byte the one that ran on the phone" "$(sha256sum < "$W/final.arsc" | cut -d' ' -f1)" 4145d6c53c18837fd1503a414a0e2385822217021ac17b47578f3ee9e9a22dcf
eq  "final: the table is 1012 bytes" "$(stat -c %s "$W/final.arsc")" 1012
# same key -> the same APK; another key -> another APK with the same contents
bld final "$W/o2" "$D/tpl.apk" "$K" "$C" >/dev/null 2>&1
unzip -p "$W/o2/RYuneStatusBar.apk" resources.arsc | cmp -s - "$W/final.arsc" && ok || bad "final: a second run gives the same resources.arsc"
bld final "$W/o3" "$D/tpl.apk" "$K2" "$C2" >/dev/null 2>&1
differ "final: another key gives another APK" "$F" "$W/o3/RYuneStatusBar.apk"
unzip -p "$W/o3/RYuneStatusBar.apk" resources.arsc | cmp -s - "$W/final.arsc" && ok || bad "final: ... with the same resources.arsc"
unzip -p "$W/o3/RYuneStatusBar.apk" AndroidManifest.xml | cmp -s - <(unzip -p "$F" AndroidManifest.xml) && ok || bad "final: ... and the same manifest"
bld final "$W/o4" "$D/tpl.apk" >/dev/null 2>&1; rc=$?
eq  "final: without a key it makes its own" "$rc" 0
check "final: ... next to the APK" test -s "$W/o4/RYuneStatusBar.apk.key.pem"
# the manifest is the template's, with only the package name changed
py "$HERE" "$O" "$D/tpl.apk" "$F" <<'EOF' && ok || bad "final: manifest = template manifest with only the package name changed"
import sys, zipfile
sys.path[:0] = sys.argv[1:3]
import rrolib
a = zipfile.ZipFile(sys.argv[3]).read('AndroidManifest.xml'); b = zipfile.ZipFile(sys.argv[4]).read('AndroidManifest.xml')
sa, _, _ = rrolib.read_pool(a, 8); sb, _, _ = rrolib.read_pool(b, 8)
assert [s for s in sa if s != 'android.auto_generated_rro_product__'] == [s for s in sb if s != 'org.ryune.statusbar.overlay']
assert len(sa) == len(sb) and 'org.ryune.statusbar.overlay' in sb and 'android.auto_generated_rro_product__' not in sb
EOF

echo "-- build_statusbar_rro.py: what the numbers mean"
py "$SB" >/dev/null <<'EOF'
import sys
sys.path.insert(0, sys.argv[1])
import build_statusbar_rro as B
spec = B.FINAL_SPEC.split()
# the markers: @right first and last (Samsung's SystemUI reads the side from the text), @left once for the geometry, @dp once
assert spec[0] == '@right' and spec[-1] == '@right', spec
assert spec.count('@left') == 1 and spec.count('@dp') == 1 and spec.count('@cutout') == 2
assert spec.index('@left') < spec.index('@cutout', spec.index('@left')), 'the geometry is flushed by the second @cutout'
# the hole as the framework computes it: dp * density, from the left edge. Measured with dumpsys window (baseCutout).
hole = [353.42857142857144, 411.42857142857144]
for name, width_px, density, want in (('WQHD+', 1440, 3.5, (1237, 1440)), ('FHD+', 1080, 2.625, (928, 1080)), ('HD+', 720, 1.75, (619, 720))):
    l, r = (int(v * density + 0.5) for v in hole)         # rounded half up: 618.5 is 619 at HD+
    assert (l, r) == want, (name, l, r)
    assert r == width_px, name                      # the right edge of the hole is the right edge of the screen at every size
    print('hole', name, l, r)
# the paddings: millimetres that come out as the S10 vendor's pixel values at the panel's own xdpi
for name, px in B.FINAL_PX.items():
    data, mm = B.mm_data(px)
    assert abs(mm * B.XDPI / 25.4 - px) < 0.02, (name, mm)
    assert data & 0xf == 5 and (data >> 4) & 0xf == 2                 # unit mm, radix 8p15
print('paddings', {k: round(B.mm_data(v)[1], 4) for k, v in B.FINAL_PX.items()})
# the three bench variants
a, b, c = (B.VARIANTS[v] for v in 'abc')
assert a['spec'] == B.FINAL_SPEC and a['px'] == B.FINAL_PX
assert '@right' not in b['spec'].split() and b['px']['status_bar_camera_side_padding'] < 0
assert c['spec'] == ''
print('variants ok')
EOF
rc=$?; eq "the final text, the three hole positions and the padding units are as documented" "$rc" 0

echo "-- build_statusbar_rro.py: the bench"
out=$(bld bench "$W/b1" "$D/tpl.apk" "$K" "$C" 2>&1); rc=$?
eq  "bench: exits 0" "$rc" 0
for v in a b c; do
  f=$W/b1/RYuneSB_$v.apk
  check "bench $v: APK is there" test -s "$f"
  python3 -I "$O/apkv2.py" verify "$f" >/dev/null 2>&1; eq "bench $v: signed" "$?" 0
  man=$(dump --manifest "$f")
  has "bench $v: package"  "$man" "package=\"org.ryune.sb.$v\""
  has "bench $v: MUTABLE (isStatic false), so cmd overlay can switch it" "$man" "android:isStatic=false"
done
has "bench a: final text" "$(dump "$W/b1/RYuneSB_a.apk")" "= \"$(python3 -I -c "import sys; sys.path.insert(0,'$SB'); import build_statusbar_rro as B; print(B.FINAL_SPEC)")\""
has "bench b: a negative side padding" "$(dump "$W/b1/RYuneSB_b.apk")" "dimen/status_bar_camera_side_padding  [default]  = -"
has "bench c: no cutout text" "$(dump "$W/b1/RYuneSB_c.apk")" 'string/config_mainBuiltInDisplayCutout  [default]  = ""'
py "$O" "$W/b1/RYuneSB_a.apk" "$F" <<'EOF' && ok || bad "bench a has the table of the final overlay except for the package name"
import sys, zipfile
sys.path.insert(0, sys.argv[1])
import rrolib
ta = rrolib.read_raw(zipfile.ZipFile(sys.argv[2]).read('resources.arsc')); tf = rrolib.read_raw(zipfile.ZipFile(sys.argv[3]).read('resources.arsc'))
ta['package'] = tf['package'] = 'x'
assert ta == tf
EOF
# the static flag helpers, on the synthetic manifest
py "$HERE" "$SB" <<'EOF' && ok || bad "is_static / clear_is_static / replace_package behave"
import sys
sys.path[:0] = sys.argv[1:3]
import mkarsc, build_statusbar_rro as B
m = mkarsc.build_manifest('android.auto_generated_rro_product__', 'android', 1, True)
assert B.is_static(m) is True
m2 = B.clear_is_static(m)
assert B.is_static(m2) is False and len(m2) == len(m)
diff = [i for i, (x, y) in enumerate(zip(m, m2)) if x != y]
assert len(diff) == 4, diff                                         # only the four data bytes of isStatic changed (ff ff ff ff -> 0)
try: B.clear_is_static(m2); raise SystemExit('cleared twice')
except ValueError: pass
try: B.replace_package(m, 'no.such.package', 'x'); raise SystemExit('replaced a name that is not there')
except ValueError: pass
try: B.replace_package(b'not a manifest at all', 'a', 'b'); raise SystemExit('accepted junk')
except ValueError: pass
r = B.replace_package(m, 'android.auto_generated_rro_product__', 'a.b')
assert B.is_static(r) and r != m and len(r) < len(m)
EOF

echo "-- build_statusbar_rro.py: refusals"
for t in tpl_mutable tpl_other tpl_notzip; do
  msg=$(bld final "$W/r_$t" "$D/$t.apk" "$K" "$C" 2>&1 >/dev/null); rc=$?
  eq    "$t: exit code 1" "$rc" 1
  has   "$t: a one-line message" "$msg" "build_statusbar_rro: "
  hasnt "$t: no traceback" "$msg" "Traceback"
  check "$t: no APK written" test ! -e "$W/r_$t/RYuneStatusBar.apk"
done
msg=$(bld bench "$W/r_b" "$D/tpl_mutable.apk" "$K" "$C" 2>&1 >/dev/null); rc=$?
eq  "bench with a template that is not static: refused" "$rc" 1
for args in "" "final" "final $W/x" "final $W/x $D/tpl.apk $K" "nonsense $W/x $D/tpl.apk" "bench $W/x $D/tpl.apk $K"; do
  bld $args >/dev/null 2>&1; eq "usage error (exit 2) for: ${args:-no arguments}" "$?" 2
done
check "--help-like call prints the usage" bash -c "python3 -I '$B' 2>&1 | grep -q 'build_statusbar_rro.py final OUTDIR'"
finish
