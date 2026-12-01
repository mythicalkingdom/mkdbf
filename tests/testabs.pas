{ SPDX-License-Identifier: GPL-3.0-or-later }
Program TestAbs;
{$I MKB.Def}

{ TestAbs - one set of checks, run through AbsIdxPtr on every index format.

  For NDX, MDX, CDX, NTX and NSX the same code: make the index from a table (AddTag, Build),
  open it, read it forwards and backwards, look keys up, take keys out and put them back,
  build it again with Reindex, and open it again through MKIdxOpn.  Numbers are done for the
  formats that have number keys.  Nothing here knows which format it is talking to, except
  where a format has fewer tags or cannot hold a kind of key.

  Usage: testabs   (makes its own table and index files in the current folder)
  Exit code: 0 = all passed, 1 = something failed. }

Uses MKIdxAbs, MKIdxOpn, MKDBF, MKString, MKFile;

Const
  N = 1000;

Var
  Passed, Failed: LongInt;
  Fmt: IdxFormatType;

Procedure Check(Ok: Boolean; Msg: String);
  Begin
  If Ok Then
    Inc(Passed)
  Else
    Begin
    Inc(Failed);
    WriteLn('  FAIL: ', IdxFormatName(Fmt), ': ', Msg);
    End;
  End;

Function Trim(S: String): String;
  Begin
  Trim := StripBoth(S, ' ');
  End;

Procedure MakeTable;
  Var
    DB: DataBase;
    i, Seed: LongInt;
    K: String;
    j: Word;

  Begin
  Seed := 4711;
  DB.Init('testabs_tbl');
  DB.AddCharField('NAME', 12);
  DB.AddCharField('BIG', 30);
  DB.AddField('NUM', 'N', 9, 2);
  DB.DBCreate;
  For i := 1 to N Do
    Begin
    DB.ClearRecord;
    K := '';
    For j := 1 to 1 + (i Mod 6) Do
      Begin
      Seed := (Seed * 1103515245 + 12345) And $7fffffff;
      K := K + Chr(65 + (Seed Shr 8) Mod 6);
      End;
    DB.PutField(1, K);
    Seed := (Seed * 1103515245 + 12345) And $7fffffff;
    DB.PutField(2, 'COMMON-PREFIX-' + Long2Str((Seed Shr 8) Mod 500) + Chr(97 + i Mod 20));
    Seed := (Seed * 1103515245 + 12345) And $7fffffff;
    DB.PutField(3, Long2Str(((Seed Shr 8) Mod 20000) - 10000) + '.25');
    DB.AppendRecord;
    End;
  DB.Done;
  End;

Type
  RecArr = Array[1..N] of LongInt;
  KeyArr = Array[1..N] of String[32];

{walk the selected tag: records and keys in order; returns how many}
Function Walk(Idx: AbsIdxPtr; Var Rec: RecArr; Var Key: KeyArr): LongInt;
  Var
    Cnt: LongInt;

  Begin
  Cnt := 0;
  Idx^.SeekFirst;
  While (Idx^.IdxError = 0) and (Cnt < N) Do
    Begin
    Inc(Cnt);
    Rec[Cnt] := Idx^.GetCurrRecord;
    Key[Cnt] := Copy(Idx^.GetCurrKeyStr, 1, 32);
    Idx^.SeekNext;
    End;
  If Idx^.IdxError <> 9999 Then
    Cnt := -Cnt - 1;                          {did not end where it should}
  Walk := Cnt;
  End;

Function Backward(Idx: AbsIdxPtr): LongInt;
  Var
    Cnt: LongInt;

  Begin
  Cnt := 0;
  Idx^.SeekLast;
  While (Idx^.IdxError = 0) and (Cnt <= N) Do
    Begin
    Inc(Cnt);
    Idx^.SeekPrior;
    End;
  If Idx^.IdxError <> 9999 Then
    Cnt := -1;
  Backward := Cnt;
  End;

Function IsSorted(Var Key: KeyArr; Cnt: LongInt): Boolean;
  Var
    i: LongInt;

  Begin
  IsSorted := True;
  For i := 2 to Cnt Do
    If Key[i] < Key[i - 1] Then
      IsSorted := False;
  End;

Function AllOnce(Var Rec: RecArr; Cnt: LongInt): Boolean;
  Var
    Seen: Array[1..N] of Boolean;
    i: LongInt;

  Begin
  FillChar(Seen, SizeOf(Seen), False);
  AllOnce := (Cnt = N);
  For i := 1 to Cnt Do
    If (Rec[i] < 1) or (Rec[i] > N) or Seen[Rec[i]] Then
      AllOnce := False
    Else
      Seen[Rec[i]] := True;
  End;

Function SizeOfFile(Nm: String): LongInt;
  Var
    F: File;

  Begin
  SizeOfFile := -1;
  Assign(F, Nm);
  FileMode := fmReadOnly;
  Reset(F, 1);
  If IoResult = 0 Then
    Begin
    SizeOfFile := FileSize(F);
    Close(F);
    If IoResult <> 0 Then;
    End;
  End;

{remove the index files of every format with this name}
Procedure CleanIdx(Nm: String);
  Var
    f: IdxFormatType;
    X: File;
    Ext: String;

  Begin
  For f := ifNdx to ifNsx Do
    Begin
    Ext := IdxFormatName(f);
    Assign(X, Nm + '.' + Ext);
    Erase(X);
    If IoResult <> 0 Then;
    Assign(X, Nm + '.' + Lower(Ext));
    Erase(X);
    If IoResult <> 0 Then;
    End;
  End;

{one format, character keys}
Procedure TestChars(F: IdxFormatType);
  Var
    DB: DataBase;
    Idx, Idx2: AbsIdxPtr;
    Rec, Rec0, Rec2: RecArr;
    Key, Key0, Key2: KeyArr;
    Cnt, i, Bad, Rn, Before, After, Tags, t: LongInt;
    Ex, Multi: Boolean;
    Seed: LongInt;
    Gone: Array[1..N] of Boolean;

  Begin
  Fmt := F;
  WriteLn('character keys through AbsIdxPtr: ', IdxFormatName(F));
  CleanIdx('testabs_x');
  Multi := F in [ifMdx, ifCdx, ifNsx];
  DB.Init('testabs_tbl');
  DB.DBOpen;
  Idx := NewIdxObj(F, 'testabs_x');
  Check(Idx <> Nil, 'object made');
  If Idx = Nil Then
    Exit;
  Check(Idx^.GetFormat = F, 'GetFormat');
  Idx^.AddTag('NAME', 'name', '', 0, False);
  Check(Idx^.IdxError = 0, 'AddTag, error ' + Long2Str(Idx^.IdxError));
  If Multi Then
    Begin
    Idx^.AddTag('BIG', 'big', '', 0, False);
    Check(Idx^.IdxError = 0, 'second AddTag, error ' + Long2Str(Idx^.IdxError));
    End
  Else
    Begin
    Idx^.AddTag('BIG', 'big', '', 0, False);
    Check(Idx^.IdxError <> 0, 'a second tag is refused by a one-index format');
    End;
  Idx^.AddTag('F', 'name', 'name > ''A''', 0, False);
  Check((Idx^.IdxError = 1190) or ((F = ifCdx) and (Idx^.IdxError = 0)), 'a FOR condition: error ' + Long2Str(Idx^.IdxError));
  If F = ifCdx Then
    Begin                                   {CDX takes it: take that tag out again}
    Idx^.ClearTags;
    Idx^.AddTag('NAME', 'name', '', 0, False);
    Idx^.AddTag('BIG', 'big', '', 0, False);
    End;
  Idx^.Build(DB);
  Check(Idx^.IdxError = 0, 'Build, error ' + Long2Str(Idx^.IdxError));
  Check(Not Idx^.IsOpen, 'Build leaves the file closed');
  Check(Idx^.IdxFileExists, 'the file is there');
  Idx^.OpenIdxRead;
  Check((Idx^.IdxError = 0) and Idx^.IsOpen and Idx^.IsReadOnly, 'OpenIdxRead, error ' + Long2Str(Idx^.IdxError));
  If Idx^.IdxError <> 0 Then
    Exit;
  If Multi Then
    Tags := 2
  Else
    Tags := 1;
  Check(Idx^.GetNumTags = Tags, 'GetNumTags ' + Long2Str(Idx^.GetNumTags));
  If Multi Then
    Check((Idx^.FindTag('name') > 0) and (Idx^.FindTag('BIG') > 0) and (Idx^.FindTag('nosuch') = 0) and
          (Idx^.FindTag('name') <> Idx^.FindTag('BIG')) and (Idx^.GetTagName(Idx^.FindTag('BIG')) = 'BIG'),
          'FindTag / GetTagName (the file may number its tags in any order)')
  Else
    Check(Idx^.FindTag('anything') = 1, 'one index: FindTag gives 1');
  Idx^.SelectTag(Idx^.FindTag('NAME'));
  Check(Idx^.IdxError = 0, 'SelectTag, error ' + Long2Str(Idx^.IdxError));
  Check(Idx^.GetCurrTag = Idx^.FindTag('NAME'), 'GetCurrTag');
  Check(Idx^.GetKeyLength = 12, 'GetKeyLength ' + Long2Str(Idx^.GetKeyLength));
  Check(Upper(Idx^.GetKeyExpr) = 'NAME', 'GetKeyExpr ' + Idx^.GetKeyExpr);
  Check(Not Idx^.IsUnique and Not Idx^.IsDescending, 'flags');
  Cnt := Walk(Idx, Rec0, Key0);
  Check(Cnt = N, 'walk: ' + Long2Str(Cnt) + ' keys');
  Check(IsSorted(Key0, N) and AllOnce(Rec0, N), 'in order, every record once');
  DB.GetRecord(Rec0[1]);
  Check(Copy(DB.GetField(1), 1, 12) = Copy(Key0[1], 1, 12), 'first key is the first record''s field');
  Check(Backward(Idx) = N, 'backward');
  Check(Idx^.GetTreeHeight >= 2, 'tree height ' + Long2Str(Idx^.GetTreeHeight));
  Bad := 0;
  i := 1;
  While i <= N Do
    Begin
    Idx^.FindKey(Key0[i], Rn, Ex);
    If (Idx^.IdxError <> 0) or Not Ex Then
      Inc(Bad);
    Inc(i, 7);
    End;
  Check(Bad = 0, 'FindKey failed ' + Long2Str(Bad) + ' times');
  Idx^.FindKey('ZZZZZZZZZZZZ', Rn, Ex);
  Check((Idx^.IdxError = 9999) and (Rn = 0) and Not Ex, 'a key beyond the last: error ' + Long2Str(Idx^.IdxError) + ', record ' + Long2Str(Rn));
  {a call the base object does not have}
  If Multi Then
    Begin
    Idx^.SelectTag(Tags + 1);
    Check(Idx^.IdxError <> 0, 'SelectTag beyond the last tag is an error');
    End;
  Idx^.CloseIdx;
  Check(Not Idx^.IsOpen, 'CloseIdx');
  {through the factory, by file name only}
  Check(OpenIdxFile(Idx2, 'testabs_x', True), 'OpenIdxFile finds it');
  If Idx2 <> Nil Then
    Begin
    Check(Idx2^.GetFormat = F, 'the factory chose ' + IdxFormatName(Idx2^.GetFormat));
    Idx2^.SelectTag(Idx2^.FindTag('NAME'));
    Check(Walk(Idx2, Rec2, Key2) = N, 'walk through the factory object');
    Check(CloseIdxFile(Idx2) and (Idx2 = Nil), 'CloseIdxFile');
    End;
  {take 200 records out of the index and put them back}
  Idx^.OpenIdx;
  Check((Idx^.IdxError = 0) and Not Idx^.IsReadOnly, 'OpenIdx, error ' + Long2Str(Idx^.IdxError));
  Idx^.SelectTag(Idx^.FindTag('NAME'));
  FillChar(Gone, SizeOf(Gone), False);
  Seed := 17;
  Bad := 0;
  For i := 1 to 200 Do
    Begin
    Seed := (Seed * 1103515245 + 12345) And $7fffffff;
    Rn := 1 + (Seed Shr 8) Mod N;
    If Not Gone[Rn] Then
      Begin
      DB.GetRecord(Rn);
      Idx^.DeleteKey(DB.GetField(1), Rn);
      If Idx^.IdxError <> 0 Then
        Inc(Bad)
      Else
        Gone[Rn] := True;
      End;
    End;
  Check(Bad = 0, 'DeleteKey failed ' + Long2Str(Bad) + ' times');
  Cnt := Walk(Idx, Rec, Key);
  Check(IsSorted(Key, Cnt) and (Cnt < N) and (Cnt > N - 201), 'after the deletes: ' + Long2Str(Cnt) + ' keys, in order');
  Bad := 0;
  For i := 1 to N Do
    If Gone[i] Then
      Begin
      DB.GetRecord(i);
      Idx^.InsertKey(DB.GetField(1), i);
      If Idx^.IdxError <> 0 Then
        Inc(Bad);
      End;
  Check(Bad = 0, 'InsertKey failed ' + Long2Str(Bad) + ' times');
  Cnt := Walk(Idx, Rec, Key);
  Check((Cnt = N) and IsSorted(Key, N) and AllOnce(Rec, N), 'all back, in order, every record once');
  Idx^.InsertKey(Key0[1], Rec0[1]);
  Check(Idx^.IdxError = 1112, 'a second insert of a key gives ' + Long2Str(Idx^.IdxError));
  Idx^.CloseIdx;
  {Reindex: the same index again, in the order a build gives, and not bigger}
  Before := SizeOfFile(Idx^.GetFileName);
  Idx^.OpenIdx;
  Idx^.Reindex(DB);
  Check(Idx^.IdxError = 0, 'Reindex, error ' + Long2Str(Idx^.IdxError));
  Check(Idx^.IsOpen and Not Idx^.IsReadOnly, 'Reindex leaves it open as it was');
  After := SizeOfFile(Idx^.GetFileName);
  Check(After <= Before, 'Reindex: file ' + Long2Str(Before) + ' -> ' + Long2Str(After) + ' bytes');
  Idx^.SelectTag(Idx^.FindTag('NAME'));
  Cnt := Walk(Idx, Rec2, Key2);
  Bad := 0;
  For i := 1 to N Do
    If (Rec2[i] <> Rec0[i]) or (Key2[i] <> Key0[i]) Then
      Inc(Bad);
  Check((Cnt = N) and (Bad = 0), 'after Reindex the walk is the one a build gives, ' + Long2Str(Bad) + ' differences');
  If Multi Then
    Begin
    Check(Idx^.GetNumTags = 2, 'Reindex keeps both tags');
    For t := 1 to 2 Do
      Begin
      Idx^.SelectTag(t);
      Check((Walk(Idx, Rec2, Key2) = N) and IsSorted(Key2, N), 'tag ' + Long2Str(t) + ' after Reindex');
      End;
    End;
  Idx^.CloseIdx;
  Dispose(Idx, Done);
  DB.Done;
  End;

{one format, number keys: 9.2 numbers, some negative}
Procedure TestNumbers(F: IdxFormatType);
  Var
    DB: DataBase;
    Idx: AbsIdxPtr;
    Rec: RecArr;
    Key: KeyArr;
    Cnt, i, Bad, Rn, Code: LongInt;
    V, Prev, W: Double;
    Ex: Boolean;

  Begin
  Fmt := F;
  WriteLn('number keys through AbsIdxPtr: ', IdxFormatName(F));
  CleanIdx('testabs_n');
  DB.Init('testabs_tbl');
  DB.DBOpen;
  Idx := NewIdxObj(F, 'testabs_n');
  Idx^.AddTag('NUM', 'num', '', 0, False);
  Idx^.Build(DB);
  Check(Idx^.IdxError = 0, 'Build, error ' + Long2Str(Idx^.IdxError));
  Idx^.OpenIdx;
  Idx^.SelectTag(1);
  Idx^.SetKeyKind('N');
  Check(Idx^.IdxError = 0, 'open and select, error ' + Long2Str(Idx^.IdxError));
  Cnt := 0;
  Bad := 0;
  Prev := -1E30;
  Idx^.SeekFirst;
  While (Idx^.IdxError = 0) and (Cnt < N) Do
    Begin
    Inc(Cnt);
    V := Idx^.GetCurrKeyNum;
    DB.GetRecord(Idx^.GetCurrRecord);
    Val(Trim(DB.GetField(3)), W, Code);
    If Abs(V - W) > 0.001 Then
      Inc(Bad);
    If V < Prev Then
      Inc(Bad);
    Prev := V;
    Idx^.SeekNext;
    End;
  Check((Cnt = N) and (Bad = 0), Long2Str(Cnt) + ' number keys, ' + Long2Str(Bad) + ' wrong or out of order');
  {look a number up, take its key out, put it back}
  DB.GetRecord(500);
  Val(Trim(DB.GetField(3)), W, Code);
  Idx^.FindNumKey(W, Rn, Ex);
  Check((Idx^.IdxError = 0) and Ex and (Abs(Idx^.GetCurrKeyNum - W) < 0.001), 'FindNumKey');
  Idx^.DeleteNumKey(W, 500);
  Check(Idx^.IdxError = 0, 'DeleteNumKey, error ' + Long2Str(Idx^.IdxError));
  Idx^.FindNumKey(W, Rn, Ex);
  Check(Not Ex or (Rn <> 500), 'the key of record 500 is gone');
  Idx^.InsertNumKey(W, 500);
  Check(Idx^.IdxError = 0, 'InsertNumKey, error ' + Long2Str(Idx^.IdxError));
  Idx^.FindNumKey(W, Rn, Ex);
  Check(Ex and (Abs(Idx^.GetCurrKeyNum - W) < 0.001), 'and back');
  Idx^.CloseIdx;
  Dispose(Idx, Done);
  DB.Done;
  End;

Procedure TestBase;
  Var
    B: AbsIdxObj;
    R: LongInt;
    Ex: Boolean;

  Begin
  Fmt := ifNone;
  WriteLn('the base object does nothing, and says so');
  B.Init('nothing');
  Check(B.GetFormat = ifNone, 'GetFormat is ifNone');
  B.SeekFirst;
  Check(B.IdxError = idxErrNotSupported, 'SeekFirst: ' + Long2Str(B.IdxError));
  B.FindKey('A', R, Ex);
  Check(B.IdxError = idxErrNotSupported, 'FindKey: ' + Long2Str(B.IdxError));
  B.InsertKey('A', 1);
  Check(B.IdxError = idxErrNotSupported, 'InsertKey: ' + Long2Str(B.IdxError));
  Check((B.GetNumTags = 0) and (B.GetCurrRecord = 0) and (B.GetCurrKeyStr = '') and Not B.IsOpen, 'empty answers');
  B.Done;
  Check(NewIdxObj(ifNone, 'x') = Nil, 'NewIdxObj(ifNone) is Nil');
  Check(IdxFormatOfName('testabs_nosuch') = ifNone, 'no file: ifNone');
  Check(IdxFormatOfName('x.cdx') = ifCdx, 'the extension names the format');
  Check(IdxBaseName('dir/name.MDX') = 'dir/name', 'IdxBaseName');
  End;

Begin
  Passed := 0;
  Failed := 0;
  Fmt := ifNone;
  MakeTable;
  TestBase;
  TestChars(ifNdx);
  TestChars(ifMdx);
  TestChars(ifCdx);
  TestChars(ifNtx);
  TestChars(ifNsx);
  TestNumbers(ifNdx);
  TestNumbers(ifCdx);
  TestNumbers(ifNtx);
  TestNumbers(ifNsx);
  WriteLn(Passed, ' passed, ', Failed, ' failed');
  If Failed > 0 Then
    Halt(1);
End.
