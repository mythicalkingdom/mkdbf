{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit MKCDX;
{$I MKB.Def}

{
     MKCDX - read only access to FoxPro CDX (compound index) files

     A CDX file holds many indexes ("tags").  The first part of the file is a
     directory of tag names; each tag is a B+ tree of 512 byte pages whose
     leaf pages store their keys compressed.  Select a tag, then walk it in key
     order or look a key up.

       Cdx.Init('ROOMS');  Cdx.Open;               (file ROOMS.CDX)
       Cdx.SelectTag(Cdx.FindTag('ROOMNAME'));
       Cdx.SeekFirst;
       While Cdx.CdxError = 0 Do
         Begin
         WriteLn(Cdx.CurrRecord);                  (record number in the DBF)
         Cdx.SeekNext;                             (CdxError = 9999 at the end)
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
}

Interface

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
  Cdx = Object
    M: ^CdxRecType;
    CdxError: Word;
    Procedure Init(Nm: String);
    Procedure Done;
    Procedure Open;                          {open read only, read the tag directory}
    Function  NumTags: Word;
    Function  TagName(N: Word): String;
    Function  FindTag(Nm: String): Word;     {0 if there is no such tag}
    Procedure SelectTag(N: Word);
    Procedure SetKeyKind(Kind: Char);        {C for character keys (default), N or D for numbers}
    Function  KeyExpr: String;
    Function  ForExpr: String;
    Function  KeyLength: Word;
    Function  IsUnique: Boolean;
    Function  HasFor: Boolean;
    Function  IsDescending: Boolean;
    Function  TagOptions: Byte;
    Function  TreeHeight: Word;              {levels walked down on the last SeekFirst/SeekLast/FindKey}
    Procedure SeekFirst;
    Procedure SeekLast;
    Procedure SeekNext;                      {CdxError 9999 when there is none}
    Procedure SeekPrior;
    Procedure FindKey(KeyVal: String; Var RecNum: LongInt; Var ExactMatch: Boolean);
    Function  CurrRecord: LongInt;
    Function  CurrKeyStr: String;            {the key, blank (or zero) padded to its full length}
    Function  CurrKeyNum: Double;            {numeric / date keys}
    Procedure ReadPage(Ofs: LongInt);                          {internal: into M^.Pg}
    Procedure LoadTagDef(Ofs: LongInt);                        {internal}
    Procedure DecodeLeaf(Ofs: LongInt);                        {internal: M^.Pg is the page}
    Procedure GoDown(Mode: Byte; Var SK);                      {internal}
    Function  ValidOfs(O: LongInt): Boolean;                   {internal}
    End;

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
  If FileExist(Base + '.CDX') Then
    CdxFileName := Base + '.CDX'
  Else
    If FileExist(Base + '.cdx') Then
      CdxFileName := Base + '.cdx'
    Else
      CdxFileName := Base + '.CDX';
  End;


Procedure Cdx.Init(Nm: String);
  Begin
  New(M);
  FillChar(M^, SizeOf(M^), 0);
  M^.CdxName := Nm;
  M^.KeyKind := 'C';
  M^.LeafLeft := -1;
  M^.LeafRight := -1;
  CdxError := 0;
  End;


Procedure Cdx.Done;
  Begin
  CdxError := 0;
  If M^.Opened Then
    Begin
    Close(M^.F);
    CdxError := IoResult;
    End;
  Dispose(M);
  M := Nil;
  End;


Function Cdx.ValidOfs(O: LongInt): Boolean;
  Begin
  ValidOfs := ((O >= 0) and (O Mod 512 = 0) and (O Div 512 + 1 <= M^.FileBlocks));
  End;


{read the 512 byte page at byte offset Ofs into M^.Pg}
Procedure Cdx.ReadPage(Ofs: LongInt);
  Var
    NumRead: Word;

  Begin
  If Not ValidOfs(Ofs) Then
    CdxError := 1150
  Else
    Begin
    Seek(M^.F, Ofs Div 512);
    CdxError := IoResult;
    If CdxError = 0 Then
      Begin
      BlockRead(M^.F, M^.Pg, 1, NumRead);
      CdxError := IoResult;
      If ((CdxError = 0) and (NumRead <> 1)) Then
        CdxError := 1010;
      End;
    End;
  End;


{Read the tag (or compound) header at byte offset Ofs: 512 bytes of fields,
 then 512 bytes holding the key expression and the FOR expression}
Procedure Cdx.LoadTagDef(Ofs: LongInt);
  Var
    H: Hdr1024;
    NumRead: Word;
    Used: Word;

  Begin
  CdxError := 0;
  If Not ValidOfs(Ofs) Or Not ValidOfs(Ofs + 512) Then
    Begin
    CdxError := 1150;
    Exit;
    End;
  Seek(M^.F, Ofs Div 512);
  CdxError := IoResult;
  If CdxError = 0 Then
    Begin
    BlockRead(M^.F, H, 2, NumRead);
    CdxError := IoResult;
    If ((CdxError = 0) and (NumRead <> 2)) Then
      CdxError := 1010;
    End;
  If CdxError <> 0 Then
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
    CdxError := 1040;                         {not a tag header}
  End;


{Take the leaf page held in M^.Pg apart.  Each entry is a few packed bytes
 (record number, count of bytes shared with the previous key, count of
 blanks dropped from the end) and the rest of the key, stored from the end of
 the page backwards.}
Procedure Cdx.DecodeLeaf(Ofs: LongInt);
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
    CdxError := 1160;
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
      CdxError := 1160;
      Exit;
      End;
    Take := KL - Trl - Dup;
    EndPos := EndPos - Take;
    If EndPos < 24 + N * Hold Then
      Begin
      CdxError := 1160;                       {key bytes would run into the entries}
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
Procedure Cdx.GoDown(Mode: Byte; Var SK);
  Var
    Ofs, Child: LongInt;
    Depth, N, i, ES: Word;
    Ent: Word;
    Found: Boolean;

  Begin
  Ofs := M^.Root;
  Depth := 0;
  M^.Positioned := False;
  While CdxError = 0 Do
    Begin
    Inc(Depth);
    If Depth > 32 Then
      Begin
      CdxError := 1100;
      Break;
      End;
    ReadPage(Ofs);
    If CdxError <> 0 Then
      Break;
    N := U16(M^.Pg, 2);
    If (Bt(M^.Pg, 0) And 2) <> 0 Then
      Begin                                    {leaf}
      DecodeLeaf(Ofs);
      M^.Height := Depth;
      If CdxError <> 0 Then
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
        CdxError := 1160;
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
        CdxError := 1150;
        Break;
        End;
      Ofs := Child;
      End;
    End;
  End;


Procedure Cdx.Open;
  Var
    NumRead: Word;
    Name: String;
    i: Word;
    DirKind: Char;

  Begin
  CdxError := 0;
  M^.FName := CdxFileName(M^.CdxName);
  Assign(M^.F, M^.FName);
  CdxError := IoResult;
  If CdxError = 0 Then
    Begin
    FileMode := fmReadOnly + fmDenyNone;
    Reset(M^.F, 512);
    CdxError := IoResult;
    End;
  If CdxError <> 0 Then
    Exit;
  M^.FileBlocks := FileSize(M^.F);
  M^.Opened := True;
  M^.NumTags := 0;
  LoadTagDef(0);                              {the compound header: the tag directory}
  If CdxError = 0 Then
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
      While ((CdxError = 0) and (M^.NumTags < CdxMaxTags)) Do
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
      If CdxError = 9999 Then
        CdxError := 0;
      M^.InDir := False;
      M^.KeyKind := DirKind;
      End;
    End;
  M^.Cur := 0;
  M^.Positioned := False;
  If CdxError <> 0 Then
    Begin
    Close(M^.F);
    If IoResult <> 0 Then;
    M^.Opened := False;
    End;
  End;


Function Cdx.NumTags: Word;
  Begin
  NumTags := M^.NumTags;
  End;


Function Cdx.TagName(N: Word): String;
  Begin
  If ((N >= 1) and (N <= M^.NumTags)) Then
    TagName := M^.Tags[N].Name
  Else
    TagName := '';
  End;


Function Cdx.FindTag(Nm: String): Word;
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


Procedure Cdx.SelectTag(N: Word);
  Begin
  CdxError := 0;
  M^.Cur := 0;
  M^.Positioned := False;
  If Not M^.Opened Then
    CdxError := 1210
  Else
    If ((N < 1) or (N > M^.NumTags)) Then
      CdxError := 1140;
  If CdxError = 0 Then
    Begin
    M^.KeyKind := 'C';                        {SetKeyKind applies to this selection only}
    LoadTagDef(M^.Tags[N].HdrOfs);
    If CdxError = 0 Then
      M^.Cur := N;
    End;
  End;


Procedure Cdx.SetKeyKind(Kind: Char);
  Begin
  M^.KeyKind := UpCase(Kind);
  M^.Positioned := False;                     {leaf pages decode differently}
  End;

Function Cdx.KeyExpr: String;
  Begin
  KeyExpr := M^.Expr;
  End;

Function Cdx.ForExpr: String;
  Begin
  ForExpr := M^.ForX;
  End;

Function Cdx.KeyLength: Word;
  Begin
  KeyLength := M^.KeyLen;
  End;

Function Cdx.IsUnique: Boolean;
  Begin
  IsUnique := (M^.Options And $01) <> 0;
  End;

Function Cdx.HasFor: Boolean;
  Begin
  HasFor := (M^.Options And $08) <> 0;
  End;

Function Cdx.IsDescending: Boolean;
  Begin
  IsDescending := M^.Descending;
  End;

Function Cdx.TagOptions: Byte;
  Begin
  TagOptions := M^.Options;
  End;

Function Cdx.TreeHeight: Word;
  Begin
  TreeHeight := M^.Height;
  End;


Procedure Cdx.SeekFirst;
  Var
    Dummy: KeyBuf;

  Begin
  CdxError := 0;
  M^.Positioned := False;
  FillChar(Dummy, SizeOf(Dummy), 0);
  If Not M^.Opened Then
    CdxError := 1210
  Else
    If ((M^.Cur = 0) and Not M^.InDir) Then
      CdxError := 1140
  Else
    Begin
    GoDown(0, Dummy);
    If CdxError = 0 Then
      If M^.LeafN = 0 Then
        CdxError := 9999
      Else
        M^.Positioned := True;
    End;
  End;


Procedure Cdx.SeekLast;
  Var
    Dummy: KeyBuf;

  Begin
  CdxError := 0;
  M^.Positioned := False;
  FillChar(Dummy, SizeOf(Dummy), 0);
  If Not M^.Opened Then
    CdxError := 1210
  Else
    If ((M^.Cur = 0) and Not M^.InDir) Then
      CdxError := 1140
  Else
    Begin
    GoDown(1, Dummy);
    If CdxError = 0 Then
      If M^.LeafN = 0 Then
        CdxError := 9999
      Else
        M^.Positioned := True;
    End;
  End;


Procedure Cdx.SeekNext;
  Begin
  CdxError := 0;
  If Not M^.Positioned Then
    CdxError := 1020
  Else
    If M^.Ctr < M^.LeafN Then
      Inc(M^.Ctr)
    Else
      If M^.LeafRight < 0 Then
        CdxError := 9999                      {that was the last key}
      Else
        Begin
        ReadPage(M^.LeafRight);
        If CdxError = 0 Then
          DecodeLeaf(M^.LeafRight);
        If CdxError = 0 Then
          If M^.LeafN = 0 Then
            CdxError := 1160
          Else
            M^.Ctr := 1;
        If CdxError <> 0 Then
          M^.Positioned := False;
        End;
  End;


Procedure Cdx.SeekPrior;
  Begin
  CdxError := 0;
  If Not M^.Positioned Then
    CdxError := 1020
  Else
    If M^.Ctr > 1 Then
      Dec(M^.Ctr)
    Else
      If M^.LeafLeft < 0 Then
        CdxError := 9999                      {that was the first key}
      Else
        Begin
        ReadPage(M^.LeafLeft);
        If CdxError = 0 Then
          DecodeLeaf(M^.LeafLeft);
        If CdxError = 0 Then
          If M^.LeafN = 0 Then
            CdxError := 1160
          Else
            M^.Ctr := M^.LeafN;
        If CdxError <> 0 Then
          M^.Positioned := False;
        End;
  End;


{Position on the first key that is not below KeyVal, which is padded to the
 key length.  RecNum is the record there, -1 when every key is lower.}
Procedure Cdx.FindKey(KeyVal: String; Var RecNum: LongInt; Var ExactMatch: Boolean);
  Var
    SK: KeyBuf;
    i: Word;

  Begin
  CdxError := 0;
  RecNum := -1;
  ExactMatch := False;
  M^.Positioned := False;
  If M^.Cur = 0 Then
    Begin
    CdxError := 1140;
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
  If CdxError = 0 Then
    Begin
    If M^.Ctr > M^.LeafN Then
      Begin
      {nothing in this leaf: the first key of the next one, if any}
      If M^.LeafRight >= 0 Then
        Begin
        ReadPage(M^.LeafRight);
        If CdxError = 0 Then
          DecodeLeaf(M^.LeafRight);
        If (CdxError = 0) and (M^.LeafN > 0) Then
          M^.Ctr := 1;
        End;
      End;
    If (CdxError = 0) and (M^.Ctr >= 1) and (M^.Ctr <= M^.LeafN) Then
      Begin
      M^.Positioned := True;
      RecNum := M^.LeafRecs[M^.Ctr];
      ExactMatch := (KeyCmp(M^.LeafKeys[(M^.Ctr - 1) * CdxMaxKey], SK, M^.KeyLen) = 0);
      End
    Else
      If (M^.LeafN > 0) and (CdxError = 0) Then
        M^.Ctr := M^.LeafN;
    End;
  End;


Function Cdx.CurrRecord: LongInt;
  Begin
  If Not M^.Positioned Then
    Begin
    CdxError := 1020;
    CurrRecord := 0;
    End
  Else
    CurrRecord := M^.LeafRecs[M^.Ctr];
  End;


Function Cdx.CurrKeyStr: String;
  Var
    S: String;
    i, Cnt: Word;

  Begin
  S := '';
  If Not M^.Positioned Then
    CdxError := 1020
  Else
    Begin
    Cnt := M^.KeyLen;
    If Cnt > 255 Then
      Cnt := 255;
    For i := 0 to Cnt - 1 Do
      S := S + Chr(M^.LeafKeys[(M^.Ctr - 1) * CdxMaxKey + i]);
    End;
  CurrKeyStr := S;
  End;


{Numbers are stored so that they sort as bytes: a positive value has its top
 bit set, a negative one has every bit inverted.  Undo that, then read the
 8 bytes as a big endian IEEE double (or 4 bytes as an unsigned long).}
Function Cdx.CurrKeyNum: Double;
  Var
    B: Array[0..7] of Byte;
    i, KL: Word;
    D: Double;
    V: Int64;

  Begin
  CurrKeyNum := 0;
  If Not M^.Positioned Then
    Begin
    CdxError := 1020;
    Exit;
    End;
  KL := M^.KeyLen;
  If ((KL <> 8) and (KL <> 4)) Then
    Begin
    CdxError := 1050;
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
    CurrKeyNum := D;
    End
  Else
    Begin
    V := 0;
    For i := 0 to 3 Do
      V := (V Shl 8) Or B[i];
    CurrKeyNum := V;
    End;
  End;


End.
