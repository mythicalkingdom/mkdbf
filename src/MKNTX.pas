{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit MKNTX;
{$I MKB.Def}

{
     MKNTX - access to Clipper NTX index files: reading, and adding or removing single keys

     An NTX file holds one index: a plain B-tree of 1024 byte pages.  Unlike
     NDX, MDX and CDX the branch pages hold real keys with their record
     numbers, so a walk in key order visits a branch key between two of its
     children.

       Ntx.Init('PEOPLE');  Ntx.Open;           (file PEOPLE.NTX)
       Ntx.SeekFirst;
       While Ntx.NtxError = 0 Do
         Begin
         WriteLn(Ntx.CurrRecord, ' ', Ntx.CurrKeyStr);
         Ntx.SeekNext;                          (NtxError = 9999 at the end)
         End;

     Keys are compared as bytes.  Clipper stores numbers as text and dates as
     YYYYMMDD; NtxNumKey makes the text for a number (for FindKey) and CurrKeyNum
     turns a numeric key back into a number.

     What is verified: the header and the pages of ntx-char.ntx (character
     keys, two levels, duplicate keys in record order) and, from indexes made by
     Harbour 3.0.0 (not by Clipper itself), numeric and date keys.  NOT verified:
     descending and unique indexes (the flags are read, not acted on), the FOR condition (not read), indexes of more than 2 GB.

     Changing an index: open it with OpenUpdate, then

       Ntx.InsertKey('SMITH', 17);   Ntx.DeleteKey('SMITH', 17);
       Ntx.InsertNumKey(12.5, 17);   Ntx.DeleteNumKey(12.5, 17);

     The key and the record number name one entry (equal keys are in record
     order).  This is a plain B-tree, so a full page splits around its middle
     key, which moves up into the parent, and deleting a key from a branch page
     replaces it by the key before it.  A page that falls under half full takes
     a key from its neighbour or is joined with it, so the pages stay at least
     half full.  Pages that go out of use stay in the file unreferenced (the
     free list is not kept: write the index again with MKNTXW to reclaim
     them).  Unique and descending indexes are refused (1050); the FOR
     condition is the caller's.  Errors: 1090 not opened for update, 1112 the
     key and record are already there, 1110 not there.  Checked against
     tests/ntxcheck.py and by reading back; NOT checked: that Clipper opens
     the files.
}

Interface

Const
  NtxMaxLevel = 32;
  NtxPageBytes = 1024;

{Clipper's key text for a number: the absolute value, zero filled to Width characters
 with Dec decimals; for a negative number every digit d is replaced by chr(92 - d), so
 the bytes still sort in numeric order.  A date key is simply YYYYMMDD.  NtxNumKey
 returns '' when the number does not fit.}
Function NtxNumKey(V: Double; Width, Dec: Word): String;
Function NtxKeyNum(S: String): Double;

Type
  NtxPageType = Array[0..NtxPageBytes - 1] of Byte;

Type
  NtxPathRec = Record
    Blk: LongInt;                   {page number, file offset div 1024}
    Idx: Word;                      {key (on the last level) or child (above it)}
    End;

Type
  NtxRecType = Record
    NtxName: String[128];
    FName: String[255];
    F: File;
    Opened: Boolean;
    Writable: Boolean;              {opened with OpenUpdate}
    Sig, Version: Word;
    Root: LongInt;
    FilePages: LongInt;
    ItemSize: Word;
    KeyLen: Word;
    Decimals: Word;
    MaxKeys: Word;
    HalfPage: Word;
    Unique: Boolean;
    Descend: Boolean;
    Expr: String[255];
    Height: Word;
    Path: Array[1..NtxMaxLevel] of NtxPathRec;
    Level: Word;                    {level of the key we are on}
    Positioned: Boolean;
    Pg: NtxPageType;
    End;

Type
  Ntx = Object
    M: ^NtxRecType;
    NtxError: Word;
    Procedure Init(Nm: String);
    Procedure Done;
    Procedure Open;
    Procedure OpenUpdate;                    {open for reading and changing, see InsertKey}
    Function  KeyExpr: String;
    Function  KeyLength: Word;
    Function  Decimals: Word;
    Function  IsUnique: Boolean;
    Function  IsDescending: Boolean;
    Function  MaxKeys: Word;
    Function  TreeHeight: Word;
    Procedure SeekFirst;
    Procedure SeekLast;
    Procedure SeekNext;                      {NtxError 9999 when there is none}
    Procedure SeekPrior;
    Procedure FindKey(KeyVal: String; Var RecNum: LongInt; Var ExactMatch: Boolean);
    Function  CurrRecord: LongInt;
    Function  CurrKeyStr: String;
    Function  CurrKeyNum: Double;                          {for numeric keys}
    Procedure InsertKey(KeyVal: String; RecNum: LongInt);  {add one key}
    Procedure InsertNumKey(V: Double; RecNum: LongInt);    {numeric keys, in Clipper's text form}
    Procedure DeleteKey(KeyVal: String; RecNum: LongInt);  {remove one key}
    Procedure DeleteNumKey(V: Double; RecNum: LongInt);
    Procedure ModifyKey(Ins: Boolean; Var Key; Rec: LongInt);   {internal}
    Procedure LoadLevel(L: Word);                          {internal}
    Function  PageKeys: Word;                              {internal}
    Function  ItemOfs(I: Word): Word;                      {internal}
    Function  Child(I: Word): LongInt;                     {internal}
    Function  IsBranch: Boolean;                           {internal}
    Procedure DownLeft(Blk: LongInt; L: Word);             {internal}
    Procedure DownRight(Blk: LongInt; L: Word);            {internal}
    Function  CmpKey(I: Word; Var SK): Integer;            {internal}
    End;

Implementation

Uses MKFile, MKString;

Type
  PLong = ^LongInt;
  PWord = ^Word;
  PByteP = ^Byte;
  KeyBuf = Array[0..255] of Byte;
  NtxKeyBytes = Array[0..249] of Byte;

Function U32(Var B; Ofs: Word): LongInt;
  Begin
  U32 := PLong(PtrUInt(@B) + Ofs)^;
  End;

Function U16(Var B; Ofs: Word): Word;
  Begin
  U16 := PWord(PtrUInt(@B) + Ofs)^;
  End;

Function NtxFileName(Base: String): String;
  Begin
  If FileExist(Base + '.NTX') Then
    NtxFileName := Base + '.NTX'
  Else
    If FileExist(Base + '.ntx') Then
      NtxFileName := Base + '.ntx'
    Else
      NtxFileName := Base + '.NTX';
  End;


Function NtxNumKey(V: Double; Width, Dec: Word): String;
  Var
    S: String;
    i: Word;

  Begin
  If Width > 80 Then
    Begin
    NtxNumKey := '';
    Exit;
    End;
  Str(Abs(V):Width:Dec, S);
  If Length(S) > Width Then
    Begin
    NtxNumKey := '';
    Exit;
    End;
  For i := 1 to Length(S) Do
    If S[i] = ' ' Then
      S[i] := '0';
  If V < 0 Then
    For i := 1 to Length(S) Do
      If S[i] <> '.' Then
        S[i] := Chr(92 - Ord(S[i]));
  NtxNumKey := S;
  End;


Function NtxKeyNum(S: String): Double;
  Var
    i: Word;
    Neg: Boolean;
    R: Double;
    Code: Integer;

  Begin
  Neg := (Length(S) > 0) and (S[1] < '0') and (S[1] <> '.') and (S[1] <> ' ');
  For i := 1 to Length(S) Do
    If Neg and (S[i] <> '.') Then
      S[i] := Chr(92 - Ord(S[i]));
  Val(StripBoth(S, ' '), R, Code);
  If Code <> 0 Then
    R := 0;
  If Neg Then
    R := -R;
  NtxKeyNum := R;
  End;


Procedure Ntx.Init(Nm: String);
  Begin
  New(M);
  FillChar(M^, SizeOf(M^), 0);
  M^.NtxName := Nm;
  M^.Opened := False;
  NtxError := 0;
  End;


Procedure Ntx.Done;
  Begin
  NtxError := 0;
  If M^.Opened Then
    Begin
    Close(M^.F);
    NtxError := IoResult;
    End;
  Dispose(M);
  M := Nil;
  End;


Procedure Ntx.OpenUpdate;
  Begin
  M^.Writable := True;
  Open;
  If NtxError <> 0 Then
    M^.Writable := False;
  End;


Procedure Ntx.Open;
  Var
    H: NtxPageType;
    NumRead: Word;
    i: Word;

  Begin
  NtxError := 0;
  M^.FName := NtxFileName(M^.NtxName);
  Assign(M^.F, M^.FName);
  NtxError := IoResult;
  If NtxError = 0 Then
    Begin
    If M^.Writable Then
      FileMode := fmReadWrite + fmDenyNone
    Else
      FileMode := fmReadOnly + fmDenyNone;
    Reset(M^.F, NtxPageBytes);
    NtxError := IoResult;
    End;
  If NtxError <> 0 Then
    Exit;
  M^.FilePages := FileSize(M^.F);
  FillChar(H, SizeOf(H), 0);
  BlockRead(M^.F, H, 1, NumRead);
  NtxError := IoResult;
  If ((NtxError = 0) and (NumRead < 1)) Then
    NtxError := 1030;
  If NtxError = 0 Then
    Begin
    M^.Sig := U16(H, 0);
    M^.Version := U16(H, 2);
    M^.Root := U32(H, 4) Div NtxPageBytes;
    M^.ItemSize := U16(H, 12);
    M^.KeyLen := U16(H, 14);
    M^.Decimals := U16(H, 16);
    M^.MaxKeys := U16(H, 18);
    M^.HalfPage := U16(H, 20);
    M^.Unique := H[278] <> 0;
    M^.Descend := H[280] <> 0;
    M^.Expr := '';
    i := 0;
    While (i < 255) and (H[22 + i] <> 0) Do
      Begin
      M^.Expr := M^.Expr + Chr(H[22 + i]);
      Inc(i);
      End;
    If (((M^.Sig And $FFF8) <> 0) or (M^.KeyLen < 1) or (M^.KeyLen > 250) or
        (M^.ItemSize <> M^.KeyLen + 8) or (M^.MaxKeys < 2) or
        (2 + 2 * (M^.MaxKeys + 1) + (M^.MaxKeys + 1) * LongInt(M^.ItemSize) > NtxPageBytes) or
        (U32(H, 4) Mod NtxPageBytes <> 0)) Then
      NtxError := 1040;
    End;
  If NtxError = 0 Then
    Begin
    M^.Opened := True;
    {tree height: follow the leftmost children}
    M^.Height := 0;
    If ((M^.Root >= 1) and (M^.Root < M^.FilePages)) Then
      Begin
      M^.Positioned := False;
      DownLeft(M^.Root, 1);
      M^.Height := M^.Level;
      M^.Positioned := False;
      End
    Else
      If M^.Root <> 0 Then
        NtxError := 1150;
    End
  Else
    Begin
    Close(M^.F);
    If IoResult <> 0 Then;
    End;
  End;


Procedure Ntx.LoadLevel(L: Word);
  Var
    NumRead: Word;

  Begin
  If ((M^.Path[L].Blk < 1) or (M^.Path[L].Blk >= M^.FilePages)) Then
    NtxError := 1150
  Else
    Begin
    Seek(M^.F, M^.Path[L].Blk);
    NtxError := IoResult;
    If NtxError = 0 Then
      Begin
      BlockRead(M^.F, M^.Pg, 1, NumRead);
      NtxError := IoResult;
      If ((NtxError = 0) and (NumRead <> 1)) Then
        NtxError := 1010;
      End;
    End;
  End;


Function Ntx.PageKeys: Word;
  Var
    N: Word;

  Begin
  N := U16(M^.Pg, 0);
  If N > M^.MaxKeys Then
    Begin
    NtxError := 1150;                       {not a page of this index}
    N := 0;
    End;
  PageKeys := N;
  End;


Function Ntx.ItemOfs(I: Word): Word;
  Var
    O: Word;

  Begin
  O := U16(M^.Pg, 2 + 2 * I);
  If ((O < 2) or (O + M^.ItemSize > NtxPageBytes)) Then
    Begin
    NtxError := 1150;
    O := 2;
    End;
  ItemOfs := O;
  End;


Function Ntx.Child(I: Word): LongInt;
  Var
    C: LongInt;

  Begin
  C := U32(M^.Pg, ItemOfs(I));
  If C <> 0 Then
    Begin
    If C Mod NtxPageBytes <> 0 Then
      NtxError := 1150
    Else
      C := C Div NtxPageBytes;
    End;
  Child := C;
  End;


Function Ntx.IsBranch: Boolean;
  Begin
  IsBranch := Child(0) <> 0;
  End;


{go down the leftmost way starting at page Blk on level L, stop on the first key
 of the leaf (or on the empty page when the tree is empty)}
Procedure Ntx.DownLeft(Blk: LongInt; L: Word);
  Var
    C: LongInt;

  Begin
  M^.Positioned := False;
  While NtxError = 0 Do
    Begin
    If L > NtxMaxLevel Then
      Begin
      NtxError := 1150;
      Exit;
      End;
    M^.Path[L].Blk := Blk;
    M^.Path[L].Idx := 0;
    LoadLevel(L);
    If NtxError <> 0 Then
      Exit;
    M^.Level := L;
    If PageKeys = 0 Then
      Exit;
    C := Child(0);
    If (NtxError <> 0) or (C = 0) Then
      Break;
    Blk := C;
    Inc(L);
    End;
  If NtxError = 0 Then
    M^.Positioned := True;
  End;


{go down the rightmost way: on a branch the last child, on the leaf the last key}
Procedure Ntx.DownRight(Blk: LongInt; L: Word);
  Var
    N: Word;
    C: LongInt;

  Begin
  M^.Positioned := False;
  While NtxError = 0 Do
    Begin
    If L > NtxMaxLevel Then
      Begin
      NtxError := 1150;
      Exit;
      End;
    M^.Path[L].Blk := Blk;
    LoadLevel(L);
    If NtxError <> 0 Then
      Exit;
    M^.Level := L;
    N := PageKeys;
    If NtxError <> 0 Then
      Exit;
    If N = 0 Then
      Begin
      M^.Path[L].Idx := 0;
      Exit;
      End;
    C := Child(N);
    If NtxError <> 0 Then
      Exit;
    If C = 0 Then
      Begin
      M^.Path[L].Idx := N - 1;
      Break;
      End;
    M^.Path[L].Idx := N;
    Blk := C;
    Inc(L);
    End;
  If NtxError = 0 Then
    M^.Positioned := True;
  End;


Function Ntx.KeyExpr: String;
  Begin
  KeyExpr := M^.Expr;
  End;

Function Ntx.KeyLength: Word;
  Begin
  KeyLength := M^.KeyLen;
  End;

Function Ntx.Decimals: Word;
  Begin
  Decimals := M^.Decimals;
  End;

Function Ntx.IsUnique: Boolean;
  Begin
  IsUnique := M^.Unique;
  End;

Function Ntx.IsDescending: Boolean;
  Begin
  IsDescending := M^.Descend;
  End;

Function Ntx.MaxKeys: Word;
  Begin
  MaxKeys := M^.MaxKeys;
  End;

Function Ntx.TreeHeight: Word;
  Begin
  TreeHeight := M^.Height;
  End;


Procedure Ntx.SeekFirst;
  Begin
  NtxError := 0;
  M^.Positioned := False;
  If M^.Root = 0 Then
    NtxError := 9999
  Else
    Begin
    DownLeft(M^.Root, 1);
    If ((NtxError = 0) and (PageKeys = 0)) Then
      Begin
      M^.Positioned := False;
      NtxError := 9999;
      End;
    End;
  End;


Procedure Ntx.SeekLast;
  Begin
  NtxError := 0;
  M^.Positioned := False;
  If M^.Root = 0 Then
    NtxError := 9999
  Else
    Begin
    DownRight(M^.Root, 1);
    If ((NtxError = 0) and (PageKeys = 0)) Then
      Begin
      M^.Positioned := False;
      NtxError := 9999;
      End;
    End;
  End;


Procedure Ntx.SeekNext;
  Var
    L: Word;
    N: Word;
    C: LongInt;

  Begin
  NtxError := 0;
  If Not M^.Positioned Then
    Begin
    NtxError := 1140;
    Exit;
    End;
  L := M^.Level;
  LoadLevel(L);
  If NtxError <> 0 Then
    Exit;
  N := PageKeys;
  If NtxError <> 0 Then
    Exit;
  C := Child(0);
  If NtxError <> 0 Then
    Exit;
  If C <> 0 Then
    Begin
    {on a branch key: the next key is the first one under the child to its right}
    Inc(M^.Path[L].Idx);
    C := Child(M^.Path[L].Idx);
    If NtxError = 0 Then
      DownLeft(C, L + 1);
    Exit;
    End;
  If M^.Path[L].Idx + 1 < N Then
    Begin
    Inc(M^.Path[L].Idx);
    Exit;
    End;
  {end of a leaf: climb to the first ancestor that still has a key after our child}
  While L > 1 Do
    Begin
    Dec(L);
    LoadLevel(L);
    If NtxError <> 0 Then
      Exit;
    N := PageKeys;
    If NtxError <> 0 Then
      Exit;
    If M^.Path[L].Idx < N Then
      Begin
      M^.Level := L;
      Exit;
      End;
    End;
  NtxError := 9999;                         {stay on the last key}
  LoadLevel(M^.Level);
  If NtxError = 0 Then
    NtxError := 9999;
  End;


Procedure Ntx.SeekPrior;
  Var
    L: Word;
    C: LongInt;

  Begin
  NtxError := 0;
  If Not M^.Positioned Then
    Begin
    NtxError := 1140;
    Exit;
    End;
  L := M^.Level;
  LoadLevel(L);
  If NtxError <> 0 Then
    Exit;
  C := Child(0);
  If NtxError <> 0 Then
    Exit;
  If C <> 0 Then
    Begin
    {on a branch key: the one before it is the last key under its own left child}
    C := Child(M^.Path[L].Idx);
    If NtxError = 0 Then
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
  NtxError := 9999;
  End;


Function Ntx.CmpKey(I: Word; Var SK): Integer;
  Var
    O, d: Word;
    A, B: Byte;

  Begin
  O := ItemOfs(I) + 8;
  d := 0;
  CmpKey := 0;
  While d < M^.KeyLen Do
    Begin
    A := PByteP(PtrUInt(@M^.Pg) + O + d)^;
    B := PByteP(PtrUInt(@SK) + d)^;
    If A <> B Then
      Begin
      If A < B Then
        CmpKey := -1
      Else
        CmpKey := 1;
      Exit;
      End;
    Inc(d);
    End;
  End;


{first key that is >= the search key (blank padded); ExactMatch when it is equal}
Procedure Ntx.FindKey(KeyVal: String; Var RecNum: LongInt; Var ExactMatch: Boolean);
  Var
    SK: KeyBuf;
    i, L, N, Lo: Word;
    Blk: LongInt;
    C: LongInt;
    CandLevel: Word;
    Cand: Array[1..NtxMaxLevel] of NtxPathRec;
    Found: Boolean;

  Begin
  NtxError := 0;
  RecNum := 0;
  ExactMatch := False;
  M^.Positioned := False;
  If M^.Root = 0 Then
    Begin
    NtxError := 9999;
    Exit;
    End;
  FillChar(SK, SizeOf(SK), 32);
  For i := 1 to Length(KeyVal) Do
    If i <= M^.KeyLen Then
      SK[i - 1] := Ord(KeyVal[i]);
  Blk := M^.Root;
  L := 1;
  CandLevel := 0;
  While NtxError = 0 Do
    Begin
    If L > NtxMaxLevel Then
      Begin
      NtxError := 1150;
      Break;
      End;
    M^.Path[L].Blk := Blk;
    LoadLevel(L);
    If NtxError <> 0 Then
      Break;
    N := PageKeys;
    If NtxError <> 0 Then
      Break;
    {first key >= search key}
    Lo := 0;
    While (Lo < N) and (CmpKey(Lo, SK) < 0) Do
      Inc(Lo);
    If NtxError <> 0 Then
      Break;
    M^.Path[L].Idx := Lo;
    If Lo < N Then
      Begin
      CandLevel := L;
      Move(M^.Path, Cand, SizeOf(Cand));
      End;
    C := Child(Lo);
    If NtxError <> 0 Then
      Break;
    If C = 0 Then
      Break;
    Blk := C;
    Inc(L);
    End;
  If NtxError <> 0 Then
    Exit;
  If CandLevel = 0 Then
    Begin
    NtxError := 9999;                       {every key is smaller}
    Exit;
    End;
  Move(Cand, M^.Path, SizeOf(Cand));
  M^.Level := CandLevel;
  LoadLevel(CandLevel);
  If NtxError <> 0 Then
    Exit;
  M^.Positioned := True;
  RecNum := CurrRecord;
  Found := CmpKey(M^.Path[CandLevel].Idx, SK) = 0;
  ExactMatch := Found;
  End;


Function Ntx.CurrRecord: LongInt;
  Begin
  If Not M^.Positioned Then
    Begin
    NtxError := 1140;
    CurrRecord := 0;
    End
  Else
    CurrRecord := U32(M^.Pg, ItemOfs(M^.Path[M^.Level].Idx) + 4);
  End;


Function Ntx.CurrKeyNum: Double;
  Begin
  CurrKeyNum := NtxKeyNum(CurrKeyStr);
  End;


Function Ntx.CurrKeyStr: String;
  Var
    S: String;
    O, i: Word;

  Begin
  S := '';
  If Not M^.Positioned Then
    NtxError := 1140
  Else
    Begin
    O := ItemOfs(M^.Path[M^.Level].Idx) + 8;
    For i := 0 to M^.KeyLen - 1 Do
      S := S + Chr(PByteP(PtrUInt(@M^.Pg) + O + i)^);
    End;
  CurrKeyStr := S;
  End;


{ ---- changing an index ---------------------------------------------------- }

Const
  NodeMax = 95;                                {most keys a page can hold, plus one}

Type
  NtxNode = Record
    N: Word;
    Ch: Array[0..NodeMax] of LongInt;          {child pages as byte offsets, 0 on a leaf}
    Rc: Array[0..NodeMax] of LongInt;
    Ky: Array[0..NodeMax] of NtxKeyBytes;
    End;
  PathRec = Record
    Pg: LongInt;                               {page number}
    Idx: Word;                                 {the child taken}
    End;

Procedure PutL(Var B; Ofs: Word; V: LongInt);
  Begin
  PLong(PtrUInt(@B) + Ofs)^ := V;
  End;

Procedure PutW(Var B; Ofs: Word; V: Word);
  Begin
  PWord(PtrUInt(@B) + Ofs)^ := V;
  End;


Procedure Ntx.InsertKey(KeyVal: String; RecNum: LongInt);
  Var
    K: KeyBuf;
    i: Word;

  Begin
  NtxError := 0;
  If Not M^.Opened Then
    Begin
    NtxError := 1210;
    Exit;
    End;
  FillChar(K, SizeOf(K), 32);
  For i := 1 to Length(KeyVal) Do
    If i <= M^.KeyLen Then
      K[i - 1] := Ord(KeyVal[i]);
  ModifyKey(True, K, RecNum);
  End;

Procedure Ntx.DeleteKey(KeyVal: String; RecNum: LongInt);
  Var
    K: KeyBuf;
    i: Word;

  Begin
  NtxError := 0;
  If Not M^.Opened Then
    Begin
    NtxError := 1210;
    Exit;
    End;
  FillChar(K, SizeOf(K), 32);
  For i := 1 to Length(KeyVal) Do
    If i <= M^.KeyLen Then
      K[i - 1] := Ord(KeyVal[i]);
  ModifyKey(False, K, RecNum);
  End;

Procedure Ntx.InsertNumKey(V: Double; RecNum: LongInt);
  Var
    S: String;

  Begin
  S := NtxNumKey(V, M^.KeyLen, M^.Decimals);
  If S = '' Then
    NtxError := 1050
  Else
    InsertKey(S, RecNum);
  End;

Procedure Ntx.DeleteNumKey(V: Double; RecNum: LongInt);
  Var
    S: String;

  Begin
  S := NtxNumKey(V, M^.KeyLen, M^.Decimals);
  If S = '' Then
    NtxError := 1050
  Else
    DeleteKey(S, RecNum);
  End;


{Add (Ins) or remove one entry.  Key holds KeyLen bytes.}
Procedure Ntx.ModifyKey(Ins: Boolean; Var Key; Rec: LongInt);
  Var
    KL, MK, Half, ItemSize, Base: Word;
    Path: Array[1..NtxMaxLevel] of PathRec;
    Depth: Word;
    Cur, Sib, Par: NtxNode;
    CurPg, SibPg, ParPg: LongInt;
    i: Word;
    j: LongInt;
    Found: Boolean;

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

  Procedure LoadNode(PgNo: LongInt; Var Nd: NtxNode);
    Var
      Buf: NtxPageType;
      NumRead, o, k: Word;

    Begin
    If NtxError <> 0 Then
      Exit;
    If (PgNo < 1) or (PgNo >= M^.FilePages) Then
      Begin
      NtxError := 1150;
      Exit;
      End;
    Seek(M^.F, PgNo);
    NtxError := IoResult;
    If NtxError = 0 Then
      Begin
      BlockRead(M^.F, Buf, 1, NumRead);
      NtxError := IoResult;
      If (NtxError = 0) and (NumRead <> 1) Then
        NtxError := 1010;
      End;
    If NtxError <> 0 Then
      Exit;
    Nd.N := U16(Buf, 0);
    If Nd.N > MK Then
      Begin
      NtxError := 1150;
      Exit;
      End;
    For k := 0 to Nd.N Do
      Begin
      o := U16(Buf, 2 + 2 * k);
      If (o < 2) or (o + ItemSize > NtxPageBytes) Then
        Begin
        NtxError := 1150;
        Exit;
        End;
      Nd.Ch[k] := U32(Buf, o);
      Nd.Rc[k] := U32(Buf, o + 4);
      If (Nd.Ch[k] Mod NtxPageBytes <> 0) Then
        Begin
        NtxError := 1150;
        Exit;
        End;
      If k < Nd.N Then
        Move(Buf[o + 8], Nd.Ky[k], KL);
      End;
    End;

  Procedure SaveNode(PgNo: LongInt; Var Nd: NtxNode);
    Var
      Buf: NtxPageType;
      k, o: Word;

    Begin
    If NtxError <> 0 Then
      Exit;
    FillChar(Buf, SizeOf(Buf), 0);
    PutW(Buf, 0, Nd.N);
    For k := 0 to MK Do
      PutW(Buf, 2 + 2 * k, Base + k * ItemSize);
    For k := 0 to Nd.N Do
      Begin
      o := Base + k * ItemSize;
      PutL(Buf, o, Nd.Ch[k]);
      If k < Nd.N Then
        Begin
        PutL(Buf, o + 4, Nd.Rc[k]);
        Move(Nd.Ky[k], Buf[o + 8], KL);
        End;
      End;
    Seek(M^.F, PgNo);
    NtxError := IoResult;
    If NtxError = 0 Then
      Begin
      BlockWrite(M^.F, Buf, 1);
      NtxError := IoResult;
      End;
    End;

  {write a new page at the end of the file; returns its number}
  Function NewPage(Var Nd: NtxNode): LongInt;
    Begin
    NewPage := M^.FilePages;
    SaveNode(M^.FilePages, Nd);
    If NtxError = 0 Then
      Inc(M^.FilePages);
    End;

  Procedure SetRoot(PgNo: LongInt);
    Var
      H: NtxPageType;
      NumRead: Word;

    Begin
    If NtxError <> 0 Then
      Exit;
    Seek(M^.F, 0);
    BlockRead(M^.F, H, 1, NumRead);
    NtxError := IoResult;
    If NtxError = 0 Then
      Begin
      PutL(H, 4, PgNo * NtxPageBytes);
      Seek(M^.F, 0);
      BlockWrite(M^.F, H, 1);
      NtxError := IoResult;
      End;
    If NtxError = 0 Then
      Begin
      M^.Root := PgNo;
      DownLeft(PgNo, 1);                     {the tree height changed}
      M^.Height := M^.Level;
      M^.Positioned := False;
      End;
    End;

  Function IsLeafNode(Var Nd: NtxNode): Boolean;
    Begin
    IsLeafNode := Nd.Ch[0] = 0;
    End;

  {open a gap for key I (and the child after it) in a node}
  Procedure OpenGap(Var Nd: NtxNode; At: Word);
    Var
      k: LongInt;

    Begin
    For k := LongInt(Nd.N) downto LongInt(At) + 1 Do
      Nd.Ch[k + 1] := Nd.Ch[k];
    If Nd.N >= At Then
      Nd.Ch[At + 1] := Nd.Ch[At];
    For k := LongInt(Nd.N) - 1 downto LongInt(At) Do
      Begin
      Nd.Rc[k + 1] := Nd.Rc[k];
      Nd.Ky[k + 1] := Nd.Ky[k];
      End;
    Inc(Nd.N);
    End;

  {remove key At and the child to its right (Right = True) or to its left}
  Procedure CloseGap(Var Nd: NtxNode; At: Word; ChildRight: Boolean);
    Var
      k: LongInt;

    Begin
    If ChildRight Then
      Begin
      For k := LongInt(At) + 1 to LongInt(Nd.N) - 1 Do
        Nd.Ch[k] := Nd.Ch[k + 1];
      End
    Else
      Begin
      For k := LongInt(At) to LongInt(Nd.N) - 1 Do
        Nd.Ch[k] := Nd.Ch[k + 1];
      End;
    For k := LongInt(At) to LongInt(Nd.N) - 2 Do
      Begin
      Nd.Rc[k] := Nd.Rc[k + 1];
      Nd.Ky[k] := Nd.Ky[k + 1];
      End;
    Dec(Nd.N);
    End;

  Var
    SepK: NtxKeyBytes;
    SepR: LongInt;
    Mid: Word;
    NewRt: NtxNode;
    NewPg: LongInt;
    FoundPg: LongInt;
    FoundIdx: Word;
    Done2: Boolean;
    n2: Word;

  Begin
  If Not M^.Writable Then
    Begin
    NtxError := 1090;
    Exit;
    End;
  If M^.Unique or M^.Descend Then
    Begin
    NtxError := 1050;
    Exit;
    End;
  M^.Positioned := False;
  KL := M^.KeyLen;
  MK := M^.MaxKeys;
  ItemSize := M^.ItemSize;
  Base := 2 + 2 * (MK + 1);
  Half := MK Div 2;
  Depth := 0;
  Found := False;
  FoundPg := 0;
  FoundIdx := 0;
  {walk down}
  CurPg := M^.Root;
  While NtxError = 0 Do
    Begin
    LoadNode(CurPg, Cur);
    If NtxError <> 0 Then
      Break;
    i := 0;
    While (i < Cur.N) and (CmpKR(Cur.Ky[i], Cur.Rc[i], Key, Rec) < 0) Do
      Inc(i);
    If (i < Cur.N) and (CmpKR(Cur.Ky[i], Cur.Rc[i], Key, Rec) = 0) Then
      Begin
      Found := True;
      FoundPg := CurPg;
      FoundIdx := i;
      Break;
      End;
    If IsLeafNode(Cur) Then
      Begin
      FoundIdx := i;
      Break;
      End;
    If Depth >= NtxMaxLevel Then
      Begin
      NtxError := 1100;
      Break;
      End;
    Inc(Depth);
    Path[Depth].Pg := CurPg;
    Path[Depth].Idx := i;
    CurPg := Cur.Ch[i] Div NtxPageBytes;
    End;
  If NtxError <> 0 Then
    Exit;
  If Ins Then
    Begin
    If Found Then
      Begin
      NtxError := 1112;
      Exit;
      End;
    {insert into the leaf, splitting upwards while a page overflows}
    i := FoundIdx;
    OpenGap(Cur, i);
    Move(Key, Cur.Ky[i], KL);
    Cur.Rc[i] := Rec;
    Cur.Ch[i] := 0;
    Cur.Ch[Cur.N] := 0;
    Done2 := False;
    While (Not Done2) and (NtxError = 0) Do
      Begin
      If Cur.N <= MK Then
        Begin
        SaveNode(CurPg, Cur);
        Done2 := True;
        End
      Else
        Begin
        {split: key Mid goes up, the lower keys stay, the higher ones move to a new page}
        Mid := Cur.N Div 2;
        SepK := Cur.Ky[Mid];
        SepR := Cur.Rc[Mid];
        FillChar(Sib, SizeOf(Sib), 0);
        Sib.N := Cur.N - Mid - 1;
        For j := 0 to LongInt(Sib.N) - 1 Do
          Begin
          Sib.Ky[j] := Cur.Ky[Mid + 1 + j];
          Sib.Rc[j] := Cur.Rc[Mid + 1 + j];
          End;
        For j := 0 to Sib.N Do
          Sib.Ch[j] := Cur.Ch[Mid + 1 + j];
        Cur.N := Mid;
        SaveNode(CurPg, Cur);
        NewPg := NewPage(Sib);
        If NtxError <> 0 Then
          Break;
        If Depth = 0 Then
          Begin
          FillChar(NewRt, SizeOf(NewRt), 0);
          NewRt.N := 1;
          NewRt.Ky[0] := SepK;
          NewRt.Rc[0] := SepR;
          NewRt.Ch[0] := CurPg * NtxPageBytes;
          NewRt.Ch[1] := NewPg * NtxPageBytes;
          SetRoot(NewPage(NewRt));
          Done2 := True;
          End
        Else
          Begin
          ParPg := Path[Depth].Pg;
          i := Path[Depth].Idx;
          Dec(Depth);
          LoadNode(ParPg, Par);
          OpenGap(Par, i);
          Par.Ky[i] := SepK;
          Par.Rc[i] := SepR;
          Par.Ch[i] := CurPg * NtxPageBytes;
          Par.Ch[i + 1] := NewPg * NtxPageBytes;
          Cur := Par;
          CurPg := ParPg;
          End;
        End;
      End;
    Exit;
    End;
  {delete}
  If Not Found Then
    Begin
    NtxError := 1110;
    Exit;
    End;
  If Not IsLeafNode(Cur) Then
    Begin
    {a key of a branch page: the key just before it (the last of the subtree to its left) replaces it}
    i := FoundIdx;
    Inc(Depth);
    Path[Depth].Pg := FoundPg;
    Path[Depth].Idx := i;
    Par := Cur;
    ParPg := FoundPg;
    CurPg := Par.Ch[i] Div NtxPageBytes;
    While NtxError = 0 Do
      Begin
      LoadNode(CurPg, Cur);
      If NtxError <> 0 Then
        Break;
      If IsLeafNode(Cur) Then
        Break;
      If Depth >= NtxMaxLevel Then
        Begin
        NtxError := 1100;
        Break;
        End;
      Inc(Depth);
      Path[Depth].Pg := CurPg;
      Path[Depth].Idx := Cur.N;
      CurPg := Cur.Ch[Cur.N] Div NtxPageBytes;
      End;
    If NtxError <> 0 Then
      Exit;
    If Cur.N = 0 Then
      Begin
      NtxError := 1150;
      Exit;
      End;
    Par.Ky[i] := Cur.Ky[Cur.N - 1];
    Par.Rc[i] := Cur.Rc[Cur.N - 1];
    SaveNode(ParPg, Par);
    FoundIdx := Cur.N - 1;
    End;
  {remove key FoundIdx from the leaf in Cur}
  CloseGap(Cur, FoundIdx, False);
  Cur.Ch[Cur.N] := 0;
  Done2 := False;
  While (Not Done2) and (NtxError = 0) Do
    Begin
    If Depth = 0 Then
      Begin
      {the root: an empty branch root hands over to its only child}
      If (Cur.N = 0) and Not IsLeafNode(Cur) Then
        SetRoot(Cur.Ch[0] Div NtxPageBytes)
      Else
        SaveNode(CurPg, Cur);
      Done2 := True;
      End
    Else
      If Cur.N >= Half Then
        Begin
        SaveNode(CurPg, Cur);
        Done2 := True;
        End
      Else
        Begin
        {too few keys: take one from a neighbour or join with it}
        ParPg := Path[Depth].Pg;
        i := Path[Depth].Idx;
        LoadNode(ParPg, Par);
        If NtxError <> 0 Then
          Break;
        If i > 0 Then
          Begin
          {left neighbour, separated by key i - 1}
          SibPg := Par.Ch[i - 1] Div NtxPageBytes;
          LoadNode(SibPg, Sib);
          If NtxError <> 0 Then
            Break;
          If Sib.N > Half Then
            Begin
            {rotate right: the separator comes down, the neighbour's last key goes up}
            OpenGap(Cur, 0);
            Cur.Ky[0] := Par.Ky[i - 1];
            Cur.Rc[0] := Par.Rc[i - 1];
            Cur.Ch[0] := Sib.Ch[Sib.N];
            Par.Ky[i - 1] := Sib.Ky[Sib.N - 1];
            Par.Rc[i - 1] := Sib.Rc[Sib.N - 1];
            Dec(Sib.N);
            SaveNode(CurPg, Cur);
            SaveNode(SibPg, Sib);
            SaveNode(ParPg, Par);
            Done2 := True;
            End
          Else
            Begin
            {join: neighbour, separator, this page, all into the neighbour}
            n2 := Sib.N;
            Sib.Ky[n2] := Par.Ky[i - 1];
            Sib.Rc[n2] := Par.Rc[i - 1];
            For j := 0 to LongInt(Cur.N) - 1 Do
              Begin
              Sib.Ky[n2 + 1 + j] := Cur.Ky[j];
              Sib.Rc[n2 + 1 + j] := Cur.Rc[j];
              End;
            For j := 0 to Cur.N Do
              Sib.Ch[n2 + 1 + j] := Cur.Ch[j];
            Sib.N := n2 + 1 + Cur.N;
            SaveNode(SibPg, Sib);
            CloseGap(Par, i - 1, True);
            Cur := Par;
            CurPg := ParPg;
            Dec(Depth);
            End;
          End
        Else
          Begin
          {right neighbour, separated by key 0}
          SibPg := Par.Ch[1] Div NtxPageBytes;
          LoadNode(SibPg, Sib);
          If NtxError <> 0 Then
            Break;
          If Sib.N > Half Then
            Begin
            {rotate left: the separator comes down, the neighbour's first key goes up}
            Cur.Ky[Cur.N] := Par.Ky[0];
            Cur.Rc[Cur.N] := Par.Rc[0];
            Cur.Ch[Cur.N + 1] := Sib.Ch[0];
            Inc(Cur.N);
            Par.Ky[0] := Sib.Ky[0];
            Par.Rc[0] := Sib.Rc[0];
            CloseGap(Sib, 0, False);
            SaveNode(CurPg, Cur);
            SaveNode(SibPg, Sib);
            SaveNode(ParPg, Par);
            Done2 := True;
            End
          Else
            Begin
            {join: this page, separator, neighbour, all into this page}
            n2 := Cur.N;
            Cur.Ky[n2] := Par.Ky[0];
            Cur.Rc[n2] := Par.Rc[0];
            For j := 0 to LongInt(Sib.N) - 1 Do
              Begin
              Cur.Ky[n2 + 1 + j] := Sib.Ky[j];
              Cur.Rc[n2 + 1 + j] := Sib.Rc[j];
              End;
            For j := 0 to Sib.N Do
              Cur.Ch[n2 + 1 + j] := Sib.Ch[j];
            Cur.N := n2 + 1 + Sib.N;
            SaveNode(CurPg, Cur);
            CloseGap(Par, 0, True);
            Par.Ch[0] := CurPg * NtxPageBytes;
            Cur := Par;
            CurPg := ParPg;
            Dec(Depth);
            End;
          End;
        End;
    End;
  End;

End.
