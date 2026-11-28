#!/usr/bin/env python3
"""APK Signature Scheme v2: check an APK, or sign one (RSA, SHA-256) with the openssl command line.

  apkv2.py verify APK                      checks the v2 block of APK against its own contents
  apkv2.py sign IN OUT KEY.pem CERT.pem    writes OUT = IN + a v2 block (IN must be a plain zip, no block yet)

Only what is needed for a small overlay: RSA PKCS#1 v1.5 / SHA-256 (id 0x0103) to sign; to verify also RSA-PSS
(0x0101), RSA PKCS#1 v1.5 (0x0103) and ECDSA (0x0201) with SHA-256.
"""
import hashlib, os, struct, subprocess, sys, tempfile

BLOCK_MAGIC = b'APK Sig Block 42'
V2_ID = 0x7109871a
CHUNK = 1 << 20


class SigError(Exception):
    pass


def u32(b, p): return struct.unpack_from('<I', b, p)[0]
def u64(b, p): return struct.unpack_from('<Q', b, p)[0]
def lp(b): return struct.pack('<I', len(b)) + b           # length-prefixed


def eocd_of(d):
    i = d.rfind(b'PK\x05\x06')
    if i < 0 or len(d) - i < 22:
        raise SigError('no end of central directory')
    if len(d) - i != 22 + struct.unpack_from('<H', d, i + 20)[0]:
        raise SigError('end of central directory is not at the end (zip comment?)')
    return i, u32(d, i + 16)                               # position, central directory offset


def content_digest(d, cd_off, eocd_pos, block_start):
    """SHA-256 content digest: sections 1 (entries), 2 (central directory), 3 (end record with the directory offset
    that the file would have without the signing block)."""
    sec3 = bytearray(d[eocd_pos:])
    struct.pack_into('<I', sec3, 16, block_start)
    sections = [d[:block_start], d[cd_off:eocd_pos], bytes(sec3)]
    digests, n = b'', 0
    for s in sections:
        for o in range(0, len(s), CHUNK):
            c = s[o:o + CHUNK]
            digests += hashlib.sha256(b'\xa5' + struct.pack('<I', len(c)) + c).digest()
            n += 1
    return hashlib.sha256(b'\x5a' + struct.pack('<I', n) + digests).digest()


def split_block(d):
    """-> (block start, {id: value}) of the signing block that sits in front of the central directory"""
    eocd_pos, cd_off = eocd_of(d)
    if d[cd_off - 16:cd_off] != BLOCK_MAGIC:
        raise SigError('no APK signing block in front of the central directory')
    size = u64(d, cd_off - 24)
    start = cd_off - size - 8
    if start < 0 or u64(d, start) != size:
        raise SigError('the two size fields of the signing block disagree')
    pairs, p = {}, start + 8
    while p < cd_off - 24:
        n = u64(d, p)
        pairs[u32(d, p + 8)] = d[p + 12:p + 8 + n]
        p += 8 + n
    return start, pairs


def _openssl(args, data=None):
    r = subprocess.run(['openssl'] + args, input=data, capture_output=True)
    if r.returncode:
        raise SigError('openssl %s: %s' % (args[0], r.stderr.decode(errors='replace').strip()))
    return r.stdout


def _verify_sig(algo, pubkey_der, msg, sig):
    with tempfile.TemporaryDirectory() as t:
        k, m, s = (os.path.join(t, x) for x in ('k.der', 'm.bin', 's.bin'))
        open(k, 'wb').write(pubkey_der); open(m, 'wb').write(msg); open(s, 'wb').write(sig)
        extra = []
        if algo == 0x0101:
            extra = ['-sigopt', 'rsa_padding_mode:pss', '-sigopt', 'rsa_pss_saltlen:32', '-sigopt', 'rsa_mgf1_md:sha256']
        elif algo not in (0x0103, 0x0201):
            raise SigError('signature algorithm 0x%04x is not supported by this checker' % algo)
        r = subprocess.run(['openssl', 'dgst', '-sha256', '-verify', k, '-keyform', 'DER', '-signature', s] + extra + [m],
                           capture_output=True)
        return r.returncode == 0


def verify(path):
    d = open(path, 'rb').read()
    eocd_pos, cd_off = eocd_of(d)
    start, pairs = split_block(d)
    if V2_ID not in pairs:
        raise SigError('the signing block has no v2 signature')
    v = pairs[V2_ID]
    seq_len = u32(v, 0)
    if seq_len != len(v) - 4:
        raise SigError('signer sequence length is wrong')
    p, signers = 4, 0
    while p < len(v):
        sl = u32(v, p); signer = v[p + 4:p + 4 + sl]; p += 4 + sl
        sdl = u32(signer, 0); signed = signer[4:4 + sdl]
        q = 4 + sdl
        sgl = u32(signer, q); sigs = signer[q + 4:q + 4 + sgl]; q += 4 + sgl
        pkl = u32(signer, q); pub = signer[q + 4:q + 4 + pkl]
        # digests
        dl = u32(signed, 0); digs = signed[4:4 + dl]
        want = {}
        r = 0
        while r < len(digs):
            n = u32(digs, r); algo = u32(digs, r + 4); dn = u32(digs, r + 8)
            want[algo] = digs[r + 12:r + 12 + dn]; r += 4 + n
        have = content_digest(d, cd_off, eocd_pos, start)
        ok_sig = False
        r = 0
        while r < len(sigs):
            n = u32(sigs, r); algo = u32(sigs, r + 4); sn = u32(sigs, r + 8); sig = sigs[r + 12:r + 12 + sn]; r += 4 + n
            if algo not in want:
                raise SigError('signature 0x%04x has no matching digest' % algo)
            if algo not in (0x0101, 0x0103, 0x0201):
                continue                                   # the verity variants (0x0421 ...) use another digest; skipped
            if want[algo] != have:
                raise SigError('content digest differs: the APK was changed after signing')
            if not _verify_sig(algo, pub, bytes(signed), sig):
                raise SigError('signature 0x%04x does not verify' % algo)
            ok_sig = True
        if not ok_sig:
            raise SigError('signer has no signature')
        signers += 1
    return signers


def sign(src, dst, key_pem, cert_pem):
    d = open(src, 'rb').read()
    eocd_pos, cd_off = eocd_of(d)
    if d[cd_off - 16:cd_off] == BLOCK_MAGIC:
        raise SigError('the input already has a signing block')
    digest = content_digest(d, cd_off, eocd_pos, cd_off)
    cert = _openssl(['x509', '-in', cert_pem, '-outform', 'DER'])
    pub = _openssl(['x509', '-in', cert_pem, '-pubkey', '-noout'])
    pub = _openssl(['pkey', '-pubin', '-outform', 'DER'], pub)
    digests = lp(struct.pack('<I', 0x0103) + lp(digest))
    signed = lp(digests) + lp(lp(cert)) + lp(b'')
    sig = _openssl(['dgst', '-sha256', '-sign', key_pem], signed)
    signer = lp(signed) + lp(lp(struct.pack('<I', 0x0103) + lp(sig))) + lp(pub)
    value = lp(lp(signer))
    pair = struct.pack('<QI', len(value) + 4, V2_ID) + value
    size = len(pair) + 24
    block = struct.pack('<Q', size) + pair + struct.pack('<Q', size) + BLOCK_MAGIC
    out = bytearray(d[:cd_off] + block + d[cd_off:])
    out[-(len(d) - eocd_pos) + 16:-(len(d) - eocd_pos) + 20] = struct.pack('<I', cd_off + len(block))
    open(dst, 'wb').write(bytes(out))


if __name__ == '__main__':
    try:
        if len(sys.argv) == 3 and sys.argv[1] == 'verify':
            print('v2 signature OK (%d signer)' % verify(sys.argv[2]))
        elif len(sys.argv) == 6 and sys.argv[1] == 'sign':
            sign(*sys.argv[2:])
        else:
            print(__doc__); sys.exit(2)
    except SigError as e:
        print('apkv2: %s' % e, file=sys.stderr); sys.exit(1)
