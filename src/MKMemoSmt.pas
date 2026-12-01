{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit MKMemoSmt;       {Six SMT Memo Files}

{$I MKB.Def}

{
     MKMemoSmt - the memo files of Six / Apollo and of Harbour's DBFNSX: .SMT.

     The header (512 bytes) holds, little endian: the number of the next free block (4 bytes at 0),
     the block size (4 bytes at 4, 64 by default) and the text SIxMemo (at 8).  Memos follow from
     the first block after the header on, as plain data in blocks with nothing in front of it.
     What the other formats keep in front of the data, the type and the length, is in the memo field
     of the record here: ten bytes, the type (2 bytes, 1 = text), the length (4 bytes) and the
     block (4 bytes), all little endian; ten blanks when there is no memo.

     Checked on files made by Harbour 3.0.0 (there is no file from Six itself to check against).
}

Interface

Uses MKMemoAbs, MKMemoBlk;

Type
  SmtMemoObj = Object(BlockMemoObj)
    Function  GetFormat: MemoFormatType; Virtual;
    Function  Ext: String; Virtual;
    Function  DefaultBlockSize: Word; Virtual;
    Function  ParseHeader: Boolean; Virtual;
    Procedure BuildHeader; Virtual;
    Procedure RefFromField(Var Fld; FldLen: Word; Var Ref: MemoRefType); Virtual;
    Procedure RefToField(Var Ref: MemoRefType; Var Fld; FldLen: Word); Virtual;
    Function  FindLength(Var Ref: MemoRefType): LongInt; Virtual;
    Function  GetBytes(Var Ref: MemoRefType; Var Buf; BufSize: LongInt): LongInt; Virtual;
    Procedure PutBytes(Var Ref: MemoRefType; Var Buf; Len: LongInt); Virtual;
    End;

  SmtMemoPtr = ^SmtMemoObj;


Implementation

Type
  PByteP = ^Byte;
  PLong = ^LongInt;


Function SmtMemoObj.GetFormat: MemoFormatType;
  Begin
  GetFormat := mfSmt;
  End;


Function SmtMemoObj.Ext: String;
  Begin
  Ext := 'SMT';
  End;


Function SmtMemoObj.DefaultBlockSize: Word;
  Begin
  DefaultBlockSize := 64;
  End;


Function SmtMemoObj.ParseHeader: Boolean;
  Var
    BS: LongInt;

  Begin
  B^.NextBlock := PLong(@B^.Hdr[0])^;
  BS := PLong(@B^.Hdr[4])^;
  If (BS >= 1) and (BS <= 32768) Then
    B^.BlockSize := BS
  Else
    B^.BlockSize := 0;
  ParseHeader := (B^.NextBlock >= 1) and (B^.BlockSize >= 1);
  End;


Procedure SmtMemoObj.BuildHeader;
  Begin
  PLong(@B^.Hdr[0])^ := B^.NextBlock;
  PLong(@B^.Hdr[4])^ := B^.BlockSize;
  Move('SIxMemo', B^.Hdr[8], 7);
  End;


{type, length and block in the field; blanks (or zeros) for no memo}
Procedure SmtMemoObj.RefFromField(Var Fld; FldLen: Word; Var Ref: MemoRefType);
  Var
    P: PByteP;
    i: Word;
    Empty: Boolean;

  Begin
  MemoError := 0;
  Ref.Block := 0;
  Ref.Len := 0;
  Ref.Kind := MemoKindText;
  If FldLen <> 10 Then
    Begin
    MemoError := 1050;                          {a Six memo field is ten bytes}
    Exit;
    End;
  P := @Fld;
  Empty := True;
  For i := 0 to 9 Do
    If (PByteP(PtrUInt(P) + i)^ <> 32) and (PByteP(PtrUInt(P) + i)^ <> 0) Then
      Empty := False;
  If Empty Then
    Exit;
  Ref.Kind := PByteP(P)^ + PByteP(PtrUInt(P) + 1)^ * 256;
  Ref.Len := PLong(PtrUInt(P) + 2)^;
  Ref.Block := PLong(PtrUInt(P) + 6)^;
  If (Ref.Block <= 0) or (Ref.Len < 0) Then
    Begin
    Ref.Block := 0;
    Ref.Len := 0;
    MemoError := 1060;
    End;
  End;


Procedure SmtMemoObj.RefToField(Var Ref: MemoRefType; Var Fld; FldLen: Word);
  Var
    P: PByteP;

  Begin
  MemoError := 0;
  If FldLen <> 10 Then
    Begin
    MemoError := 1050;
    Exit;
    End;
  P := @Fld;
  If Ref.Block <= 0 Then
    FillChar(Fld, 10, 32)
  Else
    Begin
    PByteP(P)^ := Ref.Kind And $FF;
    PByteP(PtrUInt(P) + 1)^ := Ref.Kind Shr 8;
    PLong(PtrUInt(P) + 2)^ := Ref.Len;
    PLong(PtrUInt(P) + 6)^ := Ref.Block;
    End;
  End;


{the length is in the field, not in the file}
Function SmtMemoObj.FindLength(Var Ref: MemoRefType): LongInt;
  Begin
  FindLength := 0;
  MemoError := 1050;
  End;


Function SmtMemoObj.GetBytes(Var Ref: MemoRefType; Var Buf; BufSize: LongInt): LongInt;
  Var
    N: LongInt;

  Begin
  GetBytes := 0;
  If Ref.Len < 0 Then
    Begin
    MemoError := 1050;
    Exit;
    End;
  N := Ref.Len;
  If N > BufSize Then
    N := BufSize;
  If BlockPos(Ref.Block) + Ref.Len > FileLength Then
    Begin
    MemoError := 1150;
    Exit;
    End;
  If N > 0 Then
    GetBytes := ReadAt(BlockPos(Ref.Block), Buf, N);
  End;


Procedure SmtMemoObj.PutBytes(Var Ref: MemoRefType; Var Buf; Len: LongInt);
  Var
    Head, Tail: Byte;

  Begin
  Head := 0;
  Tail := 0;
  If Ref.Kind = 0 Then
    Ref.Kind := MemoKindText;
  WriteFramed(Ref.Block, Head, 0, Buf, Len, Tail, 0, BlocksFor(Len));
  Ref.Len := Len;
  End;


End.
