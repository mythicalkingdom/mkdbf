{ SPDX-License-Identifier: GPL-3.0-or-later }
Program TestNSX;
{$I MKB.Def}

{ TestNSX - check the MKIdxNsx reader.

  Usage: testnsx <folder with num_nsx.nsx and num_nsx.dbf> [keep]
  ('keep' leaves the NSX files MKNSXW wrote as testnsx_keep_N.NSX)

  num_nsx.nsx was made by Harbour 3.0.0 (tests/harbour/make_samples.prg): 400 records,
  tags N1 (numeric 8.2), I1 (numeric 5.0), D1 (date), C1 (character 10) and NC
  (Str(N1,8,2)+C1, 18 characters).
  Exit code: 0 = all passed, 1 = something failed. }

Uses MKIdxNsx, MKDBF, MKString, MKFile;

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

Procedure TestTag(Var X: NsxIdxObj; Var DB: DataBase; Tag: String; Total: LongInt; Height: Word);
  Var
    Cnt, Bad, Rn, i: LongInt;
    K, PK, Ex: String;
    Sorted, Exact: Boolean;
    Seen: Array[1..6000] of Byte;

  Begin
  X.SelectTag(X.FindTag(Tag));
  Check(X.IdxError = 0, Tag + ': select, error ' + Long2Str(X.IdxError));
  If X.IdxError <> 0 Then
    Exit;
  Check(X.GetTreeHeight = Height, Tag + ': height ' + Long2Str(X.GetTreeHeight));
  FillChar(Seen, SizeOf(Seen), 0);
  Cnt := 0;
  Bad := 0;
  Sorted := True;
  PK := '';
  X.SeekFirst;
  While (X.IdxError = 0) and (Cnt < Total) Do
    Begin
    Rn := X.GetCurrRecord;
    K := X.GetCurrKeyStr;
    Inc(Cnt);
    If (Rn >= 1) and (Rn <= Total) Then
      Begin
      Inc(Seen[Rn]);
      Order[Cnt] := Rn;
      Keys[Cnt] := Copy(K, 1, 60);
      DB.GetRecord(Rn);
      If K <> ExpectedKey(DB, Tag, X.GetKeyLength) Then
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
  Check(X.IdxError = 9999, Tag + ': walk ended with ' + Long2Str(X.IdxError));
  Check(Cnt = Total, Tag + ': ' + Long2Str(Cnt) + ' keys');
  Check(Sorted, Tag + ': keys out of order');
  Check(Bad = 0, Tag + ': ' + Long2Str(Bad) + ' keys differ from the key worked out from the record');
  Bad := 0;
  For i := 1 to Total Do
    If Seen[i] <> 1 Then
      Inc(Bad);
  Check(Bad = 0, Tag + ': ' + Long2Str(Bad) + ' records missing or repeated');
  {still on the last key after running off the end}
  Check(X.GetCurrRecord = Order[Total], Tag + ': stays on the last key');
  {backward}
  Cnt := 0;
  Bad := 0;
  X.SeekLast;
  While (X.IdxError = 0) and (Cnt < Total) Do
    Begin
    Inc(Cnt);
    If X.GetCurrRecord <> Order[Total + 1 - Cnt] Then
      Inc(Bad);
    X.SeekPrior;
    End;
  Check(X.IdxError = 9999, Tag + ': backward walk ended with ' + Long2Str(X.IdxError));
  Check((Cnt = Total) and (Bad = 0), Tag + ': backward walk, ' + Long2Str(Cnt) + ' keys, ' + Long2Str(Bad) + ' wrong');
  {every key found, at its first occurrence}
  Bad := 0;
  For i := 1 to Total Do
    Begin
    DB.GetRecord(Order[i]);
    Ex := ExpectedKey(DB, Tag, X.GetKeyLength);
    X.FindKey(Ex, Rn, Exact);
    If (X.IdxError <> 0) or Not Exact Then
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
  Check((X.IdxError = 0) and (Rn = Order[1]), Tag + ': empty key finds the first');
  If (X.GetKeyType = 'C') and Not Big Then
    Begin
    X.FindKey('zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz', Rn, Exact);
    Check(X.IdxError = 9999, Tag + ': past the end gives 9999, got ' + Long2Str(X.IdxError));
    End;
  End;

Var
  KeepFiles: Boolean;
  KeepNo: Word;

{rebuild every tag of a Harbour made file from its DBF and compare key by key}
Procedure TestRebuild(Dir, Base: String);
  Var
    DB: DataBase;
    O, Mine: NsxIdxObj;
    W: NsxIdxObj;
    t: Word;
    Cnt, Bad, RO, RM: LongInt;
    KO, KM: String;

  Begin
  WriteLn('writer: ', Base, ' rebuilt from the DBF, compared with the Harbour file');
  DB.Init(Dir + '/' + Base);
  DB.DBOpenRead;
  O.Init(Dir + '/' + Base);
  O.OpenIdxRead;
  Check((DB.DBError = 0) and (O.IdxError = 0), Base + ': open');
  If O.IdxError = 0 Then
    Begin
    W.Init('TESTNSX_OUT');
    For t := 1 to O.GetNumTags Do
      Begin
      O.SelectTag(t);
      W.AddTag(O.GetTagName(t), O.GetKeyExpr, '', 0, False);
      End;
    W.Build(DB);
    Check(W.IdxError = 0, Base + ': Build, error ' + Long2Str(W.IdxError));
    W.Done;
    Mine.Init('TESTNSX_OUT');
    Mine.OpenIdxRead;
    Check(Mine.IdxError = 0, Base + ': open what was written, error ' + Long2Str(Mine.IdxError));
    If Mine.IdxError = 0 Then
      Begin
      Check(Mine.GetNumTags = O.GetNumTags, Base + ': ' + Long2Str(Mine.GetNumTags) + ' tags');
      For t := 1 to O.GetNumTags Do
        Begin
        O.SelectTag(t);
        Mine.SelectTag(Mine.FindTag(O.GetTagName(t)));
        Check(Mine.IdxError = 0, O.GetTagName(t) + ': select written tag, error ' + Long2Str(Mine.IdxError));
        Check((Mine.GetKeyExpr = O.GetKeyExpr) and (Mine.GetKeyLength = O.GetKeyLength) and (Mine.GetKeyType = O.GetKeyType),
              O.GetTagName(t) + ': expression, key length and type');
        Cnt := 0;
        Bad := 0;
        O.SeekFirst;
        Mine.SeekFirst;
        While (O.IdxError = 0) and (Mine.IdxError = 0) Do
          Begin
          RO := O.GetCurrRecord;
          RM := Mine.GetCurrRecord;
          KO := O.GetCurrKeyStr;
          KM := Mine.GetCurrKeyStr;
          If (RO <> RM) or (KO <> KM) Then
            Inc(Bad);
          Inc(Cnt);
          O.SeekNext;
          Mine.SeekNext;
          End;
        Check((O.IdxError = 9999) and (Mine.IdxError = 9999),
              O.GetTagName(t) + ': walks ended with ' + Long2Str(O.IdxError) + ' and ' + Long2Str(Mine.IdxError));
        Check(Bad = 0, O.GetTagName(t) + ': ' + Long2Str(Bad) + ' of ' + Long2Str(Cnt) + ' keys differ');
        Mine.SelectTag(Mine.FindTag(O.GetTagName(t)));
        Check(Mine.GetTreeHeight >= 1, O.GetTagName(t) + ': height');
        End;
      Mine.Done;
      End;
    If KeepFiles Then
      Begin
      Inc(KeepNo);
      If CopyFile('TESTNSX_OUT.NSX', 'testnsx_keep_' + Long2Str(KeepNo) + '.NSX') Then;
      End;
    O.Done;
    End;
  DB.Done;
  End;

{tables of different sizes, written and read back}
Procedure TestSizes;
  Var
    DB: DataBase;
    W: NsxIdxObj;
    X: NsxIdxObj;
    N, i, Seed, Rn, Cnt, Bad, Pass: LongInt;
    K, PK: String;
    j: Word;
    Ex: Boolean;
    Seen: Array[1..6000] of Byte;
    Sizes: Array[1..9] of LongInt;

  Begin
  WriteLn('writer: tables of different sizes, two tags each');
  Sizes[1] := 0; Sizes[2] := 1; Sizes[3] := 2; Sizes[4] := 7; Sizes[5] := 100;
  Sizes[6] := 133; Sizes[7] := 1000; Sizes[8] := 3000; Sizes[9] := 5000;
  For Pass := 1 to 9 Do
    Begin
    N := Sizes[Pass];
    Seed := 4711 + N;
    DB.Init('testnsx_tbl');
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
    DB.Init('testnsx_tbl');
    DB.DBOpenRead;
    W.Init('TESTNSX_SIZE');
    If N = 0 Then
      Begin
      W.AddTag('NAME', 'name', '', 12, False);              {an empty table cannot show the length}
      W.AddTag('BIG', 'big', '', 30, False);
      W.AddTag('NUM', 'num', '', 8, False);
      W.AddTag('UPNAME', 'upper(name)+str(num,9,2)', '', 21, False);
      End
    Else
      Begin
      W.AddTag('NAME', 'name', '', 0, False);
      W.AddTag('BIG', 'big', '', 0, False);
      W.AddTag('NUM', 'num', '', 0, False);
      W.AddTag('UPNAME', 'upper(name)+str(num,9,2)', '', 0, False);
      End;
    W.Build(DB);
    Check(W.IdxError = 0, Long2Str(N) + ' records: Build, error ' + Long2Str(W.IdxError));
    W.Done;
    X.Init('TESTNSX_SIZE');
    X.OpenIdxRead;
    Check(X.IdxError = 0, Long2Str(N) + ' records: open, error ' + Long2Str(X.IdxError));
    If X.IdxError = 0 Then
      For j := 1 to 4 Do
        Begin
        X.SelectTag(j);
        FillChar(Seen, SizeOf(Seen), 0);
        Cnt := 0;
        Bad := 0;
        PK := '';
        X.SeekFirst;
        If N = 0 Then
          Check(X.IdxError = 9999, '0 records: SeekFirst gives ' + Long2Str(X.IdxError))
        Else
          Begin
          While (X.IdxError = 0) and (Cnt < N + 1) Do
            Begin
            Rn := X.GetCurrRecord;
            K := X.GetCurrKeyStr;
            If (Rn < 1) or (Rn > N) Then
              Inc(Bad)
            Else
              Inc(Seen[Rn]);
            If (Cnt > 0) and (K < PK) Then
              Inc(Bad);
            PK := K;
            Inc(Cnt);
            X.SeekNext;
            End;
          Check((X.IdxError = 9999) and (Cnt = N) and (Bad = 0),
                Long2Str(N) + ' records, tag ' + X.GetTagName(j) + ': ' + Long2Str(Cnt) + ' keys, ' +
                Long2Str(Bad) + ' bad, ended ' + Long2Str(X.IdxError));
          Bad := 0;
          For i := 1 to N Do
            If Seen[i] <> 1 Then
              Inc(Bad);
          Check(Bad = 0, Long2Str(N) + ' records, tag ' + X.GetTagName(j) + ': records missing or repeated');
          {backward walk has the same count}
          Cnt := 0;
          X.SeekLast;
          While (X.IdxError = 0) and (Cnt <= N) Do
            Begin
            Inc(Cnt);
            X.SeekPrior;
            End;
          Check((Cnt = N) and (X.IdxError = 9999), Long2Str(N) + ' records, tag ' + X.GetTagName(j) + ': backward ' + Long2Str(Cnt));
          {look up the key of a record in the middle}
          DB.GetRecord((N + 1) Div 2);
          If j = 1 Then
            Begin
            X.FindKey(DB.GetField(1), Rn, Ex);
            Check((X.IdxError = 0) and Ex, Long2Str(N) + ' records: lookup in NAME');
            End;
          End;
        End;
    If KeepFiles And (N = 3000) Then
      Begin
      Inc(KeepNo);
      If CopyFile('TESTNSX_SIZE.NSX', 'testnsx_keep_' + Long2Str(KeepNo) + '.NSX') Then;
      End;
    X.Done;
    DB.Done;
    End;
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
      S := NsxNumKey(V);
      End;
    End;
  EdKeyOf := S;
  End;

Procedure EdVerify(Var X: NsxIdxObj; Const Tag: String; Expect: LongInt);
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

Procedure EdKeep(Mode: Word; Tag: String);
  Begin
  If KeepFiles Then
    If CopyFile('TESTNSX_ED.NSX', 'testnsx_keep_ed' + Long2Str(Mode) + Tag + '.NSX') Then;
  End;

Procedure TestEdit(Mode: Word);
  Var
    DB, One: DataBase;
    W: NsxIdxObj;
    X, Full: NsxIdxObj;
    Tag, Expr: String;
    Perm: Array[1..EdN] of LongInt;
    i, Seed, Deleted: LongInt;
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
  EdMakeTable('testnsx_ed', EdN);
  EdMakeTable('testnsx_one', 1);
  DB.Init('testnsx_ed');
  DB.DBOpenRead;
  W.Init('TESTNSX_FULL');
  W.AddTag('T', Expr, '', 0, False);
  W.Build(DB);
  Check(W.IdxError = 0, Tag + ': full build, error ' + Long2Str(W.IdxError));
  W.Done;
  Full.Init('TESTNSX_FULL');
  Full.OpenIdxRead;
  Full.SelectTag(1);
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
  One.Init('testnsx_one');
  One.DBOpenRead;
  W.Init('TESTNSX_ED');
  W.AddTag('T', Expr, '', 0, False);
  W.Build(One);
  Check(W.IdxError = 0, Tag + ': one record build, error ' + Long2Str(W.IdxError));
  W.Done;
  One.Done;
  X.Init('TESTNSX_ED');
  X.OpenIdx;
  Check(X.IdxError = 0, Tag + ': open for update, error ' + Long2Str(X.IdxError));
  If X.IdxError <> 0 Then
    Begin
    DB.Done;
    Exit;
    End;
  X.SelectTag(1);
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
  Check(X.GetTreeHeight >= 2, Tag + ': tree height ' + Long2Str(X.GetTreeHeight));
  Put(1);
  Check(X.IdxError = 1112, Tag + ': a second insert of record 1 gives ' + Long2Str(X.IdxError));
  EdKeep(Mode, 'a');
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
        EdKeep(Mode, 'b');
      End;
    End;
  Check(Deleted = EdN, Tag + ': ' + Long2Str(Deleted) + ' deletes done');
  X.SeekFirst;
  Check(X.IdxError = 9999, Tag + ': empty index, SeekFirst gives ' + Long2Str(X.IdxError));
  Take(5);
  Check(X.IdxError = 1110, Tag + ': delete from an empty index gives ' + Long2Str(X.IdxError));
  EdKeep(Mode, 'z');
  For i := 1 to EdN Do
    Begin
    Put(EdSeq[i]);
    EdGone[EdSeq[i]] := False;
    End;
  Check(X.IdxError = 0, Tag + ': refill in order, error ' + Long2Str(X.IdxError));
  EdVerify(X, Tag + ' refilled', EdN);
  EdKeep(Mode, 'c');
  K := EdKeyOf(DB, 7, Mode, V);
  If Mode = 3 Then
    X.DeleteNumKey(V, 7999)
  Else
    X.DeleteKey(K, 7999);
  Check(X.IdxError = 1110, Tag + ': delete of a key that is not there gives ' + Long2Str(X.IdxError));
  X.Done;
  X.Init('TESTNSX_ED');
  X.OpenIdxRead;
  X.SelectTag(1);
  X.InsertKey('X', 5);
  Check(X.IdxError = 1090, Tag + ': insert on a read only index gives ' + Long2Str(X.IdxError));
  X.Done;
  DB.Done;
  End;

{ edit the Harbour made bigsx.nsx (repeated characters, FF bytes, many equal keys):
  take most keys out in random order, put them back in another, and require the original order }
Var
  HeRec: Array[1..6000] of LongInt;
  HeKey: Array[1..6000] of String[60];
  HeGone: Array[1..6000] of Boolean;
  HePos: Array[1..6000] of LongInt;        {index in the original order of each record}

Procedure HeVerify(Var X: NsxIdxObj; Const Tag: String; N, Expect: LongInt);
  Var
    i, Cnt, Bad: LongInt;

  Begin
  X.SeekFirst;
  Cnt := 0;
  Bad := 0;
  i := 1;
  While (X.IdxError = 0) and (Cnt <= N) Do
    Begin
    While (i <= N) and HeGone[i] Do
      Inc(i);
    If i > N Then
      Begin
      Inc(Bad);
      Break;
      End;
    If (X.GetCurrRecord <> HeRec[i]) or (X.GetCurrKeyStr <> HeKey[i]) Then
      Inc(Bad);
    Inc(i);
    Inc(Cnt);
    X.SeekNext;
    End;
  Check((Cnt = Expect) and (X.IdxError = 9999) and (Bad = 0),
        Tag + ': ' + Long2Str(Cnt) + ' keys of ' + Long2Str(Expect) + ', ' + Long2Str(Bad) +
        ' wrong, ended ' + Long2Str(X.IdxError));
  End;

Procedure TestHarbourEdit(Dir: String);
  Var
    X: NsxIdxObj;
    t, i, N, Seed, Gone: LongInt;
    Perm: Array[1..6000] of LongInt;
    Tag: String;

  Procedure Shuffle;
    Var
      a, b, c: LongInt;

    Begin
    For a := 1 to N Do
      Perm[a] := a;
    For a := N downto 2 Do
      Begin
      Seed := (Seed * 1103515245 + 12345) And $7fffffff;
      b := 1 + (Seed Shr 8) Mod a;
      c := Perm[a];
      Perm[a] := Perm[b];
      Perm[b] := c;
      End;
    End;

  Begin
  WriteLn('single keys: editing the Harbour made bigsx.nsx');
  If Not CopyFile(Dir + '/bigsx.nsx', 'TESTNSX_HE.NSX') Then
    Begin
    Check(False, 'copy bigsx.nsx');
    Exit;
    End;
  Seed := 31337;
  X.Init('TESTNSX_HE');
  X.OpenIdx;
  Check(X.IdxError = 0, 'open for update, error ' + Long2Str(X.IdxError));
  If X.IdxError <> 0 Then
    Exit;
  For t := 1 to X.GetNumTags Do
    Begin
    X.SelectTag(t);
    Tag := 'bigsx ' + X.GetTagName(t);
    N := 0;
    X.SeekFirst;
    While (X.IdxError = 0) and (N < 6000) Do
      Begin
      Inc(N);
      HeRec[N] := X.GetCurrRecord;
      HeKey[N] := Copy(X.GetCurrKeyStr, 1, 60);
      X.SeekNext;
      End;
    Check(N = 6000, Tag + ': ' + Long2Str(N) + ' keys read');
    FillChar(HeGone, SizeOf(HeGone), False);
    Shuffle;
    {take out five sixths of the keys}
    Gone := 0;
    For i := 1 to 5000 Do
      Begin
      X.DeleteKey(HeKey[Perm[i]], HeRec[Perm[i]]);
      If X.IdxError <> 0 Then
        Begin
        Check(False, Tag + ': delete ' + Long2Str(Perm[i]) + ' gave error ' + Long2Str(X.IdxError));
        Break;
        End;
      HeGone[Perm[i]] := True;
      Inc(Gone);
      If Gone = 2000 Then
        HeVerify(X, Tag + ' after 2000 deletes', N, N - Gone);
      End;
    HeVerify(X, Tag + ' after ' + Long2Str(Gone) + ' deletes', N, N - Gone);
    If KeepFiles And (t = 1) Then
      If CopyFile('TESTNSX_HE.NSX', 'testnsx_keep_he_thin.NSX') Then;
    {put them back, in another order}
    Shuffle;
    For i := 1 to N Do
      If HeGone[Perm[i]] Then
        Begin
        X.InsertKey(HeKey[Perm[i]], HeRec[Perm[i]]);
        If X.IdxError <> 0 Then
          Begin
          Check(False, Tag + ': insert ' + Long2Str(Perm[i]) + ' gave error ' + Long2Str(X.IdxError));
          Break;
          End;
        HeGone[Perm[i]] := False;
        End;
    HeVerify(X, Tag + ' after putting them back', N, N);
    End;
  X.Done;
  If KeepFiles Then
    If CopyFile('TESTNSX_HE.NSX', 'testnsx_keep_he_end.NSX') Then;
  End;

Function RawByte28(Nm: String): Integer;
  Var
    F: File;
    B: Byte;
    N: Word;

  Begin
  RawByte28 := -1;
  Assign(F, Nm);
  FileMode := fmReadOnly + fmDenyNone;
  Reset(F, 1);
  If IoResult <> 0 Then
    Exit;
  Seek(F, 28);
  BlockRead(F, B, 1, N);
  If (IoResult = 0) and (N = 1) Then
    RawByte28 := B;
  Close(F);
  If IoResult <> 0 Then;
  End;

Procedure TestProductionFlag(Dir: String);
  Var
    DB: DataBase;
    W: NsxIdxObj;

  Begin
  WriteLn('writer: DBF header byte 28 (production index flag)');
  If Not CopyFile(Dir + '/num_nsx.dbf', 'tfn.dbf') Then
    Begin
    Check(False, 'copy num_nsx.dbf');
    Exit;
    End;
  DB.Init('tfn');
  DB.DBOpen;
  DB.SetProductionIndex(False);
  Check(RawByte28('tfn.dbf') = 0, 'flag cleared in the copy');
  W.Init('OTHER');
  W.AddTag('C1', 'c1', '', 0, False);
  W.Build(DB);
  Check((W.IdxError = 0) and Not W.TableFlagged and (RawByte28('tfn.dbf') = 0), 'an NSX with another name leaves the table alone');
  W.Done;
  W.Init('TFN');
  W.AddTag('C1', 'c1', '', 0, False);
  W.Build(DB);
  Check((W.IdxError = 0) and W.TableFlagged, 'the production NSX marks the table, error ' + Long2Str(W.IdxError));
  Check(RawByte28('tfn.dbf') = 1, 'byte 28 in the file is ' + Long2Str(RawByte28('tfn.dbf')));
  W.Done;
  DB.Done;
  DB.Init('tfn');
  DB.DBOpen;
  DB.SetProductionIndex(False);
  DB.Done;
  DB.Init('tfn');
  DB.DBOpenRead;
  W.Init('TFN');
  W.AddTag('C1', 'c1', '', 0, False);
  W.Build(DB);
  Check((W.IdxError = 0) and Not W.TableFlagged and (RawByte28('tfn.dbf') = 0), 'a read only table is not marked, and Build succeeds');
  W.Done;
  DB.Done;
  End;

Procedure TestWriterErrors;
  Var
    DB: DataBase;
    W: NsxIdxObj;

  Begin
  WriteLn('writer: errors');
  DB.Init('testnsx_err');
  DB.AddCharField('NAME', 12);
  DB.AddLogicField('FLAG');
  DB.DBCreate;
  DB.ClearRecord;
  DB.PutField(1, 'abc');
  DB.AppendRecord;
  W.Init('TESTNSX_ERR');
  W.Build(DB);
  Check(W.IdxError = 1173, 'no tags, error ' + Long2Str(W.IdxError));
  W.AddTag('FLAG', 'flag', '', 0, False);
  W.Build(DB);
  Check(W.IdxError = 1190, 'logical key refused, error ' + Long2Str(W.IdxError));
  W.Done;
  W.Init('TESTNSX_ERR');
  W.AddTag('A', 'name', '', 0, False);
  W.AddTag('A', 'name', '', 0, False);
  W.Build(DB);
  Check(W.IdxError = 1174, 'duplicate tag, error ' + Long2Str(W.IdxError));
  W.Done;
  W.Init('TESTNSX_ERR');
  W.AddTag('A', 'nofield', '', 0, False);
  W.Build(DB);
  Check(W.IdxError <> 0, 'unknown field refused');
  W.Done;
  W.Init('TESTNSX_ERR');
  W.AddTag('A', 'name', '', 300, False);
  W.Build(DB);
  Check(W.IdxError = 1172, 'key length 300 refused, error ' + Long2Str(W.IdxError));
  W.Done;
  W.Init('TESTNSX_ERR');
  W.AddTag('A_TAG_NAME_TOO_LONG', 'name', '', 0, False);
  Check(W.IdxError = 1171, 'tag name of 19 characters refused, error ' + Long2Str(W.IdxError));
  W.Done;
  DB.Done;
  End;

Var
  Dir: String;
  X: NsxIdxObj;
  DB: DataBase;
  R1: LongInt;
  Ex1: Boolean;

Begin
  Passed := 0;
  Failed := 0;
  Big := False;
  KeepNo := 0;
  KeepFiles := (ParamCount >= 2) and (ParamStr(2) = 'keep');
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
  X.OpenIdxRead;
  Check(X.IdxError = 0, 'open, error ' + Long2Str(X.IdxError));
  If X.IdxError = 0 Then
    Begin
    Check(X.GetNumTags = 5, 'tags: ' + Long2Str(X.GetNumTags));
    TestTag(X, DB, 'N1', 400, 2);
    Check((X.GetKeyType = 'N') and (X.GetKeyLength = 8) and (X.GetKeyExpr = 'FIELD->N1'), 'N1 header');
    TestTag(X, DB, 'I1', 400, 2);
    TestTag(X, DB, 'D1', 400, 2);
    Check(X.GetKeyType = 'D', 'D1 is a date key');
    TestTag(X, DB, 'C1', 400, 2);
    Check((X.GetKeyType = 'C') and (X.GetKeyLength = 10), 'C1 header');
    TestTag(X, DB, 'NC', 400, 2);
    Check(X.GetKeyExpr = 'Str(FIELD->N1,8,2) + FIELD->C1', 'NC expression: ' + X.GetKeyExpr);
    {a number found by value, and read back}
    X.SelectTag(X.FindTag('N1'));
    X.FindKey(NsxNumKey(-993.25), R1, Ex1);
    Check((X.IdxError = 0) and Ex1 and (R1 = 323) and (Abs(X.GetCurrKeyNum + 993.25) < 0.001), 'FindKey by number');
    X.FindKey(NsxNumKey(0.1), R1, Ex1);
    Check((X.IdxError = 0) and Not Ex1 and (X.GetCurrKeyNum > 0.1), 'number between keys lands on the next one');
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
    X.OpenIdxRead;
    Check(X.IdxError = 0, 'open, error ' + Long2Str(X.IdxError));
    If X.IdxError = 0 Then
      Begin
      Check(X.GetNumTags = 4, 'tags: ' + Long2Str(X.GetNumTags));
      TestTag(X, DB, 'A1', 6000, 3);
      TestTag(X, DB, 'B1', 6000, 2);
      TestTag(X, DB, 'N1', 6000, 2);
      TestTag(X, DB, 'BA', 6000, 3);
      End;
    X.Done;
    DB.Done;
    End;
  TestRebuild(Dir, 'num_nsx');
  If FileExist(Dir + '/bigsx.nsx') Then
    TestRebuild(Dir, 'bigsx');
  TestSizes;
  TestEdit(1);
  TestEdit(2);
  TestEdit(3);
  If FileExist(Dir + '/bigsx.nsx') Then
    TestHarbourEdit(Dir);
  TestProductionFlag(Dir);
  TestWriterErrors;
  WriteLn;
  WriteLn(Passed, ' passed, ', Failed, ' failed');
  If Failed > 0 Then
    Halt(1);
End.
