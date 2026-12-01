#!/usr/bin/env python3
"""Make a multi-level MDX file for testmdx.

Usage: make_test_mdx.py outdir        (writes outdir/synth.mdx)

The real MDX samples we have are all single-page trees, so this builds one
with branch pages.  It follows the layout read from the real files (header,
43 byte tag entries, tag header, 1024 byte pages with an 8 byte page header
and entries of record number + key) and, for branch pages, the layout used by
DBD::XBase: entries of child page + key, the child for keys beyond the last
key stored after the last entry.  So this checks the reader's tree walking,
not that real dBase writes branch pages this way.

Tags: NAME  (C, 10 byte keys, 6000 entries, duplicates)
      ID    (+, 4 byte keys, 6000 entries)
      BIG   (C, 30 byte keys, 3000 entries, deep tree)
Leaves are left part empty with random old bytes after the last entry, as a
real file that has seen deletes would have."""
import os, random, struct, sys

PAGE = 1024
BLK = 512

def build(outdir):
    rnd = random.Random(20240601)
    blocks = []                      # file content as bytearray
    f = bytearray(3072)              # header area: 6 blocks, like the real files

    def alloc(nbytes):
        off = len(f)
        f.extend(bytearray(nbytes))
        return off // BLK

    def put(blockno, data):
        o = blockno * BLK
        f[o:o + len(data)] = data

    def junk(n):
        # old bytes: first 4 have the top bit set so they can never be a page number
        b = bytearray(rnd.getrandbits(8) for _ in range(n))
        if n >= 4: b[3] |= 0x80
        return bytes(b)

    def make_tag(expr, ktype, klen, entries, leaf_fill, branch_fill):
        """entries: list of (key bytes, recno), already sorted"""
        es = klen + 4
        maxkeys = (PAGE - 12) // es
        leaf_fill = min(leaf_fill, maxkeys)
        branch_fill = min(branch_fill, maxkeys)
        hdr = alloc(PAGE)
        # leaves
        level = []                   # (page, highest key)
        for i in range(0, len(entries), leaf_fill):
            chunk = entries[i:i + leaf_fill]
            pg = bytearray(PAGE)
            struct.pack_into('<II', pg, 0, len(chunk), 0)
            o = 8
            for key, rec in chunk:
                struct.pack_into('<I', pg, o, rec); pg[o+4:o+4+klen] = key; o += es
            if o + 4 <= PAGE:
                j = junk(PAGE - o)   # stale bytes after the last entry
                pg[o:] = j
            page = alloc(PAGE); put(page, bytes(pg))
            level.append((page, chunk[-1][0]))
        # branches
        while len(level) > 1:
            nxt = []
            for i in range(0, len(level), branch_fill + 1):
                kids = level[i:i + branch_fill + 1]
                pg = bytearray(PAGE)
                struct.pack_into('<II', pg, 0, len(kids) - 1, 0)
                o = 8
                for page, key in kids[:-1]:
                    struct.pack_into('<I', pg, o, page); pg[o+4:o+4+klen] = key; o += es
                struct.pack_into('<I', pg, o, kids[-1][0])
                page = alloc(PAGE); put(page, bytes(pg))
                nxt.append((page, kids[-1][1]))
            level = nxt
        root = level[0][0]
        h = bytearray(PAGE)
        struct.pack_into('<II', h, 0, root, 2)
        h[8] = 0x10; h[9] = ord(ktype)
        struct.pack_into('<HHHH', h, 12, klen, maxkeys, 0, es)
        h[24:24 + len(expr)] = expr.encode()
        put(hdr, bytes(h))
        return hdr

    n = 6000
    names = [b'K%06d' % rnd.randint(0, 2400) for _ in range(n)]
    name_entries = sorted((k.ljust(10), r + 1) for r, k in enumerate(names))
    id_entries = [(struct.pack('>I', (r + 1) ^ 0x80000000), r + 1) for r in range(n)]
    nb = 3000
    big = [(b'%06d-' % rnd.randint(0, 900) + bytes(rnd.choice(b'ABCDEFGHIJ') for _ in range(23))) for _ in range(nb)]
    big_entries = sorted((k.ljust(30), r + 1) for r, k in enumerate(big))

    tags = [
        ('NAME', 'C', make_tag('Name', 'C', 10, name_entries, 55, 50)),
        ('ID',   '+', make_tag('Id', '+', 4, id_entries, 100, 100)),
        ('BIG',  'C', make_tag('Big', 'C', 30, big_entries, 18, 12)),
    ]
    # file header
    f[0] = 3; f[1:4] = bytes((124, 6, 1)); f[4:9] = b'SYNTH'
    struct.pack_into('<HH', f, 20, 2, 1024)
    f[24] = 1; f[25] = 48; f[26] = 43
    struct.pack_into('<HH', f, 28, len(tags), len(tags) + 1)
    struct.pack_into('<I', f, 32, len(f) // BLK)
    f[44:47] = bytes((124, 6, 1))
    f[551] = 1                       # as in the real files
    for k, (name, ktype, hdr) in enumerate(tags):
        o = 555 + 43 * k
        struct.pack_into('<I', f, o, hdr)
        f[o + 4:o + 4 + len(name)] = name.encode()
        f[o + 37:o + 43] = bytes((0x10, 0, 0, 0, 2, ord(ktype)))
    os.makedirs(outdir, exist_ok=True)
    open(os.path.join(outdir, 'synth.mdx'), 'wb').write(bytes(f))
    return len(f) // BLK

if __name__ == '__main__':
    print('synth.mdx:', build(sys.argv[1] if len(sys.argv) > 1 else '.'), 'blocks')
