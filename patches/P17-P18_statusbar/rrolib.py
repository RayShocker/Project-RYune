#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Reads and writes the resources.arsc of a runtime resource overlay the way aapt2 writes it.

read_raw(bytes)  -> dict      what the table holds, with the string values resolved
build_arsc(dict) -> bytes     the table again; for the tables of real overlays the bytes are identical

Only what an overlay of this kind uses: one package, default configuration only, dense entries,
simple values and bags (arrays). Anything else raises ValueError, so a table is never half understood.
"""
import struct

U16 = struct.Struct('<H').unpack_from
U32 = struct.Struct('<I').unpack_from


# ------------------------------------------------------------------ string pools
def read_pool(b, off):
    typ, hsz, size, count, nstyle, flags, start, sstart = struct.unpack_from('<HHIIIIII', b, off)
    if typ != 0x0001 or nstyle or flags & ~0x100 or hsz != 28:
        raise ValueError('string pool at 0x%x is not a plain pool' % off)
    out = []
    for i in range(count):
        p = off + start + U32(b, off + hsz + 4 * i)[0]
        if flags & 0x100:                              # UTF-8: length in UTF-16 units, then length in bytes
            n = b[p]; p += 1
            if n & 0x80: p += 1
            n = b[p]; p += 1
            if n & 0x80:
                n = ((n & 0x7f) << 8) | b[p]; p += 1
            out.append(bytes(b[p:p + n]).decode('utf-8'))
        else:
            n = U16(b, p)[0]; p += 2
            if n & 0x8000:
                n = ((n & 0x7fff) << 16) | U16(b, p)[0]; p += 2
            out.append(bytes(b[p:p + 2 * n]).decode('utf-16le'))
    return out, size, bool(flags & 0x100)


def _len8(n):
    return bytes([n]) if n < 0x80 else bytes([(n >> 8) | 0x80, n & 0xff])


def _len16(n):
    return struct.pack('<H', n) if n < 0x8000 else struct.pack('<HH', (n >> 16) | 0x8000, n & 0xffff)


def _pad4(b):
    return b + bytes((-len(b)) % 4)


def write_pool(strings, utf8):
    data, offs = bytearray(), []
    for s in strings:
        offs.append(len(data))
        if utf8:
            raw = s.encode('utf-8')
            data += _len8(len(s.encode('utf-16le')) // 2) + _len8(len(raw)) + raw + b'\0'
        else:
            u = s.encode('utf-16le')
            data += _len16(len(u) // 2) + u + b'\0\0'
    data = _pad4(bytes(data))
    start = 28 + 4 * len(strings)
    head = struct.pack('<HHIIIIII', 0x0001, 28, start + len(data), len(strings), 0, 0x100 if utf8 else 0, start, 0)
    return head + b''.join(struct.pack('<I', o) for o in offs) + data


# ------------------------------------------------------------------ values
# a value is ('str', text) or ('v', dataType, data); an entry is ('simple', value) or ('bag', parent, [(name, value), ...])
TYPE_STRING = 0x03


def _value_in(b, p, gvals):
    size, res0, dtype, data = struct.unpack_from('<HBBI', b, p)
    if size != 8 or res0:
        raise ValueError('unexpected Res_value at 0x%x' % p)
    if dtype == TYPE_STRING:
        return ('str', gvals[data])
    return ('v', dtype, data)


def read_raw(b):
    b = bytes(b)
    if len(b) < 12 or U16(b, 0)[0] != 0x0002:
        raise ValueError('not a resource table')
    hsz, size, npkg = struct.unpack_from('<HII', b, 2)
    if npkg != 1 or size != len(b):
        raise ValueError('expected exactly one package and a table that fills the file')
    gvals, gsize, gutf8 = read_pool(b, hsz)
    pk = hsz + gsize
    if U16(b, pk)[0] != 0x0200:
        raise ValueError('the package chunk does not follow the value pool')
    phsz, psize = struct.unpack_from('<HI', b, pk + 2)
    pid = U32(b, pk + 8)[0]
    pname = b[pk + 12:pk + 268].decode('utf-16le').split('\0')[0]
    tstr, ltype, kstr, lkey, tidoff = struct.unpack_from('<IIIII', b, pk + 268)
    types, tsize, tutf8 = read_pool(b, pk + tstr)
    keys, ksize, kutf8 = read_pool(b, pk + kstr)
    res = {'package': pname, 'id': pid, 'types': [], 'gutf8': gutf8, 'tutf8': tutf8, 'kutf8': kutf8,
           'last_public': (ltype, lkey), 'keys': keys}
    p = pk + phsz + tsize + ksize
    pend = pk + psize
    cur = None
    while p < pend:
        ctype, chsz, csize = struct.unpack_from('<HHI', b, p)
        if ctype == 0x0202:
            tid, _, _, count = struct.unpack_from('<BBHI', b, p + 8)
            if any(U32(b, p + chsz + 4 * i)[0] for i in range(count)):
                raise ValueError('type spec with flags set')
            cur = {'name': types[tid - 1], 'id': tid, 'count': count, 'entries': {}}
            res['types'].append(cur)
        elif ctype == 0x0201:
            tid, flags, _, count, estart = struct.unpack_from('<BBHII', b, p + 8)
            cfgsize = U32(b, p + 20)[0]
            if flags or cfgsize != 64 or tid != cur['id'] or cfgsize != chsz - 20 or 'cfg' in cur:
                raise ValueError('only one configuration per type, with dense entries, is supported')
            cur['cfg'] = bytes(b[p + 24:p + 84])
            for i in range(count):
                o = U32(b, p + chsz + 4 * i)[0]
                if o == 0xffffffff:
                    continue
                e = p + estart + o
                esize, eflags, key = struct.unpack_from('<HHI', b, e)
                if eflags == 0 and esize == 8:
                    cur['entries'][i] = (keys[key], ('simple', _value_in(b, e + 8, gvals)))
                elif eflags == 1 and esize == 16:
                    parent, n = struct.unpack_from('<II', b, e + 8)
                    items = [(U32(b, e + 16 + 12 * k)[0], _value_in(b, e + 16 + 12 * k + 4, gvals)) for k in range(n)]
                    cur['entries'][i] = (keys[key], ('bag', parent, items))
                else:
                    raise ValueError('entry kind not supported (size %d flags 0x%x)' % (esize, eflags))
        else:
            raise ValueError('chunk 0x%04x inside the package is not supported' % ctype)
        p += csize
    return res


# ------------------------------------------------------------------ writing
def _value_out(v, gvals):
    if v[0] == 'str':
        if v[1] not in gvals:
            gvals.append(v[1])
        return struct.pack('<HBBI', 8, 0, TYPE_STRING, gvals.index(v[1]))
    return struct.pack('<HBBI', 8, 0, v[1], v[2])


def build_arsc(t, gvals=None):
    """t as read_raw returns it. gvals: the order of the value pool (default: order of first use)."""
    gvals = list(gvals) if gvals else []
    keys = t['keys']
    chunks = b''
    for ty in t['types']:
        count = ty['count']
        chunks += struct.pack('<HHIBBHI', 0x0202, 16, 16 + 4 * count, ty['id'], 0, 0, count) + bytes(4 * count)
        body, offs = b'', {}
        for i in sorted(ty['entries']):
            name, ent = ty['entries'][i]
            offs[i] = len(body)
            if ent[0] == 'simple':
                body += struct.pack('<HHI', 8, 0, keys.index(name)) + _value_out(ent[1], gvals)
            else:
                body += struct.pack('<HHIII', 16, 1, keys.index(name), ent[1], len(ent[2]))
                for nm, v in ent[2]:
                    body += struct.pack('<I', nm) + _value_out(v, gvals)
        table = b''.join(struct.pack('<I', offs.get(i, 0xffffffff)) for i in range(count))
        cfg = struct.pack('<I', 64) + ty.get('cfg', bytes(60))
        hsz = 20 + len(cfg)
        chunks += struct.pack('<HHIBBHII', 0x0201, hsz, hsz + len(table) + len(body), ty['id'], 0, 0, count,
                              hsz + len(table)) + cfg + table + body
    tp = write_pool([ty['name'] for ty in t['types']], t['tutf8'])
    kp = write_pool(keys, t['kutf8'])
    name = t['package'].encode('utf-16le').ljust(256, b'\0')
    lt, lk = t['last_public']
    pk = struct.pack('<I', t['id']) + name + struct.pack('<IIIII', 288, lt, 288 + len(tp), lk, 0)
    package = struct.pack('<HHI', 0x0200, 288, 288 + len(tp) + len(kp) + len(chunks)) + pk + tp + kp + chunks
    gp = write_pool(gvals, t['gutf8'])
    table = gp + package
    return struct.pack('<HHII', 0x0002, 12, 12 + len(table), 1) + table


def global_pool(b):
    """the value pool of a table, in file order (so a rebuild can keep the order)"""
    return read_pool(bytes(b), U16(b, 2)[0])[0]
