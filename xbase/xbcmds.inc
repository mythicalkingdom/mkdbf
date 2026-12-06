{ xbcmds.inc - statements that are not control flow: assignments, output, and the database commands.
  Part of XBRun. }

Type
  TIter = Record
    Mode: Integer;                   { 0 current record only, 1 until end, 2 N records }
    Left: LongInt;
    First: Boolean;
    End;

{ ---------------- filtered movement ---------------- }

Procedure SelectNum(I: TXInterp; N: Integer);
  Begin
  I.CurArea := N;
  End;

Function PassFilter(I: TXInterp; A: TArea): Boolean;
  Var
    Saved: Integer;
    V: TXVal;
    k: Integer;

  Begin
  Result := True;
  If A.Eof Then
    Exit;
  If XSet.Deleted and A.DB^.IsCurrRecDeleted Then
    Begin
    Result := False;
    Exit;
    End;
  If I.FilterNodes[A.Num] <> Nil Then
    Begin
    Saved := I.CurArea;
    I.CurArea := A.Num;
    Try
      V := Eval(I.FilterNodes[A.Num], I);
      Result := (V.Kind = xkLogic) and V.B;
    Finally
      I.CurArea := Saved;
    End;
    End;
  k := 0;
  End;

Procedure SkipPassing(I: TXInterp; A: TArea; Dir: Integer);
  Begin
  While (Not A.Eof) and (Not A.Bof) and Not PassFilter(I, A) Do
    A.SkipRaw(Dir);
  End;

Procedure GoTopF(I: TXInterp; A: TArea);
  Begin
  A.GoTopRaw;
  If Not A.Eof Then
    SkipPassing(I, A, 1);
  End;

Procedure GoBottomF(I: TXInterp; A: TArea);
  Begin
  A.GoBottomRaw;
  If A.Eof Then
    Exit;
  If Not PassFilter(I, A) Then
    Begin
    SkipPassing(I, A, -1);
    If A.Bof Then
      A.GoRec(0);
    End;
  End;

Procedure SkipF(I: TXInterp; A: TArea; N: LongInt);
  Var
    k: LongInt;

  Begin
  If N > 0 Then
    Begin
    For k := 1 to N Do
      Begin
      If A.Eof Then Break;
      If I.SkipChild(A) Then
        Continue;
      A.SkipRaw(1);
      SkipPassing(I, A, 1);
      End;
    End
  Else
    If N < 0 Then
      Begin
      For k := 1 to -N Do
        Begin
        A.SkipRaw(-1);
        If A.Bof Then
          Begin
          SkipPassing(I, A, 1);
          Break;
          End;
        While (Not A.Bof) and Not PassFilter(I, A) Do
          A.SkipRaw(-1);
        If A.Bof Then
          Begin
          { nothing before: stay on the first that passes }
          A.GoTopRaw;
          SkipPassing(I, A, 1);
          A.Bof := True;
          Break;
          End;
        End;
      End;
  End;

{ ---------------- scope iteration ---------------- }

Procedure IterStart(I: TXInterp; S: TXStmt; A: TArea; DefAll: Boolean; Var It: TIter);
  Var
    V: TXVal;
    Sc: TXScope;

  Begin
  It.First := True;
  It.Left := 0;
  Sc := S.Scope;
  If Sc = scNone Then
    Begin
    If S.WhileE <> Nil Then
      Begin
      If S.ForE <> Nil Then Sc := scAll Else Sc := scRest;
      End
    Else
      If DefAll or (S.ForE <> Nil) Then
        Sc := scAll;
    End;
  Case Sc Of
    scNone: It.Mode := 0;
    scAll:
      Begin
      It.Mode := 1;
      GoTopF(I, A);
      End;
    scRest: It.Mode := 1;
    scNext:
      Begin
      V := I.EvalN(S.ScopeE);
      It.Mode := 2;
      It.Left := Round(V.N);
      End;
    scRecord:
      Begin
      V := I.EvalN(S.ScopeE);
      A.GoRec(Round(V.N));
      It.Mode := 0;
      End;
  End;
  End;

{ position on the next record that is in scope and passes FOR; False when done.  The area is made current while
  the FOR and WHILE expressions are evaluated. }
Function IterNext(I: TXInterp; S: TXStmt; A: TArea; Var It: TIter): Boolean;
  Var
    Saved: Integer;
    Ok, Hit: Boolean;
    V: TXVal;

  Begin
  Result := False;
  Saved := I.CurArea;
  I.CurArea := A.Num;
  Try
    Repeat
      If Not It.First Then
        Begin
        If (It.Mode = 0) or ((It.Mode = 2) and (It.Left <= 0)) Then
          Exit;
        SkipF(I, A, 1);
        End;
      It.First := False;
      If A.Eof Then
        Exit;
      If It.Mode = 2 Then
        Begin
        If It.Left <= 0 Then
          Exit;
        Dec(It.Left);
        End;
      If S.WhileE <> Nil Then
        Begin
        V := Eval(S.WhileE, I);
        If (V.Kind <> xkLogic) or Not V.B Then
          Exit;
        End;
      Hit := True;
      If S.ForE <> Nil Then
        Begin
        V := Eval(S.ForE, I);
        Hit := (V.Kind = xkLogic) and V.B;
        End;
      If Hit and ((It.Mode <> 0) or (S.ForE <> Nil) or True) Then
        Begin
        If (It.Mode = 0) or PassFilter(I, A) Then
          Begin
          Result := True;
          Exit;
          End;
        End;
      If It.Mode = 0 Then
        Exit;
    Until False;
  Finally
    I.CurArea := Saved;
  End;
  Ok := False;
  If Ok Then;
  End;

{ ---------------- index upkeep ---------------- }

Type
  TKeyInfo = Record
    Str: String;
    Num: Double;
    IsNum: Boolean;
    Ok: Boolean;                     { the record is in the tag (FOR condition) }
    Valid: Boolean;
    End;

Procedure ComputeKeys(A: TArea; Var K: Array of TKeyInfo);
  Var
    o: Integer;
    Ix: AbsIdxPtr;
    Buf: Array[0..255] of Byte;
    KL: Word;
    Err: Word;
    V: ExprVal;
    Rec: Word;
    T: Char;

  Begin
  For o := 0 to High(A.Orders) Do
    Begin
    K[o].Valid := False;
    K[o].Ok := True;
    Ix := A.Orders[o].Ix;
    Ix^.SelectTag(A.Orders[o].Tag);
    If Ix^.HasFor Then
      K[o].Ok := EvalCondition(A.DB^, Ix^.GetForExpr, Rec);
    T := Ix^.GetKeyType;
    KL := Ix^.GetKeyLength;
    If T in ['N', 'D', 'F'] Then
      Begin
      Err := EvalExpr(A.DB^, Ix^.GetKeyExpr, V);
      If Err = 0 Then
        Begin
        K[o].IsNum := True;
        If V.Kind = 'D' Then
          K[o].Num := YMDToDate(V.S)
        Else
          K[o].Num := V.N;
        K[o].Valid := True;
        End;
      End
    Else
      Begin
      FillChar(Buf, SizeOf(Buf), 32);
      Err := EvalKey(A.DB^, Ix^.GetKeyExpr, KL, Buf);
      If Err = 0 Then
        Begin
        K[o].IsNum := False;
        SetLength(K[o].Str, KL);
        Move(Buf, K[o].Str[1], KL);
        K[o].Valid := True;
        End;
      End;
    End;
  End;

Procedure UpdateIndexes(A: TArea; Var OldK, NewK: Array of TKeyInfo; HadOld: Boolean);
  Var
    o: Integer;
    Ix: AbsIdxPtr;
    Same: Boolean;

  Begin
  For o := 0 to High(A.Orders) Do
    Begin
    If Not NewK[o].Valid Then
      Continue;
    Ix := A.Orders[o].Ix;
    Ix^.SelectTag(A.Orders[o].Tag);
    Same := HadOld and OldK[o].Valid and (OldK[o].Ok = NewK[o].Ok) and
            (((Not NewK[o].IsNum) and (OldK[o].Str = NewK[o].Str)) or (NewK[o].IsNum and (OldK[o].Num = NewK[o].Num)));
    If Same Then
      Continue;
    If HadOld and OldK[o].Valid and OldK[o].Ok Then
      Begin
      If OldK[o].IsNum Then
        Ix^.DeleteNumKey(OldK[o].Num, A.RecNo)
      Else
        Ix^.DeleteKey(OldK[o].Str, A.RecNo);
      End;
    If NewK[o].Ok Then
      Begin
      If NewK[o].IsNum Then
        Ix^.InsertNumKey(NewK[o].Num, A.RecNo)
      Else
        Ix^.InsertKey(NewK[o].Str, A.RecNo);
      End;
    End;
  A.Synced := False;
  End;

Procedure TXInterp.StoreField(A: TArea; k: Integer; Const V: TXVal);
  Var
    OldK, NewK: Array of TKeyInfo;
    n: Integer;

  Begin
  If A.Eof Then
    XError('Record is not in the database (at EOF)', 1);
  n := Length(A.Orders);
  SetLength(OldK, n);
  SetLength(NewK, n);
  If n > 0 Then
    ComputeKeys(A, OldK);
  A.PutFieldVal(k, V);
  If A.DB^.DBError <> 0 Then
    XError('Cannot store the field (error ' + IntToStr(A.DB^.DBError) + ')', 1);
  A.DB^.PutRecord(A.RecNo);
  If n > 0 Then
    Begin
    ComputeKeys(A, NewK);
    UpdateIndexes(A, OldK, NewK, True);
    End;
  End;

{ ---------------- output of a record ---------------- }

Function FieldShown(A: TArea; k: Integer): String;
  Var
    V: TXVal;

  Begin
  V := A.GetFieldVal(k);
  Case A.FieldType(k) Of
    'M', 'G', 'P': Result := 'memo';
    'L': If V.B Then Result := 'T' Else Result := 'F';
    'C', 'V': Result := V.S;
    'N', 'F': Result := NumToText(V.N, A.FieldLen(k), A.FieldDec(k));
  Else
    Result := ValToText(V);
  End;
  End;

{ ---------------- the database functions ---------------- }

{ DBCREATE(file, { {name, type, len, dec}, ... }) : a dBase III table }
Procedure DBCreateFromArray(Const Nm: String; Const Struct: TXVal);
  Var
    DBO: DataBase;
    Arr: TXArray;
    Row: TXArray;
    i, e: Integer;
    Base: String;

  Begin
  Base := Nm;
  If (Length(Base) > 4) and (UpperCase(Copy(Base, Length(Base) - 3, 4)) = '.DBF') Then
    Base := Copy(Base, 1, Length(Base) - 4);
  Arr := TXArray(Struct.Obj.Instance);
  DBO.Init(Base);
  For i := 0 to High(Arr.Items) Do
    Begin
    Row := TXArray(Arr.Items[i].Obj.Instance);
    e := 0;
    If High(Row.Items) >= 3 Then e := Round(Row.Items[3].N);
    DBO.AddField(UpperCase(Row.Items[0].S), UpCase(Row.Items[1].S[1]), Round(Row.Items[2].N), e);
    End;
  DBO.DBCreate;
  e := DBO.DBError;
  DBO.Done;
  If e <> 0 Then
    XError('Cannot create ' + Nm + ' (error ' + IntToStr(e) + ')', 1);
  End;

Function ReadWholeFile(Const Fn: String): AnsiString;
  Var
    F: File;

  Begin
  Result := '';
  If Not FileExists(Fn) Then
    Exit;
  AssignFile(F, Fn);
  FileMode := 0;
  {$I-}
  Reset(F, 1);
  {$I+}
  If IOResult <> 0 Then
    Exit;
  SetLength(Result, FileSize(F));
  If Length(Result) > 0 Then
    BlockRead(F, Result[1], Length(Result));
  CloseFile(F);
  If (Length(Result) > 0) and (Result[Length(Result)] = #26) Then
    SetLength(Result, Length(Result) - 1);          { the Ctrl-Z that ends a DOS text file }
  End;

Function WriteWholeFile(Const Fn, Text: String): Boolean;
  Var
    F: File;

  Begin
  AssignFile(F, Fn);
  {$I-}
  Rewrite(F, 1);
  {$I+}
  Result := IOResult = 0;
  If Not Result Then
    Exit;
  If Length(Text) > 0 Then
    BlockWrite(F, Text[1], Length(Text));
  CloseFile(F);
  End;

Function TXInterp.DbFunc(Const Nm: String; Var A: Array of TXVal; Out R: TXVal): Boolean;
  Var
    EB: EXBreak;
    O_: TXRecord;
    Ar: TArea;
    Saved: Integer;
    k: Integer;
    S, Txt: String;
    i: Integer;

  Function AreaArg(i: Integer): TArea;
    Begin
    If (i <= High(A)) and (A[i].Kind <> xkNil) Then
      Begin
      If A[i].Kind = xkNum Then
        Result := AreaFor(IntToStr(Round(A[i].N)))
      Else
        Result := AreaFor(A[i].S);
      End
    Else
      Result := Cur;
    End;

  Begin
  Result := True;
  R := VNil;
  If Nm = 'EOF' Then
    Begin
    Ar := AreaArg(0);
    R := VLogic((Ar <> Nil) and Ar.Used and Ar.Eof);
    End
  Else If Nm = 'BOF' Then
    Begin
    Ar := AreaArg(0);
    R := VLogic((Ar <> Nil) and Ar.Used and Ar.Bof);
    End
  Else If Nm = 'FOUND' Then
    Begin
    Ar := AreaArg(0);
    R := VLogic((Ar <> Nil) and Ar.Used and Ar.Found);
    End
  Else If Nm = 'RECNO' Then
    Begin
    Ar := AreaArg(0);
    If (Ar <> Nil) and Ar.Used Then R := VInt(Ar.RecNo) Else R := VInt(0);
    End
  Else If (Nm = 'RECCOUNT') or (Nm = 'LASTREC') Then
    Begin
    Ar := AreaArg(0);
    If (Ar <> Nil) and Ar.Used Then R := VInt(Ar.RecCount) Else R := VInt(0);
    End
  Else If Nm = 'DELETED' Then
    Begin
    Ar := AreaArg(0);
    R := VLogic((Ar <> Nil) and Ar.Used and Not Ar.Eof and Ar.DB^.IsCurrRecDeleted);
    End
  Else If Nm = 'FCOUNT' Then
    Begin
    Ar := AreaArg(0);
    If (Ar <> Nil) and Ar.Used Then R := VInt(Ar.FieldCount) Else R := VInt(0);
    End
  Else If Nm = 'FIELD' Then
    Begin
    Ar := AreaArg(1);
    k := Round(A[0].N);
    If (Ar <> Nil) and Ar.Used and (k >= 1) and (k <= Ar.FieldCount) Then
      R := VChar(UpperS(Ar.FieldNameOf(k)))
    Else
      R := VChar('');
    End
  Else If (Nm = 'FIELDTYPE') or (Nm = 'FIELDSIZE') or (Nm = 'FIELDDECI') Then
    Begin
    Ar := AreaArg(1);
    k := Round(A[0].N);
    If (Ar <> Nil) and Ar.Used and (k >= 1) and (k <= Ar.FieldCount) Then
      Begin
      If Nm = 'FIELDTYPE' Then R := VChar(Ar.FieldType(k))
      Else If Nm = 'FIELDSIZE' Then R := VInt(Ar.FieldLen(k))
      Else R := VInt(Ar.FieldDec(k));
      End
    Else
      If Nm = 'FIELDTYPE' Then R := VChar('') Else R := VInt(0);
    End
  Else If Nm = 'DBSTRUCT' Then
    Begin
    Ar := AreaArg(0);
    R := VArray(0);
    If (Ar <> Nil) and Ar.Used Then
      Begin
      R := VArray(Ar.FieldCount);
      For k := 1 to Ar.FieldCount Do
        Begin
        TXArray(R.Obj.Instance).Items[k - 1] := VArray(4);
        With TXArray(TXArray(R.Obj.Instance).Items[k - 1].Obj.Instance) Do
          Begin
          Items[0] := VChar(UpperS(Ar.FieldNameOf(k)));
          Items[1] := VChar(Ar.FieldType(k));
          Items[2] := VInt(Ar.FieldLen(k));
          Items[3] := VInt(Ar.FieldDec(k));
          End;
        End;
      End;
    End
  Else If Nm = 'FIELDNAME' Then
    Begin
    Ar := AreaArg(1);
    k := Round(A[0].N);
    If (Ar <> Nil) and Ar.Used and (k >= 1) and (k <= Ar.FieldCount) Then
      R := VChar(UpperS(Ar.FieldNameOf(k)))
    Else
      R := VChar('');
    End
  Else If Nm = 'FIELDPOS' Then
    Begin
    Ar := Cur;
    If Ar.Used Then R := VInt(Ar.FieldIndex(UpperS(RTrimS(A[0].S)))) Else R := VInt(0);
    End
  Else If Nm = 'FIELDGET' Then
    Begin
    Ar := Cur;
    k := Round(A[0].N);
    If Ar.Used and (k >= 1) and (k <= Ar.FieldCount) Then R := Ar.GetFieldVal(k) Else R := VNil;
    End
  Else If Nm = 'FIELDPUT' Then
    Begin
    Ar := Cur;
    k := Round(A[0].N);
    If Ar.Used and (k >= 1) and (k <= Ar.FieldCount) Then
      Begin
      StoreField(Ar, k, A[1]);
      R := A[1];
      End;
    End
  Else If (Nm = 'DBCREATE') and (Length(A) >= 2) and (A[1].Kind = xkArray) Then
    Begin
    DBCreateFromArray(A[0].S, A[1]);
    R := VLogic(True);
    End
  Else If Nm = 'BREAK' Then
    Begin
    EB := EXBreak.Create('BREAK');
    If Length(A) > 0 Then EB.Val := A[0] Else EB.Val := VNil;
    Raise EB;
    End
  Else If Nm = 'ERRORNEW' Then
    Begin
    O_ := TXRecord.Create;                                  { an error object with nothing filled in, as Harbour's ErrorNew() }
    O_.SetMember('ARGS', VNil);
    O_.SetMember('CARGO', VNil);
    O_.SetMember('DESCRIPTION', VChar(''));
    O_.SetMember('FILENAME', VChar(''));
    O_.SetMember('GENCODE', VInt(0));
    O_.SetMember('OPERATION', VChar(''));
    O_.SetMember('OSCODE', VInt(0));
    O_.SetMember('SEVERITY', VInt(0));
    O_.SetMember('SUBCODE', VInt(0));
    O_.SetMember('SUBSYSTEM', VChar(''));
    O_.SetMember('TRIES', VInt(0));
    O_.SetMember('CANDEFAULT', VLogic(False));
    O_.SetMember('CANRETRY', VLogic(False));
    O_.SetMember('CANSUBSTITUTE', VLogic(False));
    R := VNil;
    R.Kind := xkObject;
    R.Obj := O_;
    End
  Else If Nm = 'ERRORBLOCK' Then
    Begin
    R := ErrBlock;
    If R.Kind <> xkBlock Then
      R := EvalText('{|e| NIL}', Self);              { the default handler: a block that does nothing here }
    If (Length(A) >= 1) and (A[0].Kind = xkBlock) Then
      ErrBlock := A[0];
    End
  Else If (Nm = 'FERASE') and (Length(A) >= 1) Then
    Begin
    If DeleteFile(A[0].S) Then R := VNum(0) Else R := VNum(-1);
    End
  Else If (Nm = 'FRENAME') and (Length(A) >= 2) Then
    Begin
    If RenameFile(A[0].S, A[1].S) Then R := VNum(0) Else R := VNum(-1);
    End
  Else If (Nm = 'MEMOREAD') and (Length(A) >= 1) Then
    Begin
    R := VChar(ReadWholeFile(A[0].S));
    End
  Else If ((Nm = 'MEMOWRIT') or (Nm = 'MEMOWRITE')) and (Length(A) >= 2) Then
    R := VLogic(WriteWholeFile(A[0].S, A[1].S))
  Else If Nm = 'ALIAS' Then
    Begin
    Ar := AreaArg(0);
    If (Ar <> Nil) and Ar.Used Then R := VChar(Ar.Alias) Else R := VChar('');
    End
  Else If Nm = 'SELECT' Then
    Begin
    If (Length(A) > 0) and (A[0].Kind = xkChar) Then
      Begin
      Ar := AreaFor(A[0].S);
      If Ar = Nil Then R := VInt(0) Else R := VInt(Ar.Num);
      End
    Else
      R := VInt(CurArea);
    End
  Else If Nm = 'USED' Then
    Begin
    Ar := AreaArg(0);
    R := VLogic((Ar <> Nil) and Ar.Used);
    End
  Else If Nm = 'DBF' Then
    Begin
    Ar := AreaArg(0);
    If (Ar <> Nil) and Ar.Used Then R := VChar(UpperS(Ar.FileName) + '.DBF') Else R := VChar('');
    End
  Else If Nm = 'RECSIZE' Then
    Begin
    If Cur.Used Then R := VInt(Cur.DB^.RecordSize) Else R := VInt(0);
    End
  Else If Nm = 'INDEXORD' Then
    R := VInt(Cur.Ord)
  Else If Nm = 'INDEXKEY' Then
    Begin
    Ar := Cur;
    k := Ar.Ord;
    If (Length(A) > 0) and (A[0].Kind = xkNum) and (Round(A[0].N) > 0) Then
      k := Round(A[0].N);
    If (k >= 1) and (k <= Length(Ar.Orders)) Then
      Begin
      Ar.Orders[k - 1].Ix^.SelectTag(Ar.Orders[k - 1].Tag);
      R := VChar(Ar.Orders[k - 1].Ix^.GetKeyExpr);
      End
    Else
      R := VChar('');
    End
  Else If Nm = 'FILE' Then
    R := VLogic(mfFileExists(A[0].S))
  Else If (Nm = 'QOUT') or (Nm = 'QQOUT') Then
    Begin
    If Nm = 'QOUT' Then
      NewLine;
    Txt := '';
    For i := 0 to High(A) Do
      Begin
      If i > 0 Then
        Txt := Txt + ' ';
      Txt := Txt + ValToText(A[i]);
      End;
    PutText(Txt);
    R := VNil;
    End
  Else If Nm = 'ERROR' Then
    R := VInt(ErrCode)
  Else If Nm = 'MESSAGE' Then
    R := VChar(LastErr)
  Else If (Nm = 'PROGRAM') or (Nm = 'PROCNAME') Then
    Begin
    If (Nm = 'PROGRAM') and (ErrProc <> '') Then
      R := VChar(ErrProc)
    Else
      If CurProc <> Nil Then R := VChar(CurProc.Name) Else R := VChar('')
    End
  Else If (Nm = 'LINENO') or (Nm = 'PROCLINE') Then
    Begin
    If (Nm = 'LINENO') and (ErrLine > 0) Then
      R := VInt(ErrLine)
    Else
      R := VInt(CurLine);
    End
  Else If Nm = 'PCOUNT' Then
    R := VInt(PCount)
  Else If (Nm = 'DBGOTOP') or (Nm = 'GOTOP') Then
    Begin
    If Cur.Used Then GoTopF(Self, Cur);
    R := VLogic(True);
    End
  Else If Nm = 'DBGOBOTTOM' Then
    Begin
    If Cur.Used Then GoBottomF(Self, Cur);
    R := VLogic(True);
    End
  Else If Nm = 'DBSKIP' Then
    Begin
    If Cur.Used Then
      Begin
      If Length(A) > 0 Then k := Round(A[0].N) Else k := 1;
      SkipF(Self, Cur, k);
      End;
    R := VLogic(True);
    End
  Else If Nm = 'DBGOTO' Then
    Begin
    If Cur.Used Then Cur.GoRec(Round(A[0].N));
    R := VLogic(True);
    End
  Else If Nm = 'GETENV' Then
    R := VChar(GetEnvironmentVariable(A[0].S))
  Else If Nm = 'OS' Then
    R := VChar({$IFDEF WINDOWS}'Windows'{$ELSE}'Linux'{$ENDIF})
  Else If Nm = 'VERSION' Then
    R := VChar('MKDBF xBase interpreter 0.1')
  Else If (Nm = 'CURDIR') Then
    R := VChar(GetCurrentDir)
  Else If Nm = 'MEMVARGET' Then
    Begin
    If Not GetVar(UpperS(A[0].S), R) Then R := VNil;
    End
  Else
    Result := False;
  k := 0;
  S := '';
  Saved := 0;
  If Saved <> 0 Then;
  End;

Function TXInterp.CallFunction(Const Nm: String; Var Args: Array of TXVal; Out R: TXVal): Boolean;
  Var
    P: TXProc;
    A2: Array of TXVal;
    i: Integer;
    Path: String;

  Begin
  Try
    If BuiltinCall(Self, Nm, Args, R) Then
      Begin
      SetLength(RefOut, 0);                { a block run by AEVAL may have left its own }
      Result := True;
      Exit;
      End;
    If DbFunc(Nm, Args, R) Then
      Begin
      SetLength(RefOut, 0);
      Result := True;
      Exit;
      End;
    If ScrFunc(Nm, Args, R) Then
      Begin
      SetLength(RefOut, 0);
      Result := True;
      Exit;
      End;
    If LibFunc(Nm, Args, R) Then
      Begin
      If (Nm <> 'FREAD') and (Nm <> 'HB_JSONDECODE') Then
        SetLength(RefOut, 0);
      Result := True;
      Exit;
      End;
  Except
    On EAccessViolation Do                { too few arguments for a function that reads them by position }
      XError('Argument error in ' + Nm, 1099);
  End;
  P := FindProc(Nm);
  If P = Nil Then
    P := TryLoadProc(Nm);
  If P = Nil Then
    Begin
    Result := False;
    Exit;
    End;
  SetLength(A2, Length(Args));
  For i := 0 to High(Args) Do
    A2[i] := Args[i];
  R := RunProc(P, A2);
  Result := True;
  End;

{ look for NAME.PRG for DO NAME and for calls of functions not loaded yet }
Function TXInterp.TryLoadProc(Const Nm: String): TXProc;
  Var
    Dirs: TStringList;
    i, k: Integer;
    F: String;
    Names: Array[0..2] of String;

  Begin
  Result := Nil;
  Dirs := TStringList.Create;
  Try
    Dirs.Add('');
    If DefaultDir <> '' Then
      Dirs.Add(IncludeTrailingPathDelimiter(DefaultDir));
    k := 1;
    While k <= Length(SearchPath) Do
      Begin
      i := k;
      While (i <= Length(SearchPath)) and (SearchPath[i] <> ';') and (SearchPath[i] <> ',') Do
        Inc(i);
      If i > k Then
        Dirs.Add(IncludeTrailingPathDelimiter(Copy(SearchPath, k, i - k)));
      k := i + 1;
      End;
    Names[0] := Nm + '.prg';
    Names[1] := LowerCase(Nm) + '.prg';
    Names[2] := UpperCase(Nm) + '.PRG';
    For i := 0 to Dirs.Count - 1 Do
      For k := 0 to 2 Do
        Begin
        F := Dirs[i] + Names[k];
        If FileExists(F) Then
          Begin
          LoadFile(F);
          Result := FindProc(Nm);
          If Result = Nil Then
            Result := FindProc('$MAIN:' + UpperCase(F));
          Exit;
          End;
        End;
  Finally
    Dirs.Free;
  End;
  End;
