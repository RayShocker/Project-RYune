#!/usr/bin/env python3
"""Signs a plain zip as an APK with a throw-away key: sign_apk.py IN.zip OUT.apk [KEY.pem CERT.pem]

v1 (META-INF/MANIFEST.MF, CERT.SF, CERT.RSA) written here, v2 added by apkv2.py. Needs the openssl command line.
Without KEY / CERT a new RSA 2048 key is made next to OUT (OUT.key.pem, OUT.cert.pem)."""
import base64, hashlib, os, subprocess, sys, zipfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import apkv2

def b64sha(b): return base64.b64encode(hashlib.sha256(b).digest()).decode()

def run(args, **kw):
    r = subprocess.run(args, capture_output=True, **kw)
    if r.returncode: raise SystemExit('%s: %s' % (args[0], r.stderr.decode(errors='replace').strip()))
    return r.stdout

def main(src, dst, key=None, cert=None):
    if not key:
        key, cert = dst + '.key.pem', dst + '.cert.pem'
        run(['openssl', 'req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-keyout', key, '-out', cert, '-days', '36500', '-subj', '/CN=RYune overlay'])
    z = zipfile.ZipFile(src)
    entries = [(i, z.read(i.filename)) for i in z.infolist()]
    if any(i.filename.startswith('META-INF/') for i, _ in entries):
        raise SystemExit('the input already has META-INF entries')
    mf = 'Manifest-Version: 1.0\r\nCreated-By: RYune\r\n\r\n'
    sections = []
    for i, data in entries:
        sec = 'Name: %s\r\nSHA-256-Digest: %s\r\n\r\n' % (i.filename, b64sha(data))
        sections.append((i.filename, sec)); mf += sec
    sf = ('Signature-Version: 1.0\r\nCreated-By: RYune\r\nSHA-256-Digest-Manifest: %s\r\nX-Android-APK-Signed: 2\r\n\r\n'
          % b64sha(mf.encode()))
    for name, sec in sections:
        sf += 'Name: %s\r\nSHA-256-Digest: %s\r\n\r\n' % (name, b64sha(sec.encode()))
    rsa = run(['openssl', 'smime', '-sign', '-binary', '-noattr', '-md', 'sha256', '-signer', cert, '-inkey', key,
               '-outform', 'DER'], input=sf.encode())
    tmp = dst + '.v1only'
    with zipfile.ZipFile(tmp, 'w') as out:
        for i, data in entries:
            zi = zipfile.ZipInfo(i.filename, i.date_time); zi.compress_type = i.compress_type; zi.external_attr = i.external_attr
            out.writestr(zi, data)
        for name, data in (('META-INF/MANIFEST.MF', mf.encode()), ('META-INF/CERT.SF', sf.encode()), ('META-INF/CERT.RSA', rsa)):
            zi = zipfile.ZipInfo(name, (2009, 1, 1, 0, 0, 0)); zi.compress_type = zipfile.ZIP_DEFLATED; zi.external_attr = 0o644 << 16
            out.writestr(zi, data)
    apkv2.sign(tmp, dst, key, cert)
    os.remove(tmp)

if __name__ == '__main__':
    if len(sys.argv) not in (3, 5): print(__doc__); sys.exit(2)
    main(*sys.argv[1:])
