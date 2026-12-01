{ SPDX-License-Identifier: GPL-3.0-or-later }
Program TestMemo;
{$I MKB.Def}

{ TestMemo - memo files: .DBT (dBase III, dBase IV / for Windows), .FPT (FoxPro) and .SMT (Six).

  Usage: testmemo <folder with the memo samples> <folder with Data/qaid>  [keep]
    (the samples are private-samples/memo and private-samples/Data)
  'keep' leaves the Harbour tables whose memos were rewritten as testmemo_h_*.dbf/.fpt/... so
  that tests/harbour/read_memo.prg can check that Harbour reads what MKDBF wrote.

  Real files:  test.dbt (dBase III, DBD::XBase), qaid.DBT (dBase for Windows), afox5.FPT (FoxPro 5).
  Harbour made: memo_ntx (.DBT), memo_cdx (.FPT), memo_nsx (.SMT), eleven memos each, of the lengths
  below, with the bytes chr(65 + ((k - 1 + n * 5) mod 26)).
  Exit code: 0 = all passed, 1 = something failed. }

Uses MKMemoAbs, MKMemoOpn, MKDBF, MKString, MKFile;

Const
  HLens: Array[1..11] of LongInt = (0, 5, 100, 511, 512, 513, 2000, 70000, 63, 64, 65);

Var
  Passed, Failed: LongInt;
  Dir, DataDir: String;
  KeepFiles: Boolean;

Procedure Check(Ok: Boolean; Msg: String);
  Begin
  If Ok Then
    Inc(Passed)
  Else
    Begin
    Inc(Failed);
    WriteLn('  FAIL: ', Msg);
    End;
  End;

Function Byte4(n, k: LongInt): Byte;
  Begin
  Byte4 := 65 + ((k - 1 + n * 5) Mod 26);
  End;

Type
  PBuf = ^Byte;
  BigBuf = Array[0..119999] of Byte;
  PBig = ^BigBuf;

{make the memo of record n, Len bytes, in B^}
Procedure MakeMemo(B: PBig; n, Len: LongInt);
  Var
    k: LongInt;

  Begin
  For k := 1 to Len Do
    B^[k - 1] := Byte4(n, k);
  End;

{does B^ hold exactly the memo of record n?}
Function IsMemo(B: PBig; n, Len: LongInt): Boolean;
  Var
    k: LongInt;

  Begin
  IsMemo := True;
  For k := 1 to Len Do
    If B^[k - 1] <> Byte4(n, k) Then
      Begin
      IsMemo := False;
      Exit;
      End;
  End;

Procedure KillFile(Nm: String);
  Var
    F: File;

  Begin
  Assign(F, Nm);
  Erase(F);
  If IoResult <> 0 Then;
  End;

Function OpenTable(Var DB: DataBase; Name: String; RO: Boolean): Boolean;
  Begin
  DB.Init(Name);
  If RO Then
    DB.DBOpenRead
  Else
    DB.DBOpen;
  OpenTable := (DB.DBError = 0);
  End;

{ ---- the real files ---- }

Procedure TestRealDbt3;
  Const
    Texts: Array[1..3] of String[40] = ('This is a memo for record no one', 'This is a memo for record 2', 'This is a memo for record 3');

  Var
    DB: DataBase;
    i: Word;

  Begin
  WriteLn('real: test.dbt (dBase III, DBD::XBase)');
  If Not OpenTable(DB, Dir + '/test', True) Then
    Begin
    Check(False, 'open test.dbf, error ' + Long2Str(DB.DBError));
    Exit;
    End;
  Check(DB.HasMemoFields and DB.MemoFileOpen, 'memo fields and the memo file are open');
  Check(DB.GetMemoObj^.GetFormat = mfDbt3, 'recognised as dBase III');
  Check(DB.GetMemoObj^.GetBlockSize = 512, 'block size ' + Long2Str(DB.GetMemoObj^.GetBlockSize));
  For i := 1 to 3 Do
    Begin
    DB.GetRecord(i);
    Check(DB.GetMemoField(3) = i, 'record ' + Long2Str(i) + ' has block ' + Long2Str(DB.GetMemoField(3)));
    Check(DB.GetMemoText(3) = Texts[i], 'record ' + Long2Str(i) + ' memo: ' + DB.GetMemoText(3));
    Check(DB.GetMemoLength(3) = Length(Texts[i]), 'record ' + Long2Str(i) + ' length ' + Long2Str(DB.GetMemoLength(3)));
    End;
  Check(DB.GetMemoObj^.GetNextBlock = 4, 'next block ' + Long2Str(DB.GetMemoObj^.GetNextBlock));
  DB.Done;
  End;

Procedure TestRealFpt;
  Const
    Texts: Array[1..4] of String[16] = ('first desc.', 'second desc.', 'first mess.', 'second mess.');

  Var
    DB: DataBase;
    Ref: MemoRefType;

  Begin
  WriteLn('real: afox5.FPT (FoxPro 5, four byte references)');
  If Not OpenTable(DB, Dir + '/afox5', True) Then
    Begin
    Check(False, 'open afox5.dbf, error ' + Long2Str(DB.DBError));
    Exit;
    End;
  Check(DB.GetDialect = dbFoxPro, 'a Visual FoxPro table');
  Check(DB.HasMemoFields and DB.MemoFileOpen and (DB.GetMemoObj^.GetFormat = mfFpt), 'memo file open as FPT');
  Check(DB.GetMemoObj^.GetBlockSize = 64, 'block size ' + Long2Str(DB.GetMemoObj^.GetBlockSize));
  DB.GetRecord(1);
  Check(DB.GetMemoField(4) = 8, 'record 1, DESC: block ' + Long2Str(DB.GetMemoField(4)));
  Check(DB.GetMemoText(4) = Texts[1], 'record 1 DESC: ' + DB.GetMemoText(4));
  Check(DB.GetMemoText(5) = Texts[3], 'record 1 MESSAGE: ' + DB.GetMemoText(5));
  DB.GetRecord(2);
  Check(DB.GetMemoText(4) = Texts[2], 'record 2 DESC: ' + DB.GetMemoText(4));
  Check(DB.GetMemoText(5) = Texts[4], 'record 2 MESSAGE: ' + DB.GetMemoText(5));
  Check(DB.GetMemoLength(5) = 12, 'length ' + Long2Str(DB.GetMemoLength(5)));
  DB.Done;
  End;

Procedure TestRealDbt4;
  Const
    Lens: Array[1..18] of LongInt = (234, 1018, 232, 286, 110, 465, 179, 374, 318, 29, 218, 304, 107, 339, 1655, 0, 0, 0);
    Blocks: Array[1..18] of LongInt = (1, 2, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 0, 0, 0);

  Var
    DB: DataBase;
    i: Word;
    Total, Got: LongInt;
    B: PBig;

  Begin
  WriteLn('real: qaid.DBT (dBase for Windows)');
  If Not OpenTable(DB, DataDir + '/Data/qaid', True) Then
    Begin
    Check(False, 'open qaid.DBF, error ' + Long2Str(DB.DBError));
    Exit;
    End;
  Check(DB.GetDialect = dbLevel7, 'a Level 7 table');
  Check(DB.HasMemoFields and DB.MemoFileOpen and (DB.GetMemoObj^.GetFormat = mfDbt4), 'memo file open as dBase IV DBT');
  Check(DB.GetMemoObj^.GetBlockSize = 512, 'block size ' + Long2Str(DB.GetMemoObj^.GetBlockSize));
  Check(DB.GetMemoObj^.GetNextBlock = 21, 'next block ' + Long2Str(DB.GetMemoObj^.GetNextBlock));
  New(B);
  Total := 0;
  For i := 1 to 18 Do
    Begin
    DB.GetRecord(i);
    Check(DB.GetMemoField(6) = Blocks[i], 'record ' + Long2Str(i) + ' block ' + Long2Str(DB.GetMemoField(6)));
    Check(DB.GetMemoLength(6) = Lens[i], 'record ' + Long2Str(i) + ' length ' + Long2Str(DB.GetMemoLength(6)));
    Got := DB.GetMemoData(6, B^, SizeOf(B^));
    Check((Got = Lens[i]) and (DB.DBError = 0), 'record ' + Long2Str(i) + ' read ' + Long2Str(Got) + ' bytes');
    Inc(Total, Got);
    End;
  Check(Total = 5868, 'all the memos together: ' + Long2Str(Total) + ' bytes');
  DB.GetRecord(1);
  Check(Copy(DB.GetMemoText(6), 1, 24) = 'In Webhelp.hlp under the', 'the text starts: ' + Copy(DB.GetMemoText(6), 1, 24));
  DB.GetRecord(2);
  Check(Copy(DB.GetMemoText(6), 1, 26) = '* Run the following form'#13#10, 'record 2 starts: ' + Copy(DB.GetMemoText(6), 1, 26));
  Dispose(B);
  DB.Done;
  End;

{ ---- Harbour's files ---- }

Procedure ReadHarbour(Name: String; Fmt: MemoFormatType; BS: Word);
  Var
    DB: DataBase;
    i: Word;
    B: PBig;
    Got: LongInt;
    Bad: Word;

  Begin
  WriteLn('Harbour made: ', Name, ' (', MemoFormatName(Fmt), ')');
  If Not OpenTable(DB, Dir + '/harbour/' + Name, True) Then
    Begin
    Check(False, 'open ' + Name + ', error ' + Long2Str(DB.DBError));
    Exit;
    End;
  Check(DB.MemoFileOpen, 'the memo file is open');
  If Not DB.MemoFileOpen Then
    Begin
    DB.Done;
    Exit;
    End;
  Check(DB.GetMemoObj^.GetFormat = Fmt, 'format ' + MemoFormatName(DB.GetMemoObj^.GetFormat));
  Check(DB.GetMemoObj^.GetBlockSize = BS, 'block size ' + Long2Str(DB.GetMemoObj^.GetBlockSize));
  New(B);
  Bad := 0;
  For i := 1 to 11 Do
    Begin
    DB.GetRecord(i);
    Got := DB.GetMemoData(2, B^, SizeOf(B^));
    If (DB.DBError <> 0) or (Got <> HLens[i]) or (DB.GetMemoLength(2) <> HLens[i]) or Not IsMemo(B, i, Got) Then
      Begin
      Inc(Bad);
      Check(False, 'record ' + Long2Str(i) + ': ' + Long2Str(Got) + ' bytes, expected ' + Long2Str(HLens[i]) +
            ', error ' + Long2Str(DB.DBError));
      End;
    End;
  Check(Bad = 0, 'all eleven memos, 0 to 70000 bytes, are what was written');
  {a small buffer takes what it can hold}
  DB.GetRecord(7);
  Got := DB.GetMemoData(2, B^, 100);
  Check((Got = 100) and IsMemo(B, 7, 100) and (DB.GetMemoLength(2) = 2000), 'a 100 byte buffer gets the first 100 bytes of 2000');
  DB.GetRecord(1);
  Check((DB.GetMemoLength(2) = 0) and (DB.GetMemoText(2) = '') and (DB.DBError = 0), 'a record with no memo: length 0, no error');
  Dispose(B);
  DB.Done;
  End;

{ ---- writing, through DataBase ---- }

Procedure TestWriteTable;
  Var
    DB: DataBase;
    i: Word;
    B: PBig;
    Got, Bad: LongInt;
    NB, NB2, B7: LongInt;

  Begin
  WriteLn('writing memos through DataBase (dBase III table, .DBT)');
  New(B);
  DB.Init('tmemo_a');
  DB.AddField('ID', 'N', 4, 0);
  DB.AddMemoField('TXT');
  DB.DBCreate;
  Check(DB.DBError = 0, 'DBCreate with a memo field, error ' + Long2Str(DB.DBError));
  Check(FileExist('tmemo_a.DBT') or FileExist('tmemo_a.dbt'), 'the .DBT was made');
  Check(DB.MemoFileOpen and (DB.GetMemoObj^.GetFormat = mfDbt3), 'and is open as dBase III');
  For i := 1 to 11 Do
    Begin
    DB.ClearRecord;
    DB.PutField(1, Long2Str(i));
    MakeMemo(B, i, HLens[i]);
    DB.PutMemoData(2, B^, HLens[i]);
    If DB.DBError <> 0 Then
      Check(False, 'PutMemoData for record ' + Long2Str(i) + ', error ' + Long2Str(DB.DBError));
    DB.AppendRecord;
    End;
  Check(DB.DBError = 0, 'eleven records appended, error ' + Long2Str(DB.DBError));
  {the byte $1A cannot be in a dBase III memo}
  B^[0] := 65;
  B^[1] := $1A;
  DB.ClearRecord;
  DB.PutMemoData(2, B^, 2);
  Check(DB.DBError = 1050, 'a $1A in the text is refused, error ' + Long2Str(DB.DBError));
  DB.Done;
  {read it back}
  If Not OpenTable(DB, 'tmemo_a', True) Then
    Begin
    Check(False, 'reopen');
    Exit;
    End;
  Bad := 0;
  For i := 1 to 11 Do
    Begin
    DB.GetRecord(i);
    Got := DB.GetMemoData(2, B^, SizeOf(B^));
    If (Got <> HLens[i]) or Not IsMemo(B, i, Got) or (DB.DBError <> 0) Then
      Inc(Bad);
    End;
  Check(Bad = 0, 'all eleven read back');
  DB.GetRecord(1);
  Check(DB.GetMemoField(2) = 0, 'record 1 has no memo: block 0');
  DB.GetRecord(3);
  Check(DB.GetMemoField(2) = 2, 'record 3 starts in block 2 (record 2 took one block)');
  DB.PutMemoText(2, 'x');
  Check(DB.DBError = 1090, 'a table opened read only refuses a memo, error ' + Long2Str(DB.DBError));
  DB.Done;
  {change memos: smaller, larger in the middle, larger at the end, deleted}
  If Not OpenTable(DB, 'tmemo_a', False) Then
    Begin
    Check(False, 'reopen for writing');
    Exit;
    End;
  NB := DB.GetMemoObj^.GetNextBlock;
  DB.GetRecord(7);                                  {2000 bytes: smaller, stays where it is}
  B7 := DB.GetMemoField(2);
  Check(B7 = 9, 'record 7 is in block 9 (records 4, 5 and 6 took two blocks each): ' + Long2Str(B7));
  MakeMemo(B, 7, 600);
  DB.PutMemoData(2, B^, 600);
  Check((DB.DBError = 0) and (DB.GetMemoField(2) = B7), 'a smaller memo stays in its block');
  DB.PutRecord(7);
  DB.GetRecord(3);                                  {100 bytes: larger, goes to the end}
  MakeMemo(B, 3, 1300);
  DB.PutMemoData(2, B^, 1300);
  Check((DB.DBError = 0) and (DB.GetMemoField(2) <> 2) and (DB.GetMemoField(2) = NB), 'a larger memo in the middle moves to the end: block ' + Long2Str(DB.GetMemoField(2)));
  DB.PutRecord(3);
  NB2 := DB.GetMemoObj^.GetNextBlock;
  Check(NB2 = NB + 3, 'and the end moved by 3 blocks to ' + Long2Str(NB2));
  DB.GetRecord(3);                                  {now the last one: it grows in place}
  MakeMemo(B, 3, 2600);
  DB.PutMemoData(2, B^, 2600);
  Check((DB.DBError = 0) and (DB.GetMemoField(2) = NB), 'the last memo grows where it is');
  Check(DB.GetMemoObj^.GetNextBlock = NB + 6, 'next block ' + Long2Str(DB.GetMemoObj^.GetNextBlock));
  DB.PutRecord(3);
  DB.ClearMemo(2);
  Check((DB.DBError = 0) and (DB.GetMemoField(2) = 0) and (DB.GetMemoLength(2) = 0), 'ClearMemo of the last memo');
  Check(DB.GetMemoObj^.GetNextBlock = NB, 'its blocks are free again: next block ' + Long2Str(DB.GetMemoObj^.GetNextBlock));
  DB.PutRecord(3);
  DB.Done;
  If Not OpenTable(DB, 'tmemo_a', True) Then
    Begin
    Check(False, 'reopen again');
    Exit;
    End;
  Bad := 0;
  For i := 1 to 11 Do
    Begin
    DB.GetRecord(i);
    Got := DB.GetMemoData(2, B^, SizeOf(B^));
    Case i Of
      3: If Got <> 0 Then
           Inc(Bad);
      7: If (Got <> 600) or Not IsMemo(B, 7, 600) Then
           Inc(Bad);
    Else
      If (Got <> HLens[i]) or Not IsMemo(B, i, Got) Then
        Inc(Bad);
    End;
    End;
  Check(Bad = 0, 'after the changes every memo is as it should be (' + Long2Str(Bad) + ' wrong)');
  DB.Done;
  Dispose(B);
  End;

{ ---- a table with memo fields and no memo file ---- }

Procedure TestNoMemoFile;
  Var
    DB: DataBase;

  Begin
  WriteLn('a table whose memo file is not there');
  If FileExist(DataDir + '/cdx/foxprodb/calls.dbf') Then
    Begin
    DB.Init(DataDir + '/cdx/foxprodb/calls');
    DB.DBOpenRead;
    Check(DB.DBError = 0, 'the table opens, error ' + Long2Str(DB.DBError));
    Check(DB.HasMemoFields and Not DB.MemoFileOpen, 'it has memo fields and no memo file');
    DB.GetRecord(1);
    Check(DB.GetMemoLength(DB.DB^.NumFields) = 0, 'GetMemoLength gives 0');
    Check(DB.DBError = 1210, 'with error 1210, as the memo file is not open: ' + Long2Str(DB.DBError));
    DB.Done;
    End;
  DB.Init(Dir + '/types');
  DB.DBOpenRead;
  Check((DB.DBError = 0) and Not DB.HasMemoFields and Not DB.MemoFileOpen, 'a table without memo fields has no memo file');
  DB.GetMemoLength(1);
  Check(DB.DBError <> 0, 'a memo call on a non memo field is an error');
  DB.Done;
  End;

{ ---- every format, straight on the memo object ---- }

Procedure TestFormat(Fmt: MemoFormatType; FldLen: Word; BS: Word);
  Const
    Lens: Array[1..10] of LongInt = (5, 100, 511, 512, 513, 2000, 70000, 63, 64, 65);

  Var
    Memo: AbsMemoPtr;
    Refs: Array[1..10] of MemoRefType;
    Fld: Array[1..10, 0..9] of Byte;
    Ref: MemoRefType;
    B: PBig;
    i, Got: LongInt;
    Bad: Word;
    Nm, Tag: String;
    Next0, Blk: LongInt;

  Begin
  Tag := MemoFormatName(Fmt) + ', field of ' + Long2Str(FldLen);
  WriteLn('memo object: ', Tag);
  Nm := 'tmemo_f' + Long2Str(Ord(Fmt)) + Long2Str(FldLen);
  New(B);
  Check(CreateMemoFile(Memo, Nm, Fmt), Tag + ': create');
  If Memo = Nil Then
    Exit;
  If BS <> 0 Then
    ;
  Check(Memo^.IsOpen and Not Memo^.IsReadOnly and (Memo^.GetFormat = Fmt), Tag + ': open for writing');
  Check(Memo^.MemoFileExists, Tag + ': the file is there');
  Next0 := Memo^.GetNextBlock;
  Check((Next0 * Memo^.GetBlockSize = 512) or (Next0 = 1), Tag + ': first block ' + Long2Str(Next0) + ' of ' + Long2Str(Memo^.GetBlockSize) + ' bytes');
  Bad := 0;
  For i := 1 to 10 Do
    Begin
    FillChar(Fld[i], 10, 32);
    Memo^.RefFromField(Fld[i], FldLen, Refs[i]);
    MakeMemo(B, i, Lens[i]);
    Memo^.WriteMemo(Refs[i], B^, Lens[i]);
    If (Memo^.MemoError <> 0) or (Refs[i].Block < Next0) Then
      Inc(Bad);
    Memo^.RefToField(Refs[i], Fld[i], FldLen);
    End;
  Check(Bad = 0, Tag + ': ten memos written');
  Memo^.CloseMemo;
  Check(Not Memo^.IsOpen, Tag + ': close');
  Memo^.OpenMemoRead;
  Check((Memo^.MemoError = 0) and Memo^.IsReadOnly, Tag + ': open read only');
  Bad := 0;
  For i := 1 to 10 Do
    Begin
    Memo^.RefFromField(Fld[i], FldLen, Ref);
    Got := Memo^.ReadMemo(Ref, B^, SizeOf(B^));
    If (Memo^.MemoError <> 0) or (Got <> Lens[i]) or Not IsMemo(B, i, Got) or (Memo^.MemoLength(Ref) <> Lens[i]) Then
      Inc(Bad);
    End;
  Check(Bad = 0, Tag + ': ten memos read back from what the field says (' + Long2Str(Bad) + ' wrong)');
  Memo^.WriteMemo(Ref, B^, 5);
  Check(Memo^.MemoError = 1090, Tag + ': a read only memo file refuses a write: ' + Long2Str(Memo^.MemoError));
  Memo^.CloseMemo;
  {rewrite in place, move, grow at the end, delete}
  Memo^.OpenMemo;
  Check(Memo^.MemoError = 0, Tag + ': open for writing');
  Next0 := Memo^.GetNextBlock;
  Memo^.RefFromField(Fld[6], FldLen, Ref);                 {2000 bytes}
  Blk := Ref.Block;
  MakeMemo(B, 6, 1000);
  Memo^.WriteMemo(Ref, B^, 1000);
  Check((Ref.Block = Blk) and (Memo^.GetNextBlock = Next0), Tag + ': a smaller memo stays in its block');
  Memo^.RefToField(Ref, Fld[6], FldLen);
  Memo^.RefFromField(Fld[1], FldLen, Ref);                 {5 bytes, in the middle}
  Blk := Ref.Block;
  MakeMemo(B, 1, 5000);
  Memo^.WriteMemo(Ref, B^, 5000);
  Check((Ref.Block <> Blk) and (Ref.Block = Next0) and (Memo^.GetNextBlock > Next0), Tag + ': a larger one in the middle goes to the end (block ' + Long2Str(Ref.Block) + ')');
  Memo^.RefToField(Ref, Fld[1], FldLen);
  Next0 := Memo^.GetNextBlock;
  MakeMemo(B, 1, 9000);
  Blk := Ref.Block;
  Memo^.WriteMemo(Ref, B^, 9000);
  Check((Ref.Block = Blk) and (Memo^.GetNextBlock > Next0), Tag + ': the last memo grows in place');
  Memo^.RefToField(Ref, Fld[1], FldLen);
  Memo^.DeleteMemo(Ref);
  Check((Ref.Block = 0) and (Memo^.GetNextBlock = Blk), Tag + ': deleting the last memo gives its blocks back');
  Memo^.RefToField(Ref, Fld[1], FldLen);
  Memo^.CloseMemo;
  Memo^.OpenMemoRead;
  Check((Memo^.MemoError = 0) and (Memo^.GetNextBlock = Blk), Tag + ': the header keeps the next block: ' + Long2Str(Memo^.GetNextBlock));
  Bad := 0;
  For i := 2 to 10 Do
    Begin
    Memo^.RefFromField(Fld[i], FldLen, Ref);
    Got := Memo^.ReadMemo(Ref, B^, SizeOf(B^));
    If i = 6 Then
      Begin
      If (Got <> 1000) or Not IsMemo(B, 6, 1000) Then
        Inc(Bad);
      End
    Else
      If (Got <> Lens[i]) or Not IsMemo(B, i, Got) Then
        Inc(Bad);
    End;
  Check(Bad = 0, Tag + ': the other memos are untouched (' + Long2Str(Bad) + ' wrong)');
  Memo^.RefFromField(Fld[1], FldLen, Ref);
  Check((Ref.Block = 0) and (Memo^.ReadMemo(Ref, B^, 10) = 0) and (Memo^.MemoError = 0), Tag + ': a blank field is no memo');
  Check(CloseMemoFile(Memo), Tag + ': CloseMemoFile');
  Dispose(B);
  End;

Procedure TestFactory;
  Var
    Memo: AbsMemoPtr;

  Begin
  WriteLn('MKMemoOpn');
  Check(MemoFormatForVersion($83) = mfDbt3, '$83 is dBase III');
  Check((MemoFormatForVersion($8B) = mfDbt4) and (MemoFormatForVersion($8C) = mfDbt4), '$8B and $8C are dBase IV');
  Check((MemoFormatForVersion($F5) = mfFpt) and (MemoFormatForVersion($30) = mfFpt) and (MemoFormatForVersion($32) = mfFpt), '$F5 and $30..$32 are FPT');
  Check(MemoFormatForVersion($E5) = mfSmt, '$E5 is Six');
  Check(MemoFormatForVersion($03) = mfNone, '$03 has no memo format');
  Check(NewMemoObj(mfNone, 'x') = Nil, 'NewMemoObj(mfNone) is Nil');
  Check(MemoFormatOfName(Dir + '/test', $83) = mfDbt3, 'test.dbt is told from its header: dBase III');
  Check(MemoFormatOfName(DataDir + '/Data/qaid', $8C) = mfDbt4, 'qaid.DBT: dBase IV');
  Check(MemoFormatOfName(DataDir + '/Data/qaid', $83) = mfDbt4, 'a version that says III over a IV file: the header wins');
  Check(MemoFormatOfName(Dir + '/afox5', $30) = mfFpt, 'afox5.FPT');
  Check(MemoFormatOfName(Dir + '/afox5', $03) = mfFpt, 'and by the files that are there when the version says nothing');
  Check(MemoFormatOfName(Dir + '/nosuchfile', $83) = mfNone, 'no file: none');
  Check(Not OpenMemoFile(Memo, Dir + '/nosuchfile', $83, True) and (Memo = Nil), 'OpenMemoFile of nothing gives False');
  Check(OpenMemoFile(Memo, Dir + '/test', $83, True) and (Memo^.GetFormat = mfDbt3), 'OpenMemoFile');
  Check(CloseMemoFile(Memo) and (Memo = Nil), 'CloseMemoFile');
  {the base object does nothing, and says so}
  Memo := New(AbsMemoPtr, Init('nothing'));
  Memo^.OpenMemo;
  Check(Memo^.MemoError = memoErrNotSupported, 'base OpenMemo: ' + Long2Str(Memo^.MemoError));
  Check((Memo^.GetFormat = mfNone) and Not Memo^.IsOpen and (Memo^.GetNextBlock = 0), 'base answers');
  Dispose(Memo, Done);
  End;

{ ---- Harbour's tables, memos rewritten through DataBase, for Harbour to read ---- }

Procedure RewriteHarbour(Name: String; Ext: String);
  Var
    DB: DataBase;
    i: Word;
    B: PBig;
    Bad: Word;
    Got: LongInt;
    Nm: String;

  Begin
  WriteLn('rewriting the memos of the Harbour table ', Name);
  Nm := 'testmemo_h_' + Name;
  If Not CopyFile(Dir + '/harbour/memo_' + Name + '.dbf', Nm + '.dbf') or
     Not CopyFile(Dir + '/harbour/memo_' + Name + '.' + Ext, Nm + '.' + Ext) Then
    Begin
    Check(False, 'copy the files');
    Exit;
    End;
  New(B);
  If Not OpenTable(DB, Nm, False) Then
    Begin
    Check(False, 'open ' + Nm + ' for writing, error ' + Long2Str(DB.DBError));
    Exit;
    End;
  Check(DB.MemoFileOpen, 'the memo file opens for writing');
  {every memo is written again with new content: the ones that are there, changed, record 1 gets one}
  For i := 1 to 11 Do
    Begin
    DB.GetRecord(i);
    MakeMemo(B, i + 20, 3 * HLens[i] Div 2 + 1);                  {about half as long again}
    DB.PutMemoData(2, B^, 3 * HLens[i] Div 2 + 1);
    If DB.DBError <> 0 Then
      Check(False, 'record ' + Long2Str(i) + ' PutMemoData, error ' + Long2Str(DB.DBError));
    DB.PutRecord(i);
    End;
  DB.Done;
  If Not OpenTable(DB, Nm, True) Then
    Begin
    Check(False, 'reopen');
    Exit;
    End;
  Bad := 0;
  For i := 1 to 11 Do
    Begin
    DB.GetRecord(i);
    Got := DB.GetMemoData(2, B^, SizeOf(B^));
    If (Got <> 3 * HLens[i] Div 2 + 1) or Not IsMemo(B, i + 20, Got) Then
      Inc(Bad);
    End;
  Check(Bad = 0, 'all eleven memos read back after being rewritten (' + Long2Str(Bad) + ' wrong)');
  DB.Done;
  Dispose(B);
  If Not KeepFiles Then
    Begin
    KillFile(Nm + '.dbf');
    KillFile(Nm + '.' + Ext);
    End;
  End;

Begin
  Passed := 0;
  Failed := 0;
  Dir := ParamStr(1);
  DataDir := ParamStr(2);
  KeepFiles := (ParamCount >= 3) and (ParamStr(3) = 'keep');
  If (Dir = '') or (DataDir = '') Then
    Begin
    WriteLn('usage: testmemo <memo samples folder> <private-samples folder> [keep]');
    Halt(2);
    End;
  TestFactory;
  TestRealDbt3;
  TestRealFpt;
  TestRealDbt4;
  ReadHarbour('memo_ntx', mfDbt3, 512);
  ReadHarbour('memo_cdx', mfFpt, 64);
  ReadHarbour('memo_nsx', mfSmt, 64);
  TestWriteTable;
  TestNoMemoFile;
  TestFormat(mfDbt3, 10, 0);
  TestFormat(mfDbt4, 10, 0);
  TestFormat(mfFpt, 10, 0);
  TestFormat(mfFpt, 4, 0);
  TestFormat(mfSmt, 10, 0);
  RewriteHarbour('ntx', 'dbt');
  RewriteHarbour('cdx', 'fpt');
  RewriteHarbour('nsx', 'smt');
  WriteLn;
  WriteLn(Passed, ' passed, ', Failed, ' failed');
  If Failed > 0 Then
    Halt(1);
End.
