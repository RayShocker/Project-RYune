#!/usr/bin/env python3
"""Make synthetic Android resource files for the tests: mkarsc.py OUTDIR

Not real overlays, only files with the same binary layout (no Android tools needed). Writes into OUTDIR:

  a.apk, b.apk       two overlay-like APKs (AndroidManifest.xml + resources.arsc, UTF-8 string pools); SPEC_A and SPEC_B below
  a.arsc             the bare resources.arsc of a.apk
  a_utf16.arsc       the same table with UTF-16 string pools
  a_sparse.arsc      the same table with sparse entries
  a_offset16.arsc    the same table with 16-bit entry offsets
  a_compact.arsc     the same table with compact entries for the simple values
  a_cfg36.arsc       the same table with the old 36-byte ResTable_config
  a_unknown.arsc     the same table plus chunks of types that the reader does not know (inside the package and after it)
  a_manifest.xml     the bare binary AndroidManifest.xml of a.apk
  noarsc.apk         a zip without resources.arsc
  trunc.arsc         a.arsc cut in half
  junk.arsc          bytes that are not a resource table

Every variant of a.arsc must be read as exactly the same list of values.
"""
import io, os, struct, sys, zipfile

# --------------------------------------------------------------------------- what the tables hold
CUT_A = 'M 0,0 H -10 V 26 H 10 V 0 H 0 Z @dp'
CUT_B = 'M 0,0 H -58 V 42.5 H 0 V 0 Z @dp @right'
SPEC_A = [
    # (type, name, config or None, value)
    ('string',   'config_mainBuiltInDisplayCutout', None,             ('str', CUT_A)),
    ('string',   'config_mainBuiltInDisplayCutout', {'swdp': 600},    ('str', CUT_A)),
    ('bool',     'config_fillMainBuiltInDisplayCutout', None,         ('bool', True)),
    ('dimen',    'test_radius',        None,                          ('dp', 20)),
    ('integer',  'test_int',           None,                          ('int', -5)),
    ('integer',  'test_hex',           None,                          ('hex', 0x1f)),
    ('color',    'test_color',         None,                          ('color', 0xff112233)),
    ('fraction', 'test_fraction',      None,                          ('fraction', 0.5)),
    ('array',    'test_array',         None,                          ('array', [('int', 1), ('int', 2), ('int', 3)])),
    ('string',   'only_in_a',          None,                          ('str', 'héllo 日本')),
    ('string',   'long_text',          None,                          ('str', 'x' * 200)),
    ('dimen',    'test_height',        None,                          ('dp', 42.5)),
    ('style',    'test_style',         None,                          ('style', 0x01030000, [(0x01010098, ('int', 3))])),
    ('drawable', 'test_ref',           None,                          ('ref', 0x7f010001)),
    ('drawable', 'test_attr',          None,                          ('attr', 0x01010000)),
    ('dimen',    'test_float',         None,                          ('float', 1.5)),
]
SPEC_B = [r for r in SPEC_A if r[1] not in ('only_in_a',) and r[2] is None]
SPEC_B = [(t, n, c, ('str', CUT_B)) if n == 'config_mainBuiltInDisplayCutout' else
          (t, n, c, ('array', [('int', 1), ('int', 2), ('int', 4)])) if n == 'test_array' else
          (t, n, c, ('dp', 3.5)) if n == 'test_height' else (t, n, c, v) for t, n, c, v in SPEC_B]
SPEC_B.append(('string', 'only_in_b', None, ('str', 'only b')))


# --------------------------------------------------------------------------- string pools
def len8(n):
    return bytes([n]) if n < 0x80 else bytes([(n >> 8) | 0x80, n & 0xff])

def len16(n):
    return struct.pack('<H', n) if n < 0x8000 else struct.pack('<HH', (n >> 16) | 0x8000, n & 0xffff)

def pad4(b):
    return b + bytes((-len(b)) % 4)

def pool(strings, utf8):
    data, offs = bytearray(), []
    for s in strings:
        offs.append(len(data))
        if utf8:
            raw = s.encode('utf-8')
            data += len8(len(s.encode('utf-16le')) // 2) + len8(len(raw)) + raw + b'\0'
        else:
            u = s.encode('utf-16le')
            data += len16(len(u) // 2) + u + b'\0\0'
    data = pad4(bytes(data))
    start = 28 + 4 * len(strings)
    head = struct.pack('<HHIIIIII', 0x0001, 28, start + len(data), len(strings), 0, 0x100 if utf8 else 0, start, 0)
    return head + b''.join(struct.pack('<I', o) for o in offs) + data


# --------------------------------------------------------------------------- values
def dim_data(v, unit):
    for radix, frac in enumerate((0, 7, 15, 23)):
        m = round(v * (1 << frac))
        if -(1 << 23) <= m < (1 << 23) and m / (1 << frac) == v:
            break
    return ((m & 0xffffff) << 8) | (radix << 4) | unit

def value(v, vals):
    """-> (dataType, data); strings are added to the global value pool `vals` (a list)."""
    k = v[0]
    if k == 'str':
        if v[1] not in vals:
            vals.append(v[1])
        return 0x03, vals.index(v[1])
    if k == 'bool':     return 0x12, 0xffffffff if v[1] else 0
    if k == 'int':      return 0x10, v[1] & 0xffffffff
    if k == 'hex':      return 0x11, v[1]
    if k == 'color':    return 0x1c, v[1]
    if k == 'ref':      return 0x01, v[1]
    if k == 'attr':     return 0x02, v[1]
    if k == 'float':    return 0x04, struct.unpack('<I', struct.pack('<f', v[1]))[0]
    if k == 'dp':       return 0x05, dim_data(v[1], 1)
    if k == 'fraction': return 0x06, dim_data(v[1], 0)
    raise ValueError(k)

def entry(spec_value, key, vals, compact):
    k = spec_value[0]
    if k == 'array' or k == 'style':
        parent, items = (0, [(0x02000000 + i, x) for i, x in enumerate(spec_value[1])]) if k == 'array' else (spec_value[1], spec_value[2])
        out = struct.pack('<HHIII', 16, 0x0001, key, parent, len(items))
        for name, x in items:
            t, d = value(x, vals)
            out += struct.pack('<I', name) + struct.pack('<HBBI', 8, 0, t, d)
        return out
    t, d = value(spec_value, vals)
    if compact:
        return struct.pack('<HHI', key, 0x0008 | (t << 8), d)
    return struct.pack('<HHI', 8, 0, key) + struct.pack('<HBBI', 8, 0, t, d)


# --------------------------------------------------------------------------- chunks
def config(c, size):
    b = bytearray(size)
    struct.pack_into('<I', b, 0, size)
    c = c or {}
    if 'swdp' in c: struct.pack_into('<H', b, 30, c['swdp'])
    if 'density' in c: struct.pack_into('<H', b, 14, c['density'])
    if 'sdk' in c: struct.pack_into('<H', b, 24, c['sdk'])
    if 'lang' in c: b[8:10] = c['lang'].encode()
    return bytes(b)

def type_chunk(tid, cfg, ents, count, mode):
    """ents: {entry index: entry bytes}. mode: dense, sparse or offset16."""
    idxs = sorted(ents)
    body, offs = b'', {}
    for i in idxs:
        offs[i] = len(body)
        body += ents[i]
    if mode == 'sparse':
        flags, n = 0x01, len(idxs)
        table = b''.join(struct.pack('<HH', i, offs[i] // 4) for i in idxs)
    elif mode == 'offset16':
        flags, n = 0x02, count
        table = pad4(b''.join(struct.pack('<H', offs[i] // 4 if i in offs else 0xffff) for i in range(count)))
    else:
        flags, n = 0x00, count
        table = b''.join(struct.pack('<I', offs[i] if i in offs else 0xffffffff) for i in range(count))
    hsz = 20 + len(cfg)
    return struct.pack('<HHIBBHII', 0x0201, hsz, hsz + len(table) + len(body), tid, flags, 0, n, hsz + len(table)) + cfg + table + body

def build_arsc(spec, utf8=True, mode='dense', compact=False, cfg_size=64, unknown=False, pkg='com.example.rro'):
    vals, keys, tnames = [], [], []
    rows = {}                                            # type name -> {config key -> {entry name -> spec value}}
    order = {}                                           # type name -> [entry names]
    for t, n, c, v in spec:
        if t not in tnames: tnames.append(t)
        if n not in keys: keys.append(n)
        order.setdefault(t, [])
        if n not in order[t]: order[t].append(n)
        rows.setdefault(t, {}).setdefault(tuple(sorted((c or {}).items())), {})[n] = v
    chunks = b''
    for ti, t in enumerate(tnames):
        count = len(order[t])
        chunks += struct.pack('<HHIBBHI', 0x0202, 16, 16 + 4 * count, ti + 1, 0, 0, count) + bytes(4 * count)
        for ck, ents in rows[t].items():
            byidx = {order[t].index(n): entry(v, keys.index(n), vals, compact) for n, v in ents.items()}
            chunks += type_chunk(ti + 1, config(dict(ck), cfg_size), byidx, count, mode)
    tp, kp = pool(tnames, utf8), pool(keys, utf8)
    if unknown:                                          # an overlayable chunk, as new aapt2 writes them
        chunks = struct.pack('<HHI', 0x0204, 8 + 8, 16) + bytes(8) + chunks
    name = pkg.encode('utf-16le').ljust(256, b'\0')
    pk = struct.pack('<I', 0x7f) + name + struct.pack('<IIIII', 288, len(tnames), 288 + len(tp), len(keys), 0)
    package = struct.pack('<HHI', 0x0200, 288, 288 + len(tp) + len(kp) + len(chunks)) + pk + tp + kp + chunks
    gp = pool(vals, utf8)
    table = gp + package + (struct.pack('<HHI', 0x0999, 8 + 4, 12) + bytes(4) if unknown else b'')
    return struct.pack('<HHII', 0x0002, 12, 12 + len(table), 1) + table


# --------------------------------------------------------------------------- binary xml
def build_manifest(package, target, priority, static, utf8=False):
    A = 'http://schemas.android.com/apk/res/android'
    names = ['targetPackage', 'priority', 'isStatic']                      # these three are the "resource map" strings
    rest = ['android', A, 'manifest', 'package', 'overlay', package, target]
    strings = names + rest
    S = {s: i for i, s in enumerate(strings)}
    resmap_ids = [0x01010021, 0x0101001c, 0x0101055f]
    NONE = 0xffffffff
    def attr(ns, name, raw, dtype, data):
        return struct.pack('<IIIHBBI', ns, name, raw, 8, 0, dtype, data)
    def start(name, attrs):
        ext = struct.pack('<IIHHHHHH', NONE, S[name], 20, 20, len(attrs), 0, 0, 0)
        body = ext + b''.join(attrs)
        return struct.pack('<HHIII', 0x0102, 16, 16 + len(body), 1, NONE) + body
    def end(name):
        return struct.pack('<HHIII', 0x0103, 16, 24, 1, NONE) + struct.pack('<II', NONE, S[name])
    ns_start = struct.pack('<HHIII', 0x0100, 16, 24, 1, NONE) + struct.pack('<II', S['android'], S[A])
    ns_end = struct.pack('<HHIII', 0x0101, 16, 24, 1, NONE) + struct.pack('<II', S['android'], S[A])
    ov_attrs = [attr(S[A], S['targetPackage'], S[target], 0x03, S[target]),
                attr(S[A], S['priority'], NONE, 0x10, priority),
                attr(S[A], S['isStatic'], NONE, 0x12, 0xffffffff if static else 0)]
    nodes = (ns_start + start('manifest', [attr(NONE, S['package'], S[package], 0x03, S[package])]) + start('overlay', ov_attrs)
             + end('overlay') + end('manifest') + ns_end)
    resmap = struct.pack('<HHI', 0x0180, 8, 8 + 4 * len(resmap_ids)) + b''.join(struct.pack('<I', i) for i in resmap_ids)
    body = pool(strings, utf8) + resmap + nodes
    return struct.pack('<HHI', 0x0003, 8, 8 + len(body)) + body


def apk(path, arsc, manifest, with_arsc=True):
    with zipfile.ZipFile(path, 'w', zipfile.ZIP_STORED) as z:
        z.writestr('AndroidManifest.xml', manifest)
        if with_arsc:
            z.writestr('resources.arsc', arsc)
        z.writestr('META-INF/MANIFEST.MF', 'Manifest-Version: 1.0\r\n')


if __name__ == '__main__':
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    w = lambda name, data: open(os.path.join(out, name), 'wb').write(data)
    a = build_arsc(SPEC_A)
    ma = build_manifest('com.example.rro.a', 'android', 1, True)
    mb = build_manifest('com.example.rro.b', 'android', 3, False)
    apk(os.path.join(out, 'a.apk'), a, ma)
    apk(os.path.join(out, 'b.apk'), build_arsc(SPEC_B), mb)
    apk(os.path.join(out, 'noarsc.apk'), a, ma, with_arsc=False)
    w('a.arsc', a)
    w('a_utf16.arsc', build_arsc(SPEC_A, utf8=False))
    w('a_sparse.arsc', build_arsc(SPEC_A, mode='sparse'))
    w('a_offset16.arsc', build_arsc(SPEC_A, mode='offset16'))
    w('a_compact.arsc', build_arsc(SPEC_A, compact=True))
    w('a_cfg36.arsc', build_arsc(SPEC_A, cfg_size=36))
    w('a_unknown.arsc', build_arsc(SPEC_A, unknown=True))
    w('a_manifest.xml', ma)
    w('trunc.arsc', a[:len(a) // 2])
    w('junk.arsc', bytes(range(256)) * 4)
