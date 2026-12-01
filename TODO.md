# To do

Roughly in the order we mean to do them.

## Index formats

- [x] **NTX (Clipper)** – reader and writer done (`MKNTX`, `MKNTXW`), character, numeric and
  date keys (numeric rule taken from Harbour 3.0.0 output, see the README).
  Still open: unique and descending indexes, FOR condition, single key insert and delete
  (today: rebuild), compound `.CTX` files, and whether real Clipper opens written files.
  Clipper's own pages are about two thirds full; ours are packed full.
- [ ] **NSX (Six / Apollo)** – reader done (`MKNSX`); writer next.
  - The format is described in a long comment in Harbour's `hbrddnsx.h` (installed in
    `/usr/local/include/harbour/`). Samples made with Harbour 3.0.0 are in
    `private-samples/nsx/` (`num_nsx`, `bigsx`; `tests/harbour/` has the programs).
  - Writer: build the tree bottom up like `MKNTXW`, with leaf compression (duplicate prefix
    against the preceding key in index order, trailing fill, run length `FF xx yy`). Harbour
    can read back what we write, so it can check the result as it did for NTX and CDX.
  - Harbour 3.0.0 writes bad run length data when `FF` bytes are close together or end a key;
    the reader follows the format description, not that bug.
  - Open: files made by Six itself, descending and unique tags, FOR condition, insert/delete.

## Index formats we already have: gaps

- [ ] MDX: numeric keys (only the digits 1, 2, 3 and 5 are understood; Harbour 3.0 has no MDX
  driver, so samples must come from dBase or another project), multi-digit and
  negative values, `D`/`F`/`L` keys, unique and descending tags, the FOR condition. The
  writer refuses all of these (error 1190). Needs more real MDX files, especially ones
  with several pages per tag, to confirm the branch page layout.
- [ ] CDX: insert and delete of single keys (today the index is rebuilt whole), descending
  tags, confirm FoxPro opens files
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
