{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit MKIdxMdx;
{$I MKB.Def}

{
     MKIdxMdx - dBase IV / dBase for Windows MDX (multiple index) files, a descendant of
     AbsIdxObj (MKIdxAbs): reading, adding and removing single keys, and writing a whole file

     One MDX file holds up to 48 indexes ("tags"), each a B+ tree of pages.
     Select a tag, then walk it in key order or look a key up.

       Mdx.Init('QAID');  Mdx.OpenIdxRead;      (file QAID.MDX)
       Mdx.SelectTag(Mdx.FindTag('IMPORTANCE'));
       Mdx.SeekFirst;
       While Mdx.IdxError = 0 Do
         Begin
         WriteLn(Mdx.GetCurrRecord);            (record number in the DBF)
         Mdx.SeekNext;                          (IdxError = 9999 at the end)
         End;

     What is verified and what is not:
       Verified against real files (dBase for Windows, qaid.MDX and
       engineer.MDX): file header, tag table, tag header, leaf pages, and
       character, '+' (auto increment) and 'N' (packed decimal, positive,
       1 to 9) keys.
       NOT verified, written from the DBD::XBase module's reading of the
       format and tested only on files made to that description: branch
       pages (the real files are all single page trees), 'D' and 'F' keys
       (assumed to be 8 byte doubles), descending tags (the key format bits
       are exposed but not acted on), and the FOR condition (not read).

     Changing an index: open it with OpenIdx, select the tag, then

       Mdx.InsertKey('SMITH', 17);        Mdx.DeleteKey('SMITH', 17);
       Mdx.InsertLongKey(5, 17);          Mdx.DeleteLongKey(5, 17);        ('+' tags)
       Mdx.InsertNumKey(12.5, 17);        Mdx.DeleteNumKey(12.5, 17);      (D and F tags)

     The key and the record number name one entry; equal keys are in record order.
     Keys are padded to the key length (with blanks for character tags).  'N'
     (packed decimal) keys can be given as raw bytes only, their coding is not
     known well enough to make them from a number.  This is a B+ tree whose branch
     entries hold a copy of the highest key of the child: a full leaf splits in two
     (and a full branch page likewise, up to a new root); an emptied leaf is removed
     from its branch, and a root left with one child is replaced by it.  A branch
     page can be left without keys (one child), because all leaves must stay on one
     level.  Pages that go out of use stay in the file unreferenced (no free list:
     call Reindex(DB) to reclaim them).  Unique tags are refused
     (1050); the FOR condition is the caller's.  The tag header bytes 248 and 252, which
     hold the root of a one page tree, are moved along with the root when they
     equal it; byte 20..23 is raised to the highest record number + 1.  NOT
     verified: that dBase opens a changed file, and the meaning of those header
     fields in trees of more than one page (no such real file was seen).
     Errors: 1090 not opened for update, 1112 the key and record are already
     there, 1110 not there.

     Making an index: AddTag once for each tag, then Build(DB) writes the whole file from the
     table (see MKIdxMdxW, the unit that does it, for the layout and for what was checked).
     Key types written are character and '+' (a field of that type used as it is); numeric,
     date and logical keys, FOR conditions, unique and descending tags are refused (1190).
     When the table was opened for writing and the file has the table's name, Build sets byte
     28 of the DBF header (TableFlagged says so).
}

Interface

Uses MKDBF, MKIdxAbs, MKIdxMdxW;

Const
  MdxMaxTags = 48;
  MdxMaxLevel = 32;
  MdxMaxPage = 4096;

Type
  MdxPageType = Array[0..MdxMaxPage - 1] of Byte;

Type
  MdxTagRec = Record
    Name: String[40];
    HdrPage: LongInt;               {block of the tag header}
    KeyFmt: Byte;
    LeftTag: Byte;                  {tag directory tree, 1 based, 0 = none}
    RightTag: Byte;
    ParentTag: Byte;
    KeyType: Char;                  {C N D F + as given in the tag table}
    End;

Type
  MdxPathRec = Record
    Blk: LongInt;                   {page}
    Ctr: Word;                      {entry / child number chosen on it}
    N: Word;                        {number of keys on it}
    End;

Type
  MdxRecType = Record
    MdxName: String[128];
    FName: String[255];
    F: File;
    Opened: Boolean;
    WInit: Boolean;                 {Wr is set up (AddTag was called)}
    Wr: Mdxw;                       {the writer, for AddTag and Build}
    Writable: Boolean;              {opened with OpenUpdate}
    TagNext: LongInt;               {tag header, bytes 20..23: highest record number + 1}
    Version: Byte;
    PageBlocks: Word;               {512 byte blocks per page}
    PageBytes: Word;
    FileBlocks: LongInt;
    TagLen: Byte;
    NumTags: Word;
    Tags: Array[1..MdxMaxTags] of MdxTagRec;
    Cur: Word;                      {selected tag, 0 = none}
    Root: LongInt;
    KeyType: Char;
    KeyFmt: Byte;
    KeyLen: Word;
    EntSize: Word;
    MaxKeys: Word;
    Unique: Boolean;
    Expr: String[255];
    Height: Word;                   {levels from root to leaf}
    Path: Array[1..MdxMaxLevel] of MdxPathRec;
    Level: Word;                    {level of the leaf we are on}
    Positioned: Boolean;
    Pg: MdxPageType;                {the leaf we are on}
    Tmp: MdxPageType;               {scratch}
    End;

{the key bytes of a '+' (auto increment) value, and of a D or F (double) value}
Function MdxLongKey(V: LongInt): String;
Function MdxNumKey(V: Double): String;

Type
  MdxIdxObj = Object(AbsIdxObj)
    M: ^MdxRecType;
    Constructor Init(Nm: String);
    Destructor Done; Virtual;
    Function  GetFormat: IdxFormatType; Virtual;
    Function  GetFileName: String; Virtual;
    Function  IdxFileExists: Boolean; Virtual;
    Procedure OpenIdxRead; Virtual;          {open read only, read the tag table}
    Procedure OpenIdx; Virtual;              {open for reading and changing, see InsertKey}
    Procedure CloseIdx; Virtual;
    Function  IsOpen: Boolean; Virtual;
    Function  IsReadOnly: Boolean; Virtual;
    Function  GetNumTags: Word; Virtual;
    Function  GetTagName(N: Word): String; Virtual;
    Function  FindTag(Nm: String): Word; Virtual;     {0 if there is no such tag}
    Procedure SelectTag(N: Word); Virtual;
    Function  GetCurrTag: Word; Virtual;
    Function  GetKeyExpr: String; Virtual;
    Function  GetKeyType: Char; Virtual;
    Function  GetKeyLength: Word; Virtual;
    Function  IsUnique: Boolean; Virtual;
    Function  KeyFormat: Byte;               {raw format byte of the tag header}
    Function  GetTreeHeight: Word; Virtual;
    Procedure SeekFirst; Virtual;
    Procedure SeekLast; Virtual;
    Procedure SeekNext; Virtual;             {IdxError 9999 when there is none}
    Procedure SeekPrior; Virtual;
    Procedure FindKey(KeyVal: String; Var RecNum: LongInt; Var ExactMatch: Boolean); Virtual;
    Procedure FindNumKey(V: Double; Var RecNum: LongInt; Var ExactMatch: Boolean); Virtual;
    Function  GetCurrRecord: LongInt; Virtual;
    Function  GetCurrKeyStr: String; Virtual;         {the key bytes as stored}
    Function  CurrKeyLong: LongInt;          {for '+' keys}
    Function  GetCurrKeyNum: Double; Virtual;         {for N, D and F keys}
    Procedure InsertKey(KeyVal: String; RecNum: LongInt); Virtual;   {add one key to the selected tag}
    Procedure DeleteKey(KeyVal: String; RecNum: LongInt); Virtual;   {remove one key}
    Procedure InsertNumKey(V: Double; RecNum: LongInt); Virtual;     {D and F tags; a + tag takes a whole number}
    Procedure DeleteNumKey(V: Double; RecNum: LongInt); Virtual;
    Procedure InsertLongKey(V: LongInt; RecNum: LongInt);   {+ tags}
    Procedure DeleteLongKey(V: LongInt; RecNum: LongInt);
    Procedure ClearTags; Virtual;
    Procedure AddTag(Nm, KeyExpr, ForExpr: String; KeyLen: Word; Unique: Boolean); Virtual;
    Procedure Build(Var DB: DataBase); Virtual;
    Procedure ModifyKey(Ins: Boolean; Var Key; Rec: LongInt);   {internal}
    Procedure ReadPage(Blk: LongInt; Var Buf: MdxPageType);  {internal}
    Function  PageKeys(Var Buf: MdxPageType): Word;          {internal}
    Function  EntPtr(Var Buf: MdxPageType; I: Word): LongInt; {internal}
    Function  RightPtr(Var Buf: MdxPageType; N: Word): LongInt; {internal}
    Function  ValidBlock(B: LongInt): Boolean;               {internal}
    Function  LooksBranch(Var Buf: MdxPageType; N: Word): Boolean; {internal}
    Function  CmpKey(Var Buf: MdxPageType; I: Word; Var SK): Integer; {internal}
    Procedure GoDown(Level: Word; Blk: LongInt; Mode: Byte; Var SK); {internal}
    End;

Type
  MdxIdxPtr = ^MdxIdxObj;

Implementation

Uses MKFile;

Type
  PLong = ^LongInt;
  PWord = ^Word;
  PByteP = ^Byte;
  PDouble = ^Double;
  KeyBuf = Array[0..255] of Byte;

Function U32(Var B; Ofs: Word): LongInt;
  Begin
  U32 := PLong(PtrUInt(@B) + Ofs)^;
  End;

Function U16(Var B; Ofs: Word): Word;
  Begin
  U16 := PWord(PtrUInt(@B) + Ofs)^;
  End;

Function Bt(Var B; Ofs: Word): Byte;
  Begin
  Bt := PByteP(PtrUInt(@B) + Ofs)^;
  End;

Function AsciiZ(Var B; Ofs, Max: Word): String;
  Var
    S: String;
    i: Word;
    C: Byte;

  Begin
  S := '';
  i := 0;
  While i < Max Do
    Begin
    C := Bt(B, Ofs + i);
    If C = 0 Then
      Break;
    If Length(S) < 255 Then
      S := S + Chr(C);
    Inc(i);
    End;
  AsciiZ := S;
  End;

Function MdxFileName(Base: String): String;
  {file names are given without extension; accept either case on disk}
  Begin
  If mfFileExists(Base + '.MDX') Then
    MdxFileName := Base + '.MDX'
  Else
    If mfFileExists(Base + '.mdx') Then
      MdxFileName := Base + '.mdx'
    Else
      MdxFileName := Base + '.MDX';
  End;


Constructor MdxIdxObj.Init(Nm: String);
  Begin
  New(M);
  FillChar(M^, SizeOf(M^), 0);
  M^.MdxName := Nm;
  M^.Opened := False;
  M^.Cur := 0;
  IdxError := 0;
  TableFlagged := False;
  End;


Destructor MdxIdxObj.Done;
  Begin
  IdxError := 0;
  If M^.Opened Then
    Begin
    Close(M^.F);
    IdxError := IoResult;
    End;
  If M^.WInit Then
    M^.Wr.Done;
  Dispose(M);
  M := Nil;
  End;


Procedure MdxIdxObj.OpenIdx;
  Begin
  M^.Writable := True;
  OpenIdxRead;
  If IdxError <> 0 Then
    M^.Writable := False;
  End;


Procedure MdxIdxObj.OpenIdxRead;
  Var
    Hdr: Pointer;
    HdrBytes, Blocks, NumRead: Word;
    i, TagLen, Base, TrailPos, NameLen: Word;
    Ofs: LongInt;

  Begin
  IdxError := 0;
  M^.FName := MdxFileName(M^.MdxName);
  mfAssign(M^.F, M^.FName);
  IdxError := IoResult;
  If IdxError = 0 Then
    Begin
    If M^.Writable Then
      FileMode := fmReadWrite + fmDenyNone
    Else
      FileMode := fmReadOnly + fmDenyNone;
    mfReset(M^.F, 512);
    IdxError := IoResult;
    End;
  If IdxError <> 0 Then
    Exit;
  M^.FileBlocks := FileSize(M^.F);
  Hdr := Nil;
  HdrBytes := 8192;
  GetMem(Hdr, HdrBytes);
  FillChar(Hdr^, HdrBytes, 0);
  Blocks := HdrBytes Div 512;
  If Blocks > M^.FileBlocks Then
    Blocks := M^.FileBlocks;
  BlockRead(M^.F, Hdr^, Blocks, NumRead);
  IdxError := IoResult;
  If ((IdxError = 0) and (NumRead < 2)) Then
    IdxError := 1030;
  If IdxError = 0 Then
    Begin
    M^.Version := Bt(Hdr^, 0);
    M^.PageBlocks := U16(Hdr^, 20);
    TagLen := Bt(Hdr^, 26);
    M^.TagLen := TagLen;
    M^.NumTags := U16(Hdr^, 28);
    If (((M^.Version <> 2) and (M^.Version <> 3)) or (M^.PageBlocks < 1) or
        (M^.PageBlocks * 512 > MdxMaxPage) or (TagLen < 21) or (TagLen > 120) or
        (M^.NumTags > MdxMaxTags)) Then
      IdxError := 1040;
    End;
  If IdxError = 0 Then
    Begin
    M^.PageBytes := M^.PageBlocks * 512;
    {The tag table follows the first 544 bytes.  The 32 byte entries of
     dBase IV start right there; in the longer entries of the files seen
     (43 bytes) the first entry starts that much later, the extra bytes
     sit in front of the tag header page number.}
    Base := 544;
    If TagLen > 32 Then
      Base := 544 + (TagLen - 32);
    If TagLen > 32 Then
      Begin
      NameLen := TagLen - 10;
      TrailPos := TagLen - 6;
      End
    Else
      Begin
      NameLen := 11;
      TrailPos := 15;
      End;
    If NameLen > 39 Then
      NameLen := 39;
    For i := 1 to M^.NumTags Do
      Begin
      Ofs := Base + (i - 1) * TagLen;
      If Ofs + TagLen > HdrBytes Then
        Begin
        IdxError := 1040;
        Break;
        End;
      With M^.Tags[i] Do
        Begin
        HdrPage := U32(Hdr^, Ofs);
        Name := AsciiZ(Hdr^, Ofs + 4, NameLen);
        KeyFmt := Bt(Hdr^, Ofs + TrailPos);
        LeftTag := Bt(Hdr^, Ofs + TrailPos + 1);
        RightTag := Bt(Hdr^, Ofs + TrailPos + 2);
        ParentTag := Bt(Hdr^, Ofs + TrailPos + 3);
        KeyType := Chr(Bt(Hdr^, Ofs + TrailPos + 5));
        End;
      End;
    End;
  FreeMem(Hdr, HdrBytes);
  If IdxError = 0 Then
    M^.Opened := True
  Else
    Begin
    Close(M^.F);
    If IoResult <> 0 Then;
    End;
  End;


Function MdxIdxObj.GetNumTags: Word;
  Begin
  GetNumTags := M^.NumTags;
  End;


Function MdxIdxObj.GetTagName(N: Word): String;
  Begin
  If ((N >= 1) and (N <= M^.NumTags)) Then
    GetTagName := M^.Tags[N].Name
  Else
    GetTagName := '';
  End;


Function MdxIdxObj.FindTag(Nm: String): Word;
  Var
    i: Word;
    A, B: String;
    j: Word;

  Begin
  FindTag := 0;
  A := Nm;
  For j := 1 to Length(A) Do
    A[j] := UpCase(A[j]);
  For i := 1 to M^.NumTags Do
    Begin
    B := M^.Tags[i].Name;
    For j := 1 to Length(B) Do
      B[j] := UpCase(B[j]);
    If B = A Then
      Begin
      FindTag := i;
      Exit;
      End;
    End;
  End;


Procedure MdxIdxObj.ReadPage(Blk: LongInt; Var Buf: MdxPageType);
  Var
    NumRead: Word;

  Begin
  If ((Blk < 1) or (Blk + M^.PageBlocks > M^.FileBlocks)) Then
    IdxError := 1150                      {pointer outside the file}
  Else
    Begin
    Seek(M^.F, Blk);
    IdxError := IoResult;
    If IdxError = 0 Then
      Begin
      BlockRead(M^.F, Buf, M^.PageBlocks, NumRead);
      IdxError := IoResult;
      If ((IdxError = 0) and (NumRead <> M^.PageBlocks)) Then
        IdxError := 1010;
      End;
    End;
  End;


Function MdxIdxObj.PageKeys(Var Buf: MdxPageType): Word;
  Var
    N: LongInt;

  Begin
  N := U32(Buf, 0);
  If ((N < 0) or (N > (M^.PageBytes - 8) Div M^.EntSize)) Then
    Begin
    IdxError := 1150;                     {not a page of this tag}
    PageKeys := 0;
    End
  Else
    PageKeys := N;
  End;


Function MdxIdxObj.EntPtr(Var Buf: MdxPageType; I: Word): LongInt;
  Begin
  EntPtr := U32(Buf, 8 + (I - 1) * M^.EntSize);
  End;


{pointer after the last entry: the child for keys beyond the last key (branch
 pages); zero on a leaf, or when the page has no room for one}
Function MdxIdxObj.RightPtr(Var Buf: MdxPageType; N: Word): LongInt;
  Var
    Ofs: LongInt;

  Begin
  Ofs := 8 + N * M^.EntSize;
  If Ofs + 4 <= M^.PageBytes Then
    RightPtr := U32(Buf, Ofs)
  Else
    RightPtr := 0;
  End;


Function MdxIdxObj.ValidBlock(B: LongInt): Boolean;
  Begin
  ValidBlock := ((B >= 1) and (B + M^.PageBlocks <= M^.FileBlocks));
  End;


{Branch or leaf?  A branch page carries a child pointer after its last entry
 and every pointer on it is a page.  Leaves can have old bytes left behind
 there, so the answer is only used until the height of the tree is known.}
Function MdxIdxObj.LooksBranch(Var Buf: MdxPageType; N: Word): Boolean;
  Var
    i: Word;
    R: LongInt;

  Begin
  R := RightPtr(Buf, N);
  LooksBranch := False;
  If ValidBlock(R) Then
    Begin
    LooksBranch := True;
    For i := 1 to N Do
      If Not ValidBlock(EntPtr(Buf, i)) Then
        LooksBranch := False;
    End;
  End;


{Compare the key of entry I on the page with search key SK: -1, 0, 1}
Function MdxIdxObj.CmpKey(Var Buf: MdxPageType; I: Word; Var SK): Integer;
  Var
    Ofs, j: Word;
    A, B: Double;
    X, Y: Byte;

  Begin
  CmpKey := 0;
  Ofs := 8 + (I - 1) * M^.EntSize + 4;
  If (((M^.KeyType = 'D') or (M^.KeyType = 'F')) and (M^.KeyLen = SizeOf(Double))) Then
    Begin
    A := PDouble(PtrUInt(@Buf) + Ofs)^;
    B := PDouble(@SK)^;
    If A < B Then
      CmpKey := -1
    Else
      If A > B Then
        CmpKey := 1;
    End
  Else
    Begin
    j := 0;
    While j < M^.KeyLen Do
      Begin
      X := Bt(Buf, Ofs + j);
      Y := Bt(SK, j);
      If X <> Y Then
        Begin
        If X < Y Then
          CmpKey := -1
        Else
          CmpKey := 1;
        Break;
        End;
      Inc(j);
      End;
    End;
  End;


{Walk down from the page Blk at the given level to a leaf.
 Mode 0: leftmost, 1: rightmost, 2: the first key not below SK}
Procedure MdxIdxObj.GoDown(Level: Word; Blk: LongInt; Mode: Byte; Var SK);
  Var
    L, c, N: Word;
    Branch, Reached: Boolean;
    Child: LongInt;

  Begin
  L := Level;
  Reached := False;
  While ((IdxError = 0) and Not Reached) Do
    Begin
    If L > MdxMaxLevel Then
      Begin
      IdxError := 1100;
      Break;
      End;
    ReadPage(Blk, M^.Tmp);
    If IdxError <> 0 Then
      Break;
    N := PageKeys(M^.Tmp);
    If IdxError <> 0 Then
      Break;
    If M^.Height > 0 Then
      Branch := (L < M^.Height)
    Else
      Branch := LooksBranch(M^.Tmp, N);
    M^.Path[L].Blk := Blk;
    M^.Path[L].N := N;
    If Branch Then
      Begin
      Case Mode of
        0: c := 1;
        1: c := N + 1;
        Else
          Begin
          c := 1;
          While ((c <= N) and (CmpKey(M^.Tmp, c, SK) < 0)) Do
            Inc(c);
          End;
        End;
      M^.Path[L].Ctr := c;
      If c <= N Then
        Child := EntPtr(M^.Tmp, c)
      Else
        Child := RightPtr(M^.Tmp, N);
      If Not ValidBlock(Child) Then
        Begin
        IdxError := 1150;
        Break;
        End;
      Blk := Child;
      Inc(L);
      End
    Else
      Begin                                {the leaf}
      Case Mode of
        0: c := 1;
        1: c := N;
        Else
          Begin
          c := 1;
          While ((c <= N) and (CmpKey(M^.Tmp, c, SK) < 0)) Do
            Inc(c);
          End;
        End;
      If N = 0 Then
        c := 0;
      M^.Path[L].Ctr := c;
      M^.Pg := M^.Tmp;
      M^.Level := L;
      Reached := True;
      End;
    End;
  End;


Procedure MdxIdxObj.SelectTag(N: Word);
  Var
    NumRead: Word;
    Dummy: KeyBuf;

  Begin
  IdxError := 0;
  M^.Cur := 0;
  M^.Positioned := False;
  M^.Height := 0;
  If Not M^.Opened Then
    IdxError := 1210
  Else
    If ((N < 1) or (N > M^.NumTags)) Then
      IdxError := 1140;
  If IdxError <> 0 Then
    Exit;
  If Not ValidBlock(M^.Tags[N].HdrPage) Then
    Begin
    IdxError := 1150;
    Exit;
    End;
  Seek(M^.F, M^.Tags[N].HdrPage);
  IdxError := IoResult;
  If IdxError = 0 Then
    Begin
    BlockRead(M^.F, M^.Tmp, 1, NumRead);
    IdxError := IoResult;
    If ((IdxError = 0) and (NumRead <> 1)) Then
      IdxError := 1010;
    End;
  If IdxError <> 0 Then
    Exit;
  M^.Root := U32(M^.Tmp, 0);
  M^.KeyFmt := Bt(M^.Tmp, 8);
  M^.KeyType := Chr(Bt(M^.Tmp, 9));
  M^.TagNext := U32(M^.Tmp, 20);
  M^.KeyLen := U16(M^.Tmp, 12);
  M^.MaxKeys := U16(M^.Tmp, 14);
  M^.EntSize := U16(M^.Tmp, 18);
  M^.Unique := (Bt(M^.Tmp, 23) <> 0);
  M^.Expr := AsciiZ(M^.Tmp, 24, 255);
  If ((M^.KeyLen < 1) or (M^.KeyLen > 255) or (M^.EntSize < M^.KeyLen + 4) or
      (M^.EntSize > M^.PageBytes - 12) or Not ValidBlock(M^.Root)) Then
    Begin
    IdxError := 1040;                       {tag header makes no sense}
    Exit;
    End;
  M^.Cur := N;
  {find how deep the tree is: all leaves are on one level, which settles
   branch or leaf for every page without guessing from its trailing bytes}
  FillChar(Dummy, SizeOf(Dummy), 0);
  GoDown(1, M^.Root, 0, Dummy);
  If IdxError = 0 Then
    M^.Height := M^.Level
  Else
    M^.Cur := 0;
  End;


Function MdxIdxObj.GetKeyExpr: String;
  Begin
  GetKeyExpr := M^.Expr;
  End;

Function MdxIdxObj.GetKeyType: Char;
  Begin
  GetKeyType := M^.KeyType;
  End;

Function MdxIdxObj.GetKeyLength: Word;
  Begin
  GetKeyLength := M^.KeyLen;
  End;

Function MdxIdxObj.IsUnique: Boolean;
  Begin
  IsUnique := M^.Unique;
  End;

Function MdxIdxObj.KeyFormat: Byte;
  Begin
  KeyFormat := M^.KeyFmt;
  End;

Function MdxIdxObj.GetTreeHeight: Word;
  Begin
  GetTreeHeight := M^.Height;
  End;


Procedure MdxIdxObj.SeekFirst;
  Var
    Dummy: KeyBuf;

  Begin
  IdxError := 0;
  M^.Positioned := False;
  If M^.Cur = 0 Then
    IdxError := 1140
  Else
    Begin
    FillChar(Dummy, SizeOf(Dummy), 0);
    GoDown(1, M^.Root, 0, Dummy);
    If IdxError = 0 Then
      If M^.Path[M^.Level].N = 0 Then
        IdxError := 9999                      {empty tag}
      Else
        M^.Positioned := True;
    End;
  End;


Procedure MdxIdxObj.SeekLast;
  Var
    Dummy: KeyBuf;

  Begin
  IdxError := 0;
  M^.Positioned := False;
  If M^.Cur = 0 Then
    IdxError := 1140
  Else
    Begin
    FillChar(Dummy, SizeOf(Dummy), 0);
    GoDown(1, M^.Root, 1, Dummy);
    If IdxError = 0 Then
      If M^.Path[M^.Level].N = 0 Then
        IdxError := 9999
      Else
        M^.Positioned := True;
    End;
  End;


Procedure MdxIdxObj.SeekNext;
  Var
    L: Word;
    Dummy: KeyBuf;
    Child: LongInt;

  Begin
  IdxError := 0;
  If Not M^.Positioned Then
    IdxError := 1020
  Else
    If M^.Path[M^.Level].Ctr < M^.Path[M^.Level].N Then
      Inc(M^.Path[M^.Level].Ctr)
    Else
      Begin
      L := M^.Level;
      While ((L > 1) and (M^.Path[L - 1].Ctr > M^.Path[L - 1].N)) Do
        Dec(L);
      If L <= 1 Then
        IdxError := 9999                      {that was the last key}
      Else
        Begin                                 {step to the next branch entry}
        Dec(L);
        Inc(M^.Path[L].Ctr);
        ReadPage(M^.Path[L].Blk, M^.Tmp);
        If IdxError = 0 Then
          Begin
          If M^.Path[L].Ctr <= M^.Path[L].N Then
            Child := EntPtr(M^.Tmp, M^.Path[L].Ctr)
          Else
            Child := RightPtr(M^.Tmp, M^.Path[L].N);
          If Not ValidBlock(Child) Then
            IdxError := 1150
          Else
            Begin
            FillChar(Dummy, SizeOf(Dummy), 0);
            GoDown(L + 1, Child, 0, Dummy);
            End;
          End;
        If IdxError <> 0 Then
          M^.Positioned := False;
        End;
      End;
  End;


Procedure MdxIdxObj.SeekPrior;
  Var
    L: Word;
    Dummy: KeyBuf;
    Child: LongInt;

  Begin
  IdxError := 0;
  If Not M^.Positioned Then
    IdxError := 1020
  Else
    If M^.Path[M^.Level].Ctr > 1 Then
      Dec(M^.Path[M^.Level].Ctr)
    Else
      Begin
      L := M^.Level;
      While ((L > 1) and (M^.Path[L - 1].Ctr <= 1)) Do
        Dec(L);
      If L <= 1 Then
        IdxError := 9999                      {that was the first key}
      Else
        Begin
        Dec(L);
        Dec(M^.Path[L].Ctr);
        ReadPage(M^.Path[L].Blk, M^.Tmp);
        If IdxError = 0 Then
          Begin
          Child := EntPtr(M^.Tmp, M^.Path[L].Ctr);
          If Not ValidBlock(Child) Then
            IdxError := 1150
          Else
            Begin
            FillChar(Dummy, SizeOf(Dummy), 0);
            GoDown(L + 1, Child, 1, Dummy);
            End;
          End;
        If IdxError <> 0 Then
          M^.Positioned := False;
        End;
      End;
  End;


{Position on the first key that is not below KeyVal.  Character keys are
 padded with blanks; for other types KeyVal holds the key bytes as stored.
 RecNum is the record there, -1 when every key is lower.}
Procedure MdxIdxObj.FindKey(KeyVal: String; Var RecNum: LongInt; Var ExactMatch: Boolean);
  Var
    SK: KeyBuf;
    i: Word;
    Atend: Boolean;

  Begin
  IdxError := 0;
  RecNum := 0;
  ExactMatch := False;
  M^.Positioned := False;
  If M^.Cur = 0 Then
    Begin
    IdxError := 1140;
    Exit;
    End;
  If M^.KeyType = 'C' Then
    FillChar(SK, SizeOf(SK), ' ')
  Else
    FillChar(SK, SizeOf(SK), 0);
  For i := 1 to Length(KeyVal) Do
    If i <= M^.KeyLen Then
      SK[i - 1] := Ord(KeyVal[i]);
  GoDown(1, M^.Root, 2, SK);
  If IdxError = 0 Then
    Begin
    Atend := (M^.Path[M^.Level].Ctr > M^.Path[M^.Level].N);
    If Atend Then
      Begin
      If M^.Path[M^.Level].N > 0 Then
        M^.Path[M^.Level].Ctr := M^.Path[M^.Level].N;   {stay on the last key}
      RecNum := 0;
      IdxError := 9999;                       {every key is lower}
      End
    Else
      Begin
      M^.Positioned := True;
      RecNum := EntPtr(M^.Pg, M^.Path[M^.Level].Ctr);
      ExactMatch := (CmpKey(M^.Pg, M^.Path[M^.Level].Ctr, SK) = 0);
      End;
    End;
  End;


Function MdxIdxObj.GetCurrRecord: LongInt;
  Begin
  If Not M^.Positioned Then
    Begin
    IdxError := 1020;
    GetCurrRecord := 0;
    End
  Else
    GetCurrRecord := EntPtr(M^.Pg, M^.Path[M^.Level].Ctr);
  End;


Function MdxIdxObj.GetCurrKeyStr: String;
  Var
    S: String;
    i, Ofs, Cnt: Word;

  Begin
  S := '';
  If Not M^.Positioned Then
    IdxError := 1020
  Else
    Begin
    Ofs := 8 + (M^.Path[M^.Level].Ctr - 1) * M^.EntSize + 4;
    Cnt := M^.KeyLen;
    If Cnt > 255 Then
      Cnt := 255;
    For i := 0 to Cnt - 1 Do
      S := S + Chr(Bt(M^.Pg, Ofs + i));
    End;
  GetCurrKeyStr := S;
  End;


{'+' keys are a 4 byte big endian number with the top bit flipped}
Function MdxIdxObj.CurrKeyLong: LongInt;
  Var
    Ofs: Word;
    V: LongInt;

  Begin
  CurrKeyLong := 0;
  If Not M^.Positioned Then
    IdxError := 1020
  Else
    If M^.KeyLen < 4 Then
      IdxError := 1050
    Else
      Begin
      Ofs := 8 + (M^.Path[M^.Level].Ctr - 1) * M^.EntSize + 4;
      V := (LongInt(Bt(M^.Pg, Ofs)) Shl 24) Or (LongInt(Bt(M^.Pg, Ofs + 1)) Shl 16) Or
           (LongInt(Bt(M^.Pg, Ofs + 2)) Shl 8) Or LongInt(Bt(M^.Pg, Ofs + 3));
      CurrKeyLong := V Xor LongInt($80000000);
      End;
  End;


{'N' keys: 12 bytes, first byte $34 + number of digits before the decimal
 point, second byte not understood, then packed decimal digits.  Only
 positive values were seen; negative ones are not decoded and give error 1060.
 'D' and 'F' keys are taken to be 8 byte doubles (not verified).}
Function MdxIdxObj.GetCurrKeyNum: Double;
  Var
    Ofs, k, nib: Word;
    Code: Byte;
    V, Scale: Double;
    Digit: Byte;
    IntDigits: Integer;

  Begin
  GetCurrKeyNum := 0;
  If Not M^.Positioned Then
    Begin
    IdxError := 1020;
    Exit;
    End;
  Ofs := 8 + (M^.Path[M^.Level].Ctr - 1) * M^.EntSize + 4;
  If (((M^.KeyType = 'D') or (M^.KeyType = 'F')) and (M^.KeyLen = SizeOf(Double))) Then
    GetCurrKeyNum := PDouble(PtrUInt(@M^.Pg) + Ofs)^
  Else
    If ((M^.KeyType = 'N') and (M^.KeyLen >= 3)) Then
      Begin
      Code := Bt(M^.Pg, Ofs);
      If Code = 0 Then
        Exit;                                 {zero}
      If ((Code < $20) or (Code > $60)) Then
        Begin
        IdxError := 1060;                     {sign / range not understood}
        Exit;
        End;
      IntDigits := Integer(Code) - $34;
      V := 0;
      Scale := 1;
      For k := 1 to IntDigits - 1 Do
        Scale := Scale * 10;
      If IntDigits < 1 Then
        For k := 1 to 1 - IntDigits Do
          Scale := Scale / 10;
      For nib := 0 to (M^.KeyLen - 2) * 2 - 1 Do
        Begin
        Digit := Bt(M^.Pg, Ofs + 2 + nib Div 2);
        If Not Odd(nib) Then
          Digit := Digit Shr 4
        Else
          Digit := Digit And $0F;
        If Digit > 9 Then
          Begin
          IdxError := 1060;
          Exit;
          End;
        V := V + Digit * Scale;
        Scale := Scale / 10;
        End;
      GetCurrKeyNum := V;
      End
    Else
      IdxError := 1050;
  End;



{ ---- changing an index ---------------------------------------------------- }

Procedure PutL(Var B; Ofs: Word; V: LongInt);
  Begin
  PLong(PtrUInt(@B) + Ofs)^ := V;
  End;

Function MdxLongKey(V: LongInt): String;
  Var
    U: LongInt;

  Begin
  U := V Xor LongInt($80000000);
  MdxLongKey := Chr((U Shr 24) And $FF) + Chr((U Shr 16) And $FF) + Chr((U Shr 8) And $FF) + Chr(U And $FF);
  End;

Function MdxNumKey(V: Double): String;
  Var
    S: String;
    i: Word;

  Begin
  S := '';
  For i := 0 to 7 Do
    S := S + Chr(PByteP(PtrUInt(@V) + i)^);
  MdxNumKey := S;
  End;


Procedure MdxIdxObj.InsertKey(KeyVal: String; RecNum: LongInt);
  Var
    K: KeyBuf;
    i: Word;

  Begin
  IdxError := 0;
  If Not M^.Opened Then
    Begin
    IdxError := 1210;
    Exit;
    End;
  If M^.Cur = 0 Then
    Begin
    IdxError := 1140;
    Exit;
    End;
  If M^.KeyType = 'C' Then
    FillChar(K, SizeOf(K), 32)
  Else
    FillChar(K, SizeOf(K), 0);
  For i := 1 to Length(KeyVal) Do
    If i <= M^.KeyLen Then
      K[i - 1] := Ord(KeyVal[i]);
  ModifyKey(True, K, RecNum);
  End;

Procedure MdxIdxObj.DeleteKey(KeyVal: String; RecNum: LongInt);
  Var
    K: KeyBuf;
    i: Word;

  Begin
  IdxError := 0;
  If Not M^.Opened Then
    Begin
    IdxError := 1210;
    Exit;
    End;
  If M^.Cur = 0 Then
    Begin
    IdxError := 1140;
    Exit;
    End;
  If M^.KeyType = 'C' Then
    FillChar(K, SizeOf(K), 32)
  Else
    FillChar(K, SizeOf(K), 0);
  For i := 1 to Length(KeyVal) Do
    If i <= M^.KeyLen Then
      K[i - 1] := Ord(KeyVal[i]);
  ModifyKey(False, K, RecNum);
  End;

Procedure MdxIdxObj.InsertNumKey(V: Double; RecNum: LongInt);
  Begin
  IdxError := 0;
  If M^.Opened and (M^.Cur <> 0) and (M^.KeyType = '+') and (M^.KeyLen = 4) Then
    InsertLongKey(Round(V), RecNum)
  Else
    If M^.Opened and (M^.Cur <> 0) and Not (((M^.KeyType = 'D') or (M^.KeyType = 'F')) and (M^.KeyLen = 8)) Then
      IdxError := 1050
    Else
      InsertKey(MdxNumKey(V), RecNum);
  End;

Procedure MdxIdxObj.DeleteNumKey(V: Double; RecNum: LongInt);
  Begin
  IdxError := 0;
  If M^.Opened and (M^.Cur <> 0) and (M^.KeyType = '+') and (M^.KeyLen = 4) Then
    DeleteLongKey(Round(V), RecNum)
  Else
    If M^.Opened and (M^.Cur <> 0) and Not (((M^.KeyType = 'D') or (M^.KeyType = 'F')) and (M^.KeyLen = 8)) Then
      IdxError := 1050
    Else
      DeleteKey(MdxNumKey(V), RecNum);
  End;

Procedure MdxIdxObj.InsertLongKey(V: LongInt; RecNum: LongInt);
  Begin
  IdxError := 0;
  If M^.Opened and (M^.Cur <> 0) and Not ((M^.KeyType = '+') and (M^.KeyLen = 4)) Then
    IdxError := 1050
  Else
    InsertKey(MdxLongKey(V), RecNum);
  End;

Procedure MdxIdxObj.DeleteLongKey(V: LongInt; RecNum: LongInt);
  Begin
  IdxError := 0;
  If M^.Opened and (M^.Cur <> 0) and Not ((M^.KeyType = '+') and (M^.KeyLen = 4)) Then
    IdxError := 1050
  Else
    DeleteKey(MdxLongKey(V), RecNum);
  End;


{Add (Ins) or remove one entry of the selected tag.  Key holds KeyLen bytes.}
Procedure MdxIdxObj.ModifyKey(Ins: Boolean; Var Key; Rec: LongInt);
  Type
    PathRec = Record
      Blk: LongInt;
      N: Word;                                  {keys on the page}
      Ctr: Word;                                {child taken (1 .. N + 1)}
      End;
    PathArr = Array[1..MdxMaxLevel] of PathRec;
    BigBuf = Array[0..5199] of Byte;

  Var
    KL, ES, MaxK, PgBytes, Height: Word;
    Path, SavePath: PathArr;
    L: Word;
    Lf, SaveLf: MdxPageType;                    {the leaf, and a copy while looking at the next}
    Pb: MdxPageType;
    Tb: BigBuf;
    N, p, i: Word;
    Blk: LongInt;
    Found: Boolean;

  Function KeyPtr(Var Buf; I: Word): PByteP;
    Begin
    KeyPtr := PByteP(PtrUInt(@Buf) + 8 + (I - 1) * ES + 4);
    End;

  Function RecAt(Var Buf; I: Word): LongInt;
    Begin
    RecAt := PLong(PtrUInt(@Buf) + 8 + (I - 1) * ES)^;
    End;

  Function CmpK(A, B: PByteP): Integer;
    Var
      j: Word;
      X, Y: Double;

    Begin
    CmpK := 0;
    If ((M^.KeyType = 'D') or (M^.KeyType = 'F')) and (KL = 8) Then
      Begin
      X := PDouble(A)^;
      Y := PDouble(B)^;
      If X < Y Then
        CmpK := -1
      Else
        If X > Y Then
          CmpK := 1;
      Exit;
      End;
    For j := 0 to KL - 1 Do
      If PByteP(PtrUInt(A) + j)^ <> PByteP(PtrUInt(B) + j)^ Then
        Begin
        If PByteP(PtrUInt(A) + j)^ < PByteP(PtrUInt(B) + j)^ Then
          CmpK := -1
        Else
          CmpK := 1;
        Exit;
        End;
    End;

  Function CmpKR(A: PByteP; RA: LongInt; B: PByteP; RB: LongInt): Integer;
    Var
      c: Integer;

    Begin
    c := CmpK(A, B);
    If c = 0 Then
      If RA < RB Then
        c := -1
      Else
        If RA > RB Then
          c := 1;
    CmpKR := c;
    End;

  Procedure PutPage(B: LongInt; Var Buf: MdxPageType);
    Begin
    If IdxError <> 0 Then
      Exit;
    Seek(M^.F, B);
    IdxError := IoResult;
    If IdxError = 0 Then
      Begin
      BlockWrite(M^.F, Buf, M^.PageBlocks);
      IdxError := IoResult;
      End;
    End;

  {a new page at the end of the file; the file header's block count follows}
  Function AppendPage(Var Buf: MdxPageType): LongInt;
    Var
      H: Array[0..511] of Byte;
      NumRead: Word;

    Begin
    AppendPage := M^.FileBlocks;
    PutPage(M^.FileBlocks, Buf);
    If IdxError <> 0 Then
      Exit;
    Inc(M^.FileBlocks, M^.PageBlocks);
    Seek(M^.F, 0);
    BlockRead(M^.F, H, 1, NumRead);
    IdxError := IoResult;
    If IdxError = 0 Then
      Begin
      PutL(H, 32, M^.FileBlocks);
      Seek(M^.F, 0);
      BlockWrite(M^.F, H, 1);
      IdxError := IoResult;
      End;
    End;

  {the root changed, and/or the record counter in the tag header needs a new value}
  Procedure UpdateTagHeader(NewRoot: LongInt; HaveRoot: Boolean; NewNext: LongInt);
    Var
      H: Array[0..1023] of Byte;
      NumRead: Word;
      OldRoot: LongInt;

    Begin
    If IdxError <> 0 Then
      Exit;
    Seek(M^.F, M^.Tags[M^.Cur].HdrPage);
    BlockRead(M^.F, H, 2, NumRead);
    IdxError := IoResult;
    If IdxError <> 0 Then
      Exit;
    If HaveRoot Then
      Begin
      OldRoot := U32(H, 0);
      PutL(H, 0, NewRoot);
      If U32(H, 248) = OldRoot Then
        PutL(H, 248, NewRoot);
      If U32(H, 252) = OldRoot Then
        PutL(H, 252, NewRoot);
      M^.Root := NewRoot;
      End;
    If NewNext > 0 Then
      Begin
      PutL(H, 20, NewNext);
      M^.TagNext := NewNext;
      End;
    Seek(M^.F, M^.Tags[M^.Cur].HdrPage);
    BlockWrite(M^.F, H, 2);
    IdxError := IoResult;
    End;

  {the highest key below level Lq changed to K: show it in the nearest branch entry that
   holds a copy of it}
  Procedure PropagateHigh(Lq: Word; K: PByteP);
    Var
      Q: MdxPageType;
      c, nn: Word;
      Done2: Boolean;

    Begin
    Done2 := False;
    While (Lq >= 1) and Not Done2 and (IdxError = 0) Do
      Begin
      c := Path[Lq].Ctr;
      nn := Path[Lq].N;
      If c <= nn Then
        Begin
        ReadPage(Path[Lq].Blk, Q);
        If IdxError <> 0 Then
          Exit;
        If CmpK(KeyPtr(Q, c), K) <> 0 Then
          Begin
          Move(K^, KeyPtr(Q, c)^, KL);
          PutPage(Path[Lq].Blk, Q);
          End;
        Done2 := True;
        End
      Else
        Dec(Lq);
      End;
    End;

  {the child at Path[Lp] was split: it keeps the lower keys and ends with LeftHigh; NewBlk
   holds the rest, and RightHigh is the highest key below it.  Lp = 0: the root was split.}
  Procedure AddSplit(Lp: Word; LeftBlk: LongInt; LeftHigh: PByteP; NewBlk: LongInt; RightHigh: PByteP);
    Var
      Q, Nw: MdxPageType;
      nn, c, T, Mid, j: Word;
      R, Tmp: LongInt;
      LH: KeyBuf;

    Begin
    If IdxError <> 0 Then
      Exit;
    If Lp = 0 Then
      Begin
      FillChar(Nw, SizeOf(Nw), 0);
      PutL(Nw, 0, 1);
      PutL(Nw, 8, LeftBlk);
      Move(LeftHigh^, Nw[8 + 4], KL);
      PutL(Nw, 8 + ES, NewBlk);
      Tmp := AppendPage(Nw);
      Inc(Height);
      M^.Height := Height;
      UpdateTagHeader(Tmp, True, 0);
      Exit;
      End;
    ReadPage(Path[Lp].Blk, Q);
    If IdxError <> 0 Then
      Exit;
    nn := PageKeys(Q);
    If IdxError <> 0 Then
      Exit;
    c := Path[Lp].Ctr;
    R := RightPtr(Q, nn);
    {the entries with the new one, in Tb: entry j at (j - 1) * ES}
    If c <= nn Then
      Begin
      If c > 1 Then
        Move(Q[8], Tb[0], (c - 1) * ES);
      PutL(Tb, (c - 1) * ES, LeftBlk);
      Move(LeftHigh^, Tb[(c - 1) * ES + 4], KL);
      PutL(Tb, c * ES, NewBlk);
      Move(Q[8 + (c - 1) * ES + 4], Tb[c * ES + 4], KL);
      If nn > c Then
        Move(Q[8 + c * ES], Tb[(c + 1) * ES], (nn - c) * ES);
      End
    Else
      Begin
      If nn > 0 Then
        Move(Q[8], Tb[0], nn * ES);
      PutL(Tb, nn * ES, LeftBlk);
      Move(LeftHigh^, Tb[nn * ES + 4], KL);
      R := NewBlk;
      End;
    T := nn + 1;
    If T <= MaxK Then
      Begin
      Move(Tb[0], Q[8], T * ES);
      PutL(Q, 0, T);
      PutL(Q, 8 + T * ES, R);
      PutPage(Path[Lp].Blk, Q);
      If c > nn Then
        PropagateHigh(Lp - 1, RightHigh);
      Exit;
      End;
    {this branch page is full too: split it; the highest key of the lower half goes up}
    Mid := (T + 1) Div 2;
    Move(Tb[(Mid - 1) * ES + 4], LH, KL);
    FillChar(Nw, SizeOf(Nw), 0);
    PutL(Nw, 0, T - Mid);
    Move(Tb[Mid * ES], Nw[8], (T - Mid) * ES);
    PutL(Nw, 8 + (T - Mid) * ES, R);
    j := Mid - 1;
    FillChar(Q[8], PgBytes - 8, 0);
    PutL(Q, 0, j);
    If j > 0 Then
      Move(Tb[0], Q[8], j * ES);
    PutL(Q, 8 + j * ES, PLong(@Tb[(Mid - 1) * ES])^);   {the child of the entry that went up}
    PutPage(Path[Lp].Blk, Q);
    Tmp := AppendPage(Nw);
    AddSplit(Lp - 1, Path[Lp].Blk, @LH, Tmp, RightHigh);
    End;

  {next leaf in index order: Path and Lf follow; False at the end}
  Function NextLeaf: Boolean;
    Var
      lv: Word;
      Q: MdxPageType;
      nn: Word;
      Ch: LongInt;

    Begin
    NextLeaf := False;
    lv := Height - 1;
    While (lv >= 1) and (Path[lv].Ctr > Path[lv].N) Do
      Dec(lv);
    If lv < 1 Then
      Exit;
    Inc(Path[lv].Ctr);
    While (lv < Height) and (IdxError = 0) Do
      Begin
      ReadPage(Path[lv].Blk, Q);
      If IdxError <> 0 Then
        Exit;
      nn := PageKeys(Q);
      If Path[lv].Ctr <= nn Then
        Ch := PLong(@Q[8 + (Path[lv].Ctr - 1) * ES])^
      Else
        Ch := RightPtr(Q, nn);
      Inc(lv);
      Path[lv].Blk := Ch;
      If lv < Height Then
        Begin
        ReadPage(Ch, Q);
        Path[lv].N := PageKeys(Q);
        Path[lv].Ctr := 1;
        End;
      End;
    If IdxError <> 0 Then
      Exit;
    ReadPage(Path[Height].Blk, Lf);
    Path[Height].N := PageKeys(Lf);
    Path[Height].Ctr := 1;
    NextLeaf := (IdxError = 0);
    End;

  {the page Path[Lp + 1] has no entries left: take it out of Path[Lp]}
  Procedure RemoveEmptyChild(Lp: Word);
    Var
      Q: MdxPageType;
      nn, c: Word;
      R: LongInt;
      HK: KeyBuf;

    Begin
    If IdxError <> 0 Then
      Exit;
    If Lp = 0 Then
      Begin
      {the whole tree is empty: the root page becomes an empty leaf}
      FillChar(Lf, SizeOf(Lf), 0);
      PutPage(M^.Root, Lf);
      Height := 1;
      M^.Height := 1;
      Exit;
      End;
    ReadPage(Path[Lp].Blk, Q);
    If IdxError <> 0 Then
      Exit;
    nn := PageKeys(Q);
    c := Path[Lp].Ctr;
    If nn = 0 Then
      Begin
      {that child was all this branch page had: it goes too}
      RemoveEmptyChild(Lp - 1);
      Exit;
      End;
    R := RightPtr(Q, nn);
    If c <= nn Then
      Begin
      {entry c (child and key) goes}
      If c < nn Then
        Move(Q[8 + c * ES], Q[8 + (c - 1) * ES], (nn - c) * ES);
      FillChar(Q[8 + (nn - 1) * ES + 4], ES, 0);
      PutL(Q, 0, nn - 1);
      PutL(Q, 8 + (nn - 1) * ES, R);
      PutPage(Path[Lp].Blk, Q);
      End
    Else
      Begin
      {the right child goes: the child of the last entry becomes the right one, and the key of
       that entry the highest key of this page}
      R := PLong(@Q[8 + (nn - 1) * ES])^;
      Move(Q[8 + (nn - 1) * ES + 4], HK, KL);
      FillChar(Q[8 + (nn - 1) * ES], ES + 4, 0);
      PutL(Q, 0, nn - 1);
      PutL(Q, 8 + (nn - 1) * ES, R);
      PutPage(Path[Lp].Blk, Q);
      PropagateHigh(Lp - 1, @HK);
      End;
    {a root left with one child hands over to it}
    If (Lp = 1) and (nn = 1) and (IdxError = 0) Then
      Begin
      Dec(Height);
      M^.Height := Height;
      UpdateTagHeader(R, True, 0);
      End;
    End;

  Procedure PlaceInLeaf;
    Var
      Nw: MdxPageType;
      T, Keep, j: Word;
      NewBlk: LongInt;
      LH, RH: KeyBuf;
      Cnt: Word;

    Begin
    N := Path[Height].N;
    If N < MaxK Then
      Begin
      If p <= N Then
        Move(Lf[8 + (p - 1) * ES], Lf[8 + p * ES], (N - p + 1) * ES);
      FillChar(Lf[8 + (p - 1) * ES], ES, 0);
      PutL(Lf, 8 + (p - 1) * ES, Rec);
      Move(Key, Lf[8 + (p - 1) * ES + 4], KL);
      PutL(Lf, 0, N + 1);
      PutPage(Path[Height].Blk, Lf);
      If p = N + 1 Then
        PropagateHigh(Height - 1, KeyPtr(Lf, p));
      Exit;
      End;
    {the leaf is full: all N + 1 entries into Tb, then half to a new page}
    If p > 1 Then
      Move(Lf[8], Tb[0], (p - 1) * ES);
    FillChar(Tb[(p - 1) * ES], ES, 0);
    PutL(Tb, (p - 1) * ES, Rec);
    Move(Key, Tb[(p - 1) * ES + 4], KL);
    If p <= N Then
      Move(Lf[8 + (p - 1) * ES], Tb[p * ES], (N - p + 1) * ES);
    T := N + 1;
    Keep := (T + 1) Div 2;
    Move(Tb[(Keep - 1) * ES + 4], LH, KL);
    Move(Tb[(T - 1) * ES + 4], RH, KL);
    FillChar(Nw, SizeOf(Nw), 0);
    PutL(Nw, 0, T - Keep);
    Move(Tb[Keep * ES], Nw[8], (T - Keep) * ES);
    FillChar(Lf[8], PgBytes - 8, 0);
    PutL(Lf, 0, Keep);
    Move(Tb[0], Lf[8], Keep * ES);
    PutPage(Path[Height].Blk, Lf);
    NewBlk := AppendPage(Nw);
    AddSplit(Height - 1, Path[Height].Blk, @LH, NewBlk, @RH);
    End;

  Procedure TakeFromLeaf;
    Begin
    N := Path[Height].N;
    If p < N Then
      Move(Lf[8 + p * ES], Lf[8 + (p - 1) * ES], (N - p) * ES);
    FillChar(Lf[8 + (N - 1) * ES], ES, 0);
    PutL(Lf, 0, N - 1);
    If N > 1 Then
      Begin
      PutPage(Path[Height].Blk, Lf);
      If p = N Then
        PropagateHigh(Height - 1, KeyPtr(Lf, N - 1));
      End
    Else
      Begin
      If Height = 1 Then
        PutPage(Path[Height].Blk, Lf)         {an empty root leaf}
      Else
        RemoveEmptyChild(Height - 1);
      End;
    End;

  Begin
  If Not M^.Writable Then
    Begin
    IdxError := 1090;
    Exit;
    End;
  If M^.Unique Then
    Begin
    IdxError := 1050;
    Exit;
    End;
  M^.Positioned := False;
  KL := M^.KeyLen;
  ES := M^.EntSize;
  MaxK := M^.MaxKeys;
  PgBytes := M^.PageBytes;
  Height := M^.Height;
  If (Height < 1) or (Height > MdxMaxLevel) or (ES < KL + 4) or (MaxK < 3) or
     ((MaxK + 1) * ES + 8 > SizeOf(BigBuf)) Then
    Begin
    IdxError := 1040;
    Exit;
    End;
  {walk down to the leaf where the entry belongs}
  Blk := M^.Root;
  For L := 1 to Height Do
    Begin
    Path[L].Blk := Blk;
    If (L < Height) and (IdxError = 0) Then
      Begin
      ReadPage(Blk, Pb);
      If IdxError <> 0 Then
        Exit;
      N := PageKeys(Pb);
      If IdxError <> 0 Then
        Exit;
      Path[L].N := N;
      i := 1;
      While (i <= N) and (CmpK(KeyPtr(Pb, i), @Key) < 0) Do
        Inc(i);
      Path[L].Ctr := i;
      If i <= N Then
        Blk := PLong(@Pb[8 + (i - 1) * ES])^
      Else
        Blk := RightPtr(Pb, N);
      If Not ValidBlock(Blk) Then
        Begin
        IdxError := 1150;
        Exit;
        End;
      End;
    End;
  ReadPage(Blk, Lf);
  If IdxError <> 0 Then
    Exit;
  Path[Height].N := PageKeys(Lf);
  If IdxError <> 0 Then
    Exit;
  Path[Height].Ctr := 1;
  {the place in the leaf; when it is after the end and the keys go on equal into the next leaf,
   look there first}
  Found := False;
  While IdxError = 0 Do
    Begin
    N := Path[Height].N;
    p := 1;
    While (p <= N) and (CmpKR(KeyPtr(Lf, p), RecAt(Lf, p), @Key, Rec) < 0) Do
      Inc(p);
    If (p <= N) and (CmpKR(KeyPtr(Lf, p), RecAt(Lf, p), @Key, Rec) = 0) Then
      Begin
      Found := True;
      Break;
      End;
    If (p > N) and (N > 0) and (CmpK(KeyPtr(Lf, N), @Key) = 0) Then
      Begin
      SavePath := Path;
      SaveLf := Lf;
      If NextLeaf and (Path[Height].N > 0) and (CmpKR(KeyPtr(Lf, 1), RecAt(Lf, 1), @Key, Rec) <= 0) Then
        Continue;                                  {the entry is there or after it}
      If IdxError <> 0 Then
        Exit;
      Path := SavePath;
      Lf := SaveLf;
      End;
    Break;
    End;
  If IdxError <> 0 Then
    Exit;
  If Ins Then
    Begin
    If Found Then
      IdxError := 1112
    Else
      Begin
      PlaceInLeaf;
      If (IdxError = 0) and (Rec + 1 > M^.TagNext) Then
        UpdateTagHeader(0, False, Rec + 1);
      End;
    End
  Else
    If Not Found Then
      IdxError := 1110
    Else
      TakeFromLeaf;
  End;


{ ---- the calls every index object has ---- }

Function MdxIdxObj.GetFormat: IdxFormatType;
  Begin
  GetFormat := ifMdx;
  End;


Function MdxIdxObj.GetFileName: String;
  Begin
  If M^.FName = '' Then
    GetFileName := MdxFileName(M^.MdxName)
  Else
    GetFileName := M^.FName;
  End;


Function MdxIdxObj.IdxFileExists: Boolean;
  Begin
  IdxFileExists := mfFileExists(MdxFileName(M^.MdxName));
  End;


Procedure MdxIdxObj.CloseIdx;
  Begin
  IdxError := 0;
  If M^.Opened Then
    Begin
    Close(M^.F);
    IdxError := IoResult;
    M^.Opened := False;
    M^.Cur := 0;
    M^.Positioned := False;
    M^.Height := 0;
    M^.Writable := False;
    End;
  End;


Function MdxIdxObj.IsOpen: Boolean;
  Begin
  IsOpen := M^.Opened;
  End;


Function MdxIdxObj.IsReadOnly: Boolean;
  Begin
  IsReadOnly := Not M^.Writable;
  End;


Function MdxIdxObj.GetCurrTag: Word;
  Begin
  GetCurrTag := M^.Cur;
  End;


{ ---- numbers as keys ---- }

Procedure MdxIdxObj.FindNumKey(V: Double; Var RecNum: LongInt; Var ExactMatch: Boolean);
  Begin
  If M^.Opened and (M^.Cur <> 0) Then
    Begin
    If ((M^.KeyType = 'D') or (M^.KeyType = 'F')) and (M^.KeyLen = 8) Then
      FindKey(MdxNumKey(V), RecNum, ExactMatch)
    Else
      If (M^.KeyType = '+') and (M^.KeyLen = 4) Then
        FindKey(MdxLongKey(Round(V)), RecNum, ExactMatch)
      Else
        Begin
        RecNum := 0;
        ExactMatch := False;
        IdxError := 1050;                     {N keys: the coding is not known well enough}
        End;
    End
  Else
    Begin
    RecNum := 0;
    ExactMatch := False;
    If M^.Opened Then
      IdxError := 1140
    Else
      IdxError := 1210;
    End;
  End;


{ ---- making an index ---- }

Procedure MdxIdxObj.ClearTags;
  Begin
  If M^.WInit Then
    Begin
    M^.Wr.Done;
    M^.WInit := False;
    End;
  End;


Procedure MdxIdxObj.AddTag(Nm, KeyExpr, ForExpr: String; KeyLen: Word; Unique: Boolean);
  Begin
  IdxError := 0;
  If (ForExpr <> '') or Unique Then
    Begin
    IdxError := 1190;                         {not written: FOR conditions, unique tags}
    Exit;
    End;
  If Not M^.WInit Then
    Begin
    M^.Wr.Init(M^.MdxName);
    M^.WInit := True;
    End;
  M^.Wr.WError := 0;
  M^.Wr.AddTag(Nm, KeyExpr, KeyLen);
  IdxError := M^.Wr.WError;
  End;


{Write the whole file from the table.  The index is closed afterwards: open it again to use it.}
Procedure MdxIdxObj.Build(Var DB: DataBase);
  Begin
  IdxError := 0;
  TableFlagged := False;
  If Not M^.WInit Then
    Begin
    IdxError := 1173;
    Exit;
    End;
  CloseIdx;
  M^.Wr.Build(DB);
  IdxError := M^.Wr.WError;
  TableFlagged := M^.Wr.TableFlagged;
  End;


End.
