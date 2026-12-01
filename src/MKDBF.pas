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

Uses Dos, MKMemoAbs;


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


{The layout of the table file.  dBase III / IV and the other tables of the classic layout are
 dbDBase3; dbFoxPro is Visual FoxPro (versions $30 to $32); dbLevel7 is dBase for Windows.}
Type DBDialectType = (dbDBase2, dbDBase3, dbFoxPro, dbLevel7);


Type DBType = Record
  DBHdr: DBHdrType;
  DBFields: Array[1..MaxDBFields] of DBFldType;
  LongNames: Array[1..MaxDBFields] of String[32]; {full field names (dBase 7)}
  Dialect: DBDialectType;              {which layout the file has}
  StartPos: Array[1..MaxDBFields] of Word;
  NumFields: Word;
  Name: String[128];
  DBRec: Array[1..4000] of Char;
  DBFile: File;
  Opened: Boolean;
  ReadOnly: Boolean;
  CreateOk: Boolean;
  CurrRec: LongInt;
  Memo: AbsMemoPtr;                    {the memo file, Nil if the table has none or it is not there}
  End;                                 {Note $0D $00 occurs after last field}


Function DataFileName(Base, Ext: String; ForCreate: Boolean): String;  {Name of a data or index file: upper or lower case ext, as found on disk}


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
  Function  GetMemoField(Num: Word): LongInt; {Block number in a memo field}
  Procedure PutMemoField(Num: Word; Value: LongInt); {Put a block number into a memo field}
  Function  HasMemoFields: Boolean;             {Does the table have memo fields}
  Function  MemoFileOpen: Boolean;              {Is the memo file open (it is, with the table, when there is one)}
  Function  GetMemoObj: AbsMemoPtr;             {The memo file object, Nil if none}
  Function  GetMemoLength(Num: Word): LongInt;  {Bytes in the memo of this record's field, 0 if none}
  Function  GetMemoData(Num: Word; Var Buf; BufSize: LongInt): LongInt; {Copy the memo into Buf, returns how many bytes}
  Function  GetMemoText(Num: Word): String;     {The first 255 bytes of the memo}
  Procedure PutMemoData(Num: Word; Var Buf; Len: LongInt); {Store a memo; then PutRecord / AppendRecord}
  Procedure PutMemoText(Num: Word; Str: String);
  Procedure ClearMemo(Num: Word);               {Drop the memo of this record's field}
  Procedure GetDateField(Num: Word; Var DT: DateTime); {Get Date from field}
  Procedure PutDateField(Num: Word; DT: DateTime); {Put date into field}
  Function  GetLogicField(Num: Word): Char; {Return logic value}
  Function  GetBooleanField(Num: Word): Boolean; {Return .T./.F. value}
  Function  GetAutoIncField(Num: Word): LongInt; {Value of a + (auto increment) field}
  Function  FieldName(Num: Word): String;       {Field name, up to 32 characters for dBase 7}
  Function  GetDialect: DBDialectType;          {Which layout the table has}
  Function  DialectName: String;                {'dBase II', 'dBase III / IV', 'Visual FoxPro', 'dBase for Windows'}
  Function  IsLevel7: Boolean;                  {dBase for Windows / Level 7 table}
  Function  IsDBase2: Boolean;                  {dBase II table}
  Procedure PutLogicField(Num: Word; Value: Char); {Put logic char into field}
  End;


Implementation


Uses MKFile, MKString, MKMemoOpn;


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
  DB^.Dialect := dbDBase3;           {New does not clear memory}
  DB^.Memo := Nil;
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
      If (DB^.Dialect = dbDBase2) Then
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
  If DB^.Memo <> Nil Then
    If Not CloseMemoFile(DB^.Memo) and (DBError = 0) Then
      DBError := 1250;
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
      If (DB^.Dialect = dbDBase2) Then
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
  HasProductionIndex := DB^.Opened and (DB^.Dialect <> dbDBase2) and ((DB^.DBHdr.Rsvd[28] And 1) <> 0);
  End;


Function Database.TableFlags: Byte;
  Begin
  If DB^.Opened and (DB^.Dialect <> dbDBase2) Then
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
  If DB^.Opened and Not DB^.ReadOnly and (DB^.Dialect <> dbDBase2) and IsProductionName(IndexName) Then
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
  DB^.Dialect := dbDBase3;
  {dBase II: version 2, an 8 byte header (record count and record length as
   16 bit numbers, date as month, day, year), 16 byte field descriptors from
   byte 8, header 521 bytes in all.  Turn it into the usual header.}
  If ((DBError = 0) and (DB^.DBHdr.Version = 2)) Then
    Begin
    Move(DB^.DBHdr, Raw, SizeOf(Raw));
    DB^.Dialect := dbDBase2;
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
  If DB^.Dialect <> dbDBase2 Then
    Case DB^.DBHdr.Version Of
      $04, $8C: DB^.Dialect := dbLevel7;
      $30..$32: DB^.Dialect := dbFoxPro;
    End;
  If DBError = 0 Then
    Begin
    DB^.NumFields := 0;
    AtEnd := False;
    If (DB^.Dialect = dbLevel7) Then
      Begin
      Seek(DB^.DBFile, 68);
      DBError := IoResult;
      End;
    If (DB^.Dialect = dbDBase2) Then
      Begin
      Seek(DB^.DBFile, 8);
      DBError := IoResult;
      End;
    While ((DBError = 0) and Not AtEnd) Do
      Begin
      If (DB^.Dialect = dbDBase2) Then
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
      If (DB^.Dialect = dbLevel7) Then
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
    {a table with memo fields opens its memo file too; a missing one is not an error here}
    DB^.Memo := Nil;
    If HasMemoFields Then
      If Not OpenMemoFile(DB^.Memo, DB^.Name, DB^.DBHdr.Version, RO) Then
        DB^.Memo := Nil;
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
    DB^.Dialect := dbDBase3;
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
  If (DBError = 0) and Memos Then
    If Not CreateMemoFile(DB^.Memo, DB^.Name, mfDbt3) Then
      Begin
      DB^.Memo := Nil;
      DBError := 1250;                          {the memo file could not be made}
      End;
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
    DB^.Dialect := dbDBase2;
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
  If (DB^.Dialect = dbDBase2) and (DB^.DBHdr.NumRecs >= 65535) Then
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


{A memo field holds the number of a block of the memo file: ten characters of text, or in Visual FoxPro four
 bytes.  Both are given back as a number; 0 = no memo.}
Function DataBase.GetMemoField(Num: Word): LongInt;
  Var
    TmpStr: String;
    Value: LongInt;
    Code: Word;

  Begin
  DBError := 0;
  GetMemoField := 0;
  If (Num < 1) or (Num > DB^.NumFields) Then
    DBError := 1020
  Else
    If Not (DB^.DBFields[Num].FldType in ['M', 'G', 'P']) Then
      DBError := 1050;
  If DBError <> 0 Then
    Exit;
  If DB^.DBFields[Num].Lgth = 4 Then
    Move(DB^.DBRec[DB^.StartPos[Num]], Value, 4)
  Else
    Begin
    TmpStr := StripBoth(GetField(Num), ' ');
    If TmpStr = '' Then
      Value := 0
    Else
      Begin
      Val(TmpStr, Value, Code);
      If Code <> 0 Then
        DBError := 1060;
      End;
    End;
  If DBError = 0 Then
    GetMemoField := Value;
  End;


Procedure DataBase.PutMemoField(Num: Word; Value: LongInt);
  Begin
  DBError := 0;
  If (Num < 1) or (Num > DB^.NumFields) Then
    DBError := 1020
  Else
    If Not (DB^.DBFields[Num].FldType in ['M', 'G', 'P']) Then
      DBError := 1050;
  If DBError <> 0 Then
    Exit;
  If DB^.DBFields[Num].Lgth = 4 Then
    Move(Value, DB^.DBRec[DB^.StartPos[Num]], 4)
  Else
    If Value = 0 Then
      PutField(Num, '')
    Else
      PutField(Num, PadLeft(Long2Str(Value), ' ', DB^.DBFields[Num].Lgth));
  End;


Function DataBase.HasMemoFields: Boolean;
  Var
    i: Word;

  Begin
  HasMemoFields := False;
  If DB^.Opened Then
    For i := 1 to DB^.NumFields Do
      If DB^.DBFields[i].FldType in ['M', 'G', 'P'] Then
        HasMemoFields := True;
  End;


Function DataBase.MemoFileOpen: Boolean;
  Begin
  MemoFileOpen := (DB^.Memo <> Nil) and DB^.Memo^.IsOpen;
  End;


Function DataBase.GetMemoObj: AbsMemoPtr;
  Begin
  GetMemoObj := DB^.Memo;
  End;


{check the field number and type, and that there is a memo file}
Function MemoFieldError(Var DB: DBType; Num: Word): Word;
  Begin
  MemoFieldError := 0;
  If (Num < 1) or (Num > DB.NumFields) Then
    MemoFieldError := 1020
  Else
    If Not (DB.DBFields[Num].FldType in ['M', 'G', 'P']) Then
      MemoFieldError := 1050
    Else
      If (DB.Memo = Nil) or Not DB.Memo^.IsOpen Then
        MemoFieldError := 1210;
  End;


Function DataBase.GetMemoLength(Num: Word): LongInt;
  Var
    Ref: MemoRefType;

  Begin
  GetMemoLength := 0;
  DBError := MemoFieldError(DB^, Num);
  If DBError = 0 Then
    Begin
    DB^.Memo^.RefFromField(DB^.DBRec[DB^.StartPos[Num]], DB^.DBFields[Num].Lgth, Ref);
    DBError := DB^.Memo^.MemoError;
    End;
  If DBError = 0 Then
    Begin
    GetMemoLength := DB^.Memo^.MemoLength(Ref);
    DBError := DB^.Memo^.MemoError;
    End;
  End;


Function DataBase.GetMemoData(Num: Word; Var Buf; BufSize: LongInt): LongInt;
  Var
    Ref: MemoRefType;

  Begin
  GetMemoData := 0;
  DBError := MemoFieldError(DB^, Num);
  If DBError = 0 Then
    Begin
    DB^.Memo^.RefFromField(DB^.DBRec[DB^.StartPos[Num]], DB^.DBFields[Num].Lgth, Ref);
    DBError := DB^.Memo^.MemoError;
    End;
  If DBError = 0 Then
    Begin
    GetMemoData := DB^.Memo^.ReadMemo(Ref, Buf, BufSize);
    DBError := DB^.Memo^.MemoError;
    End;
  End;


Function DataBase.GetMemoText(Num: Word): String;
  Var
    S: String;
    N: LongInt;

  Begin
  S := '';
  N := GetMemoData(Num, S[1], 255);
  If DBError = 0 Then
    S[0] := Chr(N)
  Else
    S := '';
  GetMemoText := S;
  End;


{The memo goes into the memo file at once and the reference into the record in memory; the
 record itself is written by PutRecord or AppendRecord.}
Procedure DataBase.PutMemoData(Num: Word; Var Buf; Len: LongInt);
  Var
    Ref: MemoRefType;

  Begin
  DBError := MemoFieldError(DB^, Num);
  If (DBError = 0) and DB^.ReadOnly Then
    DBError := 1090;
  If DBError = 0 Then
    Begin
    DB^.Memo^.RefFromField(DB^.DBRec[DB^.StartPos[Num]], DB^.DBFields[Num].Lgth, Ref);
    DBError := DB^.Memo^.MemoError;
    If DBError = 1060 Then
      Begin                                     {a blank or unusable reference: start afresh}
      Ref.Block := 0;
      Ref.Len := 0;
      DBError := 0;
      End;
    End;
  If DBError = 0 Then
    Begin
    DB^.Memo^.WriteMemo(Ref, Buf, Len);
    DBError := DB^.Memo^.MemoError;
    End;
  If DBError = 0 Then
    Begin
    DB^.Memo^.RefToField(Ref, DB^.DBRec[DB^.StartPos[Num]], DB^.DBFields[Num].Lgth);
    DBError := DB^.Memo^.MemoError;
    End;
  End;


Procedure DataBase.PutMemoText(Num: Word; Str: String);
  Begin
  PutMemoData(Num, Str[1], Length(Str));
  End;


Procedure DataBase.ClearMemo(Num: Word);
  Var
    Dummy: Byte;

  Begin
  Dummy := 0;
  PutMemoData(Num, Dummy, 0);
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


Function DataBase.GetDialect: DBDialectType;
  Begin
  GetDialect := DB^.Dialect;
  End;


Function DataBase.DialectName: String;
  Begin
  Case DB^.Dialect Of
    dbDBase2: DialectName := 'dBase II';
    dbDBase3: DialectName := 'dBase III / IV';
    dbFoxPro: DialectName := 'Visual FoxPro';
    dbLevel7: DialectName := 'dBase for Windows';
  End;
  End;


Function DataBase.IsDBase2: Boolean;
  Begin
  IsDBase2 := (DB^.Dialect = dbDBase2);
  End;


Function DataBase.IsLevel7: Boolean;
  Begin
  IsLevel7 := (DB^.Dialect = dbLevel7);
  End;


Function DataBase.FieldName(Num: Word): String;
  Var
    i: Word;
    S: String;

  Begin
  S := '';
  If ((Num >= 1) and (Num <= DB^.NumFields)) Then
    If (DB^.Dialect = dbLevel7) Then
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
  Var
    i: Word;

  Begin
  FillChar(DB^.DBRec, Sizeof(DB^.DBRec), ' ');
  For i := 1 to DB^.NumFields Do                {a four byte memo reference is a number: 0 = none}
    If (DB^.DBFields[i].FldType in ['M', 'G', 'P']) and (DB^.DBFields[i].Lgth = 4) Then
      FillChar(DB^.DBRec[DB^.StartPos[i]], 4, 0);
  End;

End.
