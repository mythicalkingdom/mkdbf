{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit MKDBF;
{$I MKB.Def}

{
     MKDBF - Copyright 1993 by Mark May - MK Software
     You are free to use this code in your programs, however
     it may not be included in Source/TPU function libraries
     without my permission.

     Mythical Kingom Tech BBS (513)237-7737 HST/v32
     FidoNet: 1:110/290
     Rime: ->MYTHKING
     You may also reach me at maym@dmapub.dma.org
}



Interface

Uses Dos;


Type FldNameType = Array[1..11] of Char;


Type DBFldType = Record
  Name: FldNameType;              {Field name padded with nulls}
  FldType: Char;                  {C=Char N=Numeric L=Logical M=Memo D=Date}
  Addr: LongInt;                  {Internal use}
  Lgth: Byte;                     {Field length}
  Decimals: Byte;                 {Number of decimals}
  Rsvd: Array[18..31] of Byte;    {Reserved for future use}
  End;


Type DBHdrType = Record
  Version: Byte;                  {3 = normal, $83 = with DBT file}
  UpYear: Byte;                   {Last update year}
  UpMonth: Byte;                  {Last update month}
  UpDay: Byte;                    {Last update date}
  NumRecs: LongInt;               {Number of records in file}
  HdrLgth: Word;                  {Length of Header}
  RecLgth: Word;                  {Record Length}
  Rsvd: Array[12..31] of Byte;    {Reserved for future use}
  End;


Const
  MaxDBFields = 255;                   {dBase IV / FoxPro limit}


Type DBType = Record
  DBHdr: DBHdrType;
  DBFields: Array[1..MaxDBFields] of DBFldType;
  LongNames: Array[1..MaxDBFields] of String[32]; {full field names (dBase 7)}
  Level7: Boolean;                     {dBase for Windows / Level 7 table}
  Level2: Boolean;                     {dBase II table}
  StartPos: Array[1..MaxDBFields] of Word;
  NumFields: Word;
  Name: String[128];
  DBRec: Array[1..4000] of Char;
  DBFile: File;
  Opened: Boolean;
  ReadOnly: Boolean;
  CreateOk: Boolean;
  CurrRec: LongInt;
  End;                                 {Note $0D $00 occurs after last field}


Type IdxHdrType = Record
  Root: LongInt;
  NextEmpty: LongInt;
  Extra: LongInt;
  KeyLgth: Word;
  KeysPerNode: Word;
  DataType: Word;
  KeySize: Word;
  Extra2: LongInt;
  Expression: Array[1..488] of Char;
  End;


Type IdxNodeType = Record
  NumItems: Word;
  Extra: Word;
  Data: Array[1..508] of Byte;
  End;


Type IdxKeyType = Record
  Block: LongInt;
  RecNum: LongInt;
  Case Word of
    0: (Str: Array[1..255] of Char);
    1: (Num: Double);
  End;

Const
  MaxIdxLvl = 60;


Type IdxPathType = Record
  IdxRecNum: LongInt;
  IdxCtr: Word;
  NumKeys: Word;
  End;

Const
  MaxNodeBuff = 30;


Type IdxType = Record
  IdxName: String[128];
  IdxFile: File;
  FName: String[255];            {name of the open .NDX file}
  IdxHdr: IdxHdrType;
  NodeBuff: Array[1..MaxNodeBuff] of ^IdxNodeType;
  NodeNum: Array[1..MaxNodeBuff] of LongInt;
  BuffUsed: Array[1..MaxNodeBuff] of Word;
  Node: ^IdxNodeType;
  ExtraNode: IdxNodeType;
  IdxPath: Array[1..MaxIdxLvl] of IdxPathType;
  Opened: Boolean;
  ReadOnly: Boolean;
  CurrNum: LongInt;
  ExtraNum: LongInt;
  Level: Word;
  BuffCount: Word;
  End;


Type DataBase = Object
  DB: ^DBType;
  DBError: Word;
  Procedure Init(Nm: String);          {Initializes}
  Procedure Done;                      {Also closes database}
  Procedure DBCreate;                  {Create new database (dBase III)}
  Procedure DBCreate2;                 {Create new database as dBase II: at most 32 fields of type C, N or L, records up to 1000 bytes}
  Procedure DBOpen;                    {Open existing database for read/write}
  Procedure DBOpenRead;                {Open existing database read only}
  Procedure OpenFile(RO: Boolean);     {Internal use}
  Function  IsReadOnly: Boolean;       {Opened with DBOpenRead}
  Procedure SetProductionIndex(On: Boolean);   {Header byte 28, bit 0: a structural CDX / production MDX or NSX with the table's name exists}
  Function  HasProductionIndex: Boolean;
  Function  IsProductionName(IndexName: String): Boolean;  {Does the index file name (path and extension ignored) equal the table's?}
  Function  MarkProductionIndex(IndexName: String): Boolean;  {Set the flag if IndexName is the table's name and the table can be written; True if set}
  Function  TableFlags: Byte;          {Header byte 28: 1 production index, 2 memo file, 4 database container}
  Procedure AddField(Nm: String; Tp: Char; Lg: Byte; Dec: Byte); {Internal use}
  Procedure AddCharField(Nm: String; Lg: Byte); {Add character field to struct}
  Procedure AddDateField(Nm: String);  {Add date field to structure}
  Procedure AddLogicField(Nm: String); {Add logic field to struct}
  Procedure AddNumField(Nm: String; Lg: Byte; Dc: Byte); {Add numeric fld to struct}
  Procedure AddMemoField(Nm: String);  {Add memo field to structure}
  Procedure SeekRecord(Num: LongInt);  {Seek to record #}
  Procedure GetRecord(Num: LongInt);   {Read record}
  Procedure PutRecord(Num: LongInt);   {Write record}
  Procedure AppendRecord;              {Append record to end of database}
  Procedure DeleteRecord(Num: LongInt);{Mark record as deleted}
  Procedure UnDeleteRecord(Num: LongInt); {Mark record as not deleted}
  Function  IsDeleted(Num: LongInt): Boolean; {Check if record is deleted}
  Function  IsCurrRecDeleted: Boolean; {Check if current record is deleted}
  Function  NumberOfRecords: LongInt;  {Total number of records in database}
  Function  CurrRecordNum: LongInt;    {Current record number in memory}
  Function  RecordSize: Word;          {Size of a record}
  Procedure ClearRecord; {Clear record contents to spaces}
  Function  GetField(Num: Word): String; {Return field contents as string}
  Procedure PutField(Num: Word; Str: String); {Put string into field}
  Function  GetCharField(Num: Word): String;  {Return field contents as string}
  Procedure PutCharField(Num: Word; Str: String); {Put string into field}
  Function  GetNumField(Num: Word): LongInt; {Get LongInt value from field}
  Procedure PutNumField(Num: Word; Value: LongInt); {Put LongInt value into field}
  Function  GetMemoField(Num: Word): LongInt; {Get LongInt value from field}
  Procedure PutMemoField(Num: Word; Value: LongInt); {Put LongInt value into field}
  Procedure GetDateField(Num: Word; Var DT: DateTime); {Get Date from field}
  Procedure PutDateField(Num: Word; DT: DateTime); {Put date into field}
  Function  GetLogicField(Num: Word): Char; {Return logic value}
  Function  GetBooleanField(Num: Word): Boolean; {Return .T./.F. value}
  Function  GetAutoIncField(Num: Word): LongInt; {Value of a + (auto increment) field}
  Function  FieldName(Num: Word): String;       {Field name, up to 32 characters for dBase 7}
  Function  IsLevel7: Boolean;                  {dBase for Windows / Level 7 table}
  Function  IsDBase2: Boolean;                  {dBase II table}
  Procedure PutLogicField(Num: Word; Value: Char); {Put logic char into field}
  End;


Type Index = Object
  Idx: ^IdxType;
  IdxError: Word;
  Procedure Init(Nm: String); {Initializes}
  Procedure Done; {Also closes}
  Procedure IdxOpen; {Open existing NDX file for read/write}
  Procedure IdxOpenRead; {Open existing NDX file read only}
  Procedure OpenFile(RO: Boolean); {Internal use}
  Function  IsReadOnly: Boolean; {Opened with IdxOpenRead}
  Procedure IdxCreate(Expr: String; KeyL: Word; DType: Word); {Create NDX File}
  Procedure SeekNode(Num: LongInt);
  Procedure GetNode(Num: LongInt);
  Procedure PutNode(Num: LongInt);
  Procedure AppendNode;
  Function  GetRootNode: LongInt;
  Function  GetKeyRecord(Num: Word): LongInt;
  Function  GetKeyBlock(Num: Word): LongInt;
  Function  GetKeyStr(Num: Word): String;
  Function  GetKeyNum(Num: Word): Double;
  Function  GetNodeType: Word;
  Function  GetNumKeys: Word;
  Procedure FindKey(KeyVal: String; Var RecNum: LongInt; Var ExactMatch: Boolean);
  Procedure FindNumKey(Num: Double; Var RecNum: LongInt; Var ExactMatch: Boolean);
  Procedure SeekFirst; {get first key in an index}
  Procedure SeekLast; {get last key in an index}
  Procedure SeekNext; {get next key in an index}
  Procedure SeekPrior; {get prior key in an index}
  Function  GetCurrCtr: Word;
  Procedure WriteHeader;                {Write the index header back to disk}
  Procedure PutFrom(Num: LongInt; Var Src; Count, Items: Word); {Internal use}
  Procedure InsertRaw(Var KeyBuf; RecNum: LongInt); {Internal use}
  Procedure DeleteRaw(Var KeyBuf; RecNum: LongInt); {Internal use}
  Procedure BuildFile(Ents, Ord: Pointer; Total: LongInt); {Internal use}
  Procedure InsertKey(KeyVal: String; RecNum: LongInt); {Add key to character index}
  Procedure InsertNumKey(Num: Double; RecNum: LongInt); {Add key to numeric/date index}
  Procedure DeleteKey(KeyVal: String; RecNum: LongInt); {Remove key + record from character index}
  Procedure DeleteNumKey(Num: Double; RecNum: LongInt); {Remove key + record from numeric/date index}
  Procedure Compact;                    {Rewrite the index packed: drops unused blocks}
  Procedure Reindex(Var DB: DataBase);  {Rebuild from the DBF; expression: FIELD or UPPER(FIELD)}
  Procedure ReindexField(Var DB: DataBase; FldNum: Word; Upper: Boolean); {Rebuild from one field; Upper = keys in capitals}
  Function  GetCurrKeyStr: String;
  Function  GetCurrKeyNum: Double;
  Function  GetCurrRecord: LongInt;
  Procedure SetNodePtr(NP: Word); {set buffer number NP to be active}
  Function  GetOldestBuff: Word; {get lru buffer number}
  Function  CurrBuff: Word; {buffer number the active node is in}
  Function  FindNodeBuff(NN: Word): Word; {return buffer num for node, 0= not found}
  End;


Implementation


Uses MKFile, MKString;


Function DataFileName(Base, Ext: String; ForCreate: Boolean): String;
  {Pick the file name for Base + Ext (Ext given in upper case).  The DOS code
   always wrote upper case names; on a case sensitive file system an existing
   file may be spelled either way, so look for both.  A new file takes the
   case of the base name: upper case ext unless the name has lower case in it.}
  Var
    i: Word;
    Lower: Boolean;
    LExt: String;

  Begin
  LExt := '';
  For i := 1 to Length(Ext) Do
    LExt := LExt + LoCase(Ext[i]);
  If Not ForCreate Then
    Begin
    If FileExist(Base + '.' + Ext) Then
      Begin
      DataFileName := Base + '.' + Ext;
      Exit;
      End;
    If FileExist(Base + '.' + LExt) Then
      Begin
      DataFileName := Base + '.' + LExt;
      Exit;
      End;
    End;
  Lower := False;
  For i := 1 to Length(Base) Do
    If Base[i] <> UpCase(Base[i]) Then
      Lower := True;
  If Lower Then
    DataFileName := Base + '.' + LExt
  Else
    DataFileName := Base + '.' + Ext;
  End;


Procedure Str2Fld(Str: String; Var Fld: FldNameType);
  Var
    i: Word;

  Begin
  For i := 1 to 11 Do
    Fld[i] := UpCase(Str[i]);
  i := Length(Str);
  Inc(i);
  While i <= 11 Do
    Begin
    Fld[i] := #0;
    Inc(i);
    End;
  End;


Procedure Index.SetNodePtr(NP: Word);
  Begin
  Idx^.Node := Idx^.NodeBuff[NP];
  End;


Function Index.CurrBuff: Word;
  Var
    i: Word;

  Begin
  CurrBuff := 1;
  For i := 1 to Idx^.BuffCount Do
    If Idx^.NodeBuff[i] = Idx^.Node Then
      CurrBuff := i;
  End;


Function Index.FindNodeBuff(NN: Word): Word;
  Var
    i: Word;

  Begin
  FindNodeBuff := 0;
  For i := 1 to Idx^.BuffCount Do
    Begin
    If NN = Idx^.NodeNum[i] Then
      FindNodeBuff := i;
    End;
  End;


Function Index.GetOldestBuff: Word;
  Var
    Tmp: Word;
    i: Word;

  Begin
  GetOldestBuff := 1;
  Tmp := Idx^.BuffUsed[1];
  For i := 2 To Idx^.BuffCount Do
    Begin
    If Idx^.BuffUsed[i] > Tmp Then
      Begin
      Tmp := Idx^.BuffUsed[i];
      GetOldestBuff := i;
      End;
    End;
  End;


Procedure Index.Init(Nm: String);
  Var
    i: Word;

  Begin
  New(Idx);
  Idx^.BuffCount := MaxNodeBuff;
  For i := 1 to Idx^.BuffCount Do
    Begin
    Idx^.NodeNum[i] := 0;
    Idx^.BuffUsed[i] := 0;
    New(Idx^.NodeBuff[i]);
    End;
  SetNodePtr(1);
  Idx^.IdxName := Nm;
  For i := 1 to MaxIdxLvl Do
    Idx^.IdxPath[i].IdxRecNum := 0;
  Idx^.Opened  := False;
  Idx^.ReadOnly := False;
  IdxError := 0;
  Idx^.CurrNum := 0;
  Idx^.ExtraNum := 0;
  Idx^.Level := 0;
  End;


Procedure Index.IdxOpen;
  Begin
  OpenFile(False);
  End;


Procedure Index.IdxOpenRead;
  Begin
  OpenFile(True);
  End;


Function Index.IsReadOnly: Boolean;
  Begin
  IsReadOnly := Idx^.ReadOnly;
  End;


Procedure Index.OpenFile(RO: Boolean);
  Var
    NumRead: Word;
    i: Word;

  Begin
  IdxError := 0;
  Idx^.FName := DataFileName(Idx^.IdxName, 'NDX', False);
  Assign(Idx^.IdxFile, Idx^.FName);
  IdxError := IoResult;
  If IdxError = 0 Then
    Begin
    If RO Then
      FileMode := fmReadOnly + fmDenyNone
    Else
      FileMode := fmReadWrite + fmDenyNone;
    Reset(Idx^.IdxFile, 512);
    IdxError := IoResult;
    End;
  If IdxError = 0 Then
    Begin
    BlockRead(Idx^.IdxFile, Idx^.IdxHdr, 1, NumRead);
    IdxError := IoResult;
    If ((IdxError = 0) and (NumRead <> 1)) Then
      IdxError := 1030;
    End;
  If IdxError = 0 Then
    Begin
    Idx^.Opened := True;
    Idx^.ReadOnly := RO;
    End
  Else
    Begin
    Close(Idx^.IdxFile);
    If IoResult <> 0 Then;
    End;
  End;


Procedure Index.IdxCreate(Expr: String; KeyL: Word; DType: Word);
  Var
    i: Word;

  Begin
  If Idx^.Opened Then
    IdxError := 1200
  Else
    IdxError := 0;
  If IdxError = 0 Then
    Begin
    Idx^.IdxHdr.Root := 1;
    Idx^.IdxHdr.NextEmpty := 2;
    Idx^.IdxHdr.Extra := 0;
    Idx^.IdxHdr.Extra2 := 0;
    Idx^.IdxHdr.KeyLgth := KeyL;
    {dBase rounds the entry size (8 byte pointers + key) up to a multiple of 4}
    Idx^.IdxHdr.KeySize := ((KeyL + 8 + 3) Div 4) * 4;
    Idx^.IdxHdr.DataType := DType;
    For i := 1 to Length(Expr) Do
      Idx^.IdxHdr.Expression[i] := Expr[i];
    For i := (Length(Expr) + 1) to 488 Do
      Idx^.IdxHdr.Expression[i] := #0;
    Idx^.IdxHdr.KeysPerNode := 504 Div Idx^.IdxHdr.KeySize; {leaves room for the extra pointer}
    Idx^.Node^.NumItems := 0;
    Idx^.Node^.Extra := 0;
    For i := 1 to 508 Do
      Idx^.Node^.Data[i] := 0;
    Idx^.FName := DataFileName(Idx^.IdxName, 'NDX', True);
    Assign(Idx^.IdxFile, Idx^.FName);
    IdxError := IoResult;
    End;
  If IdxError = 0 Then
    Begin
    ReWrite(Idx^.IdxFile,512);
    IdxError := IoResult;
    End;
  If IdxError = 0 Then
    Begin
    BlockWrite(Idx^.IdxFile, Idx^.IdxHdr, 1);
    IdxError := IoResult;
    End;
  If IdxError = 0 Then
    Begin
    BlockWrite(Idx^.IdxFile, Idx^.Node^, 1);
    IdxError := IoResult;
    End;
  Idx^.Opened := True;
  Idx^.ReadOnly := False;
  End;


Function Index.GetRootNode: LongInt;
  Begin
  GetRootNode := Idx^.IdxHdr.Root;
  End;


Procedure Index.SeekNode(Num: LongInt);
  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210;
  If IdxError = 0 Then
    Begin
    If Num < Idx^.IdxHdr.NextEmpty Then
      Begin
      Seek(Idx^.IdxFile, Num);
      IdxError := IoResult;
      End
    Else
      IdxError := 1000;
    End;
  End;


Procedure Index.GetNode(Num: LongInt);
  Var
    NumRead: Word;
    Tmp: Word;
    i: Word;

  Begin
  IdxError := 0;
  Tmp := FindNodeBuff(Num);
  If Tmp = 0 Then
    Tmp := GetOldestBuff;
  For i := 1 to Idx^.BuffCount Do          {age every buffer, this one is newest}
    If Idx^.BuffUsed[i] < $fff0 Then
      Inc(Idx^.BuffUsed[i]);
  Idx^.BuffUsed[Tmp] := 0;
  SetNodePtr(Tmp);
  If Idx^.NodeNum[Tmp] = Num Then
    Idx^.CurrNum := Num                      {already in memory}
  Else
    Begin
    Idx^.NodeNum[Tmp] := 0;                  {buffer is invalid until read ok}
    SeekNode(Num);
    If IdxError = 0 Then
      Begin
      BlockRead(Idx^.IdxFile, Idx^.Node^, 1, NumRead);
      IdxError := IoResult;
      If IdxError = 0 Then
        If NumRead <> 1 Then
          IdxError := 1010;
      If IdxError = 0 Then
        Begin
        Idx^.CurrNum := Num;
        Idx^.NodeNum[Tmp] := Num;
        End;
      End;
    End;
  End;


Procedure Index.PutNode(Num: LongInt);
  Var
    Tmp: Word;
    i: Word;

  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210;
  If IdxError = 0 Then
    If Idx^.ReadOnly Then
      IdxError := 1090;
  If IdxError = 0 Then
    If Num >= Idx^.IdxHdr.NextEmpty Then
      IdxError := 1080;
  If IdxError = 0 Then
    SeekNode(Num);
  If IdxError = 0 Then
    Begin
    BlockWrite(Idx^.IdxFile, Idx^.Node^, 1);
    IdxError := IoResult;
    Idx^.CurrNum := Num;
    If IdxError = 0 Then
      Begin
      Tmp := CurrBuff;
      For i := 1 to Idx^.BuffCount Do
        If Idx^.NodeNum[i] = Num Then
          Idx^.NodeNum[i] := 0;              {no stale copy of this node}
      Idx^.NodeNum[Tmp] := Num;
      End;
    End;
  End;


Procedure Index.AppendNode;
  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210
  Else
  If Idx^.ReadOnly Then
    IdxError := 1090
  Else
    Begin
    Inc(Idx^.IdxHdr.NextEmpty);
    PutNode(Idx^.IdxHdr.NextEmpty - 1);
    End;
  End;


Function Index.GetKeyRecord(Num: Word): LongInt;
  Type
    LPtr = ^LongInt;

  Var
    LP: LPtr;

  Begin
  If ((Idx^.CurrNum = 0) or (Num > GetNumKeys)) Then
    Begin
    IdxError := 1020;
    GetKeyRecord := -1;
    End
  Else
    Begin
    LP := LPtr(@Idx^.Node^.Data[((Num - 1) * Idx^.IdxHdr.KeySize) + 5]);
    GetKeyRecord := LP^;
    End;
  End;


Function Index.GetKeyBlock(Num: Word): LongInt;
  Type
    LPtr = ^LongInt;

  Var
    LP: LPtr;

  Begin
  If ((Idx^.CurrNum = 0) or (Num > Idx^.IdxHdr.KeysPerNode + 1)) Then
    Begin
    IdxError := 1020;
    GetKeyBlock := 0;
    End
  Else
    Begin
    LP := LPtr(@Idx^.Node^.Data[((Num - 1) * Idx^.IdxHdr.KeySize) + 1]);
    GetKeyBlock := LP^;
    End;
  End;


Function Index.GetKeyStr(Num: Word): String;
  Var
    i: Word;
    Strt: Word;

  Begin
  If ((Idx^.CurrNum = 0) or (Num > GetNumKeys)) Then
    Begin
    IdxError := 1020;
    GetKeyStr := '';
    End
  Else
    Begin
    Strt := ((Num - 1) * Idx^.IdxHdr.KeySize) + 8;
    For i := 1 to Idx^.IdxHdr.KeyLgth Do
      Begin
      GetKeyStr[i] := Char(Idx^.Node^.Data[Strt + i]);
      End;
    GetKeyStr[0] := Char(Idx^.IdxHdr.KeyLgth);
    End;
  End;


Function Index.GetKeyNum(Num: Word): Double;
  Var
    i: Word;
    Strt: Word;
    TmpPtr: ^Double;

  Begin
  If ((Idx^.CurrNum = 0) or (Num > GetNumKeys)) Then
    Begin
    IdxError := 1020;
    GetKeyNum := 0;
    End
  Else
    Begin
    Strt := ((Num - 1) * Idx^.IdxHdr.KeySize) + 9;
    TmpPtr := Addr(Idx^.Node^.Data[Strt]);
    GetKeyNum := TmpPtr^;
    End;
  End;


Function Index.GetNodeType: Word;
  {0 = leaf, 1 = branch.  A branch can hold no keys at all (one pointer) after
   deletes, so look at the first pointer rather than at NumItems.}
  Begin
  If GetKeyBlock(1) = 0 Then
    GetNodeType := 0
  Else
    GetNodeType := 1;
  End;


Function Index.GetNumKeys: Word;
  Begin
  If GetNodeType = 0 Then
    GetNumKeys := Idx^.Node^.NumItems
  Else
    GetNumKeys := (Idx^.Node^.NumItems + 1);
  End;


Procedure Index.SeekPrior; {get next key in an index}
  Var
    CLevel: Word;
    ok: Boolean;

  Begin
  Ok := True;
  IdxError := 0;
  CLevel := Idx^.Level;
  While ((CLevel > 0) and (Idx^.IdxPath[CLevel].IdxCtr = 1)) Do
    Dec(CLevel);
  If CLevel > 0 Then
    Begin
    Dec(Idx^.IdxPath[CLevel].IdxCtr);
    If Idx^.Level <> CLevel Then
      Begin
      GetNode(Idx^.IdxPath[CLevel].IdxRecNum);
      Idx^.Level := CLevel + 1;
      Idx^.IdxPath[Idx^.Level].IdxRecNum := GetKeyBlock(Idx^.IdxPath[CLevel].IdxCtr);
      GetNode(Idx^.IdxPath[Idx^.Level].IdxRecNum);
      Idx^.IdxPath[Idx^.Level].NumKeys := GetNumKeys;
      Idx^.IdxPath[Idx^.Level].IdxCtr := GetNumKeys;
      While ((GetNodeType = 1) and (ok)) Do
        Begin
        If Idx^.Level < MaxIdxLvl Then
          Begin
          Inc(Idx^.Level);
          Idx^.IdxPath[Idx^.Level].IdxRecNum := GetKeyBlock(GetNumKeys);
          GetNode(Idx^.IdxPath[Idx^.Level].IdxRecNum);
          Idx^.IdxPath[Idx^.Level].NumKeys := GetNumKeys;
          Idx^.IdxPath[Idx^.Level].IdxCtr := GetNumKeys;
          End
        Else
          Ok := False;
        End;
      End;
    End
  Else
    IdxError := 9999;
  End;




Procedure Index.SeekNext; {get next key in an index}
  Var
    CLevel: Word;
    ok: Boolean;

  Begin
  Ok := True;
  IdxError := 0;
  CLevel := Idx^.Level;
  While ((CLevel > 0) and
         (Idx^.IdxPath[CLevel].IdxCtr = Idx^.IdxPath[CLevel].NumKeys)) Do
    Dec(CLevel);
  If CLevel > 0 Then
    Begin
    Inc(Idx^.IdxPath[CLevel].IdxCtr);
    If Idx^.Level <> CLevel Then
      Begin
      GetNode(Idx^.IdxPath[CLevel].IdxRecNum);
      Idx^.Level := CLevel + 1;
      Idx^.IdxPath[Idx^.Level].IdxRecNum := GetKeyBlock(Idx^.IdxPath[CLevel].IdxCtr);
      GetNode(Idx^.IdxPath[Idx^.Level].IdxRecNum);
      Idx^.IdxPath[Idx^.Level].NumKeys := GetNumKeys;
      Idx^.IdxPath[Idx^.Level].IdxCtr := 1;
      While ((GetNodeType = 1) and (ok)) Do
        Begin
        If Idx^.Level < MaxIdxLvl Then
          Begin
          Inc(Idx^.Level);
          Idx^.IdxPath[Idx^.Level].IdxRecNum := GetKeyBlock(1);
          GetNode(Idx^.IdxPath[Idx^.Level].IdxRecNum);
          Idx^.IdxPath[Idx^.Level].NumKeys := GetNumKeys;
          Idx^.IdxPath[Idx^.Level].IdxCtr := 1;
          End
        Else
          Ok := False;
        End;
      End;
    End
  Else
    IdxError := 9999;
  End;



Procedure Index.SeekFirst;
  Var
    OK: Boolean;

  Begin
  IdxError := 0;
  Idx^.Level := 1;
  Ok := True;
  Idx^.IdxPath[Idx^.Level].IdxRecNum := GetRootNode;
  If Idx^.IdxPath[Idx^.Level].IdxRecNum <> 0 Then
    Begin
    GetNode(Idx^.IdxPath[Idx^.Level].IdxRecNum);
    Idx^.IdxPath[Idx^.Level].NumKeys := GetNumKeys;
    While ((GetNodeType = 1) and (ok)) Do
      Begin
      Idx^.IdxPath[Idx^.Level].IdxCtr := 1;
      If Idx^.Level < MaxIdxLvl Then
        Begin
        Inc(Idx^.Level);
        Idx^.IdxPath[Idx^.Level].IdxRecNum := GetKeyBlock(1);
        GetNode(Idx^.IdxPath[Idx^.Level].IdxRecNum);
        Idx^.IdxPath[Idx^.Level].NumKeys := GetNumKeys;
        End
      Else
        Ok := False;
      End;
    If OK Then
      Begin
      Idx^.IdxPath[Idx^.Level].IdxCtr := 1;
      End;
    End
  Else
    Begin
    Ok := False;
    End;
  End;


Procedure Index.SeekLast;
  Var
    Ok: Boolean;

  Begin
  IdxError := 0;
  Idx^.Level := 1;
  Ok := True;
  Idx^.IdxPath[Idx^.Level].IdxRecNum := GetRootNode;
  If Idx^.IdxPath[Idx^.Level].IdxRecNum <> 0 Then
    Begin
    GetNode(Idx^.IdxPath[Idx^.Level].IdxRecNum);
    Idx^.IdxPath[Idx^.Level].NumKeys := GetNumKeys;
    While ((GetNodeType = 1) and (ok)) Do
      Begin
      Idx^.IdxPath[Idx^.Level].IdxCtr := GetNumKeys;
      If Idx^.Level < MaxIdxLvl Then
        Begin
        Inc(Idx^.Level);
        Idx^.IdxPath[Idx^.Level].IdxRecNum := GetKeyBlock(GetNumKeys);
        GetNode(Idx^.IdxPath[Idx^.Level].IdxRecNum);
        Idx^.IdxPath[Idx^.Level].NumKeys := GetNumKeys;
        End
      Else
        Ok := False;
      End;
    If OK Then
      Idx^.IdxPath[Idx^.Level].IdxCtr := GetNumKeys;
    End
  Else
    Ok := False;
  End;


Procedure Index.FindNumKey(Num: Double; Var RecNum: LongInt; Var ExactMatch: Boolean);
  Var
    Ok: Boolean;
    Ctr: Word;

  Begin
  IdxError := 0;
  ExactMatch := False;
  Idx^.Level := 1;
  Ok := True;
  Idx^.IdxPath[Idx^.Level].IdxRecNum := GetRootNode;
  If Idx^.IdxPath[Idx^.Level].IdxRecNum <> 0 Then
    Begin
    GetNode(Idx^.IdxPath[Idx^.Level].IdxRecNum);
    Idx^.IdxPath[Idx^.Level].NumKeys := GetNumKeys;
    While ((GetNodeType = 1) and (ok)) Do
      Begin
      Ctr := 1;
      While ((Num > GetKeyNum(Ctr)) and (Ctr < GetNumKeys)) Do
        Inc(Ctr);
      Idx^.IdxPath[Idx^.Level].IdxCtr := Ctr;
      If Idx^.Level < MaxIdxLvl Then
        Begin
        Inc(Idx^.Level);
        Idx^.IdxPath[Idx^.Level].IdxRecNum := GetKeyBlock(Ctr);
        GetNode(Idx^.IdxPath[Idx^.Level].IdxRecNum);
        Idx^.IdxPath[Idx^.Level].NumKeys := GetNumKeys;
        End
      Else
        Begin
        Ok := False;
        RecNum := -4;
        End;
      End;
    If OK Then
      Begin
      Ctr := 1;
      While ((Num > GetKeyNum(Ctr)) and (Ctr < GetNumKeys)) Do
        Inc(Ctr);
      Idx^.IdxPath[Idx^.Level].IdxCtr := Ctr;
      If Ctr > (GetNumKeys) Then
        Begin
        ok := False;
        RecNum := -1;
        End
      Else
        Begin
        If (GetKeyNum(Ctr) = Num) Then
          Begin
          ExactMatch := (Num = GetKeyNum(Ctr));
          RecNum := GetKeyRecord(Ctr);
          End
        Else
          Begin
          ok := false;
          ExactMatch := False;
          RecNum := GetKeyRecord(Ctr);
          End;
        End;
      End;
    End
  Else
    Begin
    Ok := False;
    RecNum := -3;
    End;
  End;


Procedure Index.FindKey(KeyVal: String; Var RecNum: LongInt; Var ExactMatch: Boolean);
  Var
    Ok: Boolean;
    Ctr: Word;
    OrigLen: Word;
    WorkKey: String;

  Begin
  IdxError := 0;
  ExactMatch := False;
  OrigLen := Length(KeyVal);
  WorkKey := PadRight(KeyVal, ' ',Idx^.IdxHdr.KeyLgth);
  Idx^.Level := 1;
  Ok := True;
  Idx^.IdxPath[Idx^.Level].IdxRecNum := GetRootNode;
  If Idx^.IdxPath[Idx^.Level].IdxRecNum <> 0 Then
    Begin
    GetNode(Idx^.IdxPath[Idx^.Level].IdxRecNum);
    Idx^.IdxPath[Idx^.Level].NumKeys := GetNumKeys;
    While ((GetNodeType = 1) and (ok)) Do
      Begin
      Ctr := 1;
      While ((WorkKey > GetKeyStr(Ctr)) and (Ctr < GetNumKeys)) Do
        Inc(Ctr);
      Idx^.IdxPath[Idx^.Level].IdxCtr := Ctr;
      If Idx^.Level < MaxIdxLvl Then
        Begin
        Inc(Idx^.Level);
        Idx^.IdxPath[Idx^.Level].IdxRecNum := GetKeyBlock(Ctr);
        GetNode(Idx^.IdxPath[Idx^.Level].IdxRecNum);
        Idx^.IdxPath[Idx^.Level].NumKeys := GetNumKeys;
        End
      Else
        Begin
        Ok := False;
        RecNum := -4;
        End;
      End;
    If OK Then
      Begin
      Ctr := 1;
      While ((WorkKey > GetKeyStr(Ctr)) and (Ctr < GetNumKeys)) Do
        Inc(Ctr);
      Idx^.IdxPath[Idx^.Level].IdxCtr := Ctr;
      If Ctr > (GetNumKeys) Then
        Begin
        ok := False;
        RecNum := -1;
        End
      Else
        Begin
        If Copy(GetKeyStr(Ctr),1, OrigLen) = KeyVal Then
          Begin
          ExactMatch := (WorkKey = GetKeyStr(Ctr));
          RecNum := GetKeyRecord(Ctr);
          End
        Else
          Begin
          ok := false;
          ExactMatch := False;
          RecNum := GetKeyRecord(Ctr);
          End;
        End;
      End;
    End
  Else
    Begin
    Ok := False;
    RecNum := -3;
    End;
  End;


Function Index.GetCurrCtr: Word;
  Begin
  GetCurrCtr := Idx^.IdxPath[Idx^.Level].IdxCtr;
  End;


Function Index.GetCurrKeyStr: String;
  Begin
  GetCurrKeyStr := GetKeyStr(GetCurrCtr);
  End;


Function Index.GetCurrKeyNum: Double;
  Begin
  GetCurrKeyNum := GetKeyNum(GetCurrCtr);
  End;

Function Index.GetCurrRecord: LongInt;
  Begin
  GetCurrRecord := GetKeyRecord(GetCurrCtr);
  End;


{ ---- NDX key insertion ----
  Node layout: NumItems keyed entries of KeySize bytes (LongInt child block,
  LongInt record number, key).  Leaf entries have child = 0.  A branch node
  has NumItems + 1 pointers: the last entry holds only a child block.  A
  branch key is the highest key found below its child, so a search takes the
  first branch key that is >= the search key.  Leaves are not chained.}

Type
  WorkBuf = Array[0..1599] of Byte;     {room for a full node plus one entry}
  PLong = ^LongInt;


Function WGetL(Var W: WorkBuf; Ofs: Word): LongInt;
  Begin
  WGetL := PLong(@W[Ofs])^;
  End;


Procedure WPutL(Var W: WorkBuf; Ofs: Word; V: LongInt);
  Begin
  PLong(@W[Ofs])^ := V;
  End;


Procedure WPutEntry(Var W: WorkBuf; Ent, KS, KL: Word; Child, Rec: LongInt; Var Key: WorkBuf);
  Begin
  FillChar(W[(Ent - 1) * KS], KS, 0);
  WPutL(W, (Ent - 1) * KS, Child);
  WPutL(W, (Ent - 1) * KS + 4, Rec);
  Move(Key, W[(Ent - 1) * KS + 8], KL);
  End;


{Compare key of entry Ent in W with search key SK: -1, 0, 1 for <, =, >}
Function WCmpKey(Var W: WorkBuf; Ent, KS, KL: Word; IsNum: Boolean; Var SK: WorkBuf): Integer;
  Var
    i: Word;
    A, B: Double;
    Ofs: Word;

  Begin
  WCmpKey := 0;
  Ofs := (Ent - 1) * KS + 8;
  If IsNum Then
    Begin
    Move(W[Ofs], A, SizeOf(Double));
    Move(SK, B, SizeOf(Double));
    If A < B Then
      WCmpKey := -1
    Else
      If A > B Then
        WCmpKey := 1;
    End
  Else
    Begin
    i := 0;
    While (i < KL) and (W[Ofs + i] = SK[i]) Do
      Inc(i);
    If i < KL Then
      If W[Ofs + i] < SK[i] Then
        WCmpKey := -1
      Else
        WCmpKey := 1;
    End;
  End;


Procedure Index.WriteHeader;
  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210
  Else
    If Idx^.ReadOnly Then
      IdxError := 1090;
  If IdxError = 0 Then
    Begin
    Seek(Idx^.IdxFile, 0);
    IdxError := IoResult;
    End;
  If IdxError = 0 Then
    Begin
    BlockWrite(Idx^.IdxFile, Idx^.IdxHdr, 1);
    IdxError := IoResult;
    End;
  End;


Procedure Index.PutFrom(Num: LongInt; Var Src; Count, Items: Word);
  {Store Count entries from Src as node Num holding Items keys}
  Var
    Tmp: Word;
    i: Word;
    Bytes: Word;

  Begin
  Tmp := FindNodeBuff(Num);
  If Tmp = 0 Then
    Tmp := GetOldestBuff;
  For i := 1 to Idx^.BuffCount Do
    If Idx^.BuffUsed[i] < $fff0 Then
      Inc(Idx^.BuffUsed[i]);
  Idx^.BuffUsed[Tmp] := 0;
  Idx^.NodeNum[Tmp] := 0;
  SetNodePtr(Tmp);
  Idx^.Node^.NumItems := Items;
  Idx^.Node^.Extra := 0;
  FillChar(Idx^.Node^.Data, SizeOf(Idx^.Node^.Data), 0);
  Bytes := Count * Idx^.IdxHdr.KeySize;
  If Bytes > SizeOf(Idx^.Node^.Data) Then
    Bytes := SizeOf(Idx^.Node^.Data);
  Move(Src, Idx^.Node^.Data, Bytes);
  PutNode(Num);
  End;


Procedure Index.InsertRaw(Var KeyBuf; RecNum: LongInt);
  Var
    KS, KL, KPN: Word;
    IsNum: Boolean;
    SK, PK, W: WorkBuf;
    Blk: Array[1..MaxIdxLvl] of LongInt;
    Pos: Array[1..MaxIdxLvl] of Word;
    Lv, p, q, n, Left, Mid: Word;
    OldBlk, NewBlk, RootBlk: LongInt;
    Leaf: Boolean;
    Split: Boolean;

  Function NewBlock: LongInt;
    Begin
    NewBlock := Idx^.IdxHdr.NextEmpty;
    Inc(Idx^.IdxHdr.NextEmpty);
    End;

  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210
  Else
    If Idx^.ReadOnly Then
      IdxError := 1090;
  If IdxError <> 0 Then
    Exit;
  KS := Idx^.IdxHdr.KeySize;
  KL := Idx^.IdxHdr.KeyLgth;
  KPN := Idx^.IdxHdr.KeysPerNode;
  If KPN > 504 Div KS Then
    KPN := 504 Div KS;
  IsNum := (Idx^.IdxHdr.DataType <> 0);
  If ((KL = 0) or (KPN < 2) or (KS < KL + 8) or (KS > 264)) Then
    Begin
    IdxError := 1040;                  {header is not usable}
    Exit;
    End;
  FillChar(SK, SizeOf(SK), 0);
  Move(KeyBuf, SK, KL);

  {Walk down to the leaf, remembering the way}
  Lv := 1;
  Blk[1] := Idx^.IdxHdr.Root;
  Repeat
    FillChar(W, SizeOf(W), 0);
    GetNode(Blk[Lv]);
    If IdxError <> 0 Then
      Exit;
    n := Idx^.Node^.NumItems;
    If n * KS > SizeOf(Idx^.Node^.Data) Then
      Begin
      IdxError := 1040;
      Exit;
      End;
    Move(Idx^.Node^.Data, W, SizeOf(Idx^.Node^.Data));
    Leaf := (WGetL(W, 0) = 0);
    If Not Leaf Then
      Begin
      p := 1;
      While ((p <= n) and (WCmpKey(W, p, KS, KL, IsNum, SK) <= 0)) Do
        Inc(p);
      Pos[Lv] := p;
      If Lv >= MaxIdxLvl Then
        Begin
        IdxError := 1100;              {tree deeper than we can track}
        Exit;
        End;
      Blk[Lv + 1] := WGetL(W, (p - 1) * KS);
      Inc(Lv);
      End;
  Until Leaf;

  {Insert after any equal keys}
  q := 1;
  While ((q <= n) and (WCmpKey(W, q, KS, KL, IsNum, SK) <= 0)) Do
    Inc(q);
  Move(W[(q - 1) * KS], W[q * KS], (n - q + 1) * KS);
  WPutEntry(W, q, KS, KL, 0, RecNum, SK);
  Inc(n);
  If n <= KPN Then
    Begin
    PutFrom(Blk[Lv], W, n, n);
    Exit;
    End;

  {Leaf is over full: split it, left half stays in the old block}
  Left := (n + 1) Div 2;
  Move(W[(Left - 1) * KS + 8], PK, KL);      {highest key left behind}
  OldBlk := Blk[Lv];
  NewBlk := NewBlock;
  PutFrom(OldBlk, W, Left, Left);
  If IdxError = 0 Then
    PutFrom(NewBlk, W[Left * KS], n - Left, n - Left);

  {Push the split up until a parent has room}
  Split := True;
  While ((IdxError = 0) and Split) Do
    Begin
    If Lv = 1 Then
      Begin
      RootBlk := NewBlock;                    {tree grows one level}
      FillChar(W, SizeOf(W), 0);
      WPutEntry(W, 1, KS, KL, OldBlk, 0, PK);
      WPutL(W, KS, NewBlk);
      PutFrom(RootBlk, W, 2, 1);
      Idx^.IdxHdr.Root := RootBlk;
      Split := False;
      End
    Else
      Begin
      Dec(Lv);
      FillChar(W, SizeOf(W), 0);
      GetNode(Blk[Lv]);
      If IdxError = 0 Then
        Begin
        n := Idx^.Node^.NumItems;
        Move(Idx^.Node^.Data, W, SizeOf(Idx^.Node^.Data));
        p := Pos[Lv];
        {the pointer that led down here now needs a left sibling in front of it}
        Move(W[(p - 1) * KS], W[p * KS], (n - p + 2) * KS);
        WPutEntry(W, p, KS, KL, OldBlk, 0, PK);
        WPutL(W, p * KS, NewBlk);
        Inc(n);
        If n <= KPN Then
          Begin
          PutFrom(Blk[Lv], W, n + 1, n);
          Split := False;
          End
        Else
          Begin
          Mid := (n + 1) Div 2;                {this key moves up}
          Move(W[(Mid - 1) * KS + 8], PK, KL);
          FillChar(W[(Mid - 1) * KS + 4], KS - 4, 0);   {becomes pointer only}
          OldBlk := Blk[Lv];
          NewBlk := NewBlock;
          PutFrom(OldBlk, W, Mid, Mid - 1);
          If IdxError = 0 Then
            PutFrom(NewBlk, W[Mid * KS], n + 1 - Mid, n - Mid);
          End;
        End;
      End;
    End;
  If IdxError = 0 Then
    WriteHeader;
  Idx^.Level := 1;                           {position is no longer valid}
  Idx^.IdxPath[1].IdxCtr := 1;
  End;


Procedure Index.InsertKey(KeyVal: String; RecNum: LongInt);
  Var
    K: WorkBuf;

  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210
  Else
    If Idx^.IdxHdr.DataType <> 0 Then
      IdxError := 1050;                      {not a character index}
  If IdxError = 0 Then
    Begin
    FillChar(K, SizeOf(K), ' ');
    If Length(KeyVal) > Idx^.IdxHdr.KeyLgth Then
      KeyVal[0] := Char(Idx^.IdxHdr.KeyLgth);
    If Length(KeyVal) > 0 Then
      Move(KeyVal[1], K, Length(KeyVal));
    InsertRaw(K, RecNum);
    End;
  End;


Procedure Index.InsertNumKey(Num: Double; RecNum: LongInt);
  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210
  Else
    If ((Idx^.IdxHdr.DataType = 0) or (Idx^.IdxHdr.KeyLgth <> SizeOf(Double))) Then
      IdxError := 1050;                      {not a numeric index}
  If IdxError = 0 Then
    InsertRaw(Num, RecNum);
  End;


Procedure Index.DeleteRaw(Var KeyBuf; RecNum: LongInt);
  {Remove the entry holding this key and record number, then repair the tree:
   a node left under half full takes entries from a neighbour, or is merged
   into it when both fit in one node (the emptied block is left unused: the
   NDX format has no free list).  A branch key always equals the highest key
   below its child, so every change to a node's highest key is carried up to
   the key that describes it.}
  Var
    KS, KL, KPN, MinLeaf, MinBr: Word;
    IsNum: Boolean;
    SK, H, PK, W, WP, WS, C: WorkBuf;
    Blk: Array[1..MaxIdxLvl] of LongInt;
    Pos, Cnt: Array[1..MaxIdxLvl] of Word;
    Lv, j, l, p, q, n, np, ns, T, a, b, pL, pR: Word;
    Leaf, Found, Stop, WasLast, HasH, RootMoved, Dirty, Under, Finished, XLeft: Boolean;
    LBlk, RBlk, SBlk: LongInt;

  Procedure Load(Lvl: Word);
    Begin
    FillChar(W, SizeOf(W), 0);
    GetNode(Blk[Lvl]);
    If IdxError = 0 Then
      Begin
      n := Idx^.Node^.NumItems;
      Move(Idx^.Node^.Data, W, SizeOf(Idx^.Node^.Data));
      Cnt[Lvl] := n;
      End;
    End;

  {Read a node into Dst}
  Procedure LoadInto(Num: LongInt; Var Dst: WorkBuf; Var Items: Word);
    Begin
    FillChar(Dst, SizeOf(Dst), 0);
    GetNode(Num);
    If IdxError = 0 Then
      Begin
      Items := Idx^.Node^.NumItems;
      Move(Idx^.Node^.Data, Dst, SizeOf(Idx^.Node^.Data));
      End;
    End;

  {Write the node held in W}
  Procedure PutX(Lvl: Word);
    Begin
    If Lvl = Lv Then
      PutFrom(Blk[Lvl], W, n, n)
    Else
      PutFrom(Blk[Lvl], W, n + 1, n);
    End;

  {Join two neighbouring nodes into C.  A branch node's last pointer needs a
   key of its own once another node follows it: the parent already holds it.}
  Procedure Join(Var L, R: WorkBuf; nl, nr: Word; Leafs: Boolean);
    Begin
    FillChar(C, SizeOf(C), 0);
    If Leafs Then
      Begin
      Move(L, C, nl * KS);
      Move(R, C[nl * KS], nr * KS);
      T := nl + nr;
      End
    Else
      Begin
      Move(L, C, nl * KS);
      WPutL(C, nl * KS, WGetL(L, nl * KS));
      Move(WP[(pL - 1) * KS + 8], C[nl * KS + 8], KL);
      Move(R, C[(nl + 1) * KS], (nr + 1) * KS);
      T := nl + nr + 1;
      End;
    End;

  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210
  Else
    If Idx^.ReadOnly Then
      IdxError := 1090;
  If IdxError <> 0 Then
    Exit;
  KS := Idx^.IdxHdr.KeySize;
  KL := Idx^.IdxHdr.KeyLgth;
  KPN := Idx^.IdxHdr.KeysPerNode;
  If KPN > 504 Div KS Then
    KPN := 504 Div KS;
  IsNum := (Idx^.IdxHdr.DataType <> 0);
  If ((KL = 0) or (KPN < 2) or (KS < KL + 8) or (KS > 264)) Then
    Begin
    IdxError := 1040;
    Exit;
    End;
  MinLeaf := (KPN + 1) Div 2;
  MinBr := KPN Div 2;
  FillChar(SK, SizeOf(SK), 0);
  Move(KeyBuf, SK, KL);
  FillChar(H, SizeOf(H), 0);
  RootMoved := False;

  {Down to the first leaf that can hold this key}
  Lv := 1;
  Blk[1] := Idx^.IdxHdr.Root;
  Repeat
    Load(Lv);
    If IdxError <> 0 Then
      Exit;
    If n * KS > SizeOf(Idx^.Node^.Data) Then
      Begin
      IdxError := 1040;
      Exit;
      End;
    Leaf := (WGetL(W, 0) = 0);
    If Not Leaf Then
      Begin
      p := 1;
      While ((p <= n) and (WCmpKey(W, p, KS, KL, IsNum, SK) < 0)) Do
        Inc(p);
      Pos[Lv] := p;
      If Lv >= MaxIdxLvl Then
        Begin
        IdxError := 1100;
        Exit;
        End;
      Blk[Lv + 1] := WGetL(W, (p - 1) * KS);
      Inc(Lv);
      End;
  Until Leaf;

  {Find the entry with this key and record number; equal keys can run on into
   the next leaf, so step sideways when needed}
  q := 1;
  While ((q <= n) and (WCmpKey(W, q, KS, KL, IsNum, SK) < 0)) Do
    Inc(q);
  Found := False;
  Stop := False;
  While ((Not Found) and (Not Stop)) Do
    Begin
    If q > n Then
      Begin
      j := Lv;
      If j > 1 Then
        Dec(j);
      While ((j > 1) and (Pos[j] > Cnt[j])) Do
        Dec(j);
      If ((Lv = 1) or (Pos[j] > Cnt[j])) Then
        Stop := True                      {no further leaf}
      Else
        Begin
        Inc(Pos[j]);
        Load(j);
        If IdxError <> 0 Then
          Exit;
        Blk[j + 1] := WGetL(W, (Pos[j] - 1) * KS);
        For l := j + 1 to Lv Do
          Begin
          Load(l);
          If IdxError <> 0 Then
            Exit;
          If l < Lv Then
            Begin
            Pos[l] := 1;
            Blk[l + 1] := WGetL(W, 0);
            End;
          End;
        q := 1;
        End;
      End
    Else
      If WCmpKey(W, q, KS, KL, IsNum, SK) <> 0 Then
        Stop := True                      {passed all equal keys}
      Else
        If WGetL(W, (q - 1) * KS + 4) = RecNum Then
          Found := True
        Else
          Inc(q);
    End;
  If Not Found Then
    Begin
    IdxError := 1110;                     {key / record not in the index}
    Exit;
    End;

  {Take it out of the leaf; W now holds the changed node, not yet written}
  WasLast := (q = n);
  Move(W[q * KS], W[(q - 1) * KS], (n - q + 1) * KS);
  FillChar(W[(n - 1) * KS], KS, 0);
  Dec(n);
  Dirty := True;
  HasH := False;
  If WasLast and (n > 0) Then
    Begin
    Move(W[(n - 1) * KS + 8], H, KL);
    HasH := True;
    End;

  {Repair upward, one level per pass; W is the node at level j}
  j := Lv;
  Finished := False;
  While ((IdxError = 0) and (Not Finished)) Do
    Begin
    Leaf := (j = Lv);
    If j = 1 Then
      Begin
      If Dirty Then
        PutX(1);
      Finished := True;
      End
    Else
      Begin
      Under := Dirty and ((Leaf and (n < MinLeaf)) or ((Not Leaf) and (n < MinBr)));
      If Not Under Then
        Begin
        If Dirty Then
          PutX(j);
        If Not HasH Then
          Finished := True
        Else
          Begin                             {its highest key changed}
          LoadInto(Blk[j - 1], WP, np);
          If IdxError = 0 Then
            Begin
            p := Pos[j - 1];
            If p <= np Then
              Begin
              Move(H, WP[(p - 1) * KS + 8], KL);
              PutFrom(Blk[j - 1], WP, np + 1, np);
              Finished := True;
              End
            Else
              Begin                         {last child: parent's highest changed too}
              W := WP;
              n := np;
              Dirty := False;
              Dec(j);
              End;
            End;
          End;
        End
      Else
        Begin                               {under half full: borrow or merge}
        LoadInto(Blk[j - 1], WP, np);
        If IdxError <> 0 Then
          Exit;
        p := Pos[j - 1];
        If np = 0 Then
          Begin                             {nobody to share with}
          PutX(j);
          Finished := True;
          End
        Else
          Begin
          If HasH and (p <= np) Then
            Begin
            Move(H, WP[(p - 1) * KS + 8], KL);   {parent's key for this node}
            HasH := False;
            End;
          XLeft := (p <= np);
          If XLeft Then
            Begin
            pL := p;
            SBlk := WGetL(WP, p * KS);
            End
          Else
            Begin
            pL := p - 1;
            SBlk := WGetL(WP, (p - 2) * KS);
            End;
          pR := pL + 1;
          LoadInto(SBlk, WS, ns);
          If IdxError <> 0 Then
            Exit;
          If XLeft Then
            Begin
            LBlk := Blk[j];
            RBlk := SBlk;
            Join(W, WS, n, ns, Leaf);
            End
          Else
            Begin
            LBlk := SBlk;
            RBlk := Blk[j];
            Join(WS, W, ns, n, Leaf);
            End;
          If T <= KPN Then
            Begin                           {both fit in one node: merge}
            If Leaf Then
              PutFrom(LBlk, C, T, T)
            Else
              PutFrom(LBlk, C, T + 1, T);
            Move(WP[pL * KS], WP[(pL - 1) * KS], (np + 1 - pL) * KS);
            FillChar(WP[np * KS], KS, 0);
            WPutL(WP, (pL - 1) * KS, LBlk);       {survivor takes the right node's place}
            If pR <= np Then
              Begin
              If Leaf and (T > 0) Then
                Move(C[(T - 1) * KS + 8], WP[(pL - 1) * KS + 8], KL);
              End
            Else
              If Leaf and (T > 0) Then
                Begin                       {merged node is now the last child}
                Move(C[(T - 1) * KS + 8], H, KL);
                HasH := True;
                End;
            Dec(np);
            W := WP;
            n := np;
            Dirty := True;
            Dec(j);
            End
          Else
            Begin                           {too many for one node: share evenly}
            If Leaf Then
              Begin
              a := T Div 2;
              b := T - a;
              PutFrom(LBlk, C, a, a);
              PutFrom(RBlk, C[a * KS], b, b);
              Move(C[(a - 1) * KS + 8], WP[(pL - 1) * KS + 8], KL);
              If pR <= np Then
                Move(C[(T - 1) * KS + 8], WP[(pR - 1) * KS + 8], KL);
              End
            Else
              Begin
              a := (T - 1) Div 2;
              b := T - 1 - a;
              Move(C[a * KS + 8], PK, KL);           {middle key goes up}
              FillChar(C[a * KS + 4], KS - 4, 0);    {left keeps only its pointer}
              PutFrom(LBlk, C, a + 1, a);
              PutFrom(RBlk, C[(a + 1) * KS], b + 1, b);
              Move(PK, WP[(pL - 1) * KS + 8], KL);
              End;
            PutFrom(Blk[j - 1], WP, np + 1, np);
            If HasH Then
              Begin
              W := WP;
              n := np;
              Dirty := False;
              Dec(j);
              End
            Else
              Finished := True;
            End;
          End;
        End;
      End;
    End;

  {a root left with a single pointer only adds a level: drop it}
  While IdxError = 0 Do
    Begin
    GetNode(Idx^.IdxHdr.Root);
    If IdxError = 0 Then
      If ((Idx^.Node^.NumItems = 0) and (PLong(@Idx^.Node^.Data)^ <> 0)) Then
        Begin
        Idx^.IdxHdr.Root := PLong(@Idx^.Node^.Data)^;
        RootMoved := True;
        End
      Else
        Break;
    End;
  If ((IdxError = 0) and RootMoved) Then
    WriteHeader;
  Idx^.Level := 1;                           {position is no longer valid}
  Idx^.IdxPath[1].IdxCtr := 1;
  End;


Procedure Index.DeleteKey(KeyVal: String; RecNum: LongInt);
  Var
    K: WorkBuf;

  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210
  Else
    If Idx^.IdxHdr.DataType <> 0 Then
      IdxError := 1050;
  If IdxError = 0 Then
    Begin
    FillChar(K, SizeOf(K), ' ');
    If Length(KeyVal) > Idx^.IdxHdr.KeyLgth Then
      KeyVal[0] := Char(Idx^.IdxHdr.KeyLgth);
    If Length(KeyVal) > 0 Then
      Move(KeyVal[1], K, Length(KeyVal));
    DeleteRaw(K, RecNum);
    End;
  End;


Procedure Index.DeleteNumKey(Num: Double; RecNum: LongInt);
  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210
  Else
    If ((Idx^.IdxHdr.DataType = 0) or (Idx^.IdxHdr.KeyLgth <> SizeOf(Double))) Then
      IdxError := 1050;
  If IdxError = 0 Then
    DeleteRaw(Num, RecNum);
  End;


{ ---- rebuilding an index ---- }

{Julian day number of a Gregorian date: the key dBase stores for date indexes}
Function JulianDay(Y, M, D: LongInt): LongInt;
  Var
    A, Y2, M2: LongInt;

  Begin
  A := (14 - M) Div 12;
  Y2 := Y + 4800 - A;
  M2 := M + 12 * A - 3;
  JulianDay := D + (153 * M2 + 2) Div 5 + 365 * Y2 + Y2 Div 4 - Y2 Div 100 +
               Y2 Div 400 - 32045;
  End;


{Write the index again from Total entries held in memory, packed full.  Entry
 i is KeyLgth key bytes followed by a LongInt record number, at
 Ents + (i - 1) * (KeyLgth + 4).  Ord, when not nil, lists the entry numbers
 in key order (array of LongInt from 1); nil means Ents is already in order.
 The new file is built beside the old one, which is only replaced once the
 new one is complete.}
Procedure Index.BuildFile(Ents, Ord: Pointer; Total: LongInt);
  Type
    PByteArr = ^Byte;

  Var
    KS, KL, KPN, Per: Word;
    F: File;
    TmpName: String;
    Nd: IdxNodeType;
    Hdr: IdxHdrType;
    Kids, NewKids: Pointer;       {block number + highest key, per node of a level}
    KidSize: Word;
    NKids, NNodes, Base, Extra, Cnt, i, k, e, NextBlock, Sz: LongInt;
    Ok: Boolean;

  Function EntryPtr(Idx_: LongInt): Pointer;
    Var
      E_: LongInt;

    Begin
    If Ord = Nil Then
      E_ := Idx_
    Else
      E_ := PLong(PtrUInt(Ord) + (Idx_ - 1) * 4)^;
    EntryPtr := Pointer(PtrUInt(Ents) + (E_ - 1) * (KL + 4));
    End;

  Function KidPtr(Buf: Pointer; Num: LongInt): Pointer;
    Begin
    KidPtr := Pointer(PtrUInt(Buf) + (Num - 1) * KidSize);
    End;

  Procedure WriteNode;
    Begin
    BlockWrite(F, Nd, 1);
    IdxError := IoResult;
    End;

  Procedure NewNode(Items: Word);
    Begin
    FillChar(Nd, SizeOf(Nd), 0);
    Nd.NumItems := Items;
    End;

  Procedure PutNdL(Ofs: Word; V: LongInt);
    Begin
    PLong(@Nd.Data[Ofs + 1])^ := V;
    End;

  Begin
  KS := Idx^.IdxHdr.KeySize;
  KL := Idx^.IdxHdr.KeyLgth;
  KPN := Idx^.IdxHdr.KeysPerNode;
  If KPN > 504 Div KS Then
    KPN := 504 Div KS;
  If ((KL = 0) or (KPN < 2) or (KS < KL + 8) or (KS > 264)) Then
    Begin
    IdxError := 1040;
    Exit;
    End;
  Per := KPN + 1;                              {children per branch node}
  KidSize := 4 + KL;
  If Total < 1 Then
    NKids := 1
  Else
    NKids := (Total + KPN - 1) Div KPN;        {leaves}
  Sz := NKids * KidSize;
  GetMem(Kids, Sz);
  GetMem(NewKids, Sz);
  TmpName := Idx^.FName + '.$$$';
  Assign(F, TmpName);
  ReWrite(F, 512);
  IdxError := IoResult;
  If IdxError = 0 Then
    Begin
    FillChar(Nd, SizeOf(Nd), 0);
    BlockWrite(F, Nd, 1);                      {header block, filled in at the end}
    IdxError := IoResult;
    End;
  NextBlock := 1;

  {leaves, sizes as even as possible so the last one is not short}
  Base := Total Div NKids;
  Extra := Total Mod NKids;
  k := 0;
  For i := 1 to NKids Do
    If IdxError = 0 Then
      Begin
      Cnt := Base;
      If i <= Extra Then
        Inc(Cnt);
      NewNode(Cnt);
      For e := 1 to Cnt Do
        Begin
        Inc(k);
        PutNdL((e - 1) * KS, 0);
        PutNdL((e - 1) * KS + 4, PLong(PtrUInt(EntryPtr(k)) + KL)^);
        Move(EntryPtr(k)^, Nd.Data[(e - 1) * KS + 9], KL);
        End;
      WriteNode;
      PLong(KidPtr(Kids, i))^ := NextBlock;
      FillChar(PByteArr(PtrUInt(KidPtr(Kids, i)) + 4)^, KL, 0);
      If Cnt > 0 Then
        Move(Nd.Data[(Cnt - 1) * KS + 9], PByteArr(PtrUInt(KidPtr(Kids, i)) + 4)^, KL);
      Inc(NextBlock);
      End;

  {branch levels until a single node is left}
  While ((IdxError = 0) and (NKids > 1)) Do
    Begin
    NNodes := (NKids + Per - 1) Div Per;
    Base := NKids Div NNodes;
    Extra := NKids Mod NNodes;
    k := 0;
    For i := 1 to NNodes Do
      If IdxError = 0 Then
        Begin
        Cnt := Base;
        If i <= Extra Then
          Inc(Cnt);
        NewNode(Cnt - 1);
        For e := 1 to Cnt Do
          Begin
          Inc(k);
          PutNdL((e - 1) * KS, PLong(KidPtr(Kids, k))^);
          If e < Cnt Then
            Move(PByteArr(PtrUInt(KidPtr(Kids, k)) + 4)^, Nd.Data[(e - 1) * KS + 9], KL);
          End;
        WriteNode;
        PLong(KidPtr(NewKids, i))^ := NextBlock;
        Move(PByteArr(PtrUInt(KidPtr(Kids, k)) + 4)^,
             PByteArr(PtrUInt(KidPtr(NewKids, i)) + 4)^, KL);
        Inc(NextBlock);
        End;
    {the new level becomes the list to join next time round}
    Move(NewKids^, Kids^, NNodes * KidSize);
    NKids := NNodes;
    End;

  If IdxError = 0 Then
    Begin
    Hdr := Idx^.IdxHdr;
    Hdr.Root := NextBlock - 1;
    Hdr.NextEmpty := NextBlock;
    Seek(F, 0);
    IdxError := IoResult;
    If IdxError = 0 Then
      Begin
      BlockWrite(F, Hdr, 1);
      IdxError := IoResult;
      End;
    End;
  Close(F);
  Ok := (IoResult = 0) and (IdxError = 0);
  FreeMem(Kids, Sz);
  FreeMem(NewKids, Sz);

  {swap the new file in}
  If Ok Then
    Begin
    Close(Idx^.IdxFile);
    IdxError := IoResult;
    Idx^.Opened := False;
    If IdxError = 0 Then
      Begin
      Erase(Idx^.IdxFile);
      IdxError := IoResult;
      End;
    If IdxError = 0 Then
      Begin
      Rename(F, Idx^.FName);
      IdxError := IoResult;
      End;
    If IdxError = 0 Then
      Begin
      Assign(Idx^.IdxFile, Idx^.FName);
      FileMode := fmReadWrite + fmDenyNone;
      Reset(Idx^.IdxFile, 512);
      IdxError := IoResult;
      End;
    If IdxError = 0 Then
      Begin
      BlockRead(Idx^.IdxFile, Idx^.IdxHdr, 1);
      IdxError := IoResult;
      End;
    If IdxError = 0 Then
      Begin
      Idx^.Opened := True;
      For i := 1 to Idx^.BuffCount Do
        Idx^.NodeNum[i] := 0;                  {nothing cached is valid now}
      Idx^.CurrNum := 0;
      Idx^.Level := 1;
      Idx^.IdxPath[1].IdxCtr := 1;
      End;
    End
  Else
    Begin
    Erase(F);                                  {leave the old file alone}
    i := IoResult;
    End;
  End;


Procedure Index.Compact;
  Var
    KS, KL: Word;
    Total, i: LongInt;
    Ents: Pointer;
    Sz: LongInt;
    Ctr: Word;
    Empty: Boolean;

  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210
  Else
    If Idx^.ReadOnly Then
      IdxError := 1090;
  If IdxError <> 0 Then
    Exit;
  KS := Idx^.IdxHdr.KeySize;
  KL := Idx^.IdxHdr.KeyLgth;
  GetNode(Idx^.IdxHdr.Root);
  If IdxError <> 0 Then
    Exit;
  Empty := ((Idx^.Node^.NumItems = 0) and (PLong(@Idx^.Node^.Data)^ = 0));
  {count the keys}
  Total := 0;
  If Not Empty Then
    Begin
    SeekFirst;
    While IdxError = 0 Do
      Begin
      Inc(Total);
      SeekNext;
      End;
    If IdxError = 9999 Then
      IdxError := 0;                           {ran off the end: normal}
    End;
  If IdxError <> 0 Then
    Exit;
  If (Total + 1) * (KL + 4) > 1024 * 1024 * 1024 Then
    Begin
    IdxError := 1120;                          {too big to hold in memory}
    Exit;
    End;
  Sz := (Total + 1) * (KL + 4);
  GetMem(Ents, Sz);
  {read them all, in order}
  If Total > 0 Then
    Begin
    SeekFirst;
    i := 0;
    While ((IdxError = 0) and (i < Total)) Do
      Begin
      Inc(i);
      Ctr := GetCurrCtr;
      Move(Idx^.Node^.Data[(Ctr - 1) * KS + 9],
           PByte(PtrUInt(Ents) + (i - 1) * (KL + 4))^, KL);
      PLong(PtrUInt(Ents) + (i - 1) * (KL + 4) + KL)^ := GetCurrRecord;
      SeekNext;
      End;
    If IdxError = 9999 Then
      IdxError := 0;
    End;
  If IdxError = 0 Then
    BuildFile(Ents, Nil, Total);
  FreeMem(Ents, Sz);
  End;


Procedure Index.ReindexField(Var DB: DataBase; FldNum: Word; Upper: Boolean);
  Var
    KL: Word;
    IsNum: Boolean;
    Total, i, r, Sz, W, Lo, Mid, Hi, A, B, K: LongInt;
    Ents: Pointer;
    Src, Dst, Tmp: Pointer;
    Ft: Char;
    S: String;
    Dbl: Double;
    Code: Integer;
    Y, M, D: LongInt;

  Function Less(X, Z: LongInt): Boolean;   {entry X sorts before entry Z}
    Var
      P1, P2: Pointer;
      V1, V2: Double;
      j: Word;

    Begin
    P1 := Pointer(PtrUInt(Ents) + (X - 1) * (KL + 4));
    P2 := Pointer(PtrUInt(Ents) + (Z - 1) * (KL + 4));
    If IsNum Then
      Begin
      Move(P1^, V1, SizeOf(Double));
      Move(P2^, V2, SizeOf(Double));
      If V1 <> V2 Then
        Less := V1 < V2
      Else
        Less := X < Z;
      End
    Else
      Begin
      j := 0;
      While ((j < KL) and (PByte(PtrUInt(P1) + j)^ = PByte(PtrUInt(P2) + j)^)) Do
        Inc(j);
      If j < KL Then
        Less := PByte(PtrUInt(P1) + j)^ < PByte(PtrUInt(P2) + j)^
      Else
        Less := X < Z;                        {equal keys stay in record order}
      End;
    End;

  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210
  Else
    If Idx^.ReadOnly Then
      IdxError := 1090
    Else
      If ((FldNum < 1) or (FldNum > DB.DB^.NumFields)) Then
        IdxError := 1020;
  If IdxError <> 0 Then
    Exit;
  KL := Idx^.IdxHdr.KeyLgth;
  Ft := DB.DB^.DBFields[FldNum].FldType;
  IsNum := (Idx^.IdxHdr.DataType <> 0);
  If ((Ft = 'C') and IsNum) or ((Ft in ['N', 'D']) and ((Not IsNum) or (KL <> SizeOf(Double)))) or
     (Not (Ft in ['C', 'N', 'D'])) Then
    Begin
    IdxError := 1050;                          {field type does not match the index}
    Exit;
    End;
  Total := DB.NumberOfRecords;
  If (Total + 1) * (KL + 4) > 512 * 1024 * 1024 Then
    Begin
    IdxError := 1120;
    Exit;
    End;
  Sz := (Total + 1) * (KL + 4);
  GetMem(Ents, Sz);
  FillChar(Ents^, Sz, 0);
  For r := 1 to Total Do
    If IdxError = 0 Then
      Begin
      DB.DBError := 0;
      DB.GetRecord(r);
      If DB.DBError <> 0 Then
        IdxError := DB.DBError
      Else
        Begin
        S := DB.GetField(FldNum);
        If Ft = 'C' Then
          Begin
          If Upper Then
            For i := 1 to Length(S) Do
              S[i] := UpCase(S[i]);
          While Length(S) < KL Do
            S := S + ' ';
          Move(S[1], PByte(PtrUInt(Ents) + (r - 1) * (KL + 4))^, KL);
          End
        Else
          Begin
          Dbl := 0;
          If Ft = 'N' Then
            Begin
            S := StripBoth(S, ' ');
            If S <> '' Then
              Begin
              Val(S, Dbl, Code);
              If Code <> 0 Then
                Dbl := 0;
              End;
            End
          Else
            Begin                              {YYYYMMDD}
            Y := 0; M := 0; D := 0;
            If Length(S) >= 8 Then
              Begin
              Val(Copy(S, 1, 4), Y, Code);
              If Code = 0 Then
                Val(Copy(S, 5, 2), M, Code);
              If Code = 0 Then
                Val(Copy(S, 7, 2), D, Code);
              If (Code = 0) and (M >= 1) and (M <= 12) and (D >= 1) Then
                Dbl := JulianDay(Y, M, D);
              End;
            End;
          Move(Dbl, PByte(PtrUInt(Ents) + (r - 1) * (KL + 4))^, SizeOf(Double));
          End;
        PLong(PtrUInt(Ents) + (r - 1) * (KL + 4) + KL)^ := r;
        End;
      End;
  If IdxError = 0 Then
    Begin
    {merge sort a list of entry numbers}
    GetMem(Src, Sz Div (KL + 4) * 4 + 8);
    GetMem(Dst, Sz Div (KL + 4) * 4 + 8);
    For i := 1 to Total Do
      PLong(PtrUInt(Src) + (i - 1) * 4)^ := i;
    W := 1;
    While W < Total Do
      Begin
      Lo := 1;
      While Lo <= Total Do
        Begin
        Mid := Lo + W;
        If Mid > Total + 1 Then
          Mid := Total + 1;
        Hi := Lo + 2 * W;
        If Hi > Total + 1 Then
          Hi := Total + 1;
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
        Lo := Lo + 2 * W;
        End;
      Tmp := Src;
      Src := Dst;
      Dst := Tmp;
      W := W * 2;
      End;
    BuildFile(Ents, Src, Total);
    FreeMem(Src, Sz Div (KL + 4) * 4 + 8);
    FreeMem(Dst, Sz Div (KL + 4) * 4 + 8);
    End;
  FreeMem(Ents, Sz);
  End;


Procedure Index.Reindex(Var DB: DataBase);
  Var
    Expr: String;
    i, j: Word;
    Fld: String;
    Found: Word;
    Capitals: Boolean;

  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    Begin
    IdxError := 1210;
    Exit;
    End;
  {the key expression has to be just a field name}
  Expr := '';
  i := 1;
  While ((i <= 488) and (Idx^.IdxHdr.Expression[i] <> #0)) Do
    Begin
    Expr := Expr + UpCase(Idx^.IdxHdr.Expression[i]);
    Inc(i);
    End;
  Expr := StripBoth(Expr, ' ');
  Capitals := False;
  If ((Length(Expr) > 7) and (Copy(Expr, 1, 6) = 'UPPER(') and (Expr[Length(Expr)] = ')')) Then
    Begin
    Expr := StripBoth(Copy(Expr, 7, Length(Expr) - 7), ' ');
    Capitals := True;
    End;
  Found := 0;
  For j := 1 to DB.DB^.NumFields Do
    Begin
    Fld := '';
    i := 1;
    While ((i <= 11) and (DB.DB^.DBFields[j].Name[i] <> #0)) Do
      Begin
      Fld := Fld + UpCase(DB.DB^.DBFields[j].Name[i]);
      Inc(i);
      End;
    If ((Found = 0) and (Fld = Expr)) Then
      Found := j;
    End;
  If Found = 0 Then
    IdxError := 1130                           {expression is not a field name}
  Else
    ReindexField(DB, Found, Capitals);
  End;


Procedure Index.Done;
  Var
    i: Word;

  Begin
  IdxError := 0;
  If Idx^.Opened Then
    Begin
    Close(Idx^.IdxFile);
    IdxError := IoResult;
    End;
  For i := 1 to Idx^.BuffCount Do
    Begin
    Dispose(Idx^.NodeBuff[i]);
    End;
  Dispose(Idx);
  End;


Procedure Database.Init(Nm: String);
  Var
    i: Word;

  Begin
  New(DB);
  DB^.NumFields := 0;
  DB^.Name := Nm;
  DB^.DBHdr.NumRecs := 0;
  For i := 12 to 31 Do
    DB^.DBHdr.Rsvd[i] := 0;
  DB^.Opened := False;
  DB^.ReadOnly := False;
  DB^.Level7 := False;               {New does not clear memory}
  DB^.Level2 := False;
  DB^.CreateOk := True;
  DB^.CurrRec := 0;
  DBError := 0;
  End;


Procedure Database.Done;
  Const
    EofByte: Byte = 26;

  Var
    k: Word;

  Begin
  DBError := 0;
  If DB^.Opened Then
    Begin
    If Not DB^.ReadOnly Then
      Begin
      If DB^.Level2 Then
        Begin                               {only the 16 bit record count (bytes 1 and 2) changes}
        Seek(DB^.DBFile, 1);
        DBError := IoResult;
        If DBError = 0 Then
          Begin
          k := DB^.DBHdr.NumRecs And $FFFF;
          BlockWrite(DB^.DBFile, k, 2);
          DBError := IoResult;
          End;
        If DBError = 0 Then
          Begin                             {the file ends with a $1A mark}
          Seek(DB^.DBFile, DB^.DBHdr.HdrLgth + DB^.DBHdr.NumRecs * DB^.DBHdr.RecLgth);
          DBError := IoResult;
          If DBError = 0 Then
            Begin
            BlockWrite(DB^.DBFile, EofByte, 1);
            DBError := IoResult;
            End;
          End;
        End
      Else
        Begin
        Seek(DB^.DBFile, 0);
        DBError := IoResult;
        If DBError = 0 Then
          Begin
          BlockWrite(DB^.DBFile, DB^.DBHdr, SizeOf(DBHdrType));
          DBError := IoResult;
          End;
        End;
      End;
    Close(DB^.DBFile);         {always close, even if the header write failed}
    If DBError = 0 Then
      DBError := IoResult
    Else
      If IoResult <> 0 Then;
    End;
  Dispose(DB);
  DB := nil;
  End;


Procedure Database.DBOpen;
  Begin
  OpenFile(False);
  End;


Procedure Database.DBOpenRead;
  Begin
  OpenFile(True);
  End;


Function Database.IsReadOnly: Boolean;
  Begin
  IsReadOnly := DB^.ReadOnly;
  End;


{Bit 0 of header byte 28 tells dBase and FoxPro that a production index (a structural CDX, or a
 production MDX) belongs to the table; the other bits (2 = memo file, 4 = database container) are
 left as they are.  Written at once, not only when the table is closed.}
Procedure Database.SetProductionIndex(On: Boolean);
  Var
    B: Byte;

  Begin
  DBError := 0;
  If Not DB^.Opened Then
    DBError := 1210
  Else
    If DB^.ReadOnly Then
      DBError := 1090
    Else
      If DB^.Level2 Then
        DBError := 1050                      {dBase II headers have no such byte}
      Else
        Begin
        B := DB^.DBHdr.Rsvd[28];
        If On Then
          B := B Or 1
        Else
          B := B And $FE;
        DB^.DBHdr.Rsvd[28] := B;
        Seek(DB^.DBFile, 28);
        DBError := IoResult;
        If DBError = 0 Then
          Begin
          BlockWrite(DB^.DBFile, B, 1);
          DBError := IoResult;
          End;
        End;
  End;


Function Database.HasProductionIndex: Boolean;
  Begin
  HasProductionIndex := DB^.Opened and Not DB^.Level2 and ((DB^.DBHdr.Rsvd[28] And 1) <> 0);
  End;


Function Database.TableFlags: Byte;
  Begin
  If DB^.Opened and Not DB^.Level2 Then
    TableFlags := DB^.DBHdr.Rsvd[28]
  Else
    TableFlags := 0;
  End;


{the name of a file without its folder and extension, in capitals}
Function BaseOfName(S: String): String;
  Var
    i, Start, Stop: Word;
    R: String;

  Begin
  Start := 1;
  For i := 1 to Length(S) Do
    If (S[i] = '/') or (S[i] = '\') or (S[i] = ':') Then
      Start := i + 1;
  Stop := Length(S);
  For i := Start to Length(S) Do
    If S[i] = '.' Then
      Stop := i - 1;
  R := '';
  For i := Start to Stop Do
    R := R + UpCase(S[i]);
  BaseOfName := R;
  End;


Function Database.IsProductionName(IndexName: String): Boolean;
  Begin
  IsProductionName := (BaseOfName(IndexName) <> '') and (BaseOfName(IndexName) = BaseOfName(DB^.Name));
  End;


Function Database.MarkProductionIndex(IndexName: String): Boolean;
  Begin
  MarkProductionIndex := False;
  If DB^.Opened and Not DB^.ReadOnly and Not DB^.Level2 and IsProductionName(IndexName) Then
    Begin
    SetProductionIndex(True);
    MarkProductionIndex := (DBError = 0);
    End;
  End;


Procedure Database.OpenFile(RO: Boolean);
  Var
    NumRead: Word;
    i: Word;
    AtEnd: Boolean;
    Desc: Array[0..47] of Byte;
    Raw: Array[0..31] of Byte;
    k: Word;

  Begin
  DBError := 0;
  Assign(DB^.DBFile, DataFileName(DB^.Name, 'DBF', False));
  DBError := IoResult;
  If DBError = 0 Then
    Begin
    If RO Then
      FileMode := fmReadOnly + fmDenyNone
    Else
      FileMode := fmReadWrite + fmDenyNone;
    Reset(DB^.DBFile,1);
    DBError := IoResult;
    End;
  If DBError = 0 Then
    Begin
    BlockRead(DB^.DBFile,DB^.DBHdr, SizeOf(DBHdrType), NumRead);
    DBError := IoResult;
    If ((DBError = 0) and (NumRead <> SizeOf(DBHdrType))) Then
      DBError := 1030;
    End;
  DB^.CreateOk := False;
  DB^.Level2 := False;
  {dBase II: version 2, an 8 byte header (record count and record length as
   16 bit numbers, date as month, day, year), 16 byte field descriptors from
   byte 8, header 521 bytes in all.  Turn it into the usual header.}
  If ((DBError = 0) and (DB^.DBHdr.Version = 2)) Then
    Begin
    Move(DB^.DBHdr, Raw, SizeOf(Raw));
    DB^.Level2 := True;
    DB^.DBHdr.NumRecs := Raw[1] + Raw[2] * 256;
    DB^.DBHdr.UpMonth := Raw[3];
    DB^.DBHdr.UpDay := Raw[4];
    DB^.DBHdr.UpYear := Raw[5];
    DB^.DBHdr.RecLgth := Raw[6] + Raw[7] * 256;
    DB^.DBHdr.HdrLgth := 521;
    FillChar(DB^.DBHdr.Rsvd, SizeOf(DB^.DBHdr.Rsvd), 0);
    End;
  If DBError = 0 Then
    Begin
    {Sanity check header before trusting it: a record must fit the record
     buffer and the header must at least hold the fixed part}
    If ((DB^.DBHdr.HdrLgth < SizeOf(DBHdrType) + 1) or
        (DB^.DBHdr.RecLgth < 1) or
        (DB^.DBHdr.RecLgth > SizeOf(DB^.DBRec))) Then
      DBError := 1040;
    End;
  {Read field descriptors until the $0D terminator.  The field count cannot be
   worked out from HdrLgth: dBase IV has a 1 byte terminator and Visual FoxPro
   adds a 263 byte block after it.}
  {dBase for Windows (Level 7) tables, version $04 or $8C, have a 32 byte
   language driver name after the header and 48 byte descriptors from byte 68}
  DB^.Level7 := ((DB^.DBHdr.Version = $04) or (DB^.DBHdr.Version = $8C)) and Not DB^.Level2;
  If DBError = 0 Then
    Begin
    DB^.NumFields := 0;
    AtEnd := False;
    If DB^.Level7 Then
      Begin
      Seek(DB^.DBFile, 68);
      DBError := IoResult;
      End;
    If DB^.Level2 Then
      Begin
      Seek(DB^.DBFile, 8);
      DBError := IoResult;
      End;
    While ((DBError = 0) and Not AtEnd) Do
      Begin
      If DB^.Level2 Then
        Begin
        If ((8 + DB^.NumFields * 16 >= 521) or (DB^.NumFields >= 32)) Then
          DBError := 1040          {no terminator within the 32 fields dBase II allows}
        Else
          Begin
          BlockRead(DB^.DBFile, Desc[0], 1, NumRead);
          DBError := IoResult;
          If ((DBError = 0) and (NumRead <> 1)) Then
            DBError := 1040;
          If DBError = 0 Then
            If Desc[0] = 13 Then
              AtEnd := True
            Else
              Begin
              BlockRead(DB^.DBFile, Desc[1], 15, NumRead);
              DBError := IoResult;
              If ((DBError = 0) and (NumRead <> 15)) Then
                DBError := 1040;
              If DBError = 0 Then
                Begin
                Inc(DB^.NumFields);
                With DB^.DBFields[DB^.NumFields] Do
                  Begin
                  FillChar(Name, SizeOf(Name), 0);
                  For k := 0 to 10 Do
                    Name[k + 1] := Char(Desc[k]);
                  FldType := Char(Desc[11]);
                  Lgth := Desc[12];
                  Decimals := Desc[15];
                  Addr := 0;
                  FillChar(Rsvd, SizeOf(Rsvd), 0);
                  End;
                End;
              End;
          End;
        End
      Else
      If DB^.Level7 Then
        Begin
        If 68 + DB^.NumFields * 48 >= DB^.DBHdr.HdrLgth Then
          DBError := 1040          {header ended without a terminator}
        Else
          If DB^.NumFields >= MaxDBFields Then
            DBError := 1040
          Else
            Begin
            BlockRead(DB^.DBFile, Desc[0], 1, NumRead);
            DBError := IoResult;
            If ((DBError = 0) and (NumRead <> 1)) Then
              DBError := 1040;
            If DBError = 0 Then
              If ((Desc[0] = 13) or (Desc[0] = 10)) Then
                AtEnd := True
              Else
                Begin
                BlockRead(DB^.DBFile, Desc[1], 47, NumRead);
                DBError := IoResult;
                If ((DBError = 0) and (NumRead <> 47)) Then
                  DBError := 1040;
                If DBError = 0 Then
                  Begin
                  Inc(DB^.NumFields);
                  With DB^.DBFields[DB^.NumFields] Do
                    Begin
                    FillChar(Name, SizeOf(Name), 0);
                    k := 0;
                    DB^.LongNames[DB^.NumFields] := '';
                    While ((k < 32) and (Desc[k] <> 0)) Do
                      Begin
                      If k < 11 Then
                        Name[k + 1] := Char(Desc[k]);
                      DB^.LongNames[DB^.NumFields] := DB^.LongNames[DB^.NumFields] + Char(Desc[k]);
                      Inc(k);
                      End;
                    FldType := Char(Desc[32]);
                    Lgth := Desc[33];
                    Decimals := Desc[34];
                    Addr := 0;
                    FillChar(Rsvd, SizeOf(Rsvd), 0);
                    End;
                  End;
                End;
            End;
        End
      Else
      If SizeOf(DBHdrType) + DB^.NumFields * SizeOf(DBFldType)
         >= DB^.DBHdr.HdrLgth Then
        DBError := 1040          {header ended without a terminator}
      Else
        If DB^.NumFields >= MaxDBFields Then
          DBError := 1040        {more fields than we have room for}
        Else
          Begin
          {First byte tells us: $0D = terminator, otherwise a field name.
           The terminator is a single byte, so do not read a whole
           descriptor until we know it is one.}
          BlockRead(DB^.DBFile, DB^.DBFields[DB^.NumFields + 1].Name[1],
            1, NumRead);
          DBError := IoResult;
          If ((DBError = 0) and (NumRead <> 1)) Then
            DBError := 1040;
          If DBError = 0 Then
            If ((DB^.DBFields[DB^.NumFields + 1].Name[1] = #13) or
                (DB^.DBFields[DB^.NumFields + 1].Name[1] = #10)) Then   {a few files end with $0A}
              AtEnd := True
            Else
              Begin
              BlockRead(DB^.DBFile, DB^.DBFields[DB^.NumFields + 1].Name[2],
                SizeOf(DBFldType) - 1, NumRead);
              DBError := IoResult;
              If ((DBError = 0) and (NumRead <> SizeOf(DBFldType) - 1)) Then
                DBError := 1040;
              If DBError = 0 Then
                Inc(DB^.NumFields);
              End;
          End;
      End;
    If ((DBError = 0) and (DB^.NumFields = 0)) Then
      DBError := 1040;
    End;
  If DBError = 0 Then
    Begin
    DB^.Opened := True;
    DB^.ReadOnly := RO;
    DB^.StartPos[1] := 2;
    i := 2;
    While i <= DB^.NumFields Do
      Begin
      DB^.StartPos[i] := DB^.StartPos[i - 1] + DB^.DBFields[i - 1].Lgth;
      Inc(i);
      End;
    End
  Else
    Begin
    {Failed after the file was opened: close it so Done will not try to
     write a header into a file we never accepted}
    Close(DB^.DBFile);
    i := IoResult;
    DB^.NumFields := 0;
    End;
  DB^.CurrRec := 0;
  End;


Procedure DataBase.DBCreate;
  Const
    CR: Byte = 13;
    Null: Byte = 0;

  Var
    i: Word;
    Year: Word;
    Month: Word;
    Day: Word;
    DOW: Word;
    Memos: Boolean;

  Begin
  DBError := 0;
  If Not DB^.CreateOk Then
    DBError := 1200;
  If DBError = 0 Then
    Begin
    Memos := False;
    i := 1;
    While i <= DB^.NumFields Do
      Begin
      If DB^.DBFields[i].FldType = 'M' Then
        Memos := True;
      Inc(i);
      End;
    End;
  If DBError = 0 Then
    Begin
    If Memos Then
      DB^.DBHdr.Version := $83
    Else
      DB^.DBHdr.Version := 3;
    GetDate(Year, Month, Day, DOW);
    Dec(Year, 1900);
    While (Year > 99) Do
      Dec(Year,100);
    DB^.DBHdr.UpYear := Year;
    DB^.DBHdr.UpMonth := Lo(Month);
    DB^.DBHDr.UpDay := Lo(Day);
    Assign(DB^.DBFile, DataFileName(DB^.Name, 'DBF', True));
    DBError := IoResult;
    End;
  If DBError = 0 Then
    Begin
    ReWrite(DB^.DBFile,1);
    DBError := IoResult;
    End;
  DB^.DBHdr.HdrLgth := SizeOf(DBHdrType) + DB^.NumFields * SizeOF(DBFldType) + 2;
  i := 1;
  DB^.DBHdr.RecLgth := 0;
  While i <= DB^.NumFields Do
    Begin
    Inc(DB^.DBHdr.RecLgth, DB^.DBFields[i].Lgth);
    Inc(i);
    End;
  Inc(DB^.DBHdr.RecLgth);
  If DBError = 0 Then
    Begin
    BlockWrite(DB^.DBFile, DB^.DBHdr, SizeOf(DBHdrType));
    DBError := IoResult;
    End;
  If DBError = 0 Then
    Begin
    BlockWrite(DB^.DBFile, DB^.DBFields, DB^.NumFields * SizeOf(DBFldType));
    DBError := IoResult;
    End;
  If DBError = 0 Then
    Begin
    BlockWrite(DB^.DBFile, CR, 1);
    DBError := IoResult;
    End;
  If DBError = 0 Then
    Begin
    BlockWrite(DB^.DBFile, Null, 1);
    DBError := IoResult;
    End;
  DB^.Opened := True;
  DB^.ReadOnly := False;
  DB^.CreateOk := False;
  End;


Procedure DataBase.DBCreate2;
  Const
    AddrBase = $70B9;                {where dBase II keeps the first field in memory}
    EofMark: Byte = 26;

  Var
    Hdr: Array[0..520] of Byte;
    i, k: Word;
    Year, Month, Day, DOW: Word;
    Addr: Word;
    RecLen: LongInt;
    Ty: Char;

  Begin
  DBError := 0;
  If Not DB^.CreateOk Then
    DBError := 1200;
  If DBError = 0 Then
    If ((DB^.NumFields < 1) or (DB^.NumFields > 32)) Then
      DBError := 1180;                       {dBase II has 1 to 32 fields}
  RecLen := 1;
  If DBError = 0 Then
    Begin
    For i := 1 to DB^.NumFields Do
      Begin
      Ty := DB^.DBFields[i].FldType;
      If Not (Ty in ['C', 'N', 'L']) Then
        DBError := 1181;                     {no dates or memos in dBase II}
      If DB^.DBFields[i].Name[11] <> #0 Then
        DBError := 1183;                     {names are 10 characters at most}
      If DB^.DBFields[i].Lgth < 1 Then
        DBError := 1181;
      Inc(RecLen, DB^.DBFields[i].Lgth);
      End;
    If ((DBError = 0) and (RecLen > 1000)) Then
      DBError := 1182;                       {records are 1000 bytes at most}
    End;
  If DBError = 0 Then
    Begin
    FillChar(Hdr, SizeOf(Hdr), 0);
    Hdr[0] := 2;
    GetDate(Year, Month, Day, DOW);
    Dec(Year, 1900);
    While Year > 99 Do
      Dec(Year, 100);
    Hdr[3] := Month;
    Hdr[4] := Day;
    Hdr[5] := Year;
    Hdr[6] := RecLen And $FF;
    Hdr[7] := RecLen Shr 8;
    Addr := AddrBase;
    For i := 1 to DB^.NumFields Do
      Begin
      k := 8 + (i - 1) * 16;
      Move(DB^.DBFields[i].Name, Hdr[k], 11);
      Hdr[k + 11] := Ord(DB^.DBFields[i].FldType);
      Hdr[k + 12] := DB^.DBFields[i].Lgth;
      Hdr[k + 13] := Addr And $FF;
      Hdr[k + 14] := Addr Shr 8;
      Hdr[k + 15] := DB^.DBFields[i].Decimals;
      Inc(Addr, DB^.DBFields[i].Lgth);
      End;
    Hdr[8 + DB^.NumFields * 16] := 13;
    Assign(DB^.DBFile, DataFileName(DB^.Name, 'DBF', True));
    DBError := IoResult;
    End;
  If DBError = 0 Then
    Begin
    ReWrite(DB^.DBFile, 1);
    DBError := IoResult;
    End;
  If DBError = 0 Then
    Begin
    BlockWrite(DB^.DBFile, Hdr, SizeOf(Hdr));
    DBError := IoResult;
    End;
  If DBError = 0 Then
    Begin
    BlockWrite(DB^.DBFile, EofMark, 1);
    DBError := IoResult;
    End;
  If DBError = 0 Then
    Begin
    DB^.DBHdr.Version := 2;
    DB^.DBHdr.UpYear := Year;
    DB^.DBHdr.UpMonth := Month;
    DB^.DBHdr.UpDay := Day;
    DB^.DBHdr.NumRecs := 0;
    DB^.DBHdr.HdrLgth := 521;
    DB^.DBHdr.RecLgth := RecLen;
    DB^.Level2 := True;
    DB^.Level7 := False;
    DB^.Opened := True;
    DB^.ReadOnly := False;
    DB^.CreateOk := False;
    End;
  End;


Procedure DataBase.AddField(Nm: String; Tp: Char; Lg: Byte; Dec: Byte);
  Var
    i: Word;

  Begin
  DBError := 0;
  If DB^.CreateOk and (DB^.NumFields >= MaxDBFields) Then
    DBError := 1070
  Else
  If DB^.CreateOk Then
    Begin
    Inc(DB^.NumFields);
    DB^.DBFields[DB^.NumFields].FldType := UpCase(Tp);
    DB^.DBFields[DB^.NumFields].Lgth := Lg;
    DB^.DBFields[DB^.NumFields].Decimals := Dec;
    Str2Fld(Nm, DB^.DBFields[DB^.NumFields].Name);
    DB^.DBFields[DB^.NumFields].Addr := 0;
    For i := 18 to 31 Do
      DB^.DBFields[DB^.NumFields].Rsvd[i] := 0;
    If DB^.NumFields = 1 Then
      DB^.StartPos[DB^.NumFields] := 2
    Else
      DB^.StartPos[DB^.NumFields] := DB^.StartPos[DB^.NumFields - 1] +
        DB^.DBFields[DB^.NumFields - 1].Lgth;
    End
  Else
     DBError := 1200;
  End;


Procedure DataBase.AddCharField(Nm: String; Lg: Byte);
  Begin
  AddField(Nm, 'C', Lg, 0);
  End;


Procedure DataBase.AddDateField(Nm: String);
  Begin
  AddField(Nm, 'D', 8, 0);
  End;


Procedure DataBase.AddMemoField(Nm: String);
  Begin
  AddField(Nm, 'M', 10, 0);
  End;


Procedure DataBase.AddLogicField(Nm: String);
  Begin
  AddField(Nm, 'L', 1, 0);
  End;


Procedure DataBase.AddNumField(Nm: String; Lg: Byte; Dc: Byte);
  Begin
  AddField(Nm, 'N', Lg, Dc);
  End;


Procedure DataBase.SeekRecord(Num: LongInt);
  Var
    SeekPos: LongInt;

  Begin
  DBError := 0;
  If Not DB^.Opened Then
    DBError := 1210;
  If DBError = 0 Then
    Begin
    If Num <= DB^.DBHdr.NumRecs Then
      Begin
      SeekPos := ((Num - 1) * DB^.DBHdr.RecLgth) + DB^.DBHdr.HdrLgth;
      Seek(DB^.DBFile, SeekPos);
      DBError := IoResult;
      End
    Else
      DBError := 1000;
    End;
  End;


Procedure DataBase.GetRecord(Num: LongInt);
  Var
    NumRead: Word;

  Begin
  DBError := 0;
  SeekRecord(Num);
  If DBError = 0 Then
    Begin
    BlockRead(DB^.DBFile, DB^.DBRec, DB^.DBHdr.RecLgth, NumRead);
    DBError := IoResult;
    If DBError = 0 Then
      If NumRead <> DB^.DBHdr.RecLgth Then
        DBError := 1010;
    If DBError = 0 Then
      DB^.CurrRec := Num;
    End;
  End;


Function  DataBase.NumberOfRecords: LongInt;
  Begin
  NumberOfRecords := DB^.DBHdr.NumRecs;
  End;


Function  DataBase.CurrRecordNum: LongInt;
  Begin
  CurrRecordNum := DB^.CurrRec;
  End;

Function DataBase.RecordSize: Word;
  Begin
  RecordSize := DB^.DBHdr.RecLgth;
  End;

Procedure DataBase.PutRecord(Num: LongInt);
  Begin
  DBError := 0;
  If Not DB^.Opened Then
    DBError := 1210;
  If DBError = 0 Then
    If DB^.ReadOnly Then
      DBError := 1090;
  If DBError = 0 Then
    If Num > DB^.DBHdr.NumRecs Then
      DBError := 1080;
  If DBError = 0 Then
    SeekRecord(Num);
  If DBError = 0 Then
    Begin
    BlockWrite(DB^.DBFile, DB^.DBRec, DB^.DBHdr.RecLgth);
    DBError := IoResult;
    DB^.CurrRec := Num;
    End;
  End;


Procedure Database.DeleteRecord(Num: LongInt);
  Begin
  DBError := 0;
  If Num > DB^.DBHdr.NumRecs Then
    DBError := 1080;
  If DBError = 0 Then
    If DB^.ReadOnly Then
      DBError := 1090;
  If DBError = 0 Then
    If DB^.CurrRec <> Num Then
      GetRecord(Num);
  If DBError = 0 Then
    Begin
    DB^.DBRec[1] := '*';
    PutRecord(Num);
    End;
  End;


Procedure Database.UnDeleteRecord(Num: LongInt);
  Begin
  DBError := 0;
  If Num > DB^.DBHdr.NumRecs Then
    DBError := 1080;
  If DBError = 0 Then
    If DB^.ReadOnly Then
      DBError := 1090;
  If DBError = 0 Then
    If DB^.CurrRec <> Num Then
      GetRecord(Num);
  If DBError = 0 Then
    Begin
    DB^.DBRec[1] := ' ';
    PutRecord(Num);
    End;
  End;


Function  DataBase.IsDeleted(Num: LongInt): Boolean;
  Begin
  DBError := 0;
  If Num > DB^.DBHdr.NumRecs Then
    DBError := 1080;
  If DBError = 0 Then
    If DB^.CurrRec <> Num Then
      GetRecord(Num);
  If DBError = 0 Then
    IsDeleted := (DB^.DBRec[1] <> ' ')
  Else
    IsDeleted := False;
  End;


Function Database.IsCurrRecDeleted: Boolean; {Check if current record is deleted}
  Begin
  IsCurrRecDeleted := (DB^.DBRec[1] <> ' ');
  End;


Procedure DataBase.AppendRecord;
  Begin
  DBError := 0;
  If Not DB^.Opened Then
    DBError := 1210
  Else
  If DB^.ReadOnly Then
    DBError := 1090
  Else
  If DB^.Level2 and (DB^.DBHdr.NumRecs >= 65535) Then
    DBError := 1100                         {dBase II counts records in 16 bits}
  Else
    Begin
    DB^.DBRec[1] := ' ';
    Inc(DB^.DBHdr.NumRecs);
    PutRecord(DB^.DBHdr.NumRecs);
    End;
  End;


Function DataBase.GetField(Num: Word): String;
  Var
    i: Word;
    Ctr: Word;

  Begin
  DBError := 0;
  If ((DB^.CurrRec = 0) or (Num > DB^.NumFields)) Then
    Begin
    DBError := 1020;
    GetField := '';
    End
  Else
    Begin
    If DB^.DBFields[Num].Lgth > 0 Then
      Begin
      Ctr := DB^.StartPos[Num] - 1;
      For i := 1 to DB^.DBFields[Num].Lgth Do
        GetField[i] := DB^.DBRec[Ctr + i];
      GetField[0] := Char(DB^.DBFields[Num].Lgth);
      End
    Else
      GetField := '';
    End;
  End;


Function Database.GetNumField(Num:Word): LongInt;
  Var
    TmpStr: String;
    Value: LongInt;
    Code: Word;

  Begin
  DBError := 0;
  GetNumField := 0;
  TmpStr := GetField(Num);
  If DBError = 0 Then
    Begin
    If DB^.DBFields[Num].FldType <> 'N' Then
      DBError := 1050;
    End;
  If DBError = 0 Then
    Begin
    TmpStr := StripTrail(TmpStr,' ');
    Val(TmpStr,Value,Code);
    If Code = 0 Then
      GetNumField := Value
    Else
      DBError := 1060;
    End;
  End;


Function DataBase.GetMemoField(Num: Word): LongInt;
  Var
    TmpStr: String;
    Value: LongInt;
    Code: Word;

  Begin
  DBError := 0;
  GetMemoField := 0;
  TmpStr := GetField(Num);
  If DBError = 0 Then
    Begin
    If DB^.DBFields[Num].FldType <> 'M' Then
      DBError := 1050;
    End;
  If DBError = 0 Then
    Begin
    TmpStr := StripTrail(TmpStr,' ');
    Val(TmpStr,Value,Code);
    If Code = 0 Then
      GetMemoField := Value
    Else
      DBError := 1060;
    End;
  End;


Procedure DataBase.PutMemoField(Num: Word; Value: LongInt);
  Begin
  DBError := 0;
  If (Num > DB^.NumFields)  Then
    DBError := 1020;
  If DBError = 0 Then
    If DB^.DBFields[Num].FldType <> 'M' Then
      DBError := 1050;
  If DBError = 0 Then
    PutField(Num, PadLeft(Long2Str(Value), ' ', DB^.DBFields[Num].Lgth));
  End;


Function Database.GetCharField(Num:Word): String;
  Var
    TmpStr: String;
    Value: LongInt;
    Code: Word;

  Begin
  DBError := 0;
  GetCharField := GetField(Num);
  If DBError = 0 Then
    Begin
    If DB^.DBFields[Num].FldType <> 'C' Then
      DBError := 1050;
    End;
  End;


Procedure Database.PutField(Num:Word; Str: String);
  Var
    i: Word;
    Ctr: Word;

  Begin
  DBError := 0;
  If (Num > DB^.NumFields)  Then
    DBError := 1020;
  If DBError = 0 Then
    Begin
    If Length(Str) > DB^.DBFields[Num].Lgth Then
      Str[0] := Char(DB^.DBFields[Num].Lgth)
    Else
      Str := PadRight(Str,' ',DB^.DBFields[Num].Lgth);
    i := 1;
    Ctr := DB^.StartPos[Num] - 1;
    While i <= Length(Str) Do
      Begin
      DB^.DBRec[Ctr + i] := Str[i];
      Inc(i);
      End;
    End;
  End;


Procedure Database.PutCharField(Num: Word; Str: String);
  Begin
  DBError := 0;
  If (Num > DB^.NumFields)  Then
    DBError := 1020;
  If DBError = 0 Then
    If DB^.DBFields[Num].FldType <> 'C' Then
      DBError := 1050;
  If DBError = 0 Then
    PutField(Num, Str);
  End;


Procedure DataBase.PutNumField(Num: Word; Value: LongInt);
  Begin
  DBError := 0;
  If (Num > DB^.NumFields)  Then
    DBError := 1020;
  If DBError = 0 Then
    If DB^.DBFields[Num].FldType <> 'N' Then
      DBError := 1050;
  If DBError = 0 Then
    PutField(Num, PadLeft(Long2Str(Value), ' ', DB^.DBFields[Num].Lgth));
  End;


Function  DataBase.GetLogicField(Num: Word): Char;
  Var
    TmpStr: String;
    Code: Word;

  Begin
  DBError := 0;
  TmpStr := GetField(Num);
  If DBError = 0 Then
    Begin
    If DB^.DBFields[Num].FldType <> 'L' Then
      DBError := 1050;
    End;
  If DBError = 0 Then
    Begin
    Case Upcase(TmpStr[1]) of
      'Y','N','T','F','?': GetLogicField := TmpStr[1];
      Else
        Begin
        DBError := 1060;
        GetLogicField := '?';
        End;
      End;
    End;
  End;


Function DataBase.IsDBase2: Boolean;
  Begin
  IsDBase2 := DB^.Level2;
  End;


Function DataBase.IsLevel7: Boolean;
  Begin
  IsLevel7 := DB^.Level7;
  End;


Function DataBase.FieldName(Num: Word): String;
  Var
    i: Word;
    S: String;

  Begin
  S := '';
  If ((Num >= 1) and (Num <= DB^.NumFields)) Then
    If DB^.Level7 Then
      S := DB^.LongNames[Num]
    Else
      Begin
      i := 1;
      While ((i <= 11) and (DB^.DBFields[Num].Name[i] <> #0)) Do
        Begin
        S := S + DB^.DBFields[Num].Name[i];
        Inc(i);
        End;
      End;
  FieldName := S;
  End;


{A + field holds a 4 byte big endian number with the top bit flipped}
Function DataBase.GetAutoIncField(Num: Word): LongInt;
  Var
    S: String;
    V: LongInt;

  Begin
  GetAutoIncField := 0;
  S := GetField(Num);
  If DBError = 0 Then
    If DB^.DBFields[Num].FldType <> '+' Then
      DBError := 1050
    Else
      If Length(S) < 4 Then
        DBError := 1060
      Else
        Begin
        V := (LongInt(Ord(S[1])) Shl 24) Or (LongInt(Ord(S[2])) Shl 16) Or
             (LongInt(Ord(S[3])) Shl 8) Or LongInt(Ord(S[4]));
        GetAutoIncField := V Xor LongInt($80000000);
        End;
  End;


Function Database.GetBooleanField(Num: Word): Boolean; {Return .T./.F. value}
  Begin
  Case GetLogicField(Num) of
    'Y','y','T','t': GetBooleanField := True;
    Else
      GetBooleanField := False;
    End;
  End;


Procedure DataBase.PutLogicField(Num: Word; Value: Char);
  Var
    TmpStr: String[1];

  Begin
  DBError := 0;
  TmpStr := Value;
  Case UpCase(Value) of
    'T','F','Y','N','?':;
    Else DBError := 1060;
    End;
  If (Num > DB^.NumFields)  Then
    DBError := 1020;
  If DBError = 0 Then
    If DB^.DBFields[Num].FldType <> 'L' Then
      DBError := 1050;
  If DBError = 0 Then
    PutField(Num, TmpStr);
  End;


Procedure DataBase.GetDateField(Num: Word; Var DT: DateTime);
  Var
    TmpStr: String;
    Value: LongInt;
    Code: Word;

  Begin
  DBError := 0;
  TmpStr := GetField(Num);
  If DBError = 0 Then
    Begin
    If DB^.DBFields[Num].FldType <> 'D' Then
      DBError := 1050;
    End;
  If DBError = 0 Then
    Begin
    Val(Copy(TmpStr,1,4), DT.Year, Code);
    If Code <> 0 Then
      DBError := 1060;
    End;
  If DBError = 0 Then
    Begin
    Val(Copy(TmpStr,5,2), DT.Month, Code);
    If Code <> 0 Then
      DBError := 1060;
    End;
  If DBError = 0 Then
    Begin
    Val(Copy(TmpStr,7,2), DT.Day, Code);
    If Code <> 0 Then
      DBError := 1060;
    End;
  DT.Hour := 0;
  DT.Min := 0;
  DT.Sec := 0;
  End;


Procedure DataBase.PutDateField(Num: Word; DT: DateTime);
  Begin
  DBError := 0;
  If (Num > DB^.NumFields)  Then
    DBError := 1020;
  If DBError = 0 Then
    If DB^.DBFields[Num].FldType <> 'D' Then
      DBError := 1050;
  If DBError = 0 Then
    PutField(Num, PadLeft(Long2Str(DT.Year),'0',4) +
      PadLeft(Long2Str(DT.Month),'0',2) +  PadLeft(Long2Str(DT.Day),'0',2));
  End;


Procedure DataBase.ClearRecord; {Clear record contents to spaces}
  Begin
  FillChar(DB^.DBRec, Sizeof(DB^.DBRec), ' ');
  End;

End.
