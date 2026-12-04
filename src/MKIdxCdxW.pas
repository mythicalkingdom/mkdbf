{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit MKIdxCdxW;
{$I MKB.Def}

{
     MKIdxCdxW - write FoxPro CDX (compound index) files.  The writer behind CdxIdxObj.AddTag and
     Build (MKIdxCdx); it can also be used on its own.

     Describe the tags, then build the whole file from a DBF:

       W.Init('ROOMS');
       W.AddTag('ROOMNAME', 'roomname', '', 10, False);
       W.AddTag('AUDIO', 'roomname', 'TRIM(UPPER(facility))=="AUDIO"', 10, False);
       W.Build(DB);                               (writes ROOMS.CDX)

     Key and FOR expressions are evaluated by MKExpr: field names, + to join
     text, UPPER, STR, DELETED() and so on (see that unit).  The file is
     written complete, with every leaf page packed full and the pages laid
     out as in the files Visual FoxPro writes: the compound header, the tag
     directory, then each tag's header followed by its pages.

     What is checked: every file written for the sample DBFs (rooms,
     foxprodb, stonefield, prrolls) was read back with MKCDX and holds the same
     keys and record numbers, in the same order, as the CDX that came with the
     DBF, and an independent Python decoder (tests/cdxcheck.py) accepts it.
     NOT checked: that FoxPro itself opens these files.  Header fields whose
     meaning is not known (the statistics words at 16..31 of a tag header) are
     written as zero.  Descending tags are not written.  A table with a structural
     CDX has byte 28 of its DBF header set to 1: Build does that (see TableFlagged) when
     the table was opened for writing and the CDX has the table's name.
}

Interface

Uses MKDBF;

Const
  CdxwMaxTags = 32;

Type
  CdxwTagRec = Record
    Name: String[10];
    KeyExpr: String[200];
    ForExpr: String[200];
    KeyLen: Word;                 {0 = work it out from the first record}
    Unique: Boolean;
    End;

Type
  CdxwRecType = Record
    CdxName: String[128];
    FName: String[255];
    F: File;
    NumTags: Word;
    Tags: Array[1..CdxwMaxTags] of CdxwTagRec;
    NextBlock: LongInt;           {next free 512 byte block in the file}
    End;

Type
  Cdxw = Object
    W: ^CdxwRecType;
    CwError: Word;
    TableFlagged: Boolean;        {the DBF header's production index flag was set by Build}
    Procedure Init(Nm: String);
    Procedure Done;
    Procedure AddTag(Nm, KeyExpr, ForExpr: String; KeyLen: Word; Unique: Boolean);
    Procedure Build(Var DB: DataBase);
    Procedure BuildTag(Var DB: DataBase; N: Word; Var HdrOfs: LongInt);   {internal}
    Function  WriteTree(Ents, Ord: Pointer; Count: LongInt; KL: Word; Fill: Byte;
                        Var RootOfs: LongInt): Word;                      {internal}
    End;

Implementation

Uses MKFile, MKString, MKExpr;

Type
  PLong = ^LongInt;
  PByteP = ^Byte;
  Page512 = Array[0..511] of Byte;
  Hdr1024 = Array[0..1023] of Byte;
  KeyArr = Array[0..255] of Byte;

Procedure PutL(Var B; Ofs: Word; V: LongInt);
  Begin
  PLong(PtrUInt(@B) + Ofs)^ := V;
  End;

Procedure PutW(Var B; Ofs: Word; V: Word);
  Begin
  PByteP(PtrUInt(@B) + Ofs)^ := V And $FF;
  PByteP(PtrUInt(@B) + Ofs + 1)^ := V Shr 8;
  End;

Procedure PutBE(Var B; Ofs: Word; V: LongInt);
  Begin
  PByteP(PtrUInt(@B) + Ofs)^ := (V Shr 24) And $FF;
  PByteP(PtrUInt(@B) + Ofs + 1)^ := (V Shr 16) And $FF;
  PByteP(PtrUInt(@B) + Ofs + 2)^ := (V Shr 8) And $FF;
  PByteP(PtrUInt(@B) + Ofs + 3)^ := V And $FF;
  End;

{number of bits needed to hold V (at least 1)}
Function BitsFor(V: LongInt): Byte;
  Var
    n: Byte;

  Begin
  n := 1;
  While (n < 32) and ((V Shr n) <> 0) Do
    Inc(n);
  BitsFor := n;
  End;

Function EntryKey(Ents, Ord: Pointer; KL: Word; J: LongInt): PByteP;
  Var
    E: LongInt;

  Begin
  If Ord = Nil Then
    E := J
  Else
    E := PLong(PtrUInt(Ord) + (J - 1) * 4)^;
  EntryKey := PByteP(PtrUInt(Ents) + (E - 1) * (KL + 4));
  End;

Function EntryRec(Ents, Ord: Pointer; KL: Word; J: LongInt): LongInt;
  Begin
  EntryRec := PLong(PtrUInt(EntryKey(Ents, Ord, KL, J)) + KL)^;
  End;


{Pack leaf entries First, First+1, ... into one 512 byte page, as many as
 fit.  Returns how many went in.  Left and Right are the neighbouring leaf
 offsets (-1 none); Right is only used when entries remain.}
Function PackLeaf(Var Pg: Page512; Ents, Ord: Pointer; First, Count: LongInt;
                  KL: Word; Fill: Byte; Left, Right: LongInt; Attr: Word): Word;
  Var
    DupB, TrlB, RecB, Hold: Byte;
    n, i, Dup, Trl, Take, SumTake, Need: Word;
    MaxRec, Rec: LongInt;
    Dups, Trls: Array[1..512] of Byte;
    P, Prev: PByteP;
    V: Int64;
    EndPos, EntEnd, k: Integer;
    NewBits, NewHold: Byte;
    Mask: LongInt;

  Begin
  DupB := BitsFor(KL);
  TrlB := DupB;
  FillChar(Pg, SizeOf(Pg), 0);
  n := 0;
  SumTake := 0;
  MaxRec := 0;
  Prev := Nil;
  Hold := 1;
  While First + n <= Count Do
    Begin
    P := EntryKey(Ents, Ord, KL, First + n);
    Rec := EntryRec(Ents, Ord, KL, First + n);
    Dup := 0;
    If Prev <> Nil Then
      While (Dup < KL) and (PByteP(PtrUInt(P) + Dup)^ = PByteP(PtrUInt(Prev) + Dup)^) Do
        Inc(Dup);
    Trl := 0;
    While (Trl < KL - Dup) and (PByteP(PtrUInt(P) + KL - 1 - Trl)^ = Fill) Do
      Inc(Trl);
    Take := KL - Dup - Trl;
    If Rec > MaxRec Then
      NewBits := BitsFor(Rec)
    Else
      NewBits := BitsFor(MaxRec);
    NewHold := (NewBits + DupB + TrlB + 7) Div 8;
    Need := 24 + (n + 1) * NewHold + SumTake + Take;
    If ((Need > 512) or (n >= 512)) and (n > 0) Then
      Break;
    Inc(n);
    Dups[n] := Dup;
    Trls[n] := Trl;
    Inc(SumTake, Take);
    If Rec > MaxRec Then
      MaxRec := Rec;
    Hold := NewHold;
    Prev := P;
    End;
  {the record number takes whatever bits are left in the packed bytes}
  RecB := Hold * 8 - DupB - TrlB;
  EndPos := 512;
  EntEnd := 24 + n * Hold;
  For i := 1 to n Do
    Begin
    P := EntryKey(Ents, Ord, KL, First + i - 1);
    Rec := EntryRec(Ents, Ord, KL, First + i - 1);
    Dup := Dups[i];
    Trl := Trls[i];
    Take := KL - Dup - Trl;
    V := Rec;
    V := V Or (Int64(Dup) Shl RecB) Or (Int64(Trl) Shl (RecB + DupB));
    For k := 0 to Hold - 1 Do
      Pg[24 + (i - 1) * Hold + k] := (V Shr (8 * k)) And $FF;
    Dec(EndPos, Take);
    If Take > 0 Then
      Move(PByteP(PtrUInt(P) + Dup)^, Pg[EndPos], Take);
    End;
  PutW(Pg, 0, Attr);
  PutW(Pg, 2, n);
  PutL(Pg, 4, Left);
  If First + n <= Count Then
    PutL(Pg, 8, Right)
  Else
    PutL(Pg, 8, -1);
  PutW(Pg, 12, EndPos - EntEnd);
  If RecB >= 32 Then
    Mask := -1
  Else
    Mask := (LongInt(1) Shl RecB) - 1;
  PutL(Pg, 14, Mask);
  Pg[18] := (1 Shl DupB) - 1;
  Pg[19] := (1 Shl TrlB) - 1;
  Pg[20] := RecB;
  Pg[21] := DupB;
  Pg[22] := TrlB;
  Pg[23] := Hold;
  PackLeaf := n;
  End;


{An empty leaf: no entries, header fields as Visual FoxPro sets them}
Procedure EmptyLeaf(Var Pg: Page512; KL: Word);
  Var
    DupB, RecB, Hold: Byte;
    Mask: LongInt;

  Begin
  DupB := BitsFor(KL);
  Hold := (9 + 2 * DupB + 7) Div 8;
  RecB := Hold * 8 - 2 * DupB;
  FillChar(Pg, SizeOf(Pg), 0);
  PutW(Pg, 0, 3);
  PutW(Pg, 2, 0);
  PutL(Pg, 4, -1);
  PutL(Pg, 8, -1);
  PutW(Pg, 12, 488);
  Mask := (LongInt(1) Shl RecB) - 1;
  PutL(Pg, 14, Mask);
  Pg[18] := (1 Shl DupB) - 1;
  Pg[19] := (1 Shl DupB) - 1;
  Pg[20] := RecB;
  Pg[21] := DupB;
  Pg[22] := DupB;
  Pg[23] := Hold;
  End;


Procedure Cdxw.Init(Nm: String);
  Begin
  New(W);
  FillChar(W^, SizeOf(W^), 0);
  W^.CdxName := Nm;
  CwError := 0;
  End;


Procedure Cdxw.Done;
  Begin
  Dispose(W);
  W := Nil;
  End;


Procedure Cdxw.AddTag(Nm, KeyExpr, ForExpr: String; KeyLen: Word; Unique: Boolean);
  Var
    i: Word;

  Begin
  CwError := 0;
  If W^.NumTags >= CdxwMaxTags Then
    CwError := 1170
  Else
    If ((Length(Nm) < 1) or (Length(Nm) > 10) or (Length(KeyExpr) > 200) or
        (Length(ForExpr) > 200) or (KeyLen > 240)) Then
      CwError := 1171
    Else
      Begin
      Inc(W^.NumTags);
      W^.Tags[W^.NumTags].Name := Nm;
      For i := 1 to Length(Nm) Do
        W^.Tags[W^.NumTags].Name[i] := UpCase(Nm[i]);
      W^.Tags[W^.NumTags].KeyExpr := KeyExpr;
      W^.Tags[W^.NumTags].ForExpr := ForExpr;
      W^.Tags[W^.NumTags].KeyLen := KeyLen;
      W^.Tags[W^.NumTags].Unique := Unique;
      End;
  End;


{Write the leaves and branch pages of one tree from Count sorted entries and
 return the offset of its root page.  Pages are appended to the file at
 W^.NextBlock.}
Function Cdxw.WriteTree(Ents, Ord: Pointer; Count: LongInt; KL: Word; Fill: Byte;
                        Var RootOfs: LongInt): Word;
  Var
    Pg: Page512;
    Err: Word;
    Kids, NewKids: Pointer;
    KidSize, Cap, NKids, NNew, First, Used, j, Fan, Take: LongInt;
    Ofs: LongInt;

  Function KidPtr(Buf: Pointer; Num: LongInt): PByteP;
    Begin
    KidPtr := PByteP(PtrUInt(Buf) + (Num - 1) * KidSize);
    End;

  Procedure WritePage(Block: LongInt);
    Begin
    Seek(W^.F, Block);
    Err := IoResult;
    If Err = 0 Then
      Begin
      BlockWrite(W^.F, Pg, 1);
      Err := IoResult;
      End;
    End;

  Procedure AddKid(KidOfs, Rec: LongInt; Key: PByteP);
    Begin
    If NKids >= Cap Then
      Begin
      Cap := Cap * 2;
      ReAllocMem(Kids, Cap * KidSize);
      End;
    Inc(NKids);
    PLong(KidPtr(Kids, NKids))^ := KidOfs;
    PLong(PtrUInt(KidPtr(Kids, NKids)) + 4)^ := Rec;
    Move(Key^, PByteP(PtrUInt(KidPtr(Kids, NKids)) + 8)^, KL);
    End;

  Begin
  Err := 0;
  KidSize := 8 + KL;
  Cap := 256;
  NKids := 0;
  GetMem(Kids, Cap * KidSize);
  NewKids := Nil;
  If Count < 1 Then
    Begin
    EmptyLeaf(Pg, KL);
    RootOfs := W^.NextBlock * 512;
    WritePage(W^.NextBlock);
    Inc(W^.NextBlock);
    FreeMem(Kids, Cap * KidSize);
    WriteTree := Err;
    Exit;
    End;
  {leaves}
  First := 1;
  While ((First <= Count) and (Err = 0)) Do
    Begin
    Ofs := W^.NextBlock * 512;
    Used := PackLeaf(Pg, Ents, Ord, First, Count, KL, Fill,
                     Ofs - 512, Ofs + 512, 2);
    If First = 1 Then
      PutL(Pg, 4, -1);                       {no left neighbour}
    If (First = 1) and (First + Used > Count) Then
      PutW(Pg, 0, 3);                        {the only page: root and leaf}
    WritePage(W^.NextBlock);
    AddKid(Ofs, EntryRec(Ents, Ord, KL, First + Used - 1),
           EntryKey(Ents, Ord, KL, First + Used - 1));
    Inc(W^.NextBlock);
    Inc(First, Used);
    End;
  {branch levels, until one page is left}
  Fan := (512 - 12) Div (KL + 8);
  While ((Err = 0) and (NKids > 1)) Do
    Begin
    GetMem(NewKids, Cap * KidSize);
    NNew := 0;
    First := 1;
    While ((First <= NKids) and (Err = 0)) Do
      Begin
      Take := NKids - First + 1;
      If Take > Fan Then
        Take := Fan;
      Ofs := W^.NextBlock * 512;
      FillChar(Pg, SizeOf(Pg), 0);
      If (First = 1) and (First + Take > NKids) Then
        PutW(Pg, 0, 1)                       {the top: root branch}
      Else
        PutW(Pg, 0, 0);
      PutW(Pg, 2, Take);
      If First = 1 Then
        PutL(Pg, 4, -1)
      Else
        PutL(Pg, 4, Ofs - 512);
      If First + Take > NKids Then
        PutL(Pg, 8, -1)
      Else
        PutL(Pg, 8, Ofs + 512);
      For j := 0 to Take - 1 Do
        Begin
        Move(PByteP(PtrUInt(KidPtr(Kids, First + j)) + 8)^, Pg[12 + j * (KL + 8)], KL);
        PutBE(Pg, 12 + j * (KL + 8) + KL, PLong(PtrUInt(KidPtr(Kids, First + j)) + 4)^);
        PutBE(Pg, 12 + j * (KL + 8) + KL + 4, PLong(KidPtr(Kids, First + j))^);
        End;
      WritePage(W^.NextBlock);
      Inc(NNew);
      PLong(KidPtr(NewKids, NNew))^ := Ofs;
      Move(PByteP(PtrUInt(KidPtr(Kids, First + Take - 1)) + 4)^,
           PByteP(PtrUInt(KidPtr(NewKids, NNew)) + 4)^, KL + 4);
      Inc(W^.NextBlock);
      Inc(First, Take);
      End;
    FreeMem(Kids, Cap * KidSize);
    Kids := NewKids;
    NewKids := Nil;
    NKids := NNew;
    End;
  RootOfs := PLong(KidPtr(Kids, 1))^;
  FreeMem(Kids, Cap * KidSize);
  WriteTree := Err;
  End;


{Evaluate one tag over the DBF, sort, and write its header and pages}
Procedure Cdxw.BuildTag(Var DB: DataBase; N: Word; Var HdrOfs: LongInt);
  Var
    T: ^CdxwTagRec;
    KL, Rec: Word;
    Kind: Char;
    Ents, Src, Dst, Tmp: Pointer;
    Total, Kept, r, i, Wd, Lo, Mid, Hi, A, B, K, Sz, OrdSz, Root: LongInt;
    Key: KeyArr;
    Err: Word;
    Ok: Boolean;
    H: Hdr1024;
    Fill: Byte;
    Opt: Byte;
    Dup: Boolean;
    j: Word;
    P1, P2: PByteP;

  Function Less(X, Z: LongInt): Boolean;        {entry X sorts before entry Z}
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
      Less := X < Z;                            {equal keys stay in record order}
    End;

  Begin
  T := @W^.Tags[N];
  Total := DB.NumberOfRecords;
  KL := T^.KeyLen;
  If KL = 0 Then
    Begin
    If Total < 1 Then
      Begin
      CwError := 1172;
      Exit;
      End;
    DB.GetRecord(1);
    KL := ExprKeyLength(DB, T^.KeyExpr, Kind);
    End
  Else
    Begin
    If Total > 0 Then
      DB.GetRecord(1);
    ExprKeyLength(DB, T^.KeyExpr, Kind);
    End;
  If ((KL < 1) or (KL > 240)) Then
    Begin
    CwError := 1172;                           {key length unusable}
    Exit;
    End;
  If (Kind = 'N') or (Kind = 'D') Then
    Fill := 0                                  {numbers: trailing zero bytes}
  Else
    Fill := 32;                                {text and logical: blanks}
  If (Total + 1) * (KL + 4) > 512 * 1024 * 1024 Then
    Begin
    CwError := 1120;
    Exit;
    End;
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
        Ok := True;
        If T^.ForExpr <> '' Then
          Begin
          Ok := EvalCondition(DB, T^.ForExpr, Rec);
          If Rec <> 0 Then
            Err := Rec;
          End;
        If Ok and (Err = 0) Then
          Begin
          Err := EvalKey(DB, T^.KeyExpr, KL, Key);
          If Err = 0 Then
            Begin
            Inc(Kept);
            Move(Key, PByteP(PtrUInt(Ents) + (Kept - 1) * (KL + 4))^, KL);
            PLong(PtrUInt(Ents) + (Kept - 1) * (KL + 4) + KL)^ := r;
            End;
          End;
        End;
      End;
  If Err <> 0 Then
    Begin
    CwError := Err;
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
  {a unique tag keeps the first record of each key}
  If T^.Unique And (Kept > 1) Then
    Begin
    K := 1;
    For i := 2 to Kept Do
      Begin
      P1 := PByteP(PtrUInt(Ents) + (PLong(PtrUInt(Src) + (K - 1) * 4)^ - 1) * (KL + 4));
      P2 := PByteP(PtrUInt(Ents) + (PLong(PtrUInt(Src) + (i - 1) * 4)^ - 1) * (KL + 4));
      Dup := True;
      For j := 0 to KL - 1 Do
        If PByteP(PtrUInt(P1) + j)^ <> PByteP(PtrUInt(P2) + j)^ Then
          Dup := False;
      If Not Dup Then
        Begin
        Inc(K);
        PLong(PtrUInt(Src) + (K - 1) * 4)^ := PLong(PtrUInt(Src) + (i - 1) * 4)^;
        End;
      End;
    Kept := K;
    End;
  {header first (two blocks), then the pages}
  HdrOfs := W^.NextBlock * 512;
  FillChar(H, SizeOf(H), 0);
  Seek(W^.F, W^.NextBlock);
  BlockWrite(W^.F, H, 2);
  Err := IoResult;
  Inc(W^.NextBlock, 2);
  If Err = 0 Then
    Err := WriteTree(Ents, Src, Kept, KL, Fill, Root);
  FreeMem(Src, OrdSz);
  FreeMem(Dst, OrdSz);
  FreeMem(Ents, Sz);
  If Err = 0 Then
    Begin
    FillChar(H, SizeOf(H), 0);
    PutL(H, 0, Root);
    PutW(H, 12, KL);
    Opt := $60;
    If T^.Unique Then
      Opt := Opt Or $01;
    If T^.ForExpr <> '' Then
      Opt := Opt Or $08;
    H[14] := Opt;
    H[15] := 1;
    PutW(H, 504, Length(T^.KeyExpr) + 1);
    If T^.ForExpr <> '' Then
      PutW(H, 506, Length(T^.ForExpr) + 1)
    Else
      PutW(H, 506, 1);
    PutW(H, 510, Length(T^.KeyExpr) + 1);
    For j := 1 to Length(T^.KeyExpr) Do
      H[512 + j - 1] := Ord(T^.KeyExpr[j]);
    For j := 1 to Length(T^.ForExpr) Do
      H[512 + Length(T^.KeyExpr) + 1 + j - 1] := Ord(T^.ForExpr[j]);
    Seek(W^.F, HdrOfs Div 512);
    BlockWrite(W^.F, H, 2);
    Err := IoResult;
    End;
  If Err <> 0 Then
    CwError := Err;
  End;


Procedure Cdxw.Build(Var DB: DataBase);
  Var
    i, j: Word;
    Order: Array[1..CdxwMaxTags] of Word;
    t: Word;
    HdrOfs: Array[1..CdxwMaxTags] of LongInt;
    H: Hdr1024;
    Pg: Page512;
    DirEnts: Array[0..CdxwMaxTags * 14] of Byte;
    Used: Word;
    Zero: Page512;
    S: String;

  Begin
  CwError := 0;
  TableFlagged := False;
  If W^.NumTags < 1 Then
    Begin
    CwError := 1173;
    Exit;
    End;
  {file name: .CDX, or .cdx when the name has lower case letters}
  W^.FName := W^.CdxName + '.CDX';
  For i := 1 to Length(W^.CdxName) Do
    If W^.CdxName[i] <> UpCase(W^.CdxName[i]) Then
      W^.FName := W^.CdxName + '.cdx';
  mfAssign(W^.F, W^.FName);
  CwError := IoResult;
  If CwError = 0 Then
    Begin
    FileMode := fmReadWrite + fmDenyNone;
    mfRewrite(W^.F, 512);
    CwError := IoResult;
    End;
  If CwError <> 0 Then
    Exit;
  {header (2 blocks) and the directory page (1 block) are filled in last}
  FillChar(Zero, SizeOf(Zero), 0);
  For i := 1 to 3 Do
    BlockWrite(W^.F, Zero, 1);
  W^.NextBlock := 3;
  {tags go into the directory in name order}
  For i := 1 to W^.NumTags Do
    Order[i] := i;
  For i := 1 to W^.NumTags - 1 Do
    For j := i + 1 to W^.NumTags Do
      If W^.Tags[Order[j]].Name < W^.Tags[Order[i]].Name Then
        Begin
        t := Order[i];
        Order[i] := Order[j];
        Order[j] := t;
        End;
  For i := 2 to W^.NumTags Do
    If W^.Tags[Order[i]].Name = W^.Tags[Order[i - 1]].Name Then
      CwError := 1174;                         {two tags with one name}
  i := 1;
  While (i <= W^.NumTags) and (CwError = 0) Do
    Begin
    BuildTag(DB, Order[i], HdrOfs[i]);
    Inc(i);
    End;
  If CwError = 0 Then
    Begin
    {directory: tag names padded with blanks, the header offset as the record}
    FillChar(DirEnts, SizeOf(DirEnts), 32);
    For i := 1 to W^.NumTags Do
      Begin
      S := W^.Tags[Order[i]].Name;
      For j := 1 to Length(S) Do
        DirEnts[(i - 1) * 14 + j - 1] := Ord(S[j]);
      PLong(@DirEnts[(i - 1) * 14 + 10])^ := HdrOfs[i];
      End;
    Used := PackLeaf(Pg, @DirEnts, Nil, 1, W^.NumTags, 10, 32, -1, -1, 3);
    If Used <> W^.NumTags Then
      CwError := 1175;
    Seek(W^.F, 2);
    BlockWrite(W^.F, Pg, 1);
    CwError := IoResult;
    End;
  If CwError = 0 Then
    Begin
    FillChar(H, SizeOf(H), 0);
    PutL(H, 0, 1024);
    PutW(H, 12, 10);
    H[14] := $E0;
    H[15] := 1;
    PutW(H, 504, 1);
    PutW(H, 506, 1);
    PutW(H, 510, 1);
    Seek(W^.F, 0);
    BlockWrite(W^.F, H, 2);
    CwError := IoResult;
    End;
  Close(W^.F);
  If CwError = 0 Then
    CwError := IoResult
  Else
    If IoResult <> 0 Then;
  If CwError = 0 Then
    TableFlagged := DB.MarkProductionIndex(W^.CdxName);
  End;


End.
