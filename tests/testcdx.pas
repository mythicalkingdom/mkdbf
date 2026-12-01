{ SPDX-License-Identifier: GPL-3.0-or-later }
Program TestCDX;
{$I MKB.Def}

{ TestCDX - check the MKIdxCdx reader.

  Usage: testcdx <samples folder> [folder with synthc.cdx or -] [keep]
  (the folder holds rooms.cdx, rooms.dbf and the foxprodb / stonefield / prrolls
  sub folders; 'keep' leaves the CDX files MKCDXW wrote as testcdx_keep_N.CDX)

  rooms.cdx comes from the DBD::XBase tests (FoxPro).  Every key and record
  number in it is compared with what rooms.dbf holds.  synthc.cdx is made by
  make_test_cdx.py and has branch pages and numeric keys, which rooms.cdx
  lacks.
  Exit code: 0 = all passed, 1 = something failed. }

Uses MKIdxCdx, MKDBF, MKExpr, MKString, MKFile;

Type
  KeyArr = Array[0..255] of Byte;
  SeenArr = Array[1..400000] of Byte;
  PSeen = ^SeenArr;

Var
  Passed, Failed: LongInt;
  TagCounter: LongInt;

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

Function Same(A, B: String): Boolean;
  Var
    i: Word;

  Begin
  For i := 1 to Length(A) Do
    A[i] := UpCase(A[i]);
  For i := 1 to Length(B) Do
    B[i] := UpCase(B[i]);
  Same := (A = B);
  End;

Procedure TestRooms(Dir: String);
  Var
    X: CdxIdxObj;
    DB: DataBase;
    t, Fld: Word;
    Cnt, Rn, Bad, i, After: LongInt;
    Seen: Array[1..42] of Byte;
    K, Prev, First, Last, Want: String;
    Sorted, Ex, ForOk: Boolean;
    TagName, FieldName: String;

  Begin
  WriteLn('rooms.cdx (FoxPro, 5 tags, FOR conditions, compressed leaf pages)');
  DB.Init(Dir + '/rooms');
  DB.DBOpenRead;
  Check(DB.DBError = 0, 'rooms.dbf: open, error ' + Long2Str(DB.DBError));
  X.Init(Dir + '/rooms');
  X.OpenIdxRead;
  Check(X.IdxError = 0, 'open, error ' + Long2Str(X.IdxError));
  If (X.IdxError <> 0) or (DB.DBError <> 0) Then
    Begin
    X.Done;
    DB.Done;
    Exit;
    End;
  Check(X.GetNumTags = 5, 'tags: ' + Long2Str(X.GetNumTags));
  Check((X.GetTagName(1) = 'AUDIO') and (X.GetTagName(2) = 'FACILITY') and (X.GetTagName(3) = 'FILM') and
        (X.GetTagName(4) = 'MAIN') and (X.GetTagName(5) = 'ROOMNAME'),
        'tag names: ' + X.GetTagName(1) + ' ' + X.GetTagName(2) + ' ' + X.GetTagName(3) + ' ' + X.GetTagName(4) + ' ' +
        X.GetTagName(5));
  Check(X.FindTag('roomname') = 5, 'FindTag ignores case');
  Check(X.FindTag('NOSUCH') = 0, 'FindTag of an unknown tag');

  For t := 1 to 5 Do
    Begin
    TagName := X.GetTagName(t);
    X.SelectTag(t);
    Check(X.IdxError = 0, TagName + ': select, error ' + Long2Str(X.IdxError));
    Check(X.GetKeyLength = 10, TagName + ': key length ' + Long2Str(X.GetKeyLength));
    Check(Not X.IsUnique and Not X.IsDescending, TagName + ': ascending, not unique');
    ForOk := (TagName = 'AUDIO') or (TagName = 'FILM') or (TagName = 'MAIN');
    Check(X.HasFor = ForOk, TagName + ': FOR flag');
    If ForOk Then
      Begin
      Check(X.GetKeyExpr = 'roomname', TagName + ': key expression [' + X.GetKeyExpr + ']');
      Check(X.GetForExpr = 'TRIM(UPPER(facility))=="' + TagName + '"', TagName + ': FOR [' + X.GetForExpr + ']');
      FieldName := 'ROOMNAME';
      End
    Else
      Begin
      Check(X.GetForExpr = '', TagName + ': no FOR expression');
      FieldName := Upper(X.GetKeyExpr);
      End;
    Fld := 1;
    If FieldName = 'FACILITY' Then
      Fld := 2;

    FillChar(Seen, SizeOf(Seen), 0);
    Cnt := 0;
    Bad := 0;
    Sorted := True;
    Prev := '';
    First := '';
    Last := '';
    X.SeekFirst;
    While ((X.IdxError = 0) and (Cnt < 100)) Do
      Begin
      Rn := X.GetCurrRecord;
      K := X.GetCurrKeyStr;
      DB.GetRecord(Rn);
      If (Rn >= 1) and (Rn <= 42) Then
        Inc(Seen[Rn])
      Else
        Inc(Bad);
      If Trim(K) <> Trim(DB.GetField(Fld)) Then
        Inc(Bad);                              {the key is the field of that record}
      If ForOk And Not Same(Trim(DB.GetField(2)), TagName) Then
        Inc(Bad);                              {the FOR condition holds}
      If (Cnt > 0) and (K < Prev) Then
        Sorted := False;
      If (Cnt > 0) and (K = Prev) and (Rn < After) Then
        Sorted := False;                       {equal keys stay in record order}
      If Cnt = 0 Then
        First := Trim(K);
      Last := Trim(K);
      Prev := K;
      After := Rn;
      Inc(Cnt);
      X.SeekNext;
      End;
    Check(X.IdxError = 9999, TagName + ': walk ended with ' + Long2Str(X.IdxError));
    If TagName = 'AUDIO' Then Want := '13'
    Else If TagName = 'FILM' Then Want := '6'
    Else If TagName = 'MAIN' Then Want := '21'
    Else Want := '42';
    Check(Long2Str(Cnt) = Want, TagName + ': ' + Long2Str(Cnt) + ' keys, expected ' + Want);
    Check(Sorted, TagName + ': keys out of order');
    Check(Bad = 0, TagName + ': ' + Long2Str(Bad) + ' keys differ from the records');
    Bad := 0;
    For i := 1 to 42 Do
      If Seen[i] > 1 Then
        Inc(Bad);
    Check(Bad = 0, TagName + ': a record appears twice');
    If Not ForOk Then
      Begin
      Bad := 0;
      For i := 1 to 42 Do
        If Seen[i] <> 1 Then
          Inc(Bad);
      Check(Bad = 0, TagName + ': ' + Long2Str(Bad) + ' records missing');
      End;
    {backwards}
    Bad := 0;
    X.SeekLast;
    While ((X.IdxError = 0) and (Bad < 100)) Do
      Begin
      Inc(Bad);
      X.SeekPrior;
      End;
    Check((Bad = Cnt) and (X.IdxError = 9999), TagName + ': backwards walk saw ' + Long2Str(Bad));
    End;

  X.SelectTag(X.FindTag('FILM'));
  X.SeekFirst;
  Check(Trim(X.GetCurrKeyStr) = 'BullPen', 'FILM first key [' + Trim(X.GetCurrKeyStr) + ']');
  X.SeekLast;
  Check(Trim(X.GetCurrKeyStr) = 'SCANNING', 'FILM last key [' + Trim(X.GetCurrKeyStr) + ']');

  {lookups, as in the DBD::XBase test}
  X.SelectTag(X.FindTag('ROOMNAME'));
  X.FindKey('Celco', Rn, Ex);
  Check(Ex and (Rn > 0), 'FindKey Celco: exact, record ' + Long2Str(Rn));
  DB.GetRecord(Rn);
  Check(Trim(DB.GetField(1)) = 'Celco', 'that record is ' + DB.GetField(1));
  After := 0;
  While X.IdxError = 0 Do
    Begin
    Inc(After);
    X.SeekNext;
    End;
  Check(After = 20, 'Celco and everything after it: ' + Long2Str(After) + ' keys, expected 20');
  X.FindKey('Celca', Rn, Ex);
  Check(Not Ex and (Trim(X.GetCurrKeyStr) = 'Celco'), 'FindKey Celca lands on Celco, not exact');
  X.FindKey('zzzz', Rn, Ex);
  Check((Rn = 0) and (X.IdxError = 9999), 'FindKey past the last key gives record ' + Long2Str(Rn) + ', error ' + Long2Str(X.IdxError));
  X.FindKey('A', Rn, Ex);
  Check(Rn > 0, 'FindKey A finds a record');
  K := X.GetCurrKeyStr;
  Check(K >= 'A         ', 'key at A is [' + K + ']');
  X.SeekPrior;
  Check(X.GetCurrKeyStr < 'A         ', 'the key before it is lower');
  X.SelectTag(X.FindTag('FILM'));
  X.FindKey('Celco', Rn, Ex);
  Check(Ex, 'FILM: FindKey Celco is exact');
  X.SelectTag(X.FindTag('MAIN'));
  X.FindKey('Bay 14', Rn, Ex);
  Check(Ex, 'MAIN: FindKey Bay 14 is exact');
  X.Done;
  DB.Done;
  End;

{synthc.cdx: tags BIG, NAME, NUM with branch pages}
Procedure TestSynth(Dir: String);
  Var
    X: CdxIdxObj;
    ListFile: Text;
    Names: Array[1..5000] of String[12];
    Nums: Array[1..3000] of Double;
    Big: Array[1..2500] of String[30];
    Line: String;
    i, Code, Cnt, Rn, Bad, N: LongInt;
    Seen: Array[1..5000] of Byte;
    K, Prev: String;
    Sorted, Ex: Boolean;
    V, PV: Double;
    t: Word;

  Procedure LoadList(Name: String; Count: Word; Which: Byte);
    Var
      j: Word;

    Begin
    Assign(ListFile, Dir + '/' + Name);
    Reset(ListFile);
    For j := 1 to Count Do
      Begin
      ReadLn(ListFile, Line);
      Case Which of
        1: Names[j] := Line;
        2: Val(Line, Nums[j], Code);
        3: Big[j] := Line;
        End;
      End;
    Close(ListFile);
    End;

  Begin
  WriteLn('synthc.cdx (branch pages, numeric keys, made by make_test_cdx.py)');
  LoadList('synthc.names', 5000, 1);
  LoadList('synthc.nums', 3000, 2);
  LoadList('synthc.big', 2500, 3);
  X.Init(Dir + '/synthc');
  X.OpenIdxRead;
  Check(X.IdxError = 0, 'open, error ' + Long2Str(X.IdxError));
  If X.IdxError <> 0 Then
    Begin
    X.Done;
    Exit;
    End;
  Check(X.GetNumTags = 3, 'tags: ' + Long2Str(X.GetNumTags));
  Check((X.GetTagName(1) = 'BIG') and (X.GetTagName(2) = 'NAME') and (X.GetTagName(3) = 'NUM'), 'tag names');
  For t := 1 to 3 Do
    Begin
    X.SelectTag(t);
    Check(X.IdxError = 0, X.GetTagName(t) + ': select, error ' + Long2Str(X.IdxError));
    If t = 3 Then
      X.SetKeyKind('N');
    If t = 1 Then N := 2500 Else If t = 2 Then N := 5000 Else N := 3000;
    FillChar(Seen, SizeOf(Seen), 0);
    Cnt := 0;
    Bad := 0;
    Sorted := True;
    Prev := '';
    PV := -1E300;
    X.SeekFirst;
    While ((X.IdxError = 0) and (Cnt <= N + 5)) Do
      Begin
      Rn := X.GetCurrRecord;
      K := X.GetCurrKeyStr;
      If (Rn >= 1) and (Rn <= N) Then
        Inc(Seen[Rn])
      Else
        Inc(Bad);
      If (Rn >= 1) and (Rn <= N) Then
        Case t of
          1: If Trim(K) <> Trim(Big[Rn]) Then Inc(Bad);
          2: If Trim(K) <> Trim(Names[Rn]) Then Inc(Bad);
          3: Begin
             V := X.GetCurrKeyNum;
             If V <> Nums[Rn] Then
               Inc(Bad);
             If V < PV Then
               Sorted := False;
             PV := V;
             End;
          End;
      If (t <> 3) and (Cnt > 0) and (K < Prev) Then
        Sorted := False;
      Prev := K;
      Inc(Cnt);
      X.SeekNext;
      End;
    Check(X.IdxError = 9999, X.GetTagName(t) + ': walk ended with ' + Long2Str(X.IdxError));
    Check(Cnt = N, X.GetTagName(t) + ': walked ' + Long2Str(Cnt) + ', expected ' + Long2Str(N));
    Check(Sorted, X.GetTagName(t) + ': keys out of order');
    Check(Bad = 0, X.GetTagName(t) + ': ' + Long2Str(Bad) + ' entries differ from the source data');
    Bad := 0;
    For i := 1 to N Do
      If Seen[i] <> 1 Then
        Inc(Bad);
    Check(Bad = 0, X.GetTagName(t) + ': ' + Long2Str(Bad) + ' records missing or repeated');
    Cnt := 0;
    X.SeekLast;
    While ((X.IdxError = 0) and (Cnt <= N + 5)) Do
      Begin
      Inc(Cnt);
      X.SeekPrior;
      End;
    Check((Cnt = N) and (X.IdxError = 9999), X.GetTagName(t) + ': backwards walk saw ' + Long2Str(Cnt));
    End;
  {lookups spread over the character tags}
  For t := 1 to 2 Do
    Begin
    X.SelectTag(t);
    Bad := 0;
    For i := 1 to 60 Do
      Begin
      If t = 1 Then
        K := Big[(i * 37) Mod 2500 + 1]
      Else
        K := Names[(i * 83) Mod 5000 + 1];
      X.FindKey(K, Rn, Ex);
      If Not (Ex and (Trim(X.GetCurrKeyStr) = K)) Then
        Inc(Bad);
      End;
    Check(Bad = 0, X.GetTagName(t) + ': ' + Long2Str(Bad) + ' of 60 lookups missed');
    End;
  X.Done;
  End;

{Real FoxPro / Visual FoxPro files: evaluate each tag's key expression on the
 DBF records and compare with every key the reader finds}
Procedure TestRealFile(Dir, Path: String);
  Const
    MaxRecs = 400000;
  Var
    X: CdxIdxObj;
    DB: DataBase;
    t: Word;
    KL: Word;
    Cnt, Rn, Bad, Want, i, Looked, LBad, Tick: LongInt;
    Seen: PSeen;
    Expected: KeyArr;
    SampleKey: Array[1..400] of String[255];
    SampleRec: Array[1..400] of LongInt;
    Err: Word;
    Sorted, Ok, UseFor, Ex, Numeric: Boolean;
    Prev, K: String;
    Kind: Char;
    Step: LongInt;

  Function KeyStr(Var B): String;
    Var
      S: String;
      j: Word;

    Begin
    S := '';
    For j := 0 to KL - 1 Do
      S := S + Chr(KeyArr(B)[j]);
    KeyStr := S;
    End;

  Begin
  WriteLn(Path);
  DB.Init(Dir + '/' + Path);
  DB.DBOpenRead;
  Check(DB.DBError = 0, Path + ': DBF open, error ' + Long2Str(DB.DBError));
  X.Init(Dir + '/' + Path);
  X.OpenIdxRead;
  Check(X.IdxError = 0, Path + ': CDX open, error ' + Long2Str(X.IdxError));
  If (DB.DBError <> 0) or (X.IdxError <> 0) Then
    Begin
    DB.Done;
    X.Done;
    Exit;
    End;
  If DB.NumberOfRecords > MaxRecs Then
    Begin
    Check(False, Path + ': too many records for this test');
    DB.Done;
    X.Done;
    Exit;
    End;
  GetMem(Seen, MaxRecs);
  For t := 1 to X.GetNumTags Do
    Begin
    X.SelectTag(t);
    KL := X.GetKeyLength;
    UseFor := X.HasFor;
    DB.GetRecord(1);
    Numeric := False;
    If DB.NumberOfRecords > 0 Then
      Begin
      DB.GetRecord(1);
      ExprKeyLength(DB, X.GetKeyExpr, Kind);
      Numeric := (Kind = 'N') or (Kind = 'D');
      End;
    If Numeric Then
      X.SetKeyKind('N');
    FillChar(Seen^, MaxRecs, 0);
    Cnt := 0;
    Bad := 0;
    Sorted := True;
    Prev := '';
    X.SeekFirst;
    While ((X.IdxError = 0) and (Cnt <= DB.NumberOfRecords)) Do
      Begin
      Rn := X.GetCurrRecord;
      K := X.GetCurrKeyStr;
      If (Rn < 1) or (Rn > DB.NumberOfRecords) Then
        Inc(Bad)
      Else
        Begin
        Inc(Seen^[Rn]);
        DB.GetRecord(Rn);
        Err := EvalKey(DB, X.GetKeyExpr, KL, Expected);
        If Err <> 0 Then
          Inc(Bad)
        Else
          If KeyStr(Expected) <> K Then
            Inc(Bad);
        End;
      If (Cnt > 0) and (K < Prev) Then
        Sorted := False;
      Prev := K;
      Inc(Cnt);
      X.SeekNext;
      End;
    Ok := (X.IdxError = 9999) or (Cnt = 0);
    Check(Ok, Path + ' ' + X.GetTagName(t) + ': walk ended with ' + Long2Str(X.IdxError));
    Check(Sorted, Path + ' ' + X.GetTagName(t) + ': keys out of order');
    Check(Bad = 0, Path + ' ' + X.GetTagName(t) + ': ' + Long2Str(Bad) + ' keys differ from the key expression [' +
          X.GetKeyExpr + ']');
    {the records in the tag are the ones the FOR condition accepts}
    Want := 0;
    LBad := 0;
    For i := 1 to DB.NumberOfRecords Do
      Begin
      If UseFor Then
        Begin
        DB.GetRecord(i);
        Ok := EvalCondition(DB, X.GetForExpr, Err);
        If Err <> 0 Then
          Inc(LBad);
        End
      Else
        Ok := True;
      If Ok Then
        Begin
        Inc(Want);
        If Seen^[i] <> 1 Then
          Inc(LBad);
        End
      Else
        If Seen^[i] <> 0 Then
          Inc(LBad);
      End;
    Check(LBad = 0, Path + ' ' + X.GetTagName(t) + ': ' + Long2Str(LBad) + ' records wrongly in or out of the tag');
    Check(Cnt = Want, Path + ' ' + X.GetTagName(t) + ': ' + Long2Str(Cnt) + ' keys, expected ' + Long2Str(Want));
    WriteLn('    ', X.GetTagName(t), ': ', Cnt, ' keys, ', X.GetTreeHeight, ' levels, key ', X.GetKeyExpr, ' (', KL, ')');

    {look keys up through the branch pages: sample keys on one pass, then find each}
    If Cnt > 0 Then
      Begin
      Step := Cnt Div 400;
      If Step < 1 Then
        Step := 1;
      Looked := 0;
      Tick := 0;
      X.SeekFirst;
      While (X.IdxError = 0) and (Looked < 400) Do
        Begin
        If Tick Mod Step = 0 Then
          Begin
          Inc(Looked);
          SampleKey[Looked] := X.GetCurrKeyStr;
          SampleRec[Looked] := X.GetCurrRecord;
          End;
        Inc(Tick);
        X.SeekNext;
        End;
      LBad := 0;
      For i := 1 to Looked Do
        Begin
        X.FindKey(SampleKey[i], Rn, Ex);
        If Not (Ex and (X.GetCurrKeyStr = SampleKey[i]) and (Rn <= SampleRec[i]) and (Rn > 0)) Then
          Inc(LBad);
        End;
      Check(LBad = 0, Path + ' ' + X.GetTagName(t) + ': ' + Long2Str(LBad) + ' of ' + Long2Str(Looked) +
            ' lookups failed');
      End;
    End;
  FreeMem(Seen, MaxRecs);
  X.Done;
  DB.Done;
  End;

{Write a CDX from the DBF with the same tags as a real one, read it back, and
 compare every key and record number with the real file}
Procedure TestWriter(Dir, Path: String; KeepIt: Boolean);
  Var
    Orig, Mine: CdxIdxObj;
    W: CdxIdxObj;
    DB: DataBase;
    t: Word;
    Cnt, Bad, Mismatch, Looked, LBad, i, Rn: LongInt;
    Kind: Char;
    KO, KM: String;
    RO, RM: LongInt;
    Ex: Boolean;
    SampleKey: Array[1..300] of String[255];
    Step, Tick: LongInt;
    F: File;
    Ok: Boolean;

  Begin
  WriteLn('writer: ', Path);
  DB.Init(Dir + '/' + Path);
  DB.DBOpenRead;
  Orig.Init(Dir + '/' + Path);
  Orig.OpenIdxRead;
  Check((DB.DBError = 0) and (Orig.IdxError = 0), Path + ': open DBF and CDX');
  If (DB.DBError <> 0) or (Orig.IdxError <> 0) Then
    Begin
    DB.Done;
    Orig.Done;
    Exit;
    End;
  W.Init('TESTCDX_OUT');
  For t := 1 to Orig.GetNumTags Do
    Begin
    Orig.SelectTag(t);
    W.AddTag(Orig.GetTagName(t), Orig.GetKeyExpr, Orig.GetForExpr, Orig.GetKeyLength, Orig.IsUnique);
    End;
  W.Build(DB);
  Check(W.IdxError = 0, Path + ': Build, error ' + Long2Str(W.IdxError));
  W.Done;
  Mine.Init('TESTCDX_OUT');
  Mine.OpenIdxRead;
  Check(Mine.IdxError = 0, Path + ': open what was written, error ' + Long2Str(Mine.IdxError));
  If Mine.IdxError = 0 Then
    Begin
    Check(Mine.GetNumTags = Orig.GetNumTags, Path + ': ' + Long2Str(Mine.GetNumTags) + ' tags written');
    For t := 1 to Orig.GetNumTags Do
      Begin
      Orig.SelectTag(t);
      Mine.SelectTag(Mine.FindTag(Orig.GetTagName(t)));
      Check(Mine.IdxError = 0, Path + ' ' + Orig.GetTagName(t) + ': select, error ' + Long2Str(Mine.IdxError));
      Check((Mine.GetKeyExpr = Orig.GetKeyExpr) and (Mine.GetForExpr = Orig.GetForExpr) and
            (Mine.GetKeyLength = Orig.GetKeyLength) and (Mine.HasFor = Orig.HasFor) and
            (Mine.IsUnique = Orig.IsUnique),
            Path + ' ' + Orig.GetTagName(t) + ': expressions, key length and flags');
      DB.GetRecord(1);
      ExprKeyLength(DB, Orig.GetKeyExpr, Kind);
      If (Kind = 'N') or (Kind = 'D') Then
        Begin
        Orig.SetKeyKind('N');
        Mine.SetKeyKind('N');
        End;
      Cnt := 0;
      Mismatch := 0;
      Orig.SeekFirst;
      Mine.SeekFirst;
      While (Orig.IdxError = 0) and (Mine.IdxError = 0) Do
        Begin
        If (Orig.GetCurrRecord <> Mine.GetCurrRecord) or (Orig.GetCurrKeyStr <> Mine.GetCurrKeyStr) Then
          Inc(Mismatch);
        Inc(Cnt);
        Orig.SeekNext;
        Mine.SeekNext;
        End;
      Check((Orig.IdxError = 9999) or (Cnt = 0), Path + ' ' + Orig.GetTagName(t) + ': original walk ended with ' +
            Long2Str(Orig.IdxError));
      Check((Mine.IdxError = 9999) or (Cnt = 0), Path + ' ' + Orig.GetTagName(t) + ': written file ended with ' +
            Long2Str(Mine.IdxError) + ' after ' + Long2Str(Cnt) + ' keys');
      Check(Mismatch = 0, Path + ' ' + Orig.GetTagName(t) + ': ' + Long2Str(Mismatch) + ' of ' + Long2Str(Cnt) +
            ' keys differ from the real file');
      {lookups in the new file}
      If Cnt > 0 Then
        Begin
        Step := Cnt Div 250;
        If Step < 1 Then
          Step := 1;
        Looked := 0;
        Tick := 0;
        Mine.SeekFirst;
        While (Mine.IdxError = 0) and (Looked < 250) Do
          Begin
          If Tick Mod Step = 0 Then
            Begin
            Inc(Looked);
            SampleKey[Looked] := Mine.GetCurrKeyStr;
            End;
          Inc(Tick);
          Mine.SeekNext;
          End;
        LBad := 0;
        For i := 1 to Looked Do
          Begin
          Mine.FindKey(SampleKey[i], Rn, Ex);
          If Not (Ex and (Mine.GetCurrKeyStr = SampleKey[i])) Then
            Inc(LBad);
          End;
        Check(LBad = 0, Path + ' ' + Orig.GetTagName(t) + ': ' + Long2Str(LBad) + ' lookups failed in the new file');
        End;
      End;
    End;
  Mine.Done;
  Orig.Done;
  DB.Done;
  If KeepIt Then
    If CopyFile('TESTCDX_OUT.CDX', 'testcdx_keep_' + Long2Str(TagCounter) + '.CDX') Then;
  Inc(TagCounter);
  Assign(F, 'TESTCDX_OUT.CDX');
  Erase(F);
  Ok := (IoResult = 0);
  End;

{numeric and date tags of a CDX made by Harbour: 8 byte keys decoded and compared with the DBF}
Procedure TestHarbourNum(Dir: String);
  Var
    X: CdxIdxObj;
    DB: DataBase;
    t, Fld: Word;
    Cnt, Bad, Y, M, D, Code: LongInt;
    V, Want, Prev: Double;
    Nm: String;
    Ordered: Boolean;

  Function Julian(Yr, Mo, Dy: LongInt): LongInt;
    Var
      A, YY, MM: LongInt;

    Begin
    A := (14 - Mo) Div 12;
    YY := Yr + 4800 - A;
    MM := Mo + 12 * A - 3;
    Julian := Dy + (153 * MM + 2) Div 5 + 365 * YY + YY Div 4 - YY Div 100 + YY Div 400 - 32045;
    End;

  Begin
  WriteLn('real file: harbour/num_cdx');
  DB.Init(Dir + '/harbour/num_cdx');
  DB.DBOpenRead;
  X.Init(Dir + '/harbour/num_cdx');
  X.OpenIdxRead;
  Check((DB.DBError = 0) and (X.IdxError = 0), 'open DBF and CDX');
  If X.IdxError = 0 Then
    For t := 1 to 3 Do
      Begin
      Case t Of
        1: Nm := 'N1';
        2: Nm := 'I1';
        3: Nm := 'D1';
        End;
      Fld := t;
      X.SelectTag(X.FindTag(Nm));
      X.SetKeyKind('N');
      Check(X.IdxError = 0, Nm + ': select');
      Cnt := 0;
      Bad := 0;
      Ordered := True;
      Prev := -1E30;
      X.SeekFirst;
      While X.IdxError = 0 Do
        Begin
        Inc(Cnt);
        DB.GetRecord(X.GetCurrRecord);
        If Fld = 3 Then
          Begin
          Val(Copy(DB.GetField(3), 1, 4), Y, Code);
          Val(Copy(DB.GetField(3), 5, 2), M, Code);
          Val(Copy(DB.GetField(3), 7, 2), D, Code);
          Want := Julian(Y, M, D);
          End
        Else
          Val(Trim(DB.GetField(Fld)), Want, Code);
        V := X.GetCurrKeyNum;
        If Abs(V - Want) > 0.0001 Then
          Inc(Bad);
        If V < Prev Then
          Ordered := False;
        Prev := V;
        X.SeekNext;
        End;
      Check(X.IdxError = 9999, Nm + ': walk ended with ' + Long2Str(X.IdxError));
      Check(Cnt = 400, Nm + ': ' + Long2Str(Cnt) + ' keys');
      Check(Bad = 0, Nm + ': ' + Long2Str(Bad) + ' keys differ from the field value');
      Check(Ordered, Nm + ': keys not in numeric order');
      End;
  X.Done;
  DB.Done;
  End;

{ ---- inserting and deleting single keys ---------------------------------- }

Const
  EdN = 3000;

Var
  EdSeq: Array[1..EdN] of LongInt;         {record numbers of the full index, in key order}
  EdKey: Array[1..EdN] of String[32];      {their keys}
  EdGone: Array[1..EdN] of Boolean;        {record deleted from the index under test}
  EdBuild: Boolean;                        {Keep: leave the changed file for cdxcheck.py}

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

{the key of record r for tag mode 1 (NAME), 2 (BIG) or 3 (NUM), and the number for mode 3}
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
      S := CdxNumKey(V);
      End;
    End;
  EdKeyOf := S;
  End;

{walk the tag and compare it with the full index, leaving out the records marked gone}
Procedure EdVerify(Var X: CdxIdxObj; Const Tag: String; Expect: LongInt);
  Var
    i, Cnt, Bad, Rn: LongInt;
    K: String;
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
  Check((X.IdxError = 9999) or ((Expect = 0) and (X.IdxError = 9999)), Tag + ': walk ended with ' + Long2Str(X.IdxError));
  Check(Bad = 0, Tag + ': ' + Long2Str(Bad) + ' keys differ from the full index');
  {backward}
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
  {a few lookups}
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
    W: CdxIdxObj;
    X, Full: CdxIdxObj;
    Tag, Expr: String;
    Perm: Array[1..EdN] of LongInt;
    i, j, t, Seed, Cnt, Deleted, Rn, Inserted: LongInt;
    V: Double;
    K: String;
    Ex: Boolean;
    KL: Word;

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
    1: Begin Tag := 'NAME'; Expr := 'name'; KL := 12; End;
    2: Begin Tag := 'BIG'; Expr := 'big'; KL := 30; End;
    Else
      Begin Tag := 'NUM'; Expr := 'num'; KL := 8; End;
    End;
  Tag := 'edit ' + Tag;
  WriteLn('single keys: ', Tag, ' on a table of ', EdN, ' records');
  Seed := 99 + Mode;
  EdMakeTable('testcdx_ed', EdN);
  EdMakeTable('testcdx_one', 1);
  DB.Init('testcdx_ed');
  DB.DBOpenRead;
  {the full index, made by the writer: what the edited one has to become}
  W.Init('TESTCDX_FULL');
  W.AddTag('T', Expr, '', 0, False);
  W.Build(DB);
  Check(W.IdxError = 0, Tag + ': full build, error ' + Long2Str(W.IdxError));
  W.Done;
  Full.Init('TESTCDX_FULL');
  Full.OpenIdxRead;
  Full.SelectTag(1);
  If Mode = 3 Then
    Full.SetKeyKind('N');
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
  {the index to edit starts with record 1 only}
  One.Init('testcdx_one');
  One.DBOpenRead;
  W.Init('TESTCDX_ED');
  W.AddTag('T', Expr, '', 0, False);
  W.Build(One);
  Check(W.IdxError = 0, Tag + ': one record build, error ' + Long2Str(W.IdxError));
  W.Done;
  One.Done;
  X.Init('TESTCDX_ED');
  X.OpenIdx;
  Check(X.IdxError = 0, Tag + ': open for update, error ' + Long2Str(X.IdxError));
  If X.IdxError <> 0 Then
    Begin
    DB.Done;
    Exit;
    End;
  X.SelectTag(1);
  If Mode = 3 Then
    X.SetKeyKind('N');
  FillChar(EdGone, SizeOf(EdGone), True);
  EdGone[1] := False;
  {insert the other records in random order}
  Shuffle;
  Inserted := 0;
  For i := 1 to EdN Do
    If Perm[i] <> 1 Then
      Begin
      Put(Perm[i]);
      EdGone[Perm[i]] := False;
      Inc(Inserted);
      If X.IdxError <> 0 Then
        Begin
        Check(False, Tag + ': insert of record ' + Long2Str(Perm[i]) + ' gave error ' + Long2Str(X.IdxError));
        Break;
        End;
      End;
  Check(X.IdxError = 0, Tag + ': inserts, error ' + Long2Str(X.IdxError));
  EdVerify(X, Tag + ' after inserts', EdN);
  X.SelectTag(1);
  If Mode = 3 Then
    X.SetKeyKind('N');
  Check(X.GetTreeHeight >= 2, Tag + ': tree height');
  {a key that is there already}
  Put(1);
  Check(X.IdxError = 1112, Tag + ': a second insert of record 1 gives ' + Long2Str(X.IdxError));
  If EdBuild Then
    If CopyFile('TESTCDX_ED.CDX', 'testcdx_keep_ed' + Long2Str(Mode) + 'a.CDX') Then;
  {delete in another random order, checking on the way}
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
      If EdBuild And (Deleted = 2200) Then
        If CopyFile('TESTCDX_ED.CDX', 'testcdx_keep_ed' + Long2Str(Mode) + 'b.CDX') Then;
      End;
    End;
  Check(Deleted = EdN, Tag + ': ' + Long2Str(Deleted) + ' deletes done');
  {nothing left}
  X.SeekFirst;
  Check(X.IdxError = 9999, Tag + ': empty index, SeekFirst gives ' + Long2Str(X.IdxError));
  Take(5);
  Check(X.IdxError = 1110, Tag + ': delete from an empty index gives ' + Long2Str(X.IdxError));
  {and fill it again, in key order this time}
  For i := 1 to EdN Do
    Begin
    Put(EdSeq[i]);
    EdGone[EdSeq[i]] := False;
    End;
  Check(X.IdxError = 0, Tag + ': refill in order, error ' + Long2Str(X.IdxError));
  EdVerify(X, Tag + ' refilled', EdN);
  If EdBuild Then
    If CopyFile('TESTCDX_ED.CDX', 'testcdx_keep_ed' + Long2Str(Mode) + 'c.CDX') Then;
  {a key that is not there}
  K := EdKeyOf(DB, 7, Mode, V);
  If Mode = 3 Then
    X.DeleteNumKey(V, 7999)
  Else
    X.DeleteKey(K, 7999);
  Check(X.IdxError = 1110, Tag + ': delete of a key that is not there gives ' + Long2Str(X.IdxError));
  X.Done;
  {a read only open refuses}
  X.Init('TESTCDX_ED');
  X.OpenIdxRead;
  X.SelectTag(1);
  X.InsertKey('X', 5);
  Check(X.IdxError = 1090, Tag + ': insert on a read only index gives ' + Long2Str(X.IdxError));
  X.Done;
  DB.Done;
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
    W: CdxIdxObj;

  Begin
  WriteLn('writer: DBF header byte 28 (production index flag), memo bit kept');
  If Not CopyFile(Dir + '/foxprodb/calls.dbf', 'tfc.dbf') Then
    Begin
    Check(False, 'copy calls.dbf');
    Exit;
    End;
  DB.Init('tfc');
  DB.DBOpen;
  DB.SetProductionIndex(False);
  Check(RawByte28('tfc.dbf') = 2, 'flag cleared in the copy, the memo bit stays');
  W.Init('OTHER');
  W.AddTag('ID', 'call_id', '', 0, False);
  W.Build(DB);
  Check((W.IdxError = 0) and Not W.TableFlagged and (RawByte28('tfc.dbf') = 2), 'a CDX with another name leaves the table alone, error ' + Long2Str(W.IdxError));
  W.Done;
  W.Init('TFC');
  W.AddTag('ID', 'call_id', '', 0, False);
  W.Build(DB);
  Check((W.IdxError = 0) and W.TableFlagged, 'the structural CDX marks the table, error ' + Long2Str(W.IdxError));
  Check(RawByte28('tfc.dbf') = 3, 'byte 28 in the file is ' + Long2Str(RawByte28('tfc.dbf')) + ', expected 3 (index and memo)');
  W.Done;
  DB.Done;
  DB.Init('tfc');
  DB.DBOpen;
  DB.SetProductionIndex(False);
  DB.Done;
  DB.Init('tfc');
  DB.DBOpenRead;
  W.Init('TFC');
  W.AddTag('ID', 'call_id', '', 0, False);
  W.Build(DB);
  Check((W.IdxError = 0) and Not W.TableFlagged and (RawByte28('tfc.dbf') = 2), 'a read only table is not marked, and Build succeeds');
  W.Done;
  DB.Done;
  End;

Procedure TestErrors(Dir: String);
  Var
    X: CdxIdxObj;
    F: File;
    i: Integer;

  Begin
  WriteLn('error handling');
  X.Init('testcdx_none');
  X.OpenIdxRead;
  Check(X.IdxError = 2, 'missing file gives ' + Long2Str(X.IdxError));
  X.Done;
  If CopyFile(Dir + '/rooms.dbf', 'testcdx_junk.cdx') Then
    Begin
    X.Init('testcdx_junk');
    X.OpenIdxRead;
    Check(X.IdxError <> 0, 'a DBF is not a CDX file: error ' + Long2Str(X.IdxError));
    X.Done;
    Assign(F, 'testcdx_junk.cdx');
    Erase(F);
    i := IoResult;
    End;
  X.Init(Dir + '/rooms');
  X.OpenIdxRead;
  X.SeekFirst;
  Check(X.IdxError = 1140, 'SeekFirst before SelectTag gives ' + Long2Str(X.IdxError));
  X.SelectTag(0);
  Check(X.IdxError = 1140, 'SelectTag(0) gives ' + Long2Str(X.IdxError));
  X.SelectTag(6);
  Check(X.IdxError = 1140, 'SelectTag(6) of 5 gives ' + Long2Str(X.IdxError));
  X.SelectTag(5);
  Check(X.GetCurrRecord = 0, 'CurrRecord when not positioned');
  Check(X.IdxError = 1020, 'not positioned gives ' + Long2Str(X.IdxError));
  X.Done;
  End;

Var
  RealDir, SynthDir: String;
  Keep: Boolean;

Begin
  RealDir := 'private-samples/cdx';
  SynthDir := '';
  If ParamCount > 0 Then
    RealDir := ParamStr(1);
  If ParamCount > 1 Then
    SynthDir := ParamStr(2);
  Keep := (ParamCount > 2) and (ParamStr(3) = 'keep');
  TagCounter := 1;
  Passed := 0;
  Failed := 0;
  TestRooms(RealDir);
  If (SynthDir <> '') and (SynthDir <> '-') Then
    TestSynth(SynthDir);
  If FileExist(RealDir + '/foxprodb/calls.CDX') Then
    Begin
    WriteLn('real FoxPro / Visual FoxPro files, every key checked against the DBF');
    TestRealFile(RealDir, 'foxprodb/calls');
    TestRealFile(RealDir, 'foxprodb/contacts');
    TestRealFile(RealDir, 'foxprodb/setup');
    TestRealFile(RealDir, 'foxprodb/types');
    TestRealFile(RealDir, 'stonefield/coremeta');
    TestRealFile(RealDir, 'stonefield/sdtmeta');
    TestRealFile(RealDir, 'stonefield/props');
    TestRealFile(RealDir, 'stonefield/sdtuser');
    TestRealFile(RealDir, 'stonefield/dbcxreg');
    TestRealFile(RealDir, 'prrolls/prrolls');
    TestRealFile(RealDir, 'foxpro26/clients');
    TestRealFile(RealDir, 'foxpro26/restaurs');
    TestRealFile(RealDir, 'foxpro26/details');
    TestRealFile(RealDir, 'foxpro26/states');
    TestRealFile(RealDir, 'foxpro26/credcard');
    WriteLn('writing CDX files from the DBFs, compared with the real ones');
    TestWriter(RealDir, 'rooms', Keep);
    TestWriter(RealDir, 'foxprodb/calls', Keep);
    TestWriter(RealDir, 'foxprodb/contacts', Keep);
    TestWriter(RealDir, 'foxprodb/setup', Keep);
    TestWriter(RealDir, 'foxprodb/types', Keep);
    TestWriter(RealDir, 'stonefield/coremeta', Keep);
    TestWriter(RealDir, 'stonefield/sdtmeta', Keep);
    TestWriter(RealDir, 'stonefield/props', Keep);
    TestWriter(RealDir, 'stonefield/sdtuser', Keep);
    TestWriter(RealDir, 'stonefield/dbcxreg', Keep);
    TestWriter(RealDir, 'prrolls/prrolls', Keep);
    TestWriter(RealDir, 'foxpro26/clients', Keep);
    TestWriter(RealDir, 'foxpro26/restaurs', Keep);
    TestWriter(RealDir, 'foxpro26/details', Keep);
    TestWriter(RealDir, 'foxpro26/states', Keep);
    TestWriter(RealDir, 'foxpro26/credcard', Keep);
    End;
  If FileExist(RealDir + '/harbour/num_cdx.cdx') Then
    Begin
    WriteLn('Harbour 3.0.0 CDX with numeric, integer, date and character tags');
    TestHarbourNum(RealDir);
    TestWriter(RealDir, 'harbour/num_cdx', Keep);
    End;
  If FileExist(RealDir + '/foxprodb/calls.dbf') Then
    TestProductionFlag(RealDir);
  EdBuild := Keep;
  TestEdit(1);
  TestEdit(2);
  TestEdit(3);
  TestErrors(RealDir);
  WriteLn(Passed, ' passed, ', Failed, ' failed');
  If Failed > 0 Then
    Halt(1);
End.
