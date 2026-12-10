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
| `xbase/` | **`xb`, a text-mode xBase interpreter** built on the units here: runs `.PRG` programs and has a dot prompt (see [The xBase interpreter](#the-xbase-interpreter)) |
| `tests/` | test programs, a dump tool, and Python helpers; `tests/xbase/` holds the interpreter's programs and expected output |
| `tools/`, `packaging/`, `installer/` | the Debian package (`mkdeb.sh`, man pages, menu entry) and the Windows installer (Inno Setup script, `mkinstaller.sh`) |
| `build.bat` | the same on Windows (`build.bat`, `build.bat test`, `build.bat clean`) |
| `build.sh` | builds everything; `./build.sh test` runs the whole suite, `./build.sh win` the Windows build under wine |
| `TODO.md` | what is planned: the gaps listed below |
| `original/` | the Borland Pascal sources: `MKDBF.PAS` (the newer one, converted here) and `MKDBF1.PAS` (an older version); kept locally, not in the git repository |
| `private-samples/` | real data files used by the tests (not ours to redistribute, see [Sample files](#sample-files)) |
| `build/` | compiler output |

**Shared units.** `MKFile`, `MKString`, `MKPlat` and `MKB.Def` are copies of the
units from the MK-FPC project. They are used here unchanged; if one of them has
to change, remember the other MK projects that use it.

## Building

The base units (`MKFile`, `MKPlat`, `MKString` ...) come from the project [mkrtl](https://github.com/mythicalkingdom/mkrtl), a git submodule: clone with `git clone --recurse-submodules` (or run `git submodule update --init`).
A sibling checkout `../mkrtl` is used first when it exists, `MKRTL=dir` overrides it.

```sh
./build.sh          # compile the test programs (which compiles all the units) into build/
./build.sh test     # build, then run every test
./build.sh win      # cross-compile for 64 bit Windows into build/win64 and run every test under wine
./build.sh clean    # empty build/
```

**Windows.** The units compile for Linux and for 64 bit Windows. All file access goes through `MKFile`
(`mfAssign`, `mfReset`, `mfFileExists` ...); on Windows `MKFile` uses `MKFileWin` and `MKPlat` the Windows
unit, so those four shared units must come along. `./build.sh win` needs the cross compiler `ppcrossx64` with
the win64 RTL (`FPCUP`, default `~/fpcupdeluxe`), `binutils-mingw-w64-x86-64` and `wine64`. Under wine every
test gives the same results as the Linux build; it has not been run on Windows itself.
On Windows, `build.bat` (fpc on the PATH) builds and `build.bat test` runs the same tests, with the Python
structure checks when python is on the PATH; it was tried under wine's `cmd` with the cross-compiled programs.

**Packages.** `xb` and `xbrowse` come as a Debian package and a Windows installer (version in `xbase/xbver.inc`):

```sh
tools/mkdeb.sh          # build/mkdbf_<version>_<arch>.deb   (fpc, fakeroot, dpkg-deb; lintian clean)
tools/mkinstaller.sh    # installer/Output/mkdbf-<version>-setup.exe   (cross compiler + wine with Inno Setup)
tools/release.sh -n     # tests, both packages, publish nothing (without -n: tag, push the tag, GitHub release with both files)
installer\build-installer.bat    # the same on Windows (64 bit fpc and Inno Setup 6 or 7 on the PATH)
```

The `.deb` puts `xb`, `xbrowse`, their manual pages, a menu entry for `xbrowse`, the README and some example
tables (`/usr/share/doc/mkdbf/examples`) on the system. The installer (per user by default, no administrator
needed) installs the two programs and the same examples, adds Start menu entries, and can add the folder to the
`PATH`; the uninstaller takes it out again. See [`installer/README.md`](installer/README.md). The installer was
installed, run and uninstalled under wine; it has not been tried on Windows itself, and it is not signed.

In your own program:

```sh
fpc -Fu<path>/src -Fi<path>/src -FUbuild -FEbuild myprog.pas
```

`-Fi` is needed because every unit includes `MKB.Def` (`{$I MKB.Def}`). Use
`-B` (rebuild all) if you change a unit, so a stale `.ppu` cannot hide it. File
names are case sensitive on Linux; the units look for `.DBF`/`.dbf`, `.NDX`/`.ndx`,
`.MDX`/`.mdx` and `.CDX`/`.cdx`.

## Units

### MKDBF – tables (`src/MKDBF.pas`)

One object type, `DataBase` (the table). Errors are reported in its `DBError` field (0 = ok).
The error is reset at the start of each operation, so check it after each call. The index
formats are separate units, all descendants of one abstract object: see
[The index objects](#the-index-objects-mkidxabs-and-mkidxopn).

**Table layouts.** The layout is worked out when the table is opened (or set when it is created) and
kept as one value, `DB.GetDialect`: `dbDBase2`, `dbDBase3` (dBase III / IV and the other tables of
the classic layout), `dbFoxPro` (Visual FoxPro, versions `$30`–`$32`) or `dbLevel7` (dBase for
Windows). `DialectName` gives it as text; `IsLevel7` and `IsDBase2` are shorthand. Record reading and
writing is the same for all of them; what differs is the header and field descriptors.

**Table formats read**

| Format | Notes |
|---|---|
| dBase II | version 2; 521 byte header, 16 byte field descriptors, C/N/L only |
| dBase III / IV | the classic 32 byte layout, header may end in `$0D` or `$0A` |
| Visual FoxPro | versions `$30`–`$32`; field types `I`, `Y`, `T`, `V` and `_NullFlags` are decoded (see Field types) |
| dBase for Windows (Level 7) | versions `$04` / `$8C`; 48 byte descriptors, 32 character names |

Up to 255 fields (`MaxDBFields`) and records up to 65500 bytes (`MaxRecordBytes`; `DBCreate`/`DBCreateFor` keep to each layout's own limit: dBase III 4000, Level 7 32767, Visual FoxPro 65500). The field count is found
by reading descriptors up to the terminator, not by dividing the header length.

**Tables written:** dBase III (`DBCreate`), dBase II (`DBCreate2`; 1–32 fields of
type C, N or L, records up to 1000 bytes, names up to 10 characters), Visual FoxPro and dBase for
Windows (Level 7): `DBCreateFor(Layout)` with `dbDBase2`, `dbDBase3`, `dbFoxPro` or `dbLevel7`.

* **Visual FoxPro** (`dbFoxPro`): C, V, Q, N, F, D, L, T, I, Y, B (double), M, G, P and `AddAutoIncField`
  (an `I` with the automatic-number flag). Lengths of the fixed types are set for you. Names up to 10
  characters. `SetFieldFlags(n, 2)` makes the field you just added nullable (4 binary, 8 auto increment).
  The hidden `_NullFlags` field is added when it is needed, the version is `$30`, `$31` (automatic
  number) or `$32` (varchar), and memos go to an `.FPT`.
* **dBase Level 7** (`dbLevel7`): C, N, F, D, L, `@` (`AddDateTimeField`), I, `+`, O (`AddDoubleField`),
  M, B, G; names up to 31 characters. Version `$04`, or `$8C` with a memo, which goes to a dBase IV `.DBT`.
* A type the layout does not have gives 1181, a bad name 1183, a record longer than the layout allows 1182.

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

Calls: `Init Done DBOpen DBOpenRead DBCreate DBCreate2 DBCreateFor AddField/AddCharField/
AddNumField/AddDateField/AddLogicField/AddMemoField AddIntField AddCurrencyField AddDateTimeField
AddDoubleField AddVarCharField AddAutoIncField SetFieldFlags NumberOfFields GetRecord PutRecord AppendRecord
DeleteRecord UnDeleteRecord IsDeleted IsCurrRecDeleted ClearRecord NumberOfRecords
RecordSize CurrRecordNum GetField PutField GetCharField PutCharField GetNumField
PutNumField GetMemoField PutMemoField GetDateField PutDateField GetLogicField
PutLogicField GetBooleanField GetAutoIncField GetIntField PutIntField GetFloatField PutFloatField
GetDateTimeField PutDateTimeField GetVarCharField PutVarCharField GetFieldText FieldFlags IsNullField
SetNullField FieldName GetDialect DialectName IsLevel7 IsDBase2
SetProductionIndex HasProductionIndex IsProductionName MarkProductionIndex TableFlags`.

**Read-only mode.** `DBOpenRead` / `OpenIdxRead` open the file read-only: nothing is
written, not even the header on close, and write calls give error 1090. Plain
`DBOpen` rewrites the header on `Done`.

**Field types.** `GetField` always gives the raw bytes. Typed access: `GetIntField` / `PutIntField`
(`I`, `+`, whole `N`), `GetFloatField` / `PutFloatField` (`N`/`F` with decimals, `I`, `Y` currency, `B`/`O`
doubles), `GetDateTimeField` / `PutDateTimeField` (`T`, `@`: date, time and milliseconds; year 0 = empty),
`GetVarCharField` / `PutVarCharField` (`V`, the length is in the last byte when the text is shorter),
`IsNullField` / `SetNullField` (Visual FoxPro nullable fields, bits of `_NullFlags`), and `GetFieldText`
(any field as text). A wrong field type gives 1050, a value that does not fit 1060. `ClearRecord` blanks
text and zeroes binary fields. `dumpdbf file -t` prints every record as one line of `GetFieldText` values.

**Limits.** `GetNumField` returns whole numbers (a field with decimals gives error
1060 – use `GetFloatField`). `DBCreate` writes dBase III only (with a `.DBT` when it has a memo
field); use `DBCreateFor` for the others. **Automatic numbers** (VFP `I` with flag 8, Level 7 `+`): `AppendRecord`
gives a field that is still zero the next number kept in the field descriptor and writes the next one back to the
file; a number put in by hand is kept and the counter left alone.

**Memo fields.** A table with memo fields opens its memo file with it (`.DBT`, `.FPT` or `.SMT`, see
[Memo files](#memo-files-mkmemoabs-and-mkmemoopn)); a table whose memo file is missing still opens,
and the memo calls then give 1210. Per record:

```pascal
Len := DB.GetMemoLength(2);                  { bytes in the memo of field 2, 0 = none }
Len := DB.GetMemoData(2, Buf, SizeOf(Buf));  { copy it, returns how many bytes }
S   := DB.GetMemoText(2);                    { the first 255 bytes as a string }
DB.PutMemoData(2, Buf, Len);                 { write a memo; the reference goes into the record in memory }
DB.PutMemoText(2, 'some text');
DB.ClearMemo(2);
DB.PutRecord(n);                             { or AppendRecord: this writes the reference }
```

`GetMemoField` / `PutMemoField` still give and take the block number (ten characters of text, or in
Visual FoxPro four bytes: the field length tells which). `HasMemoFields`, `MemoFileOpen` and
`GetMemoObj` (the memo file object itself) complete it. `ClearRecord` makes a four byte reference 0.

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

### The index objects: MKIdxAbs and MKIdxOpn

Every index format is a descendant of one abstract object, the way the message bases of MK-FPC
descend from `AbsMsgObj`: `MKIdxAbs` holds `AbsIdxObj` (and `AbsIdxPtr`) with every call as a
`Virtual` method that does nothing, and each format overrides what it has.

| Unit | Object | Format | Tags per file | Writer helper |
|---|---|---|---|---|
| `MKIdxNdx` | `NdxIdxObj` | dBase III / IV NDX | 1 | (in the unit) |
| `MKIdxMdx` | `MdxIdxObj` | dBase IV / for Windows MDX | up to 48 | `MKIdxMdxW` |
| `MKIdxCdx` | `CdxIdxObj` | FoxPro / Visual FoxPro CDX | up to 32 | `MKIdxCdxW` |
| `MKIdxNtx` | `NtxIdxObj` | Clipper NTX | 1 | `MKIdxNtxW` |
| `MKIdxNsx` | `NsxIdxObj` | Six / Apollo / Harbour NSX | up to 50 | `MKIdxNsxW` |

Program against `AbsIdxPtr` and the format is a detail. `MKIdxOpn` makes the right descendant
for a file (`OpenIdxFile` looks at the extension, or at which files exist), the way `MKMsgOpn` does:

```pascal
Uses MKIdxAbs, MKIdxOpn;
Var Idx: AbsIdxPtr;
...
If OpenIdxFile(Idx, 'ROOMS', True) Then            { ROOMS.CDX, .MDX, .NSX, .NTX or .NDX }
  Begin
  Idx^.SelectTag(Idx^.FindTag('ROOMNAME'));
  Idx^.SeekFirst;
  While Idx^.IdxError = 0 Do
    Begin
    WriteLn(Idx^.GetCurrRecord, ' ', Idx^.GetCurrKeyStr);
    Idx^.SeekNext;                                 { IdxError 9999 at the end }
    End;
  CloseIdxFile(Idx);
  End;

Idx := NewIdxObj(ifCdx, 'ROOMS');                  { or New(CdxIdxPtr, Init('ROOMS')) }
Idx^.AddTag('ROOMNAME', 'roomname', '', 0, False); { one call per tag }
Idx^.Build(DB);                                    { writes ROOMS.CDX from the open table DB }
```

| Group | Calls (all virtual) |
|---|---|
| file | `GetFormat`, `GetFileName`, `IdxFileExists`, `OpenIdx` (read and write), `OpenIdxRead`, `CloseIdx`, `IsOpen`, `IsReadOnly` |
| tags | `GetNumTags`, `GetTagName`, `FindTag`, `SelectTag`, `GetCurrTag`, `GetKeyExpr`, `GetForExpr`, `GetKeyType`, `GetKeyLength`, `GetKeyDecimals`, `IsUnique`, `IsDescending`, `HasFor`, `GetTreeHeight`, `SetKeyKind` (CDX), `SetKeyDecimals` (NTX) |
| reading | `SeekFirst`, `SeekLast`, `SeekNext`, `SeekPrior`, `FindKey`, `FindNumKey`, `GetCurrRecord`, `GetCurrKeyStr`, `GetCurrKeyNum` |
| changing | `InsertKey`, `InsertNumKey`, `DeleteKey`, `DeleteNumKey` |
| making | `ClearTags`, `AddTag(Name, KeyExpr, ForExpr, KeyLen, Unique)`, `Build(DB)`, `Reindex(DB)` |

What is the same for every format:
* **Errors** are in `IdxError` (0 = ok, 9999 = no more keys). A call the format does not have gives
  1220. The error is reset by each call.
* **One index per file** (NDX, NTX): `GetNumTags` is 1, `FindTag` answers 1 to any name,
  `SelectTag(1)` works, `GetTagName` is empty. In the others the file numbers its tags as it likes
  (CDX sorts them by name): find a tag with `FindTag(name)`, not by number.
* **Keys** are given as bytes in a string, padded to the key length (`FindKey`, `InsertKey`,
  `DeleteKey`), or as numbers (`FindNumKey`, `InsertNumKey`, `DeleteNumKey`), which each format
  turns into its own key bytes. The key and the record number name one entry; equal keys are in
  record order (NDX puts a key inserted later after the equal ones already there).
* **`FindKey` / `FindNumKey`** position on the first key that is not below the one given and give its
  record; `ExactMatch` says whether it is equal. When every key is lower, `IdxError` is 9999 and the
  record 0. Inserting the same key and record twice gives 1112, deleting one that is not there 1110.
* **`AddTag` and `Build`** make a whole file from an open table (keys come from `MKExpr`); `Build`
  leaves the file closed. Formats refuse what they cannot hold with 1190 (a FOR condition or a unique
  tag in NDX, MDX, NTX and NSX; a logical key; numeric and date keys in MDX). A format with one index
  takes one `AddTag`. When the table was opened for writing and the file has the table's name,
  `Build` sets the production index flag of the DBF (see below); `TableFlagged` says so.
* **`Reindex(DB)`** reads the tags of the open index, builds the same file again from the table and
  opens it again as it was. It is also how pages that went out of use are reclaimed.
* `GetKeyType` says `C`, `N`, `D`, `L` or `+` where the file says (NDX: `C` or `N`; NSX and MDX: the
  header). CDX and NTX files do not say whether a key is a number: CDX answers what `SetKeyKind`
  was given (call it with `N` or `D` after `SelectTag` for a number tag, so the end of a key is
  read right), NTX answers `C`; a numeric NTX key is the text Clipper keeps numbers in
  (`GetKeyDecimals`).

The tests run the same checks through `AbsIdxPtr` on all five formats (`tests/testabs.pas`).

### MKIdxNdx – NDX (`src/MKIdxNdx.pas`)

`NdxIdxObj`: dBase III format, 512 byte nodes, one index per file, character or numeric/date keys.

```pascal
Ix.Init('people');  Ix.IdxCreate('NAME', 20, 0);     { key length, type 0 = char, 1 = number }
Ix.InsertKey('Smith', 1);                            { InsertNumKey for numeric keys }
Ix.FindKey('Smith', Rec, Exact);                     { FindNumKey for numeric keys }
Ix.SeekFirst; While Ix.IdxError = 0 Do Begin Write(Ix.GetCurrRecord); Ix.SeekNext; End;
Ix.Done;
```

Besides the calls every index object has there are those of the format:

| Call | What it does |
|---|---|
| `IdxCreate(Expr, KeyLen, Type)` | create an empty index (open for writing afterwards) |
| `InsertKey`, `InsertNumKey` | add a key (splits nodes, grows the tree); a key inserted later goes after equal ones |
| `DeleteKey`, `DeleteNumKey` | remove a key *and* record number; underfull nodes borrow from or merge with a neighbour; the tree shrinks |
| `Compact` | rewrite the file packed, reclaiming blocks of merged-away nodes |
| `AddTag`, `Build(DB)` | make the file from a table: any expression `MKExpr` evaluates; key type and length come from the first record (key length 0 = as long as the value) |
| `Reindex(DB)` | rebuild the open index from the table: a plain field name or `UPPER(field)` takes the short way, any other expression goes through `MKExpr` |
| `ReindexField(DB, n, upper)`, `ReindexExpr(DB, Expr)` | rebuild from field *n* (keys in capitals if *upper*), or from an expression |

Positions are not preserved across inserts and deletes: seek again afterwards.
Key sizes are rounded up to a multiple of 4 as dBase does. dBase II tables work with the
same index code (the index only sees the table through `DataBase`). A native dBase II
index file format is **not** supported (no specification or sample was found).
`Build` was checked against the three real dBase indexes (`ndx-char`, `ndx-num`, `ndx-date`):
same key length and type, and every record in the same place.

### MKIdxMdx – MDX (`src/MKIdxMdx.pas`)

`MdxIdxObj`: open a multi-tag `.MDX` and walk or search one tag at a time; with `OpenIdx` also
add and remove single keys, and with `AddTag` and `Build` write a whole file.

```pascal
X.Init('QAID'); X.OpenIdxRead;
X.SelectTag(X.FindTag('IMPORTANCE'));
X.SeekFirst; While X.IdxError = 0 Do Begin WriteLn(X.GetCurrRecord); X.SeekNext; End;
X.Done;
```

Besides the calls every index object has: `KeyFormat` (raw format byte of the tag header),
`GetCurrKeyLong`'s counterpart `CurrKeyLong` (value of a `+` key), `InsertLongKey` and `DeleteLongKey`
(`+` tags; `InsertNumKey` also takes a whole number for a `+` tag), and the functions
`MdxLongKey(V)` and `MdxNumKey(V)` (key bytes of a `+` and of a `D`/`F` value).

```pascal
X.Init('QAID'); X.OpenIdx;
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
the file unreferenced (no free list; `Reindex(DB)` writes the file again and reclaims them). The file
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

#### Writing: `AddTag`, `Build` (the unit `src/MKIdxMdxW.pas` does the work)

```pascal
W.Init('QAID');
W.AddTag('QAID_NO', 'QAID_No', '', 0, False);                        { key length 0 = as long as the expression gives }
W.AddTag('ENGINEER_IMPORTANCE', 'STR(Engineer_No)+STR(Importance)', '', 0, False);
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
Numeric, date and logical keys, FOR conditions, unique and descending tags are refused (error 1190), because
the numeric key format is not understood beyond a few values. Branch pages (tags over about 40
to 125 keys) follow the DBD::XBase description and are checked only by reading them back, like
the reader. Not verified: that dBase itself opens the result. `Build` also sets byte 28 of the DBF
header (see [the production index flag](#the-production-index-flag-header-byte-28)) when the table
was opened for writing and the MDX has the table's name.

### MKIdxCdx – CDX (`src/MKIdxCdx.pas`)

`CdxIdxObj`: reads FoxPro / Visual FoxPro compound indexes: tag directory, tag headers (key and
FOR expressions, unique/FOR flags), compressed leaf pages, branch pages. With `OpenIdx` it also adds
and removes single keys; with `AddTag` and `Build` it writes a whole file.

Besides the calls every index object has: `TagOptions` (raw option byte of the tag header), and
the function `CdxNumKey(V)` (the 8 bytes of a numeric or date key).

```pascal
Cdx.Init('ROOMS');  Cdx.OpenIdx;
Cdx.SelectTag(Cdx.FindTag('ROOMNAME'));
Cdx.InsertKey('Ballroom', 17);      { key and record number name one entry }
Cdx.DeleteKey('Ballroom', 17);
Cdx.SelectTag(Cdx.FindTag('PRICE'));  Cdx.SetKeyKind('N');
Cdx.InsertNumKey(12.5, 17);
```

A leaf page is decoded, changed and packed again; a full leaf splits (and a full branch page
likewise, up to a new root); an emptied leaf is unlinked and dropped from its branch, and a root
with one entry left is replaced by its child. Pages that go out of use stay in the file
unreferenced (no free list is kept; `Reindex(DB)` writes the file again and reclaims them). Unique and
descending tags are refused (1050), the FOR condition is the caller's business, and the DBF is not
touched. Errors: 1090 opened read only, 1112 key and record already there, 1110 not there.
Every change was checked on 3000 records in random order (character and numeric tags, 2 to 4
levels): the tag read back equals the one `Build` makes from the same table, after the inserts, part
way through deleting, when empty, and after refilling; `tests/cdxcheck.py` accepts the files; and
Harbour 3.0.0 opens them, walks them in order and finds every key. Not verified: FoxPro itself.

Call `SetKeyKind('N')` after `SelectTag` for numeric tags (it fixes how dropped trailing
bytes are restored; it is reset by the next `SelectTag`). Verified on 11 real files, and on one made by Harbour 3.0.0 with numeric, integer, date and character tags (8 byte keys; dates are Julian day numbers), the
largest with 311,314 keys in a 4 level tree; every key of every tag was compared with the key
expression evaluated on the DBF. **Not verified on a real file:** descending tags.

### MKIdxNsx – NSX (`src/MKIdxNsx.pas`)

NSX is the index format of the Six / Apollo driver (Harbour's DBFNSX): up to 50 tags per file,
1024 byte pages, little endian. Like NTX the branch pages hold real keys; every key also carries
its record number, so equal keys are in record order. Leaf keys are compressed: duplicate prefix
(taken from the key that comes *before* in index order, which can be a branch key), trailing fill,
and run length (`FF xx yy`, `FF 01` = a literal `FF`).

```pascal
Nsx.Init('PEOPLE');  Nsx.OpenIdxRead;          { PEOPLE.NSX }
Nsx.SelectTag(Nsx.FindTag('NAME'));
Nsx.SeekFirst;
While Nsx.IdxError = 0 Do
  Begin
  WriteLn(Nsx.GetCurrRecord, ' ', Nsx.GetCurrKeyStr);
  Nsx.SeekNext;                                { IdxError 9999 at the end }
  End;
Nsx.FindKey(NsxNumKey(-993.25), Rn, Exact);    { numeric and date keys: 8 byte doubles as in CDX }
```

`NsxIdxObj` has the calls every index object has; `GetKeyType` (`C N D L T`) comes from the tag
header, so no `SetKeyKind` is needed. Empty leaf pages (which the format allows) are skipped.

```pascal
Nsx.Init('PEOPLE');  Nsx.OpenIdx;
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
split. Pages that go out of use stay in the file unreferenced (no free list; `Reindex(DB)` writes the file
again and reclaims them). Unique and descending tags are refused (1050); the FOR condition is
the caller's. Errors: 1090 opened read only, 1112 key and record already there, 1110 not there.
Checked on 3000 records in random order (three tag types: inserts, deletes down to empty, refill,
each compared with a full `Build`), and on the Harbour made `bigsx.nsx` itself (five sixths of
the keys of every tag taken out and put back in another order: the original order returns exactly);
`tests/nsxcheck.py` accepts the files and Harbour 3.0.0 opens them, walks them in the same order as
the original and finds every key. Not verified: Six itself.

#### Writing: `AddTag`, `Build` (the unit `src/MKIdxNsxW.pas` does the work)

```pascal
W.Init('PEOPLE');
W.AddTag('NAME', 'UPPER(Name)', '', 0, False);   { up to 50 tags, names up to 11 characters }
W.AddTag('BORN', 'Born', '', 0, False);
W.Build(DB);                                    { writes PEOPLE.NSX from the DBF }
```

`Build` writes character, numeric and date keys (logical: error 1190), whole file at once, as the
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

### MKIdxNtx – Clipper NTX (`src/MKIdxNtx.pas`)

`NtxIdxObj`: one NTX file holds one index: a plain B-tree of 1024 byte pages whose *branch pages hold real
keys and record numbers* (so a walk visits a branch key between its two children). A page is a
key count, a table of 16 bit item offsets, and items of left child, record number and key.

```pascal
Ntx.Init('PEOPLE');  Ntx.OpenIdxRead;        { PEOPLE.NTX, read only }
Ntx.SeekFirst;
While Ntx.IdxError = 0 Do
  Begin
  WriteLn(Ntx.GetCurrRecord, ' ', Ntx.GetCurrKeyStr);
  Ntx.SeekNext;                              { IdxError 9999 at the end }
  End;
Ntx.FindKey('SMITH', Rn, Exact);             { first key >= the search key }

W.Init('PEOPLE');                            { writing: one tag }
W.AddTag('', 'UPPER(Name)', '', 0, False);
W.Build(DB);                                 { writes PEOPLE.NTX }
```

`NtxIdxObj` has the calls every index object has, and `MaxKeys` (keys a page holds). Keys are
compared as bytes. `GetKeyDecimals` / `SetKeyDecimals` are the decimals of a numeric key.

```pascal
Ntx.Init('PEOPLE');  Ntx.OpenIdx;
Ntx.InsertKey('SMITH', 17);     { key and record number name one entry }
Ntx.DeleteKey('SMITH', 17);
Ntx.InsertNumKey(12.5, 17);     { numeric keys in Clipper's text form }
```

This is a plain B-tree: a full page splits around its middle key, which moves up into the parent;
deleting a key from a branch page puts the key before it in its place; a page that falls under half
full takes a key from its neighbour or is joined with it, so pages stay at least half full (the root
is dropped when it runs empty). Pages that go out of use stay in the file unreferenced (no free
list; `Reindex(DB)` writes the file again and reclaims them). Unique and descending indexes are refused
(1050), the FOR condition is the caller's business. Errors: 1090 opened read only, 1112 key and
record already there, 1110 not there. Every change was checked on 3000 records in random order
(character, long character and numeric keys, 2 to 3 levels), after the inserts, part way through
deleting, when empty and after refilling, against a full `Build`; `tests/ntxcheck.py
--minfill` accepts the files and Harbour 3.0.0 opens them, walks them in order and finds every key.

`Build` (the unit `src/MKIdxNtxW.pas` does the work) writes character, numeric and date keys
(logical: error 1190; a FOR condition or a unique flag: 1190); a numeric key is as wide as its field
when the expression is a plain field, otherwise give the key length to `AddTag` and call
`SetKeyDecimals` first; equal keys are in record order; pages are filled as full as the tree height
allows. `NtxNumKey` and `NtxKeyNum` live in `MKIdxNtxW`.

Verified: `ntx-char.ntx` (made by Clipper, from the DBD::XBase tests) – header, branch and leaf
pages, duplicate keys; files written for it and for tables of 0 to 3000 records read back key for
key and pass `tests/ntxcheck.py`. Numeric keys are text: the absolute value zero filled to the field
width, and for a negative number every digit `d` replaced by `chr(92 - d)` so that it still sorts
(`NtxNumKey` / `NtxKeyNum`, unit `MKIdxNtxW`); dates are `YYYYMMDD`. That rule comes from indexes made by Harbour 3.0.0
(`private-samples/ntx/harbour/`): all its keys decode, and indexes rebuilt by `Build` have the same
keys, key length, decimals and page capacity. Harbour 3.0.0 opens the files `Build` writes and finds every key (`tests/harbour/`). Not verified: Clipper itself opening one, unique and descending indexes (flags are read only), FOR
conditions, compound `.CTX` files.

### MKExpr – expression evaluator (`src/MKExpr.pas`)

Evaluates the expressions found in index headers against the current record of a
`DataBase`: fields, literals, `+ - * /`, comparisons (`== = <> # != < > <= >=`), `.NOT. .AND.
.OR.`, and the functions `UPPER LOWER TRIM RTRIM LTRIM ALLTRIM STR LEFT RIGHT SUBSTR LEN VAL
DTOS DELETED`. `EvalExpr`, `EvalCondition` (FOR conditions), `EvalKey` (the bytes an index
stores), `ExprKeyLength`. Not re-entrant. Field names longer than 10 characters fall back to
their first 10 characters (Visual FoxPro tables inside a database keep the long names in the
`.dbc`).

#### Writing: `AddTag`, `Build` (the unit `src/MKIdxCdxW.pas` does the work)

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

### Memo files: MKMemoAbs and MKMemoOpn

Memo files are separate files with their own formats, so they follow the same pattern as the indexes:
one abstract object, `AbsMemoObj` (`MKMemoAbs`), and a descendant per format. `MKMemoOpn` makes the
right one for a table, from the version byte of the DBF header and, where that is not enough, the
files that are there. `DataBase` does that for you; the memo objects can also be used on their own.

| Unit | Object | Format | Tables (version byte) | Memo field |
|---|---|---|---|---|
| `MKMemoDbt` | `Dbt3MemoObj` | dBase III `.DBT`: 512 byte blocks, text ends with `$1A $1A`, no length | `$83` | 10 characters: block number |
| `MKMemoDbt` | `Dbt4MemoObj` | dBase IV / for Windows `.DBT`: block size in the header, `$FF $FF $08 $00` and a length in front of each memo | `$8B`, `$8C`, `$04` | 10 characters: block number |
| `MKMemoFpt` | `FptMemoObj` | FoxPro / Visual FoxPro `.FPT`: big endian, block size (64) in the header, type and length in front of each memo | `$F5`, `$30`–`$32` | 10 characters, or 4 bytes in Visual FoxPro |
| `MKMemoSmt` | `SmtMemoObj` | Six / Apollo / Harbour `.SMT`: block size in the header, plain data in the blocks | `$E5` | 10 bytes: type, length, block |

`MKMemoBlk` (`BlockMemoObj`) sits between them and does what they have in common: the file, the header,
numbering the blocks, and where a memo goes. A memo written again stays where it is when it still
fits; the last memo of the file grows and shrinks at the end of the file; anything else that does not
fit is added at the end, and the blocks it leaves are **not** reused (no free list: copy the table to
get them back). The calls (all virtual): `OpenMemo`, `OpenMemoRead`, `CreateMemo`, `CloseMemo`,
`SetBlockSize`, `RefFromField` and `RefToField` (the memo field of a record to and from a `MemoRefType`:
block, length, type), `MemoLength`, `ReadMemo`, `WriteMemo`, `DeleteMemo`, `GetNextBlock`, `GetFormat`,
`GetBlockSize`, `IsOpen`, `IsReadOnly`. Errors are in `MemoError`; a call a format does not have gives 1220.

Things to know: a dBase III memo cannot hold the byte `$1A` (it is the terminator; `WriteMemo` gives 1050);
a Six memo's length lives in the field of the record, not in the file, so a `MemoRefType` must come from
the field. Harbour 3.0.0 packs `.DBT` blocks one byte tighter than dBase III does (a memo of 511 bytes
gets one terminator and one block); the reader stops at the first `$1A`, and rewriting a memo never
assumes more blocks than Harbour used.

Checked on real files – `test.dbt` (dBase III, DBD::XBase), `qaid.DBT` (dBase for Windows), `afox5.FPT`
(FoxPro 5) – and on `.DBT`, `.FPT` and `.SMT` files made by Harbour 3.0.0, with memos of 0 to 70,000
bytes around the block boundaries. Writing was checked by reading back, and by Harbour 3.0.0 reading the
memos MKDBF wrote (`tests/harbour/read_memo.prg`). Not verified: dBase, FoxPro or Six themselves reading
a memo MKDBF wrote, the `.DBT` header bytes dBase for Windows keeps at 16 to 19 (copied from `qaid.DBT`),
`G` and `P` fields (read like memo fields, never seen), `.FPT` files over 2 GB.

### Format summary

| | Tables | Read index | Write index |
|---|---|---|---|
| dBase II | read, create, append | via NDX code on the table | – |
| dBase III / IV | read, create, edit | NDX | NDX (insert, delete, compact, reindex) |
| dBase for Windows (Level 7) | read, edit | MDX | MDX (character and `+` tags from the DBF; insert and delete single keys) |
| FoxPro / Visual FoxPro | read, edit | CDX | CDX (whole file from the DBF; insert and delete single keys) |
| Clipper | read, edit (as dBase III) | NTX | NTX (whole file from the DBF; character, numeric and date keys; insert and delete single keys) |
| Six / Apollo (Harbour DBFNSX) | read, edit (as dBase III) | NSX | NSX (whole file from the DBF; character, numeric and date keys; insert and delete single keys) |

## The xBase interpreter

`xbase/` holds `xb`, a text-mode interpreter for the dBase / Clipper language over these units: tables of every layout
MKDBF reads, NDX / MDX / CDX / NTX / NSX indexes (kept up to date by APPEND and REPLACE) and memo fields.
`xb prog.prg` runs a program (a file without top level statements starts at `MAIN` or its first procedure, Clipper style);
`xb` alone gives a dot prompt, where a command typed is run at once. Build: `./build.sh` (`build\xb.exe` on Windows).

It leans towards dBase; Harbour 3.0.0 is the yardstick for what an expression or command gives, and every script in
`tests/xbase/` was run under Harbour first (`hbmk2 -gtcgi`): `./build.sh test` checks that `xb` prints the same.

| Area | What is there |
|---|---|
| Language | `IF/ELSEIF`, `DO WHILE`, `FOR/NEXT`, `DO CASE`, `LOOP`, `EXIT`, `DO proc WITH`, `PROCEDURE` / `FUNCTION` (also in separate `NAME.PRG` files, loaded when called), `PARAMETERS`, `PRIVATE` / `PUBLIC` / `LOCAL` / `STATIC` (all dynamically scoped, as in dBase), `RELEASE`, `STORE`, `:=` `+=` `++` ..., `&macro` (`&x`, `&x.`, `&(expr)`, in strings, assignment), `FOR EACH` (also `a, b IN x, y`, `c:__enumIndex()`), `#command` / `#xcommand` / `#translate` / `#xtranslate` (markers `<x>` `<x,...>` `<*x*>` `<(x)>` `<x: A,B>`, optional `[ ]`; result `<"x">` `<(x)>` `<{x}>` `<.x.>`), `;` between statements, hashes (`{"a" => 1}`, `h[k]`, `FOR EACH`, `hb_HGet` / `hb_HSet` / `hb_HDel` / `hb_HKeys` / `hb_HValues` ... ), `hb_At`, `hb_ATokens`, `hb_Bit*`, `hb_MD5` / `hb_SHA1` / `hb_CRC32`, `hb_Base64*`, `hb_UTF8*`, `hb_DefaultValue` ..., `BEGIN SEQUENCE / BREAK / RECOVER USING`, `ON ERROR DO` |
| Values | character, numeric (with the width and decimals Harbour shows), date, logical, `NIL`, arrays (`{1,2}`, `a[i,j]`, `LOCAL a[3,4]`, `AADD ASIZE AINS ADEL ACLONE ASCAN AEVAL ASORT AFILL ACOPY ATAIL`), code blocks (`{\|x\| x+1}`, `EVAL`); arrays are shared by reference, `@var` passes a variable by reference |
| Functions | strings, numbers, dates, `TRANSFORM` (picture strings, unit `XBPict`), `IIF`, `TYPE`, `VALTYPE`, `EMPTY`, and the database ones (`EOF FOUND RECNO RECCOUNT DELETED FIELD FIELDGET ALIAS SELECT INDEXORD INDEXKEY FILE ...`) |
| Tables | `USE` (`SHARED`, `ALIAS`, `INDEX`, `IN`), `SELECT`, `GO`, `SKIP`, `APPEND BLANK`, `REPLACE`, `DELETE`, `RECALL`, `PACK`, `ZAP`, `LOCATE` / `CONTINUE`, `SEEK`, `COUNT` / `SUM` / `AVERAGE` (`FOR`, `WHILE`, `ALL`, `NEXT`, `REST`, `RECORD`), `LIST` / `DISPLAY`, `INDEX ON ... TO` / `REINDEX`, `SET INDEX`, `SET ORDER`, `SET FILTER`, `SET DELETED`, `SET SOFTSEEK`, `SET EXACT`, `SET DECIMALS`, `SET DATE`, `SET CENTURY` |
| Screen | `CLS`, `@ r,c SAY [PICTURE]`, `@ r,c GET` (`PICTURE` with `@!` `@R` `@E` and templates, `VALID`, `WHEN`, `RANGE`, `COLOR`), `READ`, `@ ... TO` boxes, `@ ... CLEAR`, `@ r,c PROMPT` / `MENU TO`, `ACHOICE`, `BROWSE`, `EDIT` / `CHANGE`, `SET COLOR`, `SET CURSOR`, `SET MESSAGE`, `SET CONFIRM`, `INKEY`, `KEYBOARD`, `LASTKEY`, `UPDATED`, `ROW` `COL` `MAXROW` `MAXCOL`, `SETPOS`, `DEVOUT`, `DISPBOX`, `SCROLL`, `SAVESCREEN` / `RESTSCREEN`; `?` and `WAIT` / `ACCEPT` / `INPUT` use the screen once it is in use |
| Tables | `SET RELATION TO expr INTO alias [ADDITIVE]` (the child follows its parent whenever it is used), `alias->(expr)`, `UPDATE FROM alias ON key REPLACE f WITH e [RANDOM]`, `JOIN WITH alias TO file [FOR] [FIELDS]`, `COPY STRUCTURE EXTENDED`, `CREATE file FROM struct`, `DBCREATE`, `DBSTRUCT`, `FIELDTYPE` / `FIELDSIZE` / `FIELDDECI` |
| Functions | `Db*` / `Ord*` families, `AFields`, `FOpen` `FCreate` `FRead` `FWrite` `FSeek` `FClose`, `Directory` `ADir`, `Secs` `TString` `AmPm` `ElapTime`, `Soundex`, `Descend`, `Bin2I` `I2Bin` `Bin2W` `Bin2L` `L2Bin`, `MLCount` `MemoLine`, `SetKey`, `Alert`, `Random` |
| Browser | `xbrowse [folder|table.dbf]`: text-mode browser (phase 1): table chooser, grid and form views, change values in either, add, delete/recall, go to record, find (F4/F8), sort/order (F7), filters (F9), change/delete all shown records, print or save (list, REPORT/LABEL layouts, table, CSV, fixed-width; Ctrl-P), mouse, change structure, new table, colour schemes, fields from related tables, the records of another table that point at this one (one-to-many, Esc comes back), memo editing, undo/redo (Ctrl-Z / Ctrl-Y), help (F1) and menu (Ctrl-O, or F10) |
| Reports | `REPORT FORM` reads dBase III / Clipper `.FRM` files: headings, columns, totals, groups, `PLAIN` `SUMMARY` `HEADING` `TO FILE` `NOCONSOLE`; `LABEL FORM` reads `.lbl` files |
| Control | `SWITCH` (with fall-through), `FOR EACH`, `TEXT` / `ENDTEXT`, `FIND`, blocks with several expressions `{|| a, b}` |
| Errors | `ErrorBlock()`, `BREAK()`, `BEGIN SEQUENCE ... RECOVER USING oErr` with Harbour's error object members (`oErr:description`, `operation`, `genCode`, `subCode`, `severity`, `filename`, `osCode`, `canDefault`), checked against Harbour |
| Programs | `STATIC` (file level and inside a procedure), `#define` (also with parameters), `#undef`, `#ifdef` / `#ifndef` / `#else` / `#endif`, `#include`, `SAVE TO` / `RESTORE FROM` (`.mem` files as Clipper and Harbour write them), `MEMOREAD`, `MEMOWRIT`, `FERASE`, `FRENAME` |
| Files | `COPY TO` (table, `SDF`, `DELIMITED [WITH]`), `COPY STRUCTURE`, `COPY FILE`, `APPEND FROM` (table, `SDF`, `DELIMITED`), `SORT TO ... ON f/D/C`, `TOTAL ON ... TO` |

**The screen.** `XBScr` keeps a grid of character cells with colours (Clipper colour strings) and `XBTerm` draws it on a real
terminal (ANSI sequences; raw keyboard through termios on Unix, the console API on Windows), keys arriving as Clipper `INKEY()`
codes. Without a terminal (a pipe, the test scripts) the grid stays in memory, `KEYBOARD` stuffs the keys, and the grid is printed
when the program ends (`SCREENDUMP` prints it at once); `INKEY(0)` with nothing typed ahead then answers Esc, so a program does not
hang. `XB_VIRTUAL=1` forces that mode on a terminal. The cells hold PC (CP437) line characters; they are drawn as UTF-8 boxes on a
terminal and as `+-|=` in the printed grid. Not yet: `READ` with `SET FORMAT`, `@ GET` of memo fields, full windows (`WINDOW`, `DEFINE`).

Not there yet: `SET SKIP`, report and label forms, `MODIFY STRUCTURE`, lexical
`LOCAL` scope (a code block does not keep the variables of the procedure that made it), object syntax beyond `obj:member` reads, `LIST` is dBase III style (a `Record#` heading) and not checked against dBase.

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
| 1120 | a temporary file of the index sort could not be made, written or read |
| 1112 | key and record number already in the index (insert) |
| 1130 | index expression is not a field name (obsolete: `Reindex` now evaluates any expression) |
| 1140 | no tag selected, or tag number out of range |
| 1150 | a pointer leads outside the file |
| 1160 | damaged leaf page (CDX) |
| 1170–1175 | index writers (`AddTag`, `Build`): too many tags, bad tag, unusable key length, no tags, duplicate tag name, directory too large (CDX) |
| 1190 | a key or tag type the format does not write (logical, numeric in MDX, FOR condition, unique) |
| 1180–1183 | dBase II create: field count, field type, record length, name length |
| 1200 | operation not allowed in this state (e.g. create on an open table) |
| 1210 | not open |
| 1220 | the index or memo format does not have this call (the base objects `AbsIdxObj` and `AbsMemoObj` answer every call so) |
| 1250 | the memo file could not be made or closed |
| 1300–1303 | expression: syntax error, unknown field, unknown function or wrong type, too long |
| 9999 | end (or start) of the index reached; the position stays on the last (first) key. Also `FindKey` when every key is lower |

## Tests

`./build.sh test` builds everything and runs these, in scratch folders (nothing is left in
the project), then checks by checksum that the sample files were not modified.

| Program | Checks |
|---|---|
| `tests/dumpdbf.pas` | **tool**: `dumpdbf file[.dbf] [n]` prints the header, fields and first records; the test script runs it on every DBF in `private-samples/` |
| `tests/testdbf.pas` | all table dialects: field lists, record counts, values, deleted flags; dBase II read, append, and create (rebuilt file matches `dbase_02.dbf` byte for byte), and the creation limits |
| `tests/testmemo.pas` | memo files: the real `test.dbt`, `qaid.DBT` and `afox5.FPT` (every memo, lengths and starts); Harbour's `.DBT`, `.FPT` and `.SMT` (eleven memos of 0 to 70,000 bytes, byte for byte); writing through `DataBase` (create a table with a memo, append, change, grow, shrink, clear); each of the four formats on its own memo object (ten memos, reopen, rewrite in place, move to the end, grow the last, delete); the factory; the Harbour tables' memos rewritten for Harbour to read |
| `tests/testabs.pas` | **the same checks through `AbsIdxPtr` on all five formats**: make an index (`AddTag`, `Build`), read it forwards and backwards, look keys up, take 200 keys out and put them back, `Reindex`, open it again through `MKIdxOpn`; numbers on the formats that have them; the base object's answers |
| `tests/testndx.pas` | NDX reading against real dBase files (DBD::XBase, Alpha Four); creating, inserting (ascending, descending, random, duplicates, deep trees), deleting to empty with rebalancing, `Compact`, `Reindex` compared with the real indexes, `Build` from expressions (also compared with the real indexes), and indexes over dBase II tables |
| `tests/ndxcheck.py` | independent NDX structure check: depth, branch keys, ordering, half-full nodes (`--minfill`); run on real and written files |
| `tests/testmdx.pas` | MDX reader on the two real files (every key compared with its DBF record) and on a made-up file with branch pages; the MDX writer: `engineer.MDX` rebuilt byte for byte, the character and `+` tags of `qaid.MDX` rebuilt, a 3000 record table with several levels, and the error cases; inserting and deleting single keys: 3000 random keys in and out of two character tags down to empty, and every tag of copies of the two real dBase files taken empty and refilled (the files come back identical byte for byte) |
| `tests/make_test_mdx.py` | makes that multi-level MDX file |
| `tests/mdxcheck.py` | independent MDX structure check: tag table and name tree, tag headers, depth, ordering, branch keys; `--strict` demands every block be accounted for (true for files `MKIdxMdxW` writes) |
| `tests/testntx.pas` | NTX reader on `ntx-char.ntx` (forward and backward walks, every key looked up, record order) and on Harbour-made numeric, integer, date, character and combined indexes (every key decoded and rebuilt by the writer); inserting 3000 keys in random order into a one record index, deleting them in another random order down to empty and refilling (three key types, compared with a full build at each stage); the NTX writer for `ntx-char.dbf` (same record order as the real index) and for tables of 0, 1, 7, 11, 12, 133 and 3000 records; error cases |
| `tests/ntxcheck.py` | independent NTX structure check: header, offset tables, leaf depth, key and record order, every page reached once |
| `tests/testnsx.pas` | NSX reader on the Harbour-made `num_nsx.nsx` (5 tags) and `bigsx.nsx` (6000 records, 4 tags, 3 levels): every key against the record, forward and backward walks, every key looked up, numeric lookup; the NSX writer: both files rebuilt from their DBFs and compared key by key, tables of 0 to 5000 records, error cases; inserting and deleting single keys: 3000 random keys in and out of three tag types down to empty, and editing the Harbour made `bigsx.nsx` |
| `tests/nsxcheck.py` | independent NSX structure check: decompresses the leaves itself, checks used areas, depth, key and record order |
| `tests/testcdx.pas` | CDX reader on `rooms.cdx` and 10 real Visual FoxPro files (every key checked against the key expression evaluated on the DBF, lookups through branch pages); the CDX writer rebuilt from the DBFs and compared key by key; inserting 3000 keys in random order into a one record index, deleting them in another random order down to empty and refilling (character and numeric tags, compared with a full build at each stage); error cases; a made-up file with numeric keys; Harbour's numeric, integer, date and character tags decoded and rebuilt |
| `tests/make_test_cdx.py` | makes that multi-level CDX file and the lists of its keys |
| `tests/cdxcheck.py` | independent CDX structure check: decodes the compressed leaves itself; `--strict` also demands no unreachable pages (true for files `MKIdxCdxW` writes) |
| `tests/dumpcdx.pas` | **tool**: `dumpcdx file[.cdx]` lists tags, expressions, tree height and key counts, and checks each tag walks in order |

Current results: `testdbf` 163 checks, `testmemo` 238, `testabs` 243, `testndx` 551, `testmdx` 293, `testntx` 315, `testnsx` 442, `testcdx` 596; 78 NDX files, 15 MDX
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
| `memo/` | `test.dbf`/`.dbt` (dBase III), `afox5.dbf`/`.FPT` (FoxPro 5), `types.dbf` | DBD::XBase test suite |
| `memo/harbour/` | `memo_ntx` (`.dbt`), `memo_cdx` (`.fpt`), `memo_nsx` (`.smt`): eleven memos of 0 to 70,000 bytes each; `make_memo.prg` makes them | made here with Harbour 3.0.0 |
| `cdx/rooms.*` | FoxPro CDX with FOR tags, `5_cdx.t` | DBD::XBase test suite |
| `cdx/foxprodb/` | `calls`, `contacts`, `setup`, `types` (VFP) | github.com/infused/dbf test fixtures |
| `cdx/stonefield/` | `coremeta`, `sdtmeta`, `props`, `sdtuser`, `dbcxreg` | Stonefield Database Toolkit (Doug Hennig) |
| `cdx/prrolls/` | 311,314 records, 3 MB CDX, 21 MB DBF | github.com/pcharbon70/xbase test data |

`./build.sh test` skips a group of tests quietly if its folder is missing (the test programs themselves expect their files to be there).

## Status and known gaps

* Written and tested against real files: dBase II/III/IV/VFP/Level 7 tables, NDX (read, insert, delete,
  compact, reindex), MDX read, write, insert and delete, CDX read and write, NTX read and write. The unverified items are listed under each
  unit above; the main ones are MDX branch pages, MDX multi-digit and negative numbers, and whether
  FoxPro, dBase, Clipper and Six accept files written by `MKIdxCdxW`, `MKIdxMdxW`, `MKIdxNtxW` and `MKIdxNsxW`
  (Harbour 3.0.0 accepts the NTX, CDX and NSX ones, see `tests/harbour/`).
* Not implemented (see `TODO.md`): MDX numeric keys, a memo free list, creating Visual FoxPro and
  Level 7 tables, `.IDX` indexes, native dBase II index files, descending
  tags, FOR conditions in NDX/MDX.
* Records are limited to 65500 bytes and 255 fields.
* Rebuilding an index (`Build`, `Reindex`, `Compact`, every format) sorts through `MKIdxSort`: the keys are sorted
  in memory up to `IdxSortMemory` bytes (64 MB at the start), then in runs written to temporary files
  (in `MKTempDir`) that are merged 16 at a time, so memory use does not grow with the number of records;
  only disk space does (about the size of the keys plus four bytes a record, twice while merging). A table of 3 million records
  rebuilds in about 6 MB with `IdxSortMemory := 4000000`. The environment variable `MKDBF_SORTMEM` sets the
  limit without changing the program (the tests use it to force the temporary files).

## Licence

The project is licensed under the GNU General Public License, version 3 or later (see `LICENSE`); the units carry `SPDX-License-Identifier: GPL-3.0-or-later`, as in MK-FPC. The original
copyright note of the 1993 code (Mark May, MK Software) is kept in the file headers.
