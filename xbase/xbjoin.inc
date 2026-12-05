{ xbjoin.inc - COPY STRUCTURE EXTENDED, CREATE ... FROM, UPDATE and JOIN.  Included by XBRun. }

Type
  TFieldDef = Record
    Name: String;
    Kind: Char;
    Len, Dec: Integer;
    End;
  TFieldDefs = Array of TFieldDef;

{ a new dBase III table with these fields, opened (not in a work area) }
Function NewTableFromDefs(Const Nm: String; Const Defs: TFieldDefs): TArea;
  Var
    DBO: DataBase;
    i, e: Integer;
    Base, Err: String;

  Begin
  Base := Nm;
  If (Length(Base) > 4) and (UpperCase(Copy(Base, Length(Base) - 3, 4)) = '.DBF') Then
    Base := Copy(Base, 1, Length(Base) - 4);
  DBO.Init(Base);
  For i := 0 to High(Defs) Do
    DBO.AddField(UpperCase(Defs[i].Name), Defs[i].Kind, Defs[i].Len, Defs[i].Dec);
  DBO.DBCreate;
  e := DBO.DBError;
  DBO.Done;
  If e <> 0 Then
    XError('Cannot create ' + Nm + ' (error ' + IntToStr(e) + ')', 1);
  Result := TArea.Create;
  Err := Result.Open(Base, 'NEWTABLE', False, False);
  If Err <> '' Then
    Begin
    Result.Free;
    XError(Err, 1);
    End;
  End;

{ COPY STRUCTURE EXTENDED TO file : one record per field, FIELD_NAME FIELD_TYPE FIELD_LEN FIELD_DEC }
Procedure TXInterp.CopyStructExt(A: TArea; Const Idx: TIntArr; Const Nm: String);
  Var
    Defs: TFieldDefs;
    T: TArea;
    i: Integer;

  Begin
  SetLength(Defs, 4);
  Defs[0].Name := 'FIELD_NAME'; Defs[0].Kind := 'C'; Defs[0].Len := 10; Defs[0].Dec := 0;
  Defs[1].Name := 'FIELD_TYPE'; Defs[1].Kind := 'C'; Defs[1].Len := 1; Defs[1].Dec := 0;
  Defs[2].Name := 'FIELD_LEN'; Defs[2].Kind := 'N'; Defs[2].Len := 3; Defs[2].Dec := 0;
  Defs[3].Name := 'FIELD_DEC'; Defs[3].Kind := 'N'; Defs[3].Len := 3; Defs[3].Dec := 0;
  T := NewTableFromDefs(WithExt(Nm, 'dbf'), Defs);
  Try
    For i := 0 to High(Idx) Do
      Begin
      T.ReadBlank;
      T.PutFieldVal(1, VChar(UpperS(A.FieldNameOf(Idx[i]))));
      T.PutFieldVal(2, VChar(A.FieldType(Idx[i])));
      T.PutFieldVal(3, VNum(A.FieldLen(Idx[i])));
      T.PutFieldVal(4, VNum(A.FieldDec(Idx[i])));
      T.DB^.AppendRecord;
      End;
  Finally
    T.Free;
  End;
  End;

{ CREATE file FROM structfile : a table whose fields are listed in a structure-extended table, opened in the current area }
Procedure TXInterp.CreateFrom(S: TXStmt);
  Var
    Src, T: TArea;
    Defs: TFieldDefs;
    Nm, Err: String;
    k, n, i: Integer;
    fn, ft, fl, fd: Integer;
    V: TXVal;

  Begin
  If (S.ToE = Nil) or (S.ExtraE = Nil) Then
    XError('CREATE needs FROM a structure file', 1);
  Nm := EvalStr(S.ToE);
  k := 0;
  For i := 250 downto 1 Do
    If Not Areas[i].Used Then
      Begin
      k := i;
      Break;
      End;
  If k = 0 Then
    XError('Too many work areas open', 1);
  Src := Areas[k];
  n := 0;
  Try
    Err := Src.Open(WithExt(EvalStr(S.ExtraE), 'dbf'), 'STRUCTSRC', False, True);
    If Err <> '' Then
      XError(Err, 1);
    fn := Src.FieldIndex('FIELD_NAME');
    ft := Src.FieldIndex('FIELD_TYPE');
    fl := Src.FieldIndex('FIELD_LEN');
    fd := Src.FieldIndex('FIELD_DEC');
    If (fn = 0) or (ft = 0) or (fl = 0) or (fd = 0) Then
      XError('Not a structure extended file', 1);
    Src.GoTopRaw;
    While Not Src.Eof Do
      Begin
      V := Src.GetFieldVal(fn);
      If Trim(V.S) <> '' Then
        Begin
        SetLength(Defs, n + 1);
        Defs[n].Name := Trim(V.S);
        V := Src.GetFieldVal(ft);
        Defs[n].Kind := UpCase(Trim(V.S + ' ')[1]);
        Defs[n].Len := Round(Src.GetFieldVal(fl).N);
        Defs[n].Dec := Round(Src.GetFieldVal(fd).N);
        Inc(n);
        End;
      Src.SkipRaw(1);
      End;
  Finally
    Src.Close;
  End;
  T := NewTableFromDefs(WithExt(Nm, 'dbf'), Defs);
  T.Free;
  { opened in the current area, as CREATE ... FROM does }
  Err := Areas[CurArea].Open(WithExt(Nm, 'dbf'), UpperCase(ChangeFileExt(ExtractFileName(Nm), '')), False, False);
  If Err <> '' Then
    XError(Err, 1);
  End;

{ UPDATE FROM alias ON key REPLACE field WITH expr [, ...] [RANDOM]:
  for each record of the other table, the record of the current table with the same key gets the replacements. }
Procedure TXInterp.UpdateFrom(S: TXStmt);
  Var
    M, Src: TArea;
    i, k: Integer;
    V, Key: TXVal;
    Saved: Integer;
    Found: Boolean;

  Begin
  M := NeedUsed(Cur);
  Src := AreaFor(S.TargetName);
  If (Src = Nil) or Not Src.Used Then
    XError('Alias does not exist: ' + S.TargetName, 1002);
  If S.ExtraE = Nil Then
    XError('UPDATE needs ON key', 1);
  Saved := CurArea;
  Src.GoTopRaw;
  While Not Src.Eof Do
    Begin
    CurArea := Src.Num;
    Key := Eval(S.ExtraE, Self);
    CurArea := M.Num;
    Found := False;
    If M.Ord > 0 Then
      Found := M.SeekVal(Key, False)
    Else
      Begin
      M.GoTopRaw;
      While Not M.Eof Do
        Begin
        If ValEqual(Eval(S.ExtraE, Self), Key, False) Then
          Begin
          Found := True;
          Break;
          End;
        M.SkipRaw(1);
        End;
      End;
    If Found Then
      Begin
      For i := 0 to High(S.Names) Do
        Begin
        k := M.FieldIndex(UpperS(S.Names[i]));
        If k = 0 Then
          XError('Variable does not exist: ' + S.Names[i], 1003);
        V := Eval(S.E[i], Self);
        StoreField(M, k, V);
        End;
      End;
    CurArea := Src.Num;
    Src.SkipRaw(1);
    End;
  CurArea := Saved;
  End;

{ JOIN WITH alias TO file [FOR cond] [FIELDS list]: every pair of records of the two tables for which cond holds }
Procedure TXInterp.JoinWith(S: TXStmt);
  Var
    P, Q, T: TArea;
    Defs: TFieldDefs;
    Pick: Array of Record
      Ar: TArea;
      Fi: Integer;
      End;
    i, j, n: Integer;
    Nm, Al, Fld: String;
    N_: TXNode;
    Saved: Integer;

  Procedure AddPick(Ar: TArea; Fi: Integer);
    Var
      q_: Integer;

    Begin
    If Ar.FieldType(Fi) in ['M', 'G', 'P', 'B', '0'] Then
      Exit;
    For q_ := 0 to High(Defs) Do
      If UpperCase(Defs[q_].Name) = UpperS(Ar.FieldNameOf(Fi)) Then
        Exit;
    SetLength(Defs, n + 1);
    SetLength(Pick, n + 1);
    Defs[n].Name := Ar.FieldNameOf(Fi);
    Defs[n].Kind := Ar.FieldType(Fi);
    Defs[n].Len := Ar.FieldLen(Fi);
    Defs[n].Dec := Ar.FieldDec(Fi);
    Pick[n].Ar := Ar;
    Pick[n].Fi := Fi;
    Inc(n);
    End;

  Begin
  P := NeedUsed(Cur);
  Q := AreaFor(S.TargetName);
  If (Q = Nil) or Not Q.Used Then
    XError('Alias does not exist: ' + S.TargetName, 1002);
  If S.ToE = Nil Then
    XError('JOIN needs TO file', 1);
  Nm := EvalStr(S.ToE);
  n := 0;
  If Length(S.E) = 0 Then
    Begin
    For i := 1 to P.FieldCount Do
      AddPick(P, i);
    For i := 1 to Q.FieldCount Do
      AddPick(Q, i);
    End
  Else
    For j := 0 to High(S.E) Do
      Begin
      N_ := S.E[j];
      Al := '';
      If N_.Kind = nkAlias Then
        Begin
        Al := N_.Name;
        Fld := N_.Field;
        End
      Else
        Fld := N_.Name;
      Fld := UpperS(Fld);
      If (Al <> '') and (AreaFor(Al) = Q) Then
        Begin
        i := Q.FieldIndex(Fld);
        If i > 0 Then AddPick(Q, i);
        End
      Else
        Begin
        i := P.FieldIndex(Fld);
        If (i > 0) and ((Al = '') or (AreaFor(Al) = P)) Then
          AddPick(P, i)
        Else
          Begin
          i := Q.FieldIndex(Fld);
          If i > 0 Then AddPick(Q, i);
          End;
        End;
      End;
  If n = 0 Then
    XError('JOIN: no fields', 1);
  T := NewTableFromDefs(WithExt(Nm, 'dbf'), Defs);
  Saved := CurArea;
  Try
    P.GoTopRaw;
    While Not P.Eof Do
      Begin
      Q.GoTopRaw;
      While Not Q.Eof Do
        Begin
        CurArea := P.Num;
        If (S.ForE = Nil) or EvalCond(S.ForE) Then
          Begin
          T.ReadBlank;
          For i := 0 to n - 1 Do
            T.PutFieldVal(i + 1, Pick[i].Ar.GetFieldVal(Pick[i].Fi));
          T.DB^.AppendRecord;
          End;
        Q.SkipRaw(1);
        End;
      P.SkipRaw(1);
      End;
  Finally
    CurArea := Saved;
    T.Free;
  End;
  P.GoTopRaw;
  End;
