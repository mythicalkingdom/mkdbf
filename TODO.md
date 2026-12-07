# To do

Roughly in the order we mean to do them.

## Index formats

- [x] **NTX (Clipper)** – reader and writer done (`MKIdxNtx`, `MKIdxNtxW`), character, numeric and
  date keys (numeric rule taken from Harbour 3.0.0 output, see the README).
  Single key insert and delete done (`Ntx.InsertKey` / `DeleteKey`; freed pages are left in the
  file). Still open: a free list, unique and descending indexes, FOR condition, compound `.CTX`
  files, and whether real Clipper opens written or edited files.
  Clipper's own pages are about two thirds full; ours are packed full.
- [x] **NSX (Six / Apollo)** – reader and writer done (`MKIdxNsx`, `MKIdxNsxW`), character, numeric and
  date keys. Harbour 3.0.0 opens what we write (`tests/harbour/`).
  - Samples made with Harbour 3.0.0 are in `private-samples/nsx/` (`num_nsx`, `bigsx`).
  - Harbour 3.0.0 writes bad run length data when `FF` bytes are close together or end a key
    text; the reader follows the format description, not that bug.
  - Single key insert and delete done (`Nsx.InsertKey` / `DeleteKey`; freed pages are left in the
    file).
  - Open: a free list, files made by Six itself, descending and unique tags, FOR condition,
    logical keys.

## Index formats we already have: gaps

- [ ] MDX: single key insert and delete are done (`Mdx.InsertKey` / `DeleteKey`; freed pages are left in
  the file) but **to be checked with dBase itself** (do dBase / dBase for Windows open a changed file,
  and what are tag header bytes 248, 252 and 20..23 in trees of several pages); also open: a free
  list, `D`/`F` keys against a real file, merging underfull leaves.
- [ ] MDX: numeric keys (only the digits 1, 2, 3 and 5 are understood; Harbour 3.0 has no MDX
  driver, so samples must come from dBase or another project), multi-digit and
  negative values, `D`/`F`/`L` keys, unique and descending tags, the FOR condition. The
  writer refuses all of these (error 1190). Needs more real MDX files, especially ones
  with several pages per tag, to confirm the branch page layout.
- [ ] CDX: single key insert and delete is done (`Cdx.InsertKey` / `DeleteKey`); open: a free list
  (freed pages are left in the file), merging underfull leaves, unique and descending tags,
  confirm FoxPro opens files written or edited by us, and the meaning of the statistics words at bytes 16–31 of a tag header.
- [ ] NDX: `Reindex` and `Build` now take any expression `MKExpr` evaluates; still open: FOR conditions
  and unique indexes (an NDX header has no FOR condition; dBase keeps it in the index definition).
- [ ] `.IDX` (FoxPro compact index) – the header layout is the same as a CDX tag, so
  `MKIdxCdx` can probably read a single-tag file already; test it.
- [ ] A native dBase II index file format – no specification or sample found.

## Tables

- [x] One table layout value (`GetDialect`: dBase II, dBase III / IV, Visual FoxPro, dBase for Windows) in
  place of two flags. Next, when the work needs it: an abstract memo file object (`.DBT`, `.FPT`,
  `.SMT`, built like the index hierarchy) and one header / field descriptor codec per layout, so that
  creating Visual FoxPro and Level 7 tables does not add more branches to `MKDBF`. (The memo object is
  done, see below.)

- [x] Memo files: `.DBT` (dBase III and IV / for Windows), `.FPT` and `.SMT`, read and write, through
  `DataBase` (`GetMemoData`, `PutMemoData`, ...) and as objects (`AbsMemoObj`). Still open: a free list
  (blocks of a memo that moved or was changed are not reused), creating `.FPT`, `.DBT` IV and `.SMT` files
  from `DataBase` (it only creates dBase III tables), dBase for Windows header bytes 16 to 19 of the `.DBT`,
  and checking a memo written by MKDBF with dBase, FoxPro or Six themselves.
- [x] Decode the other field types: `I`, `Y`, `T`, `@`, `B` (double), `V`, `O`, `_NullFlags`, and numbers
  with decimals (`GetIntField`, `GetFloatField`, `GetDateTimeField`, `GetVarCharField`, `IsNullField`,
  `GetFieldText`, and the Put calls); read values match Harbour 3.0.0 on every sample table.
  FoxPro 2.6 for DOS tables (`$F5`, 14 files) also match Harbour. Not verified: `@` (dBase for Windows, no sample), `O` (no sample), the `B` double (no sample), and
  `GetNumField`/`PutNumField` still take whole numbers.
- [x] Create Visual FoxPro and dBase Level 7 tables (`DBCreateFor`). The header and every field descriptor
  of the 15 real Visual FoxPro and 2 Level 7 samples are reproduced byte for byte; Harbour 3.0.0 reads
  the Visual FoxPro table written here. Not checked: Level 7 tables with dBase itself (Harbour 3.0.0
  hangs on them), a nullable varchar (no sample; the bit order is Harbour's), the `.DBC` backlink
  (written as zeros), field properties after the Level 7 terminator (not written).
- [x] Automatic number fields: `AppendRecord` gives a zero field the next value kept in the descriptor (VFP bytes 19
  to 23, Level 7 byte 42) and writes the next one back; checked on dbase_31 and engineer, and Harbour carries on
  from the number we leave. Not done: a duplicate or changed number is not refused, and the step of a Level 7 field
  is taken as 1.
- [x] Byte 28 of the DBF header (production index flag): `SetProductionIndex`, and set by the CDX,
  MDX and NSX writers when the table is writable and the index has its name. Still open: clearing
  it when a production index is deleted (nothing deletes indexes yet), bit 2 (database container)
  and bit 1 (memo file) are only kept, not set (no memo support yet).
- [x] Records larger than 4000 bytes: up to 65500 (Visual FoxPro), 32767 for Level 7, 4000 for dBase III; a 50001 byte
  record is read identically by Harbour.

## Housekeeping

- [x] Index formats share one abstract object, `AbsIdxObj` (`MKIdxAbs`), with a factory (`MKIdxOpn`);
  `tests/testabs.pas` runs the same checks on all five. Still to do there: `OpenIdxFile` could look at
  the file header, not only the extension, so a differently named file is recognised; an `IdxCopy`/
  convert between formats (read every key of one, write another) would now be short to write.

- [x] Rebuilds no longer hold every entry in memory: `MKIdxSort` (an external merge sort with temporary files)
  serves the CDX, MDX, NTX, NSX and NDX writers, `Reindex` and `Compact`; the files written are byte for byte
  the same as before, in memory and with the sort forced through temporary files (README, Limits).
  The CDX and MDX writers still keep one small entry per page while building the branch levels.

## xBase interpreter (`xbase/`)

- [x] Phase 1: `.PRG` runner and dot prompt; expressions, control flow, procedures, tables, indexes, arrays, code blocks, `@` parameters,
  `BEGIN SEQUENCE`, `ON ERROR`, `TRANSFORM`, `COPY` / `APPEND FROM` / `SORT` / `TOTAL`; checked against Harbour 3.0.0 (`tests/xbase/`).
- [x] The screen layer: `@ SAY/GET/PROMPT/TO`, `READ`, `MENU TO`, `ACHOICE`, `BROWSE`, `EDIT`, colours, `INKEY` / `KEYBOARD` (see the README); checked
  with scripted keys and the printed grid, not against Harbour. Open: tested only in a pty by hand on Unix and not at all on a real
  Windows console; `BROWSE` needs scrolling by column / field type tuning, `EDIT` is limited to one screen of fields, memo fields cannot be
  edited, `SET FORMAT`, `@ GET` colours per state, `SET KEY`, mouse. The text-mode browser (DOS Alpha Four style) would build on this.
- [x] Phase 3 (checked against Harbour): `SET RELATION` (record number or indexed, chained, followed lazily when a child is used),
  `alias->(expr)`, `UPDATE FROM ... ON ... REPLACE`, `JOIN WITH`, `COPY STRUCTURE EXTENDED`, `CREATE ... FROM`, `DBCREATE`, `DBSTRUCT`,
  `FIELDTYPE/FIELDSIZE/FIELDDECI`, `STATIC` (file level and in a procedure, kept between calls), the preprocessor (`#define` with and without
  parameters, `#undef`, `#ifdef` / `#ifndef` / `#else` / `#endif`, `#include`), `SAVE TO` / `RESTORE FROM` (Clipper `.mem` layout, reads
  Harbour's files), `MEMOREAD`, `MEMOWRIT`, `FERASE`, `FRENAME`.
- [x] `SET SKIP` (one child per parent, forward `SKIP` only) and blocks that keep the variables of the procedure that made them (the live variable is used while that procedure runs, afterwards the kept copy).
- [x] `MODIFY STRUCTURE`, report and label forms (below); open: an interactive `CREATE` (`xbrowse` makes a new table with one field and opens the structure editor). `JOIN` follows dBase (fields from both
  tables); Harbour's own `JOIN` keeps only fields of the current table, so the test uses those. `SAVE` also saves `LOCAL`s (xb has no lexical scope).
- [x] `ErrorBlock()`, `BREAK()`, error objects (`oErr:description`, `:operation`, `:genCode`, `:subCode`, `:severity`, `:filename`, `:osCode`, `:canDefault` ...) for `RECOVER USING`; `obj:member` reads (an object value type `O`).
- [x] Lexical `LOCAL` (a callee no longer sees the caller's locals; blocks reach the locals of the call that made them; `TYPE()` ignores locals), `DO ... WITH` by reference, `obj:member :=` / `++`.
- [x] Function library (phase 4, Harbour-checked): `DbAppend` `DbDelete` `DbRecall` `DbSeek` `DbUseArea` `DbCloseArea` `DbSelectArea` `DbSetOrder` `DbSetFilter` `DbFilter` `DbEval` `DbCreateIndex` `OrdCreate` `OrdName` `OrdKey` `OrdSetFocus` `OrdKeyCount`
  `AFields` and friends, `FOpen` `FCreate` `FRead` `FWrite` `FSeek` `FClose` `FError`, `Directory` `ADir`, `Secs` `TString` `AmPm` `ElapTime`, `Soundex`, `Descend`, `Bin2I` ..., `MLCount` / `MemoLine`,
  `{|| a, b}` blocks, `INDEX ON ... TO` closing the other index files; `SetKey` and `Alert` (screen, not Harbour-checked).
- [x] `SWITCH` / `CASE` / `OTHERWISE` / `ENDSWITCH` (falls through, `EXIT` leaves), `FOR EACH x IN array|string [DESCEND]`, `TEXT` / `ENDTEXT`, `FIND`, `EJECT`.
- [x] `REPORT FORM` (dBase III / Clipper `.FRM`, read as Harbour reads it and checked against it): page and column headings, totals, groups and subgroups, `PLAIN`, `SUMMARY`, `HEADING`, `TO FILE`, `NOCONSOLE`, scope/`FOR`/`WHILE`. `LABEL FORM` (`.lbl`, checked against Harbour; `SAMPLE` is ignored). `CREATE REPORT` / `CREATE LABEL name [FROM table] [HEADING x] [TOTAL f,...]` write the files from a table's fields (no designer; Harbour reads what they write).
- [x] `MODIFY STRUCTURE`: a field grid (arrows, Enter / typing edits a cell, Ins adds, Ctrl-U removes, Ctrl-W saves, Esc abandons); the table is rebuilt keeping data by position (renames keep values, type changes convert, deleted flags kept), old files become `.bak` / `.tbk`. Not Harbour-checked (test `modstru`).
- [x] Macros (`&x`), `x:__enumIndex()` and friends, `ErrorNew()`, `Eval(ErrorBlock(), oErr)`.
- [x] `Error():New()`, `__enumKey` on hashes, `emp->&cFld := x`, `HB_JSONENCODE` / `HB_JSONDECODE`.
- [ ] `Len("&x.")` folded at compile time as Harbour does. (Harbour 3.0 has no `TRY/CATCH` either.)
- [ ] Clipper parts: more of its functions (`DBF*` family, `AFIELDS`, `HB_*`), hash functions and many `HB_*` are done; `HB_REGEX*`, `hb_StrFormat` and `Set()` are done; `hb_AScan`, `hb_AIns`, `hb_ADel`, `hb_ValToExp`, `FieldBlock`, `MemvarBlock`, `MemoTran`, `MLPos`, `SetCancel` are done; timestamps (`T` values, `t"2024-03-15 13:45:30"`, `hb_DateTime`, `hb_TToS` ... , arithmetic and comparison; not in DBF fields) and `SetPRC` / `PRow` / `PCol` / `SetBlink` / `SetMode` (stored values only) are done; still missing `hb_regexComp` (a pointer type) and `hb_Serialize`. `#command` / `#translate` are done, plus `#uncommand` / `#untranslate` as an extension (Harbour 3.0 rejects them); expression ends in a marker are a heuristic, not a parse.
- [ ] Check `LIST` / `DISPLAY` layout and number display in `?` against dBase itself (Harbour's differ in places).

## xbrowse (text-mode browser, `xbase/xbrowse.pas`, `xbase/xbbrowser.inc`, widgets in `XBWidget.pas`)
- [x] Phase 1: table chooser, grid and form views (F2 switches), change values in both (Enter or just type), add (F5), delete/recall (F6), go to record (F3), help (F1), menu (Ctrl-O or F10, as many terminals take F10). Tests `tests/xbrowse/` feed keys with `-k` and compare the screen (`<Enter> <Esc> <Down> <F2> ...`).
- [x] Phase 2: find (F4, F8 next, any field incl. memo text), order/sort (F7: existing indexes, or make an index on a field, either way), field hints in the form, memo editing (Enter on a memo field, F10/Ctrl-W keeps).
- [x] Phase 3: filters (F9: contains / is / more / less / empty, narrow further, clear), change a field / delete / bring back in every shown record (menu).
- [x] Phase 4: Ctrl-P / menu "Print or save": list of the shown records, a report (.frm) or labels (.lbl) from the folder (view on screen or save as text), save the shown records as a table, a CSV with headings and ISO dates, or fixed-width text. Sending to a real printer is not done.
- [x] Phase 5: mouse (clicks in the table/form/lists/key bar, wheel; xterm SGR on Unix, console events on Windows - test with a real terminal), change structure (menu, MODIFY STRUCTURE), make a new table (chooser), colour schemes saved in ~/.xbrowse (APPDATA\\xbrowse.ini), help updated.
- [x] Related tables: Ctrl-O (or F10) menu "Show fields from another table": pick the table, the field here and the field there (an index on it is made next to the table, `<table>_<field>_rel.ndx`), then the fields to show; they appear to the right in the table and the form, can be changed, and "Stop showing related tables" removes them. Many-to-one only; the related fields are not in find/sort/filter/print yet.
- [x] Make an index with a name of your own (F7 "Make an index with a name of my own"): pick one or more fields (or type an expression), the direction and the file name; a bad expression makes no file.
- [x] One-to-many (menu "Show the records of another table that point at this one"): pick the table, the field there that holds the key and the field here it points at; the table opens showing only the matching records (a filter, title `of DEPT.CODE = ADM (Esc: back)`), new records get the key filled in, Esc comes back to the record you left. Drill-downs nest. Tests `drill`, `drillback`, `drilladd`. Not a split pane: one table at a time.
- [x] Related fields in find (F4), filter (F9; written `REL1->TITLE`), the quick list and the CSV file. Sorting on one is refused (an index key can only name fields of its own table; the message says to sort by the field here that points at it). "Stop showing related tables" reopens the table when a filter uses them. REPORT/LABEL layouts can use `REL1->field` themselves. Tests `relfilter`, `relfind`, `relsort`, `relcsv`, `relunrel`.
- [x] Undo: Ctrl-Z takes back the last change, Ctrl-Y does it again (up to 500 steps; typed values, memos, delete/recall, "change/delete every shown record" as one step; a new record is marked deleted, not removed). Cleared when the structure changes or related tables are stopped; no check for other users' changes. Tests `undo1`, `undo2`, `undodel`, `undoadd`, `undoadd2`, `undoglobal`, `undonone`.
- [ ] Ideas left: a split pane showing the child records under the parent, printer output.

## Packaging
- [x] `.deb` (`tools/mkdeb.sh`) and Windows installer (`installer/mkdbf.iss`, `tools/mkinstaller.sh`, `installer/build-installer.bat`).
- [x] `tools/release.sh` (tests, both packages, tag, GitHub release).
- [ ] A GitHub Actions check that both still build; code signing.
