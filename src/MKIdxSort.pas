{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit MKIdxSort;
{$I MKB.Def}

{
     MKIdxSort - the sorting the index writers share, which does not need the entries to fit in memory.

     An entry is a key of KeyLen bytes followed by a four byte record number.  The writers add the entries of
     a table one by one, say when they are all in, and then ask for them in key order by number (1 to Count):

       S.Init(KeyLen, Nil, Nil, False);
       S.Add(Key, RecNo);                    (for every record that belongs in the index)
       S.Finish(Unique);
       Key := S.KeyPtr(J);  Rec := S.RecOf(J);      (J = 1 .. S.Count)
       S.Done;

     Entries are sorted by key, equal keys by record number (so equal keys stay in table order).  The key bytes
     are compared as they are unless a comparison function is given (NDX numbers are doubles).  A unique index
     keeps the first record of each key.  Presorted entries (Init's last parameter) are taken as they come and
     never reordered.

     While the entries fit in IdxSortMemory bytes everything is done in memory.  Past that, every
     IdxSortMemory worth of entries is sorted and written to a temporary file (a run), the runs are merged,
     16 at a time, into one sorted file, and KeyPtr reads that file through a small cache.  Nothing grows with
     the number of records except the temporary file.

     KeyPtr gives a pointer to the entry; it stays good while fewer than 16 other blocks (about 32 KB each) of
     the file are read, which is more than any writer needs for the entries it works on at once (a leaf, its
     neighbour, a branch key).  Copy a key that must outlive that.

     Errors: Err is 0, or 1120 when a temporary file could not be made or read.  The temporary files are in
     the folder for temporary files and are erased by Done.
}

Interface

Type
  SortCmpFn = Function(A, B, Ctx: Pointer): Integer;
    { compares the keys at A and B (not the record numbers): below 0, 0, above 0 }

Var
  IdxSortMemory: LongInt;           { bytes the entries of one run may take, 64 MB at the start }

Const
  SortCache = 16;                   { blocks kept when reading the sorted file }

Type
  SortRunName = String[160];

  SortStore = Object
    Err: Word;
    Count: LongInt;                 { entries in order, after Finish }
    { the rest of the fields are the store's own }
    KL, ES: Word;                   { key length, entry size }
    Cmp: SortCmpFn;
    Ctx: Pointer;
    Presorted: Boolean;
    Finished: Boolean;
    Cap: LongInt;                   { most entries one run holds in memory }
    EntCap: LongInt;                { entries room has been made for }
    N: LongInt;                     { entries in memory }
    Total: LongInt;                 { entries added }
    Ents: Pointer;
    Ord: Pointer;                   { entry numbers in key order (memory mode) }
    Runs: Pointer;                  { SortRunName array }
    NumRuns, RunsCap: LongInt;
    MemMode: Boolean;
    FinalName: SortRunName;
    FinalF: File;
    FinalOpen: Boolean;
    BE: LongInt;                    { entries in a cache block }
    CacheNo: Array[1..SortCache] of LongInt;
    CacheBuf: Array[1..SortCache] of Pointer;
    NextVictim: Word;
    Dummy: Pointer;
    Constructor Init(KeyLen: Word; CmpFn: SortCmpFn; CmpCtx: Pointer; InOrder: Boolean);
    Destructor Done;
    Procedure Add(Var Key; Rec: LongInt);
    Procedure Finish(Unique: Boolean);
    Function  KeyPtr(J: LongInt): Pointer;
    Function  RecOf(J: LongInt): LongInt;
    Function  Spilled: Boolean;     { the entries went to temporary files }
    Function  Compare(A, B: Pointer): Integer;
    Function  CompareKeys(A, B: Pointer): Integer;
    Procedure SortOrder(Var OrdOut: Pointer);
    Function  NewRunName: SortRunName;
    Procedure AddRunName(Nm: SortRunName);
    Procedure Spill;
    Procedure MergeInto(First, Last: LongInt; OutName: SortRunName; Unique: Boolean);
    Procedure ConcatRuns(First, Last: LongInt; OutName: SortRunName; Unique: Boolean);
    Procedure DropRuns(First, Last: LongInt);
    End;

  PSortStore = ^SortStore;

Implementation

Uses Dos, MKFile, MKString, MKPlat;

Type
  PLong = ^LongInt;
  PByteP = ^Byte;
  PRunName = ^SortRunName;

Const
  Fan = 16;                         { runs merged at once }
  RunBuf = 32768;                   { bytes read at a time from a run }
  OutBuf = 65536;                   { bytes written at a time }
  BlockBytes = 32768;               { bytes of one cache block }

Var
  Counter: LongInt;
  Seeded: Boolean;


Constructor SortStore.Init(KeyLen: Word; CmpFn: SortCmpFn; CmpCtx: Pointer; InOrder: Boolean);
  Var
    i: Word;

  Begin
  Err := 0;
  Count := 0;
  KL := KeyLen;
  ES := KeyLen + 4;
  Cmp := CmpFn;
  Ctx := CmpCtx;
  Presorted := InOrder;
  Finished := False;
  Cap := IdxSortMemory Div (ES + 8);
  If Cap < 4 Then
    Cap := 4;
  EntCap := 0;
  N := 0;
  Total := 0;
  Ents := Nil;
  Ord := Nil;
  Runs := Nil;
  NumRuns := 0;
  RunsCap := 0;
  MemMode := True;
  FinalName := '';
  FinalOpen := False;
  BE := BlockBytes Div ES;
  If BE < 1 Then
    BE := 1;
  For i := 1 to SortCache Do
    Begin
    CacheNo[i] := 0;
    CacheBuf[i] := Nil;
    End;
  NextVictim := 1;
  GetMem(Dummy, ES);
  FillChar(Dummy^, ES, 0);
  End;


Destructor SortStore.Done;
  Var
    i: Word;

  Begin
  If FinalOpen Then
    Begin
    Close(FinalF);
    If IoResult <> 0 Then;
    FinalOpen := False;
    End;
  If FinalName <> '' Then
    Begin
    mfAssign(FinalF, FinalName);
    mfErase(FinalF);
    If IoResult <> 0 Then;
    FinalName := '';
    End;
  DropRuns(1, NumRuns);
  If Runs <> Nil Then
    FreeMem(Runs, RunsCap * SizeOf(SortRunName));
  Runs := Nil;
  If Ents <> Nil Then
    FreeMem(Ents, EntCap * ES);
  Ents := Nil;
  If Ord <> Nil Then
    FreeMem(Ord, (N + 1) * 4 + 8);
  Ord := Nil;
  For i := 1 to SortCache Do
    If CacheBuf[i] <> Nil Then
      Begin
      FreeMem(CacheBuf[i], BE * ES);
      CacheBuf[i] := Nil;
      End;
  FreeMem(Dummy, ES);
  End;


{the keys, then the record numbers: entries with the same key stay in table order}
Function SortStore.CompareKeys(A, B: Pointer): Integer;
  Var
    d: Word;

  Begin
  If @Cmp <> Nil Then
    CompareKeys := Cmp(A, B, Ctx)
  Else
    Begin
    d := 0;
    While (d < KL) and (PByteP(PtrUInt(A) + d)^ = PByteP(PtrUInt(B) + d)^) Do
      Inc(d);
    If d >= KL Then
      CompareKeys := 0
    Else
      If PByteP(PtrUInt(A) + d)^ < PByteP(PtrUInt(B) + d)^ Then
        CompareKeys := -1
      Else
        CompareKeys := 1;
    End;
  End;


Function SortStore.Compare(A, B: Pointer): Integer;
  Var
    r: Integer;
    RA, RB: LongInt;

  Begin
  r := CompareKeys(A, B);
  If r = 0 Then
    Begin
    RA := PLong(PtrUInt(A) + KL)^;
    RB := PLong(PtrUInt(B) + KL)^;
    If RA < RB Then
      r := -1
    Else
      If RA > RB Then
        r := 1;
    End;
  Compare := r;
  End;


{The memory entries 1..N put in order (a merge sort of their numbers); OrdOut is the new array.}
Procedure SortStore.SortOrder(Var OrdOut: Pointer);
  Var
    Src, Dst, Tmp: Pointer;
    i, Wd, Lo, Mid, Hi, A, B, K: LongInt;

  Function EP(X: LongInt): Pointer;
    Begin
    EP := Pointer(PtrUInt(Ents) + (PLong(PtrUInt(Src) + (X - 1) * 4)^ - 1) * ES);
    End;

  Begin
  GetMem(Src, (N + 1) * 4 + 8);
  GetMem(Dst, (N + 1) * 4 + 8);
  For i := 1 to N Do
    PLong(PtrUInt(Src) + (i - 1) * 4)^ := i;
  If Not Presorted Then
    Begin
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
          If (A < Mid) and ((B >= Hi) or (Compare(EP(B), EP(A)) >= 0)) Then
            Begin
            PLong(PtrUInt(Dst) + (K - 1) * 4)^ := PLong(PtrUInt(Src) + (A - 1) * 4)^;
            Inc(A);
            End
          Else
            Begin
            PLong(PtrUInt(Dst) + (K - 1) * 4)^ := PLong(PtrUInt(Src) + (B - 1) * 4)^;
            Inc(B);
            End;
          Inc(K);
          End;
        Lo := Lo + 2 * Wd;
        End;
      Tmp := Src;
      Src := Dst;
      Dst := Tmp;
      Wd := Wd * 2;
      End;
    End;
  FreeMem(Dst, (N + 1) * 4 + 8);
  OrdOut := Src;
  End;


Function SortStore.NewRunName: SortRunName;
  Begin
  If Not Seeded Then
    Begin
    Randomize;
    Seeded := True;
    End;
  Inc(Counter);
  NewRunName := MKTempDir + 'mkdbf_' + MKUserTag + '_' + Long2Str(LongInt(MKUnixTime Mod 100000)) + '_' + Long2Str(Random(100000)) + '_' +
                Long2Str(Counter) + '.srt';
  End;


Procedure SortStore.AddRunName(Nm: SortRunName);
  Var
    NewCap: LongInt;
    P: Pointer;

  Begin
  If NumRuns >= RunsCap Then
    Begin
    NewCap := RunsCap * 2;
    If NewCap < 16 Then
      NewCap := 16;
    GetMem(P, NewCap * SizeOf(SortRunName));
    If Runs <> Nil Then
      Begin
      Move(Runs^, P^, NumRuns * SizeOf(SortRunName));
      FreeMem(Runs, RunsCap * SizeOf(SortRunName));
      End;
    Runs := P;
    RunsCap := NewCap;
    End;
  Inc(NumRuns);
  PRunName(PtrUInt(Runs) + (NumRuns - 1) * SizeOf(SortRunName))^ := Nm;
  End;


Procedure SortStore.DropRuns(First, Last: LongInt);
  Var
    i: LongInt;
    F: File;

  Begin
  If Runs <> Nil Then
    For i := First to Last Do
      Begin
      mfAssign(F, PRunName(PtrUInt(Runs) + (i - 1) * SizeOf(SortRunName))^);
      mfErase(F);
      If IoResult <> 0 Then;
      End;
  End;


{the memory entries, in order, to a new run file}
Procedure SortStore.Spill;
  Var
    O: Pointer;
    F: File;
    Nm: SortRunName;
    Buf: Pointer;
    Used, i, E: LongInt;

  Begin
  If N < 1 Then
    Exit;
  SortOrder(O);
  Nm := NewRunName;
  mfAssign(F, Nm);
  mfRewrite(F, 1);
  If IoResult <> 0 Then
    Err := 1120
  Else
    Begin
    AddRunName(Nm);
    GetMem(Buf, OutBuf + ES);
    Used := 0;
    For i := 1 to N Do
      If Err = 0 Then
        Begin
        E := PLong(PtrUInt(O) + (i - 1) * 4)^;
        Move(Pointer(PtrUInt(Ents) + (E - 1) * ES)^, Pointer(PtrUInt(Buf) + Used)^, ES);
        Inc(Used, ES);
        If Used >= OutBuf Then
          Begin
          BlockWrite(F, Buf^, Used);
          If IoResult <> 0 Then
            Err := 1120;
          Used := 0;
          End;
        End;
    If (Err = 0) and (Used > 0) Then
      Begin
      BlockWrite(F, Buf^, Used);
      If IoResult <> 0 Then
        Err := 1120;
      End;
    FreeMem(Buf, OutBuf + ES);
    Close(F);
    If IoResult <> 0 Then
      Err := 1120;
    End;
  FreeMem(O, (N + 1) * 4 + 8);
  N := 0;
  End;


Procedure SortStore.Add(Var Key; Rec: LongInt);
  Var
    NewCap: LongInt;
    P: Pointer;

  Begin
  If (Err <> 0) or Finished Then
    Exit;
  If N >= EntCap Then
    Begin
    If EntCap >= Cap Then
      Begin
      Spill;                                      { this run is full }
      If Err <> 0 Then
        Exit;
      MemMode := False;
      End;
    If N >= EntCap Then
      Begin
      NewCap := EntCap * 2;
      If NewCap < 256 Then
        NewCap := 256;
      If NewCap > Cap Then
        NewCap := Cap;
      GetMem(P, NewCap * ES);
      If Ents <> Nil Then
        Begin
        Move(Ents^, P^, N * ES);
        FreeMem(Ents, EntCap * ES);
        End;
      Ents := P;
      EntCap := NewCap;
      End;
    End;
  Move(Key, Pointer(PtrUInt(Ents) + N * ES)^, KL);
  PLong(PtrUInt(Ents) + N * ES + KL)^ := Rec;
  Inc(N);
  Inc(Total);
  End;


{ A small reader of a run file for the merge }
Type
  RunReader = Record
    F: File;
    Buf: Pointer;
    BufEnts, Pos: LongInt;       { entries in the buffer, the next one to give }
    Left: LongInt;               { entries not yet read from the file }
    Fin: Boolean;
    End;


{Merge runs First..Last into one file.  With Presorted the runs are one after the other, as they are.}
Procedure SortStore.MergeInto(First, Last: LongInt; OutName: SortRunName; Unique: Boolean);
  Var
    R: Array[1..Fan] of RunReader;
    K, i, Best, Entries, Per: LongInt;
    OF_: File;
    OB: Pointer;
    Used: LongInt;
    LastBuf: Pointer;
    HaveLast: Boolean;
    Cur: Pointer;
    Sz: Int64;

  Procedure Fill(j: LongInt);
    Var
      Want, Got: LongInt;

    Begin
    With R[j] Do
      Begin
      If Left < 1 Then
        Begin
        Fin := True;
        Exit;
        End;
      Want := Per;
      If Want > Left Then
        Want := Left;
      Got := 0;
      BlockRead(F, Buf^, Want * ES, Got);
      If (IoResult <> 0) or (Got <> Want * ES) Then
        Begin
        Err := 1120;
        Fin := True;
        Exit;
        End;
      BufEnts := Want;
      Pos := 0;
      Dec(Left, Want);
      End;
    End;

  Procedure Emit(E: Pointer);
    Begin
    If Unique and HaveLast Then
      If CompareKeys(LastBuf, E) = 0 Then
        Exit;                                    { a later record with the same key }
    Move(E^, Pointer(PtrUInt(OB) + Used)^, ES);
    If Unique Then
      Move(E^, LastBuf^, ES);
    HaveLast := True;
    Inc(Used, ES);
    Inc(Entries);
    If Used + ES > OutBuf Then
      Begin
      BlockWrite(OF_, OB^, Used);
      If IoResult <> 0 Then
        Err := 1120;
      Used := 0;
      End;
    End;

  Begin
  K := Last - First + 1;
  If (K < 1) or (K > Fan) Then
    Begin
    Err := 1120;
    Exit;
    End;
  Per := RunBuf Div ES;
  If Per < 1 Then
    Per := 1;
  mfAssign(OF_, OutName);
  mfRewrite(OF_, 1);
  If IoResult <> 0 Then
    Begin
    Err := 1120;
    Exit;
    End;
  GetMem(OB, OutBuf + 2 * ES);
  GetMem(LastBuf, ES);
  Used := 0;
  Entries := 0;
  HaveLast := False;
  For i := 1 to K Do
    With R[i] Do
      Begin
      mfAssign(F, PRunName(PtrUInt(Runs) + (First + i - 2) * SizeOf(SortRunName))^);
      FileMode := fmReadOnly + fmDenyNone;
      mfReset(F, 1);
      If IoResult <> 0 Then
        Begin
        Err := 1120;
        Fin := True;
        Left := 0;
        Buf := Nil;
        End
      Else
        Begin
        Sz := FileSize(F);
        Left := Sz Div ES;
        Fin := False;
        GetMem(Buf, Per * ES);
        BufEnts := 0;
        Pos := 0;
        Fill(i);
        End;
      End;
  If Presorted Then
    Begin
    For i := 1 to K Do
      While (Err = 0) and Not R[i].Fin Do
        Begin
        Emit(Pointer(PtrUInt(R[i].Buf) + R[i].Pos * ES));
        Inc(R[i].Pos);
        If R[i].Pos >= R[i].BufEnts Then
          Fill(i);
        End;
    End
  Else
    While Err = 0 Do
      Begin
      Best := 0;
      For i := 1 to K Do
        If Not R[i].Fin Then
          Begin
          Cur := Pointer(PtrUInt(R[i].Buf) + R[i].Pos * ES);
          If (Best = 0) or (Compare(Cur, Pointer(PtrUInt(R[Best].Buf) + R[Best].Pos * ES)) < 0) Then
            Best := i;
          End;
      If Best = 0 Then
        Break;
      Emit(Pointer(PtrUInt(R[Best].Buf) + R[Best].Pos * ES));
      Inc(R[Best].Pos);
      If R[Best].Pos >= R[Best].BufEnts Then
        Fill(Best);
      End;
  If (Err = 0) and (Used > 0) Then
    Begin
    BlockWrite(OF_, OB^, Used);
    If IoResult <> 0 Then
      Err := 1120;
    End;
  FreeMem(OB, OutBuf + 2 * ES);
  FreeMem(LastBuf, ES);
  Close(OF_);
  If IoResult <> 0 Then
    Err := 1120;
  For i := 1 to K Do
    Begin
    Close(R[i].F);
    If IoResult <> 0 Then;
    If R[i].Buf <> Nil Then
      FreeMem(R[i].Buf, Per * ES);
    End;
  Count := Entries;
  End;


{Presorted entries: the runs one after the other, in the order they were made, into one file (any number of runs: only one is open at a time)}
Procedure SortStore.ConcatRuns(First, Last: LongInt; OutName: SortRunName; Unique: Boolean);
  Var
    OF_, F: File;
    OB, IB, LastBuf: Pointer;
    Used, Entries, i, Left, Want, Got, Per, e: LongInt;
    HaveLast: Boolean;
    E_: Pointer;

  Begin
  Per := RunBuf Div ES;
  If Per < 1 Then
    Per := 1;
  mfAssign(OF_, OutName);
  mfRewrite(OF_, 1);
  If IoResult <> 0 Then
    Begin
    Err := 1120;
    Exit;
    End;
  GetMem(OB, OutBuf + 2 * ES);
  GetMem(IB, Per * ES);
  GetMem(LastBuf, ES);
  Used := 0;
  Entries := 0;
  HaveLast := False;
  i := First;
  While (Err = 0) and (i <= Last) Do
    Begin
    mfAssign(F, PRunName(PtrUInt(Runs) + (i - 1) * SizeOf(SortRunName))^);
    FileMode := fmReadOnly + fmDenyNone;
    mfReset(F, 1);
    If IoResult <> 0 Then
      Err := 1120
    Else
      Begin
      Left := FileSize(F) Div ES;
      While (Err = 0) and (Left > 0) Do
        Begin
        Want := Per;
        If Want > Left Then
          Want := Left;
        Got := 0;
        BlockRead(F, IB^, Want * ES, Got);
        If (IoResult <> 0) or (Got <> Want * ES) Then
          Err := 1120
        Else
          Begin
          Dec(Left, Want);
          For e := 0 to Want - 1 Do
            Begin
            E_ := Pointer(PtrUInt(IB) + e * ES);
            If Not (Unique and HaveLast and (CompareKeys(LastBuf, E_) = 0)) Then
              Begin
              Move(E_^, Pointer(PtrUInt(OB) + Used)^, ES);
              If Unique Then
                Move(E_^, LastBuf^, ES);
              HaveLast := True;
              Inc(Used, ES);
              Inc(Entries);
              If Used + ES > OutBuf Then
                Begin
                BlockWrite(OF_, OB^, Used);
                If IoResult <> 0 Then
                  Err := 1120;
                Used := 0;
                End;
              End;
            End;
          End;
        End;
      Close(F);
      If IoResult <> 0 Then;
      End;
    Inc(i);
    End;
  If (Err = 0) and (Used > 0) Then
    Begin
    BlockWrite(OF_, OB^, Used);
    If IoResult <> 0 Then
      Err := 1120;
    End;
  FreeMem(LastBuf, ES);
  FreeMem(IB, Per * ES);
  FreeMem(OB, OutBuf + 2 * ES);
  Close(OF_);
  If IoResult <> 0 Then
    Err := 1120;
  Count := Entries;
  End;


Procedure SortStore.Finish(Unique: Boolean);
  Var
    O: Pointer;
    i, Kept: LongInt;
    NewRun: SortRunName;
    First, Last: LongInt;
    F: File;

  Begin
  If Finished Then
    Exit;
  Finished := True;
  If Err <> 0 Then
    Exit;
  If NumRuns = 0 Then
    Begin                                         { everything is in memory }
    MemMode := True;
    SortOrder(O);
    Ord := O;
    Kept := N;
    If Unique and (N > 1) Then
      Begin
      Kept := 1;
      For i := 2 to N Do
        If CompareKeys(Pointer(PtrUInt(Ents) + (PLong(PtrUInt(Ord) + (Kept - 1) * 4)^ - 1) * ES),
                       Pointer(PtrUInt(Ents) + (PLong(PtrUInt(Ord) + (i - 1) * 4)^ - 1) * ES)) <> 0 Then
          Begin
          Inc(Kept);
          PLong(PtrUInt(Ord) + (Kept - 1) * 4)^ := PLong(PtrUInt(Ord) + (i - 1) * 4)^;
          End;
      End;
    Count := Kept;
    Exit;
    End;
  Spill;                                          { the last run }
  If Err <> 0 Then
    Exit;
  MemMode := False;
  If Ents <> Nil Then
    Begin
    FreeMem(Ents, EntCap * ES);
    Ents := Nil;
    EntCap := 0;
    End;
  First := 1;
  Last := NumRuns;
  If Presorted and (NumRuns > 1) Then
    Begin                                         { they are in order already: one pass, no limit on the number }
    FinalName := NewRunName;
    ConcatRuns(1, NumRuns, FinalName, Unique);
    DropRuns(1, NumRuns);
    NumRuns := 0;
    First := 1;
    Last := 1;
    End;
  {merge Fan at a time until one file is left}
  While (Err = 0) and (Last - First + 1 > 1) Do
    Begin
    If Last - First + 1 <= Fan Then
      Begin
      FinalName := NewRunName;
      MergeInto(First, Last, FinalName, Unique);
      DropRuns(First, Last);
      NumRuns := 0;
      First := 1;
      Last := 1;
      End
    Else
      Begin
      NewRun := NewRunName;
      MergeInto(First, First + Fan - 1, NewRun, Unique);
      DropRuns(First, First + Fan - 1);
      AddRunName(NewRun);
      Inc(First, Fan);
      Inc(Last);
      End;
    End;
  If (Err = 0) and (FinalName = '') Then
    Begin                                         { one run only: the final file is that run }
    FinalName := PRunName(PtrUInt(Runs) + (First - 1) * SizeOf(SortRunName))^;
    NumRuns := 0;
    If Unique Then
      Begin                                       { a single run still needs the duplicates dropped }
      NewRun := NewRunName;
      AddRunName(FinalName);
      MergeInto(1, 1, NewRun, True);
      DropRuns(1, 1);
      NumRuns := 0;
      FinalName := NewRun;
      End
    Else
      Begin
      mfAssign(F, FinalName);
      FileMode := fmReadOnly + fmDenyNone;
      mfReset(F, 1);
      If IoResult = 0 Then
        Begin
        Count := FileSize(F) Div ES;
        Close(F);
        If IoResult <> 0 Then;
        End
      Else
        Err := 1120;
      End;
    End;
  If Err = 0 Then
    Begin
    mfAssign(FinalF, FinalName);
    FileMode := fmReadOnly + fmDenyNone;
    mfReset(FinalF, 1);
    If IoResult <> 0 Then
      Err := 1120
    Else
      FinalOpen := True;
    End;
  End;


Function SortStore.KeyPtr(J: LongInt): Pointer;
  Var
    B, Slot, i, Want, Got: LongInt;
    Pos: Int64;

  Begin
  KeyPtr := Dummy;
  If (J < 1) or (J > Count) or Not Finished Then
    Exit;
  If MemMode Then
    Begin
    If Ord <> Nil Then
      KeyPtr := Pointer(PtrUInt(Ents) + (PLong(PtrUInt(Ord) + (J - 1) * 4)^ - 1) * ES);
    Exit;
    End;
  If Not FinalOpen Then
    Exit;
  B := (J - 1) Div BE + 1;
  Slot := 0;
  For i := 1 to SortCache Do
    If CacheNo[i] = B Then
      Slot := i;
  If Slot = 0 Then
    Begin
    Slot := NextVictim;
    Inc(NextVictim);
    If NextVictim > SortCache Then
      NextVictim := 1;
    If CacheBuf[Slot] = Nil Then
      GetMem(CacheBuf[Slot], BE * ES);
    Want := BE;
    If (B - 1) * BE + Want > Count Then
      Want := Count - (B - 1) * BE;
    Pos := Int64(B - 1) * BE * ES;
    Seek(FinalF, Pos);
    Got := 0;
    If IoResult <> 0 Then
      Err := 1120
    Else
      Begin
      BlockRead(FinalF, CacheBuf[Slot]^, Want * ES, Got);
      If (IoResult <> 0) or (Got <> Want * ES) Then
        Err := 1120;
      End;
    If Err <> 0 Then
      Begin
      CacheNo[Slot] := 0;
      Exit;
      End;
    CacheNo[Slot] := B;
    End;
  KeyPtr := Pointer(PtrUInt(CacheBuf[Slot]) + ((J - 1) Mod BE) * ES);
  End;


Function SortStore.RecOf(J: LongInt): LongInt;
  Begin
  RecOf := PLong(PtrUInt(KeyPtr(J)) + KL)^;
  End;


Function SortStore.Spilled: Boolean;
  Begin
  Spilled := Not MemMode;
  End;


Begin
  IdxSortMemory := 64 * 1024 * 1024;
  { for testing: MKDBF_SORTMEM=<bytes> makes the index writers sort through temporary files early }
  If GetEnv('MKDBF_SORTMEM') <> '' Then
    Begin
    Val(GetEnv('MKDBF_SORTMEM'), IdxSortMemory, Counter);
    If Counter <> 0 Then
      IdxSortMemory := 64 * 1024 * 1024;
    End;
  Counter := 0;
  Seeded := False;
End.
