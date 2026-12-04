{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit MKIdxMdxW;
{$I MKB.Def}

{
     MKIdxMdxW - write dBase MDX (multiple index) files.  The writer behind MdxIdxObj.AddTag and
     Build (MKIdxMdx); it can also be used on its own.

     Describe the tags, then build the whole file from a DBF:

       W.Init('QAID');
       W.AddTag('QAID_NO', 'QAID_No', 0);
       W.AddTag('ENGINEER_IMPORTANCE', 'STR(Engineer_No)+STR(Importance)', 0);
       W.Build(DB);                               (writes QAID.MDX)

     Key expressions are evaluated by MKExpr.  Key length 0 means "as long as the
     expression gives".  The layout is that of the dBase for Windows files
     engineer.MDX and qaid.MDX: a 3072 byte header with the tag table, then for each
     tag a 1024 byte tag header followed by its 1024 byte pages.

     What is checked: engineer.MDX was rebuilt from engineer.dbf and came out
     identical byte for byte (apart from the dates); the character and '+' tags of
     qaid.MDX were rebuilt with the same keys, record numbers and expressions; an
     independent Python reader (tests/mdxcheck.py) accepts every file written.
     NOT checked: that dBase opens the files, and branch pages (the real files
     have none; they follow the DBD::XBase description, like the reader).

     Key types written: character ('C') and auto increment ('+', a field of that
     type used as it is).  Numeric keys are refused (error 1190): the 12 byte
     packed decimal format is only known for the digits 1, 2, 3 and 5.  Dates,
     logical keys, unique and descending tags are refused too.  A table with a
     production MDX has byte 28 of its DBF header set to 1: Build does that (see
     TableFlagged) when the table was opened for writing and the MDX has the table's name.
}

Interface

Uses MKDBF;

Const
  MdxwMaxTags = 48;

Type
  MdxwTagRec = Record
    Name: String[32];
    KeyExpr: String[200];
    KeyLen: Word;                 {0 = work it out}
    KeyType: Char;                {C or +, set by Build}
    End;

Type
  MdxwRecType = Record
    MdxName: String[128];
    FName: String[255];
    F: File;
    NumTags: Word;
    Tags: Array[1..MdxwMaxTags] of MdxwTagRec;
    NextBlock: LongInt;           {next free 512 byte block}
    End;

Type
  Mdxw = Object
    W: ^MdxwRecType;
    WError: Word;
    TableFlagged: Boolean;        {the DBF header's production index flag was set by Build}
    Procedure Init(Nm: String);
    Procedure Done;
    Procedure AddTag(Nm, KeyExpr: String; KeyLen: Word);
    Procedure Build(Var DB: DataBase);
    Procedure BuildTag(Var DB: DataBase; N: Word; Var HdrBlock: LongInt);   {internal}
    Function  WriteTree(Ents, Ord: Pointer; Count: LongInt; KL: Word;
                        Var RootBlock: LongInt): Word;                      {internal}
    End;

Implementation

Uses Dos, MKFile, MKString, MKExpr;

Const
  PageBytes = 1024;
  PageBlocks = 2;

Type
  PLong = ^LongInt;
  PByteP = ^Byte;
  Page1024 = Array[0..1023] of Byte;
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


Procedure Mdxw.Init(Nm: String);
  Begin
  New(W);
  FillChar(W^, SizeOf(W^), 0);
  W^.MdxName := Nm;
  WError := 0;
  End;


Procedure Mdxw.Done;
  Begin
  Dispose(W);
  W := Nil;
  End;


Procedure Mdxw.AddTag(Nm, KeyExpr: String; KeyLen: Word);
  Var
    i: Word;

  Begin
  WError := 0;
  If W^.NumTags >= MdxwMaxTags Then
    WError := 1170
  Else
    If ((Length(Nm) < 1) or (Length(Nm) > 32) or (Length(KeyExpr) > 200) or (KeyLen > 240)) Then
      WError := 1171
    Else
      Begin
      Inc(W^.NumTags);
      W^.Tags[W^.NumTags].Name := Nm;
      For i := 1 to Length(Nm) Do
        W^.Tags[W^.NumTags].Name[i] := UpCase(Nm[i]);
      W^.Tags[W^.NumTags].KeyExpr := KeyExpr;
      W^.Tags[W^.NumTags].KeyLen := KeyLen;
      End;
  End;


{Write the leaf and branch pages of one tag from Count sorted entries; give
 back the block of the root page.  Pages go at W^.NextBlock.}
Function Mdxw.WriteTree(Ents, Ord: Pointer; Count: LongInt; KL: Word;
                        Var RootBlock: LongInt): Word;
  Var
    Pg: Page1024;
    Err: Word;
    ES, MaxK: Word;
    Kids, NewKids: Pointer;
    KidSize, Cap, NKids, NNew, First, Take, i, j: LongInt;
    Blk: LongInt;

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
      BlockWrite(W^.F, Pg, PageBlocks);
      Err := IoResult;
      End;
    End;

  Procedure AddKid(Block: LongInt; Key: PByteP);
    Begin
    If NKids >= Cap Then
      Begin
      Cap := Cap * 2;
      ReAllocMem(Kids, Cap * KidSize);
      End;
    Inc(NKids);
    PLong(KidPtr(Kids, NKids))^ := Block;
    Move(Key^, PByteP(PtrUInt(KidPtr(Kids, NKids)) + 4)^, KL);
    End;

  Begin
  Err := 0;
  ES := KL + 4;
  MaxK := (PageBytes - 12) Div ES;
  KidSize := 4 + KL;
  Cap := 256;
  NKids := 0;
  GetMem(Kids, Cap * KidSize);
  NewKids := Nil;
  If Count < 1 Then
    Begin
    FillChar(Pg, SizeOf(Pg), 0);
    RootBlock := W^.NextBlock;
    WritePage(W^.NextBlock);
    Inc(W^.NextBlock, PageBlocks);
    FreeMem(Kids, Cap * KidSize);
    WriteTree := Err;
    Exit;
    End;
  {leaves: record number, then the key}
  First := 1;
  While ((First <= Count) and (Err = 0)) Do
    Begin
    Take := Count - First + 1;
    If Take > MaxK Then
      Take := MaxK;
    FillChar(Pg, SizeOf(Pg), 0);
    PutL(Pg, 0, Take);
    For j := 0 to Take - 1 Do
      Begin
      PutL(Pg, 8 + j * ES, PLong(PtrUInt(EntryKey(Ents, Ord, KL, First + j)) + KL)^);
      Move(EntryKey(Ents, Ord, KL, First + j)^, Pg[8 + j * ES + 4], KL);
      End;
    Blk := W^.NextBlock;
    WritePage(Blk);
    AddKid(Blk, EntryKey(Ents, Ord, KL, First + Take - 1));
    Inc(W^.NextBlock, PageBlocks);
    Inc(First, Take);
    End;
  {branches: child page, then the highest key below it; the child for keys
   beyond the last one follows the last entry}
  While ((Err = 0) and (NKids > 1)) Do
    Begin
    GetMem(NewKids, Cap * KidSize);
    NNew := 0;
    First := 1;
    While ((First <= NKids) and (Err = 0)) Do
      Begin
      Take := NKids - First + 1;
      If Take > MaxK + 1 Then
        Take := MaxK + 1;
      FillChar(Pg, SizeOf(Pg), 0);
      PutL(Pg, 0, Take - 1);
      For j := 0 to Take - 2 Do
        Begin
        PutL(Pg, 8 + j * ES, PLong(KidPtr(Kids, First + j))^);
        Move(PByteP(PtrUInt(KidPtr(Kids, First + j)) + 4)^, Pg[8 + j * ES + 4], KL);
        End;
      PutL(Pg, 8 + (Take - 1) * ES, PLong(KidPtr(Kids, First + Take - 1))^);
      Blk := W^.NextBlock;
      WritePage(Blk);
      Inc(NNew);
      PLong(KidPtr(NewKids, NNew))^ := Blk;
      Move(PByteP(PtrUInt(KidPtr(Kids, First + Take - 1)) + 4)^,
           PByteP(PtrUInt(KidPtr(NewKids, NNew)) + 4)^, KL);
      Inc(W^.NextBlock, PageBlocks);
      Inc(First, Take);
      End;
    FreeMem(Kids, Cap * KidSize);
    Kids := NewKids;
    NewKids := Nil;
    NKids := NNew;
    End;
  RootBlock := PLong(KidPtr(Kids, 1))^;
  FreeMem(Kids, Cap * KidSize);
  WriteTree := Err;
  End;


{Evaluate one tag over the DBF, sort, and write its header and pages}
Procedure Mdxw.BuildTag(Var DB: DataBase; N: Word; Var HdrBlock: LongInt);
  Var
    T: ^MdxwTagRec;
    KL: Word;
    Kind: Char;
    Ents, Src, Dst, Tmp: Pointer;
    Total, Kept, r, i, Wd, Lo, Mid, Hi, A, B, K, Sz, OrdSz, Root: LongInt;
    Key: KeyArr;
    Err: Word;
    H: Page1024;
    j, FldNo: Word;
    Year, Month, Day, DOW: Word;
    IsAuto: Boolean;
    Upr, FName: String;
    V: ExprVal;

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

  Begin
  T := @W^.Tags[N];
  Total := DB.NumberOfRecords;
  {a key that is just a field of type + is an auto increment key}
  IsAuto := False;
  Upr := '';
  For j := 1 to Length(T^.KeyExpr) Do
    Upr := Upr + UpCase(T^.KeyExpr[j]);
  Upr := StripBoth(Upr, ' ');
  For FldNo := 1 to DB.DB^.NumFields Do
    If (DB.DB^.DBFields[FldNo].FldType = '+') Then
      Begin
      FName := '';
      For j := 1 to Length(DB.FieldName(FldNo)) Do
        FName := FName + UpCase(DB.FieldName(FldNo)[j]);
      If FName = Upr Then
        IsAuto := True;
      End;
  If IsAuto Then
    Begin
    Kind := 'C';
    KL := 4;
    T^.KeyType := '+';
    End
  Else
    Begin
    KL := T^.KeyLen;
    If Total > 0 Then
      DB.GetRecord(1);
    If Total > 0 Then
      Begin
      Err := EvalExpr(DB, T^.KeyExpr, V);
      If Err <> 0 Then
        Begin
        WError := Err;                        {the expression does not work on this table}
        Exit;
        End;
      Kind := V.Kind;
      If (KL = 0) and (Kind = 'C') Then
        KL := Length(V.S);
      End
    Else
      Kind := 'C';
    If Kind <> 'C' Then
      Begin
      WError := 1190;                         {numeric, date and logical keys are not written}
      Exit;
      End;
    T^.KeyType := 'C';
    End;
  If ((KL < 1) or (KL > 240)) Then
    Begin
    WError := 1172;
    Exit;
    End;
  If (Total + 1) * (KL + 4) > 512 * 1024 * 1024 Then
    Begin
    WError := 1120;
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
  {tag header first (two blocks), then the pages}
  HdrBlock := W^.NextBlock;
  FillChar(H, SizeOf(H), 0);
  Seek(W^.F, W^.NextBlock);
  BlockWrite(W^.F, H, PageBlocks);
  Err := IoResult;
  Inc(W^.NextBlock, PageBlocks);
  If Err = 0 Then
    Err := WriteTree(Ents, Src, Kept, KL, Root);
  FreeMem(Src, OrdSz);
  FreeMem(Dst, OrdSz);
  FreeMem(Ents, Sz);
  If Err = 0 Then
    Begin
    GetDate(Year, Month, Day, DOW);
    Dec(Year, 1900);
    While Year > 99 Do
      Dec(Year, 100);
    FillChar(H, SizeOf(H), 0);
    PutL(H, 0, Root);
    PutL(H, 4, PageBlocks);
    H[8] := $10;
    H[9] := Ord(T^.KeyType);
    PutW(H, 12, KL);
    PutW(H, 14, (PageBytes - 12) Div (KL + 4));
    PutW(H, 18, KL + 4);
    PutL(H, 20, Total + 1);
    For j := 1 to Length(T^.KeyExpr) Do
      H[24 + j - 1] := Ord(T^.KeyExpr[j]);
    PutW(H, 246, 1);
    PutL(H, 248, Root);
    PutL(H, 252, Root);
    H[257] := Year;
    H[258] := Month;
    H[259] := Day;
    Seek(W^.F, HdrBlock);
    BlockWrite(W^.F, H, PageBlocks);
    Err := IoResult;
    End;
  If Err <> 0 Then
    WError := Err;
  End;


Procedure Mdxw.Build(Var DB: DataBase);
  Var
    i, j, n: Word;
    Hdr: Array[0..3071] of Byte;
    HdrBlock: Array[1..MdxwMaxTags] of LongInt;
    Year, Month, Day, DOW: Word;
    Base: String;
    Zero: Array[0..511] of Byte;
    Left, Right, Parent: Array[1..MdxwMaxTags] of Byte;
    Cur: Word;
    Placed: Boolean;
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
  W^.FName := W^.MdxName + '.MDX';
  For i := 1 to Length(W^.MdxName) Do
    If W^.MdxName[i] <> UpCase(W^.MdxName[i]) Then
      W^.FName := W^.MdxName + '.mdx';
  mfAssign(W^.F, W^.FName);
  WError := IoResult;
  If WError = 0 Then
    Begin
    FileMode := fmReadWrite + fmDenyNone;
    mfRewrite(W^.F, 512);
    WError := IoResult;
    End;
  If WError <> 0 Then
    Exit;
  FillChar(Zero, SizeOf(Zero), 0);
  For i := 1 to 6 Do
    BlockWrite(W^.F, Zero, 1);
  W^.NextBlock := 6;
  i := 1;
  While (i <= W^.NumTags) and (WError = 0) Do
    Begin
    BuildTag(DB, i, HdrBlock[i]);
    Inc(i);
    End;
  If WError = 0 Then
    Begin
    {the tag names form a binary tree, built in the order the tags were added}
    FillChar(Left, SizeOf(Left), 0);
    FillChar(Right, SizeOf(Right), 0);
    FillChar(Parent, SizeOf(Parent), 0);
    For i := 2 to W^.NumTags Do
      Begin
      Cur := 1;
      Placed := False;
      While Not Placed Do
        If W^.Tags[i].Name < W^.Tags[Cur].Name Then
          If Left[Cur] = 0 Then
            Begin
            Left[Cur] := i;
            Parent[i] := Cur;
            Placed := True;
            End
          Else
            Cur := Left[Cur]
        Else
          If Right[Cur] = 0 Then
            Begin
            Right[Cur] := i;
            Parent[i] := Cur;
            Placed := True;
            End
          Else
            Cur := Right[Cur];
      End;
    FillChar(Hdr, SizeOf(Hdr), 0);
    GetDate(Year, Month, Day, DOW);
    Dec(Year, 1900);
    While Year > 99 Do
      Dec(Year, 100);
    Hdr[0] := 3;
    Hdr[1] := Year;
    Hdr[2] := Month;
    Hdr[3] := Day;
    Base := W^.MdxName;
    n := Length(Base);
    While (n > 0) and (Base[n] <> '/') and (Base[n] <> '\') and (Base[n] <> ':') Do   {no folder, on either system}
      Dec(n);
    Base := Copy(Base, n + 1, 255);
    For j := 1 to Length(Base) Do
      If j <= 16 Then
        Hdr[4 + j - 1] := Ord(UpCase(Base[j]));
    PutW(Hdr, 20, PageBlocks);
    PutW(Hdr, 22, PageBytes);
    Hdr[24] := 1;
    Hdr[25] := 48;
    Hdr[26] := 43;
    PutW(Hdr, 28, W^.NumTags);
    PutW(Hdr, 30, W^.NumTags + 1);
    PutL(Hdr, 32, W^.NextBlock);
    Hdr[44] := Year;
    Hdr[45] := Month;
    Hdr[46] := Day;
    Hdr[551] := 1;
    For i := 1 to W^.NumTags Do
      Begin
      n := 555 + (i - 1) * 43;
      PutL(Hdr, n, HdrBlock[i]);
      For j := 1 to Length(W^.Tags[i].Name) Do
        Hdr[n + 4 + j - 1] := Ord(W^.Tags[i].Name[j]);
      Hdr[n + 37] := $10;
      Hdr[n + 38] := Left[i];
      Hdr[n + 39] := Right[i];
      Hdr[n + 40] := Parent[i];
      Hdr[n + 41] := 2;
      Hdr[n + 42] := Ord(W^.Tags[i].KeyType);
      End;
    Seek(W^.F, 0);
    BlockWrite(W^.F, Hdr, 6);
    WError := IoResult;
    End;
  Close(W^.F);
  If WError = 0 Then
    WError := IoResult
  Else
    If IoResult <> 0 Then;
  If WError = 0 Then
    TableFlagged := DB.MarkProductionIndex(W^.MdxName);
  End;


End.
