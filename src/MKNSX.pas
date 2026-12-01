{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit MKNSX;
{$I MKB.Def}

{
     MKNSX - read only access to NSX index files (Six / Apollo, DBFNSX in Harbour)

     One NSX file holds up to 50 indexes ("tags"), each a B-tree of 1024 byte
     pages.  Like NTX (and unlike NDX, MDX and CDX) the branch pages hold real
     keys, so a walk visits a branch key between two of its children.  Every
     key carries its record number, so keys are always unique; equal keys are in
     record order.  Leaf keys are compressed (duplicate prefix, trailing fill,
     run length), and the prefix is taken from the key that comes before in
     index order, which may be a key of a branch page.

       Nsx.Init('PEOPLE');  Nsx.Open;              (file PEOPLE.NSX)
       Nsx.SelectTag(Nsx.FindTag('NAME'));
       Nsx.SeekFirst;
       While Nsx.NsxError = 0 Do
         Begin
         WriteLn(Nsx.CurrRecord, ' ', Nsx.CurrKeyStr);
         Nsx.SeekNext;                             (NsxError = 9999 at the end)
         End;

     Numeric and date keys are 8 byte doubles in the CDX form (NsxNumKey makes
     the bytes for a number, for FindKey); CurrKeyNum decodes them.  The key
     type comes from the tag header, so no SetKeyKind is needed.

     What is verified: every tag of num_nsx.nsx, made by Harbour 3.0.0 (numeric,
     integer, date, character and combined keys; 400 records, two levels), and
     the format as described in Harbour's hbrddnsx.h.  NOT verified: files made
     by Six itself, descending and unique tags (the flags are read, not acted
     on), the FOR condition (not read), files over 4 GB (signature 'I'), keys
     longer than 250 bytes.
}

Interface

Const
  NsxMaxTags = 50;
  NsxMaxLevel = 32;
  NsxPageBytes = 1024;
  NsxMaxLeafKeys = 400;
  NsxMaxKey = 250;

Type
  NsxPageType = Array[0..NsxPageBytes - 1] of Byte;
  NsxKeyType = Array[0..NsxMaxKey - 1] of Byte;

Type
  NsxTagRec = Record
    Name: String[12];
    HdrPage: LongInt;
    End;

Type
  NsxPathRec = Record
    Blk: LongInt;                   {page number, file offset div 1024}
    Idx: Word;                      {key (on the last level) or child (above it)}
    Ctx: NsxKeyType;                {the key before this page in index order}
    End;

Type
  NsxRecType = Record
    NsxName: String[128];
    FName: String[255];
    F: File;
    Opened: Boolean;
    FilePages: LongInt;
    NumTags: Word;
    Tags: Array[1..NsxMaxTags] of NsxTagRec;
    Cur: Word;                      {selected tag, 0 = none}
    Root: LongInt;
    KeyType: Char;                  {C N D L T}
    KeyLen: Word;
    Unique, Descend: Boolean;
    Expr, ForExpr: String[255];
    Trail: Byte;                    {fill byte of short keys}
    Height: Word;
    Path: Array[1..NsxMaxLevel] of NsxPathRec;
    Level: Word;                    {level of the key we are on}
    Positioned: Boolean;
    Pg: NsxPageType;
    IsLeaf: Boolean;                {of the page in Pg}
    LeafN: Word;
    LeafRec: Array[0..NsxMaxLeafKeys - 1] of LongInt;
    LeafKey: Array[0..NsxMaxLeafKeys - 1] of NsxKeyType;
    End;

{the 8 bytes of a numeric or date key, as a string}
Function NsxNumKey(V: Double): String;

Type
  Nsx = Object
    M: ^NsxRecType;
    NsxError: Word;
    Procedure Init(Nm: String);
    Procedure Done;
    Procedure Open;
    Function  NumTags: Word;
    Function  TagName(N: Word): String;
    Function  FindTag(Nm: String): Word;     {0 if there is no such tag}
    Procedure SelectTag(N: Word);
    Function  KeyExpr: String;
    Function  ForExpr: String;
    Function  KeyType: Char;                 {C character, N number, D date, L logical, T timestamp}
    Function  KeyLength: Word;
    Function  IsUnique: Boolean;
    Function  IsDescending: Boolean;
    Function  TreeHeight: Word;
    Procedure SeekFirst;
    Procedure SeekLast;
    Procedure SeekNext;                      {NsxError 9999 when there is none}
    Procedure SeekPrior;
    Procedure FindKey(KeyVal: String; Var RecNum: LongInt; Var ExactMatch: Boolean);
    Function  CurrRecord: LongInt;
    Function  CurrKeyStr: String;
    Function  CurrKeyNum: Double;            {for N and D keys}
    Procedure LoadLevel(L: Word);                          {internal}
    Procedure DecodeLeaf(L: Word);                         {internal}
    Function  BranchKeys: Word;                            {internal}
    Function  BranchOfs(I: Word): Word;                    {internal}
    Function  BranchChild(C: Word): LongInt;               {internal}
    Procedure DownLeft(Blk: LongInt; L: Word);             {internal}
    Procedure DownRight(Blk: LongInt; L: Word);            {internal}
    Procedure StepNext;                                    {internal}
    Procedure StepPrior;                                   {internal}
    Function  CmpKey(Var A; Var SK): Integer;              {internal}
    End;

Implementation

Uses MKFile;

Type
  PLong = ^LongInt;
  PWord = ^Word;
  PByteP = ^Byte;
  KeyBuf = Array[0..255] of Byte;

Function U32(Var B; Ofs: Word): LongInt;
  Begin
  U32 := PLong(PtrUInt(@B) + Ofs)^;
  End;

Function U16(Var B; Ofs: Word): Word;
  Begin
  U16 := PWord(PtrUInt(@B) + Ofs)^;
  End;

Function NsxFileName(Base: String): String;
  Begin
  If FileExist(Base + '.NSX') Then
    NsxFileName := Base + '.NSX'
  Else
    If FileExist(Base + '.nsx') Then
      NsxFileName := Base + '.nsx'
    Else
      NsxFileName := Base + '.NSX';
  End;

Function NsxNumKey(V: Double): String;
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
  NsxNumKey := S;
  End;


Procedure Nsx.Init(Nm: String);
  Begin
  New(M);
  FillChar(M^, SizeOf(M^), 0);
  M^.NsxName := Nm;
  NsxError := 0;
  End;


Procedure Nsx.Done;
  Begin
  NsxError := 0;
  If M^.Opened Then
    Begin
    Close(M^.F);
    NsxError := IoResult;
    End;
  Dispose(M);
  M := Nil;
  End;


Procedure Nsx.Open;
  Var
    H: NsxPageType;
    NumRead: Word;
    i, j, Base: Word;
    Nm: String;

  Begin
  NsxError := 0;
  M^.FName := NsxFileName(M^.NsxName);
  Assign(M^.F, M^.FName);
  NsxError := IoResult;
  If NsxError = 0 Then
    Begin
    FileMode := fmReadOnly + fmDenyNone;
    Reset(M^.F, NsxPageBytes);
    NsxError := IoResult;
    End;
  If NsxError <> 0 Then
    Exit;
  M^.FilePages := FileSize(M^.F);
  FillChar(H, SizeOf(H), 0);
  BlockRead(M^.F, H, 1, NumRead);
  NsxError := IoResult;
  If ((NsxError = 0) and (NumRead < 1)) Then
    NsxError := 1030;
  If NsxError = 0 Then
    Begin
    M^.NumTags := U16(H, 2);
    If ((H[0] <> Ord('i')) or (M^.NumTags > NsxMaxTags)) Then
      NsxError := 1040;
    End;
  If NsxError = 0 Then
    Begin
    For i := 1 to M^.NumTags Do
      Begin
      Base := 14 + (i - 1) * 16;
      Nm := '';
      j := 0;
      While (j < 12) and (H[Base + j] <> 0) Do
        Begin
        Nm := Nm + Chr(H[Base + j]);
        Inc(j);
        End;
      M^.Tags[i].Name := Nm;
      M^.Tags[i].HdrPage := U32(H, Base + 12);
      If (M^.Tags[i].HdrPage Mod NsxPageBytes <> 0) or (M^.Tags[i].HdrPage < NsxPageBytes) Then
        NsxError := 1040
      Else
        M^.Tags[i].HdrPage := M^.Tags[i].HdrPage Div NsxPageBytes;
      End;
    End;
  If NsxError = 0 Then
    M^.Opened := True
  Else
    Begin
    Close(M^.F);
    If IoResult <> 0 Then;
    End;
  End;


Function Nsx.NumTags: Word;
  Begin
  NumTags := M^.NumTags;
  End;

Function Nsx.TagName(N: Word): String;
  Begin
  If (N >= 1) and (N <= M^.NumTags) Then
    TagName := M^.Tags[N].Name
  Else
    TagName := '';
  End;

Function Nsx.FindTag(Nm: String): Word;
  Var
    i, r: Word;
    U: String;

  Begin
  r := 0;
  U := '';
  For i := 1 to Length(Nm) Do
    U := U + UpCase(Nm[i]);
  For i := 1 to M^.NumTags Do
    Begin
    Nm := '';
    For r := 1 to Length(M^.Tags[i].Name) Do
      Nm := Nm + UpCase(M^.Tags[i].Name[r]);
    If Nm = U Then
      Begin
      FindTag := i;
      Exit;
      End;
    End;
  FindTag := 0;
  End;


{decode the leaf on level L, which is in Pg; its first key is compressed against
 the key that comes before the page in index order (Path[L].Ctx)}
Procedure Nsx.DecodeLeaf(L: Word);
  Var
    n, rl, size, dup, dl, p, Used, i, k, o: Word;
    Prev: NsxKeyType;
    Rest: KeyBuf;
    Rn: LongInt;
    Raw: Boolean;
    x, cnt: Word;

  Begin
  n := U16(M^.Pg, 2);
  Used := U16(M^.Pg, 4);
  rl := M^.Pg[1];
  If (n > NsxMaxLeafKeys) or (rl < 1) or (rl > 4) or (Used > NsxPageBytes) or (Used < 6) Then
    Begin
    NsxError := 1150;
    Exit;
    End;
  Prev := M^.Path[L].Ctx;
  p := 6;
  i := 0;
  While i < n Do
    Begin
    If p + rl + 1 > Used Then
      Begin
      NsxError := 1150;
      Exit;
      End;
    Rn := 0;
    For k := rl - 1 downto 0 Do
      Rn := Rn * 256 + M^.Pg[p + k];
    size := M^.Pg[p + rl];
    If size = 0 Then
      size := 256;
    If (size < rl + 1) or (p + size > Used) Then
      Begin
      NsxError := 1150;
      Exit;
      End;
    If size > rl + 1 Then
      Begin
      dup := M^.Pg[p + rl + 1];
      dl := size - rl - 2;
      If dup > M^.KeyLen Then
        Begin
        NsxError := 1150;
        Exit;
        End;
      o := p + rl + 2;
      Raw := (dl = M^.KeyLen - dup);
      {rest of the key: raw, or run length decoded}
      cnt := 0;
      If Raw Then
        Begin
        x := 0;
        While x < dl Do
          Begin
          Rest[x] := M^.Pg[o + x];
          Inc(x);
          End;
        cnt := dl;
        End
      Else
        Begin
        x := 0;
        While x < dl Do
          Begin
          If M^.Pg[o + x] = $FF Then
            Begin
            If x + 1 >= dl Then
              Begin
              NsxError := 1150;
              Exit;
              End;
            If M^.Pg[o + x + 1] = 1 Then
              Begin
              If cnt >= 255 Then
                Begin
                NsxError := 1150;
                Exit;
                End;
              Rest[cnt] := $FF;
              Inc(cnt);
              Inc(x, 2);
              End
            Else
              Begin
              If (x + 2 >= dl) or (cnt + M^.Pg[o + x + 1] > 255) Then
                Begin
                NsxError := 1150;
                Exit;
                End;
              FillChar(Rest[cnt], M^.Pg[o + x + 1], M^.Pg[o + x + 2]);
              Inc(cnt, M^.Pg[o + x + 1]);
              Inc(x, 3);
              End;
            End
          Else
            Begin
            If cnt >= 255 Then
              Begin
              NsxError := 1150;
              Exit;
              End;
            Rest[cnt] := M^.Pg[o + x];
            Inc(cnt);
            Inc(x);
            End;
          End;
        End;
      If dup + cnt > M^.KeyLen Then
        Begin
        NsxError := 1150;
        Exit;
        End;
      x := 0;
      While x < cnt Do                          {cnt may be 0: no Word underflow}
        Begin
        Prev[dup + x] := Rest[x];
        Inc(x);
        End;
      For x := dup + cnt to M^.KeyLen - 1 Do
        Prev[x] := M^.Trail;
      End;
    M^.LeafRec[i] := Rn;
    M^.LeafKey[i] := Prev;
    Inc(p, size);
    Inc(i);
    End;
  M^.LeafN := n;
  End;


Procedure Nsx.LoadLevel(L: Word);
  Var
    NumRead: Word;

  Begin
  If ((M^.Path[L].Blk < 1) or (M^.Path[L].Blk >= M^.FilePages)) Then
    NsxError := 1150
  Else
    Begin
    Seek(M^.F, M^.Path[L].Blk);
    NsxError := IoResult;
    If NsxError = 0 Then
      Begin
      BlockRead(M^.F, M^.Pg, 1, NumRead);
      NsxError := IoResult;
      If ((NsxError = 0) and (NumRead <> 1)) Then
        NsxError := 1010;
      End;
    End;
  If NsxError <> 0 Then
    Exit;
  If M^.Pg[0] > 3 Then
    Begin
    NsxError := 1150;
    Exit;
    End;
  M^.IsLeaf := (M^.Pg[0] And 2) <> 0;
  M^.LeafN := 0;
  If M^.IsLeaf Then
    DecodeLeaf(L);
  End;


Function Nsx.BranchKeys: Word;
  Var
    N: Word;

  Begin
  N := U16(M^.Pg, 2);
  If 8 + LongInt(N) * (8 + M^.KeyLen) > NsxPageBytes Then
    Begin
    NsxError := 1150;
    N := 0;
    End;
  BranchKeys := N;
  End;


Function Nsx.BranchOfs(I: Word): Word;
  Begin
  BranchOfs := 8 + I * (8 + M^.KeyLen);
  End;


{child C of a branch page: 0 is the lower page, C > 0 the page of key C - 1}
Function Nsx.BranchChild(C: Word): LongInt;
  Var
    P: LongInt;

  Begin
  If C = 0 Then
    P := U32(M^.Pg, 4)
  Else
    P := U32(M^.Pg, BranchOfs(C - 1));
  If (P Mod NsxPageBytes <> 0) or (P < NsxPageBytes) Then
    Begin
    NsxError := 1150;
    P := 0;
    End
  Else
    P := P Div NsxPageBytes;
  BranchChild := P;
  End;


Procedure Nsx.DownLeft(Blk: LongInt; L: Word);
  Var
    C: LongInt;

  Begin
  M^.Positioned := False;
  While NsxError = 0 Do
    Begin
    If L > NsxMaxLevel Then
      Begin
      NsxError := 1150;
      Exit;
      End;
    M^.Path[L].Blk := Blk;
    M^.Path[L].Idx := 0;
    LoadLevel(L);
    If NsxError <> 0 Then
      Exit;
    M^.Level := L;
    If M^.IsLeaf Then
      Break;
    If BranchKeys = 0 Then
      Begin
      {a branch page without keys: only its lower page}
      End;
    C := BranchChild(0);
    If NsxError <> 0 Then
      Exit;
    M^.Path[L + 1].Ctx := M^.Path[L].Ctx;
    Blk := C;
    Inc(L);
    End;
  If NsxError = 0 Then
    M^.Positioned := True;
  End;


Procedure Nsx.DownRight(Blk: LongInt; L: Word);
  Var
    N: Word;
    C: LongInt;

  Begin
  M^.Positioned := False;
  While NsxError = 0 Do
    Begin
    If L > NsxMaxLevel Then
      Begin
      NsxError := 1150;
      Exit;
      End;
    M^.Path[L].Blk := Blk;
    LoadLevel(L);
    If NsxError <> 0 Then
      Exit;
    M^.Level := L;
    If M^.IsLeaf Then
      Begin
      If M^.LeafN > 0 Then
        M^.Path[L].Idx := M^.LeafN - 1
      Else
        M^.Path[L].Idx := 0;
      Break;
      End;
    N := BranchKeys;
    If NsxError <> 0 Then
      Exit;
    M^.Path[L].Idx := N;
    C := BranchChild(N);
    If NsxError <> 0 Then
      Exit;
    If N > 0 Then
      Move(M^.Pg[BranchOfs(N - 1) + 8], M^.Path[L + 1].Ctx, M^.KeyLen)
    Else
      M^.Path[L + 1].Ctx := M^.Path[L].Ctx;
    Blk := C;
    Inc(L);
    End;
  If NsxError = 0 Then
    M^.Positioned := True;
  End;


Procedure Nsx.SelectTag(N: Word);
  Var
    H: NsxPageType;
    NumRead: Word;
    i: Word;
    KT: Word;

  Begin
  NsxError := 0;
  If (N < 1) or (N > M^.NumTags) Then
    Begin
    NsxError := 1210;
    Exit;
    End;
  Seek(M^.F, M^.Tags[N].HdrPage);
  NsxError := IoResult;
  If NsxError = 0 Then
    Begin
    BlockRead(M^.F, H, 1, NumRead);
    NsxError := IoResult;
    If ((NsxError = 0) and (NumRead <> 1)) Then
      NsxError := 1010;
    End;
  If NsxError <> 0 Then
    Exit;
  KT := U16(H, 6);
  M^.KeyLen := U16(H, 8);
  M^.Unique := U16(H, 10) <> 0;
  M^.Descend := U16(H, 12) <> 0;
  M^.Root := U32(H, 2);
  If ((H[0] <> Ord('i')) or (M^.KeyLen < 1) or (M^.KeyLen > NsxMaxKey) or
      (M^.Root Mod NsxPageBytes <> 0) or (M^.Root < NsxPageBytes)) Then
    Begin
    NsxError := 1040;
    Exit;
    End;
  M^.Root := M^.Root Div NsxPageBytes;
  Case KT Of
    $0002, $0008: M^.KeyType := 'N';
    $0020: M^.KeyType := 'D';
    $0040: M^.KeyType := 'T';
    $0080: M^.KeyType := 'L';
    $0400: M^.KeyType := 'C';
  Else
    M^.KeyType := 'C';
  End;
  If (M^.KeyType = 'N') or (M^.KeyType = 'D') or (M^.KeyType = 'T') Then
    M^.Trail := 0
  Else
    M^.Trail := 32;
  M^.Expr := '';
  i := 14;
  While (i < 14 + 255) and (H[i] <> 0) Do
    Begin
    M^.Expr := M^.Expr + Chr(H[i]);
    Inc(i);
    End;
  M^.ForExpr := '';
  i := 270;
  While (i < 270 + 255) and (H[i] <> 0) Do
    Begin
    M^.ForExpr := M^.ForExpr + Chr(H[i]);
    Inc(i);
    End;
  M^.Cur := N;
  M^.Positioned := False;
  FillChar(M^.Path[1].Ctx, SizeOf(M^.Path[1].Ctx), 0);
  If M^.Root >= M^.FilePages Then
    Begin
    NsxError := 1150;
    Exit;
    End;
  DownLeft(M^.Root, 1);
  M^.Height := M^.Level;
  M^.Positioned := False;
  End;


Function Nsx.KeyExpr: String;
  Begin
  KeyExpr := M^.Expr;
  End;

Function Nsx.ForExpr: String;
  Begin
  ForExpr := M^.ForExpr;
  End;

Function Nsx.KeyType: Char;
  Begin
  KeyType := M^.KeyType;
  End;

Function Nsx.KeyLength: Word;
  Begin
  KeyLength := M^.KeyLen;
  End;

Function Nsx.IsUnique: Boolean;
  Begin
  IsUnique := M^.Unique;
  End;

Function Nsx.IsDescending: Boolean;
  Begin
  IsDescending := M^.Descend;
  End;

Function Nsx.TreeHeight: Word;
  Begin
  TreeHeight := M^.Height;
  End;


{move to the next key in index order, which may be on an empty leaf}
Procedure Nsx.StepNext;
  Var
    L, N: Word;
    C: LongInt;

  Begin
  L := M^.Level;
  LoadLevel(L);
  If NsxError <> 0 Then
    Exit;
  If Not M^.IsLeaf Then
    Begin
    {on a branch key: continue under the child to its right}
    N := BranchKeys;
    Inc(M^.Path[L].Idx);
    C := BranchChild(M^.Path[L].Idx);
    If NsxError <> 0 Then
      Exit;
    Move(M^.Pg[BranchOfs(M^.Path[L].Idx - 1) + 8], M^.Path[L + 1].Ctx, M^.KeyLen);
    DownLeft(C, L + 1);
    Exit;
    End;
  If M^.Path[L].Idx + 1 < M^.LeafN Then
    Begin
    Inc(M^.Path[L].Idx);
    Exit;
    End;
  While L > 1 Do
    Begin
    Dec(L);
    LoadLevel(L);
    If NsxError <> 0 Then
      Exit;
    N := BranchKeys;
    If NsxError <> 0 Then
      Exit;
    If M^.Path[L].Idx < N Then
      Begin
      M^.Level := L;
      Exit;
      End;
    End;
  NsxError := 9999;
  End;


Procedure Nsx.StepPrior;
  Var
    L: Word;
    C: LongInt;

  Begin
  L := M^.Level;
  LoadLevel(L);
  If NsxError <> 0 Then
    Exit;
  If Not M^.IsLeaf Then
    Begin
    C := BranchChild(M^.Path[L].Idx);
    If NsxError <> 0 Then
      Exit;
    If M^.Path[L].Idx > 0 Then
      Move(M^.Pg[BranchOfs(M^.Path[L].Idx - 1) + 8], M^.Path[L + 1].Ctx, M^.KeyLen)
    Else
      M^.Path[L + 1].Ctx := M^.Path[L].Ctx;
    DownRight(C, L + 1);
    Exit;
    End;
  If M^.Path[L].Idx > 0 Then
    Begin
    Dec(M^.Path[L].Idx);
    Exit;
    End;
  While L > 1 Do
    Begin
    Dec(L);
    If M^.Path[L].Idx > 0 Then
      Begin
      Dec(M^.Path[L].Idx);
      M^.Level := L;
      LoadLevel(L);
      Exit;
      End;
    End;
  NsxError := 9999;
  End;


Procedure Nsx.SeekFirst;
  Begin
  NsxError := 0;
  M^.Positioned := False;
  If M^.Cur = 0 Then
    Begin
    NsxError := 1140;
    Exit;
    End;
  FillChar(M^.Path[1].Ctx, SizeOf(M^.Path[1].Ctx), 0);
  DownLeft(M^.Root, 1);
  {leaves without keys are skipped}
  While (NsxError = 0) and M^.IsLeaf and (M^.LeafN = 0) Do
    StepNext;
  If NsxError = 9999 Then
    M^.Positioned := False;
  End;


Procedure Nsx.SeekLast;
  Begin
  NsxError := 0;
  M^.Positioned := False;
  If M^.Cur = 0 Then
    Begin
    NsxError := 1140;
    Exit;
    End;
  FillChar(M^.Path[1].Ctx, SizeOf(M^.Path[1].Ctx), 0);
  DownRight(M^.Root, 1);
  While (NsxError = 0) and M^.IsLeaf and (M^.LeafN = 0) Do
    StepPrior;
  If NsxError = 9999 Then
    M^.Positioned := False;
  End;


Procedure Nsx.SeekNext;
  Begin
  NsxError := 0;
  If Not M^.Positioned Then
    Begin
    NsxError := 1140;
    Exit;
    End;
  StepNext;
  While (NsxError = 0) and M^.IsLeaf and (M^.LeafN = 0) Do
    StepNext;
  If NsxError = 9999 Then
    Begin
    {stay on the last key}
    M^.Positioned := False;
    SeekLast;
    NsxError := 9999;
    End;
  End;


Procedure Nsx.SeekPrior;
  Begin
  NsxError := 0;
  If Not M^.Positioned Then
    Begin
    NsxError := 1140;
    Exit;
    End;
  StepPrior;
  While (NsxError = 0) and M^.IsLeaf and (M^.LeafN = 0) Do
    StepPrior;
  If NsxError = 9999 Then
    Begin
    M^.Positioned := False;
    SeekFirst;
    NsxError := 9999;
    End;
  End;


{compare a stored key with the search key over the key length}
Function Nsx.CmpKey(Var A; Var SK): Integer;
  Var
    d: Word;
    X, Y: Byte;

  Begin
  CmpKey := 0;
  d := 0;
  While d < M^.KeyLen Do
    Begin
    X := PByteP(PtrUInt(@A) + d)^;
    Y := PByteP(PtrUInt(@SK) + d)^;
    If X <> Y Then
      Begin
      If X < Y Then
        CmpKey := -1
      Else
        CmpKey := 1;
      Exit;
      End;
    Inc(d);
    End;
  End;


{first key that is >= the search key (padded with the fill byte); ExactMatch when equal}
Procedure Nsx.FindKey(KeyVal: String; Var RecNum: LongInt; Var ExactMatch: Boolean);
  Var
    SK: KeyBuf;
    i, L, N, Lo: Word;
    Blk, C: LongInt;
    CandLevel: Word;
    Cand: Array[1..NsxMaxLevel] of NsxPathRec;

  Begin
  NsxError := 0;
  RecNum := 0;
  ExactMatch := False;
  M^.Positioned := False;
  If M^.Cur = 0 Then
    Begin
    NsxError := 1140;
    Exit;
    End;
  FillChar(SK, SizeOf(SK), M^.Trail);
  For i := 1 to Length(KeyVal) Do
    If i <= M^.KeyLen Then
      SK[i - 1] := Ord(KeyVal[i]);
  FillChar(M^.Path[1].Ctx, SizeOf(M^.Path[1].Ctx), 0);
  Blk := M^.Root;
  L := 1;
  CandLevel := 0;
  While NsxError = 0 Do
    Begin
    If L > NsxMaxLevel Then
      Begin
      NsxError := 1150;
      Break;
      End;
    M^.Path[L].Blk := Blk;
    LoadLevel(L);
    If NsxError <> 0 Then
      Break;
    If M^.IsLeaf Then
      Begin
      Lo := 0;
      While (Lo < M^.LeafN) and (CmpKey(M^.LeafKey[Lo], SK) < 0) Do
        Inc(Lo);
      M^.Path[L].Idx := Lo;
      If Lo < M^.LeafN Then
        Begin
        CandLevel := L;
        Move(M^.Path, Cand, SizeOf(Cand));
        End;
      Break;
      End;
    N := BranchKeys;
    If NsxError <> 0 Then
      Break;
    Lo := 0;
    While (Lo < N) and (CmpKey(M^.Pg[BranchOfs(Lo) + 8], SK) < 0) Do
      Inc(Lo);
    M^.Path[L].Idx := Lo;
    If Lo < N Then
      Begin
      CandLevel := L;
      Move(M^.Path, Cand, SizeOf(Cand));
      End;
    C := BranchChild(Lo);
    If NsxError <> 0 Then
      Break;
    If Lo > 0 Then
      Move(M^.Pg[BranchOfs(Lo - 1) + 8], M^.Path[L + 1].Ctx, M^.KeyLen)
    Else
      M^.Path[L + 1].Ctx := M^.Path[L].Ctx;
    Blk := C;
    Inc(L);
    End;
  If NsxError <> 0 Then
    Exit;
  If CandLevel = 0 Then
    Begin
    NsxError := 9999;                       {every key is smaller}
    Exit;
    End;
  Move(Cand, M^.Path, SizeOf(Cand));
  M^.Level := CandLevel;
  LoadLevel(CandLevel);
  If NsxError <> 0 Then
    Exit;
  M^.Positioned := True;
  RecNum := CurrRecord;
  If M^.IsLeaf Then
    ExactMatch := CmpKey(M^.LeafKey[M^.Path[CandLevel].Idx], SK) = 0
  Else
    ExactMatch := CmpKey(M^.Pg[BranchOfs(M^.Path[CandLevel].Idx) + 8], SK) = 0;
  End;


Function Nsx.CurrRecord: LongInt;
  Begin
  If Not M^.Positioned Then
    Begin
    NsxError := 1140;
    CurrRecord := 0;
    End
  Else
    If M^.IsLeaf Then
      CurrRecord := M^.LeafRec[M^.Path[M^.Level].Idx]
    Else
      CurrRecord := U32(M^.Pg, BranchOfs(M^.Path[M^.Level].Idx) + 4);
  End;


Function Nsx.CurrKeyStr: String;
  Var
    S: String;
    i: Word;
    P: PByteP;

  Begin
  S := '';
  If Not M^.Positioned Then
    NsxError := 1140
  Else
    Begin
    If M^.IsLeaf Then
      P := @M^.LeafKey[M^.Path[M^.Level].Idx]
    Else
      P := @M^.Pg[BranchOfs(M^.Path[M^.Level].Idx) + 8];
    For i := 0 to M^.KeyLen - 1 Do
      S := S + Chr(PByteP(PtrUInt(P) + i)^);
    End;
  CurrKeyStr := S;
  End;


Function Nsx.CurrKeyNum: Double;
  Var
    S: String;
    B: Array[0..7] of Byte;
    i: Word;
    T: Byte;
    V: Double;

  Begin
  S := CurrKeyStr;
  CurrKeyNum := 0;
  If (Length(S) < 8) or (NsxError <> 0) Then
    Exit;
  For i := 0 to 7 Do
    B[i] := Ord(S[i + 1]);
  If (B[0] And $80) <> 0 Then
    B[0] := B[0] And $7F
  Else
    For i := 0 to 7 Do
      B[i] := Not B[i];
  For i := 0 to 3 Do
    Begin
    T := B[i];
    B[i] := B[7 - i];
    B[7 - i] := T;
    End;
  Move(B, V, 8);
  CurrKeyNum := V;
  End;

End.
