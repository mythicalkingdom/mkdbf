{ SPDX-License-Identifier: GPL-3.0-or-later }
Program TestDBF;
{$I MKB.Def}

{ TestDBF - check that MKDBF reads the DBF dialects in private-samples:
  dBase III, Visual FoxPro (3 files) and dBase for Windows / Level 7
  (engineer, qaid).  Expected values come from looking at the files.

  Usage: testdbf [samples folder]       (default private-samples)
  Exit code: 0 = all passed, 1 = something failed.  Files are opened
  read only. }

Uses MKDBF, MKString, MKFile;

Var
  Dir: String;
  Passed, Failed: LongInt;

Procedure Check(Ok: Boolean; Msg: String);
  Begin
  If Ok Then
    Inc(Passed)
  Else
    Begin
    Inc(Failed);
    WriteLn('  FAIL: ', Msg);
    End;
  End;

Function Trim(S: String): String;
  Begin
  Trim := StripBoth(S, ' ');
  End;

Function OpenDB(Var DB: DataBase; Name: String): Boolean;
  Begin
  DB.Init(Dir + '/' + Name);
  DB.DBOpenRead;
  Check(DB.DBError = 0, Name + ': open, error ' + Long2Str(DB.DBError));
  OpenDB := (DB.DBError = 0);
  End;

Procedure CheckField(Var DB: DataBase; N: Word; Nm: String; Ty: Char; Lg, Dc: Byte);
  Begin
  Check((DB.FieldName(N) = Nm) and (DB.DB^.DBFields[N].FldType = Ty) and
        (DB.DB^.DBFields[N].Lgth = Lg) and (DB.DB^.DBFields[N].Decimals = Dc),
        'field ' + Long2Str(N) + ' is ' + DB.FieldName(N) + ' ' + DB.DB^.DBFields[N].FldType +
        ' ' + Long2Str(DB.DB^.DBFields[N].Lgth) + ',' + Long2Str(DB.DB^.DBFields[N].Decimals) +
        ', expected ' + Nm + ' ' + Ty + ' ' + Long2Str(Lg) + ',' + Long2Str(Dc));
  End;

Procedure TestDBase3;
  Var
    DB: DataBase;
    i, Dels: LongInt;

  Begin
  WriteLn('dbase_03.dbf (dBase III)');
  If Not OpenDB(DB, 'dbase_03') Then
    Exit;
  Check(Not DB.IsLevel7, 'not a Level 7 table');
  Check(DB.NumberOfRecords = 14, 'records ' + Long2Str(DB.NumberOfRecords));
  Check(DB.DB^.NumFields = 31, 'fields ' + Long2Str(DB.DB^.NumFields));
  CheckField(DB, 1, 'Point_ID', 'C', 12, 0);
  CheckField(DB, 9, 'Date_Visit', 'D', 8, 0);
  CheckField(DB, 11, 'Max_PDOP', 'N', 5, 1);
  CheckField(DB, 31, 'Point_ID', 'N', 9, 0);        {the last field the old code missed}
  DB.GetRecord(1);
  Check(Trim(DB.GetField(1)) = '0507121', 'record 1 Point_ID [' + DB.GetField(1) + ']');
  Check(DB.GetField(9) = '20050712', 'record 1 date [' + DB.GetField(9) + ']');
  Dels := 0;
  For i := 1 to 14 Do
    Begin
    DB.GetRecord(i);
    If DB.DBError <> 0 Then
      Check(False, 'record ' + Long2Str(i) + ' error ' + Long2Str(DB.DBError));
    If DB.IsCurrRecDeleted Then
      Inc(Dels);
    End;
  Check(Dels = 0, 'deleted records: ' + Long2Str(Dels));
  DB.Done;
  End;

Procedure TestDBase2;
  Var
    DB: DataBase;
    F, G: File;
    A, B: Array[0..520] of Byte;
    i, Diff: Integer;
    N: Word;

  Begin
  WriteLn('dbase_02.dbf (dBase II)');
  If Not OpenDB(DB, 'dbase_02') Then
    Exit;
  Check(DB.IsDBase2, 'recognised as dBase II');
  Check(Not DB.IsLevel7, 'not Level 7');
  Check(DB.DB^.NumFields = 14, 'fields ' + Long2Str(DB.DB^.NumFields));
  Check(DB.NumberOfRecords = 9, 'records ' + Long2Str(DB.NumberOfRecords));
  Check(DB.RecordSize = 127, 'record length ' + Long2Str(DB.RecordSize));
  CheckField(DB, 1, 'EMP:NMBR', 'N', 3, 0);
  CheckField(DB, 2, 'LAST', 'C', 10, 0);
  CheckField(DB, 4, 'ADDR', 'C', 20, 0);
  CheckField(DB, 9, 'HIREDATE', 'C', 8, 0);       {dBase II has no date type}
  CheckField(DB, 13, 'PAYRATE', 'N', 8, 3);
  CheckField(DB, 14, 'START:PAY', 'N', 8, 3);
  DB.GetRecord(1);
  Check(DB.GetNumField(1) = 2, 'record 1 employee number ' + Long2Str(DB.GetNumField(1)));
  Check(Trim(DB.GetField(2)) = 'Stegman', 'record 1 last name [' + DB.GetField(2) + ']');
  Check(Trim(DB.GetField(4)) = '4421 W 166th ST', 'record 1 address [' + DB.GetField(4) + ']');
  Check(DB.GetField(9) = '07/31/82', 'record 1 hire date [' + DB.GetField(9) + ']');
  DB.GetRecord(3);
  Check(Trim(DB.GetField(5)) = 'Culver City', 'record 3 city [' + DB.GetField(5) + ']');
  Check(Not DB.IsCurrRecDeleted, 'record 3 is not deleted');
  DB.GetRecord(9);
  Check(DB.DBError = 0, 'record 9 reads, error ' + Long2Str(DB.DBError));
  DB.GetRecord(10);
  Check(DB.DBError = 1000, 'record 10 does not exist: ' + Long2Str(DB.DBError));
  DB.Done;

  {read/write: add a record to a copy; only the record count in the header may change}
  If CopyFile(Dir + '/dbase_02.dbf', 'testdbf_tmp.dbf') Then
    Begin
    DB.Init('testdbf_tmp');
    DB.DBOpen;
    Check(DB.DBError = 0, 'copy opens read/write, error ' + Long2Str(DB.DBError));
    DB.ClearRecord;
    DB.PutField(1, '  9');
    DB.PutField(2, 'Added');
    DB.PutField(13, '   7.250');
    DB.AppendRecord;
    Check(DB.DBError = 0, 'append, error ' + Long2Str(DB.DBError));
    DB.Done;
    Check(DB.DBError = 0, 'close, error ' + Long2Str(DB.DBError));
    DB.Init('testdbf_tmp');
    DB.DBOpenRead;
    Check(DB.NumberOfRecords = 10, 'records after the append: ' + Long2Str(DB.NumberOfRecords));
    DB.GetRecord(10);
    Check(Trim(DB.GetField(2)) = 'Added', 'new record last name [' + DB.GetField(2) + ']');
    DB.GetRecord(9);
    Check(DB.DBError = 0, 'old records still read');
    DB.Done;
    Assign(F, Dir + '/dbase_02.dbf');
    Reset(F, 1);
    BlockRead(F, A, 521);
    Close(F);
    Assign(G, 'testdbf_tmp.dbf');
    Reset(G, 1);
    BlockRead(G, B, 521);
    Close(G);
    Diff := 0;
    For i := 0 to 520 Do
      If (A[i] <> B[i]) and (i <> 1) and (i <> 2) Then
        Inc(Diff);
    N := B[1] + B[2] * 256;
    Check(Diff = 0, 'header bytes changed other than the record count: ' + Long2Str(Diff));
    Check(N = 10, 'record count in the file header is ' + Long2Str(N));
    Assign(F, 'testdbf_tmp.dbf');
    Erase(F);
    If IoResult <> 0 Then;
    End
  Else
    Check(False, 'could not copy dbase_02.dbf');
  End;

{Rebuild dbase_02.dbf from its own field list and records; the new file must
 match the old one byte for byte up to the end of the records (apart from the
 date in the header, which is today's)}
Procedure TestCreate2;
  Var
    Src, Dst: DataBase;
    F, G: File;
    A, B: Array[0..1800] of Byte;
    i: Word;
    r, Diff, Used: LongInt;

  Begin
  WriteLn('dBase II create');
  If Not OpenDB(Src, 'dbase_02') Then
    Exit;
  Dst.Init('testdbf_new2');
  For i := 1 to Src.DB^.NumFields Do
    Case Src.DB^.DBFields[i].FldType of
      'C': Dst.AddCharField(Src.FieldName(i), Src.DB^.DBFields[i].Lgth);
      'N': Dst.AddNumField(Src.FieldName(i), Src.DB^.DBFields[i].Lgth, Src.DB^.DBFields[i].Decimals);
      'L': Dst.AddLogicField(Src.FieldName(i));
      End;
  Dst.DBCreate2;
  Check(Dst.DBError = 0, 'DBCreate2, error ' + Long2Str(Dst.DBError));
  Check(Dst.IsDBase2, 'the new table is dBase II');
  For r := 1 to Src.NumberOfRecords Do
    Begin
    Src.GetRecord(r);
    Move(Src.DB^.DBRec, Dst.DB^.DBRec, Src.RecordSize);
    Dst.AppendRecord;
    End;
  Check(Dst.DBError = 0, 'appending the records, error ' + Long2Str(Dst.DBError));
  Check(Dst.NumberOfRecords = 9, 'records ' + Long2Str(Dst.NumberOfRecords));
  Dst.Done;
  Check(Dst.DBError = 0, 'close, error ' + Long2Str(Dst.DBError));
  Used := 521 + 9 * 127;
  Assign(F, Dir + '/dbase_02.dbf');
  Reset(F, 1);
  BlockRead(F, A, Used + 1);
  Close(F);
  Assign(G, 'testdbf_new2.dbf');
  Reset(G, 1);
  BlockRead(G, B, Used + 1);
  Check(FileSize(G) = Used + 1, 'file size ' + Long2Str(FileSize(G)) + ', expected ' + Long2Str(Used + 1));
  Close(G);
  Diff := 0;
  For i := 0 to Used - 1 Do
    If (A[i] <> B[i]) and ((i < 3) or (i > 5)) Then
      Inc(Diff);
  Check(Diff = 0, Long2Str(Diff) + ' bytes differ from dbase_02.dbf');
  Check(B[Used] = 26, 'file ends with the $1A mark');
  {and it reads back}
  Dst.Init('testdbf_new2');
  Dst.DBOpenRead;
  Check((Dst.DBError = 0) and Dst.IsDBase2 and (Dst.NumberOfRecords = 9), 'reopened');
  Dst.GetRecord(3);
  Check(Trim(Dst.GetField(2)) = 'Taylor', 'record 3 last name [' + Dst.GetField(2) + ']');
  Dst.Done;
  Src.Done;
  Assign(F, 'testdbf_new2.dbf');
  Erase(F);
  If IoResult <> 0 Then;

  {what dBase II cannot hold is refused}
  Dst.Init('testdbf_bad2');
  Dst.AddCharField('NAME', 10);
  Dst.AddDateField('BORN');
  Dst.DBCreate2;
  Check(Dst.DBError = 1181, 'a date field gives ' + Long2Str(Dst.DBError));
  Dst.Done;
  Dst.Init('testdbf_bad2');
  Dst.AddCharField('ELEVENCHARS', 10);
  Dst.DBCreate2;
  Check(Dst.DBError = 1183, 'an 11 character name gives ' + Long2Str(Dst.DBError));
  Dst.Done;
  Dst.Init('testdbf_bad2');
  Dst.AddCharField('BIG1', 200);
  Dst.AddCharField('BIG2', 200);
  Dst.AddCharField('BIG3', 200);
  Dst.AddCharField('BIG4', 200);
  Dst.AddCharField('BIG5', 200);
  Dst.DBCreate2;
  Check(Dst.DBError = 1182, 'a 1000 byte record gives ' + Long2Str(Dst.DBError));
  Dst.Done;
  Dst.Init('testdbf_bad2');
  For i := 1 to 33 Do
    Dst.AddCharField('F' + Long2Str(i), 1);
  Dst.DBCreate2;
  Check(Dst.DBError = 1180, '33 fields give ' + Long2Str(Dst.DBError));
  Dst.Done;
  Dst.Init('testdbf_bad2');
  Dst.DBCreate2;
  Check(Dst.DBError = 1180, 'no fields give ' + Long2Str(Dst.DBError));
  Dst.Done;
  Check(Not FileExist('testdbf_bad2.dbf'), 'nothing was written for the refused tables');
  End;

Procedure TestRooms;
  Var
    DB: DataBase;

  Begin
  WriteLn('cdx/rooms.dbf (header ends with $0A instead of $0D)');
  If Not OpenDB(DB, 'cdx/rooms') Then
    Exit;
  Check(DB.DB^.NumFields = 2, 'fields ' + Long2Str(DB.DB^.NumFields));
  Check(DB.NumberOfRecords = 42, 'records ' + Long2Str(DB.NumberOfRecords));
  CheckField(DB, 1, 'ROOMNAME', 'C', 10, 0);
  CheckField(DB, 2, 'FACILITY', 'C', 10, 0);
  DB.GetRecord(6);
  Check(Trim(DB.GetField(1)) = 'Bay 11', 'record 6 room [' + DB.GetField(1) + ']');
  Check(Trim(DB.GetField(2)) = 'Main', 'record 6 facility [' + DB.GetField(2) + ']');
  DB.Done;
  End;

Procedure TestVFP;
  Var
    DB: DataBase;

  Begin
  WriteLn('Visual FoxPro files');
  If OpenDB(DB, 'dbase_30') Then
    Begin
    Check(DB.DB^.NumFields = 145, 'dbase_30 fields ' + Long2Str(DB.DB^.NumFields));
    Check(DB.NumberOfRecords = 34, 'dbase_30 records ' + Long2Str(DB.NumberOfRecords));
    CheckField(DB, 1, 'ACCESSNO', 'C', 15, 0);
    CheckField(DB, 2, 'ACQVALUE', 'N', 12, 2);
    CheckField(DB, 145, 'PPID', 'C', 36, 0);
    DB.GetRecord(1);
    Check(Trim(DB.GetField(1)) = '1999.1', 'dbase_30 record 1 ACCESSNO [' + DB.GetField(1) + ']');
    DB.Done;
    End;
  If OpenDB(DB, 'dbase_31') Then
    Begin
    Check(DB.DB^.NumFields = 11, 'dbase_31 fields ' + Long2Str(DB.DB^.NumFields));
    Check(DB.NumberOfRecords = 77, 'dbase_31 records ' + Long2Str(DB.NumberOfRecords));
    CheckField(DB, 1, 'PRODUCTID', 'I', 4, 0);
    CheckField(DB, 10, 'DISCONTINU', 'L', 1, 0);
    DB.GetRecord(1);
    Check(Trim(DB.GetField(2)) = 'Chai', 'dbase_31 record 1 name [' + DB.GetField(2) + ']');
    DB.Done;
    End;
  If OpenDB(DB, 'dbase_32') Then
    Begin
    Check(DB.DB^.NumFields = 2, 'dbase_32 fields ' + Long2Str(DB.DB^.NumFields));
    CheckField(DB, 1, 'NAME', 'V', 250, 0);
    DB.GetRecord(1);
    Check(Copy(DB.GetField(1), 1, 14) = 'Bad Meets Evil', 'dbase_32 record 1 starts [' + Copy(DB.GetField(1), 1, 20) + ']');
    DB.Done;
    End;
  End;

{byte 28 of a DBF file, read behind the library's back}
Function RawByte28(Nm: String): Integer;
  Var
    F: File;
    B: Byte;
    N: Word;

  Begin
  RawByte28 := -1;
  Assign(F, Nm);
  FileMode := fmReadOnly + fmDenyNone;
  Reset(F, 1);
  If IoResult <> 0 Then
    Exit;
  Seek(F, 28);
  BlockRead(F, B, 1, N);
  If (IoResult = 0) and (N = 1) Then
    RawByte28 := B;
  Close(F);
  If IoResult <> 0 Then;
  End;

Procedure TestProductionFlag;
  Var
    DB: DataBase;
    Ok: Boolean;

  Begin
  WriteLn('header byte 28: production index flag');
  {real files: engineer has a production MDX, calls has a CDX and a memo file}
  If OpenDB(DB, 'Data/engineer') Then
    Begin
    Check(DB.HasProductionIndex and (DB.TableFlags = 1), 'engineer: flag set, flags ' + Long2Str(DB.TableFlags));
    DB.SetProductionIndex(False);
    Check(DB.DBError = 1090, 'read only table refuses the flag, error ' + Long2Str(DB.DBError));
    Check(Not DB.MarkProductionIndex('engineer'), 'read only table is not marked');
    DB.Done;
    End;
  If FileExist(Dir + '/cdx/foxprodb/calls.dbf') Then
    Begin
    If OpenDB(DB, 'cdx/foxprodb/calls') Then
      Begin
      Check(DB.TableFlags = 3, 'calls: production index and memo, flags ' + Long2Str(DB.TableFlags));
      DB.Done;
      End;
    {the memo bit stays when the flag is changed on a copy}
    If CopyFile(Dir + '/cdx/foxprodb/calls.dbf', 'tflag_calls.dbf') Then
      Begin
      DB.Init('tflag_calls');
      DB.DBOpen;
      Check(DB.DBError = 0, 'copy of calls opens for writing, error ' + Long2Str(DB.DBError));
      DB.SetProductionIndex(False);
      Check((DB.DBError = 0) and Not DB.HasProductionIndex and (DB.TableFlags = 2), 'flag cleared, memo bit kept: ' + Long2Str(DB.TableFlags));
      Check(RawByte28('tflag_calls.dbf') = 2, 'byte 28 in the file is ' + Long2Str(RawByte28('tflag_calls.dbf')) + ', expected 2');
      Check(Not DB.IsProductionName('other'), 'another name is not the production name');
      Check(Not DB.MarkProductionIndex('tflag_other.cdx'), 'an index with another name does not mark the table');
      Check(RawByte28('tflag_calls.dbf') = 2, 'still 2');
      Check(DB.IsProductionName('somewhere/else/TFLAG_CALLS.CDX'), 'folder, extension and case do not matter');
      Check(DB.MarkProductionIndex('somewhere/TFLAG_CALLS.CDX'), 'an index with the table''s name marks it');
      Check(RawByte28('tflag_calls.dbf') = 3, 'byte 28 in the file is ' + Long2Str(RawByte28('tflag_calls.dbf')) + ', expected 3');
      DB.Done;
      DB.Init('tflag_calls');
      DB.DBOpenRead;
      Check(DB.HasProductionIndex and (DB.TableFlags = 3), 'flag is there after reopening');
      DB.Done;
      End;
    End;
  {a table made here: no flag, then flag, then none}
  DB.Init('tflag_new');
  DB.AddCharField('NAME', 10);
  DB.DBCreate;
  Check(DB.DBError = 0, 'new table, error ' + Long2Str(DB.DBError));
  Check((DB.TableFlags = 0) and Not DB.HasProductionIndex, 'a new table has no flag');
  DB.SetProductionIndex(True);
  Check((DB.DBError = 0) and DB.HasProductionIndex, 'flag set, error ' + Long2Str(DB.DBError));
  Check(RawByte28('tflag_new.dbf') = 1, 'the file has byte 28 = 1 at once, not only on closing');
  DB.ClearRecord;
  DB.PutField(1, 'abc');
  DB.AppendRecord;
  DB.Done;
  DB.Init('tflag_new');
  DB.DBOpen;
  Check(DB.HasProductionIndex and (DB.NumberOfRecords = 1), 'flag and record survive closing and opening');
  DB.SetProductionIndex(False);
  Check((DB.DBError = 0) and (DB.TableFlags = 0), 'flag cleared');
  DB.Done;
  Check(RawByte28('tflag_new.dbf') = 0, 'cleared in the file');
  {dBase II has no such byte}
  If CopyFile(Dir + '/dbase_02.dbf', 'tflag_02.dbf') Then
    Begin
    DB.Init('tflag_02');
    DB.DBOpen;
    DB.SetProductionIndex(True);
    Check(DB.DBError = 1050, 'dBase II refuses the flag, error ' + Long2Str(DB.DBError));
    Check(Not DB.HasProductionIndex, 'dBase II never has the flag');
    DB.Done;
    End;
  End;

{the layout each sample file is recognised as}
Procedure TestDialects;
  Type
    Entry = Record
      Nm: String[24];
      D: DBDialectType;
      End;

  Const
    Samples: Array[1..14] of Entry = (
      (Nm: 'dbase_02'; D: dbDBase2),
      (Nm: 'dbase_03'; D: dbDBase3),
      (Nm: 'dbase_30'; D: dbFoxPro),
      (Nm: 'dbase_31'; D: dbFoxPro),
      (Nm: 'dbase_32'; D: dbFoxPro),
      (Nm: 'Data/engineer'; D: dbLevel7),
      (Nm: 'Data/qaid'; D: dbLevel7),
      (Nm: 'alpha4v2/SALARY'; D: dbDBase3),
      (Nm: 'cdx/rooms'; D: dbDBase3),
      (Nm: 'cdx/foxprodb/calls'; D: dbFoxPro),
      (Nm: 'cdx/stonefield/coremeta'; D: dbFoxPro),
      (Nm: 'cdx/prrolls/prrolls'; D: dbFoxPro),
      (Nm: 'ndx/ndx-char'; D: dbDBase3),
      (Nm: 'nsx/num_nsx'; D: dbDBase3));
    Names: Array[dbDBase2..dbLevel7] of String[20] = ('dBase II', 'dBase III / IV', 'Visual FoxPro', 'dBase for Windows');

  Var
    DB: DataBase;
    i: Word;

  Begin
  WriteLn('table layouts (GetDialect)');
  For i := 1 to 14 Do
    If FileExist(Dir + '/' + Samples[i].Nm + '.dbf') or FileExist(Dir + '/' + Samples[i].Nm + '.DBF') Then
      Begin
      DB.Init(Dir + '/' + Samples[i].Nm);
      DB.DBOpenRead;
      Check((DB.DBError = 0) and (DB.GetDialect = Samples[i].D),
            Samples[i].Nm + ' is ' + DB.DialectName + ', expected ' + Names[Samples[i].D]);
      Check((DB.DialectName = Names[Samples[i].D]) and
            (DB.IsLevel7 = (Samples[i].D = dbLevel7)) and (DB.IsDBase2 = (Samples[i].D = dbDBase2)),
            Samples[i].Nm + ': DialectName, IsLevel7 and IsDBase2 agree');
      DB.Done;
      End;
  {tables made here}
  DB.Init('tdia_3');
  DB.AddCharField('A', 5);
  DB.DBCreate;
  Check(DB.GetDialect = dbDBase3, 'DBCreate makes a dBase III table');
  DB.Done;
  DB.Init('tdia_3');
  DB.DBOpenRead;
  Check(DB.GetDialect = dbDBase3, 'and it opens as one');
  DB.Done;
  DB.Init('tdia_2');
  DB.AddCharField('A', 5);
  DB.DBCreate2;
  Check(DB.GetDialect = dbDBase2, 'DBCreate2 makes a dBase II table');
  DB.Done;
  DB.Init('tdia_2');
  DB.DBOpenRead;
  Check(DB.GetDialect = dbDBase2, 'and it opens as one');
  DB.Done;
  {one object opened on one layout, then on another: nothing is left over}
  DB.Init('tdia_2');
  DB.DBOpenRead;
  DB.Done;
  DB.Init(Dir + '/dbase_03');
  DB.DBOpenRead;
  Check(DB.GetDialect = dbDBase3, 'a fresh object after a dBase II table is dBase III again');
  DB.Done;
  End;

Procedure TestEngineer;
  Const
    Last: Array[1..6] of String[8] = ('Kolosky', 'McGee', 'Kay', 'Smith', 'Smith', 'jones');
  Var
    DB: DataBase;
    i: LongInt;
    Ok: Boolean;

  Begin
  WriteLn('Data/engineer.dbf (dBase for Windows, Level 7)');
  If Not OpenDB(DB, 'Data/engineer') Then
    Exit;
  Check(DB.IsLevel7, 'recognised as Level 7');
  Check(DB.DB^.NumFields = 3, 'fields ' + Long2Str(DB.DB^.NumFields));
  Check(DB.NumberOfRecords = 6, 'records ' + Long2Str(DB.NumberOfRecords));
  CheckField(DB, 1, 'Engineer_No', '+', 4, 0);
  CheckField(DB, 2, 'FirstName', 'C', 10, 0);
  CheckField(DB, 3, 'LastName', 'C', 20, 0);
  Ok := True;
  For i := 1 to 6 Do
    Begin
    DB.GetRecord(i);
    If DB.GetAutoIncField(1) <> i Then
      Ok := False;
    If Trim(DB.GetCharField(3)) <> Last[i] Then
      Ok := False;
    If DB.IsCurrRecDeleted <> (i = 4) Then
      Ok := False;
    End;
  Check(Ok, 'auto increment values 1..6, last names, and record 4 deleted');
  DB.GetRecord(1);
  If DB.GetCharField(1) = '' Then;
  Check(DB.DBError = 1050, 'GetCharField on a + field gives ' + Long2Str(DB.DBError));
  DB.Done;
  End;

Procedure TestQaid;
  Const
    Imp: Array[1..18] of Integer = (3, 2, 1, 1, 2, 2, 1, 3, 1, 2, 3, 2, 1, 1, 2, 2, 1, 2);
    Eng: Array[1..18] of Integer = (1, 3, 2, 2, 2, 3, 3, 1, 1, 1, 2, 3, 3, 3, 1, 2, 2, 5);
  Var
    DB: DataBase;
    i: LongInt;
    Ok: Boolean;

  Begin
  WriteLn('Data/qaid.DBF (dBase for Windows, Level 7, memo)');
  If Not OpenDB(DB, 'Data/qaid') Then
    Exit;
  Check(DB.IsLevel7, 'recognised as Level 7');
  Check(DB.DB^.NumFields = 6, 'fields ' + Long2Str(DB.DB^.NumFields));
  Check(DB.NumberOfRecords = 18, 'records ' + Long2Str(DB.NumberOfRecords));
  CheckField(DB, 1, 'QAID_No', '+', 4, 0);
  CheckField(DB, 2, 'Engineer_No', 'N', 1, 0);
  CheckField(DB, 3, 'Importance', 'N', 1, 0);
  CheckField(DB, 4, 'Open', 'L', 1, 0);
  CheckField(DB, 5, 'Summary', 'C', 95, 0);
  CheckField(DB, 6, 'Detail', 'M', 10, 0);
  Ok := True;
  For i := 1 to 18 Do
    Begin
    DB.GetRecord(i);
    If DB.GetAutoIncField(1) <> i Then
      Ok := False;
    If DB.GetNumField(2) <> Eng[i] Then
      Ok := False;
    If DB.GetNumField(3) <> Imp[i] Then
      Ok := False;
    End;
  Check(Ok, 'auto increment, Engineer_No and Importance of all 18 records');
  Check(DB.DBError = 0, 'no errors on the way: ' + Long2Str(DB.DBError));
  DB.GetRecord(1);
  Check(DB.GetBooleanField(4), 'record 1 is open');
  Check(Copy(DB.GetField(5), 1, 24) = 'Sample is missing quotes', 'record 1 summary');
  Check(DB.GetMemoField(6) = 1, 'record 1 memo block ' + Long2Str(DB.GetMemoField(6)));
  DB.GetRecord(3);
  Check(DB.GetMemoField(6) = 5, 'record 3 memo block ' + Long2Str(DB.GetMemoField(6)));
  DB.Done;
  End;

Begin
  Dir := 'private-samples';
  If ParamCount > 0 Then
    Dir := ParamStr(1);
  Passed := 0;
  Failed := 0;
  TestDBase2;
  TestCreate2;
  TestDBase3;
  TestRooms;
  TestVFP;
  TestEngineer;
  TestQaid;
  TestProductionFlag;
  TestDialects;
  WriteLn(Passed, ' passed, ', Failed, ' failed');
  If Failed > 0 Then
    Halt(1);
End.
