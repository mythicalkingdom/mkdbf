{ xbcmds2.inc - ExecStmt and the commands.  Part of XBRun. }

Procedure TXInterp.ExecStmt(S: TXStmt);
  Var
    i, k: Integer;
    V: TXVal;
    Txt: AnsiString;
    Args: Array of TXVal;
    P: TXProc;
    Nm: String;

  Begin
  Case S.Kind Of
    skAssign: DoAssign(S);
    skStore:
      Begin
      V := EvalN(S.E[0]);
      For i := 0 to High(S.Names) Do
        Begin
        Nm := S.Names[i];
        k := Pos('->', Nm);
        If k > 0 Then
          Begin
          S.TargetAlias := Copy(Nm, 1, k - 1);
          S.TargetName := Copy(Nm, k + 2, 100);
          Begin
            { alias->field or m->var }
            If (S.TargetAlias = 'M') or (S.TargetAlias = 'MEMVAR') Then
              SetVar(S.TargetName, V)
            Else
              Begin
              If (Cur.Used) and (S.TargetAlias = 'FIELD') Then
                StoreField(Cur, Cur.FieldIndex(S.TargetName), V)
              Else
                If AreaFor(S.TargetAlias) <> Nil Then
                  StoreField(AreaFor(S.TargetAlias), AreaFor(S.TargetAlias).FieldIndex(S.TargetName), V);
              End;
          End;
          End
        Else
          SetVar(Nm, V);
        End;
      End;
    skPrint:
      Begin
      Txt := '';
      For i := 0 to High(S.E) Do
        Begin
        If i > 0 Then
          Txt := Txt + ' ';
        Txt := Txt + ValToText(EvalN(S.E[i]));
        End;
      If S.Opts <> 'NONL' Then
        NewLine;                                   { after the values are worked out: they may print too }
      PutText(Txt);
      End;
    skDecl:
      Begin
      If (S.Cmd = 'MEMVAR') or (S.Cmd = 'FIELD') Then
        Exit;
      If (S.Cmd = 'STATIC') and (CurProc <> Nil) Then
        Begin
        { the first time round the value is made, after that it is the one kept from the last call }
        If CurProc.Statics = Nil Then
          CurProc.Statics := TXStatics.Create;
        For i := 0 to High(S.Names) Do
          Begin
          k := CurProc.Statics.IndexOf(S.Names[i]);
          If k < 0 Then
            Begin
            If (i <= High(S.E2)) and (S.E2[i] <> Nil) Then
              V := DimArray(S.E2[i])
            Else
              If S.E[i] <> Nil Then
                V := EvalN(S.E[i])
              Else
                V := VNil;
            k := CurProc.Statics.Names.Add(UpperCase(S.Names[i]));
            SetLength(CurProc.Statics.Vals, k + 1);
            CurProc.Statics.Vals[k] := V;
            End;
          End;
        Exit;
        End;
      For i := 0 to High(S.Names) Do
        Begin
        If (i <= High(S.E2)) and (S.E2[i] <> Nil) Then
          V := DimArray(S.E2[i])
        Else
        If S.E[i] <> Nil Then
          V := EvalN(S.E[i])
        Else
          If S.Cmd = 'PUBLIC' Then
            V := VLogic(False)
          Else
            V := VNil;
        NextLocal := S.Cmd = 'LOCAL';
        Declare(S.Names[i], V, S.Cmd = 'PUBLIC');
        End;
      End;
    skParams:
      Begin
      For i := 0 to High(S.Names) Do
        If i <= High(FrameArgs) Then
          Declare(S.Names[i], FrameArgs[i], False)
        Else
          Declare(S.Names[i], VNil, False);
      End;
    skCallExpr: EvalN(S.E[0]);
    skDoProc:
      Begin
      Nm := S.TargetName;
      If (Nm <> '') and (Nm[1] = '&') Then
        Begin
        If Not GetVar(Copy(Nm, 2, 100), V) or (V.Kind <> xkChar) Then
          XError('macro variable is not character', 1);
        Nm := Trim(V.S);
        End;
      P := FindProc(Nm);
      If P = Nil Then
        P := TryLoadProc(Nm);
      If P = Nil Then
        XError('Procedure not found: ' + Nm, 1001);
      SetLength(Args, Length(S.E));
      For i := 0 to High(S.E) Do
        Args[i] := EvalN(S.E[i]);
      RunProc(P, Args);
      For i := 0 to High(S.E) Do
        If (i <= High(S.Texts)) and (S.Texts[i] = 'R') and (S.E[i].Kind = nkName) and (i <= High(RefOut)) Then
          SetVar(S.E[i].Name, RefOut[i]);
      End;
    skCmd: ExecCmd(S);
  End;
  End;

{ the area an IN clause names, else the current one }
Function InArea(I: TXInterp; S: TXStmt): TArea;
  Var
    V: TXVal;

  Begin
  If S.InE = Nil Then
    Result := I.Cur
  Else
    Begin
    V := I.EvalN(S.InE);
    If V.Kind = xkNum Then
      Result := I.AreaFor(IntToStr(Round(V.N)))
    Else
      Result := I.AreaFor(V.S);
    If Result = Nil Then
      XError('Alias does not exist', 1002);
    End;
  End;

Function NeedUsed(A: TArea): TArea;
  Begin
  If Not A.Used Then
    XError('No table is open in this work area', 1006);
  Result := A;
  End;

Function BaseNameOf(Const F: String): String;
  Var
    N: String;

  Begin
  N := ExtractFileName(F);
  If (Length(N) > 4) and (UpperCase(Copy(N, Length(N) - 3, 4)) = '.DBF') Then
    N := Copy(N, 1, Length(N) - 4);
  Result := UpperCase(N);
  End;

Function TypeName(T: Char): String;
  Begin
  Case T Of
    'C': Result := 'Character';
    'N': Result := 'Numeric';
    'F': Result := 'Float';
    'D': Result := 'Date';
    'L': Result := 'Logical';
    'M': Result := 'Memo';
  Else
    Result := T;
  End;
  End;

Procedure TXInterp.ExecCmd(S: TXStmt);
  Var
    A, A2: TArea;
    V, V2: TXVal;
    i, k, n: Integer;
    It: TIter;
    Txt, F: String;
    Err: String;
    Num: LongInt;
    Saved: Integer;
    Fmt: IdxFormatType;
    Ix: AbsIdxPtr;
    Cnt: LongInt;
    Sums: Array of Double;
    SumDec: Array of Integer;
    Line: String;
    Hdr: String;
    Ok: Boolean;
    FldList: Array of Integer;
    Sv: TXVal;
    OldK, NewK: Array of TKeyInfo;

  Function FileArg(N: TXNode): String;
    Begin
    Result := EvalStr(N);
    End;

  Begin
  If S.Cmd = 'USE' Then
    Begin
    If S.InE <> Nil Then
      A := InArea(Self, S)
    Else
      Begin
      If ' NEW ' = Copy(S.Opts, 1, 5) Then ;
      A := Cur;
      If Pos(' NEW ', S.Opts) > 0 Then
        Begin
        A := AreaFor('0');
        If A = Nil Then
          XError('Too many work areas open', 1);
        CurArea := A.Num;
        End;
      End;
    If A.Used Then
      Begin
      A.Close;
      FreeAndNil(FilterNodes[A.Num]);
      End;
    If Length(S.E) = 0 Then
      Exit;
    F := FileArg(S.E[0]);
    Txt := S.ToName;
    If Txt = '' Then
      Txt := BaseNameOf(F);
    If (DefaultDir <> '') and (ExtractFilePath(F) = '') Then
      F := IncludeTrailingPathDelimiter(DefaultDir) + F;
    Err := A.Open(F, Txt, Pos(' EXCLUSIVE ', S.Opts) = 0, Pos(' NOUPDATE ', S.Opts) > 0);
    If Err <> '' Then
      XError(Err, 1);
    CurArea := A.Num;
    For i := 0 to High(S.E2) Do
      Begin
      F := FileArg(S.E2[i]);
      If (DefaultDir <> '') and (ExtractFilePath(F) = '') Then
        F := IncludeTrailingPathDelimiter(DefaultDir) + F;
      Err := A.AddIndexFile(F);
      If Err <> '' Then
        XError(Err, 1);
      End;
    If Length(S.E2) > 0 Then
      Begin
      A.SetOrder(1);
      GoTopF(Self, A);
      End;
    Exit;
    End;
  If S.Cmd = 'SELECT' Then
    Begin
    If Length(S.Names) > 0 Then
      A := AreaFor(S.Names[0])
    Else
      Begin
      V := EvalN(S.E[0]);
      If V.Kind = xkNum Then
        A := AreaFor(IntToStr(Round(V.N)))
      Else
        A := AreaFor(V.S);
      End;
    If A = Nil Then
      XError('Alias does not exist', 1002);
    CurArea := A.Num;
    Exit;
    End;
  If S.Cmd = 'GO' Then
    Begin
    A := NeedUsed(InArea(Self, S));
    If Pos(' TOP ', S.Opts) > 0 Then
      GoTopF(Self, A)
    Else
      If Pos(' BOTTOM ', S.Opts) > 0 Then
        GoBottomF(Self, A)
      Else
        Begin
        V := EvalN(S.E[0]);
        If V.Kind <> xkNum Then
          XError('GO needs a record number', 1066);
        A.GoRec(Round(V.N));
        End;
    Exit;
    End;
  If S.Cmd = 'SKIP' Then
    Begin
    A := NeedUsed(InArea(Self, S));
    n := 1;
    If Length(S.E) > 0 Then
      Begin
      V := EvalN(S.E[0]);
      n := Round(V.N);
      End;
    SkipF(Self, A, n);
    Exit;
    End;
  If S.Cmd = 'COPY' Then
    Begin
    If Pos(' FILE ', S.Opts) > 0 Then CopyFile_(S) Else CopyTo(S);
    Exit;
    End;
  If S.Cmd = 'SORT' Then
    Begin
    SortTo(S);
    Exit;
    End;
  If S.Cmd = 'TOTAL' Then
    Begin
    TotalTo(S);
    Exit;
    End;
  If (S.Cmd = 'APPEND') and (Pos(' FROM ', S.Opts) > 0) Then
    Begin
    AppendFromFile(S);
    Exit;
    End;
  If S.Cmd = 'APPEND' Then
    Begin
    A := NeedUsed(InArea(Self, S));
    If Pos(' BLANK ', S.Opts) = 0 Then
      XError('APPEND without BLANK needs the full screen editor (not available)', 1);
    A.ReadBlank;
    A.DB^.AppendRecord;
    If A.DB^.DBError <> 0 Then
      XError('APPEND failed (error ' + IntToStr(A.DB^.DBError) + ')', 1);
    A.GoRec(A.RecCount);
    If Length(A.Orders) > 0 Then
      Begin
      SetLength(OldK, Length(A.Orders));
      SetLength(NewK, Length(A.Orders));
      ComputeKeys(A, NewK);
      UpdateIndexes(A, OldK, NewK, False);
      End;
    Exit;
    End;
  If S.Cmd = 'REPLACE' Then
    Begin
    A := NeedUsed(Cur);
    SetLength(FldList, Length(S.Names));
    For i := 0 to High(S.Names) Do
      Begin
      Txt := S.Names[i];
      k := Pos('->', Txt);
      If k > 0 Then
        Begin
        A2 := AreaFor(Copy(Txt, 1, k - 1));
        If A2 = Nil Then
          XError('Alias does not exist', 1002);
        FldList[i] := A2.FieldIndex(Copy(Txt, k + 2, 100));
        End
      Else
        FldList[i] := A.FieldIndex(Txt);
      If FldList[i] = 0 Then
        XError('Variable does not exist: ' + Txt, 1003);
      End;
    IterStart(Self, S, A, False, It);
    While IterNext(Self, S, A, It) Do
      For i := 0 to High(S.Names) Do
        Begin
        V := EvalN(S.E2[i]);
        Txt := S.Names[i];
        k := Pos('->', Txt);
        If k > 0 Then
          StoreField(AreaFor(Copy(Txt, 1, k - 1)), FldList[i], V)
        Else
          StoreField(A, FldList[i], V);
        End;
    Exit;
    End;
  If (S.Cmd = 'DELETE') or (S.Cmd = 'RECALL') Then
    Begin
    A := NeedUsed(Cur);
    IterStart(Self, S, A, False, It);
    While IterNext(Self, S, A, It) Do
      Begin
      If S.Cmd = 'DELETE' Then
        A.DB^.DeleteRecord(A.RecNo)
      Else
        A.DB^.UnDeleteRecord(A.RecNo);
      A.RefreshRecord;
      End;
    Exit;
    End;
  If (S.Cmd = 'LIST') or (S.Cmd = 'DISPLAY') Then
    Begin
    A := NeedUsed(Cur);
    If Pos(' STRUCTURE ', S.Opts) > 0 Then
      Begin
      NewLine;
      PutText('Structure for database: ' + UpperS(A.FileName) + '.DBF');
      NewLine;
      PutText('Number of data records: ' + IntToStr(A.RecCount));
      NewLine;
      PutText('Field  Field Name  Type       Width    Dec');
      For i := 1 to A.FieldCount Do
        Begin
        NewLine;
        PutText(Format('%5d  %-10s  %-9s  %5d  %5d', [i, UpperS(A.FieldNameOf(i)), TypeName(A.FieldType(i)), A.FieldLen(i), A.FieldDec(i)]));
        End;
      NewLine;
      Exit;
      End;
    If Pos(' MEMORY ', S.Opts) > 0 Then
      Begin
      For i := 0 to VCount - 1 Do
        Begin
        NewLine;
        PutText(Format('%-10s %s (%s)', [VName[i], 'priv', KindChar(VVal[i])]) + ' ' + ValToText(VVal[i]));
        End;
      Exit;
      End;
    { fields to show }
    Hdr := '';
    SetLength(FldList, 0);
    If Length(S.E) = 0 Then
      Begin
      SetLength(FldList, A.FieldCount);
      For i := 1 to A.FieldCount Do
        FldList[i - 1] := i;
      End;
    IterStart(Self, S, A, S.Cmd = 'LIST', It);
    Ok := True;
    While IterNext(Self, S, A, It) Do
      Begin
      If Ok Then
        Begin
        If (Pos(' OFF ', S.Opts) = 0) Then
          Begin
          { header line: Record# and the field names }
          Hdr := 'Record#  ';
          End
        Else
          Hdr := '';
        If Length(S.E) = 0 Then
          Begin
          For i := 0 to High(FldList) Do
            Begin
            k := A.FieldLen(FldList[i]);
            Txt := UpperS(A.FieldNameOf(FldList[i]));
            If A.FieldType(FldList[i]) in ['M', 'G', 'P'] Then
              k := 10;
            If A.FieldType(FldList[i]) = 'L' Then
              k := 1;
            If Length(Txt) > k Then
              Txt := Copy(Txt, 1, k)
            Else
              If A.FieldType(FldList[i]) in ['N', 'F'] Then
                Txt := StringOfChar(' ', k - Length(Txt)) + Txt
              Else
                Txt := Txt + StringOfChar(' ', k - Length(Txt));
            Hdr := Hdr + Txt + ' ';
            End;
          End
        Else
          Begin
          For i := 0 to High(S.E) Do
            Begin
            Txt := '';
            Hdr := Hdr + S.Texts[i] + ' ';
            End;
          End;
        If (S.Cmd = 'LIST') and ((Pos(' OFF ', S.Opts) = 0) or True) and (Pos(' HEADING ', S.Opts) = 0) Then
          Begin
          NewLine;
          PutText(TrimRight(Hdr));
          End;
        Ok := False;
        End;
      NewLine;
      Line := '';
      If Pos(' OFF ', S.Opts) = 0 Then
        Begin
        Line := Format('%7d', [A.RecNo]);
        If A.DB^.IsCurrRecDeleted Then
          Line := Line + '*'
        Else
          Line := Line + ' ';
        End;
      If Length(S.E) = 0 Then
        Begin
        For i := 0 to High(FldList) Do
          Line := Line + FieldShown(A, FldList[i]) + ' ';
        End
      Else
        For i := 0 to High(S.E) Do
          Begin
          V := EvalN(S.E[i]);
          If V.Kind = xkLogic Then
            Line := Line + ValToText(V) + ' '
          Else
            Line := Line + ValToText(V) + ' ';
          End;
      PutText(TrimRight(Line));
      End;
    NewLine;
    Exit;
    End;
  If S.Cmd = 'LOCATE' Then
    Begin
    A := NeedUsed(Cur);
    A.LocateFor := S.ForE;
    A.LocateWhile := S.WhileE;
    IterStart(Self, S, A, True, It);
    If IterNext(Self, S, A, It) Then
      A.Found := True
    Else
      Begin
      A.Found := False;
      A.GoRec(0);
      End;
    Exit;
    End;
  If S.Cmd = 'CONTINUE' Then
    Begin
    A := NeedUsed(Cur);
    If A.LocateFor = Nil Then
      XError('CONTINUE without LOCATE', 1);
    If A.Eof Then
      Begin
      A.Found := False;
      Exit;
      End;
    S.ForE := Nil;
    Saved := CurArea;
    Ok := False;
    Repeat
      SkipF(Self, A, 1);
      If A.Eof Then
        Break;
      V := EvalN(TXNode(A.LocateFor));
      If (V.Kind = xkLogic) and V.B Then
        Begin
        Ok := True;
        Break;
        End;
    Until False;
    A.Found := Ok;
    Exit;
    End;
  If (S.Cmd = 'COUNT') or (S.Cmd = 'SUM') or (S.Cmd = 'AVERAGE') Then
    Begin
    A := NeedUsed(Cur);
    SetLength(Sums, Length(S.E));
    SetLength(SumDec, Length(S.E));
    For i := 0 to High(Sums) Do
      Begin
      Sums[i] := 0;
      SumDec[i] := 0;
      End;
    Cnt := 0;
    IterStart(Self, S, A, True, It);
    While IterNext(Self, S, A, It) Do
      Begin
      Inc(Cnt);
      For i := 0 to High(S.E) Do
        Begin
        V := EvalN(S.E[i]);
        If V.Kind <> xkNum Then
          XError('Data type mismatch: numeric expression expected', 1066);
        Sums[i] := Sums[i] + V.N;
        If V.D > SumDec[i] Then
          SumDec[i] := V.D;
        End;
      End;
    If S.Cmd = 'COUNT' Then
      Begin
      If Length(S.Names) > 0 Then
        SetVar(S.Names[0], VInt(Cnt))
      Else
        Begin
        NewLine;
        PutText(IntToStr(Cnt) + ' records');
        End;
      End
    Else
      For i := 0 to High(S.E) Do
        Begin
        If S.Cmd = 'AVERAGE' Then
          Begin
          If Cnt > 0 Then Sums[i] := Sums[i] / Cnt;
          V := VNum(Sums[i], XSet.Decimals);
          End
        Else
          V := VNum(Sums[i], SumDec[i]);
        If i <= High(S.Names) Then
          SetVar(S.Names[i], V)
        Else
          Begin
          NewLine;
          PutText(ValToText(V));
          End;
        End;
    Exit;
    End;
  If S.Cmd = 'EJECT' Then
    Exit;
  If S.Cmd = 'REPORT' Then
    Begin
    ReportForm(S);
    Exit;
    End;
  If S.Cmd = 'MODIFY' Then
    Begin
    ModifyStructure(S);
    Exit;
    End;
  If S.Cmd = 'LABEL' Then
    Begin
    LabelForm(S);
    Exit;
    End;
  If (S.Cmd = 'SEEK') or (S.Cmd = 'FIND') Then
    Begin
    A := NeedUsed(Cur);
    V := EvalN(S.E[0]);
    A.SeekVal(V, XSet.SoftSeek);
    Exit;
    End;
  If S.Cmd = 'INDEX' Then
    Begin
    A := NeedUsed(Cur);
    If S.ToE = Nil Then
      XError('INDEX ON needs TO file or TAG', 1);
    F := FileArg(S.ToE);
    If (DefaultDir <> '') and (ExtractFilePath(F) = '') Then
      F := IncludeTrailingPathDelimiter(DefaultDir) + F;
    If S.ExtraE <> Nil Then
      Begin
      Txt := EvalStr(S.ExtraE);               { a tag: the file is a CDX / MDX }
      If ExtractFileExt(F) = '' Then
        F := F + '.cdx';
      End
    Else
      Txt := '';
    Fmt := IdxFormatOfName(F);
    If Fmt = ifNone Then
      Begin
      Fmt := ifNdx;
      If UpperCase(ExtractFileExt(F)) = '.NTX' Then Fmt := ifNtx
      Else If UpperCase(ExtractFileExt(F)) = '.CDX' Then Fmt := ifCdx
      Else If UpperCase(ExtractFileExt(F)) = '.MDX' Then Fmt := ifMdx
      Else If UpperCase(ExtractFileExt(F)) = '.NSX' Then Fmt := ifNsx
      Else If ExtractFileExt(F) = '' Then Fmt := ifNdx;
      End;
    Ix := NewIdxObj(Fmt, F);
    If Ix = Nil Then
      XError('Unknown index file type: ' + F, 1);
    Try
      If Txt = '' Then
        Txt := UpperCase(ChangeFileExt(ExtractFileName(F), ''));
      Ix^.AddTag(Txt, S.ToName, S.TargetAlias, 0, Pos(' UNIQUE ', S.Opts) > 0);
      If Ix^.IdxError <> 0 Then
        XError('Cannot make this index: error ' + IntToStr(Ix^.IdxError), 1);
      { an NDX of numbers: NTX wants the decimals of a number key }
      Ix^.Build(A.DB^);
      If Ix^.IdxError <> 0 Then
        XError('Cannot make the index: error ' + IntToStr(Ix^.IdxError), 1);
    Finally
      Dispose(Ix, Done);
    End;
    If (S.ExtraE = Nil) and (Pos(' ADDITIVE ', S.Opts) = 0) Then
      A.ClearIndexes;                        { INDEX ON ... TO closes the other index files }
    Err := A.AddIndexFile(F);
    If Err <> '' Then
      XError(Err, 1);
    k := Length(A.Orders);
    A.SetOrder(k);
    GoTopF(Self, A);
    Exit;
    End;
  If S.Cmd = 'REINDEX' Then
    Begin
    A := NeedUsed(Cur);
    For i := 0 to High(A.Files) Do
      Begin
      A.Files[i]^.Reindex(A.DB^);
      If A.Files[i]^.IdxError <> 0 Then
        XError('Reindex failed: error ' + IntToStr(A.Files[i]^.IdxError), 1);
      End;
    A.Synced := False;
    Exit;
    End;
  If (S.Cmd = 'PACK') or (S.Cmd = 'ZAP') Then
    Begin
    A := NeedUsed(Cur);
    If S.Cmd = 'PACK' Then
      A.DB^.Pack
    Else
      A.DB^.Zap;
    If A.DB^.DBError <> 0 Then
      XError(S.Cmd + ' failed (error ' + IntToStr(A.DB^.DBError) + ')', 1);
    For i := 0 to High(A.Files) Do
      Begin
      A.Files[i]^.Reindex(A.DB^);
      If A.Files[i]^.IdxError <> 0 Then
        XError('Reindex failed: error ' + IntToStr(A.Files[i]^.IdxError), 1);
      End;
    GoTopF(Self, A);
    Exit;
    End;
  If S.Cmd = 'SET' Then
    Begin
    ExecSet(S);
    Exit;
    End;
  If S.Cmd = 'ON' Then
    Begin
    If Pos(' ERROR ', S.Opts) > 0 Then
      ErrorCmd := S.ToName;
    Exit;
    End;
  If S.Cmd = 'JOIN' Then
    Begin
    JoinWith(S);
    Exit;
    End;
  If S.Cmd = 'UPDATE' Then
    Begin
    UpdateFrom(S);
    Exit;
    End;
  If (S.Cmd = 'CREATE') and ((Pos(' REPORT ', S.Opts) > 0) or (Pos(' LABEL ', S.Opts) > 0)) Then
    Begin
    CreateForm(S);
    Exit;
    End;
  If (S.Cmd = 'CREATE') and (S.ExtraE <> Nil) Then
    Begin
    CreateFrom(S);
    Exit;
    End;
  If S.Cmd = 'SAVE' Then
    Begin
    SaveMemory(S);
    Exit;
    End;
  If S.Cmd = 'RESTORE' Then
    Begin
    RestoreMemory(S);
    Exit;
    End;
  If S.Cmd = 'RELEASE' Then
    Begin
    If S.Opts <> '' Then
      ReleaseAll(S.ToName, Pos(' EXCEPT ', S.Opts) > 0, Pos(' LIKE ', S.Opts) + Pos(' EXCEPT ', S.Opts) = 0)
    Else
      For i := 0 to High(S.Names) Do
        ReleaseVar(S.Names[i]);
    Exit;
    End;
  If S.Cmd = 'CLEAR' Then
    Begin
    If Pos(' GETS ', S.Opts) > 0 Then
      ClearGets;
    If (S.Opts = '  ') or (Pos(' SCREEN ', S.Opts) > 0) Then
      Begin
      Screen.Clear(Scr.Standard);
      ClearGets;
      Scr.Flush;
      OutCol := 0;
      End;
    If Pos(' MEMORY ', S.Opts) > 0 Then
      ReleaseAll('', False, True);
    If Pos(' ALL ', S.Opts) > 0 Then
      Begin
      ReleaseAll('', False, True);
      For i := 1 to 250 Do
        If Areas[i].Used Then
          Begin
          Areas[i].Close;
          FreeAndNil(FilterNodes[i]);
          End;
      CurArea := 1;
      End;
    Exit;
    End;
  If S.Cmd = 'CLOSE' Then
    Begin
    If (S.Opts = '  ') or (Pos(' ALL ', S.Opts) > 0) or (Pos(' DATABASES ', S.Opts) > 0) Then
      Begin
      For i := 1 to 250 Do
        If Areas[i].Used Then
          Begin
          Areas[i].Close;
          FreeAndNil(FilterNodes[i]);
          End;
      CurArea := 1;
      End
    Else
      If Pos(' INDEXES ', S.Opts) > 0 Then
        Cur.ClearIndexes;
    Exit;
    End;
  If (S.Cmd = 'QUIT') or (S.Cmd = 'CANCEL') Then
    Raise EXQuit.Create('quit');
  If (S.Cmd = 'WAIT') or (S.Cmd = 'ACCEPT') or (S.Cmd = 'INPUT') Then
    Begin
    If Length(S.E) > 0 Then
      Begin
      V := EvalN(S.E[0]);
      PutText(ValToText(V));
      End
    Else
      If S.Cmd = 'WAIT' Then
        PutText('Press any key to continue...');
    Line := '';
    If Scr <> Nil Then
      Begin
      If S.Cmd = 'WAIT' Then
        Begin
        i := Scr.Key(-1);
        If (i >= 32) and (i < 256) Then Line := Chr(i);
        End
      Else
        Line := ScrReadLine('');
      NewLine;
      End
    Else
      Begin
      If Not Eof(Input) Then
        ReadLn(Line);
      OutCol := 0;
      End;
    If Length(S.Names) > 0 Then
      Begin
      If S.Cmd = 'INPUT' Then
        Begin
        Try
          V := EvalText(Line, Self);
        Except
          V := VChar(Line);
        End;
        End
      Else
        If S.Cmd = 'WAIT' Then
          V := VChar(Copy(Line, 1, 1))
        Else
          V := VChar(Line);
      SetVar(S.Names[0], V);
      End;
    Exit;
    End;
  If S.Cmd = 'ERASE' Then
    Begin
    F := FileArg(S.E[0]);
    DeleteFile(F);
    Exit;
    End;
  If S.Cmd = 'RENAME' Then
    Begin
    RenameFile(FileArg(S.E[0]), FileArg(S.E[1]));
    Exit;
    End;
  If S.Cmd = 'TYPE' Then
    Begin
    F := FileArg(S.E[0]);
    With TStringList.Create Do
      Try
        LoadFromFile(F);
        NewLine;
        PutText(Text);
      Finally
        Free;
      End;
    Exit;
    End;
  If S.Cmd = '@' Then
    Begin
    ExecAt(S);
    Exit;
    End;
  If S.Cmd = 'BROWSE' Then
    Begin
    BrowseCmd(S);
    Exit;
    End;
  If S.Cmd = 'EDIT' Then
    Begin
    EditCmd(S);
    Exit;
    End;
  If S.Cmd = 'CLS' Then
    Begin
    Screen.Clear(Scr.Standard);
    ClearGets;
    Scr.Flush;
    OutCol := 0;
    Exit;
    End;
  If S.Cmd = 'READ' Then
    Begin
    DoRead(Pos(' SAVE ', S.Opts) > 0);
    Exit;
    End;
  If S.Cmd = 'MENU' Then
    Begin
    DoMenu(S.Names[0]);
    Exit;
    End;
  If S.Cmd = 'KEYBOARD' Then
    Begin
    Screen.PutKeys(EvalStr(S.E[0]));
    Exit;
    End;
  If S.Cmd = 'SCREENDUMP' Then
    Begin
    Screen;
    System.Write(Scr.Dump);
    System.WriteLn('----');
    Exit;
    End;
  If S.Cmd = '&' Then
    Begin
    If Not GetVar(S.TargetName, V) or (V.Kind <> xkChar) Then
      XError('macro variable is not character: ' + S.TargetName, 1);
    ExecLine(V.S);
    Exit;
    End;
  If (S.Cmd = 'COMMIT') or (S.Cmd = 'UNLOCK') Then
    Exit;
  If S.Cmd = '?UNKNOWN' Then
    XError('Unrecognized command verb: ' + S.TargetName, 1);
  If S.Cmd = '?SYNTAX' Then
    XError(S.TargetName, 1);
  XError('Command not available: ' + S.Cmd, 1);
  End;

Procedure TXInterp.ExecSet(S: TXStmt);
  Var
    W: String;
    V: TXVal;
    On_: Boolean;
    i: Integer;
    A: TArea;
    F, Err: String;

  Function IsOnOff: Boolean;
    Begin
    Result := (Pos(' ON ', S.Opts) > 0) or (Pos(' OFF ', S.Opts) > 0);
    On_ := Pos(' ON ', S.Opts) > 0;
    End;

  Begin
  W := S.Names[0];
  If (W = 'DECIMALS') and (Length(S.E) > 0) Then
    Begin
    V := EvalN(S.E[0]);
    XSet.Decimals := Round(V.N);
    End
  Else If W = 'DATE' Then
    Begin
    If Length(S.E) > 0 Then
      Begin
      V := EvalN(S.E[0]);
      If V.Kind = xkChar Then
        SetDateFormat(V.S);
      End
    Else
      SetDateFormat('AMERICAN');
    End
  Else If W = 'CENTURY' Then
    Begin
    If IsOnOff Then
      XSet.Century := On_;
    End
  Else If (W = 'COLOR') or (W = 'COLOUR') Then
    Begin
    If Length(S.E) > 0 Then
      Screen.SetColor(EvalStr(S.E[0]))
    Else
      If S.ToName <> '' Then
        Screen.SetColor(S.ToName)
      Else
        Screen.SetColor('W/N,N/W,N,N,N/W');
    End
  Else If W = 'CURSOR' Then
    Begin
    If IsOnOff Then
      Screen.CursorOn := On_;
    End
  Else If W = 'MESSAGE' Then
    Begin
    If Length(S.E) > 0 Then
      MessageRow := Round(EvalN(S.E[0]).N)
    Else
      MessageRow := -1;
    End
  Else If W = 'CONFIRM' Then
    Begin
    If IsOnOff Then
      Confirm := On_;
    End
  Else If W = 'EXACT' Then
    Begin
    If IsOnOff Then
      XSet.Exact := On_;
    End
  Else If W = 'DELETED' Then
    Begin
    If IsOnOff Then
      XSet.Deleted := On_;
    End
  Else If W = 'SOFTSEEK' Then
    Begin
    If IsOnOff Then
      XSet.SoftSeek := On_;
    End
  Else If W = 'FIXED' Then
    Begin
    If IsOnOff Then
      XSet.Fixed := On_;
    End
  Else If W = 'EPOCH' Then
    Begin
    If Length(S.E) > 0 Then
      XSet.Epoch := Round(EvalN(S.E[0]).N);
    End
  Else If W = 'DEFAULT' Then
    Begin
    If Length(S.E) > 0 Then
      DefaultDir := EvalStr(S.E[0])
    Else
      DefaultDir := '';
    End
  Else If W = 'PATH' Then
    Begin
    If Length(S.E) > 0 Then
      SearchPath := EvalStr(S.E[0])
    Else
      SearchPath := '';
    End
  Else If W = 'SKIP' Then
    Begin
    For i := 1 to 250 Do
      If RelOn[i] and (RelParent[i] = CurArea) Then
        RelSkip[i] := False;
    For i := 0 to High(S.E) Do
      Begin
      A := AreaFor(EvalStr(S.E[i]));
      If (A <> Nil) and RelOn[A.Num] and (RelParent[A.Num] = CurArea) Then
        RelSkip[A.Num] := True;
      End;
    End
  Else If W = 'RELATION' Then
    SetRelation(S)
  Else If W = 'FILTER' Then
    Begin
    A := Cur;
    If A.Used Then
      Begin
      FreeAndNil(FilterNodes[A.Num]);
      A.FilterText := '';
      If Length(S.E) > 0 Then
        Begin
        FilterNodes[A.Num] := ParseExpression(S.ToName);     { its own copy: the statement may run again }
        A.FilterText := S.ToName;
        End;
      End;
    End
  Else If W = 'INDEX' Then
    Begin
    A := NeedUsed(Cur);
    A.ClearIndexes;
    For i := 0 to High(S.E) Do
      Begin
      F := EvalStr(S.E[i]);
      If (DefaultDir <> '') and (ExtractFilePath(F) = '') Then
        F := IncludeTrailingPathDelimiter(DefaultDir) + F;
      Err := A.AddIndexFile(F);
      If Err <> '' Then
        XError(Err, 1);
      End;
    If Length(A.Orders) > 0 Then
      A.SetOrder(1)
    Else
      A.SetOrder(0);
    GoTopF(Self, A);
    End
  Else If W = 'ORDER' Then
    Begin
    A := NeedUsed(Cur);
    If Length(S.E) = 0 Then
      A.SetOrder(0)
    Else
      Begin
      V := EvalN(S.E[0]);
      If V.Kind = xkNum Then
        A.SetOrder(Round(V.N))
      Else
        Begin
        i := 0;
        For i := 1 to Length(A.Orders) Do
          If UpperCase(A.Orders[i - 1].Name) = UpperS(RTrimS(V.S)) Then
            Begin
            A.SetOrder(i);
            Break;
            End;
        If A.Ord = 0 Then
          XError('Order not found: ' + V.S, 1);
        End;
      End;
    If Not A.Eof Then
      Begin
      A.Synced := False;
      End;
    End;
  { everything else (TALK, SAFETY, BELL, ECHO, STATUS, CONSOLE ...) is accepted and ignored }
  End;
