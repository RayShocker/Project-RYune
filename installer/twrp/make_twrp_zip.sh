#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Build the TWRP-flashable package from release/v14 (zip64, stored without compression).
# It only READS release/v14 and WRITES release/v14_twrp. It does NOT touch the phone.
# Needs update-binary.in in the same folder as this script, and debugfs (e2fsprogs) to read the ROM fstab out of vendor.img.
set -u
PORT=${PORT:-$HOME/port}
HERE=$(cd "$(dirname "$0")" && pwd)
TPL=$HERE/update-binary.in
R=${R:-release/v14}; OUT=${OUT:-release/v14_twrp}
VER=${VER:-v14-r5}
ZIPNAME=${ZIPNAME:-S10-OneUI5.1-v14-beyond1lte-TWRP-r5.zip}
cd "$PORT" || { echo "folder $PORT does not exist"; exit 1; }
[ -f "$TPL" ] || { echo "update-binary.in is not in $HERE, stopping"; exit 1; }
[ -d "$R" ] && [ -f "$R/SHA256SUMS" ] || { echo "$R/SHA256SUMS does not exist, stopping"; exit 1; }
[ -e "$OUT" ] && { echo "$OUT already exists, stopping"; exit 1; }
command -v debugfs >/dev/null || { echo "debugfs not found (sudo apt install e2fsprogs), stopping"; exit 1; }
mkdir -p "$OUT" || exit 1
echo "== building $OUT/$ZIPNAME from $R (reads about 11 GB, a few minutes)"
python3 -I - "$PORT" "$R" "$OUT" "$TPL" "$VER" "$ZIPNAME" <<'PYEOF'
import os, sys, re, hashlib, zipfile, subprocess, shutil, struct, time, zlib
port, rel, out, tpl, ver, zipname = sys.argv[1:7]
os.chdir(port)

def fail(msg):
    print('FAILED:', msg); sys.exit(1)

# (by-name name, entry in zip, sda). Matched against "ls -l /dev/block/by-name" taken from TWRP on this device.
EXPECT = [('system','system.img','sda25'), ('product','product.img','sda27'), ('vendor','vendor.img','sda26'),
          ('boot','boot.img','sda14'), ('dtb','dtb.img','sda12'), ('dtbo','dtbo.img','sda13'), ('vbmeta','vbmeta.img','sda23')]
# Partitions that may be re-created as ext4 (last step) when the filesystem on them is not what the ROM fstab asks for.
# Same source for the sda numbers (by-name listing from this device). Nothing else is ever formatted.
FIX_SDA = {'userdata': 'sda34', 'cache': 'sda31'}
FSTAB_NAME = 'fstab.exynos9820'
RC_CHECK = '/etc/init/init.exynos9820.rc'
SKIP_FS = {'system', 'vendor', 'product'}     # written as images by this package, so their filesystem is the image's own
TYPE_MAP = {'ext4': 'ext4', 'f2fs': 'f2fs', 'vfat': 'fat', 'exfat': 'exfat'}   # fstab type -> what the probe can recognise

# 1. frozen hash list
sums = {}
for line in open(rel + '/SHA256SUMS'):
    line = line.rstrip('\n')
    if line:
        h, _, n = line.partition('  ')
        sums[n] = h
if set(sums) != {e for _, e, _ in EXPECT}:
    fail('SHA256SUMS does not list exactly the seven expected images: %s' % sorted(sums))

# 2. shape checks of the images (reads a few bytes only)
def sanity(entry, size):
    p = '%s/%s' % (rel, entry)
    with open(p, 'rb') as f:
        head = f.read(8)
        if entry in ('system.img', 'product.img', 'vendor.img'):
            if head[:4] == bytes.fromhex('3aff26ed'):
                fail('%s is an Android sparse image; writing it raw would corrupt the partition' % entry)
            f.seek(1024); sb = f.read(1024)
            if struct.unpack_from('<H', sb, 56)[0] == 0xEF53:
                bc = struct.unpack_from('<I', sb, 4)[0]; bs = 1024 << struct.unpack_from('<I', sb, 24)[0]
                if struct.unpack_from('<I', sb, 0x60)[0] & 0x80:
                    bc |= struct.unpack_from('<I', sb, 0x150)[0] << 32
                if bc * bs > size:
                    fail('%s: ext4 filesystem (%d B) is larger than the file (%d B)' % (entry, bc * bs, size))
                return 'ext4, fs %d B (%d blocks x %d)' % (bc * bs, bc, bs)
            if struct.unpack_from('<I', sb, 0)[0] == 0xE0F5E1E2:
                return 'erofs'
            return 'unknown format (check it)'
        magic = {'boot.img': b'ANDROID!', 'vbmeta.img': b'AVB0', 'dtbo.img': bytes.fromhex('d7b7ab1e')}.get(entry)
        if magic is None:
            return 'file starts with ' + head[:4].hex()
        return 'magic OK' if head.startswith(magic) else 'WARNING: magic is not the usual one (%s)' % head[:8].hex()

rows = []
total = 0
print('-- images:')
for name, entry, dev in EXPECT:
    size = os.path.getsize('%s/%s' % (rel, entry))
    total += size
    info = sanity(entry, size)
    print('   %-8s %-11s -> %-6s %14d B  %s' % (name, entry, dev, size, info))
    rows.append((name, entry, dev, size, sums[entry]))
need = total + (1 << 30)
free = shutil.disk_usage(out).free
print('-- total images %.2f GB; free space %.1f GB' % (total / 1e9, free / 1e9))
if free < need:
    fail('not enough disk space (need about %.1f GB)' % (need / 1e9))

# 3. what the ROM expects of each partition: read the fstab that init mounts out of vendor.img (read-only, debugfs)
def dfs_cat(path):
    try:
        r = subprocess.run(['debugfs', '-R', 'cat ' + path, '%s/vendor.img' % rel], capture_output=True)
    except FileNotFoundError:
        fail('debugfs not found (sudo apt install e2fsprogs)')
    return r.stdout.decode('utf-8', 'replace')

fstab_text = dfs_cat('/etc/' + FSTAB_NAME)
if not fstab_text.strip():
    fail('could not read /etc/%s from %s/vendor.img with debugfs' % (FSTAB_NAME, rel))
rc_text = dfs_cat(RC_CHECK)
if not rc_text.strip():
    print('-- note: could not read %s, so the init rc that mounts %s was not cross-checked' % (RC_CHECK, FSTAB_NAME))
elif 'mount_all /vendor/etc/' + FSTAB_NAME not in rc_text:
    print('-- WARNING: %s does not contain "mount_all /vendor/etc/%s"; check which fstab the ROM really mounts' % (RC_CHECK, FSTAB_NAME))
else:
    print('-- init rc confirms: mount_all /vendor/etc/%s' % FSTAB_NAME)
ents = {}      # name -> [mount point, [types in fstab order]]
order = []
for line in fstab_text.splitlines():
    s = line.split('#', 1)[0].strip()
    f = s.split()
    if len(f) < 3:
        continue
    m = re.match(r'^/dev/block/(?:platform/[^/]+/)?by-name/([A-Za-z0-9_]+)$', f[0])
    if not m:
        continue
    name, mp, ty = m.group(1), f[1], f[2]
    if name not in ents:
        ents[name] = [mp, []]; order.append(name)
    if ty not in ents[name][1]:
        ents[name][1].append(ty)
fsrows = []
print('-- ROM fstab (vendor.img:/etc/%s): partitions it mounts by name' % FSTAB_NAME)
for name in order:
    mp, types = ents[name]
    if name in SKIP_FS:
        print('   %-10s %-18s %-12s skipped (written as an image by this package)' % (name, mp, ','.join(types)))
        continue
    if not re.match(r'^[a-z0-9_]+$', name) or not re.match(r'^/[A-Za-z0-9_/.\-]*$', mp):
        fail('unusable fstab entry: name %r, mount point %r' % (name, mp))
    mapped = [TYPE_MAP[t] for t in types if t in TYPE_MAP]
    if len(mapped) != len(types):
        print('   %-10s %-18s %-12s skipped (type not probed: %s)' % (name, mp, ','.join(types), ','.join(t for t in types if t not in TYPE_MAP)))
        continue
    if name in FIX_SDA:
        if 'ext4' not in mapped:
            fail('the ROM fstab wants %s as %s, but this package can only re-create ext4; refusing to guess' % (name, ','.join(types)))
        action, sda = 'fix', FIX_SDA[name]
    else:
        action, sda = 'warn', '-'
    fsrows.append('%s|%s|%s|%s|%s' % (name, mp, ','.join(mapped), action, sda))
    print('   %-10s %-18s %-12s %s %s' % (name, mp, ','.join(mapped), action, sda if sda != '-' else ''))
if not any(r.startswith('userdata|') for r in fsrows):
    fail('the ROM fstab has no userdata entry in a form this package understands')
for name in FIX_SDA:
    if name in ents and not any(r.startswith(name + '|') for r in fsrows):
        fail('fstab entry for %s was skipped; refusing to build a package that cannot verify it' % name)
fstab_sha = hashlib.sha256(fstab_text.encode()).hexdigest()
FSTAB_SRC = 'vendor.img:/etc/%s (sha256 %s)' % (FSTAB_NAME, fstab_sha)

# 4. cumulative progress by size
prog = {}; cum = 0
for name, entry, dev, size, sha in rows:
    cum += size
    prog[name] = (0.02 + 0.30 * cum / total, 0.32 + 0.60 * cum / total)

manifest = ('%s beyond1lte\n' % ver
            + ''.join('%s %s %s %d %s\n' % (n, e, d, s, h) for n, e, d, s, h in rows)
            + 'fstab %s\n' % FSTAB_SRC
            + ''.join('fs %s\n' % r.replace('|', ' ') for r in fsrows))
manifest_b = manifest.encode()
manifest_sha = hashlib.sha256(manifest_b).hexdigest()

readme = '''TWRP package: Galaxy S10 (SM-G973F, beyond1lte), One UI 5.1 port, release %s.

IMAGES: writes ONLY system product vendor boot dtb dtbo vbmeta. Every image is checked first (hash inside the zip, partition size,
device); partitions that are already identical are skipped; whatever is written is read back and compared with its hash.

FILESYSTEMS: the builder read the ROM fstab out of vendor.img (/etc/%s) and baked "which partition must hold which filesystem"
into the package. During the install the package reads the start of each of those partitions (read-only) and compares:
  - userdata and cache: if the filesystem found is not what the ROM fstab accepts (f2fs, FAT, blank, unknown, ...),
    they are re-created as ext4 as the LAST step, after all images are written and verified. This erases them, including
    /sdcard and this zip file (it lives on userdata). A filesystem that is already right is never touched.
  - every other partition in the ROM fstab (efs, keydata, ...): only reported as a warning, never written.
  - Why: the vendor fstab mounts /data only as ext4. A userdata left as f2fs (for example by a cleaner zip) makes the first boot
    fail at "enablefilecrypto" and the phone falls back to recovery.

FLAGS (create with adb before flashing the zip; they live in /tmp of TWRP and vanish on reboot):
  adb shell touch /tmp/v14_dryrun     check everything, write and format NOTHING (reports what it would do)
  adb shell touch /tmp/v14_force      rewrite all seven images even if identical (still pre-hashed and read back)
  adb shell touch /tmp/v14_keep_data  never format userdata/cache; only warn (the ROM will not boot until userdata is ext4)
  (dry run wins over the other two.)
Log: adb pull /tmp/v14_install.log
Success is only the line "DONE: 7 of 7 partitions checked ...". If the script stops after writing has started, stay in TWRP and run it again.
''' % (ver, FSTAB_NAME)

# 5. assemble the zip (stored, zip64); hashes are computed while copying and must equal SHA256SUMS.
#    Each entry is a contiguous byte range of the zip, read by the script with "tail -c +POS | head -c LEN" (TWRP's ziptool
#    aborts on the 8.9 GB entry). update-binary holds the positions of all other entries, yet its size shifts those positions.
#    Way out: update-binary stays the FIRST entry (position 0, proven to be read by TWRP on this device), is written first as a
#    placeholder of fixed length (PADLEN), then overwritten in place once all positions are known (length does not change, so
#    nothing moves; the CRC in the local header and in the central directory is updated too).
zpath = os.path.join(out, zipname)
now = time.localtime()[:6]
force_all = os.environ.get('ZIP64_ALL') == '1'
PADLEN = 32768
UBNAME = 'META-INF/com/google/android/update-binary'
def zinfo(name, mode):
    zi = zipfile.ZipInfo(name, date_time=now); zi.compress_type = zipfile.ZIP_STORED
    zi.create_system = 3; zi.external_attr = (0o100000 | mode) << 16
    return zi
def data_start(path, zi):
    """byte position (0-based) of an entry's data: the real local header is read from the file (name and extra lengths)"""
    with open(path, 'rb') as f:
        f.seek(zi.header_offset); h = f.read(30)
    if len(h) != 30 or struct.unpack('<I', h[:4])[0] != 0x04034b50:
        fail('local header of %s is unreadable at position %d' % (zi.filename, zi.header_offset))
    nl, el = struct.unpack('<HH', h[26:30])
    return zi.header_offset + 30 + nl + el
def pad(text):
    b = text.encode()
    if not b.endswith(b'\n') or len(b) + 2 > PADLEN:
        fail('update-binary (%d B) does not fit in the fixed space of %d B' % (len(b), PADLEN))
    return b + b'#' + b'x' * (PADLEN - len(b) - 2) + b'\n'
PROBE_CONST = {
    '@H_EMPTY@': hashlib.sha256(b'').hexdigest(),
    '@H_ZERO4K@': hashlib.sha256(bytes(4096)).hexdigest(),
    '@H_EXT4@': hashlib.sha256(bytes([0x53, 0xef])).hexdigest(),              # 0xEF53 little endian, offset 1080
    '@H_F2FS@': hashlib.sha256(bytes([0x10, 0x20, 0xf5, 0xf2])).hexdigest(),  # 0xF2F52010 little endian, offset 1024
    '@H_EXFAT@': hashlib.sha256(b'EXFAT   ').hexdigest(),                     # offset 3
    '@H_55AA@': hashlib.sha256(bytes([0x55, 0xaa])).hexdigest(),              # offset 510
    '@H_FAT@': hashlib.sha256(b'FAT').hexdigest(),                            # offset 54 (FAT12/16) or 82 (FAT32)
}
src = open(tpl).read()
for ph in ['@VERSION@', '@TABLE@', '@FSTABLE@', '@FSTAB_SRC@', '@MANIFEST_SHA@', '@NROWS@', '@NFSROWS@', '@MANIFEST_OFF@', '@MANIFEST_LEN@'] + list(PROBE_CONST):
    assert ph in src, 'placeholder missing: ' + ph
fstable = '\n'.join(fsrows)
assert "'" not in fstable and "'" not in FSTAB_SRC
def make_ub(table, moff1, mlen):
    s = (src.replace('@VERSION@', ver).replace('@MANIFEST_SHA@', manifest_sha).replace('@TABLE@', table)
            .replace('@FSTABLE@', fstable).replace('@FSTAB_SRC@', FSTAB_SRC).replace('@NFSROWS@', str(len(fsrows)))
            .replace('@NROWS@', str(len(rows))).replace('@MANIFEST_OFF@', str(moff1)).replace('@MANIFEST_LEN@', str(mlen)))
    for k, v in PROBE_CONST.items():
        s = s.replace(k, v)
    return s
def make_table(pos0):
    # columns: name|entry|sda|length|sha256|1-based position (tail)|0-based position (dd)|progress1|progress2
    return '\n'.join('%s|%s|%s|%d|%s|%d|%d|%.2f|%.2f' % (name, entry, dev, size, sha, pos0.get(entry, 0) + 1, pos0.get(entry, 0), prog[name][0], prog[name][1])
                     for name, entry, dev, size, sha in rows)

notes = open(rel + '/CATATAN.txt', 'rb').read() if os.path.isfile(rel + '/CATATAN.txt') else b''
zis = {}
with zipfile.ZipFile(zpath, 'w', zipfile.ZIP_STORED, allowZip64=True) as zf:
    def add_small(name, data, mode):
        zi = zinfo(name, mode); zf.writestr(zi, data); zis[name] = zi
    # fixed-length placeholder for update-binary -> overwritten later
    ub_ph = pad(make_ub(make_table({}), 1, len(manifest_b)))
    add_small(UBNAME, ub_ph, 0o755)
    add_small('META-INF/com/google/android/updater-script', '# update-binary is a shell script; this file is intentionally empty\n', 0o644)
    add_small('README.txt', readme, 0o644)
    add_small('MANIFEST.txt', manifest, 0o644)
    add_small('SHA256SUMS', open(rel + '/SHA256SUMS', 'rb').read(), 0o644)
    if notes:
        add_small('RELEASE-NOTES.txt', notes, 0o644)
    for name, entry, dev, size, sha in sorted(rows, key=lambda r: r[3]):   # small ones first
        zi = zinfo(entry, 0o644); zi.file_size = size
        h = hashlib.sha256(); t0 = time.time()
        with open('%s/%s' % (rel, entry), 'rb') as f, zf.open(zi, 'w', force_zip64=(size >= (1 << 31) or force_all)) as w:
            while True:
                b = f.read(8 << 20)
                if not b: break
                h.update(b); w.write(b)
        if h.hexdigest() != sha:
            fail('%s: file hash (%s) is NOT the one in SHA256SUMS (%s)' % (entry, h.hexdigest(), sha))
        zis[entry] = zi
        print('   added %-11s %14d B  sha256 matches  (%.0f s)' % (entry, size, time.time() - t0), flush=True)
    zf.fp.flush()

    # data position of every entry (local headers are final once the entries are closed)
    pos = {e: data_start(zpath, zis[e]) for _, e, _, _, _ in rows}
    mpos = data_start(zpath, zis['MANIFEST.txt'])
    table = make_table(pos)
    assert "'" not in table

    # 6. produce the final update-binary and audit it
    ub = make_ub(table, mpos + 1, len(manifest_b))
    left = re.findall(r'@[A-Z0-9_]+@', ub)
    if left:
        fail('placeholders left over: %s' % left)
    # Audit 1: no forbidden partition in the code. The two tables are blanked first; the filesystem table is checked row by row.
    ub_notables = re.sub(r"(?s)\b(FSTABLE|TABLE)='[^']*'", r"\1=''", ub)
    bad = re.findall(r'(?i)\b(odm|omr|optics|prism|keystorage)\b|sda(?:6|28|29|30|32)\b', ub_notables)
    if bad:
        fail('update-binary mentions forbidden partitions outside its tables: %s' % bad)
    for r_ in fsrows:
        nm, mp_, ty_, ac_, sd_ = r_.split('|')
        if nm == 'keystorage' or sd_ == 'sda6':
            fail('filesystem table contains keystorage/sda6')
        if ac_ == 'fix' and (nm not in FIX_SDA or sd_ != FIX_SDA[nm] or 'ext4' not in ty_.split(',')):
            fail('filesystem table row may not be a fix row: %s' % r_)
        if ac_ not in ('fix', 'warn'):
            fail('bad action in %s' % r_)
    # Audit 2: mksh traps proven on this device (here-documents, two-digit fd redirection) and unzip/ziptool (aborts on big entries)
    code = '\n'.join(l for l in ub.split('\n') if not l.lstrip().startswith('#'))
    if '<<' in code:
        fail('update-binary uses a here-document (<<); mksh on Android needs a TMPDIR that is not writable in TWRP')
    if re.search(r'>&\s*(\$|[0-9]{2})|<&\s*(\$|[0-9]{2})', code):
        fail('update-binary uses >&NN / >&$VAR redirection; mksh rejects two-digit fds')
    if re.search(r'\b(unzip|ziptool)\b', code):
        fail('update-binary uses unzip/ziptool; it aborts on the 8.9 GB entry in this TWRP')
    # Audit 3: write sites. dd of= exactly twice (16 MiB self-test to /tmp, the partition write), mke2fs only through "$MKE2FS"
    # (once to look it up, once to run it), and no other formatting/partitioning tool at all.
    if len(re.findall(r'\bof=', code)) != 2:
        fail('expected exactly two dd of= (self-test and partition write), found %d' % len(re.findall(r'\bof=', code)))
    if re.search(r'\b(mkfs|mkfs\.\w+|blkdiscard|wipefs|make_f2fs|sload_f2fs|sgdisk|parted|fdisk)\b', code):
        fail('update-binary names a formatting/partitioning tool')
    for l_ in code.split('\n'):    # the literal word mke2fs may only appear in the assignment or inside a screen message
        if re.search(r'\bmke2fs\b', l_) and not (l_.startswith('MKE2FS=mke2fs') or l_.lstrip().startswith('say "')):
            fail('mke2fs is used outside "$MKE2FS": %s' % l_.strip())
    if code.count('"$MKE2FS"') != 2 or "MKE2FS_OPTS='-t ext4 -F'" not in code:
        fail('unexpected mke2fs usage')
    if len(rows) != len(EXPECT) or ub.count('\n') < 100:
        fail('unexpected number of table rows')
    targets = sorted(set(re.findall(r'^([a-z0-9]+)\|[a-z0-9.]+\|(sda\d+)\|', table, re.M)))
    if sorted((n, d) for n, _, d in EXPECT) != targets:
        fail('target table differs from the expected one')
    ub_b = pad(ub)
    if len(ub_b) != len(ub_ph):
        fail('length of update-binary changed')
    tmp = out + '/.update-binary.check'
    open(tmp, 'wb').write(ub_b)
    r = subprocess.run(['sh', '-n', tmp], capture_output=True, text=True)
    os.remove(tmp)
    if r.returncode:
        fail('update-binary syntax is invalid: ' + r.stderr)
    print('-- update-binary: %d B (fixed space %d B), no forbidden partitions / here-documents / two-digit fds / unzip, only two dd of= and one mke2fs call site, sh syntax OK'
          % (len(ub), PADLEN))
    print('   image targets: %s' % ', '.join('%s=%s' % t for t in targets))
    print('   filesystem rows: %s' % '; '.join(fsrows))
    print('-- byte positions (1-based): ' + ', '.join('%s=%d' % (e, pos[e] + 1) for _, e, _, _, _ in rows) + ', MANIFEST.txt=%d' % (mpos + 1))
    # overwrite the placeholder in place: data, CRC in the local header, CRC in the central directory (ZipInfo.CRC)
    zi_ub = zis[UBNAME]
    ds = data_start(zpath, zi_ub)
    crc = zlib.crc32(ub_b) & 0xffffffff
    fp = zf.fp; cur = fp.tell()
    fp.seek(ds); fp.write(ub_b)
    fp.seek(zi_ub.header_offset + 14); fp.write(struct.pack('<I', crc))
    fp.seek(cur); fp.flush()
    zi_ub.CRC = crc

# 7. verify the zip: CRC of every entry, update-binary/MANIFEST content, zip hash, and EVERY byte range the script will read
with zipfile.ZipFile(zpath) as zf:
    bad = zf.testzip()
    if bad: fail('CRC of entry is broken: ' + bad)
    if zf.read(UBNAME) != ub_b: fail('update-binary in the zip differs from the one built')
    if zf.getinfo(UBNAME).header_offset != 0: fail('update-binary is not the first entry')
    if zf.read('MANIFEST.txt').decode() != manifest: fail('MANIFEST in the zip differs')
    names = zf.namelist()
    z64 = [i.filename for i in zf.infolist() if i.header_offset >= (1 << 32) or i.file_size >= (1 << 32)]
    for _, e, _, size, sha in rows:     # positions according to the zip central directory must equal the ones in the table
        zi = zf.getinfo(e)
        if data_start(zpath, zi) != pos[e] or zi.file_size != size:
            fail('position/size of %s according to the zip differs from the table' % e)
print('-- zip: %d entries, all CRCs OK; entries with zip64 numbers: %s' % (len(names), ', '.join(z64) or '(none, total < 4 GB)'))
ranges = sorted([(pos[e], size, sha, e, hashlib.sha256()) for _, e, _, size, sha in rows] +
                [(mpos, len(manifest_b), manifest_sha, 'MANIFEST.txt', hashlib.sha256())], key=lambda r: r[0])
zh = hashlib.sha256(); at = 0
with open(zpath, 'rb') as f:
    for b in iter(lambda: f.read(8 << 20), b''):
        zh.update(b); end = at + len(b)
        for off, ln, _, _, hh in ranges:
            lo, hi = max(off, at), min(off + ln, end)
            if lo < hi:
                hh.update(b[lo - at:hi - at])
        at = end
for off, ln, sha, nm, hh in ranges:
    if hh.hexdigest() != sha:
        fail('byte range of %s (position %d, %d B) read straight from the zip: sha256 %s, expected %s' % (nm, off + 1, ln, hh.hexdigest(), sha))
print('-- the byte range of every image and of MANIFEST read straight from the zip (the way the script does it in TWRP): all sha256 match')
open(zpath + '.sha256', 'w').write('%s  %s\n' % (zh.hexdigest(), zipname))
print('-- %s  %d B  sha256 %s' % (zipname, os.path.getsize(zpath), zh.hexdigest()))
PYEOF
rc=$?
[ $rc -eq 0 ] || { echo "!! failed (rc=$rc); removing $OUT"; rm -rf "$OUT"; exit 1; }

echo "== re-reading the largest entry with other tools, with exactly the commands the script runs in TWRP (tail | head and dd iflag=skip_bytes,count_bytes)"
if command -v unzip >/dev/null; then
  rows=$(unzip -q -p "$OUT/$ZIPNAME" META-INF/com/google/android/update-binary | grep -oE '[a-z0-9]+\|[a-z0-9.]+\|sda[0-9]+\|[0-9]+\|[0-9a-f]{64}\|[0-9]+\|[0-9]+\|[0-9.]+\|[0-9.]+')
  line=$(printf '%s\n' "$rows" | awk -F'|' '$4+0>m{m=$4+0; l=$0} END{print l}')
  IFS='|' read -r bn be bd bl bs bo bz bp1 bp2 <<<"$line"
  [ "$((bz + 1))" = "$bo" ] || { echo "!! dd position ($bz) and tail position ($bo) are inconsistent"; exit 1; }
  got=$(tail -c +"$bo" "$OUT/$ZIPNAME" | head -c "$bl" | sha256sum | cut -d' ' -f1)
  [ -n "$bs" ] && [ "$got" = "$bs" ] && echo "   $be ($bl B): tail -c +$bo | head -c $bl: sha256 matches" || { echo "!! $be via tail|head does NOT match (want=$bs got=$got)"; exit 1; }
  got2=$(dd if="$OUT/$ZIPNAME" iflag=skip_bytes,count_bytes skip="$bz" count="$bl" ibs=4M obs=4M 2>/dev/null | sha256sum | cut -d' ' -f1)
  [ "$got2" = "$bs" ] && echo "   $be ($bl B): dd iflag=skip_bytes,count_bytes skip=$bz count=$bl: sha256 matches" || { echo "!! $be via dd does NOT match (want=$bs got=$got2)"; exit 1; }
else
  echo "   (unzip is not installed, skipped)"
fi
chmod 444 "$OUT/$ZIPNAME" "$OUT/$ZIPNAME.sha256"
echo "== done"; ls -lh "$OUT"
