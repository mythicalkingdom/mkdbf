{ SPDX-License-Identifier: GPL-3.0-or-later }
Program TestNTX;
{$I MKB.Def}

{ TestNTX - check the MKNTX reader and the MKNTXW writer.

  Usage: testntx <folder with ntx-char.ntx and ntx-char.dbf> [keep]
  ('keep' leaves the NTX files MKNTXW wrote as testntx_keep_N.NTX)

  ntx-char.ntx is from the DBD::XBase test suite (made by Clipper).
  Exit code: 0 = all passed, 1 = something failed. }

Uses MKNTX, MKNTXW, MKDBF, MKString, MKFile;

Var
  Passed, Failed: LongInt;
  CmpFld: Word;
  KeepFiles: Boolean;
  KeepNo: Word;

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

Var
  Order: Array[1..4000] of LongInt;
  OrderKey: Array[1..4000] of String[40];
  OrderN: LongInt;

{walk the whole index, forward, into Order; check it is sorted and that the
 records' own field 1 agrees with the key}
Procedure WalkAll(Var X: Ntx; Var DB: DataBase; Const Tag: String; Expect: LongInt);
  Var
    Cnt, Bad, Rn, i: LongInt;
    K, PK: String;
    Sorted: Boolean;
    Seen: Array[1..4000] of Byte;

  Begin
  FillChar(Seen, SizeOf(Seen), 0);
  Cnt := 0;
  Bad := 0;
  Sorted := True;
  PK := '';
  X.SeekFirst;
  While (X.NtxError = 0) and (Cnt < 4000) Do
    Begin
    Rn := X.CurrRecord;
    K := X.CurrKeyStr;
    Inc(Cnt);
    If (Rn >= 1) and (Rn <= 4000) Then
      Begin
      Inc(Seen[Rn]);
      Order[Cnt] := Rn;
      OrderKey[Cnt] := Copy(K, 1, 40);
      DB.GetRecord(Rn);
      If (CmpFld > 0) and (Copy(DB.GetField(CmpFld), 1, Length(K)) <> K) Then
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
  OrderN := Cnt;
  Check(X.NtxError = 9999, Tag + ': walk ended with ' + Long2Str(X.NtxError));
  Check(Cnt = Expect, Tag + ': ' + Long2Str(Cnt) + ' keys, expected ' + Long2Str(Expect));
  Check(Sorted, Tag + ': keys out of order');
  Check(Bad = 0, Tag + ': ' + Long2Str(Bad) + ' keys differ from their records');
  Bad := 0;
  For i := 1 to Expect Do
    If Seen[i] <> 1 Then
      Inc(Bad);
  Check(Bad = 0, Tag + ': ' + Long2Str(Bad) + ' records missing or repeated');
  End;

{backward walk gives the same records in reverse}
Procedure WalkBack(Var X: Ntx; Const Tag: String);
  Var
    Cnt, Bad: LongInt;

  Begin
  Cnt := 0;
  Bad := 0;
  X.SeekLast;
  While (X.NtxError = 0) and (Cnt < 4000) Do
    Begin
    Inc(Cnt);
    If (Cnt > OrderN) or (X.CurrRecord <> Order[OrderN - Cnt + 1]) Then
      Inc(Bad);
    X.SeekPrior;
    End;
  Check(X.NtxError = 9999, Tag + ': backward walk ended with ' + Long2Str(X.NtxError));
  Check(Cnt = OrderN, Tag + ': backward ' + Long2Str(Cnt) + ' keys');
  Check(Bad = 0, Tag + ': backward order differs in ' + Long2Str(Bad) + ' places');
  End;

{every key found, and found at its first occurrence}
Procedure FindAll(Var X: Ntx; Const Tag: String);
  Var
    i, Rn, Bad, Step: LongInt;
    Ex: Boolean;

  Begin
  Bad := 0;
  Step := 1 + OrderN Div 400;
  i := 1;
  While i <= OrderN Do
    Begin
    X.FindKey(OrderKey[i], Rn, Ex);
    If (X.NtxError <> 0) or Not Ex Then
      Inc(Bad)
    Else
      If (i > 1) and (OrderKey[i] = OrderKey[i - 1]) Then
        Begin
        If Rn = Order[i] Then
          Inc(Bad);                         {not the first of the equal keys}
        End
      Else
        If Rn <> Order[i] Then
          Inc(Bad);
    Inc(i, Step);
    End;
  Check(Bad = 0, Tag + ': FindKey failed for ' + Long2Str(Bad) + ' keys');
  End;

Procedure TestSample(Dir: String);
  Var
    X: Ntx;
    DB: DataBase;
    Rn: LongInt;
    Ex: Boolean;

  Begin
  WriteLn('reader: ntx-char.ntx from Clipper');
  DB.Init(Dir + '/ntx-char');
  DB.DBOpenRead;
  Check(DB.DBError = 0, 'open dbf, error ' + Long2Str(DB.DBError));
  X.Init(Dir + '/ntx-char');
  X.Open;
  Check(X.NtxError = 0, 'open, error ' + Long2Str(X.NtxError));
  If X.NtxError = 0 Then
    Begin
    Check(X.KeyLength = 78, 'key length ' + Long2Str(X.KeyLength));
    Check(X.MaxKeys = 10, 'max keys ' + Long2Str(X.MaxKeys));
    Check(X.KeyExpr = 'ntx_char->v1', 'expression ' + X.KeyExpr);
    Check(X.TreeHeight = 2, 'height ' + Long2Str(X.TreeHeight));
    Check(Not X.IsUnique and Not X.IsDescending, 'flags');
    WalkAll(X, DB, 'sample', 68);
    WalkBack(X, 'sample');
    FindAll(X, 'sample');
    X.FindKey('1w', Rn, Ex);
    Check((X.NtxError = 0) and Ex and (Rn = 57), '1w is record 57, got ' + Long2Str(Rn));
    X.FindKey('1x', Rn, Ex);
    Check((X.NtxError = 0) and Not Ex and (Rn = 27), '1x lands on 1z (record 27), got ' + Long2Str(Rn));
    X.FindKey('', Rn, Ex);
    Check((X.NtxError = 0) and (Rn = 4), 'empty key lands on the first, got ' + Long2Str(Rn));
    X.FindKey('zzz', Rn, Ex);
    Check(X.NtxError = 9999, 'past the end gives 9999, got ' + Long2Str(X.NtxError));
    X.SeekLast;
    X.SeekNext;
    Check(X.NtxError = 9999, 'next after last');
    X.SeekFirst;
    X.SeekPrior;
    Check(X.NtxError = 9999, 'prior before first');
    X.Done;
    End;
  DB.Done;
  End;

Procedure Keep(Nm: String);
  Begin
  If KeepFiles Then
    Begin
    Inc(KeepNo);
    CopyFile(Nm + '.NTX', 'testntx_keep_' + Long2Str(KeepNo) + '.NTX');
    End;
  End;

Procedure TestWriteSample(Dir: String);
  Var
    X, R: Ntx;
    DB: DataBase;
    W: Ntxw;
    Real: Array[1..100] of LongInt;
    N, i, Bad: LongInt;

  Begin
  WriteLn('writer: ntx-char.dbf, compare with the real index');
  DB.Init(Dir + '/ntx-char');
  DB.DBOpenRead;
  R.Init(Dir + '/ntx-char');
  R.Open;
  N := 0;
  R.SeekFirst;
  While (R.NtxError = 0) and (N < 100) Do
    Begin
    Inc(N);
    Real[N] := R.CurrRecord;
    R.SeekNext;
    End;
  R.Done;
  W.Init('TESTNTX_SAMPLE');
  W.Build(DB, 'v1', 0);
  Check(W.WError = 0, 'Build, error ' + Long2Str(W.WError));
  W.Done;
  DB.Done;
  DB.Init(Dir + '/ntx-char');
  DB.DBOpenRead;
  X.Init('TESTNTX_SAMPLE');
  X.Open;
  Check(X.NtxError = 0, 'open written, error ' + Long2Str(X.NtxError));
  If X.NtxError = 0 Then
    Begin
    Check(X.KeyLength = 78, 'key length ' + Long2Str(X.KeyLength));
    Check(X.MaxKeys = 10, 'max keys ' + Long2Str(X.MaxKeys));
    Check(X.KeyExpr = 'v1', 'expression ' + X.KeyExpr);
    WalkAll(X, DB, 'written', 68);
    Bad := 0;
    For i := 1 to N Do
      If Order[i] <> Real[i] Then
        Inc(Bad);
    Check((N = 68) and (Bad = 0), 'same record order as the real index, ' + Long2Str(Bad) + ' differ');
    WalkBack(X, 'written');
    FindAll(X, 'written');
    X.Done;
    End;
  Keep('TESTNTX_SAMPLE');
  DB.Done;
  End;

Type
  RecArr = Array[0..399] of LongInt;
  KeyArrT = Array[0..399] of String[40];

Var
  RealRec, NewRec: RecArr;
  RealKey, NewKey: KeyArrT;

Procedure Collect(Var X: Ntx; Var Rec: RecArr; Var Key: KeyArrT; Var N: LongInt);
  Begin
  N := 0;
  X.SeekFirst;
  While (X.NtxError = 0) and (N < 400) Do
    Begin
    Rec[N] := X.CurrRecord;
    Key[N] := Copy(X.CurrKeyStr, 1, 40);
    Inc(N);
    X.SeekNext;
    End;
  End;

{an index made by Harbour 3.0.0 on numeric, integer, date and character fields:
 every key decoded, then the same index rebuilt from the DBF and compared}
Procedure HarbourCase(Dir, Fn, Expr: String; Fld: Word; Kind: Char);
  Var
    DB: DataBase;
    X, Y: Ntx;
    W: Ntxw;
    N, N2, i, Bad, Bad2: LongInt;
    F, Want: String;
    V: Double;
    Code: Integer;
    HK: Word;

  Begin
  DB.Init(Dir + '/harbour/num_ntx');
  DB.DBOpenRead;
  CmpFld := 0;
  X.Init(Dir + '/harbour/num_ntx_' + Fn);
  X.Open;
  Check(X.NtxError = 0, Fn + ': open Harbour index, error ' + Long2Str(X.NtxError));
  If X.NtxError = 0 Then
    Begin
    Collect(X, RealRec, RealKey, N);
    Check(N = 400, Fn + ': ' + Long2Str(N) + ' keys');
    Bad := 0;
    For i := 0 to N - 1 Do
      Begin
      DB.GetRecord(RealRec[i]);
      F := DB.GetField(Fld);
      If Kind = 'N' Then
        Begin
        Val(Trim(F), V, Code);
        Want := NtxNumKey(V, X.KeyLength, X.Decimals);
        End
      Else
        If Kind = 'X' Then
          Begin
          Val(Trim(F), V, Code);
          Str(V:8:2, Want);
          Want := Want + DB.GetField(4);
          End
        Else
          Want := F;
      If Copy(Want + '                                        ', 1, X.KeyLength) <> RealKey[i] Then
        Inc(Bad);
      End;
    Check(Bad = 0, Fn + ': ' + Long2Str(Bad) + ' keys differ from the text worked out from the record');
    If Kind = 'N' Then
      Begin
      Bad := 0;
      X.SeekFirst;
      While X.NtxError = 0 Do
        Begin
        DB.GetRecord(X.CurrRecord);
        Val(Trim(DB.GetField(Fld)), V, Code);
        If Abs(X.CurrKeyNum - V) > 0.0001 Then
          Inc(Bad);
        X.SeekNext;
        End;
      Check(Bad = 0, Fn + ': CurrKeyNum wrong for ' + Long2Str(Bad) + ' keys');
      End;
    HK := X.KeyLength;
    {rebuild it}
    W.Init('TESTNTX_HB');
    W.Dec := 0;
    W.Build(DB, Expr, 0);
    Check(W.WError = 0, Fn + ': Build, error ' + Long2Str(W.WError));
    W.Done;
    Y.Init('TESTNTX_HB');
    Y.Open;
    Check(Y.NtxError = 0, Fn + ': open written, error ' + Long2Str(Y.NtxError));
    If Y.NtxError = 0 Then
      Begin
      Check((Y.KeyLength = X.KeyLength) and (Y.Decimals = X.Decimals),
            Fn + ': key length/decimals ' + Long2Str(Y.KeyLength) + '/' + Long2Str(Y.Decimals) +
            ' against Harbour ' + Long2Str(X.KeyLength) + '/' + Long2Str(X.Decimals));
      Check(Y.MaxKeys = X.MaxKeys, Fn + ': max keys ' + Long2Str(Y.MaxKeys) + ' against ' + Long2Str(X.MaxKeys));
      Collect(Y, NewRec, NewKey, N2);
      Bad2 := 0;
      If N2 <> N Then
        Bad2 := 1;
      For i := 0 to N - 1 Do
        If (NewRec[i] <> RealRec[i]) or (NewKey[i] <> RealKey[i]) Then
          Inc(Bad2);
      Check(Bad2 = 0, Fn + ': written index differs from Harbour one in ' + Long2Str(Bad2) + ' places');
      WalkAll(Y, DB, Fn + ' written', 400);
      Y.Done;
      End;
    Keep('TESTNTX_HB');
    X.Done;
    End;
  DB.Done;
  End;

Procedure MakeTable(Nm: String; N: LongInt);
  Var
    DB: DataBase;
    i, Seed: LongInt;
    K: String;
    j: Word;

  Begin
  Seed := 4711;
  DB.Init(Nm);
  DB.AddCharField('NAME', 12);
  DB.AddCharField('BIG', 30);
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
    DB.AppendRecord;
    End;
  Check(DB.DBError = 0, 'table of ' + Long2Str(N) + ' written, error ' + Long2Str(DB.DBError));
  DB.Done;
  End;

Procedure WriteAndRead(N: LongInt; Expr: String; Fld: Word; KL: Word);
  Var
    DB: DataBase;
    W: Ntxw;
    X: Ntx;
    Tag: String;

  Begin
  Tag := Long2Str(N) + ' records, ' + Expr;
  MakeTable('testntx_tbl', N);
  DB.Init('testntx_tbl');
  DB.DBOpenRead;
  W.Init('TESTNTX_BIG');
  W.Build(DB, Expr, KL);
  CmpFld := Fld;
  Check(W.WError = 0, Tag + ': Build, error ' + Long2Str(W.WError));
  W.Done;
  X.Init('TESTNTX_BIG');
  X.Open;
  Check(X.NtxError = 0, Tag + ': open, error ' + Long2Str(X.NtxError));
  If X.NtxError = 0 Then
    Begin
    If N = 0 Then
      Begin
      X.SeekFirst;
      Check(X.NtxError = 9999, Tag + ': empty index, SeekFirst gives ' + Long2Str(X.NtxError));
      End
    Else
      Begin
      If N > 3000 Then
        N := 3000;
      WalkAll(X, DB, Tag, N);
      WalkBack(X, Tag);
      FindAll(X, Tag);
      If N >= 3000 Then
        Check(X.TreeHeight >= 3, Tag + ': height ' + Long2Str(X.TreeHeight));
      End;
    X.Done;
    End;
  Keep('TESTNTX_BIG');
  DB.Done;
  End;

Procedure TestWriteErrors;
  Var
    DB: DataBase;
    W: Ntxw;

  Begin
  WriteLn('writer: errors');
  DB.Init('testntx_err');
  DB.AddCharField('NAME', 12);
  DB.AddField('NUM', 'N', 5, 0);
  DB.DBCreate;
  DB.ClearRecord;
  DB.PutField(1, 'abc');
  DB.PutField(2, '12');
  DB.AppendRecord;
  W.Init('TESTNTX_ERR');
  W.Build(DB, 'num', 0);
  Check(W.WError = 0, 'numeric key written, error ' + Long2Str(W.WError));
  W.Build(DB, 'num=12', 0);
  Check(W.WError = 1190, 'logical key refused, error ' + Long2Str(W.WError));
  W.Build(DB, 'nofield', 0);
  Check(W.WError <> 0, 'unknown field refused');
  W.Build(DB, 'name', 300);
  Check(W.WError = 1172, 'key length 300 refused, error ' + Long2Str(W.WError));
  W.Done;
  DB.Done;
  End;

Var
  Dir: String;

Begin
  Passed := 0;
  Failed := 0;
  KeepNo := 0;
  CmpFld := 1;
  Dir := ParamStr(1);
  KeepFiles := (ParamCount >= 2) and (ParamStr(2) = 'keep');
  If Dir = '' Then
    Begin
    WriteLn('usage: testntx <folder with ntx-char.ntx> [keep]');
    Halt(2);
    End;
  TestSample(Dir);
  TestWriteSample(Dir);
  If FileExist(Dir + '/harbour/num_ntx.dbf') Then
    Begin
    WriteLn('Harbour 3.0.0 indexes: character, numeric, integer, date, combined');
    HarbourCase(Dir, 'c1', 'c1', 4, 'C');
    HarbourCase(Dir, 'n1', 'n1', 1, 'N');
    HarbourCase(Dir, 'i1', 'i1', 2, 'N');
    HarbourCase(Dir, 'd1', 'd1', 3, 'D');
    HarbourCase(Dir, 'nc', 'Str(n1,8,2)+c1', 1, 'X');
    End;
  CmpFld := 1;
  WriteLn('writer: tables of different sizes');
  WriteAndRead(0, 'name', 1, 12);
  WriteAndRead(1, 'name', 1, 0);
  WriteAndRead(7, 'name', 1, 0);
  WriteAndRead(11, 'name', 1, 0);
  WriteAndRead(12, 'name', 1, 0);
  WriteAndRead(133, 'big', 2, 0);
  WriteAndRead(3000, 'name', 1, 0);
  WriteAndRead(3000, 'big', 2, 0);
  TestWriteErrors;
  WriteLn;
  WriteLn(Passed, ' passed, ', Failed, ' failed');
  If Failed > 0 Then
    Halt(1);
End.
