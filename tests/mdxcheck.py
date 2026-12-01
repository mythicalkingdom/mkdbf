#!/usr/bin/env python3
"""Independent structure check of dBase MDX files (does not use MKIdxMdx).
Usage: mdxcheck.py [--strict] file.mdx [...]

Checks the 3072 byte header and the tag table (43 byte entries; the tag names
form a binary tree through the left/right/parent bytes), each tag header, and
each tag's tree: pages inside the file, all leaves at one depth, keys ascending
(equal keys by record number), every branch entry holding the highest key of its
child, entry counts within the page capacity.  --strict also requires that every
block of the file is accounted for (nothing unused), true for files MKIdxMdxW
writes."""
import struct, sys

STRICT = '--strict' in sys.argv

def check(fn):
    d = open(fn, 'rb').read()
    errs = []
    def err(m):
        if len(errs) < 12: errs.append(m)
    nblk = len(d) // 512
    if len(d) % 512: err('file is not a whole number of blocks')
    if d[0] not in (2, 3): err(f'version {d[0]}')
    if struct.unpack('<H', d[20:22])[0] != 2 or struct.unpack('<H', d[22:24])[0] != 1024:
        err('page size fields')
    if d[25] != 48 or d[26] != 43: err('tag table geometry')
    ntags = struct.unpack('<H', d[28:30])[0]
    if struct.unpack('<I', d[32:36])[0] != nblk: err(f'header says {struct.unpack("<I", d[32:36])[0]} blocks, file has {nblk}')
    used = set(range(6))
    tags = []
    for k in range(ntags):
        e = d[555 + 43 * k:555 + 43 * (k + 1)]
        tags.append((struct.unpack('<I', e[:4])[0], e[4:37].split(b'\0')[0].decode('latin1'),
                     e[38], e[39], e[40], e[42:43].decode('latin1')))
    # the name tree: following left/right from the first tag must visit them all in sorted order
    def inorder(i, out):
        if i == 0: return
        _, name, l, r, p, _t = tags[i - 1]
        inorder(l, out); out.append(name); inorder(r, out)
    order = []
    if tags: inorder(1, order)
    if tags and order != sorted(n for _, n, *_ in tags) or len(order) != len(tags):
        err('tag name tree is not in order or does not reach every tag')
    for i, (pg, name, l, r, p, t) in enumerate(tags, 1):
        for c in (l, r):
            if c and tags[c - 1][4] != i: err(f'{name}: child {c} does not point back')
    total = {}
    for pg, name, l, r, par, ktype in tags:
        if pg < 6 or (pg + 2) * 512 > len(d): err(f'{name}: header block {pg}'); continue
        used.update((pg, pg + 1))
        h = d[pg * 512:pg * 512 + 1024]
        root, plen = struct.unpack('<II', h[:8])
        kl, maxk, _, es = struct.unpack('<HHHH', h[12:20])
        if plen != 2 or h[8] != 0x10 or h[9:10].decode('latin1') != ktype: err(f'{name}: header fields / key type')
        if es != kl + 4 or maxk != (1024 - 12) // es: err(f'{name}: entry size {es}, max keys {maxk}')
        if not (6 <= root and (root + 2) * 512 <= len(d)): err(f'{name}: root {root}'); continue
        depths = set(); leaf_keys = []
        def page(b):
            if b in used and b not in (root,) and False: pass
            if b < 6 or (b + 2) * 512 > len(d): err(f'{name}: page {b} outside the file'); return None
            used.update((b, b + 1))
            return d[b * 512:b * 512 + 1024]
        def walk(b, depth, height):
            p = page(b)
            if p is None: return None
            n = struct.unpack('<I', p[:4])[0]
            if n > maxk: err(f'{name}: page {b} has {n} entries'); return None
            right = struct.unpack('<I', p[8 + n * es:12 + n * es])[0] if 8 + n * es + 4 <= 1024 else 0
            branch = (depth < height) if height else (right != 0 and 6 <= right and (right + 2) * 512 <= len(d))
            if not branch:
                ents = [(p[8 + i * es + 4:8 + i * es + 4 + kl], struct.unpack('<I', p[8 + i * es:12 + i * es])[0]) for i in range(n)]
                depths.add(depth)
                leaf_keys.extend(ents)
                return ents[-1] if ents else (None, None)
            last = None
            kids = [(struct.unpack('<I', p[8 + i * es:12 + i * es])[0], p[8 + i * es + 4:8 + i * es + 4 + kl]) for i in range(n)]
            kids.append((right, None))
            for i, (c, key) in enumerate(kids):
                lk = walk(c, depth + 1, height)
                if lk is None: return None
                if key is not None and lk[0] != key: err(f'{name}: branch {b} entry {i} key differs from the end of its child')
                last = lk
            return last
        # find the height by following the first pointer
        height = 0; b = root
        while True:
            p = d[b * 512:b * 512 + 1024]; n = struct.unpack('<I', p[:4])[0]
            right = struct.unpack('<I', p[8 + n * es:12 + n * es])[0] if 8 + n * es + 4 <= 1024 else 0
            height += 1
            if right and 6 <= right and (right + 2) * 512 <= len(d):
                b = struct.unpack('<I', p[8:12])[0] if n else right
            else: break
        walk(root, 1, height)
        if len(depths) != 1: err(f'{name}: leaves at depths {sorted(depths)}')
        for (k1, r1), (k2, r2) in zip(leaf_keys, leaf_keys[1:]):
            if (k1, r1) > (k2, r2): err(f'{name}: keys out of order'); break
        total[name] = len(leaf_keys)
    unused = nblk - len(used)
    if STRICT and unused: err(f'{unused} blocks not accounted for')
    print(f'{fn}: tags {ntags} [{" ".join(f"{n}={c}" for n, c in total.items())}] height-ok', 'OK' if not errs else 'PROBLEMS')
    for e in errs: print('  ', e)
    return not errs

ok = all([check(f) for f in sys.argv[1:] if not f.startswith('--')])
sys.exit(0 if ok else 1)
