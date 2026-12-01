{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit MKNSX;
{$I MKB.Def}

{
     MKNSX - access to NSX index files (Six / Apollo, DBFNSX in Harbour): reading, and
     adding or removing single keys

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

     Changing an index: open it with OpenUpdate, select the tag, then

       Nsx.InsertKey('SMITH', 17);   Nsx.DeleteKey('SMITH', 17);
       Nsx.InsertNumKey(12.5, 17);   Nsx.DeleteNumKey(12.5, 17);

     The key and the record number name one entry.  For a numeric or date tag use
     the Num calls (the key must be 8 bytes).  This is a B-tree with keys in the
     branch pages: a leaf that no longer fits splits around its middle key, which
     moves up; deleting a key of a branch page puts the key before it in its
     place (the leaf that follows is packed again, because it is compressed
     against that key); a page that runs empty takes a key from its neighbour or
     is joined with it, and a root left without keys is replaced by its child.
     Pages that go out of use stay in the file unreferenced (the free list is
     not kept: write the index again with MKNSXW to reclaim them).  Unique and
     descending tags are refused (1050); the FOR condition is the caller's.
     Errors: 1090 not opened for update, 1112 the key and record are already
     there, 1110 not there.  Checked with tests/nsxcheck.py and by reading back;
     NOT checked: that Six opens the files.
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
    Writable: Boolean;              {opened with OpenUpdate}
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
    Procedure OpenUpdate;                    {open for reading and changing, see InsertKey}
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
    Procedure InsertKey(KeyVal: String; RecNum: LongInt);   {add one key to the selected tag}
    Procedure InsertNumKey(V: Double; RecNum: LongInt);     {numeric and date tags}
    Procedure DeleteKey(KeyVal: String; RecNum: LongInt);   {remove one key}
    Procedure DeleteNumKey(V: Double; RecNum: LongInt);
    Procedure ModifyKey(Ins: Boolean; Var Key; Rec: LongInt);   {internal}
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


Procedure Nsx.OpenUpdate;
  Begin
  M^.Writable := True;
  Open;
  If NsxError <> 0 Then
    M^.Writable := False;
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
    If M^.Writable Then
      FileMode := fmReadWrite + fmDenyNone
    Else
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


{ ---- changing an index ---------------------------------------------------- }

Const
  NodeMax = 340;                               {most keys a leaf page can hold}
  BranchMax = 112;                             {most keys a branch page can hold}

Type
  KeyBytes = Array[0..249] of Byte;
  Page1024 = Array[0..1023] of Byte;
  NsxNode = Record
    Leaf: Boolean;
    N: Word;
    Ch: Array[0..BranchMax + 1] of LongInt;    {branch: child pages as byte offsets}
    Rc: Array[0..NodeMax] of LongInt;
    Ky: Array[0..NodeMax] of KeyBytes;
    End;
  PNode = ^NsxNode;
  ChPath = Record
    Pg: LongInt;                               {page number of the node}
    Idx: Word;                                 {the child taken}
    CCtx: KeyBytes;                            {the key before that child, in index order}
    CHave: Boolean;                            {False: the child starts the index}
    End;

Procedure PutL(Var B; Ofs: Word; V: LongInt);
  Begin
  PLong(PtrUInt(@B) + Ofs)^ := V;
  End;

Procedure PutW(Var B; Ofs: Word; V: Word);
  Begin
  PWord(PtrUInt(@B) + Ofs)^ := V;
  End;


Procedure Nsx.InsertKey(KeyVal: String; RecNum: LongInt);
  Var
    K: KeyBuf;
    i: Word;

  Begin
  NsxError := 0;
  If Not M^.Opened Then
    Begin
    NsxError := 1210;
    Exit;
    End;
  If M^.Cur = 0 Then
    Begin
    NsxError := 1140;
    Exit;
    End;
  FillChar(K, SizeOf(K), M^.Trail);
  For i := 1 to Length(KeyVal) Do
    If i <= M^.KeyLen Then
      K[i - 1] := Ord(KeyVal[i]);
  ModifyKey(True, K, RecNum);
  End;

Procedure Nsx.DeleteKey(KeyVal: String; RecNum: LongInt);
  Var
    K: KeyBuf;
    i: Word;

  Begin
  NsxError := 0;
  If Not M^.Opened Then
    Begin
    NsxError := 1210;
    Exit;
    End;
  If M^.Cur = 0 Then
    Begin
    NsxError := 1140;
    Exit;
    End;
  FillChar(K, SizeOf(K), M^.Trail);
  For i := 1 to Length(KeyVal) Do
    If i <= M^.KeyLen Then
      K[i - 1] := Ord(KeyVal[i]);
  ModifyKey(False, K, RecNum);
  End;

Procedure Nsx.InsertNumKey(V: Double; RecNum: LongInt);
  Begin
  If M^.Opened and (M^.Cur <> 0) and (M^.KeyLen <> 8) Then
    NsxError := 1050
  Else
    InsertKey(NsxNumKey(V), RecNum);
  End;

Procedure Nsx.DeleteNumKey(V: Double; RecNum: LongInt);
  Begin
  If M^.Opened and (M^.Cur <> 0) and (M^.KeyLen <> 8) Then
    NsxError := 1050
  Else
    DeleteKey(NsxNumKey(V), RecNum);
  End;


{Add (Ins) or remove one entry of the selected tag.  Key holds KeyLen bytes.}
Procedure Nsx.ModifyKey(Ins: Boolean; Var Key; Rec: LongInt);
  Var
    KL, CbN: Word;
    Trail: Byte;
    Path: Array[1..NsxMaxLevel] of ChPath;
    Depth: Word;
    Cur, Sib, Par: PNode;
    CurPg, SibPg, ParPg, FoundPg: LongInt;
    FoundIdx, i: Word;
    Found: Boolean;
    ZeroCtx: KeyBytes;
    CurCtx: KeyBytes;
    CurHave: Boolean;
    PredK: KeyBytes;
    PredR: LongInt;
    EntBuf: Array[0..299] of Byte;

  Function CmpKR(Var A; RA: LongInt; Var B; RB: LongInt): Integer;
    Var
      d: Word;
      X, Y: Byte;

    Begin
    CmpKR := 0;
    d := 0;
    While d < KL Do
      Begin
      X := PByteP(PtrUInt(@A) + d)^;
      Y := PByteP(PtrUInt(@B) + d)^;
      If X <> Y Then
        Begin
        If X < Y Then
          CmpKR := -1
        Else
          CmpKR := 1;
        Exit;
        End;
      Inc(d);
      End;
    If RA < RB Then
      CmpKR := -1
    Else
      If RA > RB Then
        CmpKR := 1;
    End;

  {leaf entry of key K (record R) compressed against Prev (Nil: the first key of the index);
   returns its size, the bytes are in EntBuf}
  Function EncEntry(Var K; R: LongInt; Prev: PByteP; RL: Word): Word;
    Var
      Kp: PByteP;
      Dup, E, Sz, i2, Run, Cl, Chunk: Word;
      Same: Boolean;
      C: Byte;
      Comp: Array[0..599] of Byte;

    Begin
    Kp := @K;
    FillChar(EntBuf, SizeOf(EntBuf), 0);
    For i2 := 0 to RL - 1 Do
      EntBuf[i2] := (R Shr (8 * i2)) And $FF;
    Dup := 0;
    If Prev <> Nil Then
      While (Dup < KL) and (PByteP(PtrUInt(Kp) + Dup)^ = PByteP(PtrUInt(Prev) + Dup)^) Do
        Inc(Dup);
    Same := (Prev <> Nil) and (Dup = KL);
    If Same Then
      Begin
      EntBuf[RL] := RL + 1;
      EncEntry := RL + 1;
      Exit;
      End;
    E := KL;
    While (E > Dup) and (PByteP(PtrUInt(Kp) + E - 1)^ = Trail) Do
      Dec(E);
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
      Move(PByteP(PtrUInt(Kp) + Dup)^, EntBuf[RL + 2], KL - Dup);
      Cl := KL - Dup;
      End
    Else
      Move(Comp, EntBuf[RL + 2], Cl);
    Sz := RL + 2 + Cl;
    If Sz = 256 Then
      EntBuf[RL] := 0
    Else
      EntBuf[RL] := Sz;
    EntBuf[RL + 1] := Dup;
    EncEntry := Sz;
    End;

  {pack leaf keys First..Last of Nd into Buf, the first one compressed against Ctx (Have);
   False if they do not fit one page}
  Function EncSlice(Var Nd: NsxNode; First, Last: LongInt; Var Ctx: KeyBytes; Have: Boolean;
                    IsRoot: Boolean; Var Buf: Page1024): Boolean;
    Var
      RL, Used, Sz, Cnt: Word;
      MaxRec: LongInt;
      j2: LongInt;
      Prev: PByteP;

    Begin
    EncSlice := False;
    MaxRec := 0;
    For j2 := First to Last Do
      If Nd.Rc[j2] > MaxRec Then
        MaxRec := Nd.Rc[j2];
    If MaxRec > 16777215 Then
      RL := 4
    Else
      If MaxRec > 65535 Then
        RL := 3
      Else
        RL := 2;
    FillChar(Buf, SizeOf(Buf), 0);
    Used := 6;
    Cnt := 0;
    For j2 := First to Last Do
      Begin
      If j2 = First Then
        Begin
        If Have Then
          Prev := @Ctx
        Else
          Prev := Nil;
        End
      Else
        Prev := @Nd.Ky[j2 - 1];
      Sz := EncEntry(Nd.Ky[j2], Nd.Rc[j2], Prev, RL);
      If Used + Sz > 1024 Then
        Exit;
      Move(EntBuf, Buf[Used], Sz);
      Inc(Used, Sz);
      Inc(Cnt);
      End;
    Buf[0] := 2;
    If IsRoot Then
      Buf[0] := 3;
    Buf[1] := RL;
    PutW(Buf, 2, Cnt);
    PutW(Buf, 4, Used);
    EncSlice := True;
    End;

  Procedure LoadNode(PgNo: LongInt; Nd: PNode; Var Ctx: KeyBytes);
    Var
      Buf: Page1024;
      NumRead, n, rl, size, dup, dl, p, o, Used, k: Word;
      Prev: KeyBytes;
      Rest: KeyBuf;
      cnt, x: Word;
      Rn: LongInt;
      Raw: Boolean;
      ii: LongInt;

    Begin
    If NsxError <> 0 Then
      Exit;
    If (PgNo < 1) or (PgNo >= M^.FilePages) Then
      Begin
      NsxError := 1150;
      Exit;
      End;
    Seek(M^.F, PgNo);
    NsxError := IoResult;
    If NsxError = 0 Then
      Begin
      BlockRead(M^.F, Buf, 1, NumRead);
      NsxError := IoResult;
      If (NsxError = 0) and (NumRead <> 1) Then
        NsxError := 1010;
      End;
    If NsxError <> 0 Then
      Exit;
    If Buf[0] > 3 Then
      Begin
      NsxError := 1150;
      Exit;
      End;
    Nd^.Leaf := (Buf[0] And 2) <> 0;
    n := U16(Buf, 2);
    If Not Nd^.Leaf Then
      Begin
      If (n > CbN) Then
        Begin
        NsxError := 1150;
        Exit;
        End;
      Nd^.N := n;
      Nd^.Ch[0] := U32(Buf, 4);
      For ii := 0 to LongInt(n) - 1 Do
        Begin
        o := 8 + ii * (8 + KL);
        Nd^.Ch[ii + 1] := U32(Buf, o);
        Nd^.Rc[ii] := U32(Buf, o + 4);
        FillChar(Nd^.Ky[ii], SizeOf(KeyBytes), 0);
        Move(Buf[o + 8], Nd^.Ky[ii], KL);
        End;
      Exit;
      End;
    Used := U16(Buf, 4);
    rl := Buf[1];
    If (n > NodeMax) or (rl < 1) or (rl > 4) or (Used > 1024) or (Used < 6) Then
      Begin
      NsxError := 1150;
      Exit;
      End;
    Prev := Ctx;
    p := 6;
    For ii := 0 to LongInt(n) - 1 Do
      Begin
      If p + rl + 1 > Used Then
        Begin
        NsxError := 1150;
        Exit;
        End;
      Rn := 0;
      For k := rl downto 1 Do
        Rn := Rn * 256 + Buf[p + k - 1];
      size := Buf[p + rl];
      If size = 0 Then
        size := 256;
      If (size < rl + 1) or (p + size > Used) Then
        Begin
        NsxError := 1150;
        Exit;
        End;
      If size > rl + 1 Then
        Begin
        dup := Buf[p + rl + 1];
        dl := size - rl - 2;
        If dup > KL Then
          Begin
          NsxError := 1150;
          Exit;
          End;
        o := p + rl + 2;
        Raw := (dl = KL - dup);
        cnt := 0;
        If Raw Then
          Begin
          For x := 1 to dl Do
            Rest[x - 1] := Buf[o + x - 1];
          cnt := dl;
          End
        Else
          Begin
          x := 0;
          While x < dl Do
            Begin
            If Buf[o + x] = $FF Then
              Begin
              If x + 1 >= dl Then
                Begin
                NsxError := 1150;
                Exit;
                End;
              If Buf[o + x + 1] = 1 Then
                Begin
                Rest[cnt] := $FF;
                Inc(cnt);
                Inc(x, 2);
                End
              Else
                Begin
                If (x + 2 >= dl) or (cnt + Buf[o + x + 1] > 255) Then
                  Begin
                  NsxError := 1150;
                  Exit;
                  End;
                FillChar(Rest[cnt], Buf[o + x + 1], Buf[o + x + 2]);
                Inc(cnt, Buf[o + x + 1]);
                Inc(x, 3);
                End;
              End
            Else
              Begin
              Rest[cnt] := Buf[o + x];
              Inc(cnt);
              Inc(x);
              End;
            End;
          End;
        If dup + cnt > KL Then
          Begin
          NsxError := 1150;
          Exit;
          End;
        For x := 1 to cnt Do
          Prev[dup + x - 1] := Rest[x - 1];
        For x := dup + cnt to KL - 1 Do
          Prev[x] := Trail;
        End;
      Nd^.Rc[ii] := Rn;
      Nd^.Ky[ii] := Prev;
      Inc(p, size);
      End;
    Nd^.N := n;
    End;

  {write a node to page PgNo; a leaf is compressed against Ctx (Have)}
  Procedure SaveNode(PgNo: LongInt; Nd: PNode; Var Ctx: KeyBytes; Have: Boolean; IsRoot: Boolean);
    Var
      Buf: Page1024;
      ii: LongInt;
      o: Word;

    Begin
    If NsxError <> 0 Then
      Exit;
    If Nd^.Leaf Then
      Begin
      If Not EncSlice(Nd^, 0, LongInt(Nd^.N) - 1, Ctx, Have, IsRoot, Buf) Then
        Begin
        NsxError := 1160;
        Exit;
        End;
      End
    Else
      Begin
      FillChar(Buf, SizeOf(Buf), 0);
      Buf[0] := 0;
      If IsRoot Then
        Buf[0] := 1;
      Buf[1] := 4;
      PutW(Buf, 2, Nd^.N);
      PutL(Buf, 4, Nd^.Ch[0]);
      For ii := 0 to LongInt(Nd^.N) - 1 Do
        Begin
        o := 8 + ii * (8 + KL);
        PutL(Buf, o, Nd^.Ch[ii + 1]);
        PutL(Buf, o + 4, Nd^.Rc[ii]);
        Move(Nd^.Ky[ii], Buf[o + 8], KL);
        End;
      End;
    Seek(M^.F, PgNo);
    NsxError := IoResult;
    If NsxError = 0 Then
      Begin
      BlockWrite(M^.F, Buf, 1);
      NsxError := IoResult;
      End;
    End;

  Procedure SetFileSize;
    Var
      H: Page1024;
      NumRead: Word;

    Begin
    If NsxError <> 0 Then
      Exit;
    Seek(M^.F, 0);
    BlockRead(M^.F, H, 1, NumRead);
    NsxError := IoResult;
    If NsxError = 0 Then
      Begin
      PutL(H, 10, M^.FilePages * 1024);
      Seek(M^.F, 0);
      BlockWrite(M^.F, H, 1);
      NsxError := IoResult;
      End;
    End;

  {a new page at the end of the file; returns its number}
  Function NewPage(Nd: PNode; Var Ctx: KeyBytes; Have: Boolean; IsRoot: Boolean): LongInt;
    Begin
    NewPage := M^.FilePages;
    SaveNode(M^.FilePages, Nd, Ctx, Have, IsRoot);
    If NsxError = 0 Then
      Begin
      Inc(M^.FilePages);
      SetFileSize;
      End;
    End;

  Procedure SetRoot(PgNo: LongInt);
    Var
      H: Page1024;
      NumRead: Word;

    Begin
    If NsxError <> 0 Then
      Exit;
    Seek(M^.F, M^.Tags[M^.Cur].HdrPage);
    BlockRead(M^.F, H, 1, NumRead);
    NsxError := IoResult;
    If NsxError = 0 Then
      Begin
      PutL(H, 2, PgNo * 1024);
      Seek(M^.F, M^.Tags[M^.Cur].HdrPage);
      BlockWrite(M^.F, H, 1);
      NsxError := IoResult;
      End;
    If NsxError = 0 Then
      Begin
      M^.Root := PgNo;
      FillChar(M^.Path[1].Ctx, SizeOf(M^.Path[1].Ctx), 0);
      DownLeft(PgNo, 1);                       {the tree height changed}
      M^.Height := M^.Level;
      M^.Positioned := False;
      End;
    End;

  {open a gap for key At (and the child after it, in a branch)}
  Procedure OpenGap(Nd: PNode; At: Word);
    Var
      k: LongInt;

    Begin
    If Not Nd^.Leaf Then
      Begin
      For k := LongInt(Nd^.N) downto LongInt(At) + 1 Do
        Nd^.Ch[k + 1] := Nd^.Ch[k];
      Nd^.Ch[At + 1] := Nd^.Ch[At];
      End;
    For k := LongInt(Nd^.N) - 1 downto LongInt(At) Do
      Begin
      Nd^.Rc[k + 1] := Nd^.Rc[k];
      Nd^.Ky[k + 1] := Nd^.Ky[k];
      End;
    Inc(Nd^.N);
    End;

  {remove key At and, in a branch, the child to its right (ChildRight) or to its left}
  Procedure CloseGap(Nd: PNode; At: Word; ChildRight: Boolean);
    Var
      k: LongInt;

    Begin
    If Not Nd^.Leaf Then
      Begin
      If ChildRight Then
        For k := LongInt(At) + 1 to LongInt(Nd^.N) - 1 Do
          Nd^.Ch[k] := Nd^.Ch[k + 1]
      Else
        For k := LongInt(At) to LongInt(Nd^.N) - 1 Do
          Nd^.Ch[k] := Nd^.Ch[k + 1];
      End;
    For k := LongInt(At) to LongInt(Nd^.N) - 2 Do
      Begin
      Nd^.Rc[k] := Nd^.Rc[k + 1];
      Nd^.Ky[k] := Nd^.Ky[k + 1];
      End;
    Dec(Nd^.N);
    End;

  {the key before child Ci of branch Pn, which itself follows PCtx (PHave)}
  Procedure ChildCtx(Pn: PNode; Ci: Word; Var PCtx: KeyBytes; PHave: Boolean;
                     Var Out: KeyBytes; Var OutHave: Boolean);
    Begin
    If Ci > 0 Then
      Begin
      Out := Pn^.Ky[Ci - 1];
      OutHave := True;
      End
    Else
      Begin
      Out := PCtx;
      OutHave := PHave;
      End;
    End;

  {what the node at the end of the path follows}
  Procedure CtxOfCur(Var Out: KeyBytes; Var OutHave: Boolean);
    Begin
    If Depth = 0 Then
      Begin
      Out := ZeroCtx;
      OutHave := False;
      End
    Else
      Begin
      Out := Path[Depth].CCtx;
      OutHave := Path[Depth].CHave;
      End;
    End;

  {what the node one above the end of the path follows (Depth >= 1)}
  Procedure CtxOfPar(Var Out: KeyBytes; Var OutHave: Boolean);
    Begin
    If Depth <= 1 Then
      Begin
      Out := ZeroCtx;
      OutHave := False;
      End
    Else
      Begin
      Out := Path[Depth - 1].CCtx;
      OutHave := Path[Depth - 1].CHave;
      End;
    End;

  {Cur (page CurPg, at the end of the path) has been changed: write it, splitting a full page
   and joining or refilling an emptied one, and carry the change up as far as it goes}
  Procedure Settle;
    Var
      Ctx, PCtx, SCtx, C2: KeyBytes;
      Have, PHave, SHave, C2Have: Boolean;
      Fit, Done2: Boolean;
      Mid, n2, tries, pi: Word;
      Tst: Page1024;
      NewRt: PNode;
      NewPg: LongInt;
      j: LongInt;
      SepK: KeyBytes;
      SepR: LongInt;
      Ok: Boolean;
      IsRt: Boolean;

    Begin
    Done2 := False;
    While (Not Done2) and (NsxError = 0) Do
      Begin
      CtxOfCur(Ctx, Have);
      IsRt := (Depth = 0);
      If Cur^.Leaf Then
        Fit := EncSlice(Cur^, 0, LongInt(Cur^.N) - 1, Ctx, Have, IsRt, Tst)
      Else
        Fit := (Cur^.N <= CbN);
      If Fit and ((Cur^.N > 0) or IsRt) Then
        Begin
        If (Not Cur^.Leaf) and IsRt and (Cur^.N = 0) Then
          Begin
          {an empty branch root: its only child becomes the root}
          NewPg := Cur^.Ch[0] Div 1024;
          LoadNode(NewPg, Sib, ZeroCtx);
          SaveNode(NewPg, Sib, ZeroCtx, False, True);
          SetRoot(NewPg);
          End
        Else
          SaveNode(CurPg, Cur, Ctx, Have, IsRt);
        Done2 := True;
        End
      Else
        If Not Fit Then
          Begin
          {too much for a page: split it, the middle key goes up}
          If Cur^.Leaf Then
            Begin
            Mid := Cur^.N Div 2;
            tries := 0;
            Ok := False;
            While (tries <= Cur^.N * 2) and Not Ok Do
              Begin
              If (Mid >= 1) and (Mid < Cur^.N) Then
                Ok := EncSlice(Cur^, 0, Mid - 1, Ctx, Have, False, Tst) and
                      EncSlice(Cur^, Mid + 1, LongInt(Cur^.N) - 1, Cur^.Ky[Mid], True, False, Tst);
              If Not Ok Then
                Begin
                Inc(tries);
                If Odd(tries) Then
                  Mid := Cur^.N Div 2 + (tries + 1) Div 2
                Else
                  Mid := Cur^.N Div 2 - tries Div 2;
                End;
              End;
            If Not Ok Then
              Begin
              NsxError := 1160;
              Break;
              End;
            End
          Else
            Mid := Cur^.N Div 2;
          SepK := Cur^.Ky[Mid];
          SepR := Cur^.Rc[Mid];
          Sib^.Leaf := Cur^.Leaf;
          Sib^.N := Cur^.N - Mid - 1;
          For j := 0 to LongInt(Sib^.N) - 1 Do
            Begin
            Sib^.Ky[j] := Cur^.Ky[Mid + 1 + j];
            Sib^.Rc[j] := Cur^.Rc[Mid + 1 + j];
            End;
          If Not Cur^.Leaf Then
            For j := 0 to LongInt(Sib^.N) Do
              Sib^.Ch[j] := Cur^.Ch[Mid + 1 + j];
          Cur^.N := Mid;
          SaveNode(CurPg, Cur, Ctx, Have, False);
          NewPg := NewPage(Sib, SepK, True, False);
          If NsxError <> 0 Then
            Break;
          If Depth = 0 Then
            Begin
            New(NewRt);
            FillChar(NewRt^, SizeOf(NewRt^), 0);
            NewRt^.Leaf := False;
            NewRt^.N := 1;
            NewRt^.Ky[0] := SepK;
            NewRt^.Rc[0] := SepR;
            NewRt^.Ch[0] := CurPg * 1024;
            NewRt^.Ch[1] := NewPg * 1024;
            SetRoot(NewPage(NewRt, ZeroCtx, False, True));
            Dispose(NewRt);
            Done2 := True;
            End
          Else
            Begin
            ParPg := Path[Depth].Pg;
            pi := Path[Depth].Idx;
            LoadNode(ParPg, Par, ZeroCtx);
            Dec(Depth);
            OpenGap(Par, pi);
            Par^.Ky[pi] := SepK;
            Par^.Rc[pi] := SepR;
            Par^.Ch[pi] := CurPg * 1024;
            Par^.Ch[pi + 1] := NewPg * 1024;
            Cur^ := Par^;
            CurPg := ParPg;
            End;
          End
        Else
          Begin
          {no keys left in a page that is not the root: take one from a neighbour or join with it}
          ParPg := Path[Depth].Pg;
          pi := Path[Depth].Idx;
          LoadNode(ParPg, Par, ZeroCtx);
          If NsxError <> 0 Then
            Break;
          CtxOfPar(PCtx, PHave);
          If pi > 0 Then
            Begin
            {left neighbour, separated by key pi - 1}
            SibPg := Par^.Ch[pi - 1] Div 1024;
            ChildCtx(Par, pi - 1, PCtx, PHave, SCtx, SHave);
            LoadNode(SibPg, Sib, SCtx);
            If NsxError <> 0 Then
              Break;
            n2 := Sib^.N;
            {try to join: neighbour, separator, (this page is empty; a branch brings its one child)}
            Sib^.Ky[n2] := Par^.Ky[pi - 1];
            Sib^.Rc[n2] := Par^.Rc[pi - 1];
            If Not Sib^.Leaf Then
              Sib^.Ch[n2 + 1] := Cur^.Ch[0];
            Sib^.N := n2 + 1;
            If Sib^.Leaf Then
              Ok := EncSlice(Sib^, 0, LongInt(Sib^.N) - 1, SCtx, SHave, False, Tst)
            Else
              Ok := (Sib^.N <= CbN);
            If Ok Then
              Begin
              SaveNode(SibPg, Sib, SCtx, SHave, False);
              CloseGap(Par, pi - 1, True);
              Cur^ := Par^;
              CurPg := ParPg;
              Dec(Depth);
              End
            Else
              Begin
              {too full to join: the neighbour's last key moves up, the separator comes down}
              Cur^.Ky[0] := Par^.Ky[pi - 1];
              Cur^.Rc[0] := Par^.Rc[pi - 1];
              If Not Cur^.Leaf Then
                Begin
                Cur^.Ch[1] := Cur^.Ch[0];
                Cur^.Ch[0] := Sib^.Ch[n2];
                End;
              Cur^.N := 1;
              Par^.Ky[pi - 1] := Sib^.Ky[n2 - 1];
              Par^.Rc[pi - 1] := Sib^.Rc[n2 - 1];
              Sib^.N := n2 - 1;
              SaveNode(SibPg, Sib, SCtx, SHave, False);
              ChildCtx(Par, pi, PCtx, PHave, C2, C2Have);
              SaveNode(CurPg, Cur, C2, C2Have, False);
              SaveNode(ParPg, Par, ZeroCtx, False, Depth = 1);
              Done2 := True;
              End;
            End
          Else
            Begin
            {right neighbour, separated by key 0}
            SibPg := Par^.Ch[1] Div 1024;
            ChildCtx(Par, 1, PCtx, PHave, SCtx, SHave);
            LoadNode(SibPg, Sib, SCtx);
            If NsxError <> 0 Then
              Break;
            ChildCtx(Par, 0, PCtx, PHave, C2, C2Have);
            {try to join: this page (empty), separator, neighbour, all in this page}
            Cur^.Ky[0] := Par^.Ky[0];
            Cur^.Rc[0] := Par^.Rc[0];
            For j := 0 to LongInt(Sib^.N) - 1 Do
              Begin
              Cur^.Ky[1 + j] := Sib^.Ky[j];
              Cur^.Rc[1 + j] := Sib^.Rc[j];
              End;
            If Not Cur^.Leaf Then
              For j := 0 to LongInt(Sib^.N) Do
                Cur^.Ch[1 + j] := Sib^.Ch[j];
            Cur^.N := 1 + Sib^.N;
            If Cur^.Leaf Then
              Ok := EncSlice(Cur^, 0, LongInt(Cur^.N) - 1, C2, C2Have, False, Tst)
            Else
              Ok := (Cur^.N <= CbN);
            If Ok Then
              Begin
              SaveNode(CurPg, Cur, C2, C2Have, False);
              CloseGap(Par, 0, True);
              Par^.Ch[0] := CurPg * 1024;
              Cur^ := Par^;
              CurPg := ParPg;
              Dec(Depth);
              End
            Else
              Begin
              {too full to join: this page takes the separator, the neighbour gives up its first key}
              Cur^.N := 0;
              Cur^.Ky[0] := Par^.Ky[0];
              Cur^.Rc[0] := Par^.Rc[0];
              If Not Cur^.Leaf Then
                Cur^.Ch[1] := Sib^.Ch[0];
              Cur^.N := 1;
              Par^.Ky[0] := Sib^.Ky[0];
              Par^.Rc[0] := Sib^.Rc[0];
              CloseGap(Sib, 0, False);
              SaveNode(CurPg, Cur, C2, C2Have, False);
              ChildCtx(Par, 1, PCtx, PHave, SCtx, SHave);
              SaveNode(SibPg, Sib, SCtx, SHave, False);
              SaveNode(ParPg, Par, ZeroCtx, False, Depth = 1);
              Done2 := True;
              End;
            End;
          End;
      End;
    End;

  Var
    j2, BDepth: Word;

  Begin
  If Not M^.Writable Then
    Begin
    NsxError := 1090;
    Exit;
    End;
  If M^.Unique or M^.Descend Then
    Begin
    NsxError := 1050;
    Exit;
    End;
  M^.Positioned := False;
  KL := M^.KeyLen;
  Trail := M^.Trail;
  CbN := (1024 - 8) Div (8 + KL);
  If CbN > BranchMax Then
    CbN := BranchMax;
  FillChar(ZeroCtx, SizeOf(ZeroCtx), 0);
  New(Cur);
  New(Sib);
  New(Par);
  Depth := 0;
  Found := False;
  FoundPg := 0;
  FoundIdx := 0;
  CurPg := M^.Root;
  CurCtx := ZeroCtx;
  CurHave := False;
  {walk down}
  While NsxError = 0 Do
    Begin
    LoadNode(CurPg, Cur, CurCtx);
    If NsxError <> 0 Then
      Break;
    i := 0;
    While (i < Cur^.N) and (CmpKR(Cur^.Ky[i], Cur^.Rc[i], Key, Rec) < 0) Do
      Inc(i);
    If (i < Cur^.N) and (CmpKR(Cur^.Ky[i], Cur^.Rc[i], Key, Rec) = 0) Then
      Begin
      Found := True;
      FoundPg := CurPg;
      FoundIdx := i;
      Break;
      End;
    If Cur^.Leaf Then
      Begin
      FoundIdx := i;
      Break;
      End;
    If Depth >= NsxMaxLevel Then
      Begin
      NsxError := 1100;
      Break;
      End;
    Inc(Depth);
    Path[Depth].Pg := CurPg;
    Path[Depth].Idx := i;
    ChildCtx(Cur, i, CurCtx, CurHave, Path[Depth].CCtx, Path[Depth].CHave);
    CurCtx := Path[Depth].CCtx;
    CurHave := Path[Depth].CHave;
    CurPg := Cur^.Ch[i] Div 1024;
    End;
  If NsxError = 0 Then
    If Ins Then
      Begin
      If Found Then
        NsxError := 1112
      Else
        Begin
        i := FoundIdx;
        If Cur^.N >= NodeMax Then
          NsxError := 1160
        Else
          Begin
          OpenGap(Cur, i);
          Move(Key, Cur^.Ky[i], KL);
          Cur^.Rc[i] := Rec;
          Settle;
          End;
        End;
      End
    Else
      Begin
      If Not Found Then
        NsxError := 1110
      Else
        If Cur^.Leaf Then
          Begin
          CloseGap(Cur, FoundIdx, False);
          Settle;
          End
        Else
          Begin
          {A key of a branch page.  Take the key just before it (the last key of the subtree to
           its left) out of its leaf, then put that key where this one was.}
          i := FoundIdx;
          Inc(Depth);
          Path[Depth].Pg := FoundPg;
          Path[Depth].Idx := i;
          ChildCtx(Cur, i, CurCtx, CurHave, Path[Depth].CCtx, Path[Depth].CHave);
          CurCtx := Path[Depth].CCtx;
          CurHave := Path[Depth].CHave;
          CurPg := Cur^.Ch[i] Div 1024;
          While NsxError = 0 Do
            Begin
            LoadNode(CurPg, Cur, CurCtx);
            If NsxError <> 0 Then
              Break;
            If Cur^.Leaf Then
              Break;
            If Depth >= NsxMaxLevel Then
              Begin
              NsxError := 1100;
              Break;
              End;
            Inc(Depth);
            Path[Depth].Pg := CurPg;
            Path[Depth].Idx := Cur^.N;
            ChildCtx(Cur, Cur^.N, CurCtx, CurHave, Path[Depth].CCtx, Path[Depth].CHave);
            CurCtx := Path[Depth].CCtx;
            CurHave := Path[Depth].CHave;
            CurPg := Cur^.Ch[Cur^.N] Div 1024;
            End;
          If (NsxError = 0) and (Cur^.N = 0) Then
            NsxError := 1160;
          If NsxError = 0 Then
            Begin
            PredK := Cur^.Ky[Cur^.N - 1];
            PredR := Cur^.Rc[Cur^.N - 1];
            Dec(Cur^.N);
            Settle;
            End;
          {the page of the key may have changed: find the key again and put the one before it there}
          If NsxError = 0 Then
            Begin
            Depth := 0;
            CurPg := M^.Root;
            CurCtx := ZeroCtx;
            CurHave := False;
            Found := False;
            While NsxError = 0 Do
              Begin
              LoadNode(CurPg, Cur, CurCtx);
              If NsxError <> 0 Then
                Break;
              i := 0;
              While (i < Cur^.N) and (CmpKR(Cur^.Ky[i], Cur^.Rc[i], Key, Rec) < 0) Do
                Inc(i);
              If (i < Cur^.N) and (CmpKR(Cur^.Ky[i], Cur^.Rc[i], Key, Rec) = 0) Then
                Begin
                Found := True;
                Break;
                End;
              If Cur^.Leaf Then
                Break;
              Inc(Depth);
              Path[Depth].Pg := CurPg;
              Path[Depth].Idx := i;
              ChildCtx(Cur, i, CurCtx, CurHave, Path[Depth].CCtx, Path[Depth].CHave);
              CurCtx := Path[Depth].CCtx;
              CurHave := Path[Depth].CHave;
              CurPg := Cur^.Ch[i] Div 1024;
              End;
            If (NsxError = 0) and Not Found Then
              NsxError := 1160;
            End;
          If NsxError = 0 Then
            If Cur^.Leaf Then
              Begin
              Cur^.Ky[i] := PredK;
              Cur^.Rc[i] := PredR;
              Settle;
              End
            Else
              Begin
              {a branch key: the first leaf to its right was packed against the old key, so read
               that leaf with the old key, write the new key into the branch page, then pack the
               leaf again against the new key}
              Par^ := Cur^;
              ParPg := CurPg;
              FoundIdx := i;
              BDepth := Depth;
              CtxOfCur(CurCtx, CurHave);
              Inc(Depth);
              Path[Depth].Pg := ParPg;
              Path[Depth].Idx := i + 1;
              ChildCtx(Par, i + 1, CurCtx, CurHave, Path[Depth].CCtx, Path[Depth].CHave);
              CurCtx := Path[Depth].CCtx;
              CurHave := Path[Depth].CHave;
              CurPg := Par^.Ch[i + 1] Div 1024;
              While NsxError = 0 Do
                Begin
                LoadNode(CurPg, Cur, CurCtx);
                If NsxError <> 0 Then
                  Break;
                If Cur^.Leaf Then
                  Break;
                If Depth >= NsxMaxLevel Then
                  Begin
                  NsxError := 1100;
                  Break;
                  End;
                Inc(Depth);
                Path[Depth].Pg := CurPg;
                Path[Depth].Idx := 0;
                Path[Depth].CCtx := CurCtx;
                Path[Depth].CHave := CurHave;
                CurPg := Cur^.Ch[0] Div 1024;
                End;
              If NsxError = 0 Then
                Begin
                Par^.Ky[FoundIdx] := PredK;
                Par^.Rc[FoundIdx] := PredR;
                SaveNode(ParPg, Par, ZeroCtx, False, ParPg = M^.Root);
                For j2 := BDepth + 1 to Depth Do
                  Begin
                  Path[j2].CCtx := PredK;
                  Path[j2].CHave := True;
                  End;
                Settle;
                End;
              End;
          End;
      End;
  Dispose(Cur);
  Dispose(Sib);
  Dispose(Par);
  End;

End.
