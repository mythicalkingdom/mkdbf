{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit MKIdxNtxW;
{$I MKB.Def}

{
     MKIdxNtxW - write Clipper NTX index files.  The writer behind NtxIdxObj.AddTag and Build
     (MKIdxNtx); it can also be used on its own.  It also holds NtxNumKey and NtxKeyNum, the text
     Clipper keeps numbers in.

     Build a whole index from a DBF:

       W.Init('PEOPLE');
       W.Build(DB, 'UPPER(Name)', 0);             (writes PEOPLE.NTX)

     The key expression is evaluated by MKExpr.  Key length 0 means "as long as
     the expression gives".  Character, numeric and date keys are written; a
     logical key is refused (error 1190).  A numeric key is as wide as its field
     when the expression is a plain field name, otherwise set KeyLen and the Dec
     field (decimals) first.  The text forms are those of NtxNumKey, below.
     Equal keys are in record order.

     The tree is built bottom up with every page as full as the tree height
     allows; the rightmost pages may be less full than Clipper would leave them
     (Clipper's own files, grown by insertion, are about two thirds full).

     What is checked: files written for ntx-char.dbf and for a 3000 record
     table read back, key for key, with MKIdxNtx and with the independent Python
     checker tests/ntxcheck.py (which also accepts the real ntx-char.ntx).
     NOT checked: that Clipper (or Harbour) opens the files.
}

Interface

Uses MKDBF;

{Clipper's key text for a number: the absolute value, zero filled to Width characters
 with Dec decimals; for a negative number every digit d is replaced by chr(92 - d), so
 the bytes still sort in numeric order.  A date key is simply YYYYMMDD.  NtxNumKey
 returns '' when the number does not fit.}
Function NtxNumKey(V: Double; Width, Dec: Word): String;
Function NtxKeyNum(S: String): Double;


Type
  NtxwRecType = Record
    NtxName: String[128];
    FName: String[255];
    F: File;
    End;

Type
  Ntxw = Object
    W: ^NtxwRecType;
    WError: Word;
    Dec: Word;                   {decimals of a numeric key that is not a plain field}
    Procedure Init(Nm: String);
    Procedure Done;
    Procedure Build(Var DB: DataBase; KeyExpr: String; KeyLen: Word);
    End;

Implementation

Uses MKFile, MKString, MKExpr;

Const
  PageBytes = 1024;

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


Procedure Ntxw.Init(Nm: String);
  Begin
  New(W);
  FillChar(W^, SizeOf(W^), 0);
  W^.NtxName := Nm;
  WError := 0;
  End;


Procedure Ntxw.Done;
  Begin
  Dispose(W);
  W := Nil;
  End;


Procedure Ntxw.Build(Var DB: DataBase; KeyExpr: String; KeyLen: Word);
  Var
    KL, MK: Word;
    Kind: Char;
    Ents, Src, Dst, Tmp: Pointer;
    Total, Kept, r, i, Wd, Lo, Mid, Hi, A, B, K, Sz, OrdSz, Root: LongInt;
    Key: KeyArr;
    Err: Word;
    H: Page1024;
    j: Word;
    V: ExprVal;
    Cap: Array[1..40] of Int64;
    Height: Word;
    NextPage: LongInt;
    ItemSize, Base: Word;
    Decs, FldNo: Word;
    Upr, FName: String;
    NS: String;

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

  {entry number of the J-th key in order}
  Function EntNo(J: LongInt): LongInt;
    Begin
    EntNo := PLong(PtrUInt(Src) + (J - 1) * 4)^;
    End;

  {write one page, return its page number}
  Function Emit(Var Pg: Page1024): LongInt;
    Begin
    Seek(W^.F, NextPage);
    BlockWrite(W^.F, Pg, 1);
    If Err = 0 Then
      Err := IoResult
    Else
      If IoResult <> 0 Then;
    Emit := NextPage;
    Inc(NextPage);
    End;

  Procedure PutItem(Var Pg: Page1024; Slot: Word; Child: LongInt; Ent: LongInt);
    Var
      O: Word;
      E: PByteP;

    Begin
    O := Base + Slot * ItemSize;
    PutL(Pg, O, Child * PageBytes);
    If Ent > 0 Then
      Begin
      E := PByteP(PtrUInt(Ents) + (Ent - 1) * (KL + 4));
      PutL(Pg, O + 4, PLong(PtrUInt(E) + KL)^);
      Move(E^, Pg[O + 8], KL);
      End;
    End;

  Procedure InitPage(Var Pg: Page1024; N: Word);
    Var
      s: Word;

    Begin
    FillChar(Pg, SizeOf(Pg), 0);
    PutW(Pg, 0, N);
    For s := 0 to MK Do
      PutW(Pg, 2 + 2 * s, Base + s * ItemSize);
    End;

  {keys First..First+Count-1 (in order) as a tree of height Ht; returns its page}
  Function BuildRange(First, Count: LongInt; Ht: Word): LongInt;
    Var
      Pg: Page1024;
      s, c: LongInt;
      Tot, Bs, Ex, Sz2, Pos: LongInt;
      Kids: Array[0..255] of LongInt;

    Begin
    If Err <> 0 Then
      Begin
      BuildRange := 0;
      Exit;
      End;
    If Ht = 1 Then
      Begin
      InitPage(Pg, Count);
      For s := 0 to Count - 1 Do
        PutItem(Pg, s, 0, EntNo(First + s));
      BuildRange := Emit(Pg);
      Exit;
      End;
    c := (Count + 1 + Cap[Ht - 1]) Div (Cap[Ht - 1] + 1);
    If c < 2 Then
      c := 2;
    Tot := Count - (c - 1);
    Bs := Tot Div c;
    Ex := Tot Mod c;
    Pos := First;
    For s := 0 to c - 1 Do
      Begin
      If s < Ex Then
        Sz2 := Bs + 1
      Else
        Sz2 := Bs;
      Kids[s] := BuildRange(Pos, Sz2, Ht - 1);
      Pos := Pos + Sz2 + 1;                {skip the separator}
      End;
    InitPage(Pg, c - 1);
    Pos := First;
    For s := 0 to c - 1 Do
      Begin
      If s < Ex Then
        Sz2 := Bs + 1
      Else
        Sz2 := Bs;
      Pos := Pos + Sz2;
      If s < c - 1 Then
        PutItem(Pg, s, Kids[s], EntNo(Pos))
      Else
        PutItem(Pg, s, Kids[s], 0);
      Inc(Pos);
      End;
    BuildRange := Emit(Pg);
    End;

  Begin
  WError := 0;
  Total := DB.NumberOfRecords;
  Decs := 0;
  KL := KeyLen;
  Kind := 'C';
  If Total > 0 Then
    Begin
    DB.GetRecord(1);
    Err := EvalExpr(DB, KeyExpr, V);
    If Err <> 0 Then
      Begin
      WError := Err;
      Exit;
      End;
    Kind := V.Kind;
    If (KL = 0) and (Kind = 'C') Then
      KL := Length(V.S);
    If Kind = 'D' Then
      KL := 8;
    If Kind = 'N' Then
      Begin
      Decs := Dec;
      Upr := Upper(StripBoth(KeyExpr, ' '));
      For FldNo := 1 to DB.DB^.NumFields Do
        If (DB.DB^.DBFields[FldNo].FldType = 'N') and (Upper(DB.FieldName(FldNo)) = Upr) Then
          Begin
          KL := DB.DB^.DBFields[FldNo].Lgth;
          Decs := DB.DB^.DBFields[FldNo].Decimals;
          End;
      End;
    End;
  If (Kind <> 'C') and (Kind <> 'N') and (Kind <> 'D') Then
    Begin
    WError := 1190;
    Exit;
    End;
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
  ItemSize := KL + 8;
  MK := ((PageBytes - 2) Div (KL + 10) - 1) And $FFFE;     {even, as Clipper and Harbour have it}
  Base := 2 + 2 * (MK + 1);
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
        If Kind = 'C' Then
          Err := EvalKey(DB, KeyExpr, KL, Key)
        Else
          Begin
          Err := EvalExpr(DB, KeyExpr, V);
          If Err = 0 Then
            Begin
            If Kind = 'N' Then
              NS := NtxNumKey(V.N, KL, Decs)
            Else
              NS := V.S;
            If ((V.Kind <> Kind) or (Length(NS) <> KL)) Then
              Err := 1191                    {number too wide for the key, or the type changes}
            Else
              Move(NS[1], Key, KL);
            End;
          End;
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
  {capacity of a tree of height h}
  Cap[1] := MK;
  For j := 2 to 40 Do
    Cap[j] := (MK + 1) * Cap[j - 1] + MK;
  Height := 1;
  While Cap[Height] < Kept Do
    Inc(Height);
  W^.FName := W^.NtxName + '.NTX';
  For j := 1 to Length(W^.NtxName) Do
    If W^.NtxName[j] <> UpCase(W^.NtxName[j]) Then
      W^.FName := W^.NtxName + '.ntx';
  mfAssign(W^.F, W^.FName);
  Err := IoResult;
  If Err = 0 Then
    Begin
    FileMode := fmReadWrite + fmDenyNone;
    mfRewrite(W^.F, PageBytes);
    Err := IoResult;
    End;
  If Err = 0 Then
    Begin
    FillChar(H, SizeOf(H), 0);
    BlockWrite(W^.F, H, 1);                 {header, rewritten at the end}
    Err := IoResult;
    NextPage := 1;
    End;
  Root := 0;
  If Err = 0 Then
    Root := BuildRange(1, Kept, Height);
  FreeMem(Src, OrdSz);
  FreeMem(Dst, OrdSz);
  FreeMem(Ents, Sz);
  If Err = 0 Then
    Begin
    FillChar(H, SizeOf(H), 0);
    PutW(H, 0, 6);
    PutW(H, 2, 25);
    PutL(H, 4, Root * PageBytes);
    PutW(H, 12, ItemSize);
    PutW(H, 14, KL);
    PutW(H, 16, Decs);
    PutW(H, 18, MK);
    PutW(H, 20, MK Div 2);
    For j := 1 to Length(KeyExpr) Do
      H[22 + j - 1] := Ord(KeyExpr[j]);
    Seek(W^.F, 0);
    BlockWrite(W^.F, H, 1);
    Err := IoResult;
    End;
  If Err = 0 Then
    Begin
    Close(W^.F);
    Err := IoResult;
    End;
  If Err <> 0 Then
    WError := Err;
  End;

End.
