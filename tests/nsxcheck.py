#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Independent structure check of NSX files (does not use MKDBF).

Usage: nsxcheck.py file.nsx ...

Checks, for every tag: header fields, every reachable page is a page of the tree (each
reached once), all leaves at the same depth, leaf keys decompress and the used-area
offset matches, keys in order (equal keys in record order), every record number once.
Prints "<file>: OK ..." or "<file>: PROBLEMS" with the list."""
import struct, sys

def rle(b):
    out = bytearray(); i = 0
    while i < len(b):
        if b[i] == 0xff:
            if i + 1 >= len(b): raise ValueError('FF at end of run length data')
            if b[i + 1] == 1: out.append(0xff); i += 2
            else:
                if i + 2 >= len(b): raise ValueError('short FF run')
                out += bytes([b[i + 2]]) * b[i + 1]; i += 3
        else: out.append(b[i]); i += 1
    return bytes(out)

def check(path):
    d = open(path, 'rb').read(); bad = []; info = []
    if len(d) % 1024 or len(d) < 2048: return ['size %d is not a whole number of 1024 byte pages' % len(d)], ''
    sig, flags, ntags, ver, free, fsize = struct.unpack('<BBHHII', d[:14])
    if sig != 0x69: bad.append('signature %02x' % sig)
    if fsize != len(d): bad.append('file size field %d, file is %d' % (fsize, len(d)))
    if ntags > 50: bad.append('%d tags' % ntags); return bad, ''
    for t in range(ntags):
        o = 14 + t * 16
        name = d[o:o + 12].split(b'\0')[0].decode('latin1')
        hoff = struct.unpack('<I', d[o + 12:o + 16])[0]
        if hoff % 1024 or hoff < 1024 or hoff + 1024 > len(d): bad.append('%s: tag header offset %d' % (name, hoff)); continue
        h = d[hoff:hoff + 1024]
        hs, hf, root, kt, ks, uniq, desc = struct.unpack('<BBIHHHH', h[:14])
        if hs != 0x69: bad.append('%s: tag signature' % name)
        if not 1 <= ks <= 250: bad.append('%s: key size %d' % (name, ks)); continue
        trail = b'\0' if kt in (2, 8, 0x20, 0x40) else b' '
        if kt not in (2, 8, 0x20, 0x40, 0x80, 0x400): bad.append('%s: key type %x' % (name, kt))
        if root % 1024 or root < 1024 or root >= len(d): bad.append('%s: root %d' % (name, root)); continue
        seen = set(); depths = set(); recs = []; prev = [b'']; last = [None]

        def walk(off, depth, ctx):
            if off in seen: bad.append('%s: page %d reached twice' % (name, off // 1024)); return ctx
            if off % 1024 or off < 1024 or off + 1024 > len(d): bad.append('%s: bad page pointer %d' % (name, off)); return ctx
            seen.add(off); pg = d[off:off + 1024]
            nid = pg[0]
            if nid > 3: bad.append('%s: page %d node id %d' % (name, off // 1024, nid)); return ctx
            if (nid & 1) != (1 if off == root else 0): bad.append('%s: page %d root flag' % (name, off // 1024))
            def emit(key, rec):
                cur = (key, rec)
                if last[0] is not None and cur < last[0]:
                    bad.append('%s: keys out of order at record %d' % (name, rec))
                last[0] = cur; recs.append(rec)
            if nid & 2 == 0:
                kc, low = struct.unpack('<HI', pg[2:8])
                if 8 + kc * (8 + ks) > 1024: bad.append('%s: branch page %d too full' % (name, off // 1024)); return ctx
                c = walk(low, depth + 1, ctx); p = 8
                for _ in range(kc):
                    ch, rec = struct.unpack('<II', pg[p:p + 8]); key = pg[p + 8:p + 8 + ks]
                    emit(key, rec); c = walk(ch, depth + 1, key); p += 8 + ks
                return c
            rl, kc, used = pg[1], *struct.unpack('<HH', pg[2:6])
            if not 1 <= rl <= 4 or used > 1024 or used < 6: bad.append('%s: leaf %d header' % (name, off // 1024)); return ctx
            depths.add(depth); p = 6; prevk = ctx
            try:
                for _ in range(kc):
                    rec = int.from_bytes(pg[p:p + rl], 'little'); size = pg[p + rl] or 256
                    if size == rl + 1: key = prevk
                    else:
                        dup = pg[p + rl + 1]; l = size - rl - 2; data = pg[p + rl + 2:p + rl + 2 + l]
                        if dup > ks: raise ValueError('dup count %d > key size' % dup)
                        rest = data if l == ks - dup else rle(data)
                        key = (prevk[:dup] + rest)
                        if len(key) > ks: raise ValueError('key longer than key size')
                        key = key.ljust(ks, trail)
                    emit(key, rec); prevk = key; p += size
            except (ValueError, IndexError) as e:
                bad.append('%s: leaf %d: %s' % (name, off // 1024, e)); return ctx
            if p != used: bad.append('%s: leaf %d used area %d, keys end at %d' % (name, off // 1024, used, p))
            return prevk
        walk(root, 1, b'')
        if len(depths) > 1: bad.append('%s: leaves at depths %s' % (name, sorted(depths)))
        if len(recs) != len(set(recs)): bad.append('%s: a record number appears twice' % name)
        if 0 in recs: bad.append('%s: record number 0' % name)
        info.append('%s %d keys h%d' % (name, len(recs), max(depths) if depths else 0))
    return bad, ', '.join(info)

rc = 0
for p in sys.argv[1:]:
    bad, info = check(p)
    if bad:
        rc = 1
        print('%s: PROBLEMS' % p)
        for b in bad[:10]: print('   ', b)
    else:
        print('%s: OK %s' % (p, info))
sys.exit(rc)
