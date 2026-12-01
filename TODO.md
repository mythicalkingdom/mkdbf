# To do

Roughly in the order we mean to do them.

## Index formats

- [x] **NTX (Clipper)** – reader and writer done (`MKNTX`, `MKNTXW`), character keys.
  Still open: numeric and date keys (Clipper stores them as text: numbers right justified,
  negatives complemented – needs a sample), unique and descending indexes, FOR condition,
  single key insert and delete (today: rebuild), compound `.CTX` files, and whether
  Clipper/Harbour opens written files (the Harbour `.deb` in `~/Downloads` could check this).
  Clipper's own pages are about two thirds full; ours are packed full.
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
