{ SPDX-License-Identifier: GPL-3.0-or-later }
Program TestNDX;
{$I MKB.Def}

{ TestNDX - check the Index object (NDX reading) against the DBD::XBase test
  files in private-samples/ndx.  Expected values come from that project's
  5_ndx.t.

  Usage: testndx [folder [keep]]   (default private-samples/ndx; 'keep' leaves
  copies of the indexes it built as testndx_keep_*.ndx for inspection)
  Exit code: 0 = all passed, 1 = something failed.

  Files are opened read only (DBOpenRead / OpenIdxRead). }

Uses Dos, MKDBF, MKIdxNdx, MKString, MKFile;

Const
  MaxWalk = 5000;           {safety stop for runaway SeekNext loops}

Var
  Dir: String;
  Keep: Boolean;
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

{Walk the whole index from the first key, returning the DBF field 1 text of
 every record in index order, separated by spaces.  Also checks key order.}
Function WalkAll(Var Ix: NdxIdxObj; Var DB: DataBase; Var Count: LongInt;
                 Var Sorted: Boolean; NumKey: Boolean): String;
  Var
    Res: String;
    Rn: LongInt;
    PrevS, S: String;
    PrevN, N: Double;
    First: Boolean;

  Begin
  Res := '';
  Count := 0;
  Sorted := True;
  First := True;
  PrevS := '';
  PrevN := 0;
  Ix.SeekFirst;
  While (Ix.IdxError = 0) and (Count < MaxWalk) Do
    Begin
    Rn := Ix.GetCurrRecord;
    If NumKey Then
      Begin
      N := Ix.GetCurrKeyNum;
      If (Not First) and (N < PrevN) Then
        Sorted := False;
      PrevN := N;
      End
    Else
      Begin
      S := Ix.GetCurrKeyStr;
      If (Not First) and (S < PrevS) Then
        Sorted := False;
      PrevS := S;
      End;
    First := False;
    DB.GetRecord(Rn);
    If Count > 0 Then
      Res := Res + ' ';
    Res := Res + Trim(DB.GetField(1));
    Inc(Count);
    Ix.SeekNext;
    End;
  WalkAll := Res;
  End;

{From the current position, collect field 1 of the rest of the index}
Function WalkRest(Var Ix: NdxIdxObj; Var DB: DataBase; Var Count: LongInt): String;
  Var
    Res: String;

  Begin
  Res := '';
  Count := 0;
  While (Ix.IdxError = 0) and (Count < MaxWalk) Do
    Begin
    DB.GetRecord(Ix.GetCurrRecord);
    If Count > 0 Then
      Res := Res + ' ';
    Res := Res + Trim(DB.GetField(1));
    Inc(Count);
    Ix.SeekNext;
    End;
  WalkRest := Res;
  End;


Procedure CleanUp(Tag: String);
  Var
    F: File;
    i: Integer;

  Begin
  If Keep Then
    Begin
    If FileExist('testndx_tmp.ndx') Then
      If CopyFile('testndx_tmp.ndx', 'testndx_keep_' + Tag + '.ndx') Then;
    End;
  Assign(F, 'testndx_tmp.ndx');
  Erase(F);
  i := IoResult;
  End;

{Keep a copy of the index as it is now (only when run with 'keep')}
Procedure Snapshot(Tag: String);
  Begin
  If Keep Then
    If FileExist('testndx_tmp.ndx') Then
      If CopyFile('testndx_tmp.ndx', 'testndx_keep_' + Tag + '.ndx') Then;
  End;

Procedure Erase_(Name: String);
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

Function StrToFloatDefault(S: String): Double;
  Var
    D: Double;
    Code: Integer;

  Begin
  S := StripBoth(S, ' ');
  D := 0;
  If S <> '' Then
    Begin
    Val(S, D, Code);
    If Code <> 0 Then
      D := 0;
    End;
  StrToFloatDefault := D;
  End;

Procedure OpenPair(Base: String; Var DB: DataBase; Var Ix: NdxIdxObj);
  Begin
  DB.Init(Dir + '/' + Base);
  DB.DBOpenRead;
  Check(DB.DBError = 0, Base + ': DBF open, error ' + Long2Str(DB.DBError));
  Ix.Init(Dir + '/' + Base);
  Ix.OpenIdxRead;
  Check(Ix.IdxError = 0, Base + ': NDX open, error ' + Long2Str(Ix.IdxError));
  Check(Ix.IsReadOnly, Base + ': index should be read only');
  End;

Procedure TestChar;
  Const
    All = '1 1 10 10 15 1z 2 2 2h 2z 3 3 3a 4 4 4e 5 5 5b 6 6 6g 7 7 8 8 8d 9';
    From6g = '6g 7 7 8 8 8d 9';
  Var
    DB: DataBase;
    Ix: NdxIdxObj;
    Rn: LongInt;
    Ex, Sorted: Boolean;
    Cnt: LongInt;
    S: String;

  Begin
  WriteLn('ndx-char (character key)');
  OpenPair('ndx-char', DB, Ix);
  Check(Ix.Idx^.IdxHdr.KeyLgth = 78, 'key length ' + Long2Str(Ix.Idx^.IdxHdr.KeyLgth));
  Check(Ix.Idx^.IdxHdr.DataType = 0, 'data type ' + Long2Str(Ix.Idx^.IdxHdr.DataType));

  S := WalkAll(Ix, DB, Cnt, Sorted, False);
  Check(Cnt = 28, 'walk visited ' + Long2Str(Cnt) + ' keys, expected 28');
  Check(S = All, 'full walk order: got [' + S + ']');
  Check(Sorted, 'keys not ascending');

  Ix.FindKey('6g', Rn, Ex);
  Check(Ex, 'FindKey 6g exact match');
  S := WalkRest(Ix, DB, Cnt);
  Check(S = From6g, 'walk from 6g: got [' + S + ']');

  {6e does not exist: lands on the next key, 6g}
  Ix.FindKey('6e', Rn, Ex);
  Check(Not Ex, 'FindKey 6e should not be exact');
  S := WalkRest(Ix, DB, Cnt);
  Check(S = From6g, 'walk from 6e: got [' + S + ']');

  Ix.SeekLast;
  DB.GetRecord(Ix.GetCurrRecord);
  Check(Trim(DB.GetField(1)) = '9', 'SeekLast is 9, got ' + Trim(DB.GetField(1)));
  Ix.SeekPrior;
  DB.GetRecord(Ix.GetCurrRecord);
  Check(Trim(DB.GetField(1)) = '8d', 'SeekPrior from last is 8d, got ' + Trim(DB.GetField(1)));

  Ix.Done;
  DB.Done;
  End;

Procedure TestNum;
  Var
    DB: DataBase;
    Ix: NdxIdxObj;
    Rn: LongInt;
    Ex, Sorted: Boolean;
    Cnt, Same: LongInt;
    S: String;

  Begin
  WriteLn('ndx-num (numeric key)');
  OpenPair('ndx-num', DB, Ix);
  Check(Ix.Idx^.IdxHdr.DataType = 1, 'data type ' + Long2Str(Ix.Idx^.IdxHdr.DataType));

  S := WalkAll(Ix, DB, Cnt, Sorted, True);
  Check(Cnt = 594, 'walk visited ' + Long2Str(Cnt) + ' keys, expected 594');
  Check(Sorted, 'keys not ascending');

  Ix.FindNumKey(1042, Rn, Ex);
  Check(Ex, 'FindNumKey 1042 exact match');
  Same := 0;
  While (Ix.IdxError = 0) and (Ix.GetCurrKeyNum = 1042) and (Same < 100) Do
    Begin
    Inc(Same);
    DB.GetRecord(Ix.GetCurrRecord);
    Check(Trim(DB.GetField(1)) = '1042', 'record field is ' + Trim(DB.GetField(1)));
    Ix.SeekNext;
    End;
  Check(Same = 6, 'found ' + Long2Str(Same) + ' records for 1042, expected 6');

  Ix.Done;
  DB.Done;
  End;

Procedure TestDate;
  Const
    Want = '19971212 19971212 19971212 19971213 19971213 19971213 ' +
           '19971214 19971214 19971214 19971215 19971215 19971215 ' +
           '19971216 19971216 19971216';
  Var
    DB: DataBase;
    Ix: NdxIdxObj;
    Rn: LongInt;
    Ex, Sorted: Boolean;
    Cnt: LongInt;
    S: String;

  Begin
  WriteLn('ndx-date (date key, stored as Julian number)');
  OpenPair('ndx-date', DB, Ix);

  S := WalkAll(Ix, DB, Cnt, Sorted, True);
  Check(Cnt = 297, 'walk visited ' + Long2Str(Cnt) + ' keys, expected 297');
  Check(Sorted, 'keys not ascending');

  Ix.FindNumKey(2450795, Rn, Ex);
  Check(Ex, 'FindNumKey 2450795 (1997-12-12) exact match');
  S := WalkRest(Ix, DB, Cnt);
  Check(S = Want, 'walk from 1997-12-12: got [' + S + ']');

  Ix.Done;
  DB.Done;
  End;

{Indexes we create must have the same header geometry dBase wrote}
Procedure TestCreate;
  Var
    Ref, New_: NdxIdxObj;
    F: File;
    i: Integer;

  Begin
  WriteLn('IdxCreate header geometry');
  New_.Init('testndx_tmp');
  Ref.Init(Dir + '/ndx-char');
  Ref.OpenIdxRead;
  New_.IdxCreate('FIELD1', Ref.Idx^.IdxHdr.KeyLgth, Ref.Idx^.IdxHdr.DataType);
  Check(New_.IdxError = 0, 'create error ' + Long2Str(New_.IdxError));
  Check(New_.Idx^.IdxHdr.KeySize = Ref.Idx^.IdxHdr.KeySize,
        'char key size ' + Long2Str(New_.Idx^.IdxHdr.KeySize) + ', dBase wrote ' +
        Long2Str(Ref.Idx^.IdxHdr.KeySize));
  Check(New_.Idx^.IdxHdr.KeysPerNode = Ref.Idx^.IdxHdr.KeysPerNode,
        'char keys per node ' + Long2Str(New_.Idx^.IdxHdr.KeysPerNode) + ', dBase wrote ' +
        Long2Str(Ref.Idx^.IdxHdr.KeysPerNode));
  New_.Done;
  Ref.Done;
  Assign(F, 'testndx_tmp.ndx');
  Erase(F);
  i := IoResult;
  Ref.Init(Dir + '/ndx-num');
  Ref.OpenIdxRead;
  New_.Init('testndx_tmp');
  New_.IdxCreate('FIELD1', Ref.Idx^.IdxHdr.KeyLgth, Ref.Idx^.IdxHdr.DataType);
  Check(New_.Idx^.IdxHdr.KeySize = Ref.Idx^.IdxHdr.KeySize,
        'num key size ' + Long2Str(New_.Idx^.IdxHdr.KeySize) + ', dBase wrote ' +
        Long2Str(Ref.Idx^.IdxHdr.KeySize));
  Check(New_.Idx^.IdxHdr.KeysPerNode = Ref.Idx^.IdxHdr.KeysPerNode,
        'num keys per node ' + Long2Str(New_.Idx^.IdxHdr.KeysPerNode) + ', dBase wrote ' +
        Long2Str(Ref.Idx^.IdxHdr.KeysPerNode));
  New_.Done;
  Ref.Done;
  Erase(F);
  i := IoResult;
  End;


{ ---- key insertion ---- }

Const
  MaxN = 4000;

Var
  ExpS: Array[1..MaxN] of String[12];
  ExpN: Array[1..MaxN] of Double;
  Seen: Array[1..MaxN] of Byte;
  Seed: LongInt;

Function Rnd(Range: LongInt): LongInt;
  Begin
  Seed := (Seed * 1103515245 + 12345) And $7fffffff;
  Rnd := (Seed Shr 8) Mod Range;
  End;

{Walk the whole index, every record number once, keys ascending, right key}
Procedure VerifyAll(Var Ix: NdxIdxObj; NumKey: Boolean; Total, Base: LongInt; Msg: String);
  Var
    Cnt, i, Rn, Bad: LongInt;
    S, PS: String;
    N, PN: Double;
    Sorted: Boolean;

  Begin
  For i := 1 to MaxN Do
    Seen[i] := 0;
  Cnt := 0;
  Bad := 0;
  Sorted := True;
  PS := '';
  PN := -1E300;
  Ix.SeekFirst;
  While (Ix.IdxError = 0) and (Cnt <= Total + 5) Do
    Begin
    Rn := Ix.GetCurrRecord;
    If NumKey Then
      Begin
      N := Ix.GetCurrKeyNum;
      If N < PN Then
        Sorted := False;
      PN := N;
      If (Rn >= 1) and (Rn <= MaxN) Then
        Begin
        Inc(Seen[Rn]);
        If N <> ExpN[Rn] Then
          Inc(Bad);
        End;
      End
    Else
      Begin
      S := Ix.GetCurrKeyStr;
      If S < PS Then
        Sorted := False;
      PS := S;
      If (Rn >= 1) and (Rn <= MaxN) Then
        Begin
        Inc(Seen[Rn]);
        If Trim(S) <> ExpS[Rn] Then
          Inc(Bad);
        End;
      End;
    Inc(Cnt);
    Ix.SeekNext;
    End;
  Check(Cnt = Total, Msg + ': walked ' + Long2Str(Cnt) + ', expected ' + Long2Str(Total));
  Check(Sorted, Msg + ': keys not ascending');
  Check(Bad = 0, Msg + ': ' + Long2Str(Bad) + ' records with the wrong key');
  Bad := 0;
  For i := Base to Base + Total - 1 Do
    If Seen[i] <> 1 Then
      Inc(Bad);
  Check(Bad = 0, Msg + ': ' + Long2Str(Bad) + ' records missing or seen twice');
  End;

Procedure ChkErr(Var Ix: NdxIdxObj; Msg: String);
  Begin
  If Ix.IdxError <> 0 Then
    Check(False, Msg + ': error ' + Long2Str(Ix.IdxError));
  End;

{Order: 0 = ascending, 1 = descending, 2 = random with duplicates}
Procedure TestInsertChar(Order, N, KeyLen: Integer; Name: String);
  Var
    Ix: NdxIdxObj;
    i, k, Rn: LongInt;
    Ex: Boolean;
    Lvl: Word;
    Errs: LongInt;

  Begin
  WriteLn('insert char keys: ', Name);
  Seed := 12345 + Order;
  Ix.Init('testndx_tmp');
  Ix.IdxCreate('K', KeyLen, 0);
  Errs := 0;
  For i := 1 to N Do
    Begin
    Case Order of
      0: k := i;
      1: k := N + 1 - i;
      Else k := Rnd(N Div 3 + 1);
      End;
    ExpS[i] := 'K' + PadLeft(Long2Str(k), '0', 5);
    Ix.InsertKey(ExpS[i], i);
    If Ix.IdxError <> 0 Then
      Inc(Errs);
    End;
  Check(Errs = 0, Name + ': ' + Long2Str(Errs) + ' insert errors');
  VerifyAll(Ix, False, N, 1, Name);
  Lvl := Ix.Idx^.Level;
  Check(Lvl >= 3, Name + ': only ' + Long2Str(Lvl) + ' levels, wanted a deep tree');
  Errs := 0;
  For i := 1 to N Do
    Begin
    Ix.FindKey(ExpS[i], Rn, Ex);
    If Not Ex Then
      Inc(Errs);
    End;
  Check(Errs = 0, Name + ': ' + Long2Str(Errs) + ' keys not found by FindKey');
  Ix.Done;
  {read it back from disk}
  Ix.Init('testndx_tmp');
  Ix.OpenIdxRead;
  VerifyAll(Ix, False, N, 1, Name + ' (reopened)');
  Ix.Done;
  CleanUp(Name);
  End;

Procedure TestInsertNum(Order, N: Integer; Name: String);
  Var
    Ix: NdxIdxObj;
    i, Rn: LongInt;
    k: Double;
    Ex: Boolean;
    Errs: LongInt;

  Begin
  WriteLn('insert numeric keys: ', Name);
  Seed := 777 + Order;
  Ix.Init('testndx_tmp');
  Ix.IdxCreate('N', 8, 1);
  Errs := 0;
  For i := 1 to N Do
    Begin
    Case Order of
      0: k := i;
      1: k := N + 1 - i;
      Else k := Rnd(N Div 2) + Rnd(10) / 10;
      End;
    ExpN[i] := k;
    Ix.InsertNumKey(k, i);
    If Ix.IdxError <> 0 Then
      Inc(Errs);
    End;
  Check(Errs = 0, Name + ': ' + Long2Str(Errs) + ' insert errors');
  VerifyAll(Ix, True, N, 1, Name);
  Errs := 0;
  For i := 1 to N Do
    Begin
    Ix.FindNumKey(ExpN[i], Rn, Ex);
    If Not Ex Then
      Inc(Errs);
    End;
  Check(Errs = 0, Name + ': ' + Long2Str(Errs) + ' keys not found by FindNumKey');
  Ix.Done;
  Ix.Init('testndx_tmp');
  Ix.OpenIdxRead;
  VerifyAll(Ix, True, N, 1, Name + ' (reopened)');
  Ix.Done;
  CleanUp(Name);
  End;

{Add keys to a real dBase index (copy of ndx-num: record numbers 1..594)}
Procedure TestInsertIntoDBase;
  Var
    Ix: NdxIdxObj;
    i, Rn: LongInt;
    Ex: Boolean;
    Errs: LongInt;

  Begin
  WriteLn('insert into the dBase-written ndx-num.ndx (copy)');
  If Not CopyFile(Dir + '/ndx-num.ndx', 'testndx_tmp.ndx') Then
    Begin
    Check(False, 'could not copy ndx-num.ndx');
    Exit;
    End;
  Ix.Init('testndx_tmp');
  Ix.OpenIdx;
  Check(Ix.IdxError = 0, 'open read/write, error ' + Long2Str(Ix.IdxError));
  {expected keys: 594 existing ones are checked only by count/order, the new
   ones by record number 1000 and up}
  For i := 1 to MaxN Do
    Begin
    ExpN[i] := 0;
    Seen[i] := 0;
    End;
  Seed := 4242;
  Errs := 0;
  For i := 1 to 400 Do
    Begin
    ExpN[1000 + i] := 1001 + Rnd(100) + Rnd(10) / 10;
    Ix.InsertNumKey(ExpN[1000 + i], 1000 + i);
    If Ix.IdxError <> 0 Then
      Inc(Errs);
    End;
  Check(Errs = 0, Long2Str(Errs) + ' insert errors');
  Ix.SeekFirst;
  Rn := 0;
  Errs := 0;
  i := 0;
  Ex := True;
  While (Ix.IdxError = 0) and (i < 2000) Do
    Begin
    Inc(i);
    If Ix.GetCurrRecord > 1000 Then
      Begin
      Inc(Rn);
      If Ix.GetCurrKeyNum <> ExpN[Ix.GetCurrRecord] Then
        Inc(Errs);
      End;
    Ix.SeekNext;
    End;
  Check(i = 594 + 400, 'walked ' + Long2Str(i) + ', expected 994');
  Check(Rn = 400, 'saw ' + Long2Str(Rn) + ' of the 400 new records');
  Check(Errs = 0, Long2Str(Errs) + ' new records with the wrong key');
  Ix.Done;
  Ix.Init('testndx_tmp');
  Ix.OpenIdxRead;
  i := 0;
  Ix.SeekFirst;
  While (Ix.IdxError = 0) and (i < 2000) Do
    Begin
    Inc(i);
    Ix.SeekNext;
    End;
  Check(i = 994, 'reopened walk saw ' + Long2Str(i) + ', expected 994');
  Ix.Done;
  CleanUp('dbase-copy-ins');
  End;

Procedure TestInsertErrors;
  Var
    Ix: NdxIdxObj;

  Begin
  WriteLn('insert error handling');
  Ix.Init('testndx_tmp');
  Ix.IdxCreate('N', 8, 1);
  Ix.InsertKey('abc', 1);
  Check(Ix.IdxError = 1050, 'char key into numeric index gives ' + Long2Str(Ix.IdxError));
  Ix.Done;
  CleanUp('errors');
  Ix.Init(Dir + '/ndx-num');
  Ix.OpenIdxRead;
  Ix.InsertNumKey(5, 1);
  Check(Ix.IdxError = 1090, 'insert into read only index gives ' + Long2Str(Ix.IdxError));
  Ix.Done;
  Ix.Init('testndx_none');
  Ix.InsertNumKey(5, 1);
  Check(Ix.IdxError = 1210, 'insert into unopened index gives ' + Long2Str(Ix.IdxError));
  Ix.Done;
  End;

{ ---- key deletion ---- }

Var
  Gone: Array[1..MaxN] of Boolean;

{Like VerifyAll, but records flagged in Gone must be absent}
Procedure VerifyAlive(Var Ix: NdxIdxObj; NumKey: Boolean; N: LongInt; Msg: String);
  Var
    Cnt, i, Rn, Bad, Alive: LongInt;
    S, PS: String;
    V, PN: Double;
    Sorted: Boolean;

  Begin
  Alive := 0;
  For i := 1 to N Do
    Begin
    Seen[i] := 0;
    If Not Gone[i] Then
      Inc(Alive);
    End;
  Ix.Idx^.Level := 1;
  Ix.GetNode(Ix.GetRootNode);
  If Ix.Idx^.Node^.NumItems = 0 Then
    Begin
    Check(Alive = 0, Msg + ': index is empty but ' + Long2Str(Alive) + ' records should be in it');
    Exit;
    End;
  Cnt := 0;
  Bad := 0;
  Sorted := True;
  PS := '';
  PN := -1E300;
  Ix.SeekFirst;
  While (Ix.IdxError = 0) and (Cnt <= Alive + 5) Do
    Begin
    Rn := Ix.GetCurrRecord;
    If NumKey Then
      Begin
      V := Ix.GetCurrKeyNum;
      If V < PN Then
        Sorted := False;
      PN := V;
      If (Rn >= 1) and (Rn <= N) Then
        Begin
        Inc(Seen[Rn]);
        If V <> ExpN[Rn] Then
          Inc(Bad);
        End;
      End
    Else
      Begin
      S := Ix.GetCurrKeyStr;
      If S < PS Then
        Sorted := False;
      PS := S;
      If (Rn >= 1) and (Rn <= N) Then
        Begin
        Inc(Seen[Rn]);
        If Trim(S) <> ExpS[Rn] Then
          Inc(Bad);
        End;
      End;
    Inc(Cnt);
    Ix.SeekNext;
    End;
  Check(Cnt = Alive, Msg + ': walked ' + Long2Str(Cnt) + ', expected ' + Long2Str(Alive));
  Check(Sorted, Msg + ': keys not ascending');
  Check(Bad = 0, Msg + ': ' + Long2Str(Bad) + ' records with the wrong key');
  Bad := 0;
  For i := 1 to N Do
    If (Gone[i] and (Seen[i] <> 0)) or ((Not Gone[i]) and (Seen[i] <> 1)) Then
      Inc(Bad);
  Check(Bad = 0, Msg + ': ' + Long2Str(Bad) + ' records wrongly present or missing');
  End;

{Delete one record from the index by its expected key}
Procedure DelRec(Var Ix: NdxIdxObj; NumKey: Boolean; Rec: LongInt; Var Errs: LongInt);
  Begin
  If NumKey Then
    Ix.DeleteNumKey(ExpN[Rec], Rec)
  Else
    Ix.DeleteKey(ExpS[Rec], Rec);
  If Ix.IdxError <> 0 Then
    Inc(Errs);
  Gone[Rec] := True;
  End;

{Build an index of N keys, delete them in the given order, checking as we go.
 Order: 0 = insertion order, 1 = reverse, 2 = random.  Survive = how many are left.}
Procedure TestDelete(NumKey: Boolean; Order, N, KeyLen, Survive: Integer; Name: String);
  Var
    Ix: NdxIdxObj;
    i, k, a, t, Errs, Step, Todo, Kpn, Nodes, MaxDepth: LongInt;
    Perm: Array[1..MaxN] of Integer;

  Begin
  WriteLn('delete ', Name);
  Seed := 999 + Order + N;
  Ix.Init('testndx_tmp');
  If NumKey Then
    Ix.IdxCreate('N', 8, 1)
  Else
    Ix.IdxCreate('K', KeyLen, 0);
  For i := 1 to N Do
    Begin
    Gone[i] := False;
    Perm[i] := i;
    k := Rnd(N Div 3 + 1);                 {plenty of duplicates}
    If NumKey Then
      Begin
      ExpN[i] := k + Rnd(4) / 4;
      Ix.InsertNumKey(ExpN[i], i);
      End
    Else
      Begin
      ExpS[i] := 'K' + PadLeft(Long2Str(k), '0', 5);
      Ix.InsertKey(ExpS[i], i);
      End;
    End;
  If Order = 1 Then
    For i := 1 to N Do
      Perm[i] := N + 1 - i;
  If Order = 2 Then
    For i := N Downto 2 Do
      Begin
      a := Rnd(i) + 1;
      t := Perm[i];
      Perm[i] := Perm[a];
      Perm[a] := t;
      End;
  Errs := 0;
  Todo := N - Survive;
  Step := Todo Div 4;
  If Step < 1 Then
    Step := 1;
  For i := 1 to Todo Do
    Begin
    DelRec(Ix, NumKey, Perm[i], Errs);
    If (i Mod Step = 0) and (i < Todo) Then
      VerifyAlive(Ix, NumKey, N, Name + ' after ' + Long2Str(i));
    End;
  Check(Errs = 0, Name + ': ' + Long2Str(Errs) + ' delete errors');
  VerifyAlive(Ix, NumKey, N, Name + ' final');
  {every node but the root is at least half full, so the tree must have shrunk}
  If Survive > 0 Then
    Begin
    Kpn := Ix.Idx^.IdxHdr.KeysPerNode;
    Nodes := (Survive + (Kpn + 1) Div 2 - 1) Div ((Kpn + 1) Div 2);   {most leaves allowed}
    MaxDepth := 1;
    While Nodes > 1 Do
      Begin
      Nodes := (Nodes + Kpn Div 2) Div (Kpn Div 2 + 1);                 {fewest children per branch}
      Inc(MaxDepth);
      End;
    Ix.SeekFirst;
    Check(Ix.Idx^.Level <= MaxDepth, Name + ': tree is ' + Long2Str(Ix.Idx^.Level) +
          ' levels deep for ' + Long2Str(Survive) + ' keys, should be at most ' + Long2Str(MaxDepth));
    End;
  Ix.Done;
  Snapshot('afterdel-' + Name);
  Ix.Init('testndx_tmp');
  Ix.OpenIdxRead;
  VerifyAlive(Ix, NumKey, N, Name + ' (reopened)');
  Ix.Done;

  {put the deleted ones back: the tree must take them}
  If Survive < N Then
    Begin
    Ix.Init('testndx_tmp');
    Ix.OpenIdx;
    For i := 1 to Todo Do
      Begin
      If NumKey Then
        Ix.InsertNumKey(ExpN[Perm[i]], Perm[i])
      Else
        Ix.InsertKey(ExpS[Perm[i]], Perm[i]);
      Gone[Perm[i]] := False;
      End;
    VerifyAlive(Ix, NumKey, N, Name + ' re-inserted');
    Ix.Done;
    End;
  CleanUp('del-' + Name);
  End;

{Delete keys from a copy of the dBase-written ndx-num.ndx}
Procedure TestDeleteFromDBase;
  Var
    Ix: NdxIdxObj;
    i, a, Errs, Cnt: LongInt;
    Key: Array[1..600] of Double;
    Recs: Array[1..600] of LongInt;

  Begin
  WriteLn('delete from the dBase-written ndx-num.ndx (copy)');
  If Not CopyFile(Dir + '/ndx-num.ndx', 'testndx_tmp.ndx') Then
    Begin
    Check(False, 'could not copy ndx-num.ndx');
    Exit;
    End;
  Ix.Init('testndx_tmp');
  Ix.OpenIdx;
  Cnt := 0;
  Ix.SeekFirst;
  While (Ix.IdxError = 0) and (Cnt < 600) Do
    Begin
    Inc(Cnt);
    Key[Cnt] := Ix.GetCurrKeyNum;
    Recs[Cnt] := Ix.GetCurrRecord;
    Ix.SeekNext;
    End;
  Check(Cnt = 594, 'read ' + Long2Str(Cnt) + ' keys from the copy');
  For i := 1 to 594 Do
    Begin
    ExpN[Recs[i]] := Key[i];
    Gone[Recs[i]] := False;
    End;
  Seed := 31337;
  Errs := 0;
  For i := 1 to 400 Do
    Begin
    a := Rnd(594) + 1;                    {pick records that are still there}
    While Gone[a] Do
      a := a Mod 594 + 1;
    DelRec(Ix, True, a, Errs);
    End;
  Check(Errs = 0, Long2Str(Errs) + ' delete errors');
  VerifyAlive(Ix, True, 594, 'dbase copy');
  Ix.Done;
  Snapshot('afterdel-dbase-copy');
  CleanUp('dbase-copy-del');
  End;

Procedure TestDeleteErrors;
  Var
    Ix: NdxIdxObj;

  Begin
  WriteLn('delete error handling');
  Ix.Init('testndx_tmp');
  Ix.IdxCreate('K', 10, 0);
  Ix.InsertKey('ABC', 5);
  Ix.DeleteKey('ABC', 6);
  Check(Ix.IdxError = 1110, 'right key, wrong record gives ' + Long2Str(Ix.IdxError));
  Ix.DeleteKey('XYZ', 5);
  Check(Ix.IdxError = 1110, 'missing key gives ' + Long2Str(Ix.IdxError));
  Ix.DeleteNumKey(1, 5);
  Check(Ix.IdxError = 1050, 'numeric delete on char index gives ' + Long2Str(Ix.IdxError));
  Ix.DeleteKey('abc', 5);
  Check(Ix.IdxError = 1110, 'case differs: not the same key, gives ' + Long2Str(Ix.IdxError));
  Ix.DeleteKey('ABC', 5);
  Check(Ix.IdxError = 0, 'delete of the only key, error ' + Long2Str(Ix.IdxError));
  Ix.DeleteKey('ABC', 5);
  Check(Ix.IdxError = 1110, 'delete again gives ' + Long2Str(Ix.IdxError));
  Ix.InsertKey('AAA', 7);
  Check(Ix.IdxError = 0, 'insert into the emptied index, error ' + Long2Str(Ix.IdxError));
  Ix.Done;
  CleanUp('del-errors');
  Ix.Init(Dir + '/ndx-num');
  Ix.OpenIdxRead;
  Ix.DeleteNumKey(1001, 1);
  Check(Ix.IdxError = 1090, 'delete from read only index gives ' + Long2Str(Ix.IdxError));
  Ix.Done;
  Ix.Init('testndx_none');
  Ix.DeleteNumKey(1, 1);
  Check(Ix.IdxError = 1210, 'delete from unopened index gives ' + Long2Str(Ix.IdxError));
  Ix.Done;
  End;

{ ---- compacting and reindexing ---- }

Var
  AlphaDir: String;

{Order sensitive checksum over every (key, record number) pair in the index}
Function Fingerprint(Var Ix: NdxIdxObj; Var Count: LongInt): LongInt;
  Var
    h: LongInt;
    Ctr, i, KS, KL: Word;
    Rn: LongInt;
    Empty: Boolean;

  Procedure Mix(b: Byte);
    Begin
    h := (h Xor b) * 16777619;
    h := h And $7fffffff;
    End;

  Begin
  h := 2166136261 And $7fffffff;
  Count := 0;
  KS := Ix.Idx^.IdxHdr.KeySize;
  KL := Ix.Idx^.IdxHdr.KeyLgth;
  Ix.GetNode(Ix.GetRootNode);
  Empty := (Ix.Idx^.Node^.NumItems = 0) and (PLongInt(@Ix.Idx^.Node^.Data)^ = 0);
  If Not Empty Then
    Begin
    Ix.SeekFirst;
    While (Ix.IdxError = 0) and (Count < 10000000) Do
      Begin
      Ctr := Ix.GetCurrCtr;
      For i := 0 to KL - 1 Do
        Mix(Ix.Idx^.Node^.Data[(Ctr - 1) * KS + 9 + i]);
      Rn := Ix.GetCurrRecord;
      For i := 0 to 3 Do
        Mix((Rn Shr (8 * i)) And $ff);
      Inc(Count);
      Ix.SeekNext;
      End;
    End;
  Fingerprint := h;
  End;

Function FileBlocks(Name: String): LongInt;
  Begin
  FileBlocks := SizeFile(Name) Div 512;
  End;

{Insert + delete heavily, then compact: same contents, fewer blocks, still usable}
Procedure TestCompactEdited(NumKey: Boolean; N, KeyLen, Survive: Integer; Name: String);
  Var
    Ix: NdxIdxObj;
    i, k, a, t, Errs, Before, After: LongInt;
    Perm: Array[1..MaxN] of Integer;
    F1, F2, C1, C2: LongInt;

  Begin
  WriteLn('compact after edits: ', Name);
  Seed := 2024 + N;
  Ix.Init('testndx_tmp');
  If NumKey Then
    Ix.IdxCreate('N', 8, 1)
  Else
    Ix.IdxCreate('K', KeyLen, 0);
  For i := 1 to N Do
    Begin
    Gone[i] := False;
    Perm[i] := i;
    k := Rnd(N Div 3 + 1);
    If NumKey Then
      Begin
      ExpN[i] := k + Rnd(4) / 4;
      Ix.InsertNumKey(ExpN[i], i);
      End
    Else
      Begin
      ExpS[i] := 'K' + PadLeft(Long2Str(k), '0', 5);
      Ix.InsertKey(ExpS[i], i);
      End;
    End;
  For i := N Downto 2 Do
    Begin
    a := Rnd(i) + 1;
    t := Perm[i];
    Perm[i] := Perm[a];
    Perm[a] := t;
    End;
  Errs := 0;
  For i := 1 to N - Survive Do
    DelRec(Ix, NumKey, Perm[i], Errs);
  Check(Errs = 0, Name + ': ' + Long2Str(Errs) + ' delete errors');
  F1 := Fingerprint(Ix, C1);
  Before := FileBlocks('testndx_tmp.ndx');
  Ix.Compact;
  Check(Ix.IdxError = 0, Name + ': Compact error ' + Long2Str(Ix.IdxError));
  F2 := Fingerprint(Ix, C2);
  After := FileBlocks('testndx_tmp.ndx');
  Check(C1 = Survive, Name + ': ' + Long2Str(C1) + ' keys before, expected ' + Long2Str(Survive));
  Check(C2 = C1, Name + ': ' + Long2Str(C2) + ' keys after compacting, ' + Long2Str(C1) + ' before');
  Check(F1 = F2, Name + ': contents changed by Compact');
  Check(After < Before, Name + ': file did not shrink (' + Long2Str(Before) + ' -> ' + Long2Str(After) + ' blocks)');
  VerifyAlive(Ix, NumKey, N, Name + ' compacted');
  Snapshot('compacted-' + Name);
  {still a working index}
  For i := 1 to N - Survive Do
    Begin
    If NumKey Then
      Ix.InsertNumKey(ExpN[Perm[i]], Perm[i])
    Else
      Ix.InsertKey(ExpS[Perm[i]], Perm[i]);
    Gone[Perm[i]] := False;
    End;
  VerifyAlive(Ix, NumKey, N, Name + ' compacted, then refilled');
  For i := 1 to N Div 2 Do
    DelRec(Ix, NumKey, i, Errs);
  VerifyAlive(Ix, NumKey, N, Name + ' compacted, then thinned');
  Ix.Done;
  Ix.Init('testndx_tmp');
  Ix.OpenIdxRead;
  VerifyAlive(Ix, NumKey, N, Name + ' (reopened)');
  Ix.Done;
  CleanUp('compact-' + Name);
  End;

{Compact a copy of a real index and compare contents}
Procedure TestCompactReal(Path: String);
  Var
    Ix: NdxIdxObj;
    F1, F2, C1, C2, Before, After: LongInt;

  Begin
  If Not CopyFile(Path, 'testndx_tmp.ndx') Then
    Begin
    Check(False, 'could not copy ' + Path);
    Exit;
    End;
  Ix.Init('testndx_tmp');
  Ix.OpenIdx;
  F1 := Fingerprint(Ix, C1);
  Before := FileBlocks('testndx_tmp.ndx');
  Ix.Compact;
  Check(Ix.IdxError = 0, Path + ': Compact error ' + Long2Str(Ix.IdxError));
  F2 := Fingerprint(Ix, C2);
  After := FileBlocks('testndx_tmp.ndx');
  Check(C2 = C1, Path + ': ' + Long2Str(C2) + ' keys after, ' + Long2Str(C1) + ' before');
  Check(F1 = F2, Path + ': contents changed');
  Check(After <= Before, Path + ': grew from ' + Long2Str(Before) + ' to ' + Long2Str(After) + ' blocks');
  Ix.Done;
  Ix.Init('testndx_tmp');
  Ix.OpenIdxRead;
  F2 := Fingerprint(Ix, C2);
  Check((F1 = F2) and (C1 = C2), Path + ': contents differ after reopening');
  Ix.Done;
  Snapshot('compacted-real-' + Long2Str(C1) + '-' + Long2Str(Before));
  CleanUp('compact-real');
  End;

{Rebuild a copy of a real index from its DBF and compare with what the
 other product wrote}
Procedure TestReindexReal(DBName, NdxPath: String; FldNum: Word);
  Var
    Ix: NdxIdxObj;
    DB: DataBase;
    F1, F2, C1, C2: LongInt;

  Begin
  If Not CopyFile(NdxPath, 'testndx_tmp.ndx') Then
    Begin
    Check(False, 'could not copy ' + NdxPath);
    Exit;
    End;
  DB.Init(DBName);
  DB.DBOpenRead;
  If DB.DBError <> 0 Then
    Begin
    Check(False, DBName + ': open error ' + Long2Str(DB.DBError));
    Exit;
    End;
  Ix.Init('testndx_tmp');
  Ix.OpenIdx;
  F1 := Fingerprint(Ix, C1);
  If FldNum > 0 Then
    Ix.ReindexField(DB, FldNum, True)            {Alpha Four keeps its keys in capitals}
  Else
    Ix.Reindex(DB);
  Check(Ix.IdxError = 0, NdxPath + ': Reindex error ' + Long2Str(Ix.IdxError));
  F2 := Fingerprint(Ix, C2);
  Check(C2 = C1, NdxPath + ': ' + Long2Str(C2) + ' keys rebuilt, ' + Long2Str(C1) + ' in the original');
  Check(F1 = F2, NdxPath + ': rebuilt index differs from the original');
  Snapshot('reindexed-' + Long2Str(C1) + '-' + Long2Str(F2 Mod 100000));
  Ix.Done;
  DB.Done;
  CleanUp('reindex');
  End;

Procedure TestRebuildErrors;
  Var
    Ix: NdxIdxObj;
    DB: DataBase;
    Cnt: LongInt;

  Begin
  WriteLn('compact / reindex error handling');
  Ix.Init(Dir + '/ndx-num');
  Ix.OpenIdxRead;
  Ix.Compact;
  Check(Ix.IdxError = 1090, 'Compact on read only index gives ' + Long2Str(Ix.IdxError));
  Ix.Done;
  Ix.Init('testndx_none');
  Ix.Compact;
  Check(Ix.IdxError = 1210, 'Compact on unopened index gives ' + Long2Str(Ix.IdxError));
  Ix.Done;
  DB.Init(Dir + '/ndx-char');
  DB.DBOpenRead;
  Ix.Init('testndx_tmp');
  Ix.IdxCreate('V1+V2', 8, 1);
  Ix.Reindex(DB);
  Check(Ix.IdxError = 1301, 'expression with an unknown field gives ' + Long2Str(Ix.IdxError));
  Ix.ReindexField(DB, 1, False);
  Check(Ix.IdxError = 1050, 'numeric index from a character field gives ' + Long2Str(Ix.IdxError));
  Ix.ReindexField(DB, 9, False);
  Check(Ix.IdxError = 1020, 'field number out of range gives ' + Long2Str(Ix.IdxError));
  Ix.Done;
  CleanUp('rebuild-errors');
  {UPPER(field) is understood}
  Ix.Init('testndx_tmp');
  Ix.IdxCreate('UPPER(V1)', 78, 0);
  Ix.Reindex(DB);
  Check(Ix.IdxError = 0, 'Reindex of UPPER(V1) gives ' + Long2Str(Ix.IdxError));
  Check(Fingerprint(Ix, Cnt) <> 0, 'fingerprint');
  Check(Cnt = 28, 'UPPER(V1) index has ' + Long2Str(Cnt) + ' keys, expected 28');
  Ix.Done;
  DB.Done;
  CleanUp('rebuild-upper');
  {a new empty index compacts to an empty index}
  Ix.Init('testndx_tmp');
  Ix.IdxCreate('K', 10, 0);
  Ix.Compact;
  Check(Ix.IdxError = 0, 'Compact of an empty index gives ' + Long2Str(Ix.IdxError));
  Ix.InsertKey('ABC', 1);
  Check(Ix.IdxError = 0, 'insert after compacting an empty index gives ' + Long2Str(Ix.IdxError));
  Ix.Done;
  CleanUp('empty');
  End;

Procedure TestRebuilds;
  Const
    Reals: Array[1..3] of String[12] = ('ndx-char', 'ndx-num', 'ndx-date');
    Alpha: Array[1..4] of String[24] = ('ZIPS_ZIP', 'ZIPS_CTY', 'SALDEPT', 'SALNAME');
    AlphaDB: Array[1..4] of String[12] = ('ZIPSMALL', 'ZIPSMALL', 'SALARY', 'SALARY');
    AlphaFld: Array[1..4] of Word = (0, 1, 4, 3);       {0: the index expression names a field}
  Var
    i: Integer;
    T: SearchRec;

  Begin
  AlphaDir := Dir + '/../alpha4v2';
  TestCompactEdited(False, 900, 100, 150, 'char');
  TestCompactEdited(False, 1500, 20, 600, 'char 20 byte');
  TestCompactEdited(True, 3000, 8, 400, 'numeric');
  TestCompactEdited(True, 2000, 8, 0, 'numeric to empty');
  WriteLn('compact the real indexes (copies)');
  For i := 1 to 3 Do
    TestCompactReal(Dir + '/' + Reals[i] + '.ndx');
  If FileExist(AlphaDir + '/ZIPS_ZIP.NDX') Then
    Begin
    FindFirst(AlphaDir + '/*.NDX', AnyFile, T);
    While DosError = 0 Do
      Begin
      TestCompactReal(AlphaDir + '/' + T.Name);
      FindNext(T);
      End;
    FindClose(T);
    End;
  WriteLn('reindex the real indexes (copies) from their DBFs');
  For i := 1 to 3 Do
    TestReindexReal(Dir + '/' + Reals[i], Dir + '/' + Reals[i] + '.ndx', 0);
  If FileExist(AlphaDir + '/ZIPS_ZIP.NDX') Then
    For i := 1 to 4 Do
      TestReindexReal(AlphaDir + '/' + AlphaDB[i], AlphaDir + '/' + Alpha[i] + '.NDX', AlphaFld[i]);
  TestRebuildErrors;
  End;

{ ---- NDX indexes over dBase II tables ---- }

{The index code only meets the table through DataBase, so a dBase II table
 should work like any other.  Check it on the real dBase II file and on one
 made here.}
{ ---- Build: any expression MKExpr knows, and the file the same as a real dBase one ---- }

Type
  RecList = Array[1..700] of LongInt;

Procedure ListRecs(Var Ix: NdxIdxObj; Var L: RecList; Var N: LongInt);
  Begin
  N := 0;
  Ix.SeekFirst;
  While (Ix.IdxError = 0) and (N < 700) Do
    Begin
    Inc(N);
    L[N] := Ix.GetCurrRecord;
    Ix.SeekNext;
    End;
  End;

Procedure BuildLikeReal(DBName, Expr: String; Total: Word);
  Var
    DB: DataBase;
    Real, Mine: NdxIdxObj;
    A, B: RecList;
    NA, NB, i, Bad: LongInt;

  Begin
  WriteLn('Build from the expression ', Expr, ' on ', DBName, ' against the dBase index');
  DB.Init(Dir + '/' + DBName);
  DB.DBOpenRead;
  Real.Init(Dir + '/' + DBName);
  Real.OpenIdxRead;
  ListRecs(Real, B, NA);
  Mine.Init('testndx_build');
  Mine.AddTag('', Expr, '', 0, False);
  Check(Mine.IdxError = 0, 'AddTag, error ' + Long2Str(Mine.IdxError));
  Mine.Build(DB);
  Check(Mine.IdxError = 0, 'Build, error ' + Long2Str(Mine.IdxError));
  Check(Not Mine.IsOpen, 'Build leaves the file closed');
  Mine.OpenIdxRead;
  Check(Mine.IdxError = 0, 'open what was built, error ' + Long2Str(Mine.IdxError));
  Check((Mine.GetKeyLength = Real.GetKeyLength) and (Mine.GetKeyType = Real.GetKeyType),
        'key length ' + Long2Str(Mine.GetKeyLength) + ' type ' + Mine.GetKeyType + ', dBase has ' +
        Long2Str(Real.GetKeyLength) + ' ' + Real.GetKeyType);
  Check(Mine.GetKeyExpr = Expr, 'expression kept: ' + Mine.GetKeyExpr);
  ListRecs(Mine, A, NB);
  Bad := 0;
  For i := 1 to NA Do
    If A[i] <> B[i] Then
      Inc(Bad);
  Check((NA = Total) and (NB = Total) and (Bad = 0), Long2Str(NB) + ' keys, ' + Long2Str(Bad) + ' in a different place than in the dBase index');
  Mine.Done;
  Real.Done;
  DB.Done;
  End;

Procedure TestBuildExpr;
  Var
    DB: DataBase;
    Ix: NdxIdxObj;
    N, Bad, Code: LongInt;
    K, PK: String;
    V: Double;

  Begin
  BuildLikeReal('ndx-char', 'V1', 28);
  BuildLikeReal('ndx-num', 'FIELD1', 594);
  BuildLikeReal('ndx-date', 'FIELD1', 297);
  WriteLn('Build from expressions that are not a field');
  DB.Init(Dir + '/ndx-char');
  DB.DBOpenRead;
  Ix.Init('testndx_build2');
  Ix.AddTag('', 'LEFT(V1,2)', '', 0, False);
  Ix.Build(DB);
  Check(Ix.IdxError = 0, 'LEFT(V1,2), error ' + Long2Str(Ix.IdxError));
  Ix.OpenIdxRead;
  Check((Ix.GetKeyLength = 2) and (Ix.GetKeyType = 'C'), 'key length ' + Long2Str(Ix.GetKeyLength));
  N := 0;
  Bad := 0;
  PK := '';
  Ix.SeekFirst;
  While (Ix.IdxError = 0) and (N < 100) Do
    Begin
    Inc(N);
    K := Ix.GetCurrKeyStr;
    DB.GetRecord(Ix.GetCurrRecord);
    If K <> Copy(DB.GetField(1) + '  ', 1, 2) Then
      Inc(Bad);
    If K < PK Then
      Inc(Bad);
    PK := K;
    Ix.SeekNext;
    End;
  Check((N = 28) and (Bad = 0), 'LEFT(V1,2): ' + Long2Str(N) + ' keys, ' + Long2Str(Bad) + ' wrong');
  Ix.Done;
  DB.Done;
  DB.Init(Dir + '/ndx-num');
  DB.DBOpenRead;
  Ix.Init('testndx_build3');
  Ix.AddTag('', 'FIELD1*2+1', '', 0, False);
  Ix.Build(DB);
  Check(Ix.IdxError = 0, 'FIELD1*2+1, error ' + Long2Str(Ix.IdxError));
  Ix.OpenIdxRead;
  N := 0;
  Bad := 0;
  Ix.SeekFirst;
  While (Ix.IdxError = 0) and (N < 700) Do
    Begin
    Inc(N);
    DB.GetRecord(Ix.GetCurrRecord);
    Val(Trim(DB.GetField(1)), V, Code);
    If Abs(Ix.GetCurrKeyNum - (V * 2 + 1)) > 0.001 Then
      Inc(Bad);
    Ix.SeekNext;
    End;
  Check((N = 594) and (Bad = 0), 'FIELD1*2+1: ' + Long2Str(N) + ' keys, ' + Long2Str(Bad) + ' wrong');
  Ix.Done;
  {Reindex now copes with such an expression too}
  Ix.Init('testndx_build3');
  Ix.OpenIdx;
  Ix.Reindex(DB);
  Check(Ix.IdxError = 0, 'Reindex of FIELD1*2+1, error ' + Long2Str(Ix.IdxError));
  Ix.SeekFirst;
  Check((Ix.IdxError = 0) and (Abs(Ix.GetCurrKeyNum - 2003) < 0.001), 'first key after Reindex: ' + Long2Str(Round(Ix.GetCurrKeyNum)));
  Ix.Done;
  DB.Done;
  {what an NDX cannot hold}
  Ix.Init('testndx_build4');
  Ix.AddTag('', 'V1', 'V1 > ''A''', 0, False);
  Check(Ix.IdxError = 1190, 'a FOR condition is refused, error ' + Long2Str(Ix.IdxError));
  Ix.AddTag('', 'V1', '', 0, True);
  Check(Ix.IdxError = 1190, 'a unique tag is refused, error ' + Long2Str(Ix.IdxError));
  Ix.AddTag('', 'V1', '', 0, False);
  Ix.AddTag('', 'V1', '', 0, False);
  Check(Ix.IdxError = 1170, 'a second tag is refused, error ' + Long2Str(Ix.IdxError));
  Ix.ClearTags;
  DB.Init(Dir + '/ndx-char');
  DB.DBOpenRead;
  Ix.Build(DB);
  Check(Ix.IdxError = 1173, 'Build without a tag gives ' + Long2Str(Ix.IdxError));
  Ix.AddTag('', 'NOSUCH', '', 0, False);
  Ix.Build(DB);
  Check(Ix.IdxError <> 0, 'Build with an unknown field gives ' + Long2Str(Ix.IdxError));
  Ix.Done;
  DB.Done;
  End;

Procedure TestDBase2Index;
  Var
    DB, T2: DataBase;
    Ix, Ix2: NdxIdxObj;
    Seq: String;
    i, Cnt, F1, F2, C1, C2, Rn: LongInt;
    K: Double;
    Ex: Boolean;
    Path: String;

  Function Walk(Var X: NdxIdxObj; Numeric: Boolean): String;
    Var
      S: String;

    Begin
    S := '';
    X.SeekFirst;
    While X.IdxError = 0 Do
      Begin
      If S <> '' Then
        S := S + ' ';
      S := S + Long2Str(X.GetCurrRecord);
      X.SeekNext;
      End;
    Walk := S;
    End;

  Begin
  WriteLn('NDX indexes over dBase II tables');
  Path := Dir + '/../dbase_02';
  DB.Init(Path);
  DB.DBOpenRead;
  Check((DB.DBError = 0) and DB.IsDBase2, 'dbase_02 opens as dBase II');
  If DB.DBError = 0 Then
    Begin
    {character key: LAST}
    Ix.Init('testndx_tmp');
    Ix.IdxCreate('LAST', 10, 0);
    Ix.Reindex(DB);
    Check(Ix.IdxError = 0, 'Reindex on LAST, error ' + Long2Str(Ix.IdxError));
    Seq := Walk(Ix, False);
    Check(Seq = '8 9 6 2 4 1 7 3 5', 'LAST order: [' + Seq + ']');
    Snapshot('dbase2-last');
    Ix.Done;
    CleanUp('dbase2-last');
    {numeric key with a colon in the field name: EMP:NMBR}
    Ix.Init('testndx_tmp');
    Ix.IdxCreate('EMP:NMBR', 8, 1);
    Ix.Reindex(DB);
    Check(Ix.IdxError = 0, 'Reindex on EMP:NMBR, error ' + Long2Str(Ix.IdxError));
    Seq := Walk(Ix, True);
    Check(Seq = '1 2 3 4 5 6 7 8 9', 'EMP:NMBR order: [' + Seq + ']');
    Ix.FindNumKey(7, Rn, Ex);
    Check(Ex and (Rn = 5), 'FindNumKey 7 is record 5: ' + Long2Str(Rn));
    Ix.Done;
    CleanUp('dbase2-emp');
    {numeric key with decimals: PAYRATE}
    Ix.Init('testndx_tmp');
    Ix.IdxCreate('PAYRATE', 8, 1);
    Ix.Reindex(DB);
    Check(Ix.IdxError = 0, 'Reindex on PAYRATE, error ' + Long2Str(Ix.IdxError));
    Seq := Walk(Ix, True);
    Check(Seq = '8 9 2 1 3 6 5 7 4', 'PAYRATE order: [' + Seq + ']');
    Ix.FindNumKey(18, Rn, Ex);
    Check(Ex and (Rn = 3), 'FindNumKey 18 is record 3: ' + Long2Str(Rn));
    Ix.Done;
    CleanUp('dbase2-pay');
    DB.Done;
    End;

  {a dBase II table made here, with the index kept up as records go in}
  Seed := 99;
  T2.Init('testndx_t2');
  T2.AddCharField('NAME', 10);
  T2.AddNumField('QTY', 5, 0);
  T2.DBCreate2;
  Check(T2.DBError = 0, 'DBCreate2, error ' + Long2Str(T2.DBError));
  Ix.Init('testndx_tmp');
  Ix.IdxCreate('NAME', 10, 0);
  Ix2.Init('testndx_tmp2');
  Ix2.IdxCreate('QTY', 8, 1);
  For i := 1 to 400 Do
    Begin
    T2.ClearRecord;
    T2.PutField(1, 'N' + PadLeft(Long2Str(Rnd(150)), '0', 5));
    T2.PutField(2, PadLeft(Long2Str(Rnd(60)), ' ', 5));
    T2.AppendRecord;
    Ix.InsertKey(T2.GetField(1), i);
    Ix2.InsertNumKey(StrToFloatDefault(T2.GetField(2)), i);
    End;
  Check((T2.DBError = 0) and (Ix.IdxError = 0) and (Ix2.IdxError = 0), 'building both side by side');
  F1 := Fingerprint(Ix, C1);
  F2 := Fingerprint(Ix2, C2);
  Check((C1 = 400) and (C2 = 400), 'indexes hold ' + Long2Str(C1) + ' and ' + Long2Str(C2) + ' keys');
  {the same indexes rebuilt from the table must match what was kept up}
  Ix.Compact;
  Ix.Done;
  Ix.Init('testndx_tmp');
  Ix.OpenIdx;
  Ix.Reindex(T2);
  Check(Ix.IdxError = 0, 'Reindex of NAME, error ' + Long2Str(Ix.IdxError));
  Check(Fingerprint(Ix, Cnt) = F1, 'NAME: Reindex gives the same index as inserting key by key');
  Snapshot('dbase2-made-name');
  Ix.Done;
  Ix2.Reindex(T2);
  Check(Ix2.IdxError = 0, 'Reindex of QTY, error ' + Long2Str(Ix2.IdxError));
  Check(Fingerprint(Ix2, Cnt) = F2, 'QTY: Reindex gives the same index as inserting key by key');
  Snapshot('dbase2-made-qty');
  Ix2.Done;
  T2.Done;
  CleanUp('dbase2-made');
  Erase_('testndx_tmp2.ndx');
  Erase_('testndx_t2.dbf');
  End;

Begin
  Dir := 'private-samples/ndx';
  If ParamCount > 0 Then
    Dir := ParamStr(1);
  Keep := (ParamCount > 1) and (ParamStr(2) = 'keep');
  Passed := 0;
  Failed := 0;
  TestChar;
  TestNum;
  TestDate;
  TestCreate;
  TestInsertChar(0, 600, 100, 'ascending');
  TestInsertChar(1, 600, 100, 'descending');
  TestInsertChar(2, 900, 100, 'random');
  TestInsertChar(2, 1500, 20, 'random, 20 byte keys');
  TestInsertNum(0, 2000, 'ascending');
  TestInsertNum(1, 2000, 'descending');
  TestInsertNum(2, 3000, 'random');
  TestInsertIntoDBase;
  TestInsertErrors;
  TestDelete(False, 0, 600, 100, 0, 'char, insertion order, to empty');
  TestDelete(False, 1, 600, 100, 0, 'char, reverse order, to empty');
  TestDelete(False, 2, 900, 100, 0, 'char, random order, to empty');
  TestDelete(False, 2, 900, 100, 300, 'char, random order, keep 300');
  TestDelete(False, 2, 1500, 20, 40, 'char 20 byte keys, keep 40');
  TestDelete(True, 0, 2000, 8, 0, 'numeric, insertion order, to empty');
  TestDelete(True, 2, 3000, 8, 0, 'numeric, random order, to empty');
  TestDelete(True, 2, 3000, 8, 1000, 'numeric, random order, keep 1000');
  TestDeleteFromDBase;
  TestDeleteErrors;
  TestRebuilds;
  TestBuildExpr;
  TestDBase2Index;
  WriteLn(Passed, ' passed, ', Failed, ' failed');
  If Failed > 0 Then
    Halt(1);
End.
