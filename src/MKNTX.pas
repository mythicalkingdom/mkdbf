{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit MKNTX;
{$I MKB.Def}

{
     MKNTX - read only access to Clipper NTX index files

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

End.
