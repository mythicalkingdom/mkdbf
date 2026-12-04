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
  MaxRecordBytes = 65500;              {Visual FoxPro's limit; dBase III and IV allow 4000, Level 7 32767: DBCreate and DBCreateFor check}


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
  DBRec: Array[1..MaxRecordBytes] of Char;
  DBFile: File;
  Opened: Boolean;
  ReadOnly: Boolean;
  CreateOk: Boolean;
  CurrRec: LongInt;
  Memo: AbsMemoPtr;                    {the memo file, Nil if the table has none or it is not there}
  NullFlagsFld: Word;                  {Visual FoxPro: the field _NullFlags that holds the null and varchar bits, 0 = none}
  NullBit: Array[1..MaxDBFields] of Integer;   {bit of each field in _NullFlags that says "null", -1 = none}
  LenBit: Array[1..MaxDBFields] of Integer;    {bit that says "the length is in the last byte" (varchar), -1 = none}
  End;                                 {Note $0D $00 occurs after last field}


Function DataFileName(Base, Ext: String; ForCreate: Boolean): String;  {Name of a data or index file: upper or lower case ext, as found on disk}


Type DataBase = Object
  DB: ^DBType;
  DBError: Word;
  Procedure Init(Nm: String);          {Initializes}
  Procedure Done;                      {Also closes database}
  Procedure DBCreate;                  {Create new database (dBase III)}
  Procedure DBCreateFor(Layout: DBDialectType); {Create the table in a layout: dbDBase2, dbDBase3, dbFoxPro (Visual FoxPro) or dbLevel7}
  Procedure DBCreate2;                 {Create new database as dBase II: at most 32 fields of type C, N or L, records up to 1000 bytes}
  Procedure DBOpen;                    {Open existing database for read/write}
  Procedure DBOpenRead;                {Open existing database read only}
  Procedure OpenFile(RO: Boolean);     {Internal use}
  Procedure SetupNullBits;             {Internal use}
  Procedure AssignAutoInc;             {Internal use: AppendRecord gives the automatic number fields their next value}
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
  Procedure AddIntField(Nm: String);   {I: four byte integer (Visual FoxPro, Level 7)}
  Procedure AddCurrencyField(Nm: String); {Y: currency (Visual FoxPro)}
  Procedure AddDateTimeField(Nm: String); {T: date and time (Visual FoxPro); @ in Level 7}
  Procedure AddDoubleField(Nm: String; Dc: Byte); {O (Level 7) or B (Visual FoxPro): eight byte floating point}
  Procedure AddVarCharField(Nm: String; Lg: Byte); {V: text of up to Lg bytes, stored as long as it is (Visual FoxPro)}
  Procedure AddAutoIncField(Nm: String); {Automatic number: + in Level 7, an I with flag 8 in Visual FoxPro}
  Procedure SetFieldFlags(Num: Word; Flags: Byte); {While making the structure: 1 hidden, 2 may be null, 4 binary, 8 auto increment}
  Function  NumberOfFields: Word;
  Procedure SeekRecord(Num: LongInt);  {Seek to record #}
  Procedure GetRecord(Num: LongInt);   {Read record}
  Procedure PutRecord(Num: LongInt);   {Write record}
  Procedure AppendRecord;              {Append record to end of database}
  Procedure DeleteRecord(Num: LongInt);{Mark record as deleted}
  Procedure Pack;                      {Remove the records marked as deleted (memo blocks are left as they are)}
  Procedure Zap;                       {Remove every record}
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
  Function  FieldFlags(Num: Word): Byte;        {Visual FoxPro field flags: 1 hidden, 2 may be null, 4 binary, 8 auto increment}
  Function  IsNullField(Num: Word): Boolean;    {The field of this record is null (Visual FoxPro, nullable fields)}
  Procedure SetNullField(Num: Word; Null: Boolean);
  Function  GetIntField(Num: Word): LongInt;    {I (four byte integer), + and whole numbers}
  Procedure PutIntField(Num: Word; Value: LongInt);
  Function  GetFloatField(Num: Word): Double;   {N and F with decimals, I, Y (currency), B and O (double), +}
  Procedure PutFloatField(Num: Word; Value: Double);
  Procedure GetDateTimeField(Num: Word; Var DT: DateTime; Var Msec: LongInt); {T and @: date, time and milliseconds}
  Procedure PutDateTimeField(Num: Word; DT: DateTime; Msec: LongInt);
  Function  GetVarCharField(Num: Word): String; {V: the text, as long as it really is}
  Procedure PutVarCharField(Num: Word; Str: String);
  Function  GetFieldText(Num: Word): String;    {Any field as text to show: numbers, dates and times written out}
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
    If mfFileExists(Base + '.' + Ext) Then
      Begin
      DataFileName := Base + '.' + Ext;
      Exit;
      End;
    If mfFileExists(Base + '.' + LExt) Then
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


{memo reference fields: M, G (general) and P (picture); B is a binary memo in dBase (ten bytes) and a double in
 FoxPro (eight)}
Function IsMemoType(Var DB: DBType; Num: Word): Boolean;
  Begin
  IsMemoType := (DB.DBFields[Num].FldType in ['M', 'G', 'P']) or
                ((DB.DBFields[Num].FldType = 'B') and (DB.DBFields[Num].Lgth <> 8));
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
  mfAssign(DB^.DBFile, DataFileName(DB^.Name, 'DBF', False));
  DBError := IoResult;
  If DBError = 0 Then
    Begin
    If RO Then
      FileMode := fmReadOnly + fmDenyNone
    Else
      FileMode := fmReadWrite + fmDenyNone;
    mfReset(DB^.DBFile,1);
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
                    If FldType = '+' Then
                      Begin                         {the next number (bytes 42 to 45 of the descriptor); the step is 1}
                      Move(Desc[42], Rsvd[19], 4);
                      Rsvd[23] := 1;
                      End;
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
    SetupNullBits;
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
    RecTotal: LongInt;

  Begin
  DBError := 0;
  If Not DB^.CreateOk Then
    DBError := 1200;
  If DBError = 0 Then
    Begin
    Memos := False;
    RecTotal := 1;
    i := 1;
    While i <= DB^.NumFields Do
      Begin
      If DB^.DBFields[i].FldType = 'M' Then
        Memos := True;
      Inc(RecTotal, DB^.DBFields[i].Lgth);
      Inc(i);
      End;
    If RecTotal > 4000 Then
      DBError := 1182;                          {dBase III records are 4000 bytes at most}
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
    mfAssign(DB^.DBFile, DataFileName(DB^.Name, 'DBF', True));
    DBError := IoResult;
    End;
  If DBError = 0 Then
    Begin
    mfRewrite(DB^.DBFile,1);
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
    mfAssign(DB^.DBFile, DataFileName(DB^.Name, 'DBF', True));
    DBError := IoResult;
    End;
  If DBError = 0 Then
    Begin
    mfRewrite(DB^.DBFile, 1);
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


{ ---- Visual FoxPro and dBase for Windows (Level 7) tables ---- }

{what the layout needs of a field: the type it is accepted as, the length it must have (0 = the caller's)}
Function CheckModernField(Layout: DBDialectType; Var F: DBFldType; Var Long: String): Word;
  Var
    N: Word;
    T: Char;

  Begin
  CheckModernField := 0;
  T := F.FldType;
  N := 0;
  While (N < 11) and (F.Name[N + 1] <> #0) Do
    Inc(N);
  If (Layout = dbFoxPro) and (T = 'O') Then       {AddDoubleField: a double is a B in Visual FoxPro and an O in Level 7}
    Begin
    T := 'B';
    F.FldType := 'B';
    End;
  If (Layout = dbLevel7) and (T = 'T') Then       {and a date and time is a T in Visual FoxPro and an @ in Level 7}
    Begin
    T := '@';
    F.FldType := '@';
    End;
  If Layout = dbFoxPro Then
    Begin
    If (N = 0) or (Length(Long) > 10) Then
      CheckModernField := 1183;                 {a name of 1 to 10 characters}
    Case T Of
      'C': If (F.Lgth < 1) or (F.Lgth > 254) Then CheckModernField := 1181;
      'V', 'Q': If (F.Lgth < 1) or (F.Lgth > 254) Then CheckModernField := 1181;
      'N', 'F': If (F.Lgth < 1) or (F.Lgth > 20) or (F.Decimals > 19) or ((F.Decimals > 0) and (F.Decimals + 2 > F.Lgth)) Then
                  CheckModernField := 1181;
      'D': Begin F.Lgth := 8; F.Decimals := 0; End;
      'L': Begin F.Lgth := 1; F.Decimals := 0; End;
      'T': Begin F.Lgth := 8; F.Decimals := 0; End;
      'I': Begin F.Lgth := 4; F.Decimals := 0; End;
      'Y': Begin F.Lgth := 8; F.Decimals := 4; End;
      'B': F.Lgth := 8;
      'M', 'G', 'P': Begin F.Lgth := 4; F.Decimals := 0; End;
      '+': Begin F.FldType := 'I'; F.Lgth := 4; F.Decimals := 0; F.Rsvd[18] := F.Rsvd[18] Or $0C; End;
    Else
      CheckModernField := 1181;
    End;
    End
  Else
    Begin
    If (N = 0) or (Length(Long) > 31) Then
      CheckModernField := 1183;                 {a name of 1 to 31 characters}
    Case T Of
      'C': If F.Lgth < 1 Then CheckModernField := 1181;
      'N', 'F': If (F.Lgth < 1) or (F.Lgth > 20) or (F.Decimals > 19) Then CheckModernField := 1181;
      'D': Begin F.Lgth := 8; F.Decimals := 0; End;
      'L': Begin F.Lgth := 1; F.Decimals := 0; End;
      '@', 'O': Begin F.Lgth := 8; F.Decimals := 0; End;
      'I', '+': Begin F.Lgth := 4; F.Decimals := 0; End;
      'M', 'B', 'G': Begin F.Lgth := 10; F.Decimals := 0; End;
    Else
      CheckModernField := 1181;
    End;
    End;
  If (T = '0') Then
    CheckModernField := 1181;                   {_NullFlags is made here}
  End;


Procedure DataBase.DBCreateFor(Layout: DBDialectType);
  Const
    CR: Byte = 13;

  Var
    i: Word;
    Year, Month, Day, DOW: Word;
    Bits: LongInt;
    RecLen: LongInt;
    Memos, AutoInc, VarChars: Boolean;
    Blank: Array[0..262] of Byte;
    Desc: Array[0..47] of Byte;
    Lang: Array[0..35] of Byte;
    Next: LongInt;
    S: String;

  Begin
  If Layout = dbDBase2 Then
    Begin
    DBCreate2;
    Exit;
    End;
  If Layout = dbDBase3 Then
    Begin
    DBCreate;
    Exit;
    End;
  DBError := 0;
  If Not DB^.CreateOk Then
    DBError := 1200
  Else
    If DB^.NumFields < 1 Then
      DBError := 1180;
  Memos := False;
  AutoInc := False;
  VarChars := False;
  Bits := 0;
  If DBError = 0 Then
    For i := 1 to DB^.NumFields Do
      If DBError = 0 Then
        Begin
        S := DB^.LongNames[i];
        DBError := CheckModernField(Layout, DB^.DBFields[i], S);
        If DBError = 0 Then
          Begin
          FillChar(DB^.DBFields[i].Name, SizeOf(FldNameType), 0);   {the names keep the case they were given}
          If Length(S) > 10 Then
            Move(S[1], DB^.DBFields[i].Name, 10)
          Else
            Move(S[1], DB^.DBFields[i].Name, Length(S));
          If DB^.DBFields[i].FldType in ['M', 'G', 'P', 'B'] Then
            If (Layout = dbLevel7) or (DB^.DBFields[i].FldType <> 'B') Then
              Memos := True;
          If (DB^.DBFields[i].Rsvd[18] And 8) <> 0 Then
            AutoInc := True;
          If DB^.DBFields[i].FldType in ['V', 'Q'] Then
            VarChars := True;
          If Layout = dbFoxPro Then
            Begin
            If (DB^.DBFields[i].Rsvd[18] And 2) <> 0 Then
              Inc(Bits);
            If DB^.DBFields[i].FldType in ['V', 'Q'] Then
              Inc(Bits);
            End;
          End;
        End;
  If (DBError = 0) and (Bits > 0) Then
    Begin                                       {the hidden field that holds the null and length bits}
    If DB^.NumFields >= MaxDBFields Then
      DBError := 1070
    Else
      Begin
      Inc(DB^.NumFields);
      FillChar(DB^.DBFields[DB^.NumFields], SizeOf(DBFldType), 0);
      Move('_NullFlags', DB^.DBFields[DB^.NumFields].Name, 10);   {with this very case}
      DB^.DBFields[DB^.NumFields].FldType := '0';
      DB^.DBFields[DB^.NumFields].Lgth := (Bits + 7) Div 8;
      DB^.DBFields[DB^.NumFields].Rsvd[18] := 5;
      DB^.LongNames[DB^.NumFields] := '_NullFlags';
      End;
    End;
  RecLen := 1;
  If DBError = 0 Then
    Begin
    For i := 1 to DB^.NumFields Do
      Begin
      DB^.StartPos[i] := RecLen + 1;
      DB^.DBFields[i].Addr := RecLen;           {Visual FoxPro keeps where the field is in the record}
      Inc(RecLen, DB^.DBFields[i].Lgth);
      End;
    If (RecLen > MaxRecordBytes) or ((Layout = dbLevel7) and (RecLen > 32767)) Then
      DBError := 1182;
    End;
  If DBError = 0 Then
    Begin
    If Layout = dbFoxPro Then
      Begin
      DB^.DBHdr.Version := $30;
      If AutoInc Then
        DB^.DBHdr.Version := $31;
      If VarChars Then
        DB^.DBHdr.Version := $32;
      DB^.DBHdr.HdrLgth := 32 + 32 * DB^.NumFields + 1 + 263;
      DB^.DBHdr.Rsvd[29] := 3;                  {Windows ANSI}
      If Memos Then
        DB^.DBHdr.Rsvd[28] := 2
      Else
        DB^.DBHdr.Rsvd[28] := 0;
      End
    Else
      Begin
      If Memos Then
        DB^.DBHdr.Version := $8C
      Else
        DB^.DBHdr.Version := $04;
      DB^.DBHdr.HdrLgth := 68 + 48 * DB^.NumFields + 1;
      DB^.DBHdr.Rsvd[28] := 0;
      DB^.DBHdr.Rsvd[29] := 0;
      End;
    DB^.DBHdr.RecLgth := RecLen;
    DB^.DBHdr.NumRecs := 0;
    GetDate(Year, Month, Day, DOW);
    Dec(Year, 1900);
    While Year > 99 Do
      Dec(Year, 100);
    DB^.DBHdr.UpYear := Year;
    DB^.DBHdr.UpMonth := Lo(Month);
    DB^.DBHdr.UpDay := Lo(Day);
    mfAssign(DB^.DBFile, DataFileName(DB^.Name, 'DBF', True));
    DBError := IoResult;
    End;
  If DBError = 0 Then
    Begin
    mfRewrite(DB^.DBFile, 1);
    DBError := IoResult;
    End;
  If DBError = 0 Then
    Begin
    BlockWrite(DB^.DBFile, DB^.DBHdr, SizeOf(DBHdrType));
    DBError := IoResult;
    End;
  If (DBError = 0) and (Layout = dbFoxPro) Then
    Begin
    For i := 1 to DB^.NumFields Do          {an auto increment field starts at 1 and steps by 1}
      If (DB^.DBFields[i].Rsvd[18] And 8) <> 0 Then
        Begin
        Next := 1;
        Move(Next, DB^.DBFields[i].Rsvd[19], 4);
        DB^.DBFields[i].Rsvd[23] := 1;
        End;
    BlockWrite(DB^.DBFile, DB^.DBFields, DB^.NumFields * SizeOf(DBFldType));
    DBError := IoResult;
    If DBError = 0 Then
      Begin
      BlockWrite(DB^.DBFile, CR, 1);
      DBError := IoResult;
      End;
    If DBError = 0 Then
      Begin
      FillChar(Blank, SizeOf(Blank), 0);        {the place for the name of the database container}
      BlockWrite(DB^.DBFile, Blank, SizeOf(Blank));
      DBError := IoResult;
      End;
    End;
  If (DBError = 0) and (Layout = dbLevel7) Then
    Begin
    FillChar(Lang, SizeOf(Lang), 0);
    Move('DBWINUS0', Lang[0], 8);
    BlockWrite(DB^.DBFile, Lang, SizeOf(Lang));
    DBError := IoResult;
    i := 1;
    While (DBError = 0) and (i <= DB^.NumFields) Do
      Begin
      FillChar(Desc, SizeOf(Desc), 0);
      S := DB^.LongNames[i];
      If S = '' Then
        Move(DB^.DBFields[i].Name, Desc[0], 10)
      Else
        Move(S[1], Desc[0], Length(S));
      Desc[32] := Ord(DB^.DBFields[i].FldType);
      Desc[33] := DB^.DBFields[i].Lgth;
      Desc[34] := DB^.DBFields[i].Decimals;
      If DB^.DBFields[i].FldType = '+' Then
        Begin
        Next := 1;
        Move(Next, Desc[42], 4);                {the next number to give}
        Move(Next, DB^.DBFields[i].Rsvd[19], 4);
        DB^.DBFields[i].Rsvd[23] := 1;
        End;
      BlockWrite(DB^.DBFile, Desc, SizeOf(Desc));
      DBError := IoResult;
      Inc(i);
      End;
    If DBError = 0 Then
      Begin
      BlockWrite(DB^.DBFile, CR, 1);
      DBError := IoResult;
      End;
    End;
  If DBError = 0 Then
    Begin
    DB^.Dialect := Layout;
    DB^.Opened := True;
    DB^.ReadOnly := False;
    DB^.CreateOk := False;
    SetupNullBits;
    If Memos Then
      Begin
      If Layout = dbFoxPro Then
        Begin
        If Not CreateMemoFile(DB^.Memo, DB^.Name, mfFpt) Then
          Begin
          DB^.Memo := Nil;
          DBError := 1250;
          End;
        End
      Else
        If Not CreateMemoFile(DB^.Memo, DB^.Name, mfDbt4) Then
          Begin
          DB^.Memo := Nil;
          DBError := 1250;
          End;
      End;
    End;
  End;


Procedure DataBase.AddIntField(Nm: String);
  Begin
  AddField(Nm, 'I', 4, 0);
  End;


Procedure DataBase.AddCurrencyField(Nm: String);
  Begin
  AddField(Nm, 'Y', 8, 4);
  End;


Procedure DataBase.AddDateTimeField(Nm: String);
  Begin
  AddField(Nm, 'T', 8, 0);
  End;


Procedure DataBase.AddDoubleField(Nm: String; Dc: Byte);
  Begin
  AddField(Nm, 'O', 8, Dc);
  End;


Procedure DataBase.AddVarCharField(Nm: String; Lg: Byte);
  Begin
  AddField(Nm, 'V', Lg, 0);
  End;


Procedure DataBase.AddAutoIncField(Nm: String);
  Begin
  AddField(Nm, '+', 4, 0);
  End;


Procedure DataBase.SetFieldFlags(Num: Word; Flags: Byte);
  Begin
  DBError := 0;
  If Not DB^.CreateOk Then
    DBError := 1200
  Else
    If (Num < 1) or (Num > DB^.NumFields) Then
      DBError := 1020
    Else
      DB^.DBFields[Num].Rsvd[18] := Flags;
  End;


Function DataBase.NumberOfFields: Word;
  Begin
  NumberOfFields := DB^.NumFields;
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
    DB^.LongNames[DB^.NumFields] := Nm;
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


{Move the records that are not marked as deleted to the front and cut the file after the last}
Procedure DataBase.Pack;
  Var
    i, j: LongInt;

  Begin
  DBError := 0;
  If Not DB^.Opened Then
    DBError := 1210
  Else
    If DB^.ReadOnly Then
      DBError := 1090;
  If DBError <> 0 Then
    Exit;
  j := 0;
  i := 1;
  While (i <= DB^.DBHdr.NumRecs) and (DBError = 0) Do
    Begin
    GetRecord(i);
    If (DBError = 0) and (DB^.DBRec[1] <> '*') Then
      Begin
      Inc(j);
      If j <> i Then
        PutRecord(j);
      End;
    Inc(i);
    End;
  If DBError <> 0 Then
    Exit;
  DB^.DBHdr.NumRecs := j;
  Seek(DB^.DBFile, DB^.DBHdr.HdrLgth + j * DB^.DBHdr.RecLgth);
  DBError := IoResult;
  If DBError = 0 Then
    Truncate(DB^.DBFile);
  If DBError = 0 Then
    DBError := IoResult;
  DB^.CurrRec := 0;
  End;


Procedure DataBase.Zap;
  Begin
  DBError := 0;
  If Not DB^.Opened Then
    DBError := 1210
  Else
    If DB^.ReadOnly Then
      DBError := 1090;
  If DBError <> 0 Then
    Exit;
  DB^.DBHdr.NumRecs := 0;
  Seek(DB^.DBFile, DB^.DBHdr.HdrLgth);
  DBError := IoResult;
  If DBError = 0 Then
    Truncate(DB^.DBFile);
  If DBError = 0 Then
    DBError := IoResult;
  DB^.CurrRec := 0;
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


{ An automatic number field (Visual FoxPro: an I with flag 8; Level 7: a +) holds 0 until a record is appended: AppendRecord
  then gives it the next number kept in the field descriptor (VFP bytes 19 to 22 with the step in byte 23, Level 7 bytes 42 to 45)
  and writes the next number back to the file.  A number put in by hand is left alone. }
Procedure DataBase.AssignAutoInc;
  Var
    i, k: Word;
    Auto, Unset: Boolean;
    Next: LongInt;
    Step: Byte;
    Pos: LongInt;

  Begin
  If DB^.Dialect in [dbFoxPro, dbLevel7] Then
    For i := 1 to DB^.NumFields Do
      If DBError = 0 Then
        Begin
        If DB^.Dialect = dbFoxPro Then
          Auto := (DB^.DBFields[i].FldType = 'I') and ((DB^.DBFields[i].Rsvd[18] And 8) <> 0)
        Else
          Auto := DB^.DBFields[i].FldType = '+';
        If Auto Then
          Begin
          Unset := True;                          {nothing but zero bytes: ClearRecord left it so}
          For k := 0 to 3 Do
            If DB^.DBRec[DB^.StartPos[i] + k] <> #0 Then
              Unset := False;
          If Unset Then
            Begin
            Move(DB^.DBFields[i].Rsvd[19], Next, 4);
            If Next < 1 Then
              Next := 1;
            Step := DB^.DBFields[i].Rsvd[23];
            If Step = 0 Then
              Step := 1;
            PutIntField(i, Next);
            If DBError = 0 Then
              Begin
              Inc(Next, Step);
              Move(Next, DB^.DBFields[i].Rsvd[19], 4);
              If DB^.Dialect = dbFoxPro Then
                Pos := 32 + 32 * (i - 1) + 19
              Else
                Pos := 68 + 48 * (i - 1) + 42;
              Seek(DB^.DBFile, Pos);
              DBError := IoResult;
              If DBError = 0 Then
                Begin
                BlockWrite(DB^.DBFile, Next, 4);
                DBError := IoResult;
                End;
              End;
            End;
          End;
        End;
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
    AssignAutoInc;
    If DBError = 0 Then
      Begin
      Inc(DB^.DBHdr.NumRecs);
      PutRecord(DB^.DBHdr.NumRecs);
      End;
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
    If Not IsMemoType(DB^, Num) Then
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
    If Not IsMemoType(DB^, Num) Then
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


{ ---- field types beyond text ---- }

{days since the beginning of the Julian calendar, for a Gregorian date}
Function DbfJulian(Y, M, D: LongInt): LongInt;
  Var
    A, Y2, M2: LongInt;

  Begin
  A := (14 - M) Div 12;
  Y2 := Y + 4800 - A;
  M2 := M + 12 * A - 3;
  DbfJulian := D + (153 * M2 + 2) Div 5 + 365 * Y2 + Y2 Div 4 - Y2 Div 100 + Y2 Div 400 - 32045;
  End;


Procedure DbfFromJulian(J: LongInt; Var Y, M, D: Word);
  Var
    a, b, c, dd, e, m2: LongInt;

  Begin
  a := J + 32044;
  b := (4 * a + 3) Div 146097;
  c := a - 146097 * b Div 4;
  dd := (4 * c + 3) Div 1461;
  e := c - 1461 * dd Div 4;
  m2 := (5 * e + 2) Div 153;
  D := e - (153 * m2 + 2) Div 5 + 1;
  M := m2 + 3 - 12 * (m2 Div 10);
  Y := 100 * b + dd - 4800 + m2 Div 10;
  End;


{set up the bits of _NullFlags: one for each field that may be null, one more for each varchar}
Procedure DataBase.SetupNullBits;
  Var
    i: Word;
    Bit: Integer;

  Begin
  DB^.NullFlagsFld := 0;
  For i := 1 to DB^.NumFields Do
    Begin
    DB^.NullBit[i] := -1;
    DB^.LenBit[i] := -1;
    If (DB^.DBFields[i].FldType = '0') and (DB^.NullFlagsFld = 0) Then
      DB^.NullFlagsFld := i;
    End;
  If DB^.NullFlagsFld = 0 Then
    Exit;
  Bit := 0;
  For i := 1 to DB^.NumFields Do
    If DB^.DBFields[i].FldType <> '0' Then
      Begin
      If DB^.DBFields[i].FldType in ['V', 'Q'] Then      {a varchar: the length bit first, then the null bit}
        Begin
        DB^.LenBit[i] := Bit;
        Inc(Bit);
        End;
      If (DB^.DBFields[i].Rsvd[18] And 2) <> 0 Then
        Begin
        DB^.NullBit[i] := Bit;
        Inc(Bit);
        End;
      End;
  End;


{field number and a current record}
Function FieldNumError(Var DB: DBType; Num: Word): Word;
  Begin
  If (DB.CurrRec = 0) or (Num < 1) or (Num > DB.NumFields) Then
    FieldNumError := 1020
  Else
    FieldNumError := 0;
  End;


{only the field number: a record being put together has no current record}
Function FieldRangeError(Var DB: DBType; Num: Word): Word;
  Begin
  If (Num < 1) or (Num > DB.NumFields) Then
    FieldRangeError := 1020
  Else
    FieldRangeError := 0;
  End;


{one bit of _NullFlags in the current record}
Function BitSet(Var DB: DBType; Bit: Integer): Boolean;
  Begin
  BitSet := (DB.NullFlagsFld <> 0) and (Bit >= 0) and
            ((Ord(DB.DBRec[DB.StartPos[DB.NullFlagsFld] + Bit Div 8]) And (1 Shl (Bit Mod 8))) <> 0);
  End;


Procedure PutBit(Var DB: DBType; Bit: Integer; On: Boolean);
  Var
    P: Word;
    B: Byte;

  Begin
  If (DB.NullFlagsFld <> 0) and (Bit >= 0) Then
    Begin
    P := DB.StartPos[DB.NullFlagsFld] + Bit Div 8;
    B := Ord(DB.DBRec[P]);
    If On Then
      B := B Or (1 Shl (Bit Mod 8))
    Else
      B := B And Not (1 Shl (Bit Mod 8));
    DB.DBRec[P] := Chr(B);
    End;
  End;


Function DataBase.FieldFlags(Num: Word): Byte;
  Begin
  DBError := FieldNumError(DB^, Num);
  If DBError = 0 Then
    FieldFlags := DB^.DBFields[Num].Rsvd[18]
  Else
    FieldFlags := 0;
  End;


Function DataBase.IsNullField(Num: Word): Boolean;
  Begin
  DBError := FieldNumError(DB^, Num);
  If DBError = 0 Then
    IsNullField := BitSet(DB^, DB^.NullBit[Num])
  Else
    IsNullField := False;
  End;


Procedure DataBase.SetNullField(Num: Word; Null: Boolean);
  Begin
  DBError := FieldRangeError(DB^, Num);
  If DBError = 0 Then
    If DB^.NullBit[Num] < 0 Then
      DBError := 1050                           {the field cannot be null}
    Else
      PutBit(DB^, DB^.NullBit[Num], Null);
  End;


Function DataBase.GetFloatField(Num: Word): Double;
  Var
    S: String;
    V: Double;
    Code: Integer;
    I64: Int64;
    L: LongInt;

  Begin
  GetFloatField := 0;
  DBError := FieldNumError(DB^, Num);
  If DBError <> 0 Then
    Exit;
  Case DB^.DBFields[Num].FldType Of
    'N', 'F':
      Begin
      S := StripBoth(GetField(Num), ' ');
      If S <> '' Then
        Begin
        Val(S, V, Code);
        If Code <> 0 Then
          DBError := 1060
        Else
          GetFloatField := V;
        End;
      End;
    'I':
      Begin
      Move(DB^.DBRec[DB^.StartPos[Num]], L, 4);
      GetFloatField := L;
      End;
    '+':
      GetFloatField := GetAutoIncField(Num);
    'Y':
      Begin
      Move(DB^.DBRec[DB^.StartPos[Num]], I64, 8);
      GetFloatField := I64 / 10000;
      End;
    'B', 'O':
      If DB^.DBFields[Num].Lgth = 8 Then
        Begin
        Move(DB^.DBRec[DB^.StartPos[Num]], V, 8);
        GetFloatField := V;
        End
      Else
        DBError := 1050;
  Else
    DBError := 1050;
  End;
  End;


Function DataBase.GetIntField(Num: Word): LongInt;
  Var
    V: Double;
    L: LongInt;

  Begin
  GetIntField := 0;
  DBError := FieldNumError(DB^, Num);
  If DBError <> 0 Then
    Exit;
  Case DB^.DBFields[Num].FldType Of
    'I':
      Begin
      Move(DB^.DBRec[DB^.StartPos[Num]], L, 4);
      GetIntField := L;
      End;
    '+':
      GetIntField := GetAutoIncField(Num);
    'N', 'F':
      Begin
      V := GetFloatField(Num);
      If DBError = 0 Then
        If (Abs(V) > 2147483647.0) or (Frac(V) <> 0) Then
          DBError := 1060                       {not a whole number that fits}
        Else
          GetIntField := Round(V);
      End;
  Else
    DBError := 1050;
  End;
  End;


{the field is not null any more once a value is put in}
Procedure DataBase.PutIntField(Num: Word; Value: LongInt);
  Begin
  DBError := FieldRangeError(DB^, Num);
  If DBError <> 0 Then
    Exit;
  Case DB^.DBFields[Num].FldType Of
    'I':
      Begin
      Move(Value, DB^.DBRec[DB^.StartPos[Num]], 4);
      PutBit(DB^, DB^.NullBit[Num], False);
      End;
    '+':
      Begin                                     {Level 7: four bytes, most significant first, sign bit turned over}
      Value := Value Xor LongInt($80000000);
      DB^.DBRec[DB^.StartPos[Num]] := Chr(Value Shr 24);
      DB^.DBRec[DB^.StartPos[Num] + 1] := Chr((Value Shr 16) And $FF);
      DB^.DBRec[DB^.StartPos[Num] + 2] := Chr((Value Shr 8) And $FF);
      DB^.DBRec[DB^.StartPos[Num] + 3] := Chr(Value And $FF);
      End;
    'N', 'F':
      PutFloatField(Num, Value);
  Else
    DBError := 1050;
  End;
  End;


Procedure DataBase.PutFloatField(Num: Word; Value: Double);
  Var
    S: String;
    I64: Int64;
    L: LongInt;
    Len, Dec: Word;

  Begin
  DBError := FieldRangeError(DB^, Num);
  If DBError <> 0 Then
    Exit;
  Len := DB^.DBFields[Num].Lgth;
  Dec := DB^.DBFields[Num].Decimals;
  Case DB^.DBFields[Num].FldType Of
    'N', 'F':
      Begin
      Str(Value:Len:Dec, S);
      If Length(S) > Len Then
        DBError := 1060                         {does not fit the field}
      Else
        Begin
        FillChar(DB^.DBRec[DB^.StartPos[Num]], Len, ' ');
        Move(S[1], DB^.DBRec[DB^.StartPos[Num] + Len - Length(S)], Length(S));
        PutBit(DB^, DB^.NullBit[Num], False);
        End;
      End;
    'I':
      If (Abs(Value) > 2147483647.0) Then
        DBError := 1060
      Else
        Begin
        L := Round(Value);
        Move(L, DB^.DBRec[DB^.StartPos[Num]], 4);
        PutBit(DB^, DB^.NullBit[Num], False);
        End;
    'Y':
      If Abs(Value) > 900000000000000.0 Then
        DBError := 1060
      Else
        Begin
        I64 := Round(Value * 10000);
        Move(I64, DB^.DBRec[DB^.StartPos[Num]], 8);
        PutBit(DB^, DB^.NullBit[Num], False);
        End;
    'B', 'O':
      If Len = 8 Then
        Begin
        Move(Value, DB^.DBRec[DB^.StartPos[Num]], 8);
        PutBit(DB^, DB^.NullBit[Num], False);
        End
      Else
        DBError := 1050;
  Else
    DBError := 1050;
  End;
  End;


{ T (Visual FoxPro) and @ (dBase for Windows): the day as a Julian day number, then the time as
  milliseconds since midnight, two little endian four byte numbers.  Both zero = empty. }
Procedure DataBase.GetDateTimeField(Num: Word; Var DT: DateTime; Var Msec: LongInt);
  Var
    Day, Ms: LongInt;

  Begin
  DT.Year := 0;
  DT.Month := 0;
  DT.Day := 0;
  DT.Hour := 0;
  DT.Min := 0;
  DT.Sec := 0;
  Msec := 0;
  DBError := FieldNumError(DB^, Num);
  If DBError = 0 Then
    If (Not (DB^.DBFields[Num].FldType in ['T', '@'])) or (DB^.DBFields[Num].Lgth <> 8) Then
      DBError := 1050;
  If DBError <> 0 Then
    Exit;
  Move(DB^.DBRec[DB^.StartPos[Num]], Day, 4);
  Move(DB^.DBRec[DB^.StartPos[Num] + 4], Ms, 4);
  If (Day = 0) and (Ms = 0) Then
    Exit;
  If (Day < 0) or (Ms < 0) or (Ms >= 86400000) Then
    Begin
    DBError := 1060;
    Exit;
    End;
  DbfFromJulian(Day, DT.Year, DT.Month, DT.Day);
  DT.Hour := Ms Div 3600000;
  DT.Min := (Ms Div 60000) Mod 60;
  DT.Sec := (Ms Div 1000) Mod 60;
  Msec := Ms Mod 1000;
  End;


Procedure DataBase.PutDateTimeField(Num: Word; DT: DateTime; Msec: LongInt);
  Var
    Day, Ms: LongInt;

  Begin
  DBError := FieldRangeError(DB^, Num);
  If DBError = 0 Then
    If (Not (DB^.DBFields[Num].FldType in ['T', '@'])) or (DB^.DBFields[Num].Lgth <> 8) Then
      DBError := 1050;
  If DBError <> 0 Then
    Exit;
  If DT.Year = 0 Then
    Begin
    Day := 0;
    Ms := 0;
    End
  Else
    Begin
    If (DT.Month < 1) or (DT.Month > 12) or (DT.Day < 1) or (DT.Day > 31) or (DT.Hour > 23) or (DT.Min > 59) or
       (DT.Sec > 59) or (Msec < 0) or (Msec > 999) Then
      Begin
      DBError := 1060;
      Exit;
      End;
    Day := DbfJulian(DT.Year, DT.Month, DT.Day);
    Ms := DT.Hour * 3600000 + DT.Min * 60000 + DT.Sec * 1000 + Msec;
    End;
  Move(Day, DB^.DBRec[DB^.StartPos[Num]], 4);
  Move(Ms, DB^.DBRec[DB^.StartPos[Num] + 4], 4);
  PutBit(DB^, DB^.NullBit[Num], False);
  End;


{ V: the field has room for Lgth bytes; when the text is shorter the rest is blanks and the last byte
  holds the length, which the table says by setting the field's bit in _NullFlags. }
Function DataBase.GetVarCharField(Num: Word): String;
  Var
    Len, Used: Word;
    S: String;

  Begin
  GetVarCharField := '';
  DBError := FieldNumError(DB^, Num);
  If DBError = 0 Then
    If Not (DB^.DBFields[Num].FldType in ['V', 'Q']) Then
      DBError := 1050;
  If DBError <> 0 Then
    Exit;
  Len := DB^.DBFields[Num].Lgth;
  Used := Len;
  If BitSet(DB^, DB^.LenBit[Num]) Then
    Begin
    Used := Ord(DB^.DBRec[DB^.StartPos[Num] + Len - 1]);
    If Used >= Len Then
      Begin
      DBError := 1060;
      Exit;
      End;
    End
  Else
    If DB^.LenBit[Num] < 0 Then
      Begin                                      {no _NullFlags to ask: take the blanks off}
      While (Used > 0) and (DB^.DBRec[DB^.StartPos[Num] + Used - 1] in [' ', #0]) Do
        Dec(Used);
      End;
  S[0] := Chr(Used);
  If Used > 0 Then
    Move(DB^.DBRec[DB^.StartPos[Num]], S[1], Used);
  GetVarCharField := S;
  End;


Procedure DataBase.PutVarCharField(Num: Word; Str: String);
  Var
    Len: Word;

  Begin
  DBError := FieldRangeError(DB^, Num);
  If DBError = 0 Then
    If Not (DB^.DBFields[Num].FldType in ['V', 'Q']) Then
      DBError := 1050;
  If DBError <> 0 Then
    Exit;
  Len := DB^.DBFields[Num].Lgth;
  If Length(Str) > Len Then
    Begin
    DBError := 1060;
    Exit;
    End;
  FillChar(DB^.DBRec[DB^.StartPos[Num]], Len, ' ');
  If Length(Str) > 0 Then
    Move(Str[1], DB^.DBRec[DB^.StartPos[Num]], Length(Str));
  If Length(Str) < Len Then
    Begin
    DB^.DBRec[DB^.StartPos[Num] + Len - 1] := Chr(Length(Str));
    PutBit(DB^, DB^.LenBit[Num], True);
    End
  Else
    PutBit(DB^, DB^.LenBit[Num], False);
  PutBit(DB^, DB^.NullBit[Num], False);
  End;


{ Any field as text for showing: character fields without the blanks at the end, numbers as numbers,
  dates as YYYY-MM-DD, date and time as YYYY-MM-DD HH:MM:SS.mmm, logicals as T and F, memo fields as
  the block number; nothing for a null field. }
Function DataBase.GetFieldText(Num: Word): String;
  Var
    S: String;
    V: Double;
    DT: DateTime;
    Ms: LongInt;

  Function Two(N: Word): String;
    Begin
    If N < 10 Then
      Two := '0' + Long2Str(N)
    Else
      Two := Long2Str(N);
    End;

  Begin
  GetFieldText := '';
  DBError := FieldNumError(DB^, Num);
  If DBError <> 0 Then
    Exit;
  If BitSet(DB^, DB^.NullBit[Num]) Then
    Exit;
  Case DB^.DBFields[Num].FldType Of
    'C':
      GetFieldText := StripTrail(GetField(Num), ' ');
    'N', 'F':
      Begin
      S := StripBoth(GetField(Num), ' ');
      If S = '' Then                              {a blank number is a zero, with the decimals of the field}
        Str(0.0:0:DB^.DBFields[Num].Decimals, S);
      GetFieldText := S;
      End;
    'I', '+':
      GetFieldText := Long2Str(GetIntField(Num));
    'Y', 'B', 'O':
      If IsMemoType(DB^, Num) Then
        GetFieldText := Long2Str(GetMemoField(Num))
      Else
        Begin
        V := GetFloatField(Num);
        If DBError = 0 Then
          Begin
          If DB^.DBFields[Num].FldType = 'Y' Then
            Str(V:0:4, S)
          Else
            Str(V:0:10, S);
          GetFieldText := S;
          End;
        End;
    'D':
      Begin
      S := GetField(Num);
      If Copy(S, 1, 8) = '        ' Then
        GetFieldText := ''
      Else
        GetFieldText := Copy(S, 1, 4) + '-' + Copy(S, 5, 2) + '-' + Copy(S, 7, 2);
      End;
    'T', '@':
      Begin
      GetDateTimeField(Num, DT, Ms);
      If (DBError = 0) and (DT.Year <> 0) Then
        Begin
        S := Long2Str(DT.Year);
        While Length(S) < 4 Do
          S := '0' + S;
        S := S + '-' + Two(DT.Month) + '-' + Two(DT.Day) + ' ' + Two(DT.Hour) + ':' + Two(DT.Min) + ':' + Two(DT.Sec) + '.';
        If Ms < 100 Then
          S := S + '0';
        If Ms < 10 Then
          S := S + '0';
        GetFieldText := S + Long2Str(Ms);
        End;
      End;
    'L':
      Begin
      S := GetField(Num);
      If UpCase(S[1]) in ['T', 'Y'] Then          {anything else, a blank too, is .F. as in FoxPro}
        GetFieldText := 'T'
      Else
        GetFieldText := 'F';
      End;
    'M', 'G', 'P':
      GetFieldText := Long2Str(GetMemoField(Num));
    'V', 'Q':
      GetFieldText := GetVarCharField(Num);
    '0':
      GetFieldText := '';
  Else
    GetFieldText := StripTrail(GetField(Num), ' ');
  End;
  End;




Function DataBase.HasMemoFields: Boolean;
  Var
    i: Word;

  Begin
  HasMemoFields := False;
  If DB^.Opened Then
    For i := 1 to DB^.NumFields Do
      If IsMemoType(DB^, i) Then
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
    If Not IsMemoType(DB, Num) Then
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


Procedure DataBase.ClearRecord; {Clear record contents to spaces (binary fields to zero)}
  Var
    i: Word;

  Begin
  If DB^.Opened and (DB^.DBHdr.RecLgth > 0) Then       {only the record: the buffer is large}
    FillChar(DB^.DBRec, DB^.DBHdr.RecLgth, ' ')
  Else
    FillChar(DB^.DBRec, Sizeof(DB^.DBRec), ' ');
  For i := 1 to DB^.NumFields Do                {a four byte memo reference is a number: 0 = none}
    If (IsMemoType(DB^, i) and (DB^.DBFields[i].Lgth = 4)) or
       (DB^.DBFields[i].FldType in ['I', 'Y', 'T', '@', '0', '+']) or
       ((DB^.DBFields[i].FldType in ['B', 'O']) and (DB^.DBFields[i].Lgth = 8)) Then
      FillChar(DB^.DBRec[DB^.StartPos[i]], DB^.DBFields[i].Lgth, 0);   {binary fields: zero is empty}
  End;

End.
