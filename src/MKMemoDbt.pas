{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit MKMemoDbt;       {dBase DBT Memo Files}

{$I MKB.Def}

{
     MKMemoDbt - the memo files of dBase: .DBT.

     Dbt3MemoObj   dBase III (and III Plus), tables of version $83.
       Blocks of 512 bytes.  The header (block 0) holds the number of the next free block in
       its first four bytes (little endian).  A memo is its text followed by two $1A bytes
       and is stored from a block on; a reader stops at the first $1A, so the text cannot
       hold that byte (WriteMemo refuses it, error 1050).  The length is not stored.
       Checked on test.dbt (DBD::XBase) and on files made by Harbour.

     Dbt4MemoObj   dBase IV and dBase for Windows, tables of version $8B and $8C.
       The header holds the next free block (4 bytes), the file name (at 8) and the block size
       (2 bytes at 20).  Every memo starts with $FF $FF $08 $00, then its length as four
       bytes little endian, counted with these 8 bytes, then the text.  A memo can hold any
       byte.  Checked on qaid.DBT (dBase for Windows).

     Both take a Ref (MemoRefType) from the memo field of the record: ten characters of text
     with the block number, blank when there is no memo.
}

Interface

Uses MKMemoAbs, MKMemoBlk;

Type
  Dbt3MemoObj = Object(BlockMemoObj)
    Function  GetFormat: MemoFormatType; Virtual;
    Procedure SetBlockSize(BS: Word); Virtual;                {a dBase III file has 512 byte blocks}
    Function  FirstMemoBlock: LongInt; Virtual;
    Function  ParseHeader: Boolean; Virtual;
    Procedure BuildHeader; Virtual;
    Function  BlocksFor(Len: LongInt): LongInt; Virtual;
    Function  BlocksUsed(Len: LongInt): LongInt; Virtual;
    Function  FindLength(Var Ref: MemoRefType): LongInt; Virtual;
    Function  GetBytes(Var Ref: MemoRefType; Var Buf; BufSize: LongInt): LongInt; Virtual;
    Procedure PutBytes(Var Ref: MemoRefType; Var Buf; Len: LongInt); Virtual;
    Function  Scan(Block: LongInt; Var Buf; BufSize: LongInt): LongInt;   {internal}
    End;

  Dbt3MemoPtr = ^Dbt3MemoObj;

  Dbt4MemoObj = Object(BlockMemoObj)
    Function  GetFormat: MemoFormatType; Virtual;
    Function  FirstMemoBlock: LongInt; Virtual;
    Function  ParseHeader: Boolean; Virtual;
    Procedure BuildHeader; Virtual;
    Function  BlocksFor(Len: LongInt): LongInt; Virtual;
    Function  FindLength(Var Ref: MemoRefType): LongInt; Virtual;
    Function  GetBytes(Var Ref: MemoRefType; Var Buf; BufSize: LongInt): LongInt; Virtual;
    Procedure PutBytes(Var Ref: MemoRefType; Var Buf; Len: LongInt); Virtual;
    End;

  Dbt4MemoPtr = ^Dbt4MemoObj;


Implementation

Type
  PByteP = ^Byte;
  PLong = ^LongInt;


{ ---- dBase III ---- }

Function Dbt3MemoObj.GetFormat: MemoFormatType;
  Begin
  GetFormat := mfDbt3;
  End;


Procedure Dbt3MemoObj.SetBlockSize(BS: Word);
  Begin
  End;


Function Dbt3MemoObj.FirstMemoBlock: LongInt;
  Begin
  FirstMemoBlock := 1;
  End;


Function Dbt3MemoObj.ParseHeader: Boolean;
  Begin
  B^.BlockSize := 512;
  B^.NextBlock := PLong(@B^.Hdr[0])^;
  ParseHeader := (B^.NextBlock >= 1);
  End;


Procedure Dbt3MemoObj.BuildHeader;
  Begin
  PLong(@B^.Hdr[0])^ := B^.NextBlock;
  End;


{text and two terminator bytes}
Function Dbt3MemoObj.BlocksFor(Len: LongInt): LongInt;
  Begin
  BlocksFor := (Len + 2 + 511) Div 512;
  End;


{Harbour stores a memo of 511 bytes, or 1023 and so on, in one block less because it keeps only
 one of the two terminators then: count that way for a memo that is there already, so that nothing
 beyond its blocks is overwritten}
Function Dbt3MemoObj.BlocksUsed(Len: LongInt): LongInt;
  Begin
  BlocksUsed := (Len + 1 + 511) Div 512;
  End;


{walk from Block to the first $1A (or the end of the file), copy up to BufSize bytes; returns the length}
Function Dbt3MemoObj.Scan(Block: LongInt; Var Buf; BufSize: LongInt): LongInt;
  Var
    Pos, Total, Got, i, Room, Take: LongInt;
    Chunk: Array[0..4095] of Byte;
    Found: Boolean;

  Begin
  Pos := BlockPos(Block);
  Total := 0;
  Found := False;
  While (Not Found) and (MemoError = 0) Do
    Begin
    Got := ReadAt(Pos, Chunk, SizeOf(Chunk));
    If (Got = 0) or (MemoError <> 0) Then
      Break;
    i := 0;
    While (i < Got) and (Chunk[i] <> $1A) Do
      Inc(i);
    If i < Got Then
      Found := True;
    Room := BufSize - Total;
    If Room > 0 Then
      Begin
      Take := i;
      If Take > Room Then
        Take := Room;
      Move(Chunk[0], PByteP(PtrUInt(@Buf) + Total)^, Take);
      End;
    Inc(Total, i);
    Inc(Pos, Got);
    End;
  Scan := Total;
  End;


Function Dbt3MemoObj.FindLength(Var Ref: MemoRefType): LongInt;
  Var
    Dummy: Byte;

  Begin
  FindLength := Scan(Ref.Block, Dummy, 0);
  End;


Function Dbt3MemoObj.GetBytes(Var Ref: MemoRefType; Var Buf; BufSize: LongInt): LongInt;
  Var
    Total: LongInt;

  Begin
  Total := Scan(Ref.Block, Buf, BufSize);
  Ref.Len := Total;
  If Total > BufSize Then
    GetBytes := BufSize
  Else
    GetBytes := Total;
  End;


Procedure Dbt3MemoObj.PutBytes(Var Ref: MemoRefType; Var Buf; Len: LongInt);
  Var
    Tail: Array[0..1] of Byte;
    Head: Byte;
    i: LongInt;

  Begin
  For i := 0 to Len - 1 Do
    If PByteP(PtrUInt(@Buf) + i)^ = $1A Then
      Begin
      MemoError := 1050;                       {a dBase III memo cannot hold $1A}
      Exit;
      End;
  Tail[0] := $1A;
  Tail[1] := $1A;
  Head := 0;
  WriteFramed(Ref.Block, Head, 0, Buf, Len, Tail, 2, BlocksFor(Len));
  Ref.Len := Len;
  End;


{ ---- dBase IV and dBase for Windows ---- }

Function Dbt4MemoObj.GetFormat: MemoFormatType;
  Begin
  GetFormat := mfDbt4;
  End;


Function Dbt4MemoObj.FirstMemoBlock: LongInt;
  Begin
  FirstMemoBlock := 1;
  End;


Function Dbt4MemoObj.ParseHeader: Boolean;
  Begin
  B^.NextBlock := PLong(@B^.Hdr[0])^;
  B^.BlockSize := B^.Hdr[20] + B^.Hdr[21] * 256;
  ParseHeader := (B^.NextBlock >= 1) and (B^.BlockSize >= 16);
  End;


Procedure Dbt4MemoObj.BuildHeader;
  Var
    i: Word;
    N: String;

  Begin
  PLong(@B^.Hdr[0])^ := B^.NextBlock;
  B^.Hdr[20] := B^.BlockSize And $FF;
  B^.Hdr[21] := B^.BlockSize Shr 8;
  If (B^.Hdr[8] = 0) and (B^.Hdr[18] = 0) and (B^.Hdr[19] = 0) Then
    Begin
    {a new file: the name of the table (8 characters), and the two bytes dBase for Windows wrote}
    N := B^.MemoName;
    i := Length(N);
    While (i > 0) and (N[i] <> '/') and (N[i] <> '\') Do
      Dec(i);
    N := Copy(N, i + 1, 8);
    For i := 1 to Length(N) Do
      B^.Hdr[7 + i] := Ord(UpCase(N[i]));
    B^.Hdr[18] := 2;
    B^.Hdr[19] := 1;
    End;
  End;


{text and the 8 bytes in front of it}
Function Dbt4MemoObj.BlocksFor(Len: LongInt): LongInt;
  Begin
  BlocksFor := (Len + 8 + B^.BlockSize - 1) Div B^.BlockSize;
  End;


Function Dbt4MemoObj.FindLength(Var Ref: MemoRefType): LongInt;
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
  L := PLong(@H[4])^;
  If (H[0] <> $FF) or (H[1] <> $FF) or (L < 8) or (BlockPos(Ref.Block) + L > FileLength) Then
    Begin
    MemoError := 1150;                          {not the start of a memo}
    Exit;
    End;
  FindLength := L - 8;
  End;


Function Dbt4MemoObj.GetBytes(Var Ref: MemoRefType; Var Buf; BufSize: LongInt): LongInt;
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


Procedure Dbt4MemoObj.PutBytes(Var Ref: MemoRefType; Var Buf; Len: LongInt);
  Var
    Head: Array[0..7] of Byte;
    Tail: Byte;

  Begin
  Head[0] := $FF;
  Head[1] := $FF;
  Head[2] := 8;
  Head[3] := 0;
  PLong(@Head[4])^ := Len + 8;
  Tail := 0;
  WriteFramed(Ref.Block, Head, 8, Buf, Len, Tail, 0, BlocksFor(Len));
  Ref.Len := Len;
  End;


End.
