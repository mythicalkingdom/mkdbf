# MKDBF – xBase file access for Free Pascal

MKDBF reads and writes dBase-family data files (DBF) and their index files
(NDX, MDX, CDX) from Free Pascal. It started as the Borland Pascal unit
`MKDBF` (Mark May, 1993, kept in `original/`) and has been converted to FPC and
extended well beyond the original.

Everything is written in the Turbo Pascal dialect (`{$MODE TP}`, `Object` types,
`ShortString`s) like the other MK units. Tested with FPC 3.2.2 on Linux.

## Contents

| Folder / file | What it is |
|---|---|
| `src/` | the units (below) and `MKB.Def`, the common compiler switches |
| `tests/` | test programs, a dump tool, and Python helpers |
| `build.sh` | builds everything; `./build.sh test` runs the whole suite |
| `TODO.md` | what is planned: the gaps listed below |
| `original/` | the Borland Pascal sources: `MKDBF.PAS` (the newer one, converted here) and `MKDBF1.PAS` (an older version); kept locally, not in the git repository |
| `private-samples/` | real data files used by the tests (not ours to redistribute, see [Sample files](#sample-files)) |
| `build/` | compiler output |

**Shared units.** `MKFile`, `MKString`, `MKPlat` and `MKB.Def` are copies of the
units from the MK-FPC project. They are used here unchanged; if one of them has
to change, remember the other MK projects that use it.

## Building

```sh
./build.sh          # compile the test programs (which compiles all the units) into build/
./build.sh test     # build, then run every test
./build.sh clean    # empty build/
```

In your own program:

```sh
fpc -Fu<path>/src -Fi<path>/src -FUbuild -FEbuild myprog.pas
```

`-Fi` is needed because every unit includes `MKB.Def` (`{$I MKB.Def}`). Use
`-B` (rebuild all) if you change a unit, so a stale `.ppu` cannot hide it. File
names are case sensitive on Linux; the units look for `.DBF`/`.dbf`, `.NDX`/`.ndx`,
`.MDX`/`.mdx` and `.CDX`/`.cdx`.

## Units

### MKDBF – tables and NDX indexes (`src/MKDBF.pas`)

Two object types: `DataBase` (the table) and `Index` (one `.NDX` file). Errors are
reported in the object's `DBError` / `IdxError` field (0 = ok). The error is reset
at the start of each operation, so check it after each call.

**Table formats read**

| Format | Notes |
|---|---|
| dBase II | version 2; 521 byte header, 16 byte field descriptors, C/N/L only |
| dBase III / IV | the classic 32 byte layout, header may end in `$0D` or `$0A` |
| Visual FoxPro | versions `$30`–`$32`; field types `I`, `Y`, `V`, `0` etc. come back as raw bytes |
| dBase for Windows (Level 7) | versions `$04` / `$8C`; 48 byte descriptors, 32 character names |

Up to 255 fields (`MaxDBFields`) and records up to 4000 bytes. The field count is found
by reading descriptors up to the terminator, not by dividing the header length.

**Tables written:** dBase III (`DBCreate`) and dBase II (`DBCreate2`; 1–32 fields of
type C, N or L, records up to 1000 bytes, names up to 10 characters).

```pascal
DB.Init('people');                       { file people.DBF }
DB.AddCharField('NAME', 20);
DB.AddNumField('AGE', 3, 0);
DB.DBCreate;                             { or DB.DBCreate2 for dBase II }
DB.ClearRecord;
DB.PutCharField(1, 'Smith');
DB.PutNumField(2, 41);
DB.AppendRecord;
DB.Done;                                 { writes the header, closes }

DB.Init('people'); DB.DBOpenRead;        { DBOpen = read/write }
DB.GetRecord(1);
WriteLn(DB.GetCharField(1), DB.GetNumField(2));
DB.Done;
```

Calls: `Init Done DBOpen DBOpenRead DBCreate DBCreate2 AddField/AddCharField/
AddNumField/AddDateField/AddLogicField/AddMemoField GetRecord PutRecord AppendRecord
DeleteRecord UnDeleteRecord IsDeleted IsCurrRecDeleted ClearRecord NumberOfRecords
RecordSize CurrRecordNum GetField PutField GetCharField PutCharField GetNumField
PutNumField GetMemoField PutMemoField GetDateField PutDateField GetLogicField
PutLogicField GetBooleanField GetAutoIncField FieldName IsLevel7 IsDBase2 SetProductionIndex
HasProductionIndex IsProductionName MarkProductionIndex TableFlags`.

**Read-only mode.** `DBOpenRead` / `IdxOpenRead` open the file read-only: nothing is
written, not even the header on close, and write calls give error 1090. Plain
`DBOpen` rewrites the header on `Done`.

**Limits.** `GetNumField` returns whole numbers (a field with decimals gives error
1060 – read it with `GetField`). Memo fields give only the block number; the
`.DBT`/`.FPT` file is not read. `DBCreate` writes dBase III only.

**NDX indexes** (dBase III format, 512 byte nodes, one index per file, character or
numeric/date keys):

```pascal
Ix.Init('people');  Ix.IdxCreate('NAME', 20, 0);     { key length, type 0 = char, 1 = number }
Ix.InsertKey('Smith', 1);                            { InsertNumKey for numeric keys }
Ix.FindKey('Smith', Rec, Exact);                     { FindNumKey for numeric keys }
Ix.SeekFirst; While Ix.IdxError = 0 Do Begin Write(Ix.GetCurrRecord); Ix.SeekNext; End;
Ix.Done;
```

| Call | What it does |
|---|---|
| `IdxOpen`, `IdxOpenRead`, `IdxCreate` | open read/write, open read-only, create (empty) |
| `FindKey`, `FindNumKey` | position on the first key not below the one given |
| `SeekFirst/Last/Next/Prior` | walk in key order; error 9999 at either end |
| `GetCurrRecord`, `GetCurrKeyStr`, `GetCurrKeyNum` | the entry we are on |
| `InsertKey`, `InsertNumKey` | add a key (splits nodes, grows the tree); equal keys go after existing ones |
| `DeleteKey`, `DeleteNumKey` | remove a key *and* record number; underfull nodes borrow from or merge with a neighbour; the tree shrinks |
| `Compact` | rewrite the file packed, reclaiming blocks of merged-away nodes |
| `Reindex(DB)`, `ReindexField(DB, n, upper)` | rebuild from the table; the key expression must be a field name or `UPPER(field)` |

Positions are not preserved across inserts and deletes: seek again afterwards.
Key sizes are rounded up to a multiple of 4 as dBase does. dBase II tables work with the
same index code (the index only sees the table through `DataBase`). A native dBase II
index file format is **not** supported (no specification or sample was found).

#### The production index flag (header byte 28)

Byte 28 of a dBase IV / FoxPro / Level 7 header holds table flags: **bit 0 (1)** says that a
production index belongs to the table – a structural `.CDX` (FoxPro), a production `.MDX` (dBase),
or, as Harbour does it, a production `.NSX` – so dBase and FoxPro open it with the table and keep
it up to date; **bit 1 (2)** says there is a memo file; **bit 2 (4)** that the table is a database
container. The sample files agree: `engineer` and `qaid` (MDX) have 1, the FoxPro tables with a
`.CDX` have 1, or 3 when they have memo fields.

`DB.SetProductionIndex(True/False)` changes bit 0 only and writes the byte at once (error 1090 on a
table opened with `DBOpenRead`, 1050 for dBase II, which has no such byte); `HasProductionIndex` and
`TableFlags` read it. The CDX, MDX and NSX writers (`Cdxw`, `Mdxw`, `Nsxw`) set it at the end of
`Build` when the table was opened for writing (`DBOpen`) **and** the index file has the table's name
(folder, extension and case do not matter – that is what makes it a production index); their
`TableFlagged` field says whether they did. A table opened read only, or an index with another name,
is left alone and `Build` still succeeds. NTX and NDX indexes are separate files that the program
opens itself, so they never set it. If you build a production index from a read only table, call
`SetProductionIndex(True)` yourself on a writable open afterwards.

### MKMDX – MDX: read, insert and delete keys (`src/MKMDX.pas`)

`Mdx` object: open a multi-tag `.MDX` and walk or search one tag at a time; with `OpenUpdate`
also add and remove single keys.

```pascal
X.Init('QAID'); X.Open;
X.SelectTag(X.FindTag('IMPORTANCE'));
X.SeekFirst; While X.MdxError = 0 Do Begin WriteLn(X.CurrRecord); X.SeekNext; End;
X.Done;
```

`NumTags TagName FindTag SelectTag KeyExpr KeyType KeyLength IsUnique KeyFormat TreeHeight
SeekFirst/Last/Next/Prior FindKey CurrRecord CurrKeyStr CurrKeyLong CurrKeyNum`; for changing:
`OpenUpdate InsertKey DeleteKey InsertNumKey DeleteNumKey InsertLongKey DeleteLongKey`, and the
functions `MdxLongKey(V)` and `MdxNumKey(V)` (key bytes of a `+` and of a `D`/`F` value).

```pascal
X.Init('QAID'); X.OpenUpdate;
X.SelectTag(X.FindTag('ENGINEER_IMPORTANCE'));
X.InsertKey('1 3', 17);                { key and record number name one entry }
X.DeleteKey('1 3', 17);
X.SelectTag(X.FindTag('QAID_NO'));
X.InsertLongKey(18, 17);               { '+' tags; InsertNumKey for D and F tags }
```

Keys are padded to the key length (blanks for character tags). `N` (packed decimal) keys can only
be given as raw bytes: their coding is not understood well enough to make them from a number.
The tree is a B+ tree whose branch entries hold a copy of the highest key of their child: a full
leaf splits in two, a full branch page likewise (up to a new root), an emptied leaf is removed from
its branch and a root with one child left is replaced by it. A branch page can be left without keys
(just its right pointer) because all leaves must stay on one level. Pages that go out of use stay in
the file unreferenced (no free list; write the file again with `MKMDXW` to reclaim them). The file
header's block count is kept, tag header bytes 248 and 252 (the root of a one page tree) are moved
with the root when they equal it, and bytes 20..23 of the tag header are raised to the highest
record number + 1. Unique tags are refused (1050); the FOR condition is the caller's business.
Errors: 1090 opened read only, 1112 key and record already there, 1110 not there.

Tested on 3000 records in random order (two character tags, 2 to 3 levels: inserts, deletes down to
empty, refill, each compared with a full `Mdxw` build), and on copies of the two real dBase files:
every key of every tag (character, `+`, `N`) taken out in random order and put back in another – the
file is then **identical byte for byte** to the original – and `tests/mdxcheck.py` accepts all of it.
**Not verified:** that dBase opens a changed file (to be checked), the meaning of tag header bytes 248
and 252 and 20..23 in trees of more than one page (no such real file was seen), `D`/`F` keys.

Verified against two real dBase for Windows files: character, `+` (auto-increment) and
`N` keys (positive, one digit only). **Not verified:** branch pages (the layout comes from the
DBD::XBase source, and only a made-up test file has them), multi-digit and negative `N` keys
(error 1060), `D`/`F` keys, descending tags, the FOR condition (not read).

### MKMDXW – MDX writer (`src/MKMDXW.pas`)

```pascal
W.Init('QAID');
W.AddTag('QAID_NO', 'QAID_No', 0);                                   { key length 0 = as long as the expression gives }
W.AddTag('ENGINEER_IMPORTANCE', 'STR(Engineer_No)+STR(Importance)', 0);
W.Build(DB);                                                         { writes QAID.MDX }
W.Done;
```

Builds a whole `.MDX` from an open table (keys evaluated by `MKExpr`), in the layout of the
dBase for Windows sample files: a 3072 byte header with the tag table (tag names form a
binary tree, built in the order the tags were added), then for each tag a 1024 byte tag
header and its 1024 byte pages. Up to 48 tags with names up to 32 characters.
`engineer.MDX` rebuilt from `engineer.dbf` is **identical byte for byte** apart from the
dates; the character and `+` tags of `qaid.MDX` hold the same keys.

Key types written: character, and a field of type `+` used as it is (auto-increment).
Numeric, date and logical keys, unique and descending tags are refused (error 1190), because
the numeric key format is not understood beyond a few values. Branch pages (tags over about 40
to 125 keys) follow the DBD::XBase description and are checked only by reading them back, like
the reader. Not verified: that dBase itself opens the result. `Build` also sets byte 28 of the DBF
header (see [the production index flag](#the-production-index-flag-header-byte-28)) when the table
was opened for writing and the MDX has the table's name.

### MKCDX – CDX: read, insert and delete keys (`src/MKCDX.pas`)

`Cdx` object, same shape as `Mdx`. Reads FoxPro / Visual FoxPro compound indexes: tag
directory, tag headers (key and FOR expressions, unique/FOR flags), compressed leaf
pages, branch pages. With `OpenUpdate` it also adds and removes single keys.

`NumTags TagName FindTag SelectTag SetKeyKind KeyExpr ForExpr KeyLength IsUnique HasFor
IsDescending TagOptions TreeHeight SeekFirst/Last/Next/Prior FindKey CurrRecord CurrKeyStr
CurrKeyNum`; for changing: `OpenUpdate InsertKey DeleteKey InsertNumKey DeleteNumKey`, and the function
`CdxNumKey(V)` (the 8 bytes of a numeric or date key).

```pascal
Cdx.Init('ROOMS');  Cdx.OpenUpdate;
Cdx.SelectTag(Cdx.FindTag('ROOMNAME'));
Cdx.InsertKey('Ballroom', 17);      { key and record number name one entry }
Cdx.DeleteKey('Ballroom', 17);
Cdx.SelectTag(Cdx.FindTag('PRICE'));  Cdx.SetKeyKind('N');
Cdx.InsertNumKey(12.5, 17);
```

A leaf page is decoded, changed and packed again; a full leaf splits (and a full branch page
likewise, up to a new root); an emptied leaf is unlinked and dropped from its branch, and a root
with one entry left is replaced by its child. Pages that go out of use stay in the file
unreferenced (no free list is kept; write the file again with `MKCDXW` to reclaim them). Unique and
descending tags are refused (1050), the FOR condition is the caller's business, and the DBF is not
touched. Errors: 1090 opened read only, 1112 key and record already there, 1110 not there.
Every change was checked on 3000 records in random order (character and numeric tags, 2 to 4
levels): the tag read back equals the one `Cdxw` builds from the same table, after the inserts, part
way through deleting, when empty, and after refilling; `tests/cdxcheck.py` accepts the files; and
Harbour 3.0.0 opens them, walks them in order and finds every key. Not verified: FoxPro itself.

Call `SetKeyKind('N')` after `SelectTag` for numeric tags (it fixes how dropped trailing
bytes are restored; it is reset by the next `SelectTag`). Verified on 11 real files, and on one made by Harbour 3.0.0 with numeric, integer, date and character tags (8 byte keys; dates are Julian day numbers), the
largest with 311,314 keys in a 4 level tree; every key of every tag was compared with the key
expression evaluated on the DBF. **Not verified on a real file:** descending tags.

### MKNSX / MKNSXW – NSX: read, insert and delete keys, write (`src/MKNSX.pas`, `src/MKNSXW.pas`)

NSX is the index format of the Six / Apollo driver (Harbour's DBFNSX): up to 50 tags per file,
1024 byte pages, little endian. Like NTX the branch pages hold real keys; every key also carries
its record number, so equal keys are in record order. Leaf keys are compressed: duplicate prefix
(taken from the key that comes *before* in index order, which can be a branch key), trailing fill,
and run length (`FF xx yy`, `FF 01` = a literal `FF`).

```pascal
Nsx.Init('PEOPLE');  Nsx.Open;                 { PEOPLE.NSX }
Nsx.SelectTag(Nsx.FindTag('NAME'));
Nsx.SeekFirst;
While Nsx.NsxError = 0 Do
  Begin
  WriteLn(Nsx.CurrRecord, ' ', Nsx.CurrKeyStr);
  Nsx.SeekNext;                                { NsxError 9999 at the end }
  End;
Nsx.FindKey(NsxNumKey(-993.25), Rn, Exact);    { numeric and date keys: 8 byte doubles as in CDX }
```

`Nsx` has `NumTags/TagName/FindTag/SelectTag`, `KeyExpr`, `ForExpr`, `KeyType` (`C N D L T`, from the
tag header, so no `SetKeyKind`), `KeyLength`, `IsUnique`, `IsDescending`, `TreeHeight`,
`SeekFirst/SeekLast/SeekNext/SeekPrior/FindKey`, `CurrRecord`, `CurrKeyStr`, `CurrKeyNum`; for
changing: `OpenUpdate`, `InsertKey`, `DeleteKey`, `InsertNumKey`, `DeleteNumKey`.
Empty leaf pages (which the format allows) are skipped.

```pascal
Nsx.Init('PEOPLE');  Nsx.OpenUpdate;
Nsx.SelectTag(Nsx.FindTag('NAME'));
Nsx.InsertKey('SMITH', 17);        { key and record number name one entry }
Nsx.DeleteKey('SMITH', 17);
Nsx.SelectTag(Nsx.FindTag('BORN'));
Nsx.InsertNumKey(35431, 17);       { numeric and date tags }
```

This is a B-tree with keys in the branch pages, so it works as for NTX: a leaf that no longer fits
splits around a middle key that moves up; deleting a key of a branch page puts the key before it in
its place; a page that runs empty takes a key from its neighbour or is joined with it; a root
left without keys is replaced by its child. What is new is the compression: a leaf is packed against
the key before it in index order, so when a branch key changes (a deleted branch key, a rotation)
the leaf that follows is read with the old key and written with the new one, and that can make it
split. Pages that go out of use stay in the file unreferenced (no free list; write the file again
with `MKNSXW` to reclaim them). Unique and descending tags are refused (1050); the FOR condition is
the caller's. Errors: 1090 opened read only, 1112 key and record already there, 1110 not there.
Checked on 3000 records in random order (three tag types: inserts, deletes down to empty, refill,
each compared with a full `Nsxw` build), and on the Harbour made `bigsx.nsx` itself (five sixths of
the keys of every tag taken out and put back in another order: the original order returns exactly);
`tests/nsxcheck.py` accepts the files and Harbour 3.0.0 opens them, walks them in the same order as
the original and finds every key. Not verified: Six itself.

```pascal
W.Init('PEOPLE');
W.AddTag('NAME', 'UPPER(Name)', 0);          { up to 50 tags, names up to 11 characters }
W.AddTag('BORN', 'Born', 0);
W.Build(DB);                                { writes PEOPLE.NSX from the DBF }
```

`Nsxw` writes character, numeric and date keys (logical: error 1190), whole file at once, as the
other writers do. The tree is built bottom up with compressed leaves; the last key of the index is
never left alone on a leaf (the last key of the full leaf moves up instead). Branch pages can be
less full than Harbour makes them. Error codes as for the MDX writer (1171 bad tag, 1172 key length,
1173 no tags, 1174 duplicate name, 1190 key type).

Reader verified on indexes made by Harbour 3.0.0 (`private-samples/nsx/`): a 400 record table with numeric,
integer, date, character and combined tags, and a 6000 record table with three level trees,
repeated characters, `FF` bytes inside keys and many equal keys; every key was compared with the
key worked out from its DBF record, forward and backward, and looked up. Writer verified: every tag of both
Harbour files rebuilt from its DBF has the same keys and record numbers as Harbour's; files written
for tables of 0 to 5000 records read back; `tests/nsxcheck.py` accepts them; and Harbour 3.0.0 opens
the written files, walks them in the same order as its own and finds every key (`tests/harbour/`).
Not verified: files made or opened by Six itself, descending/unique tags (flags read only), the FOR
condition (not read), files over 4 GB.
Harbour 3.0.0 writes wrong data when a key has `FF` bytes close together or ending the key text
(it loses bytes); the test files avoid that.

### MKExpr – expression evaluator (`src/MKExpr.pas`)

Evaluates the expressions found in index headers against the current record of a
`DataBase`: fields, literals, `+ - * /`, comparisons (`== = <> # != < > <= >=`), `.NOT. .AND.
.OR.`, and the functions `UPPER LOWER TRIM RTRIM LTRIM ALLTRIM STR LEFT RIGHT SUBSTR LEN VAL
DTOS DELETED`. `EvalExpr`, `EvalCondition` (FOR conditions), `EvalKey` (the bytes an index
stores), `ExprKeyLength`. Not re-entrant. Field names longer than 10 characters fall back to
their first 10 characters (Visual FoxPro tables inside a database keep the long names in the
`.dbc`).

### MKCDXW – CDX writer (`src/MKCDXW.pas`)

```pascal
W.Init('ROOMS');
W.AddTag('ROOMNAME', 'roomname', '', 10, False);
W.AddTag('AUDIO', 'roomname', 'TRIM(UPPER(facility))=="AUDIO"', 10, False);
W.Build(DB);                             { writes ROOMS.CDX from the open table }
W.Done;
```

Up to 32 tags (names up to 10 characters), FOR conditions, unique tags; leaves packed full,
laid out as Visual FoxPro does. All 11 real sample files were rebuilt from their DBFs and
come out with identical keys and record numbers. **Not verified:** that FoxPro itself opens
the result (the statistics words at bytes 16–31 of a tag header are written as zero).
Descending tags are not written. `Build` also sets byte 28 of the DBF header (see [the production
index flag](#the-production-index-flag-header-byte-28)) when the table was opened for writing and
the CDX has the table's name.

### MKNTX / MKNTXW – Clipper NTX (`src/MKNTX.pas`, `src/MKNTXW.pas`)

One NTX file holds one index: a plain B-tree of 1024 byte pages whose *branch pages hold real
keys and record numbers* (so a walk visits a branch key between its two children). A page is a
key count, a table of 16 bit item offsets, and items of left child, record number and key.

```pascal
Ntx.Init('PEOPLE');  Ntx.Open;               { PEOPLE.NTX, read only }
Ntx.SeekFirst;
While Ntx.NtxError = 0 Do
  Begin
  WriteLn(Ntx.CurrRecord, ' ', Ntx.CurrKeyStr);
  Ntx.SeekNext;                              { NtxError 9999 at the end }
  End;
Ntx.FindKey('SMITH', Rn, Exact);             { first key >= the search key }

W.Init('PEOPLE');  W.Build(DB, 'UPPER(Name)', 0);   { writes PEOPLE.NTX }
```

`Ntx` has `SeekFirst/SeekLast/SeekNext/SeekPrior/FindKey`, `CurrRecord`, `CurrKeyStr`, `KeyExpr`,
`KeyLength`, `IsUnique`, `IsDescending`, `MaxKeys`, `TreeHeight`; for changing: `OpenUpdate`,
`InsertKey`, `DeleteKey`, `InsertNumKey`, `DeleteNumKey`. Keys are compared as bytes.
```pascal
Ntx.Init('PEOPLE');  Ntx.OpenUpdate;
Ntx.InsertKey('SMITH', 17);     { key and record number name one entry }
Ntx.DeleteKey('SMITH', 17);
Ntx.InsertNumKey(12.5, 17);     { numeric keys in Clipper's text form }
```

This is a plain B-tree: a full page splits around its middle key, which moves up into the parent;
deleting a key from a branch page puts the key before it in its place; a page that falls under half
full takes a key from its neighbour or is joined with it, so pages stay at least half full (the root
is dropped when it runs empty). Pages that go out of use stay in the file unreferenced (no free
list; write the file again with `MKNTXW` to reclaim them). Unique and descending indexes are refused
(1050), the FOR condition is the caller's business. Errors: 1090 opened read only, 1112 key and
record already there, 1110 not there. Every change was checked on 3000 records in random order
(character, long character and numeric keys, 2 to 3 levels), after the inserts, part way through
deleting, when empty and after refilling, against a full `Ntxw` build; `tests/ntxcheck.py
--minfill` accepts the files and Harbour 3.0.0 opens them, walks them in order and finds every key.

`Ntxw.Build` writes character, numeric and date keys (logical: error 1190; a numeric key is as wide
as its field when the expression is a plain field, otherwise set `KeyLen` and `W.Dec`); equal keys are in
record order; pages are filled as full as the tree height allows.

Verified: `ntx-char.ntx` (made by Clipper, from the DBD::XBase tests) – header, branch and leaf
pages, duplicate keys; files written for it and for tables of 0 to 3000 records read back key for
key and pass `tests/ntxcheck.py`. Numeric keys are text: the absolute value zero filled to the field
width, and for a negative number every digit `d` replaced by `chr(92 - d)` so that it still sorts
(`NtxNumKey` / `NtxKeyNum`); dates are `YYYYMMDD`. That rule comes from indexes made by Harbour 3.0.0
(`private-samples/ntx/harbour/`): all its keys decode, and indexes rebuilt by `Ntxw` have the same
keys, key length, decimals and page capacity. Harbour 3.0.0 opens the files `Ntxw` writes and finds every key (`tests/harbour/`). Not verified: Clipper itself opening one, unique and descending indexes (flags are read only), FOR
conditions, compound `.CTX` files.

### Format summary

| | Tables | Read index | Write index |
|---|---|---|---|
| dBase II | read, create, append | via NDX code on the table | – |
| dBase III / IV | read, create, edit | NDX | NDX (insert, delete, compact, reindex) |
| dBase for Windows (Level 7) | read, edit | MDX | MDX (character and `+` tags from the DBF; insert and delete single keys) |
| FoxPro / Visual FoxPro | read, edit | CDX | CDX (whole file from the DBF; insert and delete single keys) |
| Clipper | read, edit (as dBase III) | NTX | NTX (whole file from the DBF; character, numeric and date keys; insert and delete single keys) |
| Six / Apollo (Harbour DBFNSX) | read, edit (as dBase III) | NSX | NSX (whole file from the DBF; character, numeric and date keys; insert and delete single keys) |

## Error codes

Operating system errors (`IoResult`, e.g. 2 file not found, 5 access denied) pass through
unchanged. The library's own codes:

| Code | Meaning |
|---|---|
| 1000 | record / node number beyond the end |
| 1010 | short read |
| 1020 | field or key number out of range; not positioned on a record |
| 1030, 1040 | header too short; header makes no sense |
| 1050 | wrong field / key type for the call |
| 1060 | value in a field could not be read as a number, date or logical |
| 1070 | too many fields |
| 1080 | write beyond the end |
| 1090 | file opened read-only |
| 1100 | tree too deep, or more records than dBase II counts |
| 1110 | key / record not in the index (delete) |
| 1120 | too much data to hold in memory |
| 1130 | index expression is not a field name |
| 1140 | no tag selected, or tag number out of range |
| 1150 | a pointer leads outside the file |
| 1160 | damaged leaf page (CDX) |
| 1170–1175 | CDX writer: too many tags, bad tag, unusable key length, no tags, duplicate tag name, directory too large |
| 1180–1183 | dBase II create: field count, field type, record length, name length |
| 1200 | operation not allowed in this state (e.g. create on an open table) |
| 1210 | not open |
| 1300–1303 | expression: syntax error, unknown field, unknown function or wrong type, too long |
| 9999 | end (or start) of the index reached; the position stays on the last (first) key |

## Tests

`./build.sh test` builds everything and runs these, in scratch folders (nothing is left in
the project), then checks by checksum that the sample files were not modified.

| Program | Checks |
|---|---|
| `tests/dumpdbf.pas` | **tool**: `dumpdbf file[.dbf] [n]` prints the header, fields and first records; the test script runs it on every DBF in `private-samples/` |
| `tests/testdbf.pas` | all table dialects: field lists, record counts, values, deleted flags; dBase II read, append, and create (rebuilt file matches `dbase_02.dbf` byte for byte), and the creation limits |
| `tests/testndx.pas` | NDX reading against real dBase files (DBD::XBase, Alpha Four); creating, inserting (ascending, descending, random, duplicates, deep trees), deleting to empty with rebalancing, `Compact`, `Reindex` compared with the real indexes, and indexes over dBase II tables |
| `tests/ndxcheck.py` | independent NDX structure check: depth, branch keys, ordering, half-full nodes (`--minfill`); run on real and written files |
| `tests/testmdx.pas` | MDX reader on the two real files (every key compared with its DBF record) and on a made-up file with branch pages; the MDX writer: `engineer.MDX` rebuilt byte for byte, the character and `+` tags of `qaid.MDX` rebuilt, a 3000 record table with several levels, and the error cases; inserting and deleting single keys: 3000 random keys in and out of two character tags down to empty, and every tag of copies of the two real dBase files taken empty and refilled (the files come back identical byte for byte) |
| `tests/make_test_mdx.py` | makes that multi-level MDX file |
| `tests/mdxcheck.py` | independent MDX structure check: tag table and name tree, tag headers, depth, ordering, branch keys; `--strict` demands every block be accounted for (true for files `MKMDXW` writes) |
| `tests/testntx.pas` | NTX reader on `ntx-char.ntx` (forward and backward walks, every key looked up, record order) and on Harbour-made numeric, integer, date, character and combined indexes (every key decoded and rebuilt by the writer); inserting 3000 keys in random order into a one record index, deleting them in another random order down to empty and refilling (three key types, compared with a full build at each stage); the NTX writer for `ntx-char.dbf` (same record order as the real index) and for tables of 0, 1, 7, 11, 12, 133 and 3000 records; error cases |
| `tests/ntxcheck.py` | independent NTX structure check: header, offset tables, leaf depth, key and record order, every page reached once |
| `tests/testnsx.pas` | NSX reader on the Harbour-made `num_nsx.nsx` (5 tags) and `bigsx.nsx` (6000 records, 4 tags, 3 levels): every key against the record, forward and backward walks, every key looked up, numeric lookup; the NSX writer: both files rebuilt from their DBFs and compared key by key, tables of 0 to 5000 records, error cases; inserting and deleting single keys: 3000 random keys in and out of three tag types down to empty, and editing the Harbour made `bigsx.nsx` |
| `tests/nsxcheck.py` | independent NSX structure check: decompresses the leaves itself, checks used areas, depth, key and record order |
| `tests/testcdx.pas` | CDX reader on `rooms.cdx` and 10 real Visual FoxPro files (every key checked against the key expression evaluated on the DBF, lookups through branch pages); the CDX writer rebuilt from the DBFs and compared key by key; inserting 3000 keys in random order into a one record index, deleting them in another random order down to empty and refilling (character and numeric tags, compared with a full build at each stage); error cases; a made-up file with numeric keys; Harbour's numeric, integer, date and character tags decoded and rebuilt |
| `tests/make_test_cdx.py` | makes that multi-level CDX file and the lists of its keys |
| `tests/cdxcheck.py` | independent CDX structure check: decodes the compressed leaves itself; `--strict` also demands no unreachable pages (true for files `MKCDXW` writes) |
| `tests/dumpcdx.pas` | **tool**: `dumpcdx file[.cdx]` lists tags, expressions, tree height and key counts, and checks each tag walks in order |

Current results: `testdbf` 130 checks, `testndx` 518, `testmdx` 293, `testntx` 312, `testnsx` 441, `testcdx` 596; 78 NDX files, 15 MDX
files, 10 NTX files, 2 real and 17 written or edited NSX files and 22 CDX files pass the independent Python checkers. Python 3 is optional – without it the
made-up-file tests and the structure checks are skipped.

Run one test by hand from an empty scratch folder (they create temporary files in the current
folder), for example:

```sh
mkdir /tmp/t && cd /tmp/t
~/mkdbf/build/testndx ~/mkdbf/private-samples/ndx keep     # keep = leave the index files built, for ndxcheck.py
~/mkdbf/build/testdbf ~/mkdbf/private-samples
```

## Sample files

`private-samples/` holds real files from other products and projects. They are used for
testing only; **check each source's licence before redistributing them.**

| Folder | Files | Source |
|---|---|---|
| `dbase_02/03/30/31/32.dbf` | dBase II, dBase III, Visual FoxPro | supplied by the project owner |
| `Data/` | `engineer`, `qaid` (+ `.MDX`, `.DBT`) – dBase for Windows | supplied |
| `alpha4v2/` | Alpha Four v2 (`.DBF`, 12 `.NDX`) | supplied |
| `ndx/` | `ndx-char`, `ndx-num`, `ndx-date` (`.dbf`/`.ndx`), `5_ndx.t` | DBD::XBase test suite (Artistic or GPL-1+) |
| `ntx/` | `ntx-char` (`.dbf`/`.ntx`, made by Clipper), `5_ntx.t` | DBD::XBase test suite |
| `ntx/harbour/`, `cdx/harbour/`, `nsx/` | `num_*` tables with numeric, integer, date and character indexes (400 records); `mk.prg` makes them | made here with Harbour 3.0.0 (`hbmk2`); `nsx/bigsx.*` is made by `tests/harbour/make_big_nsx.prg` |
| `cdx/rooms.*` | FoxPro CDX with FOR tags, `5_cdx.t` | DBD::XBase test suite |
| `cdx/foxprodb/` | `calls`, `contacts`, `setup`, `types` (VFP) | github.com/infused/dbf test fixtures |
| `cdx/stonefield/` | `coremeta`, `sdtmeta`, `props`, `sdtuser`, `dbcxreg` | Stonefield Database Toolkit (Doug Hennig) |
| `cdx/prrolls/` | 311,314 records, 3 MB CDX, 21 MB DBF | github.com/pcharbon70/xbase test data |

`./build.sh test` skips a group of tests quietly if its folder is missing (the test programs themselves expect their files to be there).

## Status and known gaps

* Written and tested against real files: dBase II/III/IV/VFP/Level 7 tables, NDX (read, insert, delete,
  compact, reindex), MDX read, write, insert and delete, CDX read and write, NTX read and write. The unverified items are listed under each
  unit above; the main ones are MDX branch pages, MDX multi-digit and negative numbers, and whether
  FoxPro, dBase, Clipper and Six accept files written by `MKCDXW`, `MKMDXW`, `MKNTXW` and `MKNSXW`
  (Harbour 3.0.0 accepts the NTX, CDX and NSX ones, see `tests/harbour/`).
* Not implemented (see `TODO.md`): MDX numeric keys, memo
  files, DBF types beyond text access (`I`, `Y`, `T`, `@`, `B`, `V`, `O` come back as raw
  bytes except `+`), `.IDX` indexes, native dBase II index files, descending
  tags, FOR conditions in NDX/MDX.
* Records are limited to 4000 bytes and 255 fields; indexes hold their entries in memory when
  rebuilt (`Compact`, `Reindex`, the CDX and MDX writers), so very large tables need a lot of RAM.

## Licence

The project is licensed under the GNU General Public License, version 3 or later (see `LICENSE`); the units carry `SPDX-License-Identifier: GPL-3.0-or-later`, as in MK-FPC. The original
copyright note of the 1993 code (Mark May, MK Software) is kept in the file headers.
