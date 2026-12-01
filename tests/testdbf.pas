{ SPDX-License-Identifier: GPL-3.0-or-later }
Program TestDBF;
{$I MKB.Def}

{ TestDBF - check that MKDBF reads the DBF dialects in private-samples:
  dBase III, Visual FoxPro (3 files) and dBase for Windows / Level 7
  (engineer, qaid).  Expected values come from looking at the files.

  Usage: testdbf [samples folder]       (default private-samples)
  Exit code: 0 = all passed, 1 = something failed.  Files are opened
  read only. }

Uses Dos, MKDBF, MKString, MKFile;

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

{ ---- the field types beyond text ---- }

{every record of a table as text, against what Harbour 3.0.0 read from the same file}
Procedure CompareWithHarbour(Table, Expect: String);
  Var
    DB: DataBase;
    F: Text;
    Line, Ours: AnsiString;
    n, i: LongInt;
    Bad, Total: LongInt;
    T: Char;

  Begin
  WriteLn('field values as text against Harbour: ', Table);
  If Not FileExist(Dir + '/fields/' + Expect) Then
    Begin
    WriteLn('  (no ', Expect, ', skipped)');
    Exit;
    End;
  If Not OpenDB(DB, Table) Then
    Exit;
  Assign(F, Dir + '/fields/' + Expect);
  Reset(F);
  Bad := 0;
  Total := 0;
  For n := 1 to DB.NumberOfRecords Do
    Begin
    If Eof(F) Then
      Break;
    ReadLn(F, Line);
    DB.GetRecord(n);
    Ours := Long2Str(n);
    For i := 1 to DB.DB^.NumFields Do
      Begin
      T := DB.DB^.DBFields[i].FldType;
      If Not (T in ['M', '0', 'G', 'P']) Then
        Ours := Ours + '|' + DB.GetFieldText(i);
      If DB.DBError <> 0 Then
        Begin
        Inc(Bad);
        WriteLn('  record ', n, ' field ', i, ' (', T, '): error ', DB.DBError);
        End;
      End;
    Inc(Total);
    If Ours <> Line Then
      Begin
      Inc(Bad);
      If Bad < 4 Then
        Begin
        WriteLn('  record ', n, ' differs:');
        WriteLn('    ours   : ', Copy(Ours, 1, 200));
        WriteLn('    Harbour: ', Copy(Line, 1, 200));
        End;
      End;
    End;
  Close(F);
  Check((Bad = 0) and (Total = DB.NumberOfRecords), Table + ': ' + Long2Str(Total) + ' of ' + Long2Str(DB.NumberOfRecords) +
        ' records the same as Harbour read them, ' + Long2Str(Bad) + ' differences');
  DB.Done;
  End;

Function Near(A, B: Double): Boolean;
  Begin
  Near := Abs(A - B) < 0.00001;
  End;

Procedure TestFieldTypes;
  Var
    DB: DataBase;
    DT: DateTime;
    Ms: LongInt;

  Begin
  WriteLn('field types: I, Y, T, V and numbers with decimals');
  CompareWithHarbour('dbase_31', 'dbase_31.txt');
  CompareWithHarbour('dbase_32', 'dbase_32.txt');
  CompareWithHarbour('dbase_30', 'dbase_30.txt');
  CompareWithHarbour('memo/types', 'memo_types.txt');
  CompareWithHarbour('dbase_03', 'dbase_03.txt');
  {FoxPro 2.6 for DOS (version $F5, .FPT memos)}
  CompareWithHarbour('units', 'fp26_units.txt');
  CompareWithHarbour('restaurs', 'fp26_restaurs.txt');
  CompareWithHarbour('orghelp', 'fp26_orghelp.txt');
  CompareWithHarbour('credcard', 'fp26_credcard.txt');
  CompareWithHarbour('states', 'fp26_states.txt');
  CompareWithHarbour('factors', 'fp26_factors.txt');
  CompareWithHarbour('reports', 'fp26_reports.txt');
  CompareWithHarbour('labels', 'fp26_labels.txt');
  CompareWithHarbour('clients', 'fp26_clients.txt');
  CompareWithHarbour('details', 'fp26_details.txt');
  CompareWithHarbour('letters', 'fp26_letters.txt');
  CompareWithHarbour('carduser', 'fp26_carduser.txt');
  CompareWithHarbour('orguser', 'fp26_orguser.txt');
  CompareWithHarbour('personal', 'fp26_personal.txt');
  {Visual FoxPro products table: I and Y}
  If OpenDB(DB, 'dbase_31') Then
    Begin
    DB.GetRecord(1);
    Check((DB.GetIntField(1) = 1) and (DB.GetIntField(3) = 1) and (DB.GetIntField(7) = 39), 'I fields: 1, 1, 39');
    Check(Near(DB.GetFloatField(6), 18.0), 'Y UNITPRICE is 18: ' + Long2Str(Round(DB.GetFloatField(6) * 10000)));
    Check(DB.GetFieldText(6) = '18.0000', 'Y as text: ' + DB.GetFieldText(6));
    Check(Near(DB.GetFloatField(1), 1), 'GetFloatField of an I');
    DB.GetRecord(2);
    Check(Near(DB.GetFloatField(6), 19.0), 'record 2 UNITPRICE is 19');
    DB.GetIntField(6);
    Check(DB.DBError = 1050, 'GetIntField of a Y is refused, error ' + Long2Str(DB.DBError));
    DB.GetFloatField(2);
    Check(DB.DBError = 1050, 'GetFloatField of a C is refused, error ' + Long2Str(DB.DBError));
    Check((DB.FieldFlags(1) = $0C) and (DB.FieldFlags(3) = $06) and (DB.FieldFlags(2) = 0), 'field flags: auto increment, nullable, none');
    Check(Not DB.IsNullField(3) and Not DB.IsNullField(1), 'no nulls in record 2');
    DB.Done;
    End;
  {currency and date time, with the values that are hard: large, negative, epoch}
  If OpenDB(DB, 'memo/types') Then
    Begin
    DB.GetRecord(2);
    Check(Near(DB.GetFloatField(2), 858993.4591), 'Y: 858993.4591, got ' + DB.GetFieldText(2));
    DB.GetDateTimeField(3, DT, Ms);
    Check((DB.DBError = 0) and (DT.Year = 2003) and (DT.Month = 4) and (DT.Day = 4) and (DT.Hour = 16) and (DT.Min = 13) and (DT.Sec = 11) and (Ms = 0),
          'T: 2003-04-04 16:13:11');
    DB.GetRecord(3);
    Check(Near(DB.GetFloatField(2), -1.0002), 'Y: -1.0002');
    DB.GetDateTimeField(3, DT, Ms);
    Check((DT.Year = 1970) and (DT.Month = 1) and (DT.Day = 1) and (DT.Hour = 0), 'T: 1970-01-01');
    DB.GetRecord(4);
    Check(Near(DB.GetFloatField(2), -858993.4592), 'Y: -858993.4592, the most negative in the file');
    DB.GetDateTimeField(2, DT, Ms);
    Check(DB.DBError = 1050, 'GetDateTimeField of a Y is refused');
    DB.Done;
    End;
  {varchar: the length is in the last byte}
  If OpenDB(DB, 'dbase_32') Then
    Begin
    DB.GetRecord(1);
    Check(DB.GetVarCharField(1) = 'Bad Meets Evil', 'V: ' + DB.GetVarCharField(1));
    Check(Length(DB.GetField(1)) = 250, 'GetField still gives the 250 raw bytes');
    DB.GetIntField(1);
    Check(DB.DBError = 1050, 'a V is not a number');
    DB.Done;
    End;
  {numbers with decimals in a dBase III table}
  If OpenDB(DB, 'dbase_03') Then
    Begin
    DB.GetRecord(1);
    Check(Near(DB.GetFloatField(11), 5.2), 'N 5,1: 5.2, got ' + DB.GetFieldText(11));
    Check(Near(DB.GetFloatField(24), 226625.0), 'N 12,3: 226625');
    Check(Near(DB.GetFloatField(28), 0.897088), 'N 16,6: 0.897088, got ' + DB.GetFieldText(28));
    Check(DB.GetIntField(20) = 2, 'GetIntField of a whole N');
    DB.GetIntField(11);
    Check(DB.DBError = 1060, 'GetIntField of 5.2 is refused: ' + Long2Str(DB.DBError));
    DB.GetNumField(11);
    Check(DB.DBError <> 0, 'GetNumField still gives only whole numbers');
    DB.Done;
    End;
  End;

{writing: on copies of the real tables}
Procedure TestFieldWrite;
  Var
    DB: DataBase;
    DT: DateTime;
    Ms: LongInt;
    S: String;

  Begin
  WriteLn('field types: writing');
  {a Visual FoxPro table with I, Y and nullable fields}
  If CopyFile(Dir + '/dbase_31.dbf', 'tfld_31.dbf') Then
    Begin
    DB.Init('tfld_31');
    DB.DBOpen;
    DB.GetRecord(1);
    DB.PutIntField(1, 12345);
    Check((DB.DBError = 0) and (DB.GetIntField(1) = 12345), 'PutIntField on an I');
    DB.PutFloatField(6, 123.4567);
    Check((DB.DBError = 0) and Near(DB.GetFloatField(6), 123.4567), 'PutFloatField on a Y');
    DB.PutFloatField(6, -0.0001);
    Check(Near(DB.GetFloatField(6), -0.0001), 'a Y of -0.0001: ' + DB.GetFieldText(6));
    DB.SetNullField(3, True);
    Check(DB.IsNullField(3) and (DB.GetFieldText(3) = ''), 'SetNullField, and a null field shows nothing');
    DB.SetNullField(1, True);
    Check(DB.DBError = 1050, 'a field that cannot be null refuses SetNullField: ' + Long2Str(DB.DBError));
    DB.PutIntField(4, 7);
    DB.SetNullField(4, True);
    DB.PutIntField(4, 8);
    Check(Not DB.IsNullField(4) and (DB.GetIntField(4) = 8), 'putting a value in clears the null bit');
    DB.PutIntField(7, 1);
    DB.PutFloatField(6, 1000000000000000.0);
    Check(DB.DBError = 1060, 'a Y that is too big is refused: ' + Long2Str(DB.DBError));
    DB.PutFloatField(1, 3000000000.0);
    Check(DB.DBError = 1060, 'an I that is too big is refused');
    DB.PutRecord(1);
    DB.ClearRecord;
    DB.PutIntField(1, 99);
    DB.PutFloatField(6, 5.5);
    DB.PutField(2, 'new product');
    DB.AppendRecord;
    Check(DB.DBError = 0, 'a record appended, error ' + Long2Str(DB.DBError));
    DB.Done;
    DB.Init('tfld_31');
    DB.DBOpenRead;
    DB.GetRecord(1);
    Check((DB.GetIntField(1) = 12345) and Near(DB.GetFloatField(6), -0.0001) and DB.IsNullField(3) and Not DB.IsNullField(4),
          'they are all there after closing and opening');
    DB.GetRecord(78);
    Check((DB.GetIntField(1) = 99) and Near(DB.GetFloatField(6), 5.5) and (DB.GetFieldText(2) = 'new product'), 'and the appended record');
    Check((DB.GetIntField(3) = 0) and (DB.GetIntField(4) = 0) and (DB.GetFieldText(1) = '99'), 'a cleared record has zero in its I fields, not blanks');
    DB.Done;
    End;
  {date and time and currency, in the table of types}
  If CopyFile(Dir + '/memo/types.dbf', 'tfld_t.dbf') Then
    Begin
    DB.Init('tfld_t');
    DB.DBOpen;
    DB.GetRecord(1);
    DT.Year := 2024;
    DT.Month := 2;
    DT.Day := 29;
    DT.Hour := 23;
    DT.Min := 59;
    DT.Sec := 58;
    DB.PutDateTimeField(3, DT, 999);
    Check(DB.DBError = 0, 'PutDateTimeField, error ' + Long2Str(DB.DBError));
    DB.GetDateTimeField(3, DT, Ms);
    Check((DT.Year = 2024) and (DT.Month = 2) and (DT.Day = 29) and (DT.Hour = 23) and (DT.Min = 59) and (DT.Sec = 58) and (Ms = 999),
          'a leap day, 23:59:58.999, comes back');
    Check(DB.GetFieldText(3) = '2024-02-29 23:59:58.999', 'as text: ' + DB.GetFieldText(3));
    DT.Month := 13;
    DB.PutDateTimeField(3, DT, 0);
    Check(DB.DBError = 1060, 'month 13 is refused');
    DT.Year := 0;
    DB.PutDateTimeField(3, DT, 0);
    DB.GetDateTimeField(3, DT, Ms);
    Check((DT.Year = 0) and (DB.GetFieldText(3) = ''), 'year 0 = an empty date and time');
    DB.PutFloatField(2, 858993.4591);
    Check(Near(DB.GetFloatField(2), 858993.4591), 'a large Y');
    DB.PutFloatField(2, -858993.4592);
    Check(Near(DB.GetFloatField(2), -858993.4592), 'and a large negative one');
    DB.Done;
    End;
  {a varchar: shorter than the field, as long as the field, too long}
  If CopyFile(Dir + '/dbase_32.dbf', 'tfld_32.dbf') Then
    Begin
    DB.Init('tfld_32');
    DB.DBOpen;
    DB.GetRecord(1);
    DB.PutVarCharField(1, 'x');
    Check((DB.DBError = 0) and (DB.GetVarCharField(1) = 'x'), 'a shorter text');
    S := '';
    While Length(S) < 250 Do
      S := S + Chr(65 + Length(S) Mod 26);
    DB.PutVarCharField(1, S);
    Check((DB.DBError = 0) and (DB.GetVarCharField(1) = S) and (Length(DB.GetVarCharField(1)) = 250), 'a text as long as the field');
    S := Copy(S, 1, 249);
    DB.PutVarCharField(1, S);
    Check(DB.GetVarCharField(1) = S, 'one byte shorter than the field');
    DB.PutVarCharField(1, S + 'XY');
    Check(DB.DBError = 1060, 'too long is refused');
    DB.PutVarCharField(1, '');
    Check((DB.DBError = 0) and (DB.GetVarCharField(1) = ''), 'an empty text');
    DB.PutRecord(1);
    DB.Done;
    DB.Init('tfld_32');
    DB.DBOpenRead;
    DB.GetRecord(1);
    Check(DB.GetVarCharField(1) = '', 'and it is kept');
    DB.Done;
    End;
  {numbers with decimals in a table made here}
  DB.Init('tfld_n');
  DB.AddField('A', 'N', 10, 2);
  DB.AddField('B', 'N', 6, 0);
  DB.AddField('C', 'N', 8, 4);
  DB.DBCreate;
  DB.ClearRecord;
  DB.PutFloatField(1, -12.5);
  DB.PutFloatField(2, 999999);
  DB.PutFloatField(3, 3.14159);
  Check(DB.DBError = 0, 'PutFloatField on N fields, error ' + Long2Str(DB.DBError));
  DB.PutFloatField(2, 1000000);
  Check(DB.DBError = 1060, 'a number too wide for the field is refused');
  DB.AppendRecord;
  DB.ClearRecord;
  DB.PutIntField(1, 42);
  DB.AppendRecord;
  DB.GetRecord(1);
  Check((DB.GetField(1) = '    -12.50') and (DB.GetField(2) = '999999') and (DB.GetField(3) = '  3.1416'),
        'right justified with the decimals of the field: [' + DB.GetField(1) + '][' + DB.GetField(2) + '][' + DB.GetField(3) + ']');
  DB.GetRecord(2);
  Check(DB.GetField(1) = '     42.00', 'PutIntField into an N with decimals: [' + DB.GetField(1) + ']');
  Check(DB.GetFieldText(2) = '0', 'a blank N reads as 0: ' + DB.GetFieldText(2));
  DB.Done;
  DB.Init('tfld_n');
  DB.DBOpenRead;
  DB.GetRecord(1);
  Check(Near(DB.GetFloatField(1), -12.5) and Near(DB.GetFloatField(3), 3.1416) and (DB.GetIntField(2) = 999999), 'read back');
  DB.GetRecord(2);
  Check(Near(DB.GetFloatField(1), 42) and Near(DB.GetFloatField(2), 0), 'and the second record, with a blank number as 0');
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
  TestFieldTypes;
  TestFieldWrite;
  WriteLn(Passed, ' passed, ', Failed, ' failed');
  If Failed > 0 Then
    Halt(1);
End.
