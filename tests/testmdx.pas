{ SPDX-License-Identifier: GPL-3.0-or-later }
Program TestMDX;
{$I MKB.Def}

{ TestMDX - check the MKMDX reader.

  Usage: testmdx <folder with engineer.MDX and qaid.MDX> [folder with synth.mdx]

  The two real files come from dBase for Windows; their expected results were
  worked out from the DBFs that go with them.  synth.mdx is made by
  make_test_mdx.py and has branch pages, which the real files lack.
  Exit code: 0 = all passed, 1 = something failed. }

Uses MKMDX, MKDBF, MKString, MKFile;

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
Function WalkForward(Var X: Mdx; Var Count: LongInt): String;
  Var
    S: String;

  Begin
  S := '';
  Count := 0;
  X.SeekFirst;
  While ((X.MdxError = 0) and (Count < 100000)) Do
    Begin
    If Count > 0 Then
      S := S + ' ';
    If Length(S) < 200 Then
      S := S + Long2Str(X.CurrRecord);
    Inc(Count);
    X.SeekNext;
    End;
  If X.MdxError <> 9999 Then
    S := S + ' ?error ' + Long2Str(X.MdxError);
  WalkForward := S;
  End;

Function WalkBackward(Var X: Mdx; Var Count: LongInt): String;
  Var
    S: String;

  Begin
  S := '';
  Count := 0;
  X.SeekLast;
  While ((X.MdxError = 0) and (Count < 100000)) Do
    Begin
    If Count > 0 Then
      S := S + ' ';
    If Length(S) < 200 Then
      S := S + Long2Str(X.CurrRecord);
    Inc(Count);
    X.SeekPrior;
    End;
  If X.MdxError <> 9999 Then
    S := S + ' ?error ' + Long2Str(X.MdxError);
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
    X: Mdx;
    Cnt, Rn: LongInt;
    S: String;
    Ex: Boolean;
    i: Word;
    Ok: Boolean;

  Begin
  WriteLn('engineer.MDX (dBase for Windows, 2 tags)');
  X.Init(Dir + '/engineer');
  X.Open;
  Check(X.MdxError = 0, 'open, error ' + Long2Str(X.MdxError));
  If X.MdxError <> 0 Then
    Begin
    X.Done;
    Exit;
    End;
  Check(X.NumTags = 2, 'tags: ' + Long2Str(X.NumTags));
  Check(X.TagName(1) = 'ENGINEER_NO', 'tag 1 is ' + X.TagName(1));
  Check(X.TagName(2) = 'LASTNAME', 'tag 2 is ' + X.TagName(2));
  Check(X.FindTag('lastname') = 2, 'FindTag ignores case');
  Check(X.FindTag('nosuch') = 0, 'FindTag of an unknown tag');

  X.SelectTag(1);
  Check(X.MdxError = 0, 'select tag 1, error ' + Long2Str(X.MdxError));
  Check(X.KeyType = '+', 'tag 1 key type ' + X.KeyType);
  Check(X.KeyLength = 4, 'tag 1 key length ' + Long2Str(X.KeyLength));
  Check(X.KeyExpr = 'Engineer_No', 'tag 1 expression [' + X.KeyExpr + ']');
  Check(X.TreeHeight = 1, 'tag 1 height ' + Long2Str(X.TreeHeight));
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
  Check(X.MdxError = 9999, 'SeekNext past the end gives ' + Long2Str(X.MdxError));
  Check(X.CurrRecord = 6, 'still on the last key after running off the end');

  X.SelectTag(2);
  Check(X.KeyType = 'C', 'tag 2 key type ' + X.KeyType);
  Check(X.KeyLength = 20, 'tag 2 key length ' + Long2Str(X.KeyLength));
  Check(X.KeyExpr = 'LastName', 'tag 2 expression [' + X.KeyExpr + ']');
  S := WalkForward(X, Cnt);
  Check(S = '3 1 2 4 5 6', 'tag 2 order: [' + S + ']');
  S := WalkBackward(X, Cnt);
  Check(S = '6 5 4 2 1 3', 'tag 2 backwards: [' + S + ']');
  X.FindKey('Kolosky', Rn, Ex);
  Check((Rn = 1) and Ex, 'FindKey Kolosky: record ' + Long2Str(Rn));
  Check(Trim(X.CurrKeyStr) = 'Kolosky', 'key at that position [' + X.CurrKeyStr + ']');
  X.FindKey('Kz', Rn, Ex);
  Check((Rn = 2) and Not Ex, 'FindKey Kz lands on McGee: record ' + Long2Str(Rn));
  X.FindKey('Smith', Rn, Ex);
  Check((Rn = 4) and Ex, 'FindKey Smith finds the first of two: record ' + Long2Str(Rn));
  X.SeekNext;
  Check(X.CurrRecord = 5, 'second Smith is record 5');
  X.FindKey('zzz', Rn, Ex);
  Check(Rn = -1, 'FindKey past the last key gives ' + Long2Str(Rn));
  X.FindKey('A', Rn, Ex);
  Check((Rn = 3) and Not Ex, 'FindKey before the first key: record ' + Long2Str(Rn));
  X.Done;
  End;

Procedure TestQaid(Dir: String);
  Const
    Imp: Array[1..18] of Integer = (3, 2, 1, 1, 2, 2, 1, 3, 1, 2, 3, 2, 1, 1, 2, 2, 1, 2);
    Eng: Array[1..18] of Integer = (1, 3, 2, 2, 2, 3, 3, 1, 1, 1, 2, 3, 3, 3, 1, 2, 2, 5);
  Var
    X: Mdx;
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
    Check(X.KeyType = Typ, Tag + ': key type ' + X.KeyType);
    Check(X.KeyLength = KLen, Tag + ': key length ' + Long2Str(X.KeyLength));
    S := WalkForward(X, Cnt);
    Check(S = Want, Tag + ': order [' + S + ']');
    Check(Cnt = 18, Tag + ': ' + Long2Str(Cnt) + ' keys');
    S := WalkBackward(X, Cnt);
    Check(S = Reverse(Want), Tag + ': backwards [' + S + ']');
    End;

  Begin
  WriteLn('qaid.MDX (dBase for Windows, 5 tags, numeric / character / auto increment keys)');
  X.Init(Dir + '/qaid');
  X.Open;
  Check(X.MdxError = 0, 'open, error ' + Long2Str(X.MdxError));
  If X.MdxError <> 0 Then
    Begin
    X.Done;
    Exit;
    End;
  Check(X.NumTags = 5, 'tags: ' + Long2Str(X.NumTags));
  Check(X.TagName(1) = 'IMPORTANCE_ENGINEER', 'tag 1 is ' + X.TagName(1));
  Check(X.TagName(5) = 'ENGINEER_IMPORTANCE', 'tag 5 is ' + X.TagName(5));
  Walk('IMPORTANCE_ENGINEER', '9 3 4 17 7 13 14 10 15 5 16 2 6 12 18 1 8 11', 'C', 20);
  Check(X.KeyExpr = 'STR(Importance)+STR(Engineer_No)', 'expression [' + X.KeyExpr + ']');
  Walk('ENGINEER_IMPORTANCE', '9 10 15 1 8 3 4 17 5 16 11 7 13 14 2 6 12 18', 'C', 20);
  Walk('IMPORTANCE', '3 4 7 9 13 14 17 2 5 6 10 12 15 16 18 1 8 11', 'N', 12);
  Ok := True;
  X.SeekFirst;
  For i := 1 to 18 Do
    Begin
    Rn := X.CurrRecord;
    If X.CurrKeyNum <> Imp[Rn] Then
      Ok := False;
    X.SeekNext;
    End;
  Check(Ok, 'IMPORTANCE packed decimal keys decode to the field values');
  Walk('ENGINEER_NO', '1 8 9 10 15 3 4 5 11 16 17 2 6 7 12 13 14 18', 'N', 12);
  Ok := True;
  X.SeekFirst;
  For i := 1 to 18 Do
    Begin
    Rn := X.CurrRecord;
    If X.CurrKeyNum <> Eng[Rn] Then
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
    X: Mdx;
    t: Word;
    i, Cnt, Rn, Prev, Bad, Back: LongInt;
    PrevKey, K: String;
    Sorted, Ex: Boolean;
    Seen: Array[1..6000] of Byte;
    Keys: Array[1..6000] of String[30];

  Begin
  WriteLn('synth.mdx (branch pages, made by make_test_mdx.py)');
  X.Init(Dir + '/synth');
  X.Open;
  Check(X.MdxError = 0, 'open, error ' + Long2Str(X.MdxError));
  If X.MdxError <> 0 Then
    Begin
    X.Done;
    Exit;
    End;
  Check(X.NumTags = 3, 'tags: ' + Long2Str(X.NumTags));
  For t := 1 to 3 Do
    Begin
    X.SelectTag(t);
    Check(X.MdxError = 0, X.TagName(t) + ': select error ' + Long2Str(X.MdxError));
    Check(X.TreeHeight >= 2, X.TagName(t) + ': height ' + Long2Str(X.TreeHeight));
    FillChar(Seen, SizeOf(Seen), 0);
    Cnt := 0;
    Bad := 0;
    Sorted := True;
    PrevKey := '';
    X.SeekFirst;
    While ((X.MdxError = 0) and (Cnt <= Counts[t] + 5)) Do
      Begin
      Rn := X.CurrRecord;
      K := X.CurrKeyStr;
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
    Check(X.MdxError = 9999, X.TagName(t) + ': walk ended with error ' + Long2Str(X.MdxError));
    Check(Cnt = Counts[t], X.TagName(t) + ': walked ' + Long2Str(Cnt) + ', expected ' + Long2Str(Counts[t]));
    Check(Sorted, X.TagName(t) + ': keys out of order');
    Check(Bad = 0, X.TagName(t) + ': ' + Long2Str(Bad) + ' bad entries');
    Bad := 0;
    For i := 1 to Counts[t] Do
      If Seen[i] <> 1 Then
        Inc(Bad);
    Check(Bad = 0, X.TagName(t) + ': ' + Long2Str(Bad) + ' records missing or repeated');

    {backwards is the same list reversed}
    Back := 0;
    X.SeekLast;
    While ((X.MdxError = 0) and (Back < Counts[t] + 5)) Do
      Begin
      Inc(Back);
      X.SeekPrior;
      End;
    Check((Back = Counts[t]) and (X.MdxError = 9999),
          X.TagName(t) + ': backwards walk saw ' + Long2Str(Back) + ', error ' + Long2Str(X.MdxError));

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
        K := X.CurrKeyStr;
        Prev := X.CurrRecord;
        {the first record with this key is at or before here}
        X.FindKey(K, Rn, Ex);
        If Not (Ex and (X.CurrKeyStr = K) and (Rn <= Prev)) Then
          Inc(Bad);
        End;
      Check(Bad = 0, X.TagName(t) + ': ' + Long2Str(Bad) + ' of 40 lookups missed');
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
  Check(Prev = -1, 'ID: lookup beyond the last key gives ' + Long2Str(Prev));
  X.Done;
  End;

{Read each tag of the real files back and compare every key with what the DBF
 itself holds for that record}
Procedure TestAgainstDBF(Dir, Name: String);
  Var
    X: Mdx;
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
  X.Open;
  Check(X.MdxError = 0, Name + ': MDX open, error ' + Long2Str(X.MdxError));
  If (DB.DBError = 0) and (X.MdxError = 0) Then
    For t := 1 to X.NumTags Do
      Begin
      X.SelectTag(t);
      Expr := X.KeyExpr;
      Fld := FieldNo(Expr);
      Cnt := 0;
      Bad := 0;
      TagOk := False;
      X.SeekFirst;
      While ((X.MdxError = 0) and (Cnt < 1000)) Do
        Begin
        Rn := X.CurrRecord;
        DB.GetRecord(Rn);
        Got := X.CurrKeyStr;
        If Fld > 0 Then
          Begin
          TagOk := True;
          Case X.KeyType of
            '+': If X.CurrKeyLong <> DB.GetAutoIncField(Fld) Then Inc(Bad);
            'N': If X.CurrKeyNum <> DB.GetNumField(Fld) Then Inc(Bad);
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
      Check(X.MdxError = 9999, X.TagName(t) + ': walk ended with ' + Long2Str(X.MdxError));
      Check(TagOk, X.TagName(t) + ': expression [' + Expr + '] not understood by the test');
      Check(Cnt = DB.NumberOfRecords, X.TagName(t) + ': ' + Long2Str(Cnt) + ' keys for ' +
            Long2Str(DB.NumberOfRecords) + ' records');
      Check(Bad = 0, X.TagName(t) + ': ' + Long2Str(Bad) + ' keys differ from the record');
      End;
  X.Done;
  DB.Done;
  End;

Procedure TestErrors(Dir: String);
  Var
    X: Mdx;
    F: File;
    i: Integer;

  Begin
  WriteLn('error handling');
  X.Init('testmdx_none');
  X.Open;
  Check(X.MdxError = 2, 'missing file gives ' + Long2Str(X.MdxError));
  X.Done;
  If CopyFile(Dir + '/engineer.dbf', 'testmdx_junk.mdx') Then
    Begin
    X.Init('testmdx_junk');
    X.Open;
    Check(X.MdxError <> 0, 'a DBF is not an MDX file: error ' + Long2Str(X.MdxError));
    X.Done;
    Assign(F, 'testmdx_junk.mdx');
    Erase(F);
    i := IoResult;
    End;
  X.Init(Dir + '/engineer');
  X.Open;
  X.SeekFirst;
  Check(X.MdxError = 1140, 'SeekFirst before SelectTag gives ' + Long2Str(X.MdxError));
  X.SelectTag(0);
  Check(X.MdxError = 1140, 'SelectTag(0) gives ' + Long2Str(X.MdxError));
  X.SelectTag(3);
  Check(X.MdxError = 1140, 'SelectTag(3) of 2 gives ' + Long2Str(X.MdxError));
  X.SelectTag(1);
  Check(X.CurrRecord = 0, 'CurrRecord when not positioned');
  Check(X.MdxError = 1020, 'not positioned gives ' + Long2Str(X.MdxError));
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
  Passed := 0;
  Failed := 0;
  TestEngineer(RealDir);
  TestQaid(RealDir);
  TestAgainstDBF(RealDir, 'engineer');
  TestAgainstDBF(RealDir, 'qaid');
  If SynthDir <> '' Then
    TestSynth(SynthDir);
  TestErrors(RealDir);
  WriteLn(Passed, ' passed, ', Failed, ' failed');
  If Failed > 0 Then
    Halt(1);
End.
