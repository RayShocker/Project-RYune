#!/usr/bin/env python3
"""Read the resource table and the manifest of an Android APK (for example a runtime resource overlay) without any Android tools.
Only reads; nothing is written.

  arsc_dump.py FILE                 one line per resource value:  type/name  [config]  = value
  arsc_dump.py --find TEXT FILE     only the lines that contain TEXT (in the name or in the value)
  arsc_dump.py --diff A B           compare two files by (type, name, config): only in A, only in B, different values, same
  arsc_dump.py --manifest FILE      the binary AndroidManifest.xml as an indented tree (an overlay shows its target and priority here)

FILE is an .apk (its resources.arsc / AndroidManifest.xml are read) or a bare resources.arsc / binary xml file.
Written from the public layout of the format (frameworks/base/libs/androidfw/include/androidfw/ResourceTypes.h). It handles UTF-8 and UTF-16
string pools, sparse and compact entries, bags (arrays, styles) and skips chunk types it does not know. Tested on synthetic files made by
tests/build/mkarsc.py; if a real file makes it stop, the message says where.
"""
import struct
import sys
import zipfile

U16 = struct.Struct('<H')
U32 = struct.Struct('<I')


class FormatError(Exception):
    pass


def u16(b, p):
    if p < 0 or p + 2 > len(b):
        raise FormatError('read past the end of the data at 0x%x' % p)
    return U16.unpack_from(b, p)[0]


def u32(b, p):
    if p < 0 or p + 4 > len(b):
        raise FormatError('read past the end of the data at 0x%x' % p)
    return U32.unpack_from(b, p)[0]


# ------------------------------------------------------------------ string pool
def parse_pool(b, off):
    """-> (list of strings, chunk size). b[off:] is a RES_STRING_POOL chunk."""
    if u16(b, off) != 0x0001:
        raise FormatError('expected a string pool at 0x%x, found chunk type 0x%x' % (off, u16(b, off)))
    hsz, size = u16(b, off + 2), u32(b, off + 4)
    count, _styles, flags, strings_start = u32(b, off + 8), u32(b, off + 12), u32(b, off + 16), u32(b, off + 20)
    if off + size > len(b):
        raise FormatError('string pool at 0x%x is larger than the file' % off)
    utf8 = bool(flags & 0x100)
    out = []
    for i in range(count):
        p = off + strings_start + u32(b, off + hsz + 4 * i)
        if utf8:
            _n, p = _len8(b, p)
            m, p = _len8(b, p)
            out.append(b[p:p + m].decode('utf-8', 'replace'))
        else:
            n, p = _len16(b, p)
            out.append(b[p:p + 2 * n].decode('utf-16le', 'replace'))
    return out, size


def _len8(b, p):
    n = b[p]
    if n & 0x80:
        return ((n & 0x7f) << 8) | b[p + 1], p + 2
    return n, p + 1


def _len16(b, p):
    n = u16(b, p)
    if n & 0x8000:
        return ((n & 0x7fff) << 16) | u16(b, p + 2), p + 4
    return n, p + 2


# ------------------------------------------------------------------ values
_RADIX = (0.00390625, 3.0517578125e-05, 1.1920928955078125e-07, 4.656612873077393e-10)
_DIM_UNITS = ('px', 'dp', 'sp', 'pt', 'in', 'mm')


def _num(x):
    s = ('%.6f' % x).rstrip('0').rstrip('.')
    return s if s not in ('', '-0') else '0'


def render_value(dtype, data, pool):
    if dtype == 0x00:
        return '@null' if data == 0 else '@empty'
    if dtype == 0x01:
        return '@0x%08x' % data
    if dtype == 0x02:
        return '?0x%08x' % data
    if dtype == 0x03:
        if data < len(pool):
            return '"' + pool[data].replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n') + '"'
        return '<string #%d missing from the pool>' % data
    if dtype == 0x04:
        return 'float ' + _num(struct.unpack('<f', U32.pack(data))[0])
    if dtype == 0x05:
        mant = struct.unpack('<i', U32.pack(data & 0xffffff00))[0]
        v = mant * _RADIX[(data >> 4) & 3]
        unit = data & 0xf
        return _num(v) + (_DIM_UNITS[unit] if unit < len(_DIM_UNITS) else '?unit%d' % unit)
    if dtype == 0x06:
        mant = struct.unpack('<i', U32.pack(data & 0xffffff00))[0]
        v = mant * _RADIX[(data >> 4) & 3] * 100
        return _num(v) + ('%p' if data & 0xf == 1 else '%')
    if dtype == 0x10:
        return str(struct.unpack('<i', U32.pack(data))[0])
    if dtype == 0x11:
        return '0x%x' % data
    if dtype == 0x12:
        return 'true' if data else 'false'
    if 0x1c <= dtype <= 0x1f:
        return '#%08x' % data
    return 'type=0x%02x data=0x%08x' % (dtype, data)


# ------------------------------------------------------------------ configuration
def config_text(cfg):
    """A short text for a ResTable_config; 'default' when everything is zero."""
    c = cfg + bytes(max(0, 40 - len(cfg)))
    parts = []
    mcc, mnc = u16(c, 4), u16(c, 6)
    lang, country = c[8:10], c[10:12]
    orient, touch, density = c[12], c[13], u16(c, 14)
    kbd, nav, inflags = c[16], c[17], c[18]
    sw, sh, sdk = u16(c, 20), u16(c, 22), u16(c, 24)
    layout, ui, swdp, wdp, hdp = c[28], c[29], u16(c, 30), u16(c, 32), u16(c, 34)
    for name, val in (('mcc', mcc), ('mnc', mnc), ('orient', orient), ('touch', touch), ('density', density), ('kbd', kbd), ('nav', nav),
                      ('inputflags', inflags), ('w', sw), ('h', sh), ('sdk', sdk), ('layout', layout), ('ui', ui),
                      ('swdp', swdp), ('wdp', wdp), ('hdp', hdp)):
        if val:
            parts.append('%s=%d' % (name, val))
    if lang != b'\0\0':
        parts.insert(0, 'lang=' + lang.decode('latin-1').rstrip('\0') + ('-r' + country.decode('latin-1').rstrip('\0') if country != b'\0\0' else ''))
    if any(c[36:]):
        parts.append('more=' + c[36:].hex().rstrip('0'))
    return ','.join(parts) if parts else 'default'


# ------------------------------------------------------------------ resource table
class Table:
    def __init__(self):
        self.values = []          # global value pool
        self.packages = []        # list of dicts
        self.rows = {}            # (type name, entry name, config text) -> rendered value
        self.order = []           # keys in file order


def parse_table(b):
    if len(b) < 12 or u16(b, 0) != 0x0002:
        raise FormatError('not a resource table (first chunk type 0x%x, expected 0x2)' % (u16(b, 0) if len(b) >= 2 else 0))
    hsz, size = u16(b, 2), u32(b, 4)
    end = min(size, len(b))
    t = Table()
    p = hsz
    pending = []
    while p + 8 <= end:
        ctype, csize = u16(b, p), u32(b, p + 4)
        if csize < 8 or p + csize > end:
            raise FormatError('chunk at 0x%x has a bad size (%d)' % (p, csize))
        if ctype == 0x0001 and not t.values:
            t.values, _ = parse_pool(b, p)
        elif ctype == 0x0200:
            pending.append((p, csize))
        p += csize
    for p, csize in pending:
        _parse_package(b, p, csize, t)
    return t


def _parse_package(b, off, size, t):
    hsz = u16(b, off + 2)
    pid = u32(b, off + 8)
    name = b[off + 12:off + 12 + 256].decode('utf-16le', 'replace').split('\0')[0]
    type_off, key_off = u32(b, off + 268), u32(b, off + 276)
    types, _ = parse_pool(b, off + type_off)
    keys, _ = parse_pool(b, off + key_off)
    t.packages.append({'id': pid, 'name': name})
    p = off + hsz
    end = off + size
    while p + 8 <= end:
        ctype, csize = u16(b, p), u32(b, p + 4)
        if csize < 8 or p + csize > end:
            raise FormatError('chunk at 0x%x has a bad size (%d)' % (p, csize))
        if ctype == 0x0201:
            _parse_type(b, p, csize, pid, types, keys, t)
        p += csize


def _parse_type(b, off, size, pid, types, keys, t):
    hsz = u16(b, off + 2)
    tid, flags = b[off + 8], b[off + 9]
    count, estart = u32(b, off + 12), u32(b, off + 16)
    cfg_size = u32(b, off + 20)
    cfg = bytes(b[off + 20:off + 20 + max(cfg_size, 4)])
    ctext = config_text(cfg)
    tname = types[tid - 1] if 0 < tid <= len(types) else 'type%d' % tid
    offsets = []                                   # (entry index, absolute offset)
    p = off + hsz
    if flags & 0x01:                               # sparse: pairs of (index, offset/4)
        for i in range(count):
            idx, o = u16(b, p + 4 * i), u16(b, p + 4 * i + 2)
            offsets.append((idx, o * 4))
    elif flags & 0x02:                             # 16-bit offsets, scaled by 4
        for i in range(count):
            o = u16(b, p + 2 * i)
            if o != 0xffff:
                offsets.append((i, o * 4))
    else:
        for i in range(count):
            o = u32(b, p + 4 * i)
            if o != 0xffffffff:
                offsets.append((i, o))
    for idx, o in offsets:
        e = off + estart + o
        first, eflags = u16(b, e), u16(b, e + 2)
        if eflags & 0x0008:                        # compact entry: key, flags (type in the high byte), data
            key, val = first, render_value(eflags >> 8, u32(b, e + 4), t.values)
        elif eflags & 0x0001:                      # bag
            key = u32(b, e + 4)
            parent, n = u32(b, e + 8), u32(b, e + 12)
            items = []
            for k in range(n):
                q = e + 16 + 12 * k
                items.append((u32(b, q), render_value(b[q + 7], u32(b, q + 8), t.values)))
            if tname in ('array', 'integer-array', 'string-array'):
                val = '[' + ', '.join(v for _, v in items) + ']'
            else:
                val = '{' + ', '.join('0x%08x: %s' % (nm, v) for nm, v in items) + '}'
            if parent:
                val = 'parent=@0x%08x ' % parent + val
        else:
            key = u32(b, e + 4)
            val = render_value(b[e + 11], u32(b, e + 12), t.values)
        kname = keys[key] if key < len(keys) else 'key%d' % key
        k3 = (tname, kname, ctext)
        if k3 not in t.rows:
            t.order.append(k3)
        t.rows[k3] = val


# ------------------------------------------------------------------ binary xml (AndroidManifest.xml)
def parse_axml(b):
    """-> list of text lines (an indented tree)."""
    if len(b) < 8 or u16(b, 0) != 0x0003:
        raise FormatError('not a binary xml file (first chunk type 0x%x, expected 0x3)' % (u16(b, 0) if len(b) >= 2 else 0))
    end = min(u32(b, 4), len(b))
    p = u16(b, 2)
    strings = []
    lines = []
    depth = 0
    while p + 8 <= end:
        ctype, csize = u16(b, p), u32(b, p + 4)
        if csize < 8 or p + csize > end:
            raise FormatError('chunk at 0x%x has a bad size (%d)' % (p, csize))
        if ctype == 0x0001:
            strings, _ = parse_pool(b, p)
        elif ctype == 0x0102:
            ext = p + 16
            ns, name = u32(b, ext), u32(b, ext + 4)
            astart, asize, acount = u16(b, ext + 8), u16(b, ext + 10), u16(b, ext + 12)
            attrs = []
            for i in range(acount):
                a = ext + astart + i * asize
                ans, aname, raw = u32(b, a), u32(b, a + 4), u32(b, a + 8)
                dtype, data = b[a + 15], u32(b, a + 16)
                label = _s(strings, aname)
                if ans != 0xffffffff:
                    label = '%s:%s' % ('android' if 'android' in _s(strings, ans) else _s(strings, ans), label)
                if raw != 0xffffffff and dtype == 0x03:
                    val = '"%s"' % _s(strings, raw)
                else:
                    val = render_value(dtype, data, strings)
                attrs.append('%s=%s' % (label, val))
            lines.append('  ' * depth + '<' + _s(strings, name) + (' ' + ' '.join(attrs) if attrs else '') + '>')
            depth += 1
        elif ctype == 0x0103:
            depth = max(0, depth - 1)
        p += csize
    return lines


def _s(strings, i):
    return strings[i] if i != 0xffffffff and i < len(strings) else ''


# ------------------------------------------------------------------ files
def read_member(path, member):
    """Bytes of `member` from an .apk, or the file itself when it is not a zip."""
    if zipfile.is_zipfile(path):
        with zipfile.ZipFile(path) as z:
            try:
                return z.read(member)
            except KeyError:
                raise FormatError('%s has no %s' % (path, member))
    with open(path, 'rb') as f:
        return f.read()


def load_table(path):
    return parse_table(read_member(path, 'resources.arsc'))


def lines_of(t):
    return ['%s/%s  [%s]  = %s' % (tn, kn, c, t.rows[(tn, kn, c)]) for tn, kn, c in t.order]


def main(argv):
    args = list(argv)
    if not args or args[0] in ('-h', '--help'):
        print(__doc__)
        return 0 if args else 2
    try:
        if args[0] == '--manifest' and len(args) == 2:
            print('\n'.join(parse_axml(read_member(args[1], 'AndroidManifest.xml'))))
        elif args[0] == '--find' and len(args) == 3:
            hits = [l for l in lines_of(load_table(args[2])) if args[1] in l]
            print('\n'.join(hits))
            return 0 if hits else 1
        elif args[0] == '--diff' and len(args) == 3:
            ta, tb = load_table(args[1]), load_table(args[2])
            ka, kb = set(ta.rows), set(tb.rows)
            only_a = [k for k in ta.order if k not in kb]
            only_b = [k for k in tb.order if k not in ka]
            diff = [k for k in ta.order if k in kb and ta.rows[k] != tb.rows[k]]
            same = [k for k in ta.order if k in kb and ta.rows[k] == tb.rows[k]]
            fmt = lambda k: '%s/%s  [%s]' % k
            print('== only in A (%d)' % len(only_a))
            for k in only_a:
                print('  %s  = %s' % (fmt(k), ta.rows[k]))
            print('== only in B (%d)' % len(only_b))
            for k in only_b:
                print('  %s  = %s' % (fmt(k), tb.rows[k]))
            print('== different value (%d)' % len(diff))
            for k in diff:
                print('  %s\n      A = %s\n      B = %s' % (fmt(k), ta.rows[k], tb.rows[k]))
            print('== same value in both: %d' % len(same))
        elif len(args) == 1 and not args[0].startswith('--'):
            t = load_table(args[0])
            print('# packages: ' + ', '.join('%s (id 0x%02x)' % (p['name'], p['id']) for p in t.packages))
            print('\n'.join(lines_of(t)))
        else:
            print(__doc__)
            return 2
    except FormatError as e:
        print('arsc_dump: %s' % e, file=sys.stderr)
        return 1
    except OSError as e:
        print('arsc_dump: %s' % e, file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
