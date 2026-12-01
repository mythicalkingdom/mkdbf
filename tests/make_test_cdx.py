#!/usr/bin/env python3
"""Make a multi-level CDX file for testcdx.

Usage: make_test_cdx.py outdir        (writes outdir/synthc.cdx and the
synthc.names / .nums / .big lists of the key of every record)

The only real CDX we have (rooms.cdx) has tags of a single page.  This builds
one with branch pages and a numeric key, following the layout read from
rooms.cdx for the header, tag directory, tag headers and compressed leaf pages,
and, for branch pages, the layout used by DBD::XBase (entries of key, record
number and child page offset, the numbers big endian).  It checks the reader's
tree walking and number decoding, not that FoxPro writes them this way.

Tags: NAME (character 12, 5000 entries, lots of repeated prefixes)
      NUM  (numeric 8, 3000 entries incl. negatives)
      BIG  (character 30, 2500 entries, deep tree)"""
import os, random, struct, sys

PG = 512

def build(outdir):
    rnd = random.Random(31337)
    f = bytearray(1024)               # compound header (2 pages), filled in last

    def alloc(n=PG):
        o = len(f); f.extend(bytearray(n)); return o

    def enc_leaf(chunk_info):
        raise NotImplementedError

    def make_leaves(entries, kl, fill):
        """entries: sorted (key bytes of length kl, recno).  returns list of
        (offset, last key, last recno); pages are written to f"""
        maxrec = max(r for _, r in entries)
        rb = max(1, maxrec.bit_length()); db = tb = kl.bit_length()
        hold = (rb + db + tb + 7) // 8
        rmask = (1 << rb) - 1; dmask = (1 << db) - 1; tmask = (1 << tb) - 1
        pages = []; cur = []; used = 24; prev = None
        def flush():
            nonlocal cur, used, prev
            if cur: pages.append(cur)
            cur = []; used = 24; prev = None
        for key, rec in entries:
            dup = 0
            if prev is not None:
                while dup < kl and key[dup] == prev[dup]: dup += 1
            trl = 0
            while trl < kl - dup and key[kl - 1 - trl] == fill: trl += 1
            take = kl - dup - trl
            if used + hold + take > PG:
                flush()
                dup = 0; trl = 0
                while trl < kl and key[kl - 1 - trl] == fill: trl += 1
                take = kl - trl
            cur.append((key, rec, dup, trl, take)); used += hold + take; prev = key
        flush()
        offs = [alloc() for _ in pages]
        out = []
        for i, chunk in enumerate(pages):
            pg = bytearray(PG)
            struct.pack_into('<HHii', pg, 0, 2, len(chunk),
                             offs[i - 1] if i > 0 else -1,
                             offs[i + 1] if i + 1 < len(pages) else -1)
            data_end = PG; entries_end = 24 + len(chunk) * hold
            for j, (key, rec, dup, trl, take) in enumerate(chunk):
                v = (rec & rmask) | ((dup & dmask) << rb) | ((trl & tmask) << (rb + db))
                pg[24 + j * hold:24 + (j + 1) * hold] = v.to_bytes(hold, 'little')
                data_end -= take
                pg[data_end:data_end + take] = key[dup:dup + take]
            assert data_end >= entries_end
            struct.pack_into('<H', pg, 12, data_end - entries_end)
            struct.pack_into('<I', pg, 14, rmask)
            pg[18] = dmask; pg[19] = tmask; pg[20] = rb; pg[21] = db; pg[22] = tb; pg[23] = hold
            o = offs[i]; f[o:o + PG] = pg
            out.append((o, chunk[-1][0], chunk[-1][1]))
        return out

    def make_tree(entries, kl, fill):
        level = make_leaves(entries, kl, fill)
        if len(level) == 1:
            o = level[0][0]; f[o] |= 1; f[o + 1] = 0      # attr 2 -> 3 (root + leaf)
            struct.pack_into('<H', f, o, 3)
            return o
        fan = (PG - 12) // (kl + 8)
        while True:
            nxt = []; groups = [level[i:i + fan] for i in range(0, len(level), fan)]
            offs = [alloc() for _ in groups]
            last = len(groups) == 1
            for i, g in enumerate(groups):
                pg = bytearray(PG)
                struct.pack_into('<HHii', pg, 0, 1 if last else 0, len(g),
                                 offs[i - 1] if i > 0 else -1,
                                 offs[i + 1] if i + 1 < len(groups) else -1)
                for j, (o, key, rec) in enumerate(g):
                    p = 12 + j * (kl + 8)
                    pg[p:p + kl] = key
                    struct.pack_into('>II', pg, p + kl, rec, o)
                f[offs[i]:offs[i] + PG] = pg
                nxt.append((offs[i], g[-1][1], g[-1][2]))
            if last: return offs[0]
            level = nxt

    def tag_header(root, kl, opt, key_expr, for_expr=''):
        o = alloc(1024)
        h = bytearray(1024)
        struct.pack_into('<II', h, 0, root, 0)
        struct.pack_into('<H', h, 12, kl); h[14] = opt; h[15] = 1
        pool = key_expr.encode() + b'\0' + for_expr.encode() + b'\0'
        struct.pack_into('<HHH', h, 504, len(pool), len(for_expr) + 1 if for_expr else 1, len(key_expr) + 1)
        h[512:512 + len(pool)] = pool
        f[o:o + 1024] = h
        return o

    words = [b'ALPHA', b'ALPHABET', b'BRAVO', b'BRAVADO', b'CHARLIE', b'CHAR', b'DELTA', b'DELTOID', b'ECHO', b'FOX']
    n1 = 5000
    names = [rnd.choice(words) + b'%03d' % rnd.randint(0, 150) for _ in range(n1)]
    e1 = sorted((k.ljust(12, b' '), r + 1) for r, k in enumerate(names))
    n2 = 3000
    def numkey(x):
        b = bytearray(struct.pack('>d', x))
        if b[0] & 0x80:
            b = bytearray(255 - c for c in b)
        else:
            b[0] |= 0x80
        return bytes(b)
    nums = [rnd.choice([0.0, 1.0, 2.5, -1.0, 100.0]) if rnd.random() < 0.3 else round(rnd.uniform(-5000, 5000), 2) for _ in range(n2)]
    e2 = sorted((numkey(x), r + 1) for r, x in enumerate(nums))
    n3 = 2500
    big = [b'PREFIX-COMMON-' + bytes(rnd.choice(b'ABCDEFGH') for _ in range(rnd.randint(2, 16))) for _ in range(n3)]
    e3 = sorted((k.ljust(30, b' '), r + 1) for r, k in enumerate(big))

    tags = []
    for name, ents, kl, fill, expr in (('BIG', e3, 30, 32, 'big'), ('NAME', e1, 12, 32, 'name'), ('NUM', e2, 8, 0, 'num')):
        root = make_tree(ents, kl, fill)
        tags.append((name, tag_header(root, kl, 0x60, expr)))
    tags.sort()
    # tag directory: names padded with blanks, record = header offset
    dirroot = make_tree([(n.encode().ljust(10, b' '), o) for n, o in tags], 10, 32)
    h = bytearray(1024)
    struct.pack_into('<II', h, 0, dirroot, 0)
    struct.pack_into('>I', h, 8, 0)
    struct.pack_into('<H', h, 12, 10); h[14] = 0xE0; h[15] = 1
    struct.pack_into('<HHH', h, 504, 1, 1, 1)
    f[0:1024] = h
    os.makedirs(outdir, exist_ok=True)
    open(os.path.join(outdir, 'synthc.cdx'), 'wb').write(bytes(f))
    # what each record's key is, so the test can check every entry
    open(os.path.join(outdir, 'synthc.names'), 'w').write(''.join(k.decode() + '\n' for k in names))
    open(os.path.join(outdir, 'synthc.nums'), 'w').write(''.join(repr(x) + '\n' for x in nums))
    open(os.path.join(outdir, 'synthc.big'), 'w').write(''.join(k.decode() + '\n' for k in big))
    return len(f) // PG

if __name__ == '__main__':
    print('synthc.cdx:', build(sys.argv[1] if len(sys.argv) > 1 else '.'), 'pages')
