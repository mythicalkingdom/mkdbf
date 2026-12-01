{ SPDX-License-Identifier: GPL-3.0-or-later }
Program TestMDX;
{$I MKB.Def}

{ TestMDX - check the MKIdxMdx reader.

  Usage: testmdx <folder with engineer.MDX and qaid.MDX> [folder with synth.mdx or -] [keep]
  ('keep' leaves the MDX files MKMDXW wrote as testmdx_keep_N.MDX)

  The two real files come from dBase for Windows; their expected results were
  worked out from the DBFs that go with them.  synth.mdx is made by
  make_test_mdx.py and has branch pages, which the real files lack.
  Exit code: 0 = all passed, 1 = something failed. }

Uses MKIdxMdx, MKDBF, MKString, MKFile;

Type
  PLong = ^LongInt;

Var
  Passed, Failed: LongInt;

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

{Record numbers of the whole tag, first to last, as "3 1 2 ..."}
Function WalkForward(Var X: MdxIdxObj; Var Count: LongInt): String;
  Var
    S: String;

  Begin
  S := '';
  Count := 0;
  X.SeekFirst;
  While ((X.IdxError = 0) and (Count < 100000)) Do
    Begin
    If Count > 0 Then
      S := S + ' ';
    If Length(S) < 200 Then
      S := S + Long2Str(X.GetCurrRecord);
    Inc(Count);
    X.SeekNext;
    End;
  If X.IdxError <> 9999 Then
    S := S + ' ?error ' + Long2Str(X.IdxError);
  WalkForward := S;
  End;

Function WalkBackward(Var X: MdxIdxObj; Var Count: LongInt): String;
  Var
    S: String;

  Begin
  S := '';
  Count := 0;
  X.SeekLast;
  While ((X.IdxError = 0) and (Count < 100000)) Do
    Begin
    If Count > 0 Then
      S := S + ' ';
    If Length(S) < 200 Then
      S := S + Long2Str(X.GetCurrRecord);
    Inc(Count);
    X.SeekPrior;
    End;
  If X.IdxError <> 9999 Then
    S := S + ' ?error ' + Long2Str(X.IdxError);
  WalkBackward := S;
  End;

Function Reverse(S: String): String;
  {reverse a list of numbers separated by blanks}
  Var
    R: String;
    W: String;
    i: Word;

  Begin
  R := '';
  W := '';
  For i := 1 to Length(S) + 1 Do
    If (i > Length(S)) or (S[i] = ' ') Then
      Begin
      If R = '' Then
        R := W
      Else
        R := W + ' ' + R;
      W := '';
      End
    Else
      W := W + S[i];
  Reverse := R;
  End;

Procedure TestEngineer(Dir: String);
  Var
    X: MdxIdxObj;
    Cnt, Rn: LongInt;
    S: String;
    Ex: Boolean;
    i: Word;
    Ok: Boolean;

  Begin
  WriteLn('engineer.MDX (dBase for Windows, 2 tags)');
  X.Init(Dir + '/engineer');
  X.OpenIdxRead;
  Check(X.IdxError = 0, 'open, error ' + Long2Str(X.IdxError));
  If X.IdxError <> 0 Then
    Begin
    X.Done;
    Exit;
    End;
  Check(X.GetNumTags = 2, 'tags: ' + Long2Str(X.GetNumTags));
  Check(X.GetTagName(1) = 'ENGINEER_NO', 'tag 1 is ' + X.GetTagName(1));
  Check(X.GetTagName(2) = 'LASTNAME', 'tag 2 is ' + X.GetTagName(2));
  Check(X.FindTag('lastname') = 2, 'FindTag ignores case');
  Check(X.FindTag('nosuch') = 0, 'FindTag of an unknown tag');

  X.SelectTag(1);
  Check(X.IdxError = 0, 'select tag 1, error ' + Long2Str(X.IdxError));
  Check(X.GetKeyType = '+', 'tag 1 key type ' + X.GetKeyType);
  Check(X.GetKeyLength = 4, 'tag 1 key length ' + Long2Str(X.GetKeyLength));
  Check(X.GetKeyExpr = 'Engineer_No', 'tag 1 expression [' + X.GetKeyExpr + ']');
  Check(X.GetTreeHeight = 1, 'tag 1 height ' + Long2Str(X.GetTreeHeight));
  S := WalkForward(X, Cnt);
  Check(S = '1 2 3 4 5 6', 'tag 1 order: [' + S + ']');
  Check(Cnt = 6, 'tag 1 has ' + Long2Str(Cnt) + ' keys, the deleted record included');
  S := WalkBackward(X, Cnt);
  Check(S = '6 5 4 3 2 1', 'tag 1 backwards: [' + S + ']');
  Ok := True;
  X.SeekFirst;
  For i := 1 to 6 Do
    Begin
    If X.CurrKeyLong <> i Then
      Ok := False;
    X.SeekNext;
    End;
  Check(Ok, 'auto increment keys decode to 1..6');
  X.SeekLast;
  X.SeekNext;
  Check(X.IdxError = 9999, 'SeekNext past the end gives ' + Long2Str(X.IdxError));
  Check(X.GetCurrRecord = 6, 'still on the last key after running off the end');

  X.SelectTag(2);
  Check(X.GetKeyType = 'C', 'tag 2 key type ' + X.GetKeyType);
  Check(X.GetKeyLength = 20, 'tag 2 key length ' + Long2Str(X.GetKeyLength));
  Check(X.GetKeyExpr = 'LastName', 'tag 2 expression [' + X.GetKeyExpr + ']');
  S := WalkForward(X, Cnt);
  Check(S = '3 1 2 4 5 6', 'tag 2 order: [' + S + ']');
  S := WalkBackward(X, Cnt);
  Check(S = '6 5 4 2 1 3', 'tag 2 backwards: [' + S + ']');
  X.FindKey('Kolosky', Rn, Ex);
  Check((Rn = 1) and Ex, 'FindKey Kolosky: record ' + Long2Str(Rn));
  Check(Trim(X.GetCurrKeyStr) = 'Kolosky', 'key at that position [' + X.GetCurrKeyStr + ']');
  X.FindKey('Kz', Rn, Ex);
  Check((Rn = 2) and Not Ex, 'FindKey Kz lands on McGee: record ' + Long2Str(Rn));
  X.FindKey('Smith', Rn, Ex);
  Check((Rn = 4) and Ex, 'FindKey Smith finds the first of two: record ' + Long2Str(Rn));
  X.SeekNext;
  Check(X.GetCurrRecord = 5, 'second Smith is record 5');
  X.FindKey('zzz', Rn, Ex);
  Check((Rn = 0) and (X.IdxError = 9999), 'FindKey past the last key gives record ' + Long2Str(Rn) + ', error ' + Long2Str(X.IdxError));
  X.FindKey('A', Rn, Ex);
  Check((Rn = 3) and Not Ex, 'FindKey before the first key: record ' + Long2Str(Rn));
  X.Done;
  End;

Procedure TestQaid(Dir: String);
  Const
    Imp: Array[1..18] of Integer = (3, 2, 1, 1, 2, 2, 1, 3, 1, 2, 3, 2, 1, 1, 2, 2, 1, 2);
    Eng: Array[1..18] of Integer = (1, 3, 2, 2, 2, 3, 3, 1, 1, 1, 2, 3, 3, 3, 1, 2, 2, 5);
  Var
    X: MdxIdxObj;
    Cnt: LongInt;
    S: String;
    Ok: Boolean;
    Rn: LongInt;
    i: Word;
    t: Word;

  Procedure Walk(Tag: String; Want: String; Typ: Char; KLen: Word);
    Begin
    t := X.FindTag(Tag);
    Check(t > 0, Tag + ': tag not found');
    If t = 0 Then
      Exit;
    X.SelectTag(t);
    Check(X.GetKeyType = Typ, Tag + ': key type ' + X.GetKeyType);
    Check(X.GetKeyLength = KLen, Tag + ': key length ' + Long2Str(X.GetKeyLength));
    S := WalkForward(X, Cnt);
    Check(S = Want, Tag + ': order [' + S + ']');
    Check(Cnt = 18, Tag + ': ' + Long2Str(Cnt) + ' keys');
    S := WalkBackward(X, Cnt);
    Check(S = Reverse(Want), Tag + ': backwards [' + S + ']');
    End;

  Begin
  WriteLn('qaid.MDX (dBase for Windows, 5 tags, numeric / character / auto increment keys)');
  X.Init(Dir + '/qaid');
  X.OpenIdxRead;
  Check(X.IdxError = 0, 'open, error ' + Long2Str(X.IdxError));
  If X.IdxError <> 0 Then
    Begin
    X.Done;
    Exit;
    End;
  Check(X.GetNumTags = 5, 'tags: ' + Long2Str(X.GetNumTags));
  Check(X.GetTagName(1) = 'IMPORTANCE_ENGINEER', 'tag 1 is ' + X.GetTagName(1));
  Check(X.GetTagName(5) = 'ENGINEER_IMPORTANCE', 'tag 5 is ' + X.GetTagName(5));
  Walk('IMPORTANCE_ENGINEER', '9 3 4 17 7 13 14 10 15 5 16 2 6 12 18 1 8 11', 'C', 20);
  Check(X.GetKeyExpr = 'STR(Importance)+STR(Engineer_No)', 'expression [' + X.GetKeyExpr + ']');
  Walk('ENGINEER_IMPORTANCE', '9 10 15 1 8 3 4 17 5 16 11 7 13 14 2 6 12 18', 'C', 20);
  Walk('IMPORTANCE', '3 4 7 9 13 14 17 2 5 6 10 12 15 16 18 1 8 11', 'N', 12);
  Ok := True;
  X.SeekFirst;
  For i := 1 to 18 Do
    Begin
    Rn := X.GetCurrRecord;
    If X.GetCurrKeyNum <> Imp[Rn] Then
      Ok := False;
    X.SeekNext;
    End;
  Check(Ok, 'IMPORTANCE packed decimal keys decode to the field values');
  Walk('ENGINEER_NO', '1 8 9 10 15 3 4 5 11 16 17 2 6 7 12 13 14 18', 'N', 12);
  Ok := True;
  X.SeekFirst;
  For i := 1 to 18 Do
    Begin
    Rn := X.GetCurrRecord;
    If X.GetCurrKeyNum <> Eng[Rn] Then
      Ok := False;
    X.SeekNext;
    End;
  Check(Ok, 'ENGINEER_NO packed decimal keys decode (1, 2, 3 and 5)');
  Walk('QAID_NO', '1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18', '+', 4);
  X.SeekFirst;
  Ok := True;
  For i := 1 to 18 Do
    Begin
    If X.CurrKeyLong <> i Then
      Ok := False;
    X.SeekNext;
    End;
  Check(Ok, 'QAID_NO keys decode to 1..18');
  X.SelectTag(X.FindTag('QAID_NO'));
  X.FindKey(Chr($80) + Chr(0) + Chr(0) + Chr(7), Rn, Ok);
  Check((Rn = 7) and Ok, 'FindKey on raw auto increment bytes: record ' + Long2Str(Rn));
  X.Done;
  End;

{synth.mdx: tags NAME (6000 keys), ID (6000), BIG (3000), several levels}
Procedure TestSynth(Dir: String);
  Const
    Counts: Array[1..3] of LongInt = (6000, 6000, 3000);
  Var
    X: MdxIdxObj;
    t: Word;
    i, Cnt, Rn, Prev, Bad, Back: LongInt;
    PrevKey, K: String;
    Sorted, Ex: Boolean;
    Seen: Array[1..6000] of Byte;
    Keys: Array[1..6000] of String[30];

  Begin
  WriteLn('synth.mdx (branch pages, made by make_test_mdx.py)');
  X.Init(Dir + '/synth');
  X.OpenIdxRead;
  Check(X.IdxError = 0, 'open, error ' + Long2Str(X.IdxError));
  If X.IdxError <> 0 Then
    Begin
    X.Done;
    Exit;
    End;
  Check(X.GetNumTags = 3, 'tags: ' + Long2Str(X.GetNumTags));
  For t := 1 to 3 Do
    Begin
    X.SelectTag(t);
    Check(X.IdxError = 0, X.GetTagName(t) + ': select error ' + Long2Str(X.IdxError));
    Check(X.GetTreeHeight >= 2, X.GetTagName(t) + ': height ' + Long2Str(X.GetTreeHeight));
    FillChar(Seen, SizeOf(Seen), 0);
    Cnt := 0;
    Bad := 0;
    Sorted := True;
    PrevKey := '';
    X.SeekFirst;
    While ((X.IdxError = 0) and (Cnt <= Counts[t] + 5)) Do
      Begin
      Rn := X.GetCurrRecord;
      K := X.GetCurrKeyStr;
      If (Rn >= 1) and (Rn <= Counts[t]) Then
        Inc(Seen[Rn])
      Else
        Inc(Bad);
      If Cnt > 0 Then
        Begin
        If K < PrevKey Then
          Sorted := False;
        If (K = PrevKey) and (t <> 2) and (Rn < Prev) Then
          Sorted := False;                    {equal keys stay in record order}
        End;
      If (t = 2) and (X.CurrKeyLong <> Rn) Then
        Inc(Bad);
      Keys[(Cnt Mod 6000) + 1] := Copy(K, 1, 30);
      PrevKey := K;
      Prev := Rn;
      Inc(Cnt);
      X.SeekNext;
      End;
    Check(X.IdxError = 9999, X.GetTagName(t) + ': walk ended with error ' + Long2Str(X.IdxError));
    Check(Cnt = Counts[t], X.GetTagName(t) + ': walked ' + Long2Str(Cnt) + ', expected ' + Long2Str(Counts[t]));
    Check(Sorted, X.GetTagName(t) + ': keys out of order');
    Check(Bad = 0, X.GetTagName(t) + ': ' + Long2Str(Bad) + ' bad entries');
    Bad := 0;
    For i := 1 to Counts[t] Do
      If Seen[i] <> 1 Then
        Inc(Bad);
    Check(Bad = 0, X.GetTagName(t) + ': ' + Long2Str(Bad) + ' records missing or repeated');

    {backwards is the same list reversed}
    Back := 0;
    X.SeekLast;
    While ((X.IdxError = 0) and (Back < Counts[t] + 5)) Do
      Begin
      Inc(Back);
      X.SeekPrior;
      End;
    Check((Back = Counts[t]) and (X.IdxError = 9999),
          X.GetTagName(t) + ': backwards walk saw ' + Long2Str(Back) + ', error ' + Long2Str(X.IdxError));

    {look up keys spread over the tag}
    If t <> 2 Then
      Begin
      Bad := 0;
      For i := 1 to 40 Do
        Begin
        X.SeekFirst;
        Rn := (i * 149) Mod Counts[t];
        While Rn > 0 Do
          Begin
          If Rn > 200 Then
            Begin
            Dec(Rn, 200);
            For Cnt := 1 to 200 Do
              X.SeekNext;
            End
          Else
            Begin
            Dec(Rn);
            X.SeekNext;
            End;
          End;
        K := X.GetCurrKeyStr;
        Prev := X.GetCurrRecord;
        {the first record with this key is at or before here}
        X.FindKey(K, Rn, Ex);
        If Not (Ex and (X.GetCurrKeyStr = K) and (Rn <= Prev)) Then
          Inc(Bad);
        End;
      Check(Bad = 0, X.GetTagName(t) + ': ' + Long2Str(Bad) + ' of 40 lookups missed');
      End;
    End;
  {the numeric ID tag: look a few up by raw bytes}
  X.SelectTag(2);
  Bad := 0;
  For i := 1 to 30 Do
    Begin
    Rn := (i * 197) Mod 6000 + 1;
    K := Chr(((Rn Xor LongInt($80000000)) Shr 24) And $ff) + Chr(((Rn Xor LongInt($80000000)) Shr 16) And $ff) +
         Chr(((Rn Xor LongInt($80000000)) Shr 8) And $ff) + Chr((Rn Xor LongInt($80000000)) And $ff);
    X.FindKey(K, Prev, Ex);
    If Not (Ex and (Prev = Rn)) Then
      Inc(Bad);
    End;
  Check(Bad = 0, 'ID: ' + Long2Str(Bad) + ' of 30 lookups missed');
  X.FindKey(Chr($FF) + Chr($FF) + Chr($FF) + Chr($FF), Prev, Ex);
  Check((Prev = 0) and (X.IdxError = 9999), 'ID: lookup beyond the last key gives ' + Long2Str(Prev) + ', error ' + Long2Str(X.IdxError));
  X.Done;
  End;

{Read each tag of the real files back and compare every key with what the DBF
 itself holds for that record}
Procedure TestAgainstDBF(Dir, Name: String);
  Var
    X: MdxIdxObj;
    DB: DataBase;
    t, f, Fld: Word;
    Expr, Want, Got: String;
    Cnt, Bad, Rn: LongInt;
    TagOk: Boolean;

  Function FieldNo(Nm: String): Word;
    Var
      j: Word;
      A, B: String;

    Begin
    FieldNo := 0;
    A := Upper(Nm);
    For j := 1 to DB.DB^.NumFields Do
      Begin
      B := Upper(DB.FieldName(j));
      If B = A Then
        FieldNo := j;
      End;
    End;

  Function Num(Nm: String): String;
    {STR(field): the number right-justified in 10 characters}
    Begin
    Num := PadLeft(Trim(DB.GetField(FieldNo(Nm))), ' ', 10);
    End;

  Begin
  WriteLn('keys in ', Name, '.MDX compared with the records in ', Name, '.dbf');
  DB.Init(Dir + '/' + Name);
  DB.DBOpenRead;
  Check(DB.DBError = 0, Name + ': DBF open, error ' + Long2Str(DB.DBError));
  X.Init(Dir + '/' + Name);
  X.OpenIdxRead;
  Check(X.IdxError = 0, Name + ': MDX open, error ' + Long2Str(X.IdxError));
  If (DB.DBError = 0) and (X.IdxError = 0) Then
    For t := 1 to X.GetNumTags Do
      Begin
      X.SelectTag(t);
      Expr := X.GetKeyExpr;
      Fld := FieldNo(Expr);
      Cnt := 0;
      Bad := 0;
      TagOk := False;
      X.SeekFirst;
      While ((X.IdxError = 0) and (Cnt < 1000)) Do
        Begin
        Rn := X.GetCurrRecord;
        DB.GetRecord(Rn);
        Got := X.GetCurrKeyStr;
        If Fld > 0 Then
          Begin
          TagOk := True;
          Case X.GetKeyType of
            '+': If X.CurrKeyLong <> DB.GetAutoIncField(Fld) Then Inc(Bad);
            'N': If X.GetCurrKeyNum <> DB.GetNumField(Fld) Then Inc(Bad);
            'C': If Trim(Got) <> Trim(DB.GetField(Fld)) Then Inc(Bad);
            Else Inc(Bad);
            End;
          End
        Else
          Begin
          Want := '';
          If Upper(Expr) = 'STR(IMPORTANCE)+STR(ENGINEER_NO)' Then
            Want := Num('Importance') + Num('Engineer_No')
          Else
            If Upper(Expr) = 'STR(ENGINEER_NO)+STR(IMPORTANCE)' Then
              Want := Num('Engineer_No') + Num('Importance');
          If Want <> '' Then
            Begin
            TagOk := True;
            If Got <> Want Then
              Inc(Bad);
            End;
          End;
        Inc(Cnt);
        X.SeekNext;
        End;
      Check(X.IdxError = 9999, X.GetTagName(t) + ': walk ended with ' + Long2Str(X.IdxError));
      Check(TagOk, X.GetTagName(t) + ': expression [' + Expr + '] not understood by the test');
      Check(Cnt = DB.NumberOfRecords, X.GetTagName(t) + ': ' + Long2Str(Cnt) + ' keys for ' +
            Long2Str(DB.NumberOfRecords) + ' records');
      Check(Bad = 0, X.GetTagName(t) + ': ' + Long2Str(Bad) + ' keys differ from the record');
      End;
  X.Done;
  DB.Done;
  End;

{ ---- the writer ---- }

Var
  Keep: Boolean;
  KeepNo: LongInt;

Procedure KeepFile(Name: String);
  Begin
  If Keep Then
    Begin
    Inc(KeepNo);
    If CopyFile(Name, 'testmdx_keep_' + Long2Str(KeepNo) + '.MDX') Then;
    End;
  End;

Procedure EraseFile_(Name: String);
  Var
    F: File;
    i: Integer;

  Begin
  If FileExist(Name) Then
    Begin
    Assign(F, Name);
    Erase(F);
    i := IoResult;
    End;
  End;

{engineer.MDX rebuilt from engineer.dbf must be the same file but for dates}
Procedure TestWriteEngineer(Dir: String);
  Var
    DB: DataBase;
    W: MdxIdxObj;
    F, G: File;
    A, B: Array[0..7167] of Byte;
    Diff, i, First: LongInt;
    Skip: Array[0..7167] of Boolean;
    N, Blk: LongInt;

  Begin
  WriteLn('writer: engineer.MDX rebuilt from engineer.dbf');
  DB.Init(Dir + '/engineer');
  DB.DBOpenRead;
  Check(DB.DBError = 0, 'DBF open, error ' + Long2Str(DB.DBError));
  W.Init('ENGINEER');
  W.AddTag('ENGINEER_NO', 'Engineer_No', '', 0, False);
  W.AddTag('LASTNAME', 'LastName', '', 0, False);
  W.Build(DB);
  Check(W.IdxError = 0, 'Build, error ' + Long2Str(W.IdxError));
  W.Done;
  DB.Done;
  Assign(F, Dir + '/engineer.MDX');
  Reset(F, 1);
  Check(FileSize(F) = 7168, 'original is 7168 bytes');
  BlockRead(F, A, 7168);
  Close(F);
  Assign(G, 'ENGINEER.MDX');
  Reset(G, 1);
  Check(FileSize(G) = 7168, 'written file is ' + Long2Str(FileSize(G)) + ' bytes, expected 7168');
  If FileSize(G) = 7168 Then
    Begin
    BlockRead(G, B, 7168);
    FillChar(Skip, SizeOf(Skip), False);
    For i := 1 to 3 Do
      Skip[i] := True;                         {creation date}
    For i := 44 to 46 Do
      Skip[i] := True;                         {update date}
    For N := 0 to 1 Do                         {date in each tag header}
      Begin
      Blk := PLong(@A[555 + N * 43])^;
      For i := 257 to 259 Do
        Skip[Blk * 512 + i] := True;
      End;
    Diff := 0;
    First := -1;
    For i := 0 to 7167 Do
      If (A[i] <> B[i]) and Not Skip[i] Then
        Begin
        Inc(Diff);
        If First < 0 Then
          First := i;
        End;
    Check(Diff = 0, Long2Str(Diff) + ' bytes differ from engineer.MDX, first at ' + Long2Str(First));
    End;
  Close(G);
  KeepFile('ENGINEER.MDX');
  EraseFile_('ENGINEER.MDX');
  End;

{the character and auto increment tags of qaid.MDX, rebuilt, hold the same keys}
Procedure TestWriteQaid(Dir: String);
  Var
    DB: DataBase;
    W: MdxIdxObj;
    Orig, Mine: MdxIdxObj;
    t, ot: Word;
    Cnt, Mism: LongInt;
    Names: Array[1..3] of String[24];
    Exprs: Array[1..3] of String[40];

  Begin
  WriteLn('writer: qaid.MDX tags rebuilt from qaid.dbf');
  Names[1] := 'IMPORTANCE_ENGINEER';
  Exprs[1] := 'STR(Importance)+STR(Engineer_No)';
  Names[2] := 'QAID_NO';
  Exprs[2] := 'QAID_No';
  Names[3] := 'ENGINEER_IMPORTANCE';
  Exprs[3] := 'STR(Engineer_No)+STR(Importance)';
  DB.Init(Dir + '/qaid');
  DB.DBOpenRead;
  W.Init('QAID');
  For t := 1 to 3 Do
    W.AddTag(Names[t], Exprs[t], '', 0, False);
  W.Build(DB);
  Check(W.IdxError = 0, 'Build, error ' + Long2Str(W.IdxError));
  W.Done;
  Orig.Init(Dir + '/qaid');
  Orig.OpenIdxRead;
  Mine.Init('QAID');
  Mine.OpenIdxRead;
  Check((Orig.IdxError = 0) and (Mine.IdxError = 0), 'open both');
  If (Orig.IdxError = 0) and (Mine.IdxError = 0) Then
    Begin
    Check(Mine.GetNumTags = 3, 'tags written: ' + Long2Str(Mine.GetNumTags));
    For t := 1 to 3 Do
      Begin
      ot := Orig.FindTag(Names[t]);
      Orig.SelectTag(ot);
      Mine.SelectTag(Mine.FindTag(Names[t]));
      Check((Mine.GetKeyType = Orig.GetKeyType) and (Mine.GetKeyLength = Orig.GetKeyLength) and
            (Mine.GetKeyExpr = Orig.GetKeyExpr) and (Mine.KeyFormat = Orig.KeyFormat),
            Names[t] + ': type, length, expression and format match');
      Cnt := 0;
      Mism := 0;
      Orig.SeekFirst;
      Mine.SeekFirst;
      While (Orig.IdxError = 0) and (Mine.IdxError = 0) Do
        Begin
        If (Orig.GetCurrRecord <> Mine.GetCurrRecord) or (Orig.GetCurrKeyStr <> Mine.GetCurrKeyStr) Then
          Inc(Mism);
        Inc(Cnt);
        Orig.SeekNext;
        Mine.SeekNext;
        End;
      Check((Orig.IdxError = 9999) and (Mine.IdxError = 9999), Names[t] + ': both walks end normally');
      Check((Cnt = 18) and (Mism = 0), Names[t] + ': ' + Long2Str(Cnt) + ' keys, ' + Long2Str(Mism) + ' differ');
      End;
    End;
  Mine.Done;
  Orig.Done;
  KeepFile('QAID.MDX');
  EraseFile_('QAID.MDX');
  {a numeric tag is refused}
  W.Init('QAID');
  W.AddTag('IMPORTANCE', 'Importance', '', 0, False);
  W.Build(DB);
  Check(W.IdxError = 1190, 'numeric key refused: ' + Long2Str(W.IdxError));
  W.Done;
  EraseFile_('QAID.MDX');
  DB.Done;
  End;

{a table made here, big enough for several levels}
Procedure TestWriteBig;
  Var
    DB: DataBase;
    W: MdxIdxObj;
    X: MdxIdxObj;
    i, Cnt, Bad, Rn, Prev, Seed: LongInt;
    K, PK: String;
    t, j: Word;
    Sorted, Ex: Boolean;
    Seen: Array[1..3000] of Byte;
    Keys: Array[1..3000] of String[30];

  Begin
  WriteLn('writer: a 3000 record table, two tags, several levels');
  Seed := 4711;
  DB.Init('testmdx_tbl');
  DB.AddCharField('NAME', 12);
  DB.AddCharField('BIG', 30);
  DB.DBCreate;
  For i := 1 to 3000 Do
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
  Check(DB.DBError = 0, 'table written, error ' + Long2Str(DB.DBError));
  W.Init('TESTMDX_BIG');
  W.AddTag('NAME', 'name', '', 0, False);
  W.AddTag('BIG', 'big', '', 0, False);
  W.Build(DB);
  Check(W.IdxError = 0, 'Build, error ' + Long2Str(W.IdxError));
  W.Done;
  X.Init('TESTMDX_BIG');
  X.OpenIdxRead;
  Check(X.IdxError = 0, 'open, error ' + Long2Str(X.IdxError));
  If X.IdxError = 0 Then
    For t := 1 to 2 Do
      Begin
      X.SelectTag(t);
      Check(X.IdxError = 0, X.GetTagName(t) + ': select, error ' + Long2Str(X.IdxError));
      Check(X.GetTreeHeight >= 2, X.GetTagName(t) + ': tree is ' + Long2Str(X.GetTreeHeight) + ' levels');
      FillChar(Seen, SizeOf(Seen), 0);
      Cnt := 0;
      Bad := 0;
      Sorted := True;
      PK := '';
      Prev := 0;
      X.SeekFirst;
      While (X.IdxError = 0) and (Cnt <= 3005) Do
        Begin
        Rn := X.GetCurrRecord;
        K := X.GetCurrKeyStr;
        If (Rn >= 1) and (Rn <= 3000) Then
          Begin
          Inc(Seen[Rn]);
          DB.GetRecord(Rn);
          If K <> DB.GetField(t) Then
            Inc(Bad);
          If Cnt < 3000 Then
            Keys[Cnt + 1] := Copy(K, 1, 30);
          End
        Else
          Inc(Bad);
        If (Cnt > 0) and (K < PK) Then
          Sorted := False;
        If (Cnt > 0) and (K = PK) and (Rn < Prev) Then
          Sorted := False;
        PK := K;
        Prev := Rn;
        Inc(Cnt);
        X.SeekNext;
        End;
      Check(X.IdxError = 9999, X.GetTagName(t) + ': walk ended with ' + Long2Str(X.IdxError));
      Check(Cnt = 3000, X.GetTagName(t) + ': ' + Long2Str(Cnt) + ' keys');
      Check(Sorted, X.GetTagName(t) + ': keys out of order');
      Check(Bad = 0, X.GetTagName(t) + ': ' + Long2Str(Bad) + ' keys differ from their records');
      Bad := 0;
      For i := 1 to 3000 Do
        If Seen[i] <> 1 Then
          Inc(Bad);
      Check(Bad = 0, X.GetTagName(t) + ': ' + Long2Str(Bad) + ' records missing or repeated');
      Bad := 0;
      For i := 1 to 50 Do
        Begin
        K := Keys[(i * 59) Mod 3000 + 1];
        X.FindKey(K, Rn, Ex);
        If Not Ex Then
          Inc(Bad);
        End;
      Check(Bad = 0, X.GetTagName(t) + ': ' + Long2Str(Bad) + ' of 50 lookups missed');
      Cnt := 0;
      X.SeekLast;
      While (X.IdxError = 0) and (Cnt <= 3005) Do
        Begin
        Inc(Cnt);
        X.SeekPrior;
        End;
      Check((Cnt = 3000) and (X.IdxError = 9999), X.GetTagName(t) + ': backwards walk saw ' + Long2Str(Cnt));
      End;
  X.Done;
  KeepFile('TESTMDX_BIG.MDX');
  DB.Done;
  EraseFile_('TESTMDX_BIG.MDX');
  EraseFile_('testmdx_tbl.DBF');
  EraseFile_('testmdx_tbl.dbf');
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
  DB.Done;
  End;

Procedure EdVerify(Var X: MdxIdxObj; Const Tag: String; Expect: LongInt);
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
  If Keep Then
    If CopyFile('TESTMDX_ED.MDX', 'testmdx_keep_ed' + Long2Str(Mode) + Tag + '.MDX') Then;
  End;

Procedure TestEdit(Mode: Word);
  Var
    DB, One: DataBase;
    W: MdxIdxObj;
    X, Full: MdxIdxObj;
    Tag, Expr: String;
    Perm: Array[1..EdN] of LongInt;
    i, Seed, Deleted: LongInt;
    K: String;

  Procedure Put(Rc: LongInt);
    Begin
    DB.GetRecord(Rc);
    X.InsertKey(DB.GetField(Mode), Rc);
    End;

  Procedure Take(Rc: LongInt);
    Begin
    DB.GetRecord(Rc);
    X.DeleteKey(DB.GetField(Mode), Rc);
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
  If Mode = 1 Then
    Begin
    Tag := 'NAME';
    Expr := 'name';
    End
  Else
    Begin
    Tag := 'BIG';
    Expr := 'big';
    End;
  Tag := 'edit ' + Tag;
  WriteLn('single keys: ', Tag, ' on a table of ', EdN, ' records');
  Seed := 99 + Mode;
  EdMakeTable('testmdx_ed', EdN);
  EdMakeTable('testmdx_one', 1);
  DB.Init('testmdx_ed');
  DB.DBOpenRead;
  W.Init('TESTMDX_FULL');
  W.AddTag('T', Expr, '', 0, False);
  W.Build(DB);
  Check(W.IdxError = 0, Tag + ': full build, error ' + Long2Str(W.IdxError));
  W.Done;
  Full.Init('TESTMDX_FULL');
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
  One.Init('testmdx_one');
  One.DBOpenRead;
  W.Init('TESTMDX_ED');
  W.AddTag('T', Expr, '', 0, False);
  W.Build(One);
  Check(W.IdxError = 0, Tag + ': one record build, error ' + Long2Str(W.IdxError));
  W.Done;
  One.Done;
  X.Init('TESTMDX_ED');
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
    DB.GetRecord(EdSeq[i]);
    X.InsertKey(DB.GetField(Mode), EdSeq[i]);
    EdGone[EdSeq[i]] := False;
    End;
  Check(X.IdxError = 0, Tag + ': refill in order, error ' + Long2Str(X.IdxError));
  EdVerify(X, Tag + ' refilled', EdN);
  EdKeep(Mode, 'c');
  X.DeleteKey('NOSUCHKEY', 7999);
  Check(X.IdxError = 1110, Tag + ': delete of a key that is not there gives ' + Long2Str(X.IdxError));
  X.Done;
  X.Init('TESTMDX_ED');
  X.OpenIdxRead;
  X.SelectTag(1);
  X.InsertKey('X', 5);
  Check(X.IdxError = 1090, Tag + ': insert on a read only index gives ' + Long2Str(X.IdxError));
  X.Done;
  DB.Done;
  End;

{every tag of a real dBase file: take all keys out in random order, put them back in another
 order, and require the original walk}
{are two files the same, byte for byte?}
Function SameFile(A, B: String): Boolean;
  Var
    FA, FB: File;
    BufA, BufB: Array[0..4095] of Byte;
    NA, NB: Word;
    Ok: Boolean;

  Begin
  Ok := True;
  Assign(FA, A);
  Assign(FB, B);
  FileMode := fmReadOnly;
  Reset(FA, 1);
  If IoResult <> 0 Then
    Begin
    SameFile := False;
    Exit;
    End;
  Reset(FB, 1);
  If IoResult <> 0 Then
    Begin
    Close(FA);
    SameFile := False;
    Exit;
    End;
  If FileSize(FA) <> FileSize(FB) Then
    Ok := False;
  While Ok and Not Eof(FA) Do
    Begin
    BlockRead(FA, BufA, SizeOf(BufA), NA);
    BlockRead(FB, BufB, SizeOf(BufB), NB);
    If (NA <> NB) or (CompareByte(BufA, BufB, NA) <> 0) Then
      Ok := False;
    End;
  Close(FA);
  Close(FB);
  SameFile := Ok;
  End;

Procedure TestRealEdit(Dir, Name: String);
  Var
    X: MdxIdxObj;
    t, i, N, Seed: LongInt;
    Rec: Array[1..3000] of LongInt;
    Key: Array[1..3000] of String[40];
    Perm: Array[1..3000] of LongInt;
    Tag: String;
    Same: Boolean;
    Cnt: LongInt;

  Procedure Shuffle;
    Var
      a2, b2, c2: LongInt;

    Begin
    For a2 := 1 to N Do
      Perm[a2] := a2;
    For a2 := N downto 2 Do
      Begin
      Seed := (Seed * 1103515245 + 12345) And $7fffffff;
      b2 := 1 + (Seed Shr 8) Mod a2;
      c2 := Perm[a2];
      Perm[a2] := Perm[b2];
      Perm[b2] := c2;
      End;
    End;

  Begin
  WriteLn('single keys: editing a copy of the dBase made ', Name, '.MDX');
  If Not CopyFile(Dir + '/' + Name + '.MDX', 'TESTMDX_REAL.MDX') Then
    Begin
    Check(False, 'copy ' + Name + '.MDX');
    Exit;
    End;
  Seed := 777;
  X.Init('TESTMDX_REAL');
  X.OpenIdx;
  Check(X.IdxError = 0, Name + ': open for update, error ' + Long2Str(X.IdxError));
  If X.IdxError <> 0 Then
    Exit;
  For t := 1 to X.GetNumTags Do
    Begin
    X.SelectTag(t);
    If X.IdxError <> 0 Then
      Continue;
    Tag := Name + ' ' + X.GetTagName(t) + ' (' + X.GetKeyType + ')';
    N := 0;
    X.SeekFirst;
    While (X.IdxError = 0) and (N < 3000) Do
      Begin
      Inc(N);
      Rec[N] := X.GetCurrRecord;
      Key[N] := Copy(X.GetCurrKeyStr, 1, 40);
      X.SeekNext;
      End;
    {the keys as raw bytes: Key holds at most 40, enough for these tags}
    Shuffle;
    For i := 1 to N Do
      Begin
      X.DeleteKey(Key[Perm[i]], Rec[Perm[i]]);
      If X.IdxError <> 0 Then
        Break;
      End;
    Check(X.IdxError = 0, Tag + ': deleting ' + Long2Str(N) + ' keys, error ' + Long2Str(X.IdxError));
    X.SeekFirst;
    Check(X.IdxError = 9999, Tag + ': empty after the deletes, SeekFirst gives ' + Long2Str(X.IdxError));
    Shuffle;
    For i := 1 to N Do
      Begin
      X.InsertKey(Key[Perm[i]], Rec[Perm[i]]);
      If X.IdxError <> 0 Then
        Break;
      End;
    Check(X.IdxError = 0, Tag + ': inserting ' + Long2Str(N) + ' keys, error ' + Long2Str(X.IdxError));
    Same := True;
    Cnt := 0;
    X.SeekFirst;
    While (X.IdxError = 0) and (Cnt < N) Do
      Begin
      Inc(Cnt);
      If (X.GetCurrRecord <> Rec[Cnt]) or (Copy(X.GetCurrKeyStr, 1, 40) <> Key[Cnt]) Then
        Same := False;
      X.SeekNext;
      End;
    Check(Same and (Cnt = N) and (X.IdxError = 9999), Tag + ': back to the original order, ' + Long2Str(Cnt) + ' keys');
    End;
  X.Done;
  {a one page tree, emptied and refilled in another order, is the file dBase made}
  Check(SameFile(Dir + '/' + Name + '.MDX', 'TESTMDX_REAL.MDX'), Name + '.MDX: identical to the original, byte for byte');
  If Keep Then
    If CopyFile('TESTMDX_REAL.MDX', 'testmdx_keep_ed' + Name + '.MDX') Then;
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
    W: MdxIdxObj;

  Begin
  WriteLn('writer: DBF header byte 28 (production index flag)');
  If Not CopyFile(Dir + '/engineer.dbf', 'tfm.dbf') Then
    Begin
    Check(False, 'copy engineer.dbf');
    Exit;
    End;
  DB.Init('tfm');
  DB.DBOpen;
  DB.SetProductionIndex(False);
  Check(RawByte28('tfm.dbf') = 0, 'flag cleared in the copy');
  {an index with another name does not mark the table}
  W.Init('OTHER');
  W.AddTag('LAST', 'lastname', '', 0, False);
  W.Build(DB);
  Check((W.IdxError = 0) and Not W.TableFlagged and (RawByte28('tfm.dbf') = 0), 'an MDX with another name leaves the table alone');
  W.Done;
  {the table's own name: production index}
  W.Init('TFM');
  W.AddTag('LAST', 'lastname', '', 0, False);
  W.Build(DB);
  Check((W.IdxError = 0) and W.TableFlagged, 'the production MDX marks the table, error ' + Long2Str(W.IdxError));
  Check(RawByte28('tfm.dbf') = 1, 'byte 28 in the file is ' + Long2Str(RawByte28('tfm.dbf')));
  W.Done;
  DB.Done;
  {a table opened read only cannot be marked, and that is no error}
  DB.Init('tfm');
  DB.DBOpen;
  DB.SetProductionIndex(False);
  DB.Done;
  DB.Init('tfm');
  DB.DBOpenRead;
  W.Init('TFM');
  W.AddTag('LAST', 'lastname', '', 0, False);
  W.Build(DB);
  Check((W.IdxError = 0) and Not W.TableFlagged and (RawByte28('tfm.dbf') = 0), 'a read only table is not marked, and Build succeeds');
  W.Done;
  DB.Done;
  End;

Procedure TestWriterErrors;
  Var
    DB: DataBase;
    W: MdxIdxObj;

  Begin
  WriteLn('writer: error handling');
  DB.Init('testmdx_tbl2');
  DB.AddCharField('NAME', 10);
  DB.AddNumField('N', 5, 0);
  DB.DBCreate;
  DB.ClearRecord;
  DB.PutField(1, 'ABC');
  DB.PutField(2, '    7');
  DB.AppendRecord;
  W.Init('TESTMDX_ERR');
  W.AddTag('BADNUM', 'N', '', 0, False);
  W.Build(DB);
  Check(W.IdxError = 1190, 'a numeric key gives ' + Long2Str(W.IdxError));
  W.Done;
  W.Init('TESTMDX_ERR');
  W.AddTag('BADEXPR', 'NOSUCHFIELD', '', 0, False);
  W.Build(DB);
  Check(W.IdxError = 1301, 'unknown field gives ' + Long2Str(W.IdxError));
  W.Done;
  W.Init('TESTMDX_ERR');
  W.AddTag('A', 'name', '', 0, False);
  W.AddTag('A', 'name', '', 0, False);
  W.Build(DB);
  Check(W.IdxError = 1174, 'two tags with one name give ' + Long2Str(W.IdxError));
  W.Done;
  W.Init('TESTMDX_ERR');
  W.Build(DB);
  Check(W.IdxError = 1173, 'no tags give ' + Long2Str(W.IdxError));
  W.Done;
  DB.Done;
  EraseFile_('TESTMDX_ERR.MDX');
  EraseFile_('testmdx_tbl2.DBF');
  EraseFile_('testmdx_tbl2.dbf');
  End;

Procedure TestErrors(Dir: String);
  Var
    X: MdxIdxObj;
    F: File;
    i: Integer;

  Begin
  WriteLn('error handling');
  X.Init('testmdx_none');
  X.OpenIdxRead;
  Check(X.IdxError = 2, 'missing file gives ' + Long2Str(X.IdxError));
  X.Done;
  If CopyFile(Dir + '/engineer.dbf', 'testmdx_junk.mdx') Then
    Begin
    X.Init('testmdx_junk');
    X.OpenIdxRead;
    Check(X.IdxError <> 0, 'a DBF is not an MDX file: error ' + Long2Str(X.IdxError));
    X.Done;
    Assign(F, 'testmdx_junk.mdx');
    Erase(F);
    i := IoResult;
    End;
  X.Init(Dir + '/engineer');
  X.OpenIdxRead;
  X.SeekFirst;
  Check(X.IdxError = 1140, 'SeekFirst before SelectTag gives ' + Long2Str(X.IdxError));
  X.SelectTag(0);
  Check(X.IdxError = 1140, 'SelectTag(0) gives ' + Long2Str(X.IdxError));
  X.SelectTag(3);
  Check(X.IdxError = 1140, 'SelectTag(3) of 2 gives ' + Long2Str(X.IdxError));
  X.SelectTag(1);
  Check(X.GetCurrRecord = 0, 'CurrRecord when not positioned');
  Check(X.IdxError = 1020, 'not positioned gives ' + Long2Str(X.IdxError));
  X.Done;
  End;

Var
  RealDir, SynthDir: String;

Begin
  RealDir := 'private-samples/Data';
  SynthDir := '';
  If ParamCount > 0 Then
    RealDir := ParamStr(1);
  If ParamCount > 1 Then
    SynthDir := ParamStr(2);
  Keep := (ParamCount > 2) and (ParamStr(3) = 'keep');
  KeepNo := 0;
  Passed := 0;
  Failed := 0;
  TestEngineer(RealDir);
  TestQaid(RealDir);
  TestAgainstDBF(RealDir, 'engineer');
  TestAgainstDBF(RealDir, 'qaid');
  If (SynthDir <> '') and (SynthDir <> '-') Then
    TestSynth(SynthDir);
  TestWriteEngineer(RealDir);
  TestWriteQaid(RealDir);
  TestWriteBig;
  TestEdit(1);
  TestEdit(2);
  TestRealEdit(RealDir, 'qaid');
  TestRealEdit(RealDir, 'engineer');
  TestProductionFlag(RealDir);
  TestWriterErrors;
  TestErrors(RealDir);
  WriteLn(Passed, ' passed, ', Failed, ' failed');
  If Failed > 0 Then
    Halt(1);
End.
