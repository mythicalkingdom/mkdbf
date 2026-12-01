{ SPDX-License-Identifier: GPL-3.0-or-later }
Program DumpDBF;
{$I MKB.Def}

{ DumpDBF - print the header, field list and first records of a DBF file
  using the MKDBF unit.

  Usage: dumpdbf <file[.dbf]> [maxrecords]    (default 3 records)

  The file is opened with DBOpenRead, so it is never modified (it can
  even be on read-only media).
  Exit code: 0 = opened and read ok, 1 = usage, 2 = open or read error. }

Uses Dos, MKDBF, MKString;

Var
  DB: DataBase;
  Name: String;
  i, r, Max, Err: LongInt;
  Code: Word;
  n: Word;

Begin
  If ParamCount < 1 Then
    Begin
    WriteLn('Usage: dumpdbf <file[.dbf]> [maxrecords]');
    Halt(1);
    End;
  Name := ParamStr(1);
  n := Length(Name);
  If (n > 4) and (Name[n - 3] = '.') and (Upper(Copy(Name, n - 2, 3)) = 'DBF') Then
    Name := Copy(Name, 1, n - 4);       {MKDBF adds the extension itself}
  Max := 3;
  If ParamCount > 1 Then
    Begin
    Val(ParamStr(2), Max, Code);
    If Code <> 0 Then
      Max := 3;
    End;

  DB.Init(Name);
  DB.DBOpenRead;
  If DB.DBError <> 0 Then
    Begin
    WriteLn(Name, ': open failed, error ', DB.DBError);
    DB.Done;
    Halt(2);
    End;

  Err := 0;
  With DB.DB^ Do
    Begin
    WriteLn('File      : ', Name);
    WriteLn('Version   : $', HexByte(DBHdr.Version),
            '   Updated: ', 1900 + DBHdr.UpYear, '-', DBHdr.UpMonth, '-', DBHdr.UpDay);
    WriteLn('Layout    : ', DB.DialectName);
    If DB.IsLevel7 Then
      WriteLn('Format    : dBase for Windows / Level 7 (48 byte field descriptors)');
    WriteLn('Records   : ', DBHdr.NumRecs, '   Record length: ', DBHdr.RecLgth,
            '   Header length: ', DBHdr.HdrLgth);
    WriteLn('Fields    : ', NumFields);
    For i := 1 to NumFields Do
      Begin
      Write('  ', PadLeft(Long2Str(i), ' ', 3), ' ', PadRight(DB.FieldName(i), ' ', 12));
      WriteLn(' ', DBFields[i].FldType, ' ', PadLeft(Long2Str(DBFields[i].Lgth), ' ', 4),
              ',', DBFields[i].Decimals);
      End;
    End;

  If Max > DB.NumberOfRecords Then
    Max := DB.NumberOfRecords;
  For r := 1 to Max Do
    Begin
    DB.GetRecord(r);
    If DB.DBError <> 0 Then
      Begin
      WriteLn('record ', r, ': read failed, error ', DB.DBError);
      Err := 2;
      Break;
      End;
    Write('Record ', r);
    If DB.IsCurrRecDeleted Then
      Write(' (deleted)');
    WriteLn(':');
    For i := 1 to DB.DB^.NumFields Do
      If DB.DB^.DBFields[i].FldType = '+' Then
        WriteLn('  ', DB.FieldName(i), ' = ', DB.GetAutoIncField(i))
      Else
        WriteLn('  ', DB.FieldName(i), ' = [', StripTrail(DB.GetField(i), ' '), ']');
    End;
  DB.Done;
  Halt(Err);
End.
