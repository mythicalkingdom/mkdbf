{ SPDX-License-Identifier: GPL-3.0-or-later }
Program TestSort;
{$I MKB.Def}

{ TestSort - MKIdxSort against a plain in-memory sort: random keys with many duplicates, in memory and with so
  little memory that the entries go through many runs and several merge passes, unique, presorted, a comparison
  function of its own, nothing at all, one entry; and that no temporary file is left behind. }

Uses Dos, MKIdxSort, MKString, MKFile, MKPlat;

Type
  PLong = ^LongInt;
  PByteP = ^Byte;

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

{ ---- the reference: entries in an array, sorted by the same rule ---- }
Const
  MaxN = 20000;

Type
  Ent = Record
    Key: Array[0..239] of Byte;
    Rec: LongInt;
    End;

Var
  Ref: Array[1..MaxN] of Ent;
  KL: Word;
  Desc: Boolean;

Function CmpKeys(Var A, B: Array of Byte): Integer;
  Var
    d: Word;

  Begin
  d := 0;
  While (d < KL) and (A[d] = B[d]) Do
    Inc(d);
  If d >= KL Then
    CmpKeys := 0
  Else
    If A[d] < B[d] Then
      CmpKeys := -1
    Else
      CmpKeys := 1;
  End;

{ the comparison given to the sorter: bytes, but the other way round }
Function BackwardsCmp(A, B, Ctx: Pointer): Integer;
  Var
    d: Word;

  Begin
  d := 0;
  While (d < KL) and (PByteP(PtrUInt(A) + d)^ = PByteP(PtrUInt(B) + d)^) Do
    Inc(d);
  If d >= KL Then
    BackwardsCmp := 0
  Else
    If PByteP(PtrUInt(A) + d)^ < PByteP(PtrUInt(B) + d)^ Then
      BackwardsCmp := 1
    Else
      BackwardsCmp := -1;
  End;

Function Less(Var A, B: Ent): Boolean;
  Var
    r: Integer;

  Begin
  r := CmpKeys(A.Key, B.Key);
  If Desc Then
    r := -r;
  If r = 0 Then
    Less := A.Rec < B.Rec
  Else
    Less := r < 0;
  End;

Type
  IdxArr = Array[1..MaxN] of LongInt;
  PIdxArr = ^IdxArr;

Var
  Idx, Idx2: IdxArr;
  Tmp: Array[1..MaxN] of Ent;

{ Ref[1..N] put in order (by Less) }
Procedure RefSort(N: LongInt);
  Var
    i, Wd, Lo, Mid, Hi, A, B, K: LongInt;
    Src, Dst, T: PIdxArr;

  Begin
  For i := 1 to N Do
    Idx[i] := i;
  Src := @Idx;
  Dst := @Idx2;
  Wd := 1;
  While Wd < N Do
    Begin
    Lo := 1;
    While Lo <= N Do
      Begin
      Mid := Lo + Wd;
      If Mid > N + 1 Then
        Mid := N + 1;
      Hi := Lo + 2 * Wd;
      If Hi > N + 1 Then
        Hi := N + 1;
      A := Lo;
      B := Mid;
      K := Lo;
      While K < Hi Do
        Begin
        If (A < Mid) and ((B >= Hi) or Not Less(Ref[Src^[B]], Ref[Src^[A]])) Then
          Begin
          Dst^[K] := Src^[A];
          Inc(A);
          End
        Else
          Begin
          Dst^[K] := Src^[B];
          Inc(B);
          End;
        Inc(K);
        End;
      Lo := Lo + 2 * Wd;
      End;
    T := Src;
    Src := Dst;
    Dst := T;
    Wd := Wd * 2;
    End;
  For i := 1 to N Do
    Tmp[i] := Ref[Src^[i]];
  For i := 1 to N Do
    Ref[i] := Tmp[i];
  End;

{ how many temporary files of ours are in the temporary folder }
Function TempFiles: LongInt;
  Var
    SR: SearchRec;
    n: LongInt;

  Begin
  n := 0;
  mfFindFirst(MKTempDir + 'mkdbf_*.srt', AnyFile, SR);
  While DosError = 0 Do
    Begin
    Inc(n);
    mfFindNext(SR);
    End;
  mfFindClose(SR);
  TempFiles := n;
  End;

{ N random entries of key length KeyLen, Distinct different keys among them }
Procedure MakeEntries(N: LongInt; KeyLen: Word; Distinct: LongInt);
  Var
    i: LongInt;
    j, v: Word;

  Begin
  KL := KeyLen;
  For i := 1 to N Do
    Begin
    FillChar(Ref[i].Key, SizeOf(Ref[i].Key), 0);
    v := Random(Distinct);
    For j := 0 to KeyLen - 1 Do
      Ref[i].Key[j] := ((v * (j + 7)) + j * 13) Mod 251 + 1;      {keys that differ from the first byte on or later}
    Ref[i].Key[KeyLen - 1] := v Mod 256;
    If KeyLen > 1 Then
      Ref[i].Key[0] := v Div 256 + 65;
    Ref[i].Rec := i;
    End;
  End;

Var
  Keep, Outp: Array[1..MaxN] of Ent;

{ run the sorter over Ref[1..N] (the table order) and compare with the reference: Unique drops later entries of a key;
  Presorted: the input is taken in the order it is (the caller made Ref ordered) }
Procedure Run(Lbl: String; N: LongInt; Memory: LongInt; Unique, Presorted, Backwards: Boolean);
  Var
    S: SortStore;
    i, j, K, Bad, NOut, Before: LongInt;
    P: PByteP;
    Kind: String;

  Begin
  Before := TempFiles;
  IdxSortMemory := Memory;
  Desc := Backwards;
  For i := 1 to N Do
    Keep[i] := Ref[i];                       { the order the entries are given in }
  If Not Presorted Then
    RefSort(N);                              { what it should come to }
  NOut := 0;
  For i := 1 to N Do
    Begin
    If Unique and (NOut > 0) Then
      If CmpKeys(Outp[NOut].Key, Ref[i].Key) = 0 Then
        Continue;
    Inc(NOut);
    Outp[NOut] := Ref[i];
    End;
  If Backwards Then
    S.Init(KL, BackwardsCmp, Nil, Presorted)
  Else
    S.Init(KL, Nil, Nil, Presorted);
  For i := 1 to N Do
    S.Add(Keep[i].Key, Keep[i].Rec);
  S.Finish(Unique);
  If S.Count <> NOut Then
    Begin
    Check(False, Lbl + ': ' + Long2Str(S.Count) + ' entries, expected ' + Long2Str(NOut) + ', error ' + Long2Str(S.Err));
    S.Done;
    Exit;
    End;
  Bad := 0;
  For i := 1 to S.Count Do
    Begin
    P := S.KeyPtr(i);
    For j := 0 to KL - 1 Do
      If PByteP(PtrUInt(P) + j)^ <> Outp[i].Key[j] Then
        Begin
        Inc(Bad);
        Break;
        End;
    If S.RecOf(i) <> Outp[i].Rec Then
      Inc(Bad);
    End;
  { then in a jumping order, which makes the file cache work for it }
  If NOut > 0 Then
    For i := 1 to 3 * NOut Do
      Begin
      K := 1 + (i * 7919) Mod NOut;
      If S.RecOf(K) <> Outp[K].Rec Then
        Inc(Bad);
      End;
  If S.Spilled Then
    Kind := ', through temporary files'
  Else
    Kind := ', in memory';
  Check((Bad = 0) and (S.Err = 0), Lbl + ': ' + Long2Str(NOut) + ' entries in order, ' + Long2Str(Bad) + ' wrong, error ' + Long2Str(S.Err) + Kind);
  If (N > 100) and (Memory < 5000) Then
    Check(S.Spilled, Lbl + ': it used temporary files');
  S.Done;
  Check(TempFiles = Before, Lbl + ': the temporary files are gone');
  End;

Begin
  Passed := 0;
  Failed := 0;
  Randomize;
  RandSeed := 12345;
  WriteLn('in memory');
  MakeEntries(1, 10, 5);
  Run('one entry', 1, 1000000, False, False, False);
  MakeEntries(2000, 10, 300);
  Run('2000 entries, 300 keys', 2000, 1000000, False, False, False);
  Run('the same, unique', 2000, 1000000, True, False, False);
  Run('the same, backwards', 2000, 1000000, False, False, True);
  MakeEntries(500, 1, 200);
  Run('one byte keys', 500, 1000000, False, False, False);
  MakeEntries(300, 240, 100);
  Run('240 byte keys', 300, 1000000, False, False, False);
  WriteLn('through temporary files');
  MakeEntries(2000, 10, 300);
  Run('2000 entries in runs of about 40', 2000, 40 * 22, False, False, False);
  Run('the same, unique', 2000, 40 * 22, True, False, False);
  Run('the same, backwards', 2000, 40 * 22, False, False, True);
  MakeEntries(6000, 10, 1000);
  Run('6000 entries in runs of about 10, three merge passes', 6000, 10 * 22, False, False, False);
  Run('the same, unique', 6000, 10 * 22, True, False, False);
  MakeEntries(300, 240, 100);
  Run('240 byte keys, runs of 4', 300, 4 * 252, False, False, False);
  Run('the same, unique', 300, 4 * 252, True, False, False);
  MakeEntries(20000, 6, 5000);
  Run('20000 entries, runs of 60', 20000, 60 * 18, False, False, False);
  WriteLn('presorted: kept as they come');
  MakeEntries(1000, 10, 100);
  Desc := False;
  { make the entries ordered by key and record, as a presorted input is }
  RefSort(1000);
  Run('presorted, in memory', 1000, 1000000, False, True, False);
  Run('presorted, through temporary files', 1000, 30 * 22, False, True, False);
  Run('presorted, unique', 1000, 30 * 22, True, True, False);
  WriteLn('nothing at all');
  KL := 10;
  IdxSortMemory := 1000000;
  Run('no entries', 0, 1000000, False, False, False);
  WriteLn(Passed, ' passed, ', Failed, ' failed');
  If Failed > 0 Then
    Halt(1);
End.
