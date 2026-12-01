#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Independent structure check of Clipper NTX files (does not use MKDBF).

Usage: ntxcheck.py [--minfill] file.ntx ...

Checks: header fields agree with each other, every reachable page is a page of
the tree, all leaves are at the same depth, keys are in order (equal keys in
record order), every record number appears once, and no page is reached twice.
--minfill also requires every page except the root to hold at least half the maximum
number of keys (true of files changed key by key by MKIdxNtx, which keeps pages that full).
Prints "<file>: OK ..." or "<file>: PROBLEMS" with the list."""
import struct, sys

MINFILL = '--minfill' in sys.argv

def check(path):
    d = open(path, 'rb').read()
    bad = []
    if len(d) % 1024 or len(d) < 2048:
        return ['size %d is not a whole number of 1024 byte pages' % len(d)], ''
    sig, ver, root, unused, isz, ksz, dec, mk, half = struct.unpack('<HHIIHHHHH', d[:22])
    if sig & 0xFFF8: bad.append('signature %04x' % sig)
    if isz != ksz + 8: bad.append('item size %d != key size %d + 8' % (isz, ksz))
    if mk != ((1022 // (ksz + 10)) - 1) & ~1: bad.append('max keys %d unexpected for key size %d' % (mk, ksz))
    if half != mk // 2: bad.append('half page %d' % half)
    base = 2 + 2 * (mk + 1)
    if base + (mk + 1) * isz > 1024: bad.append('page cannot hold max keys')
    if root % 1024 or root == 0 or root >= len(d): bad.append('root %d' % root); return bad, ''
    seen = set(); recs = []; depths = set(); prev = [None]; stats = [0]

    def walk(off, depth):
        if off in seen: bad.append('page %d reached twice' % (off // 1024)); return
        if off % 1024 or off < 1024 or off + 1024 > len(d): bad.append('bad page pointer %d' % off); return
        seen.add(off)
        pg = d[off:off + 1024]
        n = struct.unpack('<H', pg[:2])[0]
        if n > mk: bad.append('page %d has %d keys, max %d' % (off // 1024, n, mk)); return
        if MINFILL and off != root and n < mk // 2: bad.append('page %d has only %d keys, half is %d' % (off // 1024, n, mk // 2))
        offs = struct.unpack('<%dH' % (mk + 1), pg[2:2 + 2 * (mk + 1)])
        if len(set(offs)) != mk + 1: bad.append('page %d offset table has duplicates' % (off // 1024))
        for o in offs:
            if o < base or o + isz > 1024 or (o - base) % isz: bad.append('page %d offset %d' % (off // 1024, o)); return
        leafness = struct.unpack('<I', pg[offs[0]:offs[0] + 4])[0] == 0
        for i in range(n + 1):
            o = offs[i]
            ch, rec = struct.unpack('<II', pg[o:o + 8])
            if (ch == 0) != leafness: bad.append('page %d mixes leaf and branch items' % (off // 1024)); return
            if ch: walk(ch, depth + 1)
            elif i == n: continue            # the spare item after the last key of a leaf
            if i < n:
                key = pg[o + 8:o + 8 + ksz]
                cur = (key, rec)
                if prev[0] is not None and cur[0] < prev[0][0]:
                    bad.append('keys out of order at record %d' % rec)
                elif prev[0] is not None and cur[0] == prev[0][0] and rec < prev[0][1]:
                    bad.append('equal keys out of record order at record %d' % rec)
                prev[0] = cur
                recs.append(rec)
        if leafness: depths.add(depth)
        stats[0] += 1
    walk(root, 1)
    if len(depths) > 1: bad.append('leaves at depths %s' % sorted(depths))
    if len(recs) != len(set(recs)): bad.append('a record number appears twice')
    if recs and (min(recs) < 1): bad.append('record number 0')
    return bad, '%d keys, %d pages, height %d' % (len(recs), stats[0], max(depths) if depths else 0)

rc = 0
for p in [a for a in sys.argv[1:] if not a.startswith('--')]:
    bad, info = check(p)
    if bad:
        rc = 1
        print('%s: PROBLEMS' % p)
        for b in bad[:10]: print('   ', b)
    else:
        print('%s: OK %s' % (p, info))
sys.exit(rc)
