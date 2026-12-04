{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit MKMemoOpn;       {Open the memo file of a table}

{$I MKB.Def}

{
     MKMemoOpn - makes the right descendant of AbsMemoObj for a table, as MKIdxOpn does for an index.

     The format comes from the version byte of the DBF header:
         $83             dBase III Plus with memo   .DBT
         $8B, $8E        dBase IV with memo         .DBT
         $04, $8C        dBase for Windows          .DBT
         $F5             FoxPro 2 with memo         .FPT
         $30 to $32      Visual FoxPro              .FPT
         $E5             Six / Apollo / Harbour     .SMT
     A .DBT of the first kind is told from one of the second kind by its header, and when the
     version says nothing the files on disk decide (.FPT, then .DBT, then .SMT).

       If OpenMemoFile(Memo, 'ROOMS', Ver, True) Then ...      (the name has no extension)
       CreateMemoFile(Memo, 'ROOMS', mfDbt3)
       CloseMemoFile(Memo)
}

Interface

Uses MKMemoAbs;

Function  NewMemoObj(Fmt: MemoFormatType; Nm: String): AbsMemoPtr;      {Nil for mfNone}
Function  MemoFormatForVersion(Version: Byte): MemoFormatType;           {mfNone when the version has none}
Function  MemoFormatOfName(Nm: String; Version: Byte): MemoFormatType;   {the format of the file that is there}
Function  OpenMemoFile(Var Memo: AbsMemoPtr; Nm: String; Version: Byte; ReadOnly: Boolean): Boolean;
Function  CreateMemoFile(Var Memo: AbsMemoPtr; Nm: String; Fmt: MemoFormatType): Boolean;
Function  CloseMemoFile(Var Memo: AbsMemoPtr): Boolean;                  {close, free, Memo := Nil}
Function  MemoFormatName(Fmt: MemoFormatType): String;                   {'DBT III', 'DBT IV', 'FPT', 'SMT'}


Implementation

Uses MKMemoDbt, MKMemoFpt, MKMemoSmt, MKFile;


Function MemoFormatName(Fmt: MemoFormatType): String;
  Begin
  Case Fmt Of
    mfDbt3: MemoFormatName := 'DBT III';
    mfDbt4: MemoFormatName := 'DBT IV';
    mfFpt: MemoFormatName := 'FPT';
    mfSmt: MemoFormatName := 'SMT';
  Else
    MemoFormatName := '';
  End;
  End;


Function NewMemoObj(Fmt: MemoFormatType; Nm: String): AbsMemoPtr;
  Begin
  Case Fmt Of
    mfDbt3: NewMemoObj := New(Dbt3MemoPtr, Init(Nm));
    mfDbt4: NewMemoObj := New(Dbt4MemoPtr, Init(Nm));
    mfFpt: NewMemoObj := New(FptMemoPtr, Init(Nm));
    mfSmt: NewMemoObj := New(SmtMemoPtr, Init(Nm));
  Else
    NewMemoObj := Nil;
  End;
  End;


Function MemoFormatForVersion(Version: Byte): MemoFormatType;
  Begin
  Case Version Of
    $83: MemoFormatForVersion := mfDbt3;
    $8B, $8E, $04, $8C: MemoFormatForVersion := mfDbt4;
    $F5, $30, $31, $32: MemoFormatForVersion := mfFpt;
    $E5: MemoFormatForVersion := mfSmt;
  Else
    MemoFormatForVersion := mfNone;
  End;
  End;


Function HasFile(Nm, Ext: String): String;
  Var
    L: String;
    i: Word;

  Begin
  L := '';
  For i := 1 to Length(Ext) Do
    L := L + Chr(Ord(Ext[i]) + 32);
  If mfFileExists(Nm + '.' + Ext) Then
    HasFile := Nm + '.' + Ext
  Else
    If mfFileExists(Nm + '.' + L) Then
      HasFile := Nm + '.' + L
    Else
      HasFile := '';
  End;


{a .DBT of dBase IV has its block size in the header and $FF $FF at the start of the first memo}
Function LooksLikeDbt4(FileName: String): Boolean;
  Var
    F: File;
    H: Array[0..511] of Byte;
    M: Array[0..1] of Byte;
    Got: LongInt;
    BS: LongInt;

  Begin
  LooksLikeDbt4 := False;
  mfAssign(F, FileName);
  FileMode := fmReadOnly + fmDenyNone;
  mfReset(F, 1);
  If IoResult <> 0 Then
    Exit;
  FillChar(H, SizeOf(H), 0);
  BlockRead(F, H, SizeOf(H), Got);
  If (IoResult = 0) and (Got >= 24) Then
    Begin
    BS := H[20] + H[21] * 256;
    If (BS >= 16) and (FileSize(F) >= BS + 2) Then
      Begin
      Seek(F, BS);
      BlockRead(F, M, 2, Got);
      If (IoResult = 0) and (Got = 2) and (M[0] = $FF) and (M[1] = $FF) Then
        LooksLikeDbt4 := True;
      End;
    End;
  Close(F);
  If IoResult <> 0 Then;
  End;


Function MemoFormatOfName(Nm: String; Version: Byte): MemoFormatType;
  Var
    Fmt: MemoFormatType;
    Dbt: String;

  Begin
  Fmt := MemoFormatForVersion(Version);
  Dbt := HasFile(Nm, 'DBT');
  If ((Fmt = mfDbt3) or (Fmt = mfDbt4)) and (Dbt <> '') Then
    Begin
    If LooksLikeDbt4(Dbt) Then
      MemoFormatOfName := mfDbt4
    Else
      If Fmt = mfDbt4 Then
        MemoFormatOfName := mfDbt4                  {an empty dBase IV file has no memo to look at yet}
      Else
        MemoFormatOfName := mfDbt3;
    Exit;
    End;
  If (Fmt = mfFpt) and (HasFile(Nm, 'FPT') <> '') Then
    Begin
    MemoFormatOfName := Fmt;
    Exit;
    End;
  If (Fmt = mfSmt) and (HasFile(Nm, 'SMT') <> '') Then
    Begin
    MemoFormatOfName := Fmt;
    Exit;
    End;
  {the version does not say, or the file it names is not there: see what is}
  If HasFile(Nm, 'FPT') <> '' Then
    MemoFormatOfName := mfFpt
  Else
    If Dbt <> '' Then
      Begin
      If LooksLikeDbt4(Dbt) Then
        MemoFormatOfName := mfDbt4
      Else
        MemoFormatOfName := mfDbt3;
      End
    Else
      If HasFile(Nm, 'SMT') <> '' Then
        MemoFormatOfName := mfSmt
      Else
        MemoFormatOfName := mfNone;
  End;


Function OpenMemoFile(Var Memo: AbsMemoPtr; Nm: String; Version: Byte; ReadOnly: Boolean): Boolean;
  Var
    Fmt: MemoFormatType;

  Begin
  OpenMemoFile := False;
  Memo := Nil;
  Fmt := MemoFormatOfName(Nm, Version);
  If Fmt = mfNone Then
    Exit;
  Memo := NewMemoObj(Fmt, Nm);
  If Memo = Nil Then
    Exit;
  If ReadOnly Then
    Memo^.OpenMemoRead
  Else
    Memo^.OpenMemo;
  If Memo^.MemoError <> 0 Then
    Begin
    Dispose(Memo, Done);
    Memo := Nil;
    Exit;
    End;
  OpenMemoFile := True;
  End;


Function CreateMemoFile(Var Memo: AbsMemoPtr; Nm: String; Fmt: MemoFormatType): Boolean;
  Begin
  CreateMemoFile := False;
  Memo := NewMemoObj(Fmt, Nm);
  If Memo = Nil Then
    Exit;
  Memo^.CreateMemo;
  If Memo^.MemoError <> 0 Then
    Begin
    Dispose(Memo, Done);
    Memo := Nil;
    Exit;
    End;
  CreateMemoFile := True;
  End;


Function CloseMemoFile(Var Memo: AbsMemoPtr): Boolean;
  Begin
  If Memo = Nil Then
    CloseMemoFile := False
  Else
    Begin
    Memo^.CloseMemo;
    CloseMemoFile := (Memo^.MemoError = 0);
    Dispose(Memo, Done);
    Memo := Nil;
    End;
  End;


End.
