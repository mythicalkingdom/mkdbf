{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit MKIdxCdx;
{$I MKB.Def}

{
     MKIdxCdx - FoxPro / Visual FoxPro CDX (compound index) files, a descendant of AbsIdxObj
     (MKIdxAbs): reading, adding and removing single keys, and writing a whole file

     A CDX file holds many indexes ("tags").  The first part of the file is a
     directory of tag names; each tag is a B+ tree of 512 byte pages whose
     leaf pages store their keys compressed.  Select a tag, then walk it in key
     order or look a key up.

       Cdx.Init('ROOMS');  Cdx.OpenIdxRead;        (file ROOMS.CDX)
       Cdx.SelectTag(Cdx.FindTag('ROOMNAME'));
       Cdx.SeekFirst;
       While Cdx.IdxError = 0 Do
         Begin
         WriteLn(Cdx.GetCurrRecord);               (record number in the DBF)
         Cdx.SeekNext;                             (IdxError = 9999 at the end)
         End;

     What is verified and what is not:
       Verified against real files (rooms.cdx from the DBD::XBase tests, the
       Visual FoxPro files from infused/dbf and StonefieldDatabaseToolkit, and
       prrolls.cdx with 311,314 keys in a 4 level tree): the compound header,
       the tag directory, tag headers with key and FOR expressions, compressed
       leaf pages, branch pages, and character, integer (4 byte) and logical
       keys.  Every key and record number of every tag was compared with the
       value of the key expression computed from the DBF (tests/testcdx.pas),
       and lookups through branch pages were checked.
       8 byte numeric and date keys (dates are Julian day numbers as doubles;
       CurrKeyNum, SetKeyKind('N')) were checked on a file made by Harbour
       3.0.0 (num_cdx.cdx).  NOT verified against a real file: descending
       tags (the flag is exposed, the order is not changed).

     Changing an index: open it with OpenIdx, select the tag, then

       Cdx.InsertKey('SMITH', 17);   Cdx.DeleteKey('SMITH', 17);
       Cdx.InsertNumKey(12.5, 17);   Cdx.DeleteNumKey(12.5, 17);

     The key and the record number name one entry (equal keys are in record
     order).  Keys are padded to the key length; for a numeric or date tag call
     SetKeyKind('N') first, as for reading, because it decides which byte
     fills the dropped end of a key.  A leaf page is decoded, changed and
     packed again; a full leaf splits in two (and a full branch page likewise,
     up to a new root); an emptied leaf is unlinked and removed from its
     branch, and a root with one entry left is dropped.  Pages that go out of use
     stay in the file unreferenced (the free list is not kept: write the index
     again with MKIdxCdxW to reclaim them).  Tags that are unique or descending
     are refused (1050).  The FOR condition is the caller's: call InsertKey only
     for records that satisfy it.  Errors: 1090 not opened for update, 1112 the
     key and record are already there, 1110 not there.  The files written this
     way are checked with tests/cdxcheck.py and read back with this unit;
     NOT checked: that FoxPro opens them.
}

Interface

Uses MKDBF, MKIdxAbs, MKIdxCdxW;

Const
  CdxMaxTags = 64;
  CdxMaxKey = 240;
  CdxMaxLeaf = 512;               {most entries a 512 byte leaf could hold}

Type
  CdxTagRec = Record
    Name: String[10];
    HdrOfs: LongInt;              {byte offset of the tag header}
    End;

Type
  CdxRecType = Record
    CdxName: String[128];
    FName: String[255];
    F: File;
    Opened: Boolean;
    WInit: Boolean;               {Wr is set up (AddTag was called)}
    Wr: Cdxw;                     {the writer, for AddTag and Build}
    Writable: Boolean;            {opened with OpenUpdate}
    FileBlocks: LongInt;          {512 byte blocks in the file}
    NumTags: Word;
    Tags: Array[1..CdxMaxTags] of CdxTagRec;
    Cur: Word;                    {selected tag, 0 = none}
    Root: LongInt;                {byte offset of the root page}
    KeyLen: Word;
    Options: Byte;                {1 unique, 8 FOR, 32 compact, 64 compound, 128 structural}
    Descending: Boolean;
    Expr: String[255];
    ForX: String[255];
    KeyKind: Char;                {C = character (pad with blanks), anything else pad with zeros}
    Positioned: Boolean;
    InDir: Boolean;               {reading the tag directory}
    Height: Word;                 {levels from the root to a leaf, as last seen}
    LeafOfs: LongInt;
    LeafN: Word;
    LeafLeft, LeafRight: LongInt; {-1 = none}
    Ctr: Word;
    LeafRecs: Array[1..CdxMaxLeaf] of LongInt;
    LeafKeys: Array[0..CdxMaxLeaf * CdxMaxKey - 1] of Byte;
    Pg: Array[0..511] of Byte;
    End;

Type
  CdxIdxObj = Object(AbsIdxObj)
    M: ^CdxRecType;
    Constructor Init(Nm: String);
    Destructor Done; Virtual;
    Function  GetFormat: IdxFormatType; Virtual;
    Function  GetFileName: String; Virtual;
    Function  IdxFileExists: Boolean; Virtual;
    Procedure OpenIdxRead; Virtual;          {open read only, read the tag directory}
    Procedure OpenIdx; Virtual;              {open for reading and changing, see InsertKey}
    Procedure CloseIdx; Virtual;
    Function  IsOpen: Boolean; Virtual;
    Function  IsReadOnly: Boolean; Virtual;
    Function  GetNumTags: Word; Virtual;
    Function  GetTagName(N: Word): String; Virtual;
    Function  FindTag(Nm: String): Word; Virtual;     {0 if there is no such tag}
    Procedure SelectTag(N: Word); Virtual;
    Function  GetCurrTag: Word; Virtual;
    Procedure SetKeyKind(Kind: Char); Virtual;        {C for character keys (default), N or D for numbers}
    Function  GetKeyExpr: String; Virtual;
    Function  GetForExpr: String; Virtual;
    Function  GetKeyType: Char; Virtual;              {C unless SetKeyKind said N or D: the file does not say}
    Function  GetKeyLength: Word; Virtual;
    Function  IsUnique: Boolean; Virtual;
    Function  HasFor: Boolean; Virtual;
    Function  IsDescending: Boolean; Virtual;
    Function  TagOptions: Byte;
    Function  GetTreeHeight: Word; Virtual;           {levels walked down on the last SeekFirst/SeekLast/FindKey}
    Procedure SeekFirst; Virtual;
    Procedure SeekLast; Virtual;
    Procedure SeekNext; Virtual;                      {IdxError 9999 when there is none}
    Procedure SeekPrior; Virtual;
    Procedure FindKey(KeyVal: String; Var RecNum: LongInt; Var ExactMatch: Boolean); Virtual;
    Procedure FindNumKey(V: Double; Var RecNum: LongInt; Var ExactMatch: Boolean); Virtual;
    Function  GetCurrRecord: LongInt; Virtual;
    Function  GetCurrKeyStr: String; Virtual;         {the key, blank (or zero) padded to its full length}
    Function  GetCurrKeyNum: Double; Virtual;         {numeric / date keys}
    Procedure InsertKey(KeyVal: String; RecNum: LongInt); Virtual;     {add one key to the selected tag}
    Procedure InsertNumKey(V: Double; RecNum: LongInt); Virtual;       {numeric and date keys (8 byte tags)}
    Procedure DeleteKey(KeyVal: String; RecNum: LongInt); Virtual;     {remove one key of the selected tag}
    Procedure DeleteNumKey(V: Double; RecNum: LongInt); Virtual;
    Procedure ClearTags; Virtual;
    Procedure AddTag(Nm, KeyExpr, ForExpr: String; KeyLen: Word; Unique: Boolean); Virtual;
    Procedure Build(Var DB: DataBase); Virtual;
    Procedure ReadPage(Ofs: LongInt);                          {internal: into M^.Pg}
    Procedure LoadTagDef(Ofs: LongInt);                        {internal}
    Procedure DecodeLeaf(Ofs: LongInt);                        {internal: M^.Pg is the page}
    Procedure ModifyKey(Ins: Boolean; Var Key; Rec: LongInt);  {internal}
    Procedure GoDown(Mode: Byte; Var SK);                      {internal}
    Function  ValidOfs(O: LongInt): Boolean;                   {internal}
    End;

Type
  CdxIdxPtr = ^CdxIdxObj;

{the 8 bytes a numeric or date key is stored as: a big endian double, with the sign bit
 flipped for positive numbers and every bit flipped for negative ones}
Function CdxNumKey(V: Double): String;

Implementation

Uses MKFile;

Type
  PLong = ^LongInt;
  PWord = ^Word;
  PByteP = ^Byte;
  KeyBuf = Array[0..255] of Byte;
  Hdr1024 = Array[0..1023] of Byte;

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

{numbers in branch pages are stored big endian}
Function BE32(Var B; Ofs: Word): LongInt;
  Begin
  BE32 := (LongInt(Bt(B, Ofs)) Shl 24) Or (LongInt(Bt(B, Ofs + 1)) Shl 16) Or
          (LongInt(Bt(B, Ofs + 2)) Shl 8) Or LongInt(Bt(B, Ofs + 3));
  End;

Function AsciiZ(Var B; Ofs, Max: Word; Var Used: Word): String;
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
  Used := i + 1;
  AsciiZ := S;
  End;

Function CdxFileName(Base: String): String;
  Begin
  If mfFileExists(Base + '.CDX') Then
    CdxFileName := Base + '.CDX'
  Else
    If mfFileExists(Base + '.cdx') Then
      CdxFileName := Base + '.cdx'
    Else
      CdxFileName := Base + '.CDX';
  End;


Constructor CdxIdxObj.Init(Nm: String);
  Begin
  New(M);
  FillChar(M^, SizeOf(M^), 0);
  M^.CdxName := Nm;
  M^.KeyKind := 'C';
  M^.LeafLeft := -1;
  M^.LeafRight := -1;
  IdxError := 0;
  TableFlagged := False;
  End;


Destructor CdxIdxObj.Done;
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


Function CdxIdxObj.ValidOfs(O: LongInt): Boolean;
  Begin
  ValidOfs := ((O >= 0) and (O Mod 512 = 0) and (O Div 512 + 1 <= M^.FileBlocks));
  End;


{read the 512 byte page at byte offset Ofs into M^.Pg}
Procedure CdxIdxObj.ReadPage(Ofs: LongInt);
  Var
    NumRead: Word;

  Begin
  If Not ValidOfs(Ofs) Then
    IdxError := 1150
  Else
    Begin
    Seek(M^.F, Ofs Div 512);
    IdxError := IoResult;
    If IdxError = 0 Then
      Begin
      BlockRead(M^.F, M^.Pg, 1, NumRead);
      IdxError := IoResult;
      If ((IdxError = 0) and (NumRead <> 1)) Then
        IdxError := 1010;
      End;
    End;
  End;


{Read the tag (or compound) header at byte offset Ofs: 512 bytes of fields,
 then 512 bytes holding the key expression and the FOR expression}
Procedure CdxIdxObj.LoadTagDef(Ofs: LongInt);
  Var
    H: Hdr1024;
    NumRead: Word;
    Used: Word;

  Begin
  IdxError := 0;
  If Not ValidOfs(Ofs) Or Not ValidOfs(Ofs + 512) Then
    Begin
    IdxError := 1150;
    Exit;
    End;
  Seek(M^.F, Ofs Div 512);
  IdxError := IoResult;
  If IdxError = 0 Then
    Begin
    BlockRead(M^.F, H, 2, NumRead);
    IdxError := IoResult;
    If ((IdxError = 0) and (NumRead <> 2)) Then
      IdxError := 1010;
    End;
  If IdxError <> 0 Then
    Exit;
  M^.Root := U32(H, 0);
  M^.KeyLen := U16(H, 12);
  M^.Options := Bt(H, 14);
  M^.Descending := (U16(H, 502) = 1);
  M^.Expr := AsciiZ(H, 512, 510, Used);
  M^.ForX := '';
  If Used < 510 Then
    M^.ForX := AsciiZ(H, 512 + Used, 510 - Used, Used);
  If ((M^.KeyLen < 1) or (M^.KeyLen > CdxMaxKey) or Not ValidOfs(M^.Root)) Then
    IdxError := 1040;                         {not a tag header}
  End;


{Take the leaf page held in M^.Pg apart.  Each entry is a few packed bytes
 (record number, count of bytes shared with the previous key, count of
 blanks dropped from the end) and the rest of the key, stored from the end of
 the page backwards.}
Procedure CdxIdxObj.DecodeLeaf(Ofs: LongInt);
  Var
    N, Hold, i, Take, KL: Word;
    RecMask, DupMask, TrlMask: LongInt;
    RecBits, DupBits, TrlBits: Byte;
    V: Int64;
    Rec, Dup, Trl: LongInt;
    EndPos, k: Integer;
    Fill: Byte;
    P: LongInt;

  Begin
  KL := M^.KeyLen;
  N := U16(M^.Pg, 2);
  M^.LeafOfs := Ofs;
  M^.LeafLeft := U32(M^.Pg, 4);
  M^.LeafRight := U32(M^.Pg, 8);
  RecMask := U32(M^.Pg, 14);
  DupMask := Bt(M^.Pg, 18);
  TrlMask := Bt(M^.Pg, 19);
  RecBits := Bt(M^.Pg, 20);
  DupBits := Bt(M^.Pg, 21);
  TrlBits := Bt(M^.Pg, 22);
  Hold := Bt(M^.Pg, 23);
  If M^.KeyKind = 'C' Then
    Fill := 32
  Else
    Fill := 0;
  If ((N > CdxMaxLeaf) or (Hold < 1) or (Hold > 7) or
      (RecBits + DupBits + TrlBits > Hold * 8) or (24 + N * Hold > 512)) Then
    Begin
    IdxError := 1160;
    Exit;
    End;
  M^.LeafN := N;
  EndPos := 512;
  For i := 1 to N Do
    Begin
    V := 0;
    For k := Hold - 1 downto 0 Do
      V := (V Shl 8) Or Bt(M^.Pg, 24 + (i - 1) * Hold + k);
    Rec := LongInt(V And RecMask);
    V := V Shr RecBits;
    Dup := LongInt(V And DupMask);
    V := V Shr DupBits;
    Trl := LongInt(V And TrlMask);
    If ((Dup + Trl > KL) or ((i = 1) and (Dup > 0))) Then
      Begin
      IdxError := 1160;
      Exit;
      End;
    Take := KL - Trl - Dup;
    EndPos := EndPos - Take;
    If EndPos < 24 + N * Hold Then
      Begin
      IdxError := 1160;                       {key bytes would run into the entries}
      Exit;
      End;
    M^.LeafRecs[i] := Rec;
    P := (i - 1) * CdxMaxKey;
    If Dup > 0 Then
      Move(M^.LeafKeys[(i - 2) * CdxMaxKey], M^.LeafKeys[P], Dup);
    If Take > 0 Then
      Move(M^.Pg[EndPos], M^.LeafKeys[P + Dup], Take);
    If Trl > 0 Then
      FillChar(M^.LeafKeys[P + Dup + Take], Trl, Fill);
    End;
  End;


Function KeyCmp(Var A; Var B; Len: Word): Integer;
  {unsigned byte comparison: sorts character keys, and numbers once stored
   the way CDX does}
  Var
    j: Word;
    X, Y: Byte;

  Begin
  KeyCmp := 0;
  For j := 0 to Len - 1 Do
    Begin
    X := Bt(A, j);
    Y := Bt(B, j);
    If X <> Y Then
      Begin
      If X < Y Then
        KeyCmp := -1
      Else
        KeyCmp := 1;
      Exit;
      End;
    End;
  End;


{Walk from the root to a leaf.  Mode 0: leftmost, 1: rightmost, 2: first key
 not below SK.  Leaves what it found in the Leaf fields and Ctr.}
Procedure CdxIdxObj.GoDown(Mode: Byte; Var SK);
  Var
    Ofs, Child: LongInt;
    Depth, N, i, ES: Word;
    Ent: Word;
    Found: Boolean;

  Begin
  Ofs := M^.Root;
  Depth := 0;
  M^.Positioned := False;
  While IdxError = 0 Do
    Begin
    Inc(Depth);
    If Depth > 32 Then
      Begin
      IdxError := 1100;
      Break;
      End;
    ReadPage(Ofs);
    If IdxError <> 0 Then
      Break;
    N := U16(M^.Pg, 2);
    If (Bt(M^.Pg, 0) And 2) <> 0 Then
      Begin                                    {leaf}
      DecodeLeaf(Ofs);
      M^.Height := Depth;
      If IdxError <> 0 Then
        Break;
      Case Mode of
        0: M^.Ctr := 1;
        1: M^.Ctr := M^.LeafN;
        Else
          Begin
          M^.Ctr := 1;
          While ((M^.Ctr <= M^.LeafN) and
                 (KeyCmp(M^.LeafKeys[(M^.Ctr - 1) * CdxMaxKey], SK, M^.KeyLen) < 0)) Do
            Inc(M^.Ctr);
          End;
        End;
      If M^.LeafN = 0 Then
        M^.Ctr := 0;
      Break;
      End
    Else
      Begin                                    {branch: key, record (BE), child page (BE)}
      ES := M^.KeyLen + 8;
      If ((N < 1) or (12 + N * ES > 512)) Then
        Begin
        IdxError := 1160;
        Break;
        End;
      Case Mode of
        0: Ent := 1;
        1: Ent := N;
        Else
          Begin
          Ent := 1;
          While ((Ent < N) and
                 (KeyCmp(M^.Pg[12 + (Ent - 1) * ES], SK, M^.KeyLen) < 0)) Do
            Inc(Ent);
          End;
        End;
      Child := BE32(M^.Pg, 12 + (Ent - 1) * ES + M^.KeyLen + 4);
      If Not ValidOfs(Child) Then
        Begin
        IdxError := 1150;
        Break;
        End;
      Ofs := Child;
      End;
    End;
  End;


Procedure CdxIdxObj.OpenIdx;
  Begin
  M^.Writable := True;
  OpenIdxRead;
  If IdxError <> 0 Then
    M^.Writable := False;
  End;


Procedure CdxIdxObj.OpenIdxRead;
  Var
    NumRead: Word;
    Name: String;
    i: Word;
    DirKind: Char;

  Begin
  IdxError := 0;
  M^.FName := CdxFileName(M^.CdxName);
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
  M^.Opened := True;
  M^.NumTags := 0;
  LoadTagDef(0);                              {the compound header: the tag directory}
  If IdxError = 0 Then
    Begin
    If (M^.Options And $40) = 0 Then
      Begin                                    {a single index, not a compound one}
      M^.NumTags := 1;
      M^.Tags[1].Name := '';
      M^.Tags[1].HdrOfs := 0;
      End
    Else
      Begin
      DirKind := M^.KeyKind;
      M^.KeyKind := 'C';
      M^.InDir := True;
      SeekFirst;
      While ((IdxError = 0) and (M^.NumTags < CdxMaxTags)) Do
        Begin
        Name := '';
        For i := 0 to M^.KeyLen - 1 Do
          If M^.LeafKeys[(M^.Ctr - 1) * CdxMaxKey + i] > 32 Then
            Name := Name + Chr(M^.LeafKeys[(M^.Ctr - 1) * CdxMaxKey + i])
          Else
            Break;
        Inc(M^.NumTags);
        M^.Tags[M^.NumTags].Name := Name;
        M^.Tags[M^.NumTags].HdrOfs := M^.LeafRecs[M^.Ctr];
        SeekNext;
        End;
      If IdxError = 9999 Then
        IdxError := 0;
      M^.InDir := False;
      M^.KeyKind := DirKind;
      End;
    End;
  M^.Cur := 0;
  M^.Positioned := False;
  If IdxError <> 0 Then
    Begin
    Close(M^.F);
    If IoResult <> 0 Then;
    M^.Opened := False;
    End;
  End;


Function CdxIdxObj.GetNumTags: Word;
  Begin
  GetNumTags := M^.NumTags;
  End;


Function CdxIdxObj.GetTagName(N: Word): String;
  Begin
  If ((N >= 1) and (N <= M^.NumTags)) Then
    GetTagName := M^.Tags[N].Name
  Else
    GetTagName := '';
  End;


Function CdxIdxObj.FindTag(Nm: String): Word;
  Var
    i, j: Word;
    A, B: String;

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


Procedure CdxIdxObj.SelectTag(N: Word);
  Begin
  IdxError := 0;
  M^.Cur := 0;
  M^.Positioned := False;
  If Not M^.Opened Then
    IdxError := 1210
  Else
    If ((N < 1) or (N > M^.NumTags)) Then
      IdxError := 1140;
  If IdxError = 0 Then
    Begin
    M^.KeyKind := 'C';                        {SetKeyKind applies to this selection only}
    LoadTagDef(M^.Tags[N].HdrOfs);
    If IdxError = 0 Then
      M^.Cur := N;
    End;
  End;


Procedure CdxIdxObj.SetKeyKind(Kind: Char);
  Begin
  M^.KeyKind := UpCase(Kind);
  M^.Positioned := False;                     {leaf pages decode differently}
  End;

Function CdxIdxObj.GetKeyExpr: String;
  Begin
  GetKeyExpr := M^.Expr;
  End;

Function CdxIdxObj.GetForExpr: String;
  Begin
  GetForExpr := M^.ForX;
  End;

Function CdxIdxObj.GetKeyLength: Word;
  Begin
  GetKeyLength := M^.KeyLen;
  End;

Function CdxIdxObj.IsUnique: Boolean;
  Begin
  IsUnique := (M^.Options And $01) <> 0;
  End;

Function CdxIdxObj.HasFor: Boolean;
  Begin
  HasFor := (M^.Options And $08) <> 0;
  End;

Function CdxIdxObj.IsDescending: Boolean;
  Begin
  IsDescending := M^.Descending;
  End;

Function CdxIdxObj.TagOptions: Byte;
  Begin
  TagOptions := M^.Options;
  End;

Function CdxIdxObj.GetTreeHeight: Word;
  Begin
  GetTreeHeight := M^.Height;
  End;


Procedure CdxIdxObj.SeekFirst;
  Var
    Dummy: KeyBuf;

  Begin
  IdxError := 0;
  M^.Positioned := False;
  FillChar(Dummy, SizeOf(Dummy), 0);
  If Not M^.Opened Then
    IdxError := 1210
  Else
    If ((M^.Cur = 0) and Not M^.InDir) Then
      IdxError := 1140
  Else
    Begin
    GoDown(0, Dummy);
    If IdxError = 0 Then
      If M^.LeafN = 0 Then
        IdxError := 9999
      Else
        M^.Positioned := True;
    End;
  End;


Procedure CdxIdxObj.SeekLast;
  Var
    Dummy: KeyBuf;

  Begin
  IdxError := 0;
  M^.Positioned := False;
  FillChar(Dummy, SizeOf(Dummy), 0);
  If Not M^.Opened Then
    IdxError := 1210
  Else
    If ((M^.Cur = 0) and Not M^.InDir) Then
      IdxError := 1140
  Else
    Begin
    GoDown(1, Dummy);
    If IdxError = 0 Then
      If M^.LeafN = 0 Then
        IdxError := 9999
      Else
        M^.Positioned := True;
    End;
  End;


Procedure CdxIdxObj.SeekNext;
  Begin
  IdxError := 0;
  If Not M^.Positioned Then
    IdxError := 1020
  Else
    If M^.Ctr < M^.LeafN Then
      Inc(M^.Ctr)
    Else
      If M^.LeafRight < 0 Then
        IdxError := 9999                      {that was the last key}
      Else
        Begin
        ReadPage(M^.LeafRight);
        If IdxError = 0 Then
          DecodeLeaf(M^.LeafRight);
        If IdxError = 0 Then
          If M^.LeafN = 0 Then
            IdxError := 1160
          Else
            M^.Ctr := 1;
        If IdxError <> 0 Then
          M^.Positioned := False;
        End;
  End;


Procedure CdxIdxObj.SeekPrior;
  Begin
  IdxError := 0;
  If Not M^.Positioned Then
    IdxError := 1020
  Else
    If M^.Ctr > 1 Then
      Dec(M^.Ctr)
    Else
      If M^.LeafLeft < 0 Then
        IdxError := 9999                      {that was the first key}
      Else
        Begin
        ReadPage(M^.LeafLeft);
        If IdxError = 0 Then
          DecodeLeaf(M^.LeafLeft);
        If IdxError = 0 Then
          If M^.LeafN = 0 Then
            IdxError := 1160
          Else
            M^.Ctr := M^.LeafN;
        If IdxError <> 0 Then
          M^.Positioned := False;
        End;
  End;


{Position on the first key that is not below KeyVal, which is padded to the
 key length.  RecNum is the record there, -1 when every key is lower.}
Procedure CdxIdxObj.FindKey(KeyVal: String; Var RecNum: LongInt; Var ExactMatch: Boolean);
  Var
    SK: KeyBuf;
    i: Word;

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
  If M^.KeyKind = 'C' Then
    FillChar(SK, SizeOf(SK), ' ')
  Else
    FillChar(SK, SizeOf(SK), 0);
  For i := 1 to Length(KeyVal) Do
    If i <= M^.KeyLen Then
      SK[i - 1] := Ord(KeyVal[i]);
  GoDown(2, SK);
  If IdxError = 0 Then
    Begin
    If M^.Ctr > M^.LeafN Then
      Begin
      {nothing in this leaf: the first key of the next one, if any}
      If M^.LeafRight >= 0 Then
        Begin
        ReadPage(M^.LeafRight);
        If IdxError = 0 Then
          DecodeLeaf(M^.LeafRight);
        If (IdxError = 0) and (M^.LeafN > 0) Then
          M^.Ctr := 1;
        End;
      End;
    If (IdxError = 0) and (M^.Ctr >= 1) and (M^.Ctr <= M^.LeafN) Then
      Begin
      M^.Positioned := True;
      RecNum := M^.LeafRecs[M^.Ctr];
      ExactMatch := (KeyCmp(M^.LeafKeys[(M^.Ctr - 1) * CdxMaxKey], SK, M^.KeyLen) = 0);
      End
    Else
      Begin
      If (M^.LeafN > 0) and (IdxError = 0) Then
        M^.Ctr := M^.LeafN;
      If IdxError = 0 Then
        Begin
        RecNum := 0;
        IdxError := 9999;                     {every key is lower}
        End;
      End;
    End;
  End;


Function CdxIdxObj.GetCurrRecord: LongInt;
  Begin
  If Not M^.Positioned Then
    Begin
    IdxError := 1020;
    GetCurrRecord := 0;
    End
  Else
    GetCurrRecord := M^.LeafRecs[M^.Ctr];
  End;


Function CdxIdxObj.GetCurrKeyStr: String;
  Var
    S: String;
    i, Cnt: Word;

  Begin
  S := '';
  If Not M^.Positioned Then
    IdxError := 1020
  Else
    Begin
    Cnt := M^.KeyLen;
    If Cnt > 255 Then
      Cnt := 255;
    For i := 0 to Cnt - 1 Do
      S := S + Chr(M^.LeafKeys[(M^.Ctr - 1) * CdxMaxKey + i]);
    End;
  GetCurrKeyStr := S;
  End;


{Numbers are stored so that they sort as bytes: a positive value has its top
 bit set, a negative one has every bit inverted.  Undo that, then read the
 8 bytes as a big endian IEEE double (or 4 bytes as an unsigned long).}
Function CdxIdxObj.GetCurrKeyNum: Double;
  Var
    B: Array[0..7] of Byte;
    i, KL: Word;
    D: Double;
    V: Int64;

  Begin
  GetCurrKeyNum := 0;
  If Not M^.Positioned Then
    Begin
    IdxError := 1020;
    Exit;
    End;
  KL := M^.KeyLen;
  If ((KL <> 8) and (KL <> 4)) Then
    Begin
    IdxError := 1050;
    Exit;
    End;
  For i := 0 to KL - 1 Do
    B[i] := M^.LeafKeys[(M^.Ctr - 1) * CdxMaxKey + i];
  If (B[0] And $80) <> 0 Then
    B[0] := B[0] And $7F
  Else
    For i := 0 to KL - 1 Do
      B[i] := Not B[i];
  If KL = 8 Then
    Begin
    V := 0;
    For i := 0 to 7 Do
      V := (V Shl 8) Or B[i];
    Move(V, D, 8);
    GetCurrKeyNum := D;
    End
  Else
    Begin
    V := 0;
    For i := 0 to 3 Do
      V := (V Shl 8) Or B[i];
    GetCurrKeyNum := V;
    End;
  End;



{ ---- changing an index ---------------------------------------------------- }

Type
  Page512 = Array[0..511] of Byte;
  PathRec = Record
    Ofs: LongInt;                 {branch page}
    Ent: Word;                    {entry (1 based) that leads further down}
    End;

Const
  MaxDepth = 32;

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

Function CdxNumKey(V: Double): String;
  Var
    B: Array[0..7] of Byte;
    S: String;
    i: Word;
    T: Byte;

  Begin
  Move(V, B, 8);                            {little endian machine: byte 7 first}
  For i := 0 to 3 Do
    Begin
    T := B[i];
    B[i] := B[7 - i];
    B[7 - i] := T;
    End;
  If (B[0] And $80) <> 0 Then
    For i := 0 to 7 Do
      B[i] := Not B[i]
  Else
    B[0] := B[0] Or $80;
  S := '';
  For i := 0 to 7 Do
    S := S + Chr(B[i]);
  CdxNumKey := S;
  End;


Procedure CdxIdxObj.InsertKey(KeyVal: String; RecNum: LongInt);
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
  If M^.KeyKind = 'C' Then
    FillChar(K, SizeOf(K), 32)
  Else
    FillChar(K, SizeOf(K), 0);
  For i := 1 to Length(KeyVal) Do
    If i <= M^.KeyLen Then
      K[i - 1] := Ord(KeyVal[i]);
  ModifyKey(True, K, RecNum);
  End;

Procedure CdxIdxObj.DeleteKey(KeyVal: String; RecNum: LongInt);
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
  If M^.KeyKind = 'C' Then
    FillChar(K, SizeOf(K), 32)
  Else
    FillChar(K, SizeOf(K), 0);
  For i := 1 to Length(KeyVal) Do
    If i <= M^.KeyLen Then
      K[i - 1] := Ord(KeyVal[i]);
  ModifyKey(False, K, RecNum);
  End;

Procedure CdxIdxObj.InsertNumKey(V: Double; RecNum: LongInt);
  Begin
  If (M^.Opened) and (M^.Cur <> 0) and (M^.KeyLen <> 8) Then
    IdxError := 1050
  Else
    InsertKey(CdxNumKey(V), RecNum);
  End;

Procedure CdxIdxObj.DeleteNumKey(V: Double; RecNum: LongInt);
  Begin
  If (M^.Opened) and (M^.Cur <> 0) and (M^.KeyLen <> 8) Then
    IdxError := 1050
  Else
    DeleteKey(CdxNumKey(V), RecNum);
  End;


{Add (Ins) or remove one entry of the selected tag.  Key holds KeyLen bytes.}
Procedure CdxIdxObj.ModifyKey(Ins: Boolean; Var Key; Rec: LongInt);
  Var
    KL, ES, N, p, i: Word;
    Fill: Byte;
    Path: Array[1..MaxDepth] of PathRec;
    Depth: Word;
    Ofs, LeafOfs, OldLeft, OldRight: LongInt;
    Pg, Pl, Pr: Page512;
    LastK: KeyBuf;
    LastR: LongInt;
    IsRoot: Boolean;
    Attr: Word;

  Function CmpKR(Var A; RA: LongInt; Var B; RB: LongInt): Integer;
    Var
      c: Integer;

    Begin
    c := KeyCmp(A, B, KL);
    If c = 0 Then
      If RA < RB Then
        c := -1
      Else
        If RA > RB Then
          c := 1;
    CmpKR := c;
    End;

  Procedure PageAt(O: LongInt; Var Buf: Page512);
    Var
      NumRead: Word;

    Begin
    If IdxError <> 0 Then
      Exit;
    If Not ValidOfs(O) Then
      Begin
      IdxError := 1150;
      Exit;
      End;
    Seek(M^.F, O Div 512);
    IdxError := IoResult;
    If IdxError = 0 Then
      Begin
      BlockRead(M^.F, Buf, 1, NumRead);
      IdxError := IoResult;
      If (IdxError = 0) and (NumRead <> 1) Then
        IdxError := 1010;
      End;
    End;

  Procedure PutPage(O: LongInt; Var Buf: Page512);
    Begin
    If IdxError <> 0 Then
      Exit;
    Seek(M^.F, O Div 512);
    IdxError := IoResult;
    If IdxError = 0 Then
      Begin
      BlockWrite(M^.F, Buf, 1);
      IdxError := IoResult;
      End;
    End;

  {a new page at the end of the file}
  Function NewPageOfs: LongInt;
    Begin
    NewPageOfs := M^.FileBlocks * 512;
    End;

  Procedure AppendPage(Var Buf: Page512);
    Begin
    PutPage(M^.FileBlocks * 512, Buf);
    If IdxError = 0 Then
      Inc(M^.FileBlocks);
    End;

  Procedure SetNeighbour(O: LongInt; At: Word; V: LongInt);
    Var
      Nb: Page512;

    Begin
    If (O < 0) or (IdxError <> 0) Then
      Exit;
    PageAt(O, Nb);
    If IdxError = 0 Then
      Begin
      PutL(Nb, At, V);
      PutPage(O, Nb);
      End;
    End;

  Procedure SetRoot(NewRoot: LongInt);
    Var
      Hd: Page512;
      HO: LongInt;

    Begin
    HO := M^.Tags[M^.Cur].HdrOfs;
    PageAt(HO, Hd);
    If IdxError = 0 Then
      Begin
      PutL(Hd, 0, NewRoot);
      PutPage(HO, Hd);
      End;
    If IdxError = 0 Then
      M^.Root := NewRoot;
    End;

  {pack leaf entries First..Last of the decoded leaf into Buf; False if they do not fit}
  Function PackRange(Var Buf: Page512; First, Last: Word; At: Word; Left, Right: LongInt): Boolean;
    Var
      DupB, TrlB, RecB, Hold, NewBits, NewHold: Byte;
      n2, i2, Dup, Trl, Take, SumTake, Need, k: Word;
      MaxRec, Rc: LongInt;
      Dups, Trls: Array[1..512] of Byte;
      Pk, Prev: PByteP;
      V: Int64;
      EndPos, EntEnd: Integer;
      Mask: LongInt;

    Begin
    PackRange := False;
    DupB := BitsFor(KL);
    TrlB := DupB;
    FillChar(Buf, SizeOf(Buf), 0);
    n2 := 0;
    SumTake := 0;
    MaxRec := 0;
    Prev := Nil;
    Hold := 1;
    For i2 := First to Last Do
      Begin
      Pk := @M^.LeafKeys[(i2 - 1) * CdxMaxKey];
      Rc := M^.LeafRecs[i2];
      Dup := 0;
      If Prev <> Nil Then
        While (Dup < KL) and (PByteP(PtrUInt(Pk) + Dup)^ = PByteP(PtrUInt(Prev) + Dup)^) Do
          Inc(Dup);
      Trl := 0;
      While (Trl < KL - Dup) and (PByteP(PtrUInt(Pk) + KL - 1 - Trl)^ = Fill) Do
        Inc(Trl);
      Take := KL - Dup - Trl;
      If Rc > MaxRec Then
        NewBits := BitsFor(Rc)
      Else
        NewBits := BitsFor(MaxRec);
      NewHold := (NewBits + DupB + TrlB + 7) Div 8;
      Need := 24 + (n2 + 1) * NewHold + SumTake + Take;
      If (Need > 512) or (n2 >= 511) Then
        Exit;
      Inc(n2);
      Dups[n2] := Dup;
      Trls[n2] := Trl;
      Inc(SumTake, Take);
      If Rc > MaxRec Then
        MaxRec := Rc;
      Hold := NewHold;
      Prev := Pk;
      End;
    RecB := Hold * 8 - DupB - TrlB;
    EndPos := 512;
    EntEnd := 24 + n2 * Hold;
    i2 := 1;
    While i2 <= n2 Do
      Begin
      Pk := @M^.LeafKeys[(First + i2 - 2) * CdxMaxKey];
      Rc := M^.LeafRecs[First + i2 - 1];
      Dup := Dups[i2];
      Trl := Trls[i2];
      Take := KL - Dup - Trl;
      V := Rc;
      V := V Or (Int64(Dup) Shl RecB) Or (Int64(Trl) Shl (RecB + DupB));
      For k := 0 to Hold - 1 Do
        Buf[24 + (i2 - 1) * Hold + k] := (V Shr (8 * k)) And $FF;
      Dec(EndPos, Take);
      If Take > 0 Then
        Move(PByteP(PtrUInt(Pk) + Dup)^, Buf[EndPos], Take);
      Inc(i2);
      End;
    PutW(Buf, 0, At);
    PutW(Buf, 2, n2);
    PutL(Buf, 4, Left);
    PutL(Buf, 8, Right);
    PutW(Buf, 12, EndPos - EntEnd);
    If RecB >= 32 Then
      Mask := -1
    Else
      Mask := (LongInt(1) Shl RecB) - 1;
    PutL(Buf, 14, Mask);
    Buf[18] := (1 Shl DupB) - 1;
    Buf[19] := (1 Shl TrlB) - 1;
    Buf[20] := RecB;
    Buf[21] := DupB;
    Buf[22] := TrlB;
    Buf[23] := Hold;
    PackRange := True;
    End;

  Procedure EmptyLeafPage(Var Buf: Page512);
    Var
      DupB, RecB, Hold: Byte;

    Begin
    DupB := BitsFor(KL);
    Hold := (9 + 2 * DupB + 7) Div 8;
    RecB := Hold * 8 - 2 * DupB;
    FillChar(Buf, SizeOf(Buf), 0);
    PutW(Buf, 0, 3);
    PutL(Buf, 4, -1);
    PutL(Buf, 8, -1);
    PutW(Buf, 12, 488);
    PutL(Buf, 14, (LongInt(1) Shl RecB) - 1);
    Buf[18] := (1 Shl DupB) - 1;
    Buf[19] := (1 Shl DupB) - 1;
    Buf[20] := RecB;
    Buf[21] := DupB;
    Buf[22] := DupB;
    Buf[23] := Hold;
    End;

  {the page one level down ended with key K, record R: show it in the branch pages above,
   from Level upwards, as far as it is their last entry}
  Procedure PropagateLast(Level: Word; Var K; R: LongInt);
    Var
      Pb: Page512;
      Eo, Cnt: Word;

    Begin
    While (Level >= 1) and (IdxError = 0) Do
      Begin
      PageAt(Path[Level].Ofs, Pb);
      If IdxError <> 0 Then
        Exit;
      Cnt := Pb[2] + Pb[3] * 256;
      Eo := 12 + (Path[Level].Ent - 1) * ES;
      If (KeyCmp(Pb[Eo], K, KL) = 0) and (BE32(Pb, Eo + KL) = R) Then
        Exit;
      Move(K, Pb[Eo], KL);
      PutBE(Pb, Eo + KL, R);
      PutPage(Path[Level].Ofs, Pb);
      If Path[Level].Ent < Cnt Then
        Exit;
      Dec(Level);
      End;
    End;

  {the child LeftOfs, shown at Path[Level], has been split: it now ends with LK/LR, and
   NewOfs holds the rest, ending with RK/RR.  Level 0: the child was the root.}
  Procedure AddChild(Level: Word; LeftOfs: LongInt; Var LK; LR: LongInt;
                     NewOfs: LongInt; Var RK; RR: LongInt);
    Var
      Pb, Pn: Page512;
      Buf: Array[0..767] of Byte;
      Cnt, e, T, KeepN, j: Word;
      OldRight, NewBr: LongInt;
      WasRoot: Boolean;
      LK2: KeyBuf;
      LR2: LongInt;

    Begin
    If IdxError <> 0 Then
      Exit;
    If Level = 0 Then
      Begin
      FillChar(Pb, SizeOf(Pb), 0);
      PutW(Pb, 0, 1);
      PutW(Pb, 2, 2);
      PutL(Pb, 4, -1);
      PutL(Pb, 8, -1);
      Move(LK, Pb[12], KL);
      PutBE(Pb, 12 + KL, LR);
      PutBE(Pb, 12 + KL + 4, LeftOfs);
      Move(RK, Pb[12 + ES], KL);
      PutBE(Pb, 12 + ES + KL, RR);
      PutBE(Pb, 12 + ES + KL + 4, NewOfs);
      NewBr := NewPageOfs;
      AppendPage(Pb);
      SetRoot(NewBr);
      Exit;
      End;
    PageAt(Path[Level].Ofs, Pb);
    If IdxError <> 0 Then
      Exit;
    Cnt := Pb[2] + Pb[3] * 256;
    e := Path[Level].Ent;
    {the entries with the new one after entry e}
    Move(Pb[12], Buf[0], e * ES);
    Move(LK, Buf[(e - 1) * ES], KL);
    PutBE(Buf, (e - 1) * ES + KL, LR);
    Move(RK, Buf[e * ES], KL);
    PutBE(Buf, e * ES + KL, RR);
    PutBE(Buf, e * ES + KL + 4, NewOfs);
    If Cnt > e Then
      Move(Pb[12 + e * ES], Buf[(e + 1) * ES], (Cnt - e) * ES);
    T := Cnt + 1;
    If 12 + T * ES <= 512 Then
      Begin
      Move(Buf[0], Pb[12], T * ES);
      PutW(Pb, 2, T);
      PutPage(Path[Level].Ofs, Pb);
      If e = Cnt Then
        PropagateLast(Level - 1, RK, RR);
      Exit;
      End;
    {the branch page is full: split it in two}
    KeepN := T Div 2;
    WasRoot := (Pb[0] And 1) <> 0;
    OldRight := U32(Pb, 8);
    NewBr := NewPageOfs;
    FillChar(Pn, SizeOf(Pn), 0);
    PutW(Pn, 0, 0);
    PutW(Pn, 2, T - KeepN);
    PutL(Pn, 4, Path[Level].Ofs);
    PutL(Pn, 8, OldRight);
    Move(Buf[KeepN * ES], Pn[12], (T - KeepN) * ES);
    AppendPage(Pn);
    SetNeighbour(OldRight, 4, NewBr);
    FillChar(Pb[12], 500, 0);
    Move(Buf[0], Pb[12], KeepN * ES);
    PutW(Pb, 0, 0);
    PutW(Pb, 2, KeepN);
    PutL(Pb, 8, NewBr);
    PutPage(Path[Level].Ofs, Pb);
    Move(Buf[(KeepN - 1) * ES], LK2, KL);
    LR2 := BE32(Buf, (KeepN - 1) * ES + KL);
    If WasRoot Then
      AddChild(0, Path[Level].Ofs, LK2, LR2, NewBr, Buf[(T - 1) * ES], BE32(Buf, (T - 1) * ES + KL))
    Else
      AddChild(Level - 1, Path[Level].Ofs, LK2, LR2, NewBr, Buf[(T - 1) * ES], BE32(Buf, (T - 1) * ES + KL));
    End;

  {the page at Path[Level].Ent (siblings CL, CR) is empty and goes}
  Procedure RemoveChild(Level: Word; CL, CR: LongInt);
    Var
      Pb, Pc: Page512;
      Cnt, e: Word;
      Child, BL, BR: LongInt;
      LKey: KeyBuf;

    Begin
    If IdxError <> 0 Then
      Exit;
    SetNeighbour(CL, 8, CR);
    SetNeighbour(CR, 4, CL);
    PageAt(Path[Level].Ofs, Pb);
    If IdxError <> 0 Then
      Exit;
    Cnt := Pb[2] + Pb[3] * 256;
    e := Path[Level].Ent;
    If Cnt <= 1 Then
      Begin
      If Level = 1 Then
        Begin
        EmptyLeafPage(Pc);                   {nothing left: an empty root leaf}
        Child := NewPageOfs;
        AppendPage(Pc);
        SetRoot(Child);
        End
      Else
        Begin
        BL := U32(Pb, 4);
        BR := U32(Pb, 8);
        RemoveChild(Level - 1, BL, BR);
        End;
      Exit;
      End;
    If e < Cnt Then
      Move(Pb[12 + e * ES], Pb[12 + (e - 1) * ES], (Cnt - e) * ES);
    FillChar(Pb[12 + (Cnt - 1) * ES], ES, 0);
    PutW(Pb, 2, Cnt - 1);
    PutPage(Path[Level].Ofs, Pb);
    If e = Cnt Then
      Begin
      Move(Pb[12 + (Cnt - 2) * ES], LKey, KL);
      PropagateLast(Level - 1, LKey, BE32(Pb, 12 + (Cnt - 2) * ES + KL));
      End;
    {a root branch with one entry left is not needed: its child becomes the root}
    While (Level = 1) and (IdxError = 0) and (Cnt - 1 = 1) Do
      Begin
      Child := BE32(Pb, 12 + KL + 4);
      PageAt(Child, Pc);
      If IdxError <> 0 Then
        Exit;
      Pc[0] := Pc[0] Or 1;
      PutL(Pc, 4, -1);
      PutL(Pc, 8, -1);
      PutPage(Child, Pc);
      SetRoot(Child);
      If (Pc[0] And 2) <> 0 Then
        Break;
      Pb := Pc;
      Cnt := Pb[2] + Pb[3] * 256 + 1;
      Path[1].Ofs := Child;
      End;
    End;

  Begin
  If Not M^.Writable Then
    Begin
    IdxError := 1090;
    Exit;
    End;
  If (M^.Options And $01) <> 0 Then
    Begin
    IdxError := 1050;                        {unique tags: not supported}
    Exit;
    End;
  If M^.Descending Then
    Begin
    IdxError := 1050;
    Exit;
    End;
  M^.Positioned := False;
  KL := M^.KeyLen;
  ES := KL + 8;
  If M^.KeyKind = 'C' Then
    Fill := 32
  Else
    Fill := 0;
  {walk down to the leaf that holds (or should hold) the entry}
  Depth := 0;
  Ofs := M^.Root;
  While IdxError = 0 Do
    Begin
    ReadPage(Ofs);
    If IdxError <> 0 Then
      Break;
    If (Bt(M^.Pg, 0) And 2) <> 0 Then
      Break;
    N := U16(M^.Pg, 2);
    If (N < 1) or (12 + N * ES > 512) or (Depth >= MaxDepth) Then
      Begin
      IdxError := 1160;
      Break;
      End;
    i := 1;
    While (i < N) and (CmpKR(M^.Pg[12 + (i - 1) * ES], BE32(M^.Pg, 12 + (i - 1) * ES + KL), Key, Rec) < 0) Do
      Inc(i);
    Inc(Depth);
    Path[Depth].Ofs := Ofs;
    Path[Depth].Ent := i;
    Ofs := BE32(M^.Pg, 12 + (i - 1) * ES + KL + 4);
    If Not ValidOfs(Ofs) Then
      IdxError := 1150;
    End;
  If IdxError <> 0 Then
    Exit;
  LeafOfs := Ofs;
  DecodeLeaf(LeafOfs);
  If IdxError <> 0 Then
    Exit;
  OldLeft := M^.LeafLeft;
  OldRight := M^.LeafRight;
  IsRoot := (LeafOfs = M^.Root);
  N := M^.LeafN;
  p := 1;
  While (p <= N) and (CmpKR(M^.LeafKeys[(p - 1) * CdxMaxKey], M^.LeafRecs[p], Key, Rec) < 0) Do
    Inc(p);
  If Ins Then
    Begin
    If (p <= N) and (CmpKR(M^.LeafKeys[(p - 1) * CdxMaxKey], M^.LeafRecs[p], Key, Rec) = 0) Then
      Begin
      IdxError := 1112;
      Exit;
      End;
    If N >= CdxMaxLeaf Then
      Begin
      IdxError := 1160;
      Exit;
      End;
    If p <= N Then
      Begin
      Move(M^.LeafKeys[(p - 1) * CdxMaxKey], M^.LeafKeys[p * CdxMaxKey], (N - p + 1) * CdxMaxKey);
      For i := N downto p Do
        M^.LeafRecs[i + 1] := M^.LeafRecs[i];
      End;
    FillChar(M^.LeafKeys[(p - 1) * CdxMaxKey], CdxMaxKey, 0);
    Move(Key, M^.LeafKeys[(p - 1) * CdxMaxKey], KL);
    M^.LeafRecs[p] := Rec;
    Inc(N);
    End
  Else
    Begin
    If (p > N) or (CmpKR(M^.LeafKeys[(p - 1) * CdxMaxKey], M^.LeafRecs[p], Key, Rec) <> 0) Then
      Begin
      IdxError := 1110;
      Exit;
      End;
    If p < N Then
      Begin
      Move(M^.LeafKeys[p * CdxMaxKey], M^.LeafKeys[(p - 1) * CdxMaxKey], (N - p) * CdxMaxKey);
      For i := p to N - 1 Do
        M^.LeafRecs[i] := M^.LeafRecs[i + 1];
      End;
    Dec(N);
    End;
  M^.LeafN := N;
  If N = 0 Then
    Begin
    {the leaf is empty}
    If IsRoot Then
      Begin
      EmptyLeafPage(Pg);
      PutPage(LeafOfs, Pg);
      End
    Else
      RemoveChild(Depth, OldLeft, OldRight);
    Exit;
    End;
  If IsRoot Then
    Attr := 3
  Else
    Attr := 2;
  Move(M^.LeafKeys[(N - 1) * CdxMaxKey], LastK, KL);
  LastR := M^.LeafRecs[N];
  If PackRange(Pg, 1, N, Attr, OldLeft, OldRight) Then
    Begin
    PutPage(LeafOfs, Pg);
    PropagateLast(Depth, LastK, LastR);
    Exit;
    End;
  {the leaf is full: split it, the cut as near the middle as both halves allow}
  p := N Div 2;
  i := 0;
  While True Do
    Begin
    If (p >= 1) and (p < N) Then
      If PackRange(Pl, 1, p, 2, OldLeft, NewPageOfs) And PackRange(Pr, p + 1, N, 2, LeafOfs, OldRight) Then
        Break;
    Inc(i);
    If i > N * 2 Then
      Begin
      IdxError := 1160;
      Exit;
      End;
    If Odd(i) Then
      p := N Div 2 + (i + 1) Div 2
    Else
      p := N Div 2 - i Div 2;
    End;
  Ofs := NewPageOfs;
  AppendPage(Pr);
  PutPage(LeafOfs, Pl);
  SetNeighbour(OldRight, 4, Ofs);
  If IdxError = 0 Then
    AddChild(Depth, LeafOfs, M^.LeafKeys[(p - 1) * CdxMaxKey], M^.LeafRecs[p], Ofs, LastK, LastR);
  End;


{ ---- the calls every index object has ---- }

Function CdxIdxObj.GetFormat: IdxFormatType;
  Begin
  GetFormat := ifCdx;
  End;


Function CdxIdxObj.GetFileName: String;
  Begin
  If M^.FName = '' Then
    GetFileName := CdxFileName(M^.CdxName)
  Else
    GetFileName := M^.FName;
  End;


Function CdxIdxObj.IdxFileExists: Boolean;
  Begin
  IdxFileExists := mfFileExists(CdxFileName(M^.CdxName));
  End;


Procedure CdxIdxObj.CloseIdx;
  Begin
  IdxError := 0;
  If M^.Opened Then
    Begin
    Close(M^.F);
    IdxError := IoResult;
    M^.Opened := False;
    M^.Cur := 0;
    M^.NumTags := 0;
    M^.Positioned := False;
    M^.Writable := False;
    End;
  End;


Function CdxIdxObj.IsOpen: Boolean;
  Begin
  IsOpen := M^.Opened;
  End;


Function CdxIdxObj.IsReadOnly: Boolean;
  Begin
  IsReadOnly := Not M^.Writable;
  End;


Function CdxIdxObj.GetCurrTag: Word;
  Begin
  GetCurrTag := M^.Cur;
  End;


{the file does not say what kind of values the keys are: it is what SetKeyKind set}
Function CdxIdxObj.GetKeyType: Char;
  Begin
  GetKeyType := M^.KeyKind;
  End;


Procedure CdxIdxObj.FindNumKey(V: Double; Var RecNum: LongInt; Var ExactMatch: Boolean);
  Begin
  If M^.Opened and (M^.Cur <> 0) and (M^.KeyLen = 8) Then
    FindKey(CdxNumKey(V), RecNum, ExactMatch)
  Else
    Begin
    RecNum := 0;
    ExactMatch := False;
    If Not M^.Opened Then
      IdxError := 1210
    Else
      If M^.Cur = 0 Then
        IdxError := 1140
      Else
        IdxError := 1050;                     {not an 8 byte number key}
    End;
  End;


{ ---- making an index ---- }

Procedure CdxIdxObj.ClearTags;
  Begin
  If M^.WInit Then
    Begin
    M^.Wr.Done;
    M^.WInit := False;
    End;
  End;


Procedure CdxIdxObj.AddTag(Nm, KeyExpr, ForExpr: String; KeyLen: Word; Unique: Boolean);
  Begin
  IdxError := 0;
  If Not M^.WInit Then
    Begin
    M^.Wr.Init(M^.CdxName);
    M^.WInit := True;
    End;
  M^.Wr.CwError := 0;
  M^.Wr.AddTag(Nm, KeyExpr, ForExpr, KeyLen, Unique);
  IdxError := M^.Wr.CwError;
  End;


{Write the whole file from the table.  The index is closed afterwards: open it again to use it.}
Procedure CdxIdxObj.Build(Var DB: DataBase);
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
  IdxError := M^.Wr.CwError;
  TableFlagged := M^.Wr.TableFlagged;
  End;


End.
