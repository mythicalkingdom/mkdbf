{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit MKMemoAbs;       {Abstract Memo File Object}

{$I MKB.Def}

{
     MKMemoAbs - the abstract memo file object.

     Every memo file format of MKDBF is a descendant of AbsMemoObj, as the index formats
     are descendants of AbsIdxObj:

       MKMemoDbt  Dbt3MemoObj  dBase III .DBT   512 byte blocks, text ends with $1A $1A
                  Dbt4MemoObj  dBase IV / for Windows .DBT   blocks of the size in the header
       MKMemoFpt  FptMemoObj   FoxPro / Visual FoxPro .FPT
       MKMemoSmt  SmtMemoObj   Six / Apollo / Harbour .SMT

     A memo field of a record holds a reference to a memo in the file: a block number
     (ten digits of text in dBase and FoxPro 2, four bytes in Visual FoxPro) or, in Six,
     a type, a length and a block number.  MemoRefType is that reference after it has
     been taken apart:

       Memo.RefFromField(Rec[Offset], FieldLength, Ref);   (the field of the record)
       Len := Memo.ReadMemo(Ref, Buf, SizeOf(Buf));        (Block 0 = no memo: Len is 0)
       Memo.WriteMemo(Ref, NewText, NewLen);               (reuses the blocks when it fits)
       Memo.RefToField(Ref, Rec[Offset], FieldLength);     (and put the record back)

     DataBase (MKDBF) does all of this for you: GetMemoData, PutMemoData and the calls
     around them.  Program against AbsMemoPtr and the format does not matter; MKMemoOpn makes
     the right descendant for a table.

     Errors are in MemoError (0 = ok).  A call a format does not have gives 1220.  This unit
     holds no data: every method does nothing or answers with an empty value.
}

Interface

Type MemoFormatType = (mfNone, mfDbt3, mfDbt4, mfFpt, mfSmt);

Const
  MemoKindBinary = 0;                   {FPT: a picture or other binary data}
  MemoKindText = 1;                     {the usual memo}
  MemoKindObject = 2;                   {FPT: an object}
  memoErrNotSupported = 1220;

Type MemoRefType = Record
  Block: LongInt;                       {block number in the memo file, 0 = no memo}
  Len: LongInt;                         {length in bytes when the field says (Six), else -1 = not known yet}
  Kind: Word;                           {MemoKind...}
  End;


Type AbsMemoObj = Object
  MemoError: Word;
  Constructor Init(Nm: String);         {Nm = file name without extension (the table's)}
  Destructor Done; Virtual;             {Close and free everything}
  Function  GetFormat: MemoFormatType; Virtual;
  Function  GetFileName: String; Virtual;
  Function  MemoFileExists: Boolean; Virtual;
  Procedure OpenMemo; Virtual;          {Open for reading and changing}
  Procedure OpenMemoRead; Virtual;      {Open read only}
  Procedure CreateMemo; Virtual;        {Make a new, empty memo file (and leave it open)}
  Procedure CloseMemo; Virtual;
  Function  IsOpen: Boolean; Virtual;
  Function  IsReadOnly: Boolean; Virtual;
  Function  GetBlockSize: Word; Virtual;
  Procedure SetBlockSize(BS: Word); Virtual;       {Before CreateMemo (FPT, SMT, DBT IV)}
  Procedure RefFromField(Var Fld; FldLen: Word; Var Ref: MemoRefType); Virtual;
  Procedure RefToField(Var Ref: MemoRefType; Var Fld; FldLen: Word); Virtual;
  Function  MemoLength(Var Ref: MemoRefType): LongInt; Virtual;     {Bytes in the memo, 0 if none}
  Function  ReadMemo(Var Ref: MemoRefType; Var Buf; BufSize: LongInt): LongInt; Virtual;
    {Copies up to BufSize bytes, returns how many; Ref.Len is set}
  Procedure WriteMemo(Var Ref: MemoRefType; Var Buf; Len: LongInt); Virtual;
    {Stores Len bytes; Ref.Block is set (a Ref with a block is overwritten in place when it fits)}
  Procedure DeleteMemo(Var Ref: MemoRefType); Virtual;             {Ref.Block := 0}
  Function  GetNextBlock: LongInt; Virtual;                        {First block not used yet}
  End;


Type AbsMemoPtr = ^AbsMemoObj;


Implementation


Constructor AbsMemoObj.Init(Nm: String);
  Begin
  MemoError := 0;
  End;


Destructor AbsMemoObj.Done;
  Begin
  End;


Function AbsMemoObj.GetFormat: MemoFormatType;
  Begin
  GetFormat := mfNone;
  End;


Function AbsMemoObj.GetFileName: String;
  Begin
  GetFileName := '';
  End;


Function AbsMemoObj.MemoFileExists: Boolean;
  Begin
  MemoFileExists := False;
  End;


Procedure AbsMemoObj.OpenMemo;
  Begin
  MemoError := memoErrNotSupported;
  End;


Procedure AbsMemoObj.OpenMemoRead;
  Begin
  MemoError := memoErrNotSupported;
  End;


Procedure AbsMemoObj.CreateMemo;
  Begin
  MemoError := memoErrNotSupported;
  End;


Procedure AbsMemoObj.CloseMemo;
  Begin
  MemoError := 0;
  End;


Function AbsMemoObj.IsOpen: Boolean;
  Begin
  IsOpen := False;
  End;


Function AbsMemoObj.IsReadOnly: Boolean;
  Begin
  IsReadOnly := False;
  End;


Function AbsMemoObj.GetBlockSize: Word;
  Begin
  GetBlockSize := 0;
  End;


Procedure AbsMemoObj.SetBlockSize(BS: Word);
  Begin
  End;


Procedure AbsMemoObj.RefFromField(Var Fld; FldLen: Word; Var Ref: MemoRefType);
  Begin
  Ref.Block := 0;
  Ref.Len := 0;
  Ref.Kind := MemoKindText;
  MemoError := memoErrNotSupported;
  End;


Procedure AbsMemoObj.RefToField(Var Ref: MemoRefType; Var Fld; FldLen: Word);
  Begin
  MemoError := memoErrNotSupported;
  End;


Function AbsMemoObj.MemoLength(Var Ref: MemoRefType): LongInt;
  Begin
  MemoLength := 0;
  MemoError := memoErrNotSupported;
  End;


Function AbsMemoObj.ReadMemo(Var Ref: MemoRefType; Var Buf; BufSize: LongInt): LongInt;
  Begin
  ReadMemo := 0;
  MemoError := memoErrNotSupported;
  End;


Procedure AbsMemoObj.WriteMemo(Var Ref: MemoRefType; Var Buf; Len: LongInt);
  Begin
  MemoError := memoErrNotSupported;
  End;


Procedure AbsMemoObj.DeleteMemo(Var Ref: MemoRefType);
  Begin
  MemoError := memoErrNotSupported;
  End;


Function AbsMemoObj.GetNextBlock: LongInt;
  Begin
  GetNextBlock := 0;
  End;


End.
