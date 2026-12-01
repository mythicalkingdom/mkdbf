#!/usr/bin/env python3
"""Independent structure check of FoxPro CDX files (does not use MKIdxCdx).
Usage: cdxcheck.py [--strict] file.cdx [...]

Walks the tag directory and every tag, decoding the compressed leaf pages with
its own code, and checks: pages are 512 byte aligned and inside the file; every
leaf is at one depth; sibling pointers are consistent; keys ascend (equal keys
by record number unless the tag is unique); each branch entry holds the last
key and record number of its child; leaf header fields agree with each other
(masks and bit counts add up to the packed width, free space is the real gap).
--strict also requires that every page in the file is reachable (nothing left
over), which holds for files MKIdxCdxW writes but not for files edited by FoxPro."""
import struct, sys

STRICT = '--strict' in sys.argv

def check(fn):
    d = open(fn, 'rb').read()
    errs = []
    npg = len(d) // 512
    seen = set()

    def err(m):
        if len(errs) < 12: errs.append(m)

    def page(o):
        if o < 0 or o % 512 or o + 512 > len(d):
            err(f'bad page offset {o}'); return None
        if o in seen: err(f'page {o} reached twice')
        seen.add(o)
        return d[o:o + 512]

    def decode_leaf(p, kl, o, fill=b' '):
        attr, n = struct.unpack('<HH', p[:4])
        free, recm = struct.unpack('<HI', p[12:18])
        dupm, trlm, rb, db, tb, hold = p[18:24]
        if rb + db + tb != hold * 8: err(f'leaf {o}: bits {rb}+{db}+{tb} != 8*{hold}')
        if recm != (1 << rb) - 1 or dupm != (1 << db) - 1 or trlm != (1 << tb) - 1:
            err(f'leaf {o}: masks do not match bit counts')
        out = []; prev = b''; end = 512
        for i in range(n):
            v = int.from_bytes(p[24 + i * hold:24 + (i + 1) * hold], 'little')
            rec = v & recm; v >>= rb
            dup = v & dupm; v >>= db
            trl = v & trlm
            take = kl - dup - trl
            if take < 0 or (i == 0 and dup): err(f'leaf {o}: bad dup/trail at entry {i}'); return None
            end -= take
            if end < 24 + n * hold: err(f'leaf {o}: key data overlaps entries'); return None
            out.append((prev[:dup] + p[end:end + take] + fill * trl, rec))
            prev = out[-1][0]
        if free != end - (24 + n * hold): err(f'leaf {o}: free space {free}, actual {end - (24 + n * hold)}')
        return out

    def tag(hdr_off, name, is_dir):
        # the byte that fills dropped trailing key bytes is a blank for text and a zero
        # for numbers; the tag does not say which, so accept a tag that is consistent either way
        saved = list(errs); saved_seen = set(seen)
        first = tag1(hdr_off, name, is_dir, b' ')
        if len(errs) == len(saved): return first
        e1 = list(errs); errs[:] = saved; seen.clear(); seen.update(saved_seen)
        second = tag1(hdr_off, name, is_dir, b'\0')
        if len(errs) > len(saved): errs[:] = saved + e1[len(saved):]
        return second

    def tag1(hdr_off, name, is_dir, fill):
        h = d[hdr_off:hdr_off + 1024]
        if len(h) < 1024: err(f'{name}: header beyond file'); return 0
        root = struct.unpack('<I', h[0:4])[0]
        kl = struct.unpack('<H', h[12:14])[0]
        opt = h[14]; unique = opt & 1
        if h[15] not in (0, 1): err(f'{name}: signature {h[15]}')   # 0 in FoxPro 2.x files, 1 in Visual FoxPro
        if not is_dir:
            pool = h[512:].split(b'\0')
            if struct.unpack('<H', h[504:506])[0] != len(pool[0]) + 1 or struct.unpack('<H', h[510:512])[0] != len(pool[0]) + 1:
                err(f'{name}: expression length fields')
            hasfor = bool(opt & 8)
            if hasfor != bool(pool[1]): err(f'{name}: FOR flag and FOR expression disagree')
        leaves = []                      # (offset, left, right, entries)
        def walk(o, depth):
            p = page(o)
            if p is None: return None
            attr, n, left, right = struct.unpack('<HHii', p[:12])
            if attr & 2:
                ents = decode_leaf(p, kl, o, fill)
                if ents is None: return None
                leaves.append((o, left, right, ents, attr))
                leaf_depths.add(depth)
                if o == root and (attr & 3) != 3: err(f'{name}: root leaf has attr {attr}')
                if o != root and (attr & 3) != 2: err(f'{name}: leaf {o} attr {attr}')
                return (ents[-1] if ents else (None, None))
            if (o == root) != (attr == 1) and not (o == root and attr == 0):
                err(f'{name}: branch {o} attr {attr}')
            last = None
            for i in range(n):
                q = 12 + i * (kl + 8)
                key = p[q:q + kl]; rec, child = struct.unpack('>II', p[q + kl:q + kl + 8])
                lk = walk(child, depth + 1)
                if lk is None: return None
                if lk[0] != key and lk[0].rstrip(b' \0') != key.rstrip(b' \0') or lk[1] != rec:
                    err(f'{name}: branch {o} entry {i} holds {key[:12]!r}/{rec}, child ends {lk[0][:12] if lk[0] else None!r}/{lk[1]}')
                last = lk
            return last
        leaf_depths = set()
        walk(root, 1)
        if len(leaf_depths) > 1: err(f'{name}: leaves at depths {sorted(leaf_depths)}')
        total = 0; prevk = None
        for i, (o, left, right, ents, attr) in enumerate(leaves):
            if (left == -1) != (i == 0) or (left != -1 and left != leaves[i - 1][0]): err(f'{name}: leaf {o} left sibling {left}')
            if (right == -1) != (i == len(leaves) - 1) or (right != -1 and right != leaves[i + 1][0]): err(f'{name}: leaf {o} right sibling {right}')
            for k, rec in ents:
                key = k.rstrip(b'\0 ') if False else k
                if prevk is not None:
                    pk, prec = prevk
                    kk = k.replace(b'\0', b' ') if not is_dir and False else k
                    if (k, rec) < (pk, prec) and not (k.rstrip(b' \0') == pk.rstrip(b' \0') and rec >= prec):
                        err(f'{name}: keys out of order at leaf {o}')
                prevk = (k, rec); total += 1
        return total

    h = d[0:1024]
    root = struct.unpack('<I', h[0:4])[0]
    if h[14] != 0xE0 and h[14] != 0xEC: err(f'compound header options {h[14]:#x}')
    tags = []
    # directory: a tag whose keys are names
    n_dir = tag(0, 'directory', True)
    # read the directory entries with the same decoder
    ents_all = []
    def collect(o):
        p = d[o:o + 512]; attr, n = struct.unpack('<HH', p[:4])
        if attr & 2:
            kl = struct.unpack('<H', h[12:14])[0]
            return decode_leaf_quiet(p, kl)
        out = []
        kl = struct.unpack('<H', h[12:14])[0]
        for i in range(n):
            q = 12 + i * (kl + 8); child = struct.unpack('>I', p[q + kl + 4:q + kl + 8])[0]
            out += collect(child)
        return out
    def decode_leaf_quiet(p, kl):
        n = struct.unpack('<H', p[2:4])[0]; recm = struct.unpack('<I', p[14:18])[0]
        rb, db, tb, hold = p[20:24]; dupm = p[18]; trlm = p[19]
        out = []; prev = b''; end = 512
        for i in range(n):
            v = int.from_bytes(p[24 + i * hold:24 + (i + 1) * hold], 'little')
            rec = v & recm; v >>= rb; dup = v & dupm; v >>= db; trl = v & trlm
            take = kl - dup - trl; end -= take
            k = prev[:dup] + p[end:end + take] + b' ' * trl
            out.append((k, rec)); prev = k
        return out
    names = [(k.rstrip(b' \0').decode(), rec) for k, rec in collect(root)]
    info = []
    for name, off in names:
        c = tag(off, name, False)
        info.append(f'{name}={c}')
    if STRICT:
        orphan = npg - len(seen) - 0
        # header pages: the compound header (2) and each tag header (2) are not "pages" walked above
        hdr_pages = 2 + 2 * len(names)
        if npg - len(seen) - hdr_pages != 0: err(f'{npg - len(seen) - hdr_pages} pages not reachable')
    print(f'{fn}: tags {len(names)} [{" ".join(info)}]', 'OK' if not errs else 'PROBLEMS')
    for e in errs: print('  ', e)
    return not errs

ok = all([check(f) for f in sys.argv[1:] if not f.startswith('--')])
sys.exit(0 if ok else 1)
