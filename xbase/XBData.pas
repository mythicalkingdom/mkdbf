{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit XBData;
{$MODE OBJFPC}{$H+}

{ XBData - work areas of the xBase interpreter: a table (MKDBF), its open indexes (MKIdx*), the record
  pointer with BOF / EOF / FOUND, and conversion between field bytes and values.

  Movement here is unfiltered; SET DELETED and SET FILTER are applied by the interpreter, which calls
  GoRec, GoTopRaw, GoBottomRaw and SkipRaw. }

Interface

Uses SysUtils, Classes, Dos, MKDBF, MKIdxAbs, MKIdxOpn, XBVal;

Type
  PDataBase = ^DataBase;

  TOrder = Record
    Ix: AbsIdxPtr;
    Tag: Word;
    Name: String;
    End;

  TArea = Class
    DB: PDataBase;
    Used: Boolean;
    Num: Integer;                    { its number, 1 to 250 }
    Alias: String;
    FileName: String;
    RecNo: LongInt;
    Eof, Bof, Found: Boolean;
    Orders: Array of TOrder;
    Files: Array of AbsIdxPtr;       { the index files, to close them }
    Ord: Integer;                    { 0 = natural order, else the controlling order }
    Synced: Boolean;                 { the index position is that of RecNo }
    FilterText: String;
    FieldNames: TStringList;
    LocateFor, LocateWhile: TObject; { for CONTINUE, owned by the interpreter }
    LocateText: String;
    Constructor Create;
    Destructor Destroy; Override;
    Function Open(Const Nm, AliasNm: String; Shared, ReadOnly: Boolean): String;   { '' or the error }
    Procedure Close;
    Function RecCount: LongInt;
    Function FieldCount: Integer;
    Function FieldIndex(Const Nm: String): Integer;           { 1 based, 0 if none }
    Function FieldNameOf(i: Integer): String;
    Function FieldType(i: Integer): Char;
    Function FieldLen(i: Integer): Integer;
    Function FieldDec(i: Integer): Integer;
    Function GetFieldVal(i: Integer): TXVal;
    Procedure PutFieldVal(i: Integer; Const V: TXVal);
    Procedure GoRec(N: LongInt);
    Procedure GoTopRaw;
    Procedure GoBottomRaw;
    Procedure SkipRaw(N: LongInt);
    Function SeekVal(Const V: TXVal; SoftSeek: Boolean): Boolean;
    Function AddIndexFile(Const Nm: String): String;          { opens an index file, adds its tags as orders }
    Procedure ClearIndexes;
    Procedure SetOrder(N: Integer);
    Function OrderCount: Integer;
    Function CurrentKeyExpr: String;
    Procedure RefreshRecord;                                  { read RecNo again }
    Procedure ReadBlank;
    Function MemoText(i: Integer): AnsiString;
    Private
    Procedure SyncIndex;
    Procedure BuildFieldMap;
    End;

Implementation

Uses MKExpr, MKFile;

Constructor TArea.Create;
  Begin
  Inherited Create;
  DB := Nil;
  Used := False;
  FieldNames := TStringList.Create;
  FieldNames.Sorted := True;
  FieldNames.Duplicates := dupIgnore;
  FieldNames.CaseSensitive := True;
  End;

Destructor TArea.Destroy;
  Begin
  Close;
  FieldNames.Free;
  Inherited Destroy;
  End;

Procedure TArea.BuildFieldMap;
  Var
    i: Integer;

  Begin
  FieldNames.Clear;
  For i := 1 to DB^.DB^.NumFields Do
    FieldNames.AddObject(UpperS(FieldNameOf(i)), TObject(PtrInt(i)));
  End;

Function TArea.Open(Const Nm, AliasNm: String; Shared, ReadOnly: Boolean): String;
  Var
    Base: String;
    Try1: String;

  Begin
  Result := '';
  Base := Nm;
  If (Length(Base) > 4) and (UpperCase(Copy(Base, Length(Base) - 3, 4)) = '.DBF') Then
    Base := Copy(Base, 1, Length(Base) - 4);
  Try1 := DataFileName(Base, 'DBF', False);
  If Not mfFileExists(Try1) Then
    Begin
    Result := 'File does not exist: ' + Nm;
    Exit;
    End;
  New(DB);
  DB^.Init(Base);
  If ReadOnly Then
    DB^.DBOpenRead
  Else
    DB^.DBOpen;
  If DB^.DBError <> 0 Then
    Begin
    Result := 'Cannot open ' + Nm + ' (error ' + IntToStr(DB^.DBError) + ')';
    Dispose(DB);
    DB := Nil;
    Exit;
    End;
  Used := True;
  FileName := Base;
  Alias := UpperS(AliasNm);
  BuildFieldMap;
  Ord := 0;
  SetLength(Orders, 0);
  SetLength(Files, 0);
  FilterText := '';
  Found := False;
  If DB^.HasProductionIndex Then
    AddIndexFile(Base);
  Ord := 0;
  RefreshRecord;
  GoTopRaw;
  End;

Procedure TArea.ClearIndexes;
  Var
    i: Integer;

  Begin
  For i := 0 to High(Files) Do
    If Files[i] <> Nil Then
      CloseIdxFile(Files[i]);
  SetLength(Files, 0);
  SetLength(Orders, 0);
  Ord := 0;
  Synced := False;
  End;

Procedure TArea.Close;
  Begin
  If Not Used Then
    Exit;
  ClearIndexes;
  DB^.Done;
  Dispose(DB);
  DB := Nil;
  Used := False;
  Alias := '';
  FieldNames.Clear;
  End;

Function TArea.RecCount: LongInt;
  Begin
  If Used Then
    Result := DB^.NumberOfRecords
  Else
    Result := 0;
  End;

Function TArea.FieldCount: Integer;
  Begin
  If Used Then Result := DB^.DB^.NumFields Else Result := 0;
  End;

Function TArea.FieldIndex(Const Nm: String): Integer;
  Var
    k: Integer;

  Begin
  Result := 0;
  If Not Used Then
    Exit;
  k := FieldNames.IndexOf(Nm);
  If k >= 0 Then
    Result := PtrInt(FieldNames.Objects[k]);
  End;

Function TArea.FieldNameOf(i: Integer): String;
  Begin
  Result := DB^.FieldName(i);
  End;

Function TArea.FieldType(i: Integer): Char;
  Begin
  Result := DB^.DB^.DBFields[i].FldType;
  End;

Function TArea.FieldLen(i: Integer): Integer;
  Begin
  Result := DB^.DB^.DBFields[i].Lgth;
  End;

Function TArea.FieldDec(i: Integer): Integer;
  Begin
  Result := DB^.DB^.DBFields[i].Decimals;
  End;

Function TArea.MemoText(i: Integer): AnsiString;
  Var
    L: LongInt;
    Buf: Pointer;

  Begin
  Result := '';
  If Not DB^.MemoFileOpen Then
    Exit;
  L := DB^.GetMemoLength(i);
  If L <= 0 Then
    Exit;
  GetMem(Buf, L + 1);
  Try
    L := DB^.GetMemoData(i, Buf^, L);
    SetLength(Result, L);
    If L > 0 Then
      Move(Buf^, Result[1], L);
  Finally
    FreeMem(Buf);
  End;
  End;

Function TArea.GetFieldVal(i: Integer): TXVal;
  Var
    T: Char;
    S: String;
    DT: DateTime;
    Ms: LongInt;

  Begin
  T := FieldType(i);
  Case T Of
    'C', 'V':
      Begin
      If T = 'V' Then
        Result := VChar(DB^.GetVarCharField(i))
      Else
        Result := VChar(DB^.GetField(i));
      End;
    'N', 'F':
      Result := VNumW(DB^.GetFloatField(i), FieldLen(i), FieldDec(i));
    'I', '+':
      Result := VNumW(DB^.GetFloatField(i), FieldLen(i) + 6, 0);
    'Y', 'B', 'O':
      If (T = 'B') and (FieldLen(i) <> 8) Then
        Result := VChar(MemoText(i))
      Else
        Result := VNumW(DB^.GetFloatField(i), 0, 4);
    'D': Result := VDate(YMDToDate(DB^.GetField(i)));
    'T', '@':
      Begin
      DB^.GetDateTimeField(i, DT, Ms);
      Result := VDate(CivilToJD(DT.Year, DT.Month, DT.Day));
      End;
    'L': Result := VLogic(DB^.GetBooleanField(i));
    'M', 'G', 'P': Result := VChar(MemoText(i));
  Else
    Begin
    S := DB^.GetFieldText(i);
    Result := VChar(S);
    End;
  End;
  End;

Procedure TArea.PutFieldVal(i: Integer; Const V: TXVal);
  Var
    T: Char;
    Y, M, D: Integer;
    DT: DateTime;
    S: String;
    MS: AnsiString;

  Begin
  T := FieldType(i);
  Case T Of
    'C':
      Begin
      If V.Kind <> xkChar Then
        Raise Exception.Create('Data type mismatch assigning to ' + FieldNameOf(i));
      DB^.PutField(i, V.S);
      End;
    'V':
      Begin
      If V.Kind <> xkChar Then
        Raise Exception.Create('Data type mismatch assigning to ' + FieldNameOf(i));
      DB^.PutVarCharField(i, V.S);
      End;
    'N', 'F':
      Begin
      If V.Kind <> xkNum Then
        Raise Exception.Create('Data type mismatch assigning to ' + FieldNameOf(i));
      S := NumToText(V.N, FieldLen(i), FieldDec(i));
      If Pos('*', S) > 0 Then
        Raise Exception.Create('Numeric overflow assigning to ' + FieldNameOf(i));
      DB^.PutField(i, S);
      End;
    'I', '+':
      Begin
      If V.Kind <> xkNum Then
        Raise Exception.Create('Data type mismatch assigning to ' + FieldNameOf(i));
      DB^.PutIntField(i, Round(V.N));
      End;
    'Y', 'B', 'O':
      Begin
      If V.Kind <> xkNum Then
        Raise Exception.Create('Data type mismatch assigning to ' + FieldNameOf(i));
      DB^.PutFloatField(i, V.N);
      End;
    'D':
      Begin
      If V.Kind <> xkDate Then
        Raise Exception.Create('Data type mismatch assigning to ' + FieldNameOf(i));
      DB^.PutField(i, DateToYMD(Round(V.N)));
      End;
    'T', '@':
      Begin
      If V.Kind <> xkDate Then
        Raise Exception.Create('Data type mismatch assigning to ' + FieldNameOf(i));
      JDToCivil(Round(V.N), Y, M, D);
      DT.Year := Y; DT.Month := M; DT.Day := D; DT.Hour := 0; DT.Min := 0; DT.Sec := 0;
      DB^.PutDateTimeField(i, DT, 0);
      End;
    'L':
      Begin
      If V.Kind <> xkLogic Then
        Raise Exception.Create('Data type mismatch assigning to ' + FieldNameOf(i));
      If V.B Then DB^.PutLogicField(i, 'T') Else DB^.PutLogicField(i, 'F');
      End;
    'M', 'G', 'P':
      Begin
      If V.Kind <> xkChar Then
        Raise Exception.Create('Data type mismatch assigning to ' + FieldNameOf(i));
      If V.S = '' Then
        DB^.ClearMemo(i)
      Else
        Begin
        MS := V.S;
        DB^.PutMemoData(i, MS[1], Length(MS));
        End;
      End;
  Else
    Raise Exception.Create('Cannot assign to field type ' + T);
  End;
  End;

Procedure TArea.ReadBlank;
  Begin
  DB^.ClearRecord;
  End;

Procedure TArea.RefreshRecord;
  Begin
  If (RecNo >= 1) and (RecNo <= RecCount) Then
    DB^.GetRecord(RecNo)
  Else
    ReadBlank;
  End;

Procedure TArea.GoRec(N: LongInt);
  Begin
  Bof := False;
  Eof := False;
  Synced := False;
  If (N < 1) or (N > RecCount) Then
    Begin
    RecNo := RecCount + 1;
    Eof := True;
    ReadBlank;
    End
  Else
    Begin
    RecNo := N;
    DB^.GetRecord(N);
    End;
  End;

Procedure TArea.GoTopRaw;
  Var
    Ix: AbsIdxPtr;

  Begin
  If Ord = 0 Then
    Begin
    GoRec(1);
    If RecCount = 0 Then
      Bof := True;
    Exit;
    End;
  Ix := Orders[Ord - 1].Ix;
  Ix^.SelectTag(Orders[Ord - 1].Tag);
  Ix^.SeekFirst;
  If Ix^.IdxError <> 0 Then
    Begin
    GoRec(0);
    Bof := True;
    Exit;
    End;
  GoRec(Ix^.GetCurrRecord);
  Synced := True;
  End;

Procedure TArea.GoBottomRaw;
  Var
    Ix: AbsIdxPtr;

  Begin
  If Ord = 0 Then
    Begin
    If RecCount = 0 Then
      GoRec(0)
    Else
      GoRec(RecCount);
    Exit;
    End;
  Ix := Orders[Ord - 1].Ix;
  Ix^.SelectTag(Orders[Ord - 1].Tag);
  Ix^.SeekLast;
  If Ix^.IdxError <> 0 Then
    Begin
    GoRec(0);
    Exit;
    End;
  GoRec(Ix^.GetCurrRecord);
  Synced := True;
  End;

{ put the index cursor on the key of the record we are on }
Procedure TArea.SyncIndex;
  Var
    Ix: AbsIdxPtr;
    Key: Array[0..255] of Byte;
    KL: Word;
    Err: Word;
    Rec: LongInt;
    Exact: Boolean;
    S: String;
    Tries: Integer;
    V: ExprVal;

  Begin
  If (Ord = 0) or Synced Then
    Exit;
  Ix := Orders[Ord - 1].Ix;
  Ix^.SelectTag(Orders[Ord - 1].Tag);
  Synced := False;
  If Not Eof Then
    Begin
    KL := Ix^.GetKeyLength;
    If Ix^.GetKeyType in ['N', 'D', 'F'] Then
      Begin
      Err := EvalExpr(DB^, Ix^.GetKeyExpr, V);
      If Err = 0 Then
        Begin
        If V.Kind = 'D' Then
          Ix^.FindNumKey(YMDToDate(V.S), Rec, Exact)
        Else
          Ix^.FindNumKey(V.N, Rec, Exact);
        End;
      End
    Else
      Begin
      FillChar(Key, SizeOf(Key), 32);
      Err := EvalKey(DB^, Ix^.GetKeyExpr, KL, Key);
      If Err = 0 Then
        Begin
        SetLength(S, KL);
        Move(Key, S[1], KL);
        Ix^.FindKey(S, Rec, Exact);
        End;
      End;
    If Err = 0 Then
      Begin
      Tries := 0;
      While (Ix^.IdxError = 0) and (Ix^.GetCurrRecord <> RecNo) and (Tries < 1000000) Do
        Begin
        Ix^.SeekNext;
        Inc(Tries);
        End;
      If (Ix^.IdxError = 0) and (Ix^.GetCurrRecord = RecNo) Then
        Begin
        Synced := True;
        Exit;
        End;
      End;
    { not found by key: walk from the start }
    Ix^.SeekFirst;
    While (Ix^.IdxError = 0) and (Ix^.GetCurrRecord <> RecNo) Do
      Ix^.SeekNext;
    Synced := (Ix^.IdxError = 0);
    End;
  End;

Procedure TArea.SkipRaw(N: LongInt);
  Var
    Ix: AbsIdxPtr;
    i: LongInt;

  Begin
  If N = 0 Then
    Exit;
  If Ord = 0 Then
    Begin
    If N > 0 Then
      Begin
      If Eof Then
        Exit;
      If RecNo + N > RecCount Then
        GoRec(0)
      Else
        GoRec(RecNo + N);
      End
    Else
      Begin
      If Eof Then
        Begin
        If RecCount = 0 Then Exit;
        GoRec(RecCount);
        Inc(N);
        End;
      If RecNo + N < 1 Then
        Begin
        GoRec(1);
        Bof := True;
        End
      Else
        GoRec(RecNo + N);
      End;
    Exit;
    End;
  Ix := Orders[Ord - 1].Ix;
  If Eof Then
    Begin
    If N > 0 Then
      Exit;
    GoBottomRaw;
    If Eof Then
      Exit;
    Inc(N);
    End;
  SyncIndex;
  Ix^.SelectTag(Orders[Ord - 1].Tag);
  If N > 0 Then
    Begin
    For i := 1 to N Do
      Begin
      Ix^.SeekNext;
      If Ix^.IdxError <> 0 Then
        Begin
        GoRec(0);
        Exit;
        End;
      End;
    End
  Else
    Begin
    For i := 1 to -N Do
      Begin
      Ix^.SeekPrior;
      If Ix^.IdxError <> 0 Then
        Begin
        GoTopRaw;
        Bof := True;
        Exit;
        End;
      End;
    End;
  i := Ix^.GetCurrRecord;
  GoRec(i);
  Synced := True;
  End;

Function TArea.SeekVal(Const V: TXVal; SoftSeek: Boolean): Boolean;
  Var
    Ix: AbsIdxPtr;
    Rec: LongInt;
    Exact: Boolean;
    S, K: String;
    KL: Word;

  Begin
  Result := False;
  Found := False;
  If (Ord = 0) Then
    Raise Exception.Create('Workarea not indexed');
  Ix := Orders[Ord - 1].Ix;
  Ix^.SelectTag(Orders[Ord - 1].Tag);
  KL := Ix^.GetKeyLength;
  Case V.Kind Of
    xkNum, xkDate: Ix^.FindNumKey(V.N, Rec, Exact);
    xkChar:
      Begin
      S := Copy(V.S, 1, KL);
      Ix^.FindKey(S, Rec, Exact);
      End;
    xkLogic:
      Begin
      If V.B Then S := 'T' Else S := 'F';
      Ix^.FindKey(S, Rec, Exact);
      End;
  Else
    Raise Exception.Create('Seek value type');
  End;
  If Ix^.IdxError <> 0 Then
    Begin
    GoRec(0);
    Exit;
    End;
  Rec := Ix^.GetCurrRecord;
  GoRec(Rec);
  Synced := True;
  { found when the key at the position starts with the value (exact when SET EXACT is on) }
  If V.Kind = xkChar Then
    Begin
    K := Ix^.GetCurrKeyStr;
    If XSet.Exact Then
      Found := RTrimS(K) = RTrimS(V.S)
    Else
      Found := (V.S = '') or (Copy(K, 1, Length(V.S)) = V.S);
    End
  Else
    Found := Exact;
  Result := Found;
  If (Not Found) and (Not SoftSeek) Then
    GoRec(0);
  End;

Function TArea.AddIndexFile(Const Nm: String): String;
  Var
    Ix: AbsIdxPtr;
    n, t: Integer;
    O: TOrder;

  Begin
  Result := '';
  If Not OpenIdxFile(Ix, Nm, False) Then
    Begin
    Result := 'Index file does not exist or is not valid: ' + Nm;
    Exit;
    End;
  SetLength(Files, Length(Files) + 1);
  Files[High(Files)] := Ix;
  n := Ix^.GetNumTags;
  For t := 1 to n Do
    Begin
    O.Ix := Ix;
    O.Tag := t;
    O.Name := Ix^.GetTagName(t);
    If O.Name = '' Then
      O.Name := UpperCase(ExtractFileName(Nm));
    SetLength(Orders, Length(Orders) + 1);
    Orders[High(Orders)] := O;
    End;
  If Ord = 0 Then
    Ord := 1;
  Synced := False;
  End;

Procedure TArea.SetOrder(N: Integer);
  Begin
  If (N < 0) or (N > Length(Orders)) Then
    Raise Exception.Create('Order number out of range');
  Ord := N;
  Synced := False;
  End;

Function TArea.OrderCount: Integer;
  Begin
  Result := Length(Orders);
  End;

Function TArea.CurrentKeyExpr: String;
  Begin
  Result := '';
  If Ord > 0 Then
    Begin
    Orders[Ord - 1].Ix^.SelectTag(Orders[Ord - 1].Tag);
    Result := Orders[Ord - 1].Ix^.GetKeyExpr;
    End;
  End;

End.
