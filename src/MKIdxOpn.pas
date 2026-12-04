{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit MKIdxOpn;       {Open an index of any format}
{$I MKB.Def}

{
     MKIdxOpn - makes the right descendant of AbsIdxObj for an index file, the way MKMsgOpn
     does for message bases.  Program against AbsIdxPtr and the format is a detail:

       If OpenIdxFile(Idx, 'PEOPLE', True) Then      (PEOPLE.CDX, .MDX, .NDX, .NTX or .NSX)
         Begin
         Idx^.SelectTag(Idx^.FindTag('NAME'));
         Idx^.SeekFirst;
         ...
         CloseIdxFile(Idx);
         End;

     The format comes from the extension when the name has one, otherwise from the files that
     are on disk, looked for in the order CDX, MDX, NSX, NTX, NDX (either case).  A new index
     is made with NewIdxObj(Format, Name), AddTag and Build.
}

Interface

Uses MKIdxAbs;

Function  NewIdxObj(Fmt: IdxFormatType; Nm: String): AbsIdxPtr;      {Nil for ifNone}
Function  IdxFormatOfName(Nm: String): IdxFormatType;                {ifNone if there is no such file}
Function  IdxBaseName(Nm: String): String;                          {Nm without a known extension}
Function  OpenIdxFile(Var Idx: AbsIdxPtr; Nm: String; ReadOnly: Boolean): Boolean;
Function  CloseIdxFile(Var Idx: AbsIdxPtr): Boolean;                 {close, free, Idx := Nil}
Function  IdxFormatName(Fmt: IdxFormatType): String;                 {'NDX', 'MDX', ...}


Implementation

Uses MKIdxNdx, MKIdxMdx, MKIdxCdx, MKIdxNtx, MKIdxNsx, MKFile;


Function IdxFormatName(Fmt: IdxFormatType): String;
  Begin
  Case Fmt Of
    ifNdx: IdxFormatName := 'NDX';
    ifMdx: IdxFormatName := 'MDX';
    ifCdx: IdxFormatName := 'CDX';
    ifNtx: IdxFormatName := 'NTX';
    ifNsx: IdxFormatName := 'NSX';
  Else
    IdxFormatName := '';
  End;
  End;


Function LowerStr(S: String): String;
  Var
    i: Word;

  Begin
  For i := 1 to Length(S) Do
    If (S[i] >= 'A') and (S[i] <= 'Z') Then
      S[i] := Chr(Ord(S[i]) + 32);
  LowerStr := S;
  End;


Function UpStr(S: String): String;
  Var
    i: Word;

  Begin
  For i := 1 to Length(S) Do
    S[i] := UpCase(S[i]);
  UpStr := S;
  End;


{the format a known extension stands for}
Function FormatOfExt(Ext: String): IdxFormatType;
  Var
    f: IdxFormatType;

  Begin
  FormatOfExt := ifNone;
  Ext := UpStr(Ext);
  For f := ifNdx to ifNsx Do
    If Ext = IdxFormatName(f) Then
      FormatOfExt := f;
  End;


Function IdxBaseName(Nm: String): String;
  Var
    i: Word;

  Begin
  IdxBaseName := Nm;
  i := Length(Nm);
  While (i > 0) and (Nm[i] <> '.') and (Nm[i] <> '/') and (Nm[i] <> '\') Do
    Dec(i);
  If (i > 0) and (Nm[i] = '.') Then
    If FormatOfExt(Copy(Nm, i + 1, 10)) <> ifNone Then
      IdxBaseName := Copy(Nm, 1, i - 1);
  End;


Function IdxFormatOfName(Nm: String): IdxFormatType;
  Var
    i: Word;
    Base: String;
    f: IdxFormatType;
    Order: Array[1..5] of IdxFormatType;

  Begin
  IdxFormatOfName := ifNone;
  i := Length(Nm);
  While (i > 0) and (Nm[i] <> '.') and (Nm[i] <> '/') and (Nm[i] <> '\') Do
    Dec(i);
  If (i > 0) and (Nm[i] = '.') and (FormatOfExt(Copy(Nm, i + 1, 10)) <> ifNone) Then
    Begin
    IdxFormatOfName := FormatOfExt(Copy(Nm, i + 1, 10));
    Exit;
    End;
  Base := Nm;
  Order[1] := ifCdx;
  Order[2] := ifMdx;
  Order[3] := ifNsx;
  Order[4] := ifNtx;
  Order[5] := ifNdx;
  For i := 1 to 5 Do
    Begin
    f := Order[i];
    If mfFileExists(Base + '.' + IdxFormatName(f)) or mfFileExists(Base + '.' + LowerStr(IdxFormatName(f))) Then
      Begin
      IdxFormatOfName := f;
      Exit;
      End;
    End;
  End;


Function NewIdxObj(Fmt: IdxFormatType; Nm: String): AbsIdxPtr;
  Begin
  Nm := IdxBaseName(Nm);
  Case Fmt Of
    ifNdx: NewIdxObj := New(NdxIdxPtr, Init(Nm));
    ifMdx: NewIdxObj := New(MdxIdxPtr, Init(Nm));
    ifCdx: NewIdxObj := New(CdxIdxPtr, Init(Nm));
    ifNtx: NewIdxObj := New(NtxIdxPtr, Init(Nm));
    ifNsx: NewIdxObj := New(NsxIdxPtr, Init(Nm));
  Else
    NewIdxObj := Nil;
  End;
  End;


Function OpenIdxFile(Var Idx: AbsIdxPtr; Nm: String; ReadOnly: Boolean): Boolean;
  Var
    Fmt: IdxFormatType;

  Begin
  OpenIdxFile := False;
  Idx := Nil;
  Fmt := IdxFormatOfName(Nm);
  If Fmt = ifNone Then
    Exit;
  Idx := NewIdxObj(Fmt, Nm);
  If Idx = Nil Then
    Exit;
  If ReadOnly Then
    Idx^.OpenIdxRead
  Else
    Idx^.OpenIdx;
  If Idx^.IdxError <> 0 Then
    Begin
    Dispose(Idx, Done);
    Idx := Nil;
    Exit;
    End;
  OpenIdxFile := True;
  End;


Function CloseIdxFile(Var Idx: AbsIdxPtr): Boolean;
  Begin
  If Idx = Nil Then
    CloseIdxFile := False
  Else
    Begin
    Idx^.CloseIdx;
    CloseIdxFile := (Idx^.IdxError = 0);
    Dispose(Idx, Done);
    Idx := Nil;
    End;
  End;


End.
