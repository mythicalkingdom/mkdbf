{ SPDX-License-Identifier: GPL-3.0-or-later }
Program TestNSX;
{$I MKB.Def}

{ TestNSX - check the MKNSX reader.

  Usage: testnsx <folder with num_nsx.nsx and num_nsx.dbf>

  num_nsx.nsx was made by Harbour 3.0.0 (tests/harbour/make_samples.prg): 400 records,
  tags N1 (numeric 8.2), I1 (numeric 5.0), D1 (date), C1 (character 10) and NC
  (Str(N1,8,2)+C1, 18 characters).
  Exit code: 0 = all passed, 1 = something failed. }

Uses MKNSX, MKDBF, MKString, MKFile;

Var
  Passed, Failed: LongInt;
  Big: Boolean;                       {checking bigsx instead of num_nsx}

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

Function Trim(S: String): String;
  Begin
  Trim := StripBoth(S, ' ');
  End;

Function Julian(Yr, Mo, Dy: LongInt): LongInt;
  Var
    A, YY, MM: LongInt;

  Begin
  A := (14 - Mo) Div 12;
  YY := Yr + 4800 - A;
  MM := Mo + 12 * A - 3;
  Julian := Dy + (153 * MM + 2) Div 5 + 365 * YY + YY Div 4 - YY Div 100 + YY Div 400 - 32045;
  End;

{the key the record should have in this tag}
Function ExpectedKey(Var DB: DataBase; Tag: String; KL: Word): String;
  Var
    V: Double;
    Code: Integer;
    Y, M, D: LongInt;
    S: String;

  Begin
  If Big Then
    Begin
    If Tag = 'A1' Then
      S := DB.GetField(1)
    Else
      If Tag = 'B1' Then
        S := DB.GetField(2)
      Else
        If Tag = 'BA' Then
          S := DB.GetField(2) + DB.GetField(1)
        Else
          Begin
          Val(Trim(DB.GetField(3)), V, Code);
          S := NsxNumKey(V);
          End;
    End
  Else
  If Tag = 'C1' Then
    S := DB.GetField(4)
  Else
    If Tag = 'NC' Then
      Begin
      Val(Trim(DB.GetField(1)), V, Code);
      Str(V:8:2, S);
      S := S + DB.GetField(4);
      End
    Else
      If Tag = 'D1' Then
        Begin
        Val(Copy(DB.GetField(3), 1, 4), Y, Code);
        Val(Copy(DB.GetField(3), 5, 2), M, Code);
        Val(Copy(DB.GetField(3), 7, 2), D, Code);
        S := NsxNumKey(Julian(Y, M, D));
        End
      Else
        Begin
        If Tag = 'N1' Then
          Val(Trim(DB.GetField(1)), V, Code)
        Else
          Val(Trim(DB.GetField(2)), V, Code);
        S := NsxNumKey(V);
        End;
  While Length(S) < KL Do
    S := S + ' ';
  ExpectedKey := Copy(S, 1, KL);
  End;

Var
  Order: Array[1..6000] of LongInt;
  Keys: Array[1..6000] of String[60];

Procedure TestTag(Var X: Nsx; Var DB: DataBase; Tag: String; Total: LongInt; Height: Word);
  Var
    Cnt, Bad, Rn, i: LongInt;
    K, PK, Ex: String;
    Sorted, Exact: Boolean;
    Seen: Array[1..6000] of Byte;

  Begin
  X.SelectTag(X.FindTag(Tag));
  Check(X.NsxError = 0, Tag + ': select, error ' + Long2Str(X.NsxError));
  If X.NsxError <> 0 Then
    Exit;
  Check(X.TreeHeight = Height, Tag + ': height ' + Long2Str(X.TreeHeight));
  FillChar(Seen, SizeOf(Seen), 0);
  Cnt := 0;
  Bad := 0;
  Sorted := True;
  PK := '';
  X.SeekFirst;
  While (X.NsxError = 0) and (Cnt < Total) Do
    Begin
    Rn := X.CurrRecord;
    K := X.CurrKeyStr;
    Inc(Cnt);
    If (Rn >= 1) and (Rn <= Total) Then
      Begin
      Inc(Seen[Rn]);
      Order[Cnt] := Rn;
      Keys[Cnt] := Copy(K, 1, 60);
      DB.GetRecord(Rn);
      If K <> ExpectedKey(DB, Tag, X.KeyLength) Then
        Inc(Bad);
      End
    Else
      Inc(Bad);
    If (Cnt > 1) and (K < PK) Then
      Sorted := False;
    If (Cnt > 1) and (K = PK) and (Rn < Order[Cnt - 1]) Then
      Sorted := False;
    PK := K;
    X.SeekNext;
    End;
  Check(X.NsxError = 9999, Tag + ': walk ended with ' + Long2Str(X.NsxError));
  Check(Cnt = Total, Tag + ': ' + Long2Str(Cnt) + ' keys');
  Check(Sorted, Tag + ': keys out of order');
  Check(Bad = 0, Tag + ': ' + Long2Str(Bad) + ' keys differ from the key worked out from the record');
  Bad := 0;
  For i := 1 to Total Do
    If Seen[i] <> 1 Then
      Inc(Bad);
  Check(Bad = 0, Tag + ': ' + Long2Str(Bad) + ' records missing or repeated');
  {still on the last key after running off the end}
  Check(X.CurrRecord = Order[Total], Tag + ': stays on the last key');
  {backward}
  Cnt := 0;
  Bad := 0;
  X.SeekLast;
  While (X.NsxError = 0) and (Cnt < Total) Do
    Begin
    Inc(Cnt);
    If X.CurrRecord <> Order[Total + 1 - Cnt] Then
      Inc(Bad);
    X.SeekPrior;
    End;
  Check(X.NsxError = 9999, Tag + ': backward walk ended with ' + Long2Str(X.NsxError));
  Check((Cnt = Total) and (Bad = 0), Tag + ': backward walk, ' + Long2Str(Cnt) + ' keys, ' + Long2Str(Bad) + ' wrong');
  {every key found, at its first occurrence}
  Bad := 0;
  For i := 1 to Total Do
    Begin
    DB.GetRecord(Order[i]);
    Ex := ExpectedKey(DB, Tag, X.KeyLength);
    X.FindKey(Ex, Rn, Exact);
    If (X.NsxError <> 0) or Not Exact Then
      Inc(Bad)
    Else
      If (i > 1) and (Keys[i] = Keys[i - 1]) Then
        Begin
        If Rn = Order[i] Then
          Inc(Bad);
        End
      Else
        If Rn <> Order[i] Then
          Inc(Bad);
    End;
  Check(Bad = 0, Tag + ': FindKey failed for ' + Long2Str(Bad) + ' keys');
  X.FindKey('', Rn, Exact);
  Check((X.NsxError = 0) and (Rn = Order[1]), Tag + ': empty key finds the first');
  If (X.KeyType = 'C') and Not Big Then
    Begin
    X.FindKey('zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz', Rn, Exact);
    Check(X.NsxError = 9999, Tag + ': past the end gives 9999, got ' + Long2Str(X.NsxError));
    End;
  End;

Var
  Dir: String;
  X: Nsx;
  DB: DataBase;
  R1: LongInt;
  Ex1: Boolean;

Begin
  Passed := 0;
  Failed := 0;
  Big := False;
  Dir := ParamStr(1);
  If Dir = '' Then
    Begin
    WriteLn('usage: testnsx <folder with num_nsx.nsx>');
    Halt(2);
    End;
  WriteLn('reader: num_nsx.nsx made by Harbour');
  DB.Init(Dir + '/num_nsx');
  DB.DBOpenRead;
  Check(DB.DBError = 0, 'open dbf, error ' + Long2Str(DB.DBError));
  X.Init(Dir + '/num_nsx');
  X.Open;
  Check(X.NsxError = 0, 'open, error ' + Long2Str(X.NsxError));
  If X.NsxError = 0 Then
    Begin
    Check(X.NumTags = 5, 'tags: ' + Long2Str(X.NumTags));
    TestTag(X, DB, 'N1', 400, 2);
    Check((X.KeyType = 'N') and (X.KeyLength = 8) and (X.KeyExpr = 'FIELD->N1'), 'N1 header');
    TestTag(X, DB, 'I1', 400, 2);
    TestTag(X, DB, 'D1', 400, 2);
    Check(X.KeyType = 'D', 'D1 is a date key');
    TestTag(X, DB, 'C1', 400, 2);
    Check((X.KeyType = 'C') and (X.KeyLength = 10), 'C1 header');
    TestTag(X, DB, 'NC', 400, 2);
    Check(X.KeyExpr = 'Str(FIELD->N1,8,2) + FIELD->C1', 'NC expression: ' + X.KeyExpr);
    {a number found by value, and read back}
    X.SelectTag(X.FindTag('N1'));
    X.FindKey(NsxNumKey(-993.25), R1, Ex1);
    Check((X.NsxError = 0) and Ex1 and (R1 = 323) and (Abs(X.CurrKeyNum + 993.25) < 0.001), 'FindKey by number');
    X.FindKey(NsxNumKey(0.1), R1, Ex1);
    Check((X.NsxError = 0) and Not Ex1 and (X.CurrKeyNum > 0.1), 'number between keys lands on the next one');
    End;
  X.Done;
  DB.Done;
  If FileExist(Dir + '/bigsx.nsx') Then
    Begin
    WriteLn('reader: bigsx.nsx, 6000 records, repeated characters, $FF bytes, many equal keys');
    Big := True;
    DB.Init(Dir + '/bigsx');
    DB.DBOpenRead;
    X.Init(Dir + '/bigsx');
    X.Open;
    Check(X.NsxError = 0, 'open, error ' + Long2Str(X.NsxError));
    If X.NsxError = 0 Then
      Begin
      Check(X.NumTags = 4, 'tags: ' + Long2Str(X.NumTags));
      TestTag(X, DB, 'A1', 6000, 3);
      TestTag(X, DB, 'B1', 6000, 2);
      TestTag(X, DB, 'N1', 6000, 2);
      TestTag(X, DB, 'BA', 6000, 3);
      End;
    X.Done;
    DB.Done;
    End;
  WriteLn;
  WriteLn(Passed, ' passed, ', Failed, ' failed');
  If Failed > 0 Then
    Halt(1);
End.
