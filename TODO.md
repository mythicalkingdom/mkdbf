# To do

Roughly in the order we mean to do them.

## Index formats

- [ ] **NTX (Clipper)** – reader first, then writer.
  - Clipper's own index format, one index per file, 1024 byte pages. `ntx-char.ntx`,
    `ntx-char.dbf` and the test script `5_ntx.t` are in the DBD::XBase test folder on
    sources.debian.org (`libdbd-xbase-perl`, `t/`), the same place the NDX and CDX samples
    came from.
  - Unlike NDX/MDX/CDX it is a plain B-tree: branch pages hold real keys *and* record
    numbers, so a walk visits branch keys between children, and delete works differently.
  - From memory (to be checked against the sample): a page starts with a key count and a
    table of 16 bit offsets to its items; an item is a left child page, a record number and
    the key. Harbour's `hbrddntx.h` gives the 1024 byte header (key size, decimals, max keys
    per page, key expression, unique, descend, FOR expression, tag name) but no page struct.
  - Harbour also has a compound `.CTX` (up to 63 NTX tags in one file).
- [ ] **NSX (Six / Apollo)** – reader, then writer.
  - Not a Clipper format: the index format of the Six driver, implemented by Harbour's
    DBFNSX. The format is described in a long comment in Harbour's `hbrddnsx.h`
    (little endian, 1024 byte pages, up to 50 tags per file, leaf keys run-length
    compressed with `FF xx yy`, the `I` signature for files with more than 2^32 records).
  - No sample file found yet. Options: the Harbour 3.0.0 `.deb` in `~/Downloads` might be
    usable to generate NSX and NTX files (old 32 bit Ubuntu package, untried), or build
    Harbour from source.

## Index formats we already have: gaps

- [ ] MDX: numeric keys (only the digits 1, 2, 3 and 5 are understood), multi-digit and
  negative values, `D`/`F`/`L` keys, unique and descending tags, the FOR condition. The
  writer refuses all of these (error 1190). Needs more real MDX files, especially ones
  with several pages per tag, to confirm the branch page layout.
- [ ] CDX: insert and delete of single keys (today the index is rebuilt whole), descending
  tags, 8 byte numeric and date keys against a real file, confirm FoxPro opens files
  written by `MKCDXW`, and the meaning of the statistics words at bytes 16–31 of a tag header.
- [ ] NDX: `Reindex` only handles a field name or `UPPER(field)`; use `MKExpr` for general
  key expressions, and support FOR conditions.
- [ ] `.IDX` (FoxPro compact index) – the header layout is the same as a CDX tag, so
  `MKCDX` can probably read a single-tag file already; test it.
- [ ] A native dBase II index file format – no specification or sample found.

## Tables

- [ ] Memo files: read and write `.DBT` (dBase) and `.FPT` (FoxPro) memo fields.
- [ ] Decode the other field types instead of returning raw bytes: `I`, `Y`, `T`, `@`, `B`,
  `V`, `O`; and read numbers with decimals (`GetNumField` still gives whole numbers only).
- [ ] Create Visual FoxPro and dBase Level 7 tables (only dBase II and III are written).
- [ ] Set byte 28 of the DBF header (production index flag) when a structural CDX or
  production MDX is written.
- [ ] Records larger than 4000 bytes.

## Housekeeping

- [ ] Rebuilds hold every entry in memory (`Compact`, `Reindex`, the CDX and MDX writers);
  fine for the samples, a problem for tables with tens of millions of records.
