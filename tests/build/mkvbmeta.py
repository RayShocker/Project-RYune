#!/usr/bin/env python3
"""Make a synthetic AVB 2.0 vbmeta image for the tests (not a real signature): mkvbmeta.py OUT

Header + a fake 576-byte authentication block + descriptors: property, hashtree(system), hash(boot),
chain_partition(vbmeta_system), kernel_cmdline + a fake 264-byte public key. algorithm=1 (so "signed"), flags=0.
"""
import struct, sys

def pad8(b): return b + bytes((-len(b)) % 8)

def desc(tag, body): return struct.pack(">QQ", tag, len(pad8(body))) + pad8(body)

def prop(k, v):
    return desc(0, struct.pack(">QQ", len(k), len(v)) + k + b"\0" + v + b"\0")

def hashtree(name):
    salt, dig = b"\x11" * 32, b"\x22" * 32
    b = struct.pack(">IQQQIIIQQ", 1, 1 << 20, 1 << 20, 4096, 4096, 4096, 2, 0, 0)
    b += b"sha1".ljust(32, b"\0") + struct.pack(">IIII", len(name), len(salt), len(dig), 0) + bytes(60) + name + salt + dig
    return desc(1, b)

def hashd(name):
    salt, dig = b"\x33" * 32, b"\x44" * 32
    b = struct.pack(">Q", 1 << 20) + b"sha256".ljust(32, b"\0") + struct.pack(">IIII", len(name), len(salt), len(dig), 0) + bytes(60) + name + salt + dig
    return desc(2, b)

def chain(name, loc):
    key = b"\x55" * 520
    return desc(4, struct.pack(">III", loc, len(name), len(key)) + bytes(64) + name + key)

def cmdline(s):
    return desc(3, struct.pack(">II", 0, len(s)) + s)

descs = b"".join([prop(b"com.android.build.system.os_version", b"13"), hashtree(b"system"), hashd(b"boot"),
                  chain(b"vbmeta_system", 2), cmdline(b"androidboot.vbmeta.device_state=locked")])
pubkey = b"\x66" * 264
aux = descs + pubkey
aux += bytes((-len(aux)) % 64)
auth = bytes(576)
h = bytearray(256)
h[0:4] = b"AVB0"
h[4:12] = struct.pack(">II", 1, 0)
h[12:28] = struct.pack(">QQ", len(auth), len(aux))
h[28:32] = struct.pack(">I", 1)                                   # algorithm: pretend SHA256_RSA2048
h[96:112] = struct.pack(">QQ", 0, len(descs))
h[112:128] = struct.pack(">QII", 5, 0, 0)                         # rollback_index=5, flags=0
h[128:128+len(b"avbtool 1.2.0")] = b"avbtool 1.2.0"
open(sys.argv[1], "wb").write(bytes(h) + auth + aux + bytes(65536 - 256 - len(auth) - len(aux)))
