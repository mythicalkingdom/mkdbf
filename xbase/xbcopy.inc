{ xbcopy.inc - COPY TO, COPY STRUCTURE, COPY FILE, APPEND FROM, SORT, TOTAL: tables and text files.
  Included by XBRun. }

Function WithExt(Const Nm, Ext: String): String;
  Begin
  If Pos('.', ExtractFileName(Nm)) > 0 Then
    Result := Nm
  Else
    Result := Nm + '.' + Ext;
  End;

{ the fields named in FIELDS (statement expressions that are plain names), or all fields }
Function FieldSubset(A: TArea; S: TXStmt): TIntArr;
  Var
    i, k, n: Integer;
    Nm: String;

  Begin
  SetLength(Result, 0);
  If Length(S.E) = 0 Then
    Begin
    For i := 1 to A.FieldCount Do
      If A.FieldType(i) <> '0' Then
        Begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := i;
        End;
    Exit;
    End;
  For i := 0 to High(S.E) Do
    Begin
    If S.E[i].Kind = nkName Then
      Nm := S.E[i].Name
    Else
      If S.E[i].Kind = nkAlias Then
        Nm := S.E[i].Field
      Else
        XError('field name expected in FIELDS', 1);
    k := A.FieldIndex(Nm);
    If k = 0 Then
      XError('Variable does not exist: ' + Nm, 1003);
    n := Length(Result);
    SetLength(Result, n + 1);
    Result[n] := k;
    End;
  End;

{ make an empty table with the chosen fields of Src; returns it opened (not in a work area) }
Function MakeTable(Const Nm: String; Src: TArea; Const Idx: TIntArr): TArea;
  Var
    DBO: DataBase;
    i: Integer;
    Base, Err: String;

  Begin
  Base := Nm;
  If (Length(Base) > 4) and (UpperCase(Copy(Base, Length(Base) - 3, 4)) = '.DBF') Then
    Base := Copy(Base, 1, Length(Base) - 4);
  DBO.Init(Base);
  For i := 0 to High(Idx) Do
    DBO.AddField(Src.FieldNameOf(Idx[i]), Src.FieldType(Idx[i]), Src.FieldLen(Idx[i]), Src.FieldDec(Idx[i]));
  DBO.DBCreateFor(Src.DB^.GetDialect);
  If DBO.DBError <> 0 Then
    Begin
    i := DBO.DBError;
    DBO.Done;
    XError('Cannot create ' + Nm + ' (error ' + IntToStr(i) + ')', 1);
    End;
  DBO.Done;
  Result := TArea.Create;
  Err := Result.Open(Base, 'COPYDST', False, False);
  If Err <> '' Then
    Begin
    Result.Free;
    XError(Err, 1);
    End;
  End;

{ a record of Src (current) added to Dst, fields Idx of Src going to fields 1.. of Dst }
Procedure AppendFrom(Src, Dst: TArea; Const Idx: TIntArr; KeepDeleted: Boolean = True);
  Var
    i: Integer;

  Begin
  Dst.ReadBlank;
  For i := 0 to High(Idx) Do
    Dst.PutFieldVal(i + 1, Src.GetFieldVal(Idx[i]));
  Dst.DB^.AppendRecord;
  If Dst.DB^.DBError <> 0 Then
    XError('Cannot append (error ' + IntToStr(Dst.DB^.DBError) + ')', 1);
  If KeepDeleted and Src.DB^.IsDeleted(Src.RecNo) Then
    Dst.DB^.DeleteRecord(Dst.DB^.NumberOfRecords);
  End;

{ one value as text for SDF and DELIMITED files }
Function SdfText(A: TArea; i: Integer): String;
  Var
    V: TXVal;

  Begin
  V := A.GetFieldVal(i);
  Case V.Kind Of
    xkChar: Result := V.S;
    xkNum: Result := NumToText(V.N, A.FieldLen(i), A.FieldDec(i));
    xkDate: Result := DateToYMD(Round(V.N));
    xkLogic: If V.B Then Result := 'T' Else Result := 'F';
  Else
    Result := '';
  End;
  End;

Procedure TXInterp.CopyTo(S: TXStmt);
  Var
    A, Dst: TArea;
    Idx: TIntArr;
    Nm, Line, Delim, Sep, Q: String;
    It: TIter;
    F: Text;
    i: Integer;
    V: TXVal;
    Sdf, Del: Boolean;

  Begin
  A := NeedUsed(InArea(Self, S));
  If S.ToE = Nil Then
    XError('COPY needs TO', 1);
  Nm := EvalStr(S.ToE);
  Sdf := Pos(' SDF ', S.Opts) > 0;
  Del := Pos(' DELIMITED ', S.Opts) > 0;
  Idx := FieldSubset(A, S);
  If (Pos(' STRUCTURE ', S.Opts) > 0) and (Pos(' EXTENDED ', S.Opts) > 0) Then
    Begin
    CopyStructExt(A, Idx, Nm);
    Exit;
    End;
  If Pos(' STRUCTURE ', S.Opts) > 0 Then
    Begin
    Dst := MakeTable(WithExt(Nm, 'dbf'), A, Idx);
    Dst.Free;
    Exit;
    End;
  If Sdf or Del Then
    Begin
    Delim := '"';
    Sep := ',';
    If Pos(' WITH ', S.Opts) > 0 Then
      Begin
      If UpperCase(S.TargetName) = 'BLANK' Then
        Begin
        Delim := '';
        Sep := ' ';
        End
      Else
        If UpperCase(S.TargetName) = 'TAB' Then
          Begin
          Delim := '';
          Sep := #9;
          End
        Else
          Delim := S.TargetName;
      End;
    AssignFile(F, WithExt(Nm, 'txt'));
    {$I-}
    Rewrite(F);
    {$I+}
    If IOResult <> 0 Then
      XError('Cannot create ' + Nm, 1);
    Try
      IterStart(Self, S, A, True, It);
      While IterNext(Self, S, A, It) Do
        Begin
        Line := '';
        For i := 0 to High(Idx) Do
          Begin
          If A.FieldType(Idx[i]) in ['M', 'G', 'P', 'B'] Then
            Continue;
          If Sdf Then
            Line := Line + SdfText(A, Idx[i])
          Else
            Begin
            V := A.GetFieldVal(Idx[i]);
            If Line <> '' Then
              Line := Line + Sep;
            If V.Kind = xkChar Then
              Line := Line + Delim + RTrimS(V.S) + Delim
            Else
              Line := Line + Trim(SdfText(A, Idx[i]));
            End;
          End;
        Write(F, Line, LineEnding);
        End;
      Write(F, #26);
    Finally
      CloseFile(F);
    End;
    Exit;
    End;
  Dst := MakeTable(WithExt(Nm, 'dbf'), A, Idx);
  Try
    IterStart(Self, S, A, True, It);
    While IterNext(Self, S, A, It) Do
      AppendFrom(A, Dst, Idx);
  Finally
    Dst.Free;
  End;
  Q := '';
  If Q <> '' Then;
  End;

Procedure TXInterp.CopyFile_(S: TXStmt);
  Var
    Src, Dst: String;
    FS, FD: TFileStream;

  Begin
  Src := EvalStr(S.E[0]);
  Dst := EvalStr(S.ToE);
  If Not FileExists(Src) Then
    XError('File does not exist: ' + Src, 1);
  FS := TFileStream.Create(Src, fmOpenRead or fmShareDenyNone);
  Try
    FD := TFileStream.Create(Dst, fmCreate);
    Try
      FD.CopyFrom(FS, 0);
    Finally
      FD.Free;
    End;
  Finally
    FS.Free;
  End;
  End;

{ split a DELIMITED line into its fields }
Procedure SplitDelimited(Const Line, Delim, Sep: String; Out Parts: TStringList);
  Var
    i: Integer;
    Cur: String;
    InQ: Boolean;
    Q: Char;

  Begin
  Parts := TStringList.Create;
  Cur := '';
  InQ := False;
  If Delim <> '' Then Q := Delim[1] Else Q := #0;
  i := 1;
  While i <= Length(Line) Do
    Begin
    If InQ Then
      Begin
      If Line[i] = Q Then
        InQ := False
      Else
        Cur := Cur + Line[i];
      End
    Else
      If (Q <> #0) and (Line[i] = Q) Then
        InQ := True
      Else
        If (Sep = ' ') and (Line[i] = ' ') Then
          Begin
          If Cur <> '' Then
            Begin
            Parts.Add(Cur);
            Cur := '';
            End;
          End
        Else
          If Line[i] = Sep Then
            Begin
            Parts.Add(Cur);
            Cur := '';
            End
          Else
            Cur := Cur + Line[i];
    Inc(i);
    End;
  If (Cur <> '') or (Sep <> ' ') Then
    Parts.Add(Cur);
  End;

{ text from a file into a field }
Function TextToVal(A: TArea; i: Integer; Const T: String): TXVal;
  Var
    W, D: LongInt;
    U: String;

  Begin
  U := UpperCase(Trim(T));
  Case A.FieldType(i) Of
    'N', 'F', 'I', 'Y', 'B', 'O', '+': Result := VNum(TextToNum(Trim(T), W, D), A.FieldDec(i));
    'D': Result := VDate(YMDToDate(Trim(T)));
    'L': Result := VLogic((U <> '') and (U[1] in ['T', 'Y']));
  Else
    Result := VChar(T);
  End;
  End;

{ put text from a file into a field; a value that does not fit leaves the field blank }
Procedure PutTextField(A: TArea; i: Integer; Const T: String);
  Begin
  Try
    A.PutFieldVal(i, TextToVal(A, i, T));
  Except
    On EXError Do ;
    On Exception Do ;
  End;
  End;

Procedure TXInterp.AppendFromFile(S: TXStmt);
  Var
    A, Src: TArea;
    Nm, Line, Delim, Sep, Err: String;
    It: TIter;
    F: Text;
    i, j, p, k: Integer;
    Parts: TStringList;
    Sdf, Del: Boolean;
    Map: TIntArr;
    NewK, OldK: Array of TKeyInfo;
    V: TXVal;
    Hit: Boolean;

  Procedure AddRecord;
    Begin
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
    End;

  Begin
  A := NeedUsed(InArea(Self, S));
  Nm := EvalStr(S.ToE);
  Sdf := Pos(' SDF ', S.Opts) > 0;
  Del := Pos(' DELIMITED ', S.Opts) > 0;
  If Sdf or Del Then
    Begin
    Delim := '"';
    Sep := ',';
    If Pos(' WITH ', S.Opts) > 0 Then
      Begin
      If UpperCase(S.TargetName) = 'BLANK' Then
        Begin
        Delim := '';
        Sep := ' ';
        End
      Else
        If UpperCase(S.TargetName) = 'TAB' Then
          Begin
          Delim := '';
          Sep := #9;
          End
        Else
          Delim := S.TargetName;
      End;
    If Not FileExists(WithExt(Nm, 'txt')) Then
      XError('File does not exist: ' + Nm, 1);
    AssignFile(F, WithExt(Nm, 'txt'));
    Reset(F);
    Try
      While Not Eof(F) Do
        Begin
        ReadLn(F, Line);
        Line := TrimRight(Line);
        If (Line = '') or (Line = #26) Then
          Continue;
        If Line[Length(Line)] = #26 Then
          Line := Copy(Line, 1, Length(Line) - 1);
        A.ReadBlank;
        If Sdf Then
          Begin
          p := 1;
          For i := 1 to A.FieldCount Do
            Begin
            If A.FieldType(i) in ['M', 'G', 'P', 'B'] Then
              Continue;
            PutTextField(A, i, Copy(Line, p, A.FieldLen(i)));
            Inc(p, A.FieldLen(i));
            End;
          End
        Else
          Begin
          SplitDelimited(Line, Delim, Sep, Parts);
          Try
            j := 0;
            For i := 1 to A.FieldCount Do
              Begin
              If A.FieldType(i) in ['M', 'G', 'P', 'B'] Then
                Continue;
              If j >= Parts.Count Then
                Break;
              PutTextField(A, i, Parts[j]);
              Inc(j);
              End;
          Finally
            Parts.Free;
          End;
          End;
        AddRecord;
        End;
    Finally
      CloseFile(F);
    End;
    Exit;
    End;
  { from a table: fields with the same name }
  k := 0;
  For i := 250 downto 1 Do
    If Not Areas[i].Used Then
      Begin
      k := i;
      Break;
      End;
  If k = 0 Then
    XError('Too many work areas open', 1);
  Src := Areas[k];                                  { in a work area, so FOR can name its fields }
  Try
    Err := Src.Open(WithExt(Nm, 'dbf'), 'APPENDSRC', False, True);
    If Err <> '' Then
      XError(Err, 1);
    SetLength(Map, A.FieldCount + 1);
    For i := 1 to A.FieldCount Do
      Map[i] := Src.FieldIndex(UpperS(A.FieldNameOf(i)));
    IterStart(Self, S, Src, True, It);
    While IterNext(Self, S, Src, It) Do
      Begin
      A.ReadBlank;
      For i := 1 to A.FieldCount Do
        If Map[i] > 0 Then
          Begin
          V := Src.GetFieldVal(Map[i]);
          Hit := ((V.Kind = xkChar) and (A.FieldType(i) in ['C', 'V', 'M'])) or
                 ((V.Kind = xkNum) and (A.FieldType(i) in ['N', 'F', 'I', 'Y', 'B', 'O', '+'])) or
                 ((V.Kind = xkDate) and (A.FieldType(i) in ['D', 'T', '@'])) or
                 ((V.Kind = xkLogic) and (A.FieldType(i) = 'L'));
          If Hit Then
            A.PutFieldVal(i, V);
          End;
      AddRecord;
      If Src.DB^.IsDeleted(Src.RecNo) Then
        A.DB^.DeleteRecord(A.RecNo);
      End;
  Finally
    Src.Close;
  End;
  End;

{ SORT TO file ON f1[/AC D] ...: the records in scope, ordered by the fields (stable), into a new table }
Procedure TXInterp.SortTo(S: TXStmt);
  Type
    TRow = Record
      Rec: LongInt;
      Keys: Array of TXVal;
      End;

  Var
    A, Dst: TArea;
    It: TIter;
    Rows: Array of TRow;
    Tmp: Array of TRow;
    KeyF: TIntArr;
    Desc, NoCase: Array of Boolean;
    i, k, n: Integer;
    Idx: TIntArr;
    Fl: String;

  Function Cmp(Const X, Y: TRow): Integer;
    Var
      m: Integer;
      VX, VY: TXVal;

    Begin
    Result := 0;
    For m := 0 to High(KeyF) Do
      Begin
      VX := X.Keys[m];
      VY := Y.Keys[m];
      If (VX.Kind = xkChar) and NoCase[m] Then
        Begin
        VX.S := UpperS(VX.S);
        VY.S := UpperS(VY.S);
        End;
      Result := ValCompare(VX, VY);
      If Desc[m] Then
        Result := -Result;
      If Result <> 0 Then
        Exit;
      End;
    End;

  Procedure MSort(Lo, Hi: Integer);
    Var
      Mid, a1, b1, c1: Integer;

    Begin
    If Hi <= Lo Then
      Exit;
    Mid := (Lo + Hi) div 2;
    MSort(Lo, Mid);
    MSort(Mid + 1, Hi);
    a1 := Lo;
    b1 := Mid + 1;
    c1 := Lo;
    While (a1 <= Mid) and (b1 <= Hi) Do
      Begin
      If Cmp(Rows[a1], Rows[b1]) <= 0 Then
        Begin
        Tmp[c1] := Rows[a1];
        Inc(a1);
        End
      Else
        Begin
        Tmp[c1] := Rows[b1];
        Inc(b1);
        End;
      Inc(c1);
      End;
    While a1 <= Mid Do
      Begin
      Tmp[c1] := Rows[a1];
      Inc(a1);
      Inc(c1);
      End;
    While b1 <= Hi Do
      Begin
      Tmp[c1] := Rows[b1];
      Inc(b1);
      Inc(c1);
      End;
    For c1 := Lo to Hi Do
      Rows[c1] := Tmp[c1];
    End;

  Begin
  A := NeedUsed(InArea(Self, S));
  If (S.ToE = Nil) or (Length(S.Names) = 0) Then
    XError('SORT needs TO and ON', 1);
  SetLength(KeyF, Length(S.Names));
  SetLength(Desc, Length(S.Names));
  SetLength(NoCase, Length(S.Names));
  For i := 0 to High(S.Names) Do
    Begin
    KeyF[i] := A.FieldIndex(UpperS(S.Names[i]));
    If KeyF[i] = 0 Then
      XError('Variable does not exist: ' + S.Names[i], 1003);
    Fl := '';
    If i <= High(S.Texts) Then
      Fl := UpperCase(S.Texts[i]);
    Desc[i] := Pos('D', Fl) > 0;
    NoCase[i] := Pos('C', Fl) > 0;
    End;
  n := 0;
  IterStart(Self, S, A, True, It);
  While IterNext(Self, S, A, It) Do
    Begin
    If n >= Length(Rows) Then
      SetLength(Rows, n * 2 + 64);
    Rows[n].Rec := A.RecNo;
    SetLength(Rows[n].Keys, Length(KeyF));
    For k := 0 to High(KeyF) Do
      Rows[n].Keys[k] := A.GetFieldVal(KeyF[k]);
    Inc(n);
    End;
  SetLength(Rows, n);
  SetLength(Tmp, n);
  MSort(0, n - 1);
  Idx := FieldSubset(A, S);
  SetLength(Idx, 0);
  For i := 1 to A.FieldCount Do
    If A.FieldType(i) <> '0' Then
      Begin
      SetLength(Idx, Length(Idx) + 1);
      Idx[High(Idx)] := i;
      End;
  Dst := MakeTable(WithExt(EvalStr(S.ToE), 'dbf'), A, Idx);
  Try
    For i := 0 to n - 1 Do
      Begin
      A.GoRec(Rows[i].Rec);
      AppendFrom(A, Dst, Idx, False);                { SORT leaves the delete mark behind, as Harbour does }
      End;
  Finally
    Dst.Free;
  End;
  End;

{ TOTAL ON key TO file [FIELDS list]: one record per run of equal keys, the listed numeric fields summed }
Procedure TXInterp.TotalTo(S: TXStmt);
  Var
    A, Dst: TArea;
    It: TIter;
    Idx, Sum: TIntArr;
    i, k: Integer;
    Key, Prev: TXVal;
    Have, Saved: Boolean;
    Acc: Array of Double;
    Saved_: Integer;
    FirstRec: LongInt;

  Procedure Flush;
    Var
      m: Integer;

    Begin
    If Not Have Then
      Exit;
    Dst.DB^.GetRecord(Dst.DB^.NumberOfRecords);
    For m := 0 to High(Sum) Do
      Dst.PutFieldVal(Sum[m], VNum(Acc[m], A.FieldDec(Sum[m])));
    Dst.DB^.PutRecord(Dst.DB^.NumberOfRecords);
    End;

  Begin
  A := NeedUsed(InArea(Self, S));
  If (S.ToE = Nil) or (S.ExtraE = Nil) Then
    XError('TOTAL needs ON and TO', 1);
  SetLength(Idx, 0);
  For i := 1 to A.FieldCount Do
    If A.FieldType(i) <> '0' Then
      Begin
      SetLength(Idx, Length(Idx) + 1);
      Idx[High(Idx)] := i;
      End;
  SetLength(Sum, 0);
  For i := 0 to High(S.E) Do
    Begin
    If S.E[i].Kind <> nkName Then
      XError('field name expected in FIELDS', 1);
    k := A.FieldIndex(S.E[i].Name);
    If k = 0 Then
      XError('Variable does not exist: ' + S.E[i].Name, 1003);
    SetLength(Sum, Length(Sum) + 1);
    Sum[High(Sum)] := k;
    End;
  SetLength(Acc, Length(Sum));
  Dst := MakeTable(WithExt(EvalStr(S.ToE), 'dbf'), A, Idx);
  Have := False;
  Saved := False;
  Saved_ := CurArea;
  Try
    IterStart(Self, S, A, True, It);
    While IterNext(Self, S, A, It) Do
      Begin
      CurArea := A.Num;
      Key := Eval(S.ExtraE, Self);
      CurArea := Saved_;
      If Have and Not ValEqual(Key, Prev, True) Then
        Begin
        Flush;
        Have := False;
        End;
      If Not Have Then
        Begin
        AppendFrom(A, Dst, Idx);
        For k := 0 to High(Acc) Do
          Acc[k] := 0;
        Prev := Key;
        Have := True;
        End;
      For k := 0 to High(Sum) Do
        Acc[k] := Acc[k] + A.GetFieldVal(Sum[k]).N;
      End;
    Flush;
  Finally
    CurArea := Saved_;
    Dst.Free;
  End;
  FirstRec := 0;
  If FirstRec = 1 Then;
  If Saved Then;
  End;
