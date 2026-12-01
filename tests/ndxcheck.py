#!/usr/bin/env python3
"""Independent structural check of dBase III .ndx files (not using MKDBF).
Usage: ndxcheck.py [--minfill] file.ndx [...]
--minfill also requires every node except the root to be at least half full
(true for indexes built and edited by MKDBF, not necessarily for other tools)
Checks: header geometry, every block reachable exactly once from the root,
all leaves at one depth, keys ascending, each branch key equal to the highest
key below its child, node sizes within the limits.  Unused blocks (left by
deleted nodes) are reported but allowed."""
import struct, sys

MINFILL = '--minfill' in sys.argv

def check(fn):
    d = open(fn, 'rb').read()
    errs = []
    root, nxt, _, kl, kpn, dt, ks = struct.unpack('<IIIHHHH', d[:20])
    if len(d) != nxt * 512: errs.append(f'file has {len(d)//512} blocks, header says {nxt}')
    if ks % 4 or ks < kl + 8: errs.append(f'key size {ks} for key length {kl}')
    if kpn > 504 // ks and dt is None: pass
    seen = {}
    leaf_depths = set()
    def key(blk, i):
        o = blk*512 + 4 + i*ks + 8
        k = d[o:o+kl]
        return struct.unpack('<d', k)[0] if dt else k
    def walk(blk, depth):
        if blk in seen or blk < 1 or blk >= nxt:
            errs.append(f'block {blk} bad or visited twice'); return None
        seen[blk] = depth
        n = struct.unpack('<I', d[blk*512:blk*512+4])[0]
        if n > kpn: errs.append(f'block {blk} has {n} keys > {kpn}')
        if 4 + n*ks > 512: errs.append(f'block {blk} overflows'); return None
        ents = [struct.unpack('<II', d[blk*512+4+i*ks: blk*512+12+i*ks]) for i in range(n)]
        first_child = struct.unpack('<I', d[blk*512+4: blk*512+8])[0]
        leaf = first_child == 0
        if MINFILL and blk != root:
            need = (kpn + 1) // 2 if leaf else kpn // 2
            if n < need: errs.append(f'block {blk}: {n} keys, under the minimum of {need}')      # a branch can have 0 keys (one pointer) after deletes
        if leaf:
            leaf_depths.add(depth)
            if any(c != 0 for c, r in ents): errs.append(f'block {blk} mixed leaf')
            ks_ = [key(blk, i) for i in range(n)]
            if ks_ != sorted(ks_): errs.append(f'block {blk} leaf keys unsorted')
            return (ks_[0], ks_[-1], n) if n else (None, None, 0)
        last = None; total = 0; lo = None
        for i in range(n + 1):
            child = struct.unpack('<I', d[blk*512+4+i*ks: blk*512+8+i*ks])[0]
            r = walk(child, depth + 1)
            if r is None: return None
            f, l, c = r; total += c
            if lo is None: lo = f
            if last is not None and f < last: errs.append(f'block {blk}: child {i} starts below previous child')
            if i < n:
                if key(blk, i) != l: errs.append(f'block {blk}: branch key {i} != highest key below ({key(blk,i)!r} vs {l!r})')
            last = l
        return (lo, last, total)
    r = walk(root, 1)
    if r is None: r = (None, None, 0); leaf_depths.add(0)
    orphans = nxt - 1 - len(seen)      # blocks of deleted nodes are not reused
    if orphans < 0: errs.append('more blocks reachable than in file')
    if len(leaf_depths) != 1: errs.append(f'leaves at depths {sorted(leaf_depths)}')
    print(f'{fn}: keys={r[2] if r else "?"} depth={max(leaf_depths) if leaf_depths else "?"} blocks={nxt-1} kpn={kpn} ks={ks}', f'unused={orphans}', 'OK' if not errs else 'PROBLEMS')
    for e in errs[:10]: print('  ', e)
    return not errs

ok = all([check(f) for f in sys.argv[1:] if not f.startswith('--')])
sys.exit(0 if ok else 1)
