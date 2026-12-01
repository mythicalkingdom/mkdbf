{ SPDX-License-Identifier: GPL-3.0-or-later }
Program TestNTX;
{$I MKB.Def}

{ TestNTX - check the MKIdxNtx reader and the MKNTXW writer.

  Usage: testntx <folder with ntx-char.ntx and ntx-char.dbf> [keep]
  ('keep' leaves the NTX files MKNTXW wrote as testntx_keep_N.NTX)

  ntx-char.ntx is from the DBD::XBase test suite (made by Clipper).
  Exit code: 0 = all passed, 1 = something failed. }

Uses MKIdxNtx, MKIdxNtxW, MKDBF, MKString, MKFile;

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
Procedure WalkAll(Var X: NtxIdxObj; Var DB: DataBase; Const Tag: String; Expect: LongInt);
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
  While (X.IdxError = 0) and (Cnt < 4000) Do
    Begin
    Rn := X.GetCurrRecord;
    K := X.GetCurrKeyStr;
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
  Check(X.IdxError = 9999, Tag + ': walk ended with ' + Long2Str(X.IdxError));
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
Procedure WalkBack(Var X: NtxIdxObj; Const Tag: String);
  Var
    Cnt, Bad: LongInt;

  Begin
  Cnt := 0;
  Bad := 0;
  X.SeekLast;
  While (X.IdxError = 0) and (Cnt < 4000) Do
    Begin
    Inc(Cnt);
    If (Cnt > OrderN) or (X.GetCurrRecord <> Order[OrderN - Cnt + 1]) Then
      Inc(Bad);
    X.SeekPrior;
    End;
  Check(X.IdxError = 9999, Tag + ': backward walk ended with ' + Long2Str(X.IdxError));
  Check(Cnt = OrderN, Tag + ': backward ' + Long2Str(Cnt) + ' keys');
  Check(Bad = 0, Tag + ': backward order differs in ' + Long2Str(Bad) + ' places');
  End;

{every key found, and found at its first occurrence}
Procedure FindAll(Var X: NtxIdxObj; Const Tag: String);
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
    If (X.IdxError <> 0) or Not Ex Then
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
    X: NtxIdxObj;
    DB: DataBase;
    Rn: LongInt;
    Ex: Boolean;

  Begin
  WriteLn('reader: ntx-char.ntx from Clipper');
  DB.Init(Dir + '/ntx-char');
  DB.DBOpenRead;
  Check(DB.DBError = 0, 'open dbf, error ' + Long2Str(DB.DBError));
  X.Init(Dir + '/ntx-char');
  X.OpenIdxRead;
  Check(X.IdxError = 0, 'open, error ' + Long2Str(X.IdxError));
  If X.IdxError = 0 Then
    Begin
    Check(X.GetKeyLength = 78, 'key length ' + Long2Str(X.GetKeyLength));
    Check(X.MaxKeys = 10, 'max keys ' + Long2Str(X.MaxKeys));
    Check(X.GetKeyExpr = 'ntx_char->v1', 'expression ' + X.GetKeyExpr);
    Check(X.GetTreeHeight = 2, 'height ' + Long2Str(X.GetTreeHeight));
    Check(Not X.IsUnique and Not X.IsDescending, 'flags');
    WalkAll(X, DB, 'sample', 68);
    WalkBack(X, 'sample');
    FindAll(X, 'sample');
    X.FindKey('1w', Rn, Ex);
    Check((X.IdxError = 0) and Ex and (Rn = 57), '1w is record 57, got ' + Long2Str(Rn));
    X.FindKey('1x', Rn, Ex);
    Check((X.IdxError = 0) and Not Ex and (Rn = 27), '1x lands on 1z (record 27), got ' + Long2Str(Rn));
    X.FindKey('', Rn, Ex);
    Check((X.IdxError = 0) and (Rn = 4), 'empty key lands on the first, got ' + Long2Str(Rn));
    X.FindKey('zzz', Rn, Ex);
    Check(X.IdxError = 9999, 'past the end gives 9999, got ' + Long2Str(X.IdxError));
    X.SeekLast;
    X.SeekNext;
    Check(X.IdxError = 9999, 'next after last');
    X.SeekFirst;
    X.SeekPrior;
    Check(X.IdxError = 9999, 'prior before first');
    X.Done;
    End;
  DB.Done;
  End;

Procedure Keep(Nm: String; Tag: String);
  Begin
  If KeepFiles Then
    Begin
    If Tag = '' Then
      Begin
      Inc(KeepNo);
      Tag := Long2Str(KeepNo);
      End;
    CopyFile(Nm + '.NTX', 'testntx_keep_' + Tag + '.NTX');
    End;
  End;

Procedure TestWriteSample(Dir: String);
  Var
    X, R: NtxIdxObj;
    DB: DataBase;
    W: NtxIdxObj;
    Real: Array[1..100] of LongInt;
    N, i, Bad: LongInt;

  Begin
  WriteLn('writer: ntx-char.dbf, compare with the real index');
  DB.Init(Dir + '/ntx-char');
  DB.DBOpenRead;
  R.Init(Dir + '/ntx-char');
  R.OpenIdxRead;
  N := 0;
  R.SeekFirst;
  While (R.IdxError = 0) and (N < 100) Do
    Begin
    Inc(N);
    Real[N] := R.GetCurrRecord;
    R.SeekNext;
    End;
  R.Done;
  W.Init('TESTNTX_SAMPLE');
  W.AddTag('', 'v1', '', 0, False);
  W.Build(DB);
  Check(W.IdxError = 0, 'Build, error ' + Long2Str(W.IdxError));
  W.Done;
  DB.Done;
  DB.Init(Dir + '/ntx-char');
  DB.DBOpenRead;
  X.Init('TESTNTX_SAMPLE');
  X.OpenIdxRead;
  Check(X.IdxError = 0, 'open written, error ' + Long2Str(X.IdxError));
  If X.IdxError = 0 Then
    Begin
    Check(X.GetKeyLength = 78, 'key length ' + Long2Str(X.GetKeyLength));
    Check(X.MaxKeys = 10, 'max keys ' + Long2Str(X.MaxKeys));
    Check(X.GetKeyExpr = 'v1', 'expression ' + X.GetKeyExpr);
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
  Keep('TESTNTX_SAMPLE', '');
  DB.Done;
  End;

Type
  RecArr = Array[0..399] of LongInt;
  KeyArrT = Array[0..399] of String[40];

Var
  RealRec, NewRec: RecArr;
  RealKey, NewKey: KeyArrT;

Procedure Collect(Var X: NtxIdxObj; Var Rec: RecArr; Var Key: KeyArrT; Var N: LongInt);
  Begin
  N := 0;
  X.SeekFirst;
  While (X.IdxError = 0) and (N < 400) Do
    Begin
    Rec[N] := X.GetCurrRecord;
    Key[N] := Copy(X.GetCurrKeyStr, 1, 40);
    Inc(N);
    X.SeekNext;
    End;
  End;

{an index made by Harbour 3.0.0 on numeric, integer, date and character fields:
 every key decoded, then the same index rebuilt from the DBF and compared}
Procedure HarbourCase(Dir, Fn, Expr: String; Fld: Word; Kind: Char);
  Var
    DB: DataBase;
    X, Y: NtxIdxObj;
    W: NtxIdxObj;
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
  X.OpenIdxRead;
  Check(X.IdxError = 0, Fn + ': open Harbour index, error ' + Long2Str(X.IdxError));
  If X.IdxError = 0 Then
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
        Want := NtxNumKey(V, X.GetKeyLength, X.GetKeyDecimals);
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
      If Copy(Want + '                                        ', 1, X.GetKeyLength) <> RealKey[i] Then
        Inc(Bad);
      End;
    Check(Bad = 0, Fn + ': ' + Long2Str(Bad) + ' keys differ from the text worked out from the record');
    If Kind = 'N' Then
      Begin
      Bad := 0;
      X.SeekFirst;
      While X.IdxError = 0 Do
        Begin
        DB.GetRecord(X.GetCurrRecord);
        Val(Trim(DB.GetField(Fld)), V, Code);
        If Abs(X.GetCurrKeyNum - V) > 0.0001 Then
          Inc(Bad);
        X.SeekNext;
        End;
      Check(Bad = 0, Fn + ': CurrKeyNum wrong for ' + Long2Str(Bad) + ' keys');
      End;
    HK := X.GetKeyLength;
    {rebuild it}
    W.Init('TESTNTX_HB');
    W.SetKeyDecimals(0);
    W.AddTag('', Expr, '', 0, False);
    W.Build(DB);
    Check(W.IdxError = 0, Fn + ': Build, error ' + Long2Str(W.IdxError));
    W.Done;
    Y.Init('TESTNTX_HB');
    Y.OpenIdxRead;
    Check(Y.IdxError = 0, Fn + ': open written, error ' + Long2Str(Y.IdxError));
    If Y.IdxError = 0 Then
      Begin
      Check((Y.GetKeyLength = X.GetKeyLength) and (Y.GetKeyDecimals = X.GetKeyDecimals),
            Fn + ': key length/decimals ' + Long2Str(Y.GetKeyLength) + '/' + Long2Str(Y.GetKeyDecimals) +
            ' against Harbour ' + Long2Str(X.GetKeyLength) + '/' + Long2Str(X.GetKeyDecimals));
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
    Keep('TESTNTX_HB', '');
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
    W: NtxIdxObj;
    X: NtxIdxObj;
    Tag: String;

  Begin
  Tag := Long2Str(N) + ' records, ' + Expr;
  MakeTable('testntx_tbl', N);
  DB.Init('testntx_tbl');
  DB.DBOpenRead;
  W.Init('TESTNTX_BIG');
  W.AddTag('', Expr, '', KL, False);
  W.Build(DB);
  CmpFld := Fld;
  Check(W.IdxError = 0, Tag + ': Build, error ' + Long2Str(W.IdxError));
  W.Done;
  X.Init('TESTNTX_BIG');
  X.OpenIdxRead;
  Check(X.IdxError = 0, Tag + ': open, error ' + Long2Str(X.IdxError));
  If X.IdxError = 0 Then
    Begin
    If N = 0 Then
      Begin
      X.SeekFirst;
      Check(X.IdxError = 9999, Tag + ': empty index, SeekFirst gives ' + Long2Str(X.IdxError));
      End
    Else
      Begin
      If N > 3000 Then
        N := 3000;
      WalkAll(X, DB, Tag, N);
      WalkBack(X, Tag);
      FindAll(X, Tag);
      If N >= 3000 Then
        Check(X.GetTreeHeight >= 3, Tag + ': height ' + Long2Str(X.GetTreeHeight));
      End;
    X.Done;
    End;
  Keep('TESTNTX_BIG', '');
  DB.Done;
  End;

{ ---- inserting and deleting single keys ---------------------------------- }

Const
  EdN = 3000;

Var
  EdSeq: Array[1..EdN] of LongInt;         {record numbers of the full index, in key order}
  EdKey: Array[1..EdN] of String[32];      {their keys}
  EdGone: Array[1..EdN] of Boolean;        {record taken out of the index under test}

Procedure EdMakeTable(Nm: String; N: LongInt);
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

Function EdKeyOf(Var DB: DataBase; r: LongInt; Mode: Word; Var V: Double): String;
  Var
    S: String;
    Code: Integer;

  Begin
  DB.GetRecord(r);
  V := 0;
  Case Mode Of
    1: S := DB.GetField(1);
    2: S := DB.GetField(2);
    Else
      Begin
      Val(Trim(DB.GetField(3)), V, Code);
      S := NtxNumKey(V, 9, 2);
      End;
    End;
  EdKeyOf := S;
  End;

Procedure EdVerify(Var X: NtxIdxObj; Const Tag: String; Expect: LongInt);
  Var
    i, Cnt, Bad, Rn: LongInt;
    Ex: Boolean;

  Begin
  X.SeekFirst;
  Cnt := 0;
  Bad := 0;
  i := 1;
  While (X.IdxError = 0) and (Cnt <= EdN) Do
    Begin
    While (i <= EdN) and EdGone[EdSeq[i]] Do
      Inc(i);
    If i > EdN Then
      Begin
      Inc(Bad);
      Break;
      End;
    If (X.GetCurrRecord <> EdSeq[i]) or (X.GetCurrKeyStr <> EdKey[i]) Then
      Inc(Bad);
    Inc(i);
    Inc(Cnt);
    X.SeekNext;
    End;
  Check(Cnt = Expect, Tag + ': ' + Long2Str(Cnt) + ' keys, expected ' + Long2Str(Expect));
  Check(X.IdxError = 9999, Tag + ': walk ended with ' + Long2Str(X.IdxError));
  Check(Bad = 0, Tag + ': ' + Long2Str(Bad) + ' keys differ from the full index');
  Cnt := 0;
  If Expect > 0 Then
    Begin
    X.SeekLast;
    While (X.IdxError = 0) and (Cnt <= EdN) Do
      Begin
      Inc(Cnt);
      X.SeekPrior;
      End;
    End;
  Check(Cnt = Expect, Tag + ': backward ' + Long2Str(Cnt) + ' keys, expected ' + Long2Str(Expect));
  Bad := 0;
  i := 1;
  Cnt := 0;
  While i <= EdN Do
    Begin
    If Not EdGone[EdSeq[i]] Then
      Begin
      Inc(Cnt);
      If Cnt Mod 37 = 0 Then
        Begin
        X.FindKey(EdKey[i], Rn, Ex);
        If (X.IdxError <> 0) or Not Ex Then
          Inc(Bad);
        End;
      End;
    Inc(i);
    End;
  Check(Bad = 0, Tag + ': ' + Long2Str(Bad) + ' lookups failed');
  End;

Procedure TestEdit(Mode: Word);
  Var
    DB, One: DataBase;
    W: NtxIdxObj;
    X, Full: NtxIdxObj;
    Tag, Expr: String;
    Perm: Array[1..EdN] of LongInt;
    i, Seed, Cnt, Deleted: LongInt;
    V: Double;
    K: String;

  Procedure Put(Rc: LongInt);
    Begin
    K := EdKeyOf(DB, Rc, Mode, V);
    If Mode = 3 Then
      X.InsertNumKey(V, Rc)
    Else
      X.InsertKey(K, Rc);
    End;

  Procedure Take(Rc: LongInt);
    Begin
    K := EdKeyOf(DB, Rc, Mode, V);
    If Mode = 3 Then
      X.DeleteNumKey(V, Rc)
    Else
      X.DeleteKey(K, Rc);
    End;

  Procedure Shuffle;
    Var
      a, b, c: LongInt;

    Begin
    For a := 1 to EdN Do
      Perm[a] := a;
    For a := EdN downto 2 Do
      Begin
      Seed := (Seed * 1103515245 + 12345) And $7fffffff;
      b := 1 + (Seed Shr 8) Mod a;
      c := Perm[a];
      Perm[a] := Perm[b];
      Perm[b] := c;
      End;
    End;

  Begin
  Case Mode Of
    1: Begin Tag := 'NAME'; Expr := 'name'; End;
    2: Begin Tag := 'BIG'; Expr := 'big'; End;
    Else
      Begin Tag := 'NUM'; Expr := 'num'; End;
    End;
  Tag := 'edit ' + Tag;
  WriteLn('single keys: ', Tag, ' on a table of ', EdN, ' records');
  Seed := 99 + Mode;
  EdMakeTable('testntx_ed', EdN);
  EdMakeTable('testntx_one', 1);
  DB.Init('testntx_ed');
  DB.DBOpenRead;
  W.Init('TESTNTX_FULL');
  W.AddTag('', Expr, '', 0, False);
  W.Build(DB);
  Check(W.IdxError = 0, Tag + ': full build, error ' + Long2Str(W.IdxError));
  W.Done;
  Full.Init('TESTNTX_FULL');
  Full.OpenIdxRead;
  i := 0;
  Full.SeekFirst;
  While (Full.IdxError = 0) and (i < EdN) Do
    Begin
    Inc(i);
    EdSeq[i] := Full.GetCurrRecord;
    EdKey[i] := Full.GetCurrKeyStr;
    Full.SeekNext;
    End;
  Check(i = EdN, Tag + ': full index has ' + Long2Str(i) + ' keys');
  Full.Done;
  One.Init('testntx_one');
  One.DBOpenRead;
  W.Init('TESTNTX_ED');
  W.AddTag('', Expr, '', 0, False);
  W.Build(One);
  Check(W.IdxError = 0, Tag + ': one record build, error ' + Long2Str(W.IdxError));
  W.Done;
  One.Done;
  X.Init('TESTNTX_ED');
  X.OpenIdx;
  Check(X.IdxError = 0, Tag + ': open for update, error ' + Long2Str(X.IdxError));
  If X.IdxError <> 0 Then
    Begin
    DB.Done;
    Exit;
    End;
  FillChar(EdGone, SizeOf(EdGone), True);
  EdGone[1] := False;
  Shuffle;
  For i := 1 to EdN Do
    If Perm[i] <> 1 Then
      Begin
      Put(Perm[i]);
      EdGone[Perm[i]] := False;
      If X.IdxError <> 0 Then
        Begin
        Check(False, Tag + ': insert of record ' + Long2Str(Perm[i]) + ' gave error ' + Long2Str(X.IdxError));
        Break;
        End;
      End;
  Check(X.IdxError = 0, Tag + ': inserts, error ' + Long2Str(X.IdxError));
  EdVerify(X, Tag + ' after inserts', EdN);
  Check(X.GetTreeHeight >= 2, Tag + ': tree height');
  Put(1);
  Check(X.IdxError = 1112, Tag + ': a second insert of record 1 gives ' + Long2Str(X.IdxError));
  Keep('TESTNTX_ED', 'ed' + Long2Str(Mode) + 'a');
  Shuffle;
  Deleted := 0;
  For i := 1 to EdN Do
    Begin
    Take(Perm[i]);
    If X.IdxError <> 0 Then
      Begin
      Check(False, Tag + ': delete of record ' + Long2Str(Perm[i]) + ' gave error ' + Long2Str(X.IdxError));
      Break;
      End;
    EdGone[Perm[i]] := True;
    Inc(Deleted);
    If (Deleted = 1000) or (Deleted = 2200) or (Deleted = EdN - 20) Then
      Begin
      EdVerify(X, Tag + ' after ' + Long2Str(Deleted) + ' deletes', EdN - Deleted);
      If Deleted = 2200 Then
        Keep('TESTNTX_ED', 'ed' + Long2Str(Mode) + 'b');
      End;
    End;
  Check(Deleted = EdN, Tag + ': ' + Long2Str(Deleted) + ' deletes done');
  X.SeekFirst;
  Check(X.IdxError = 9999, Tag + ': empty index, SeekFirst gives ' + Long2Str(X.IdxError));
  Take(5);
  Check(X.IdxError = 1110, Tag + ': delete from an empty index gives ' + Long2Str(X.IdxError));
  Keep('TESTNTX_ED', 'ed' + Long2Str(Mode) + 'z');
  For i := 1 to EdN Do
    Begin
    Put(EdSeq[i]);
    EdGone[EdSeq[i]] := False;
    End;
  Check(X.IdxError = 0, Tag + ': refill in order, error ' + Long2Str(X.IdxError));
  EdVerify(X, Tag + ' refilled', EdN);
  Keep('TESTNTX_ED', 'ed' + Long2Str(Mode) + 'c');
  K := EdKeyOf(DB, 7, Mode, V);
  If Mode = 3 Then
    X.DeleteNumKey(V, 7999)
  Else
    X.DeleteKey(K, 7999);
  Check(X.IdxError = 1110, Tag + ': delete of a key that is not there gives ' + Long2Str(X.IdxError));
  X.Done;
  X.Init('TESTNTX_ED');
  X.OpenIdxRead;
  X.InsertKey('X', 5);
  Check(X.IdxError = 1090, Tag + ': insert on a read only index gives ' + Long2Str(X.IdxError));
  X.Done;
  DB.Done;
  End;

Procedure TestWriteErrors;
  Var
    DB: DataBase;
    W: NtxIdxObj;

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
  W.AddTag('', 'num', '', 0, False);
  W.Build(DB);
  Check(W.IdxError = 0, 'numeric key written, error ' + Long2Str(W.IdxError));
  W.ClearTags;
  W.AddTag('', 'num=12', '', 0, False);
  W.Build(DB);
  Check(W.IdxError = 1190, 'logical key refused, error ' + Long2Str(W.IdxError));
  W.ClearTags;
  W.AddTag('', 'nofield', '', 0, False);
  W.Build(DB);
  Check(W.IdxError <> 0, 'unknown field refused');
  W.ClearTags;
  W.AddTag('', 'name', '', 300, False);
  W.Build(DB);
  Check(W.IdxError = 1172, 'key length 300 refused, error ' + Long2Str(W.IdxError));
  W.ClearTags;
  W.AddTag('', 'name', 'name > ''A''', 0, False);
  Check(W.IdxError = 1190, 'a FOR condition is refused, error ' + Long2Str(W.IdxError));
  W.AddTag('', 'name', '', 0, False);
  W.AddTag('', 'name', '', 0, False);
  Check(W.IdxError = 1170, 'a second tag is refused, error ' + Long2Str(W.IdxError));
  W.ClearTags;
  W.Build(DB);
  Check(W.IdxError = 1173, 'Build without a tag gives ' + Long2Str(W.IdxError));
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
  TestEdit(1);
  TestEdit(2);
  TestEdit(3);
  TestWriteErrors;
  WriteLn;
  WriteLn(Passed, ' passed, ', Failed, ' failed');
  If Failed > 0 Then
    Halt(1);
End.
