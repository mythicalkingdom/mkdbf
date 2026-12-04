{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit MKIdxNsxW;
{$I MKB.Def}

{
     MKIdxNsxW - write NSX index files (Six / Apollo, DBFNSX in Harbour).  The writer behind
     NsxIdxObj.AddTag and Build (MKIdxNsx); it can also be used on its own.

     Describe the tags, then build the whole file from a DBF:

       W.Init('PEOPLE');
       W.AddTag('NAME', 'UPPER(Name)', 0);
       W.AddTag('BORN', 'Born', 0);
       W.Build(DB);                               (writes PEOPLE.NSX)

     Key expressions are evaluated by MKExpr.  Key length 0 means "as long as the
     expression gives".  Character, numeric and date keys are written (numeric and
     date keys are 8 byte doubles, as in CDX); logical keys, unique and descending
     tags and FOR conditions are not (error 1190 for a logical key).

     The tree is built bottom up: leaves are filled with compressed keys until the
     page is full, the next key goes up into the branch page as separator, and so on.
     The very last key is never left alone on a page (the last key of the full leaf
     moves up instead), as the format description asks.  Branch pages may end up with
     fewer keys than they could hold.

     A table with a production NSX has byte 28 of its DBF header set to 1 (Harbour does
     this and opens such an index with the table): Build does that (see TableFlagged) when
     the table was opened for writing and the NSX has the table's name.

     What is checked: files written for the Harbour-made tables are read back by
     MKNSX key for key, pass tests/nsxcheck.py, and are opened by Harbour 3.0.0
     (tests/harbour/open_nsx.prg).  NOT checked: that Six itself opens them.
}

Interface

Uses MKDBF;

Const
  NsxwMaxTags = 50;

Type
  NsxwTagRec = Record
    Name: String[11];
    KeyExpr: String[200];
    KeyLen: Word;                 {0 = work it out}
    KeyType: Char;                {C N D, set by Build}
    End;

Type
  NsxwRecType = Record
    NsxName: String[128];
    FName: String[255];
    F: File;
    NumTags: Word;
    Tags: Array[1..NsxwMaxTags] of NsxwTagRec;
    NextPage: LongInt;            {next page number to give out}
    End;

Type
  Nsxw = Object
    W: ^NsxwRecType;
    WError: Word;
    TableFlagged: Boolean;        {the DBF header's production index flag was set by Build}
    Procedure Init(Nm: String);
    Procedure Done;
    Procedure AddTag(Nm, KeyExpr: String; KeyLen: Word);
    Procedure Build(Var DB: DataBase);
    Procedure BuildTag(Var DB: DataBase; N: Word; Var HdrPage: LongInt);   {internal}
    End;

Implementation

Uses MKFile, MKString, MKExpr;

Const
  PageBytes = 1024;
  MaxLevels = 20;
  MaxBranchKeys = 127;

Type
  PLong = ^LongInt;
  PByteP = ^Byte;
  Page1024 = Array[0..1023] of Byte;
  KeyArr = Array[0..255] of Byte;

  BranchRec = Record
    No: LongInt;                  {page number, 0 = no open page on this level}
    Cnt: Word;
    Lower: LongInt;
    Pos: Array[0..MaxBranchKeys] of LongInt;       {sorted position of each key}
    Chd: Array[0..MaxBranchKeys] of LongInt;       {page to the right of each key}
    End;

Procedure PutL(Var B; Ofs: Word; V: LongInt);
  Begin
  PLong(PtrUInt(@B) + Ofs)^ := V;
  End;

Procedure PutW(Var B; Ofs: Word; V: Word);
  Begin
  PByteP(PtrUInt(@B) + Ofs)^ := V And $FF;
  PByteP(PtrUInt(@B) + Ofs + 1)^ := V Shr 8;
  End;


Procedure Nsxw.Init(Nm: String);
  Begin
  New(W);
  FillChar(W^, SizeOf(W^), 0);
  W^.NsxName := Nm;
  WError := 0;
  End;


Procedure Nsxw.Done;
  Begin
  Dispose(W);
  W := Nil;
  End;


Procedure Nsxw.AddTag(Nm, KeyExpr: String; KeyLen: Word);
  Var
    i: Word;
    U: String;

  Begin
  If (W^.NumTags >= NsxwMaxTags) or (Length(Nm) < 1) or (Length(Nm) > 11) or (Length(KeyExpr) > 200) Then
    Begin
    WError := 1171;
    Exit;
    End;
  U := '';
  For i := 1 to Length(Nm) Do
    U := U + UpCase(Nm[i]);
  Inc(W^.NumTags);
  W^.Tags[W^.NumTags].Name := U;
  W^.Tags[W^.NumTags].KeyExpr := KeyExpr;
  W^.Tags[W^.NumTags].KeyLen := KeyLen;
  W^.Tags[W^.NumTags].KeyType := 'C';
  End;


Procedure Nsxw.BuildTag(Var DB: DataBase; N: Word; Var HdrPage: LongInt);
  Var
    T: ^NsxwTagRec;
    KL: Word;
    Kind: Char;
    Ents, Src, Dst, Tmp: Pointer;
    Total, Kept, r, i, Wd, Lo, Mid, Hi, A, B, K, Sz, OrdSz: LongInt;
    Key: KeyArr;
    Err: Word;
    H, Lf: Page1024;
    j, RL, Cb: Word;
    V: ExprVal;
    Trail: Byte;
    Lvl: Array[1..MaxLevels] of BranchRec;
    Top: Word;
    LeafNo, Root: LongInt;
    LeafCnt, LeafUsed, LastOfs: Word;
    LeafStart: LongInt;
    KT: Word;
    Zero: KeyArr;
    EntBuf: Array[0..300] of Byte;

  Function Less(X, Z: LongInt): Boolean;
    Var
      Q1, Q2: PByteP;
      d: Word;

    Begin
    Q1 := PByteP(PtrUInt(Ents) + (X - 1) * (KL + 4));
    Q2 := PByteP(PtrUInt(Ents) + (Z - 1) * (KL + 4));
    d := 0;
    While (d < KL) and (PByteP(PtrUInt(Q1) + d)^ = PByteP(PtrUInt(Q2) + d)^) Do
      Inc(d);
    If d < KL Then
      Less := PByteP(PtrUInt(Q1) + d)^ < PByteP(PtrUInt(Q2) + d)^
    Else
      Less := X < Z;
    End;

  {the entry of the J-th key in order: key bytes first, then the record number}
  Function EntOf(J: LongInt): PByteP;
    Begin
    EntOf := PByteP(PtrUInt(Ents) + (PLong(PtrUInt(Src) + (J - 1) * 4)^ - 1) * (KL + 4));
    End;

  Function RecOf(J: LongInt): LongInt;
    Begin
    RecOf := PLong(PtrUInt(EntOf(J)) + KL)^;
    End;

  Function NewPage: LongInt;
    Begin
    NewPage := W^.NextPage;
    Inc(W^.NextPage);
    End;

  Procedure WritePage(No: LongInt; Var Pg: Page1024);
    Begin
    If Err <> 0 Then
      Exit;
    Seek(W^.F, No);
    BlockWrite(W^.F, Pg, 1);
    Err := IoResult;
    End;

  {leaf entry of key J, compressed against the key before it in index order (key J - 1);
   returns the number of bytes in EntBuf}
  Function EncodeLeafKey(J: LongInt): Word;
    Var
      Kp, Pp: PByteP;
      Dup, E, Sz2, i2, Run, Cl, Chunk: Word;
      Same, HavePrev: Boolean;
      C: Byte;
      Comp: Array[0..599] of Byte;

    Begin
    Kp := EntOf(J);
    HavePrev := J > 1;
    If HavePrev Then
      Pp := EntOf(J - 1);
    Same := HavePrev;
    Dup := 0;
    If HavePrev Then
      Begin
      While (Dup < KL) and (PByteP(PtrUInt(Kp) + Dup)^ = PByteP(PtrUInt(Pp) + Dup)^) Do
        Inc(Dup);
      Same := (Dup = KL);
      End;
    FillChar(EntBuf, SizeOf(EntBuf), 0);
    For i2 := 0 to RL - 1 Do
      EntBuf[i2] := (RecOf(J) Shr (8 * i2)) And $FF;
    If Same Then
      Begin
      EntBuf[RL] := RL + 1;
      EncodeLeafKey := RL + 1;
      Exit;
      End;
    E := KL;
    While (E > Dup) and (PByteP(PtrUInt(Kp) + E - 1)^ = Trail) Do
      Dec(E);
    {run length compress K[Dup .. E-1]}
    Cl := 0;
    i2 := Dup;
    While i2 < E Do
      Begin
      C := PByteP(PtrUInt(Kp) + i2)^;
      Run := 1;
      While (i2 + Run < E) and (PByteP(PtrUInt(Kp) + i2 + Run)^ = C) Do
        Inc(Run);
      Inc(i2, Run);
      While Run > 0 Do
        Begin
        If (C = $FF) and (Run = 1) Then
          Begin
          Comp[Cl] := $FF;
          Comp[Cl + 1] := 1;
          Inc(Cl, 2);
          Run := 0;
          End
        Else
          If (Run >= 3) or ((C = $FF) and (Run >= 2)) Then
            Begin
            If Run > 255 Then
              Chunk := 255
            Else
              Chunk := Run;
            Comp[Cl] := $FF;
            Comp[Cl + 1] := Chunk;
            Comp[Cl + 2] := C;
            Inc(Cl, 3);
            Dec(Run, Chunk);
            End
          Else
            Begin
            Comp[Cl] := C;
            Inc(Cl);
            Dec(Run);
            End;
        End;
      End;
    If Cl >= KL - Dup Then
      Begin
      Move(PByteP(PtrUInt(Kp) + Dup)^, EntBuf[RL + 2], KL - Dup);      {raw, with its fill}
      Cl := KL - Dup;
      End
    Else
      Move(Comp, EntBuf[RL + 2], Cl);
    Sz2 := RL + 2 + Cl;
    If Sz2 = 256 Then
      EntBuf[RL] := 0
    Else
      EntBuf[RL] := Sz2;
    EntBuf[RL + 1] := Dup;
    EncodeLeafKey := Sz2;
    End;

  Procedure StartLeaf;
    Begin
    FillChar(Lf, SizeOf(Lf), 0);
    LeafCnt := 0;
    LeafUsed := 6;
    LastOfs := 6;
    End;

  Procedure CloseLeaf(IsRoot: Boolean);
    Begin
    Lf[0] := 2;
    If IsRoot Then
      Lf[0] := 3;
    Lf[1] := RL;
    PutW(Lf, 2, LeafCnt);
    PutW(Lf, 4, LeafUsed);
    WritePage(LeafNo, Lf);
    End;

  Procedure CloseBranch(L: Word; IsRoot: Boolean);
    Var
      Pg: Page1024;
      s2: Word;
      O: Word;
      E: PByteP;

    Begin
    FillChar(Pg, SizeOf(Pg), 0);
    Pg[0] := 0;
    If IsRoot Then
      Pg[0] := 1;
    Pg[1] := 4;
    PutW(Pg, 2, Lvl[L].Cnt);
    PutL(Pg, 4, Lvl[L].Lower * PageBytes);
    s2 := 0;
    While s2 < Lvl[L].Cnt Do
      Begin
      O := 8 + s2 * (8 + KL);
      E := EntOf(Lvl[L].Pos[s2]);
      PutL(Pg, O, Lvl[L].Chd[s2] * PageBytes);
      PutL(Pg, O + 4, PLong(PtrUInt(E) + KL)^);
      Move(E^, Pg[O + 8], KL);
      Inc(s2);
      End;
    WritePage(Lvl[L].No, Pg);
    End;

  {key at sorted position P goes up as separator between Left and Right (pages one level
   below L); L is the branch level that receives it}
  Procedure Promote(L: Word; P: LongInt; Left, Right: LongInt);
    Var
      Closed, NewNo: LongInt;

    Begin
    If (L > MaxLevels) or (Err <> 0) Then
      Begin
      If Err = 0 Then
        Err := 1100;
      Exit;
      End;
    If Lvl[L].No = 0 Then
      Begin
      Lvl[L].No := NewPage;
      Lvl[L].Cnt := 0;
      Lvl[L].Lower := Left;
      If L > Top Then
        Top := L;
      End;
    If Lvl[L].Cnt >= Cb Then
      Begin
      Closed := Lvl[L].No;
      CloseBranch(L, False);
      NewNo := NewPage;
      Lvl[L].No := NewNo;
      Lvl[L].Cnt := 0;
      Lvl[L].Lower := Right;
      Promote(L + 1, P, Closed, NewNo);
      End
    Else
      Begin
      Lvl[L].Pos[Lvl[L].Cnt] := P;
      Lvl[L].Chd[Lvl[L].Cnt] := Right;
      Inc(Lvl[L].Cnt);
      End;
    End;

  Var
    Sz3, NextLeaf: LongInt;
    PopOfs: Word;

  Begin
  T := @W^.Tags[N];
  Total := DB.NumberOfRecords;
  KL := T^.KeyLen;
  Kind := 'C';
  If Total > 0 Then
    Begin
    DB.GetRecord(1);
    Err := EvalExpr(DB, T^.KeyExpr, V);
    If Err <> 0 Then
      Begin
      WError := Err;
      Exit;
      End;
    Kind := V.Kind;
    If (KL = 0) and (Kind = 'C') Then
      KL := Length(V.S);
    End;
  If (Kind <> 'C') and (Kind <> 'N') and (Kind <> 'D') Then
    Begin
    WError := 1190;
    Exit;
    End;
  If Kind <> 'C' Then
    KL := 8;
  If ((KL < 1) or (KL > 250)) Then
    Begin
    WError := 1172;
    Exit;
    End;
  If Int64(Total + 1) * (KL + 4) > 512 * 1024 * 1024 Then
    Begin
    WError := 1120;
    Exit;
    End;
  T^.KeyType := Kind;
  If Kind = 'C' Then
    Trail := 32
  Else
    Trail := 0;
  If Total > 16000000 Then
    RL := 4
  Else
    If Total > 64645 Then
      RL := 3
    Else
      RL := 2;
  Cb := (PageBytes - 8) Div (8 + KL);
  If Cb > MaxBranchKeys Then
    Cb := MaxBranchKeys;
  Sz := (Total + 1) * (KL + 4);
  GetMem(Ents, Sz);
  Kept := 0;
  Err := 0;
  For r := 1 to Total Do
    If Err = 0 Then
      Begin
      DB.GetRecord(r);
      If DB.DBError <> 0 Then
        Err := DB.DBError
      Else
        Begin
        FillChar(Key, SizeOf(Key), Trail);
        Err := EvalKey(DB, T^.KeyExpr, KL, Key);
        If Err = 0 Then
          Begin
          Inc(Kept);
          Move(Key, PByteP(PtrUInt(Ents) + (Kept - 1) * (KL + 4))^, KL);
          PLong(PtrUInt(Ents) + (Kept - 1) * (KL + 4) + KL)^ := r;
          End;
        End;
      End;
  If Err <> 0 Then
    Begin
    WError := Err;
    FreeMem(Ents, Sz);
    Exit;
    End;
  {sort entry numbers: merge sort, stable}
  OrdSz := (Kept + 1) * 4 + 8;
  GetMem(Src, OrdSz);
  GetMem(Dst, OrdSz);
  For i := 1 to Kept Do
    PLong(PtrUInt(Src) + (i - 1) * 4)^ := i;
  Wd := 1;
  While Wd < Kept Do
    Begin
    Lo := 1;
    While Lo <= Kept Do
      Begin
      Mid := Lo + Wd;
      If Mid > Kept + 1 Then
        Mid := Kept + 1;
      Hi := Lo + 2 * Wd;
      If Hi > Kept + 1 Then
        Hi := Kept + 1;
      A := Lo;
      B := Mid;
      K := Lo;
      While K < Hi Do
        Begin
        If (A < Mid) and ((B >= Hi) or
           Not Less(PLong(PtrUInt(Src) + (B - 1) * 4)^, PLong(PtrUInt(Src) + (A - 1) * 4)^)) Then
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
  HdrPage := NewPage;
  FillChar(H, SizeOf(H), 0);
  WritePage(HdrPage, H);
  FillChar(Lvl, SizeOf(Lvl), 0);
  Top := 0;
  LeafNo := NewPage;
  StartLeaf;
  i := 1;
  While (i <= Kept) and (Err = 0) Do
    Begin
    Sz3 := EncodeLeafKey(i);
    If LeafUsed + Sz3 <= PageBytes Then
      Begin
      Move(EntBuf, Lf[LeafUsed], Sz3);
      LastOfs := LeafUsed;
      Inc(LeafUsed, Sz3);
      Inc(LeafCnt);
      End
    Else
      Begin
      NextLeaf := NewPage;
      If i < Kept Then
        Begin
        {key i goes up; the next leaf starts with key i + 1}
        CloseLeaf(False);
        Promote(1, i, LeafNo, NextLeaf);
        LeafNo := NextLeaf;
        StartLeaf;
        End
      Else
        Begin
        {last key: the last key of this leaf goes up instead and key i starts the next leaf}
        Dec(LeafCnt);
        LeafUsed := LastOfs;
        CloseLeaf(False);
        Promote(1, i - 1, LeafNo, NextLeaf);
        LeafNo := NextLeaf;
        StartLeaf;
        Sz3 := EncodeLeafKey(i);
        Move(EntBuf, Lf[LeafUsed], Sz3);
        LastOfs := LeafUsed;
        Inc(LeafUsed, Sz3);
        Inc(LeafCnt);
        End;
      End;
    Inc(i);
    End;
  {close what is open: the leaf, then every branch level; the top one is the root}
  If Top = 0 Then
    Begin
    CloseLeaf(True);
    Root := LeafNo;
    End
  Else
    Begin
    CloseLeaf(False);
    For j := 1 to Top Do
      If Lvl[j].No <> 0 Then
        CloseBranch(j, j = Top);
    Root := Lvl[Top].No;
    End;
  FreeMem(Src, OrdSz);
  FreeMem(Dst, OrdSz);
  FreeMem(Ents, Sz);
  If Err = 0 Then
    Begin
    Case Kind Of
      'C': KT := $0400;
      'N': KT := $0008;
    Else
      KT := $0020;
    End;
    FillChar(H, SizeOf(H), 0);
    H[0] := Ord('i');
    PutL(H, 2, Root * PageBytes);
    PutW(H, 6, KT);
    PutW(H, 8, KL);
    For j := 1 to Length(T^.KeyExpr) Do
      H[14 + j - 1] := Ord(T^.KeyExpr[j]);
    WritePage(HdrPage, H);
    End;
  If Err <> 0 Then
    WError := Err;
  End;


Procedure Nsxw.Build(Var DB: DataBase);
  Var
    i, j: Word;
    H: Page1024;
    HdrPage: Array[1..NsxwMaxTags] of LongInt;
    E: Word;

  Begin
  WError := 0;
  TableFlagged := False;
  If W^.NumTags < 1 Then
    Begin
    WError := 1173;
    Exit;
    End;
  For i := 2 to W^.NumTags Do
    For j := 1 to i - 1 Do
      If W^.Tags[i].Name = W^.Tags[j].Name Then
        WError := 1174;
  If WError <> 0 Then
    Exit;
  W^.FName := W^.NsxName + '.NSX';
  For i := 1 to Length(W^.NsxName) Do
    If W^.NsxName[i] <> UpCase(W^.NsxName[i]) Then
      W^.FName := W^.NsxName + '.nsx';
  mfAssign(W^.F, W^.FName);
  WError := IoResult;
  If WError = 0 Then
    Begin
    FileMode := fmReadWrite + fmDenyNone;
    mfRewrite(W^.F, PageBytes);
    WError := IoResult;
    End;
  If WError <> 0 Then
    Exit;
  FillChar(H, SizeOf(H), 0);
  BlockWrite(W^.F, H, 1);                    {page 0, rewritten at the end}
  W^.NextPage := 1;
  i := 1;
  While (i <= W^.NumTags) and (WError = 0) Do
    Begin
    BuildTag(DB, i, HdrPage[i]);
    Inc(i);
    End;
  If WError = 0 Then
    Begin
    FillChar(H, SizeOf(H), 0);
    H[0] := Ord('i');
    PutW(H, 2, W^.NumTags);
    PutW(H, 4, 1);
    PutL(H, 6, -1);                          {no free pages}
    PutL(H, 10, W^.NextPage * PageBytes);
    For i := 1 to W^.NumTags Do
      Begin
      For j := 1 to Length(W^.Tags[i].Name) Do
        H[14 + (i - 1) * 16 + j - 1] := Ord(W^.Tags[i].Name[j]);
      PutL(H, 14 + (i - 1) * 16 + 12, HdrPage[i] * PageBytes);
      End;
    Seek(W^.F, 0);
    BlockWrite(W^.F, H, 1);
    E := IoResult;
    If E <> 0 Then
      WError := E;
    End;
  Close(W^.F);
  E := IoResult;
  If (E <> 0) and (WError = 0) Then
    WError := E;
  If WError = 0 Then
    TableFlagged := DB.MarkProductionIndex(W^.NsxName);
  End;

End.
