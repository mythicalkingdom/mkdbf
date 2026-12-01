{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit MKMemoFpt;       {FoxPro FPT Memo Files}

{$I MKB.Def}

{
     MKMemoFpt - the memo files of FoxPro and Visual FoxPro: .FPT.

     The header (512 bytes) holds, big endian: the number of the next free block (4 bytes at 0)
     and the block size (2 bytes at 6, 64 by default).  Memos follow from the first block after the
     header on.  Every memo is a block header of 8 bytes, big endian: the type (0 binary data or
     picture, 1 text, 2 object) and the length, then the data.  The memo field of the record
     is ten characters of text with the block number in FoxPro 2, four bytes (little endian) in
     Visual FoxPro: the field length tells which.  Any byte can be in the data.

     Checked on afox5.FPT (a FoxPro 5 file from DBD::XBase) and on files made by Harbour.
}

Interface

Uses MKMemoAbs, MKMemoBlk;

Type
  FptMemoObj = Object(BlockMemoObj)
    Function  GetFormat: MemoFormatType; Virtual;
    Function  Ext: String; Virtual;
    Function  DefaultBlockSize: Word; Virtual;
    Function  ParseHeader: Boolean; Virtual;
    Procedure BuildHeader; Virtual;
    Function  BlocksFor(Len: LongInt): LongInt; Virtual;
    Function  FindLength(Var Ref: MemoRefType): LongInt; Virtual;
    Function  GetBytes(Var Ref: MemoRefType; Var Buf; BufSize: LongInt): LongInt; Virtual;
    Procedure PutBytes(Var Ref: MemoRefType; Var Buf; Len: LongInt); Virtual;
    End;

  FptMemoPtr = ^FptMemoObj;


Implementation

Type
  PByteP = ^Byte;


Function BE32(Var B; Ofs: Word): LongInt;
  Begin
  BE32 := (LongInt(PByteP(PtrUInt(@B) + Ofs)^) Shl 24) Or (LongInt(PByteP(PtrUInt(@B) + Ofs + 1)^) Shl 16) Or
          (LongInt(PByteP(PtrUInt(@B) + Ofs + 2)^) Shl 8) Or LongInt(PByteP(PtrUInt(@B) + Ofs + 3)^);
  End;

Procedure PutBE32(Var B; Ofs: Word; V: LongInt);
  Begin
  PByteP(PtrUInt(@B) + Ofs)^ := (V Shr 24) And $FF;
  PByteP(PtrUInt(@B) + Ofs + 1)^ := (V Shr 16) And $FF;
  PByteP(PtrUInt(@B) + Ofs + 2)^ := (V Shr 8) And $FF;
  PByteP(PtrUInt(@B) + Ofs + 3)^ := V And $FF;
  End;


Function FptMemoObj.GetFormat: MemoFormatType;
  Begin
  GetFormat := mfFpt;
  End;


Function FptMemoObj.Ext: String;
  Begin
  Ext := 'FPT';
  End;


Function FptMemoObj.DefaultBlockSize: Word;
  Begin
  DefaultBlockSize := 64;
  End;


Function FptMemoObj.ParseHeader: Boolean;
  Begin
  B^.NextBlock := BE32(B^.Hdr, 0);
  B^.BlockSize := B^.Hdr[6] * 256 + B^.Hdr[7];
  ParseHeader := (B^.NextBlock >= 1) and (B^.BlockSize >= 1);
  End;


Procedure FptMemoObj.BuildHeader;
  Begin
  PutBE32(B^.Hdr, 0, B^.NextBlock);
  B^.Hdr[6] := B^.BlockSize Shr 8;
  B^.Hdr[7] := B^.BlockSize And $FF;
  End;


{data and the 8 bytes in front of it}
Function FptMemoObj.BlocksFor(Len: LongInt): LongInt;
  Begin
  BlocksFor := (Len + 8 + B^.BlockSize - 1) Div B^.BlockSize;
  End;


Function FptMemoObj.FindLength(Var Ref: MemoRefType): LongInt;
  Var
    H: Array[0..7] of Byte;
    L: LongInt;

  Begin
  FindLength := 0;
  If ReadAt(BlockPos(Ref.Block), H, 8) < 8 Then
    Begin
    If MemoError = 0 Then
      MemoError := 1010;
    Exit;
    End;
  L := BE32(H, 4);
  If (L < 0) or (BlockPos(Ref.Block) + 8 + L > FileLength) or (BE32(H, 0) > 2) or (BE32(H, 0) < 0) Then
    Begin
    MemoError := 1150;                          {not the start of a memo}
    Exit;
    End;
  Ref.Kind := BE32(H, 0);
  FindLength := L;
  End;


Function FptMemoObj.GetBytes(Var Ref: MemoRefType; Var Buf; BufSize: LongInt): LongInt;
  Var
    Len, N: LongInt;

  Begin
  GetBytes := 0;
  Len := FindLength(Ref);
  If MemoError <> 0 Then
    Exit;
  Ref.Len := Len;
  N := Len;
  If N > BufSize Then
    N := BufSize;
  If N > 0 Then
    GetBytes := ReadAt(BlockPos(Ref.Block) + 8, Buf, N);
  End;


Procedure FptMemoObj.PutBytes(Var Ref: MemoRefType; Var Buf; Len: LongInt);
  Var
    Head: Array[0..7] of Byte;
    Tail: Byte;

  Begin
  If Ref.Kind > 2 Then
    Ref.Kind := MemoKindText;
  PutBE32(Head, 0, Ref.Kind);
  PutBE32(Head, 4, Len);
  Tail := 0;
  WriteFramed(Ref.Block, Head, 8, Buf, Len, Tail, 0, BlocksFor(Len));
  Ref.Len := Len;
  End;


End.
