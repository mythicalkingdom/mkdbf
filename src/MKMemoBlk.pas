{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit MKMemoBlk;       {Memo files made of numbered blocks}

{$I MKB.Def}

{
     MKMemoBlk - what the memo file formats have in common, as a layer between AbsMemoObj
     (MKMemoAbs) and the formats (MKMemoDbt, MKMemoFpt, MKMemoSmt).

     A memo file is a header of 512 bytes followed by blocks of a fixed size; a memo is
     stored from some block on, and takes as many blocks as it needs.  Blocks are
     numbered from the start of the file, so with 512 byte blocks the first memo is in
     block 1, with 64 byte blocks in block 8.  The header says which block comes next, and the
     block size where the format keeps one.

     This unit does the file handling, the numbering and the reuse of blocks:
       - a memo written again is stored where it was when it still fits;
       - the last memo of the file grows and shrinks at the end of the file;
       - anything else that does not fit goes to the end of the file, and the blocks it
         leaves are not reused (there is no free list: copy the table to get them back).
     The formats supply the hooks: the extension, the header, how many blocks a memo takes
     and how it is framed in them.
}

Interface

Uses MKMemoAbs;

Type
  MemoHdr = Array[0..511] of Byte;

Type
  BlkMemoRec = Record
    MemoName: String[128];
    FName: String[255];
    F: File;
    Opened: Boolean;
    ReadOnly: Boolean;
    BlockSize: Word;
    NextBlock: LongInt;
    Hdr: MemoHdr;                         {the header as it is in the file}
    End;

Type
  BlockMemoObj = Object(AbsMemoObj)
    B: ^BlkMemoRec;
    Constructor Init(Nm: String);
    Destructor Done; Virtual;
    Function  GetFileName: String; Virtual;
    Function  MemoFileExists: Boolean; Virtual;
    Procedure OpenMemo; Virtual;
    Procedure OpenMemoRead; Virtual;
    Procedure CreateMemo; Virtual;
    Procedure CloseMemo; Virtual;
    Function  IsOpen: Boolean; Virtual;
    Function  IsReadOnly: Boolean; Virtual;
    Function  GetBlockSize: Word; Virtual;
    Procedure SetBlockSize(BS: Word); Virtual;
    Function  GetNextBlock: LongInt; Virtual;
    Procedure RefFromField(Var Fld; FldLen: Word; Var Ref: MemoRefType); Virtual;
    Procedure RefToField(Var Ref: MemoRefType; Var Fld; FldLen: Word); Virtual;
    Function  MemoLength(Var Ref: MemoRefType): LongInt; Virtual;
    Function  ReadMemo(Var Ref: MemoRefType; Var Buf; BufSize: LongInt): LongInt; Virtual;
    Procedure WriteMemo(Var Ref: MemoRefType; Var Buf; Len: LongInt); Virtual;
    Procedure DeleteMemo(Var Ref: MemoRefType); Virtual;
    {the parts a format supplies}
    Function  Ext: String; Virtual;                          {'DBT', 'FPT', 'SMT'}
    Function  DefaultBlockSize: Word; Virtual;
    Function  FirstMemoBlock: LongInt; Virtual;              {block of the first memo of a new file}
    Function  ParseHeader: Boolean; Virtual;                 {B^.Hdr -> BlockSize, NextBlock; False if wrong}
    Procedure BuildHeader; Virtual;                          {BlockSize, NextBlock -> B^.Hdr}
    Function  BlocksFor(Len: LongInt): LongInt; Virtual;     {blocks a memo of Len bytes is given}
    Function  BlocksUsed(Len: LongInt): LongInt; Virtual;    {blocks an existing memo of Len bytes is sure to have; never more}
    Function  FindLength(Var Ref: MemoRefType): LongInt; Virtual;   {bytes of the memo at Ref.Block}
    Function  GetBytes(Var Ref: MemoRefType; Var Buf; BufSize: LongInt): LongInt; Virtual;
    Procedure PutBytes(Var Ref: MemoRefType; Var Buf; Len: LongInt); Virtual;
    {for the formats}
    Function  ReadAt(Pos: LongInt; Var Buf; N: LongInt): LongInt;
    Procedure WriteAt(Pos: LongInt; Var Buf; N: LongInt);
    Procedure WriteFramed(Block: LongInt; Var Head; HeadLen: Word; Var Buf; Len: LongInt;
                          Var Tail; TailLen: Word; Blocks: LongInt);
    Function  FileLength: LongInt;
    Procedure WriteHeader;
    Function  BlockPos(Block: LongInt): LongInt;
    End;


Implementation

Uses MKFile;

Type
  PByteP = ^Byte;
  PLong = ^LongInt;


Constructor BlockMemoObj.Init(Nm: String);
  Begin
  New(B);
  FillChar(B^, SizeOf(B^), 0);
  B^.MemoName := Nm;
  B^.BlockSize := DefaultBlockSize;
  MemoError := 0;
  End;


Destructor BlockMemoObj.Done;
  Begin
  MemoError := 0;
  If B^.Opened Then
    Begin
    Close(B^.F);
    MemoError := IoResult;
    End;
  Dispose(B);
  B := Nil;
  End;


Function BlockMemoObj.Ext: String;
  Begin
  Ext := 'DBT';
  End;


Function BlockMemoObj.DefaultBlockSize: Word;
  Begin
  DefaultBlockSize := 512;
  End;


Function BlockMemoObj.FirstMemoBlock: LongInt;
  Begin
  FirstMemoBlock := (512 + B^.BlockSize - 1) Div B^.BlockSize;
  End;


Function BlockMemoObj.ParseHeader: Boolean;
  Begin
  ParseHeader := False;
  End;


Procedure BlockMemoObj.BuildHeader;
  Begin
  End;


Function BlockMemoObj.BlocksFor(Len: LongInt): LongInt;
  Begin
  BlocksFor := (Len + B^.BlockSize - 1) Div B^.BlockSize;
  End;


Function BlockMemoObj.BlocksUsed(Len: LongInt): LongInt;
  Begin
  BlocksUsed := BlocksFor(Len);
  End;


Function BlockMemoObj.FindLength(Var Ref: MemoRefType): LongInt;
  Begin
  FindLength := 0;
  MemoError := memoErrNotSupported;
  End;


Function BlockMemoObj.GetBytes(Var Ref: MemoRefType; Var Buf; BufSize: LongInt): LongInt;
  Begin
  GetBytes := 0;
  MemoError := memoErrNotSupported;
  End;


Procedure BlockMemoObj.PutBytes(Var Ref: MemoRefType; Var Buf; Len: LongInt);
  Begin
  MemoError := memoErrNotSupported;
  End;


{ ---- the file ---- }

{name of the memo file: the table's name and the format's extension, in the case that is there}
Function MemoFileName(Base, Ext: String): String;
  Var
    i: Word;
    Lower: Boolean;
    LExt: String;

  Begin
  LExt := '';
  For i := 1 to Length(Ext) Do
    LExt := LExt + Chr(Ord(Ext[i]) + 32);
  If mfFileExists(Base + '.' + Ext) Then
    MemoFileName := Base + '.' + Ext
  Else
    If mfFileExists(Base + '.' + LExt) Then
      MemoFileName := Base + '.' + LExt
    Else
      Begin
      Lower := False;
      For i := 1 to Length(Base) Do
        If (Base[i] >= 'a') and (Base[i] <= 'z') Then
          Lower := True;
      If Lower Then
        MemoFileName := Base + '.' + LExt
      Else
        MemoFileName := Base + '.' + Ext;
      End;
  End;


Function BlockMemoObj.GetFileName: String;
  Begin
  If B^.FName = '' Then
    GetFileName := MemoFileName(B^.MemoName, Ext)
  Else
    GetFileName := B^.FName;
  End;


Function BlockMemoObj.MemoFileExists: Boolean;
  Begin
  MemoFileExists := mfFileExists(MemoFileName(B^.MemoName, Ext));
  End;


Function BlockMemoObj.IsOpen: Boolean;
  Begin
  IsOpen := B^.Opened;
  End;


Function BlockMemoObj.IsReadOnly: Boolean;
  Begin
  IsReadOnly := B^.ReadOnly;
  End;


Function BlockMemoObj.GetBlockSize: Word;
  Begin
  GetBlockSize := B^.BlockSize;
  End;


Procedure BlockMemoObj.SetBlockSize(BS: Word);
  Begin
  If (BS >= 16) and Not B^.Opened Then
    B^.BlockSize := BS;
  End;


Function BlockMemoObj.GetNextBlock: LongInt;
  Begin
  GetNextBlock := B^.NextBlock;
  End;


Function BlockMemoObj.BlockPos(Block: LongInt): LongInt;
  Begin
  BlockPos := Block * B^.BlockSize;
  End;


Function BlockMemoObj.FileLength: LongInt;
  Begin
  FileLength := FileSize(B^.F);
  End;


{read N bytes at byte position Pos; returns how many there were}
Function BlockMemoObj.ReadAt(Pos: LongInt; Var Buf; N: LongInt): LongInt;
  Var
    Got: LongInt;

  Begin
  Got := 0;
  If N > 0 Then
    Begin
    Seek(B^.F, Pos);
    MemoError := IoResult;
    If MemoError = 0 Then
      Begin
      BlockRead(B^.F, Buf, N, Got);
      MemoError := IoResult;
      End;
    End;
  If MemoError <> 0 Then
    Got := 0;
  ReadAt := Got;
  End;


Procedure BlockMemoObj.WriteAt(Pos: LongInt; Var Buf; N: LongInt);
  Begin
  If (N > 0) and (MemoError = 0) Then
    Begin
    Seek(B^.F, Pos);
    MemoError := IoResult;
    If MemoError = 0 Then
      Begin
      BlockWrite(B^.F, Buf, N);
      MemoError := IoResult;
      End;
    End;
  End;


{write head, data and tail at Block, then zeros up to the end of Blocks blocks}
Procedure BlockMemoObj.WriteFramed(Block: LongInt; Var Head; HeadLen: Word; Var Buf; Len: LongInt;
                                   Var Tail; TailLen: Word; Blocks: LongInt);
  Var
    Pos, Total, Pad, Chunk: LongInt;
    Zero: Array[0..511] of Byte;

  Begin
  Pos := BlockPos(Block);
  Total := Blocks * B^.BlockSize;
  WriteAt(Pos, Head, HeadLen);
  WriteAt(Pos + HeadLen, Buf, Len);
  WriteAt(Pos + HeadLen + Len, Tail, TailLen);
  Pad := Total - HeadLen - Len - TailLen;
  Pos := Pos + HeadLen + Len + TailLen;
  FillChar(Zero, SizeOf(Zero), 0);
  While (Pad > 0) and (MemoError = 0) Do
    Begin
    Chunk := Pad;
    If Chunk > SizeOf(Zero) Then
      Chunk := SizeOf(Zero);
    WriteAt(Pos, Zero, Chunk);
    Inc(Pos, Chunk);
    Dec(Pad, Chunk);
    End;
  End;


Procedure BlockMemoObj.WriteHeader;
  Begin
  If MemoError <> 0 Then
    Exit;
  BuildHeader;
  WriteAt(0, B^.Hdr, SizeOf(B^.Hdr));
  End;


Procedure BlockMemoObj.OpenMemo;
  Begin
  MemoError := 0;
  If B^.Opened Then
    Begin
    MemoError := 1200;
    Exit;
    End;
  B^.FName := MemoFileName(B^.MemoName, Ext);
  mfAssign(B^.F, B^.FName);
  MemoError := IoResult;
  If MemoError = 0 Then
    Begin
    FileMode := fmReadWrite + fmDenyNone;
    mfReset(B^.F, 1);
    MemoError := IoResult;
    End;
  If MemoError = 0 Then
    Begin
    FillChar(B^.Hdr, SizeOf(B^.Hdr), 0);
    If ReadAt(0, B^.Hdr, SizeOf(B^.Hdr)) < 8 Then
      MemoError := 1030
    Else
      If Not ParseHeader Then
        MemoError := 1040;
    If MemoError <> 0 Then
      Begin
      Close(B^.F);
      If IoResult <> 0 Then;
      End;
    End;
  If MemoError = 0 Then
    Begin
    B^.Opened := True;
    B^.ReadOnly := False;
    End;
  End;


Procedure BlockMemoObj.OpenMemoRead;
  Begin
  MemoError := 0;
  If B^.Opened Then
    Begin
    MemoError := 1200;
    Exit;
    End;
  B^.FName := MemoFileName(B^.MemoName, Ext);
  mfAssign(B^.F, B^.FName);
  MemoError := IoResult;
  If MemoError = 0 Then
    Begin
    FileMode := fmReadOnly + fmDenyNone;
    mfReset(B^.F, 1);
    MemoError := IoResult;
    End;
  If MemoError = 0 Then
    Begin
    FillChar(B^.Hdr, SizeOf(B^.Hdr), 0);
    If ReadAt(0, B^.Hdr, SizeOf(B^.Hdr)) < 8 Then
      MemoError := 1030
    Else
      If Not ParseHeader Then
        MemoError := 1040;
    If MemoError <> 0 Then
      Begin
      Close(B^.F);
      If IoResult <> 0 Then;
      End;
    End;
  If MemoError = 0 Then
    Begin
    B^.Opened := True;
    B^.ReadOnly := True;
    End;
  End;


{a new, empty memo file; it stays open for writing}
Procedure BlockMemoObj.CreateMemo;
  Begin
  MemoError := 0;
  If B^.Opened Then
    Begin
    MemoError := 1200;
    Exit;
    End;
  B^.FName := MemoFileName(B^.MemoName, Ext);
  mfAssign(B^.F, B^.FName);
  MemoError := IoResult;
  If MemoError = 0 Then
    Begin
    FileMode := fmReadWrite + fmDenyNone;
    mfRewrite(B^.F, 1);
    MemoError := IoResult;
    End;
  If MemoError = 0 Then
    Begin
    FillChar(B^.Hdr, SizeOf(B^.Hdr), 0);
    B^.NextBlock := FirstMemoBlock;
    B^.Opened := True;
    B^.ReadOnly := False;
    WriteHeader;
    If MemoError <> 0 Then
      Begin
      Close(B^.F);
      If IoResult <> 0 Then;
      B^.Opened := False;
      End;
    End;
  End;


Procedure BlockMemoObj.CloseMemo;
  Begin
  MemoError := 0;
  If B^.Opened Then
    Begin
    Close(B^.F);
    MemoError := IoResult;
    B^.Opened := False;
    End;
  End;


{ ---- the reference in the field of a record ---- }

{Ten characters of text (the block number, right justified, blanks when there is no memo), or in
 Visual FoxPro four bytes.}
Procedure BlockMemoObj.RefFromField(Var Fld; FldLen: Word; Var Ref: MemoRefType);
  Var
    P: PByteP;
    i: Word;
    V: LongInt;
    Bad: Boolean;

  Begin
  MemoError := 0;
  Ref.Block := 0;
  Ref.Len := -1;
  Ref.Kind := MemoKindText;
  P := @Fld;
  If FldLen = 4 Then
    Ref.Block := PLong(P)^
  Else
    Begin
    V := 0;
    Bad := False;
    For i := 0 to FldLen - 1 Do
      Begin
      If (PByteP(PtrUInt(P) + i)^ >= 48) and (PByteP(PtrUInt(P) + i)^ <= 57) Then
        V := V * 10 + (PByteP(PtrUInt(P) + i)^ - 48)
      Else
        If (PByteP(PtrUInt(P) + i)^ <> 32) and (PByteP(PtrUInt(P) + i)^ <> 0) Then
          Bad := True;
      End;
    If Bad Then
      MemoError := 1060
    Else
      Ref.Block := V;
    End;
  If Ref.Block < 0 Then
    Begin
    Ref.Block := 0;
    MemoError := 1060;
    End;
  End;


Procedure BlockMemoObj.RefToField(Var Ref: MemoRefType; Var Fld; FldLen: Word);
  Var
    P: PByteP;
    S: String;
    i: Word;

  Begin
  MemoError := 0;
  P := @Fld;
  If FldLen = 4 Then
    PLong(P)^ := Ref.Block
  Else
    Begin
    If Ref.Block > 0 Then
      Str(Ref.Block, S)
    Else
      S := '';
    If Length(S) > FldLen Then
      MemoError := 1060
    Else
      For i := 0 to FldLen - 1 Do
        If i < FldLen - Length(S) Then
          PByteP(PtrUInt(P) + i)^ := 32
        Else
          PByteP(PtrUInt(P) + i)^ := Ord(S[i - (FldLen - Length(S)) + 1]);
    End;
  End;


{ ---- the memos ---- }

Function BlockMemoObj.MemoLength(Var Ref: MemoRefType): LongInt;
  Begin
  MemoError := 0;
  MemoLength := 0;
  If Not B^.Opened Then
    Begin
    MemoError := 1210;
    Exit;
    End;
  If Ref.Block <= 0 Then
    Exit;
  If Ref.Len >= 0 Then
    MemoLength := Ref.Len
  Else
    Begin
    Ref.Len := FindLength(Ref);
    If MemoError = 0 Then
      MemoLength := Ref.Len
    Else
      Ref.Len := -1;
    End;
  End;


Function BlockMemoObj.ReadMemo(Var Ref: MemoRefType; Var Buf; BufSize: LongInt): LongInt;
  Begin
  MemoError := 0;
  ReadMemo := 0;
  If Not B^.Opened Then
    Begin
    MemoError := 1210;
    Exit;
    End;
  If Ref.Block <= 0 Then
    Begin
    Ref.Len := 0;
    Exit;
    End;
  If BlockPos(Ref.Block) >= FileLength Then
    Begin
    MemoError := 1150;                          {the block is beyond the end of the file}
    Exit;
    End;
  ReadMemo := GetBytes(Ref, Buf, BufSize);
  End;


Procedure BlockMemoObj.WriteMemo(Var Ref: MemoRefType; Var Buf; Len: LongInt);
  Var
    Need, Old, Pos: LongInt;
    Moved: Boolean;

  Begin
  MemoError := 0;
  If Not B^.Opened Then
    Begin
    MemoError := 1210;
    Exit;
    End;
  If B^.ReadOnly Then
    Begin
    MemoError := 1090;
    Exit;
    End;
  If Len <= 0 Then
    Begin
    DeleteMemo(Ref);
    Exit;
    End;
  Need := BlocksFor(Len);
  Old := 0;
  If Ref.Block > 0 Then
    Begin
    If BlockPos(Ref.Block) < FileLength Then
      Begin
      If Ref.Len < 0 Then
        Ref.Len := FindLength(Ref);
      If MemoError = 0 Then
        Old := BlocksUsed(Ref.Len);
      End;
    If MemoError <> 0 Then
      Begin
      MemoError := 0;                           {an unreadable old memo: leave its blocks alone}
      Old := 0;
      End;
    End;
  Moved := False;
  If (Ref.Block > 0) and (Old > 0) and (Ref.Block + Old = B^.NextBlock) Then
    Begin
    Pos := Ref.Block;                           {the last memo: grows or shrinks at the end}
    B^.NextBlock := Pos + Need;
    Moved := True;
    End
  Else
    If (Ref.Block > 0) and (Old >= Need) Then
      Pos := Ref.Block                          {fits where it is}
    Else
      Begin
      Pos := B^.NextBlock;
      Inc(B^.NextBlock, Need);
      Moved := True;
      End;
  If (Pos + Need) > ($7FFFFFFF Div B^.BlockSize) Then
    Begin
    MemoError := 1120;                          {the file would pass 2 GB}
    Exit;
    End;
  Ref.Block := Pos;
  PutBytes(Ref, Buf, Len);
  If (MemoError = 0) and Moved Then
    WriteHeader;
  End;


Procedure BlockMemoObj.DeleteMemo(Var Ref: MemoRefType);
  Var
    Old: LongInt;

  Begin
  MemoError := 0;
  If Not B^.Opened Then
    Begin
    MemoError := 1210;
    Exit;
    End;
  If B^.ReadOnly Then
    Begin
    MemoError := 1090;
    Exit;
    End;
  If Ref.Block > 0 Then
    Begin
    If BlockPos(Ref.Block) < FileLength Then
      Begin
      If Ref.Len < 0 Then
        Ref.Len := FindLength(Ref);
      Old := BlocksUsed(Ref.Len);
      If MemoError = 0 Then
        Begin
        If (Old > 0) and (Ref.Block + Old = B^.NextBlock) Then
          Begin
          B^.NextBlock := Ref.Block;            {the last memo: its blocks are free again}
          WriteHeader;
          End;
        End
      Else
        MemoError := 0;
      End;
    End;
  Ref.Block := 0;
  Ref.Len := 0;
  End;


End.
