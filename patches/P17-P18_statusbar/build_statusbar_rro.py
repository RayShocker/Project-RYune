#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Builds the RYune status bar overlay (patch P18), or the three test overlays of the bench that led to it.

  build_statusbar_rro.py final OUTDIR TEMPLATE_APK
      OUTDIR/RYuneStatusBar-unsigned.apk: a STATIC overlay (package org.ryune.statusbar.overlay, target "android", priority 1)
  build_statusbar_rro.py bench OUTDIR TEMPLATE_APK
      OUTDIR/RYuneSB_a-unsigned.apk, _b, _c: three MUTABLE overlays (org.ryune.sb.a/b/c) that can be switched with
      `cmd overlay enable|disable --user 0 PACKAGE` without flashing again (see statusbar_bench.bat)

TEMPLATE_APK is the S20's own framework overlay, /product/overlay/framework-res__auto_generated_rro_product.apk
(`G980FXXSNHYB1`, sha256 76cf1144c52854f0991c0e9b7b760b42231e09fd6abe7d5b31e36f29d39d8ce3), the file that patch P17 removes.
Only its binary manifest is used, with the package name replaced; so no Samsung resource ends up in the result.
The APKs are unsigned. Align and sign them with zipalign and apksigner from the Android SDK build-tools (the commands are
printed at the end). resources.arsc and AndroidManifest.xml are the same byte for byte on every run.

Where the numbers come from (P18):
  * the three paddings are the S10 vendor overlay's pixel values on the panel's native 1440 x 3040 grid, written in
    millimetres (px * 25.4 / 554.181, the panel's xdpi) so that they follow the display size the way Android computes it;
  * the hole is 58 dp wide and 42.57 dp high at the right edge of a screen that is 411.43 dp wide at every resolution;
  * the cutout text says @left for the geometry (it stays on the screen at every resolution) and has @right as its first
    and last word, because Samsung's SystemUI decides on which side the hole is by reading the text.
"""
import os, struct, sys, zipfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import rrolib

XDPI = 554.181                      # xdpi of the S10 panel ("density 560 (554.181 x 551.542)" in dumpsys display)
UNIT_MM, RADIX_8P15 = 5, 2
TEMPLATE_PACKAGE = 'android.auto_generated_rro_product__'
FINAL_PACKAGE = 'org.ryune.statusbar.overlay'

HOLE = 'M 353.42857142857144,0 H 411.42857142857144 V 42.57142857142857 H 353.42857142857144 V 0 Z'
HOLE_PX, SIDE_PX, TOP_PX, CORNER_PX, W_PX = 203, 36, 33, 88, 1440     # 58 dp at the 1440 grid; the S10 vendor's three values

# The text of the final overlay. See the module text above for what each marker does.
FINAL_SPEC = '@right @cutout ' + HOLE + ' @dp @left @cutout @right'
FINAL_PX = {'status_bar_camera_side_padding': SIDE_PX, 'status_bar_camera_top_margin': TOP_PX,
            'status_bar_indicator_corner_padding': CORNER_PX}

VARIANTS = {
    # a: what became the final overlay (so it can be tried before it is made permanent)
    'a': dict(spec=FINAL_SPEC, px=FINAL_PX),
    # b: the geometry of the first static try (anchored on the left, no @right marker) with paddings chosen so that Samsung's
    #    own formula for a hole on the LEFT would give the S10 numbers (a negative side padding)
    'b': dict(spec=HOLE + ' @dp @left',
              px={'status_bar_camera_side_padding': CORNER_PX - W_PX, 'status_bar_camera_top_margin': TOP_PX,
                  'status_bar_indicator_corner_padding': HOLE_PX + SIDE_PX}),
    # c: no cutout at all and a symmetric padding that clears the hole (the fallback)
    'c': dict(spec='',
              px={'status_bar_camera_side_padding': SIDE_PX, 'status_bar_camera_top_margin': TOP_PX,
                  'status_bar_indicator_corner_padding': HOLE_PX + SIDE_PX}),
}


def mm_data(px):
    """(Res_value data, mm) of a dimension that is `px` pixels of the native grid, as millimetres (8p15 fixed point)."""
    mm = px * 25.4 / XDPI
    m = round(mm * (1 << 15))
    if not (-(1 << 23) <= m < (1 << 23)) or m == 0:
        raise ValueError('%r px does not fit a 24-bit mantissa' % px)
    return ((m & 0xffffff) << 8) | (RADIX_8P15 << 4) | UNIT_MM, mm


def table(package, spec, px):
    """The resources.arsc content: three dimens (sorted by name, as aapt2 does) and the cutout string."""
    names = sorted(px)
    dimen = {i: (n, ('simple', ('v', 0x05, mm_data(px[n])[0]))) for i, n in enumerate(names)}
    return {'package': package, 'id': 0x7f, 'gutf8': True, 'tutf8': False, 'kutf8': True, 'last_public': (0, 0),
            'keys': names + ['config_mainBuiltInDisplayCutout'],
            'types': [{'name': 'dimen', 'id': 1, 'count': len(dimen), 'entries': dimen},
                      {'name': 'string', 'id': 2, 'count': 1,
                       'entries': {0: ('config_mainBuiltInDisplayCutout', ('simple', ('str', spec)))}}]}


# ------------------------------------------------------------------ the binary manifest
def replace_package(axml, old, new):
    """Replaces the package name in a binary AndroidManifest.xml. Refuses unless the name is there exactly once and the
    string pool survives a read and write unchanged (so nothing else in the manifest can move)."""
    if len(axml) < 8 or struct.unpack_from('<HH', axml, 0) != (0x0003, 8):
        raise ValueError('not a binary manifest')
    strings, psize, utf8 = rrolib.read_pool(axml, 8)
    if strings.count(old) != 1:
        raise ValueError('package name %r not found exactly once in the manifest' % old)
    if rrolib.write_pool(strings, utf8) != axml[8:8 + psize]:
        raise ValueError('the string pool of the manifest is not written back identically; refusing to change it')
    pool = rrolib.write_pool([new if s == old else s for s in strings], utf8)
    body = pool + axml[8 + psize:]
    return struct.pack('<HHI', 0x0003, 8, 8 + len(body)) + body


def _overlay_attr(axml, strings):
    """-> list of the positions of the 20-byte attribute entries named isStatic in the <overlay> element"""
    off, found = 8 + rrolib.read_pool(axml, 8)[1], []
    while off < len(axml):
        t, hs, sz = struct.unpack_from('<HHI', axml, off)
        if sz < 8:
            raise ValueError('broken manifest chunk')
        if t == 0x0102:
            name, attr_start, attr_size, attr_count = struct.unpack_from('<iHHH', axml, off + 20)
            if strings[name] == 'overlay':
                a0 = off + 16 + attr_start
                for i in range(attr_count):
                    p = a0 + i * attr_size
                    if strings[struct.unpack_from('<i', axml, p + 4)[0]] == 'isStatic':
                        found.append(p)
        off += sz
    return found


def is_static(axml):
    """True when the <overlay> element of a binary manifest says android:isStatic=true"""
    strings = rrolib.read_pool(axml, 8)[0]
    pos = _overlay_attr(axml, strings)
    if len(pos) != 1:
        raise ValueError('isStatic attribute not found exactly once')
    dtype, data = axml[pos[0] + 15], struct.unpack_from('<I', axml, pos[0] + 16)[0]
    if dtype != 0x12:
        raise ValueError('isStatic is not a boolean')
    return data != 0


def clear_is_static(axml):
    """Sets android:isStatic of the <overlay> element to false. The attribute entry is 20 bytes: namespace, name, raw value
    (4 bytes each), then size (2), a zero byte, the data type (at +15, 0x12 = boolean) and the data (at +16, 0xffffffff = true)."""
    strings = rrolib.read_pool(axml, 8)[0]
    pos = _overlay_attr(axml, strings)
    if len(pos) != 1:
        raise ValueError('isStatic attribute not found exactly once')
    p = pos[0]
    if axml[p + 15] != 0x12 or struct.unpack_from('<I', axml, p + 16)[0] != 0xffffffff:
        raise ValueError('isStatic is not a true boolean')
    out = bytearray(axml)
    struct.pack_into('<I', out, p + 16, 0)
    return bytes(out)


# ------------------------------------------------------------------ building
def make_apk(dst, package, spec, px, manifest):
    arsc = rrolib.build_arsc(table(package, spec, px))
    with zipfile.ZipFile(dst, 'w') as z:
        for name, data, method in (('resources.arsc', arsc, zipfile.ZIP_STORED), ('AndroidManifest.xml', manifest, zipfile.ZIP_DEFLATED)):
            zi = zipfile.ZipInfo(name, (2009, 1, 1, 0, 0, 0))
            zi.compress_type = method
            zi.external_attr = 0o644 << 16
            z.writestr(zi, data)


def print_sign(dsts):
    print('sign (Android SDK build-tools; KEY.pk8 / CERT.x509.pem = your key):')
    for d in dsts:
        a, o = d.replace('-unsigned.apk', '-aligned.apk'), d.replace('-unsigned.apk', '.apk')
        print('   zipalign -p -f 4 %s %s' % (d, a))
        print('   apksigner sign --key KEY.pk8 --cert CERT.x509.pem --out %s %s' % (o, a))


def template_manifest(template):
    try:
        axml = zipfile.ZipFile(template).read('AndroidManifest.xml')
    except (OSError, KeyError, zipfile.BadZipFile) as e:
        raise ValueError('cannot read AndroidManifest.xml from %s (%s)' % (template, e))
    if not is_static(axml):
        raise ValueError('the template overlay is not static; it is not the S20 product overlay')
    return axml


def build_final(outdir, template):
    os.makedirs(outdir, exist_ok=True)
    manifest = replace_package(template_manifest(template), TEMPLATE_PACKAGE, FINAL_PACKAGE)
    dst = os.path.join(outdir, 'RYuneStatusBar-unsigned.apk')
    make_apk(dst, FINAL_PACKAGE, FINAL_SPEC, FINAL_PX, manifest)
    print('final  %s  %d bytes  (static)' % (FINAL_PACKAGE, os.path.getsize(dst)))
    print('   spec: %r' % FINAL_SPEC)
    for n in sorted(FINAL_PX):
        data, mm = mm_data(FINAL_PX[n])
        print('   %-38s %4d px -> %.4f mm (data 0x%08x)' % (n, FINAL_PX[n], mm, data))
    print_sign([dst])


def build_bench(outdir, template):
    os.makedirs(outdir, exist_ok=True)
    base = clear_is_static(template_manifest(template))
    dsts = []
    for v, cfg in sorted(VARIANTS.items()):
        pkg = 'org.ryune.sb.' + v
        dst = os.path.join(outdir, 'RYuneSB_%s-unsigned.apk' % v)
        make_apk(dst, pkg, cfg['spec'], cfg['px'], replace_package(base, TEMPLATE_PACKAGE, pkg))
        dsts.append(dst)
        print('variant %s  %s  %d bytes  (mutable)' % (v, pkg, os.path.getsize(dst)))
        print('   spec: %r' % cfg['spec'])
        for n in sorted(cfg['px']):
            data, mm = mm_data(cfg['px'][n])
            print('   %-38s %6d px -> %9.4f mm (data 0x%08x)' % (n, cfg['px'][n], mm, data))
    print_sign(dsts)


def main(argv):
    if len(argv) != 3 or argv[0] not in ('final', 'bench'):
        print(__doc__)
        return 2
    try:
        (build_final if argv[0] == 'final' else build_bench)(argv[1], argv[2])
    except (ValueError, OSError, SystemExit) as e:
        print('build_statusbar_rro: %s' % e, file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
