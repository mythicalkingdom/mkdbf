{ xbexec.inc - loading programs, variables, the statement loop.  Part of XBRun. }

Const
  MaxVars = 100000;

Constructor TXInterp.Create;
  Var
    i: Integer;

  Begin
  Inherited Create;
  Procs := TStringList.Create;
  Procs.Sorted := True;
  Procs.Duplicates := dupIgnore;
  MainProcs := TList.Create;
  FileStatics := TList.Create;
  PreDefs := TPreDefs.Create;
  For i := 1 to 250 Do
    Begin
    Areas[i] := TArea.Create;
    Areas[i].Num := i;
    End;
  CurArea := 1;
  Level := 0;
  VCount := 0;
  VTop := TStringList.Create;
  VTop.Sorted := True;
  VTop.Duplicates := dupIgnore;
  PubNames := TStringList.Create;
  PubNames.Sorted := True;
  HaltOnError := True;
  Gets := TList.Create;
  Prompts := TList.Create;
  MessageRow := -1;
  DefaultDir := '';
  SearchPath := '';
  End;

Destructor TXInterp.Destroy;
  Var
    i: Integer;

  Begin
  For i := 1 to 250 Do
    Areas[i].Free;
  For i := 0 to Procs.Count - 1 Do
    ; { procedures are owned by MainProcs / ProcList }
  For i := 0 to MainProcs.Count - 1 Do
    TXProc(MainProcs[i]).Free;
  For i := 0 to Procs.Count - 1 Do
    If Procs.Objects[i] <> Nil Then
      If MainProcs.IndexOf(Procs.Objects[i]) < 0 Then
        Procs.Objects[i].Free;
  ClearGets;
  Gets.Free;
  Prompts.Free;
  FreeAndNil(Scr);
  Procs.Free;
  MainProcs.Free;
  For i := 0 to FileStatics.Count - 1 Do
    TXStatics(FileStatics[i]).Free;
  FileStatics.Free;
  For i := 0 to 63 Do
    FileH[i].Free;
  PreDefs.Free;
  VTop.Free;
  PubNames.Free;
  Inherited Destroy;
  End;

{ ---------------- variables ---------------- }

Function TXInterp.FindVar(Const Nm: String): Integer;
  Var
    k: Integer;
    Act: Int64;

  Begin
  k := VTop.IndexOf(Nm);
  If k < 0 Then
    Result := -1
  Else
    Begin
    Result := PtrInt(VTop.Objects[k]);
    If VDead[Result] Then
      Begin
      Result := -1;
      Exit;
      End;
    { a LOCAL is seen only by the call that made it (and by the blocks made in it) }
    Act := Activation;
    While (Result >= 0) and (VLocal[Result] <> 0) and ((VLocal[Result] <> Act) or NoLocals) Do
      Result := VPrev[Result];
    End;
  End;

Procedure TXInterp.Declare(Const Nm: String; Const V: TXVal; Pub: Boolean);
  Var
    i, k: Integer;

  Begin
  If Pub Then
    Begin
    k := PubNames.IndexOf(Nm);
    If k >= 0 Then
      PubVals[PtrInt(PubNames.Objects[k])] := V
    Else
      Begin
      SetLength(PubVals, Length(PubVals) + 1);
      PubVals[High(PubVals)] := V;
      PubNames.AddObject(Nm, TObject(PtrInt(High(PubVals))));
      End;
    Exit;
    End;
  i := VCount;
  If i >= Length(VName) Then
    Begin
    SetLength(VName, i * 2 + 64);
    SetLength(VVal, i * 2 + 64);
    SetLength(VPrev, i * 2 + 64);
    SetLength(VLevel, i * 2 + 64);
    SetLength(VDead, i * 2 + 64);
    SetLength(VLocal, i * 2 + 64);
    End;
  VDead[i] := False;
  If NextLocal Then
    VLocal[i] := Activation
  Else
    VLocal[i] := 0;
  NextLocal := False;
  VName[i] := Nm;
  VVal[i] := V;
  VLevel[i] := Level;
  k := VTop.IndexOf(Nm);
  If k >= 0 Then
    Begin
    VPrev[i] := PtrInt(VTop.Objects[k]);
    VTop.Objects[k] := TObject(PtrInt(i));
    End
  Else
    Begin
    VPrev[i] := -1;
    VTop.AddObject(Nm, TObject(PtrInt(i)));
    End;
  Inc(VCount);
  End;

{ DOS style masks: * any run, ? any one character }
Function MaskMatch(Const Mask, Nm: String; i: Integer = 1; j: Integer = 1): Boolean;
  Begin
  While i <= Length(Mask) Do
    Begin
    If Mask[i] = '*' Then
      Begin
      Result := True;
      For j := j to Length(Nm) + 1 Do
        If MaskMatch(Mask, Nm, i + 1, j) Then
          Exit;
      Result := False;
      Exit;
      End;
    If (j > Length(Nm)) or ((Mask[i] <> '?') and (Mask[i] <> Nm[j])) Then
      Begin
      Result := False;
      Exit;
      End;
    Inc(i);
    Inc(j);
    End;
  Result := j > Length(Nm);
  End;

{ RELEASE name: the variable that is visible is gone; one it hid comes back }
Procedure TXInterp.ReleaseVar(Const Nm: String);
  Var
    k: Integer;

  Begin
  k := VTop.IndexOf(Nm);
  If (k >= 0) and Not VDead[PtrInt(VTop.Objects[k])] Then
    VDead[PtrInt(VTop.Objects[k])] := True              { gone until the procedure that made it returns }
  Else
    Begin
    k := PubNames.IndexOf(Nm);
    If k >= 0 Then
      PubNames.Delete(k);
    End;
  End;

Procedure TXInterp.ReleaseAll(Const Mask: String; Except_: Boolean; All: Boolean);
  Var
    i: Integer;
    Names: TStringList;

  Begin
  Names := TStringList.Create;
  Try
    For i := 0 to VTop.Count - 1 Do
      Names.Add(VTop[i]);
    { PUBLIC variables stay, as in Harbour (dBase releases them too) }
    For i := 0 to Names.Count - 1 Do
      If All or (MaskMatch(Mask, Names[i]) <> Except_) Then
        ReleaseVar(Names[i]);
  Finally
    Names.Free;
  End;
  End;

Procedure TXInterp.ReleaseLevel(L: Integer);
  Var
    k, i: Integer;

  Begin
  While (VCount > 0) and (VLevel[VCount - 1] >= L) Do
    Begin
    i := VCount - 1;
    k := VTop.IndexOf(VName[i]);
    If (k >= 0) and (PtrInt(VTop.Objects[k]) = i) Then      { not one RELEASE already took away }
      Begin
      If VPrev[i] >= 0 Then
        VTop.Objects[k] := TObject(PtrInt(VPrev[i]))
      Else
        VTop.Delete(k);
      End;
    VName[i] := '';
    VVal[i] := VNil;
    Dec(VCount);
    End;
  End;

{ a STATIC of the running procedure or of its file: the store that holds it, and the place in it }
Function TXInterp.FindStatic(Const Nm: String; Out St: TXStatics): Integer;
  Begin
  Result := -1;
  St := Nil;
  If CurProc = Nil Then
    Exit;
  If CurProc.Statics <> Nil Then
    Begin
    Result := CurProc.Statics.IndexOf(Nm);
    If Result >= 0 Then
      Begin
      St := CurProc.Statics;
      Exit;
      End;
    End;
  If CurProc.FileStatics <> Nil Then
    Begin
    Result := CurProc.FileStatics.IndexOf(Nm);
    If Result >= 0 Then
      St := CurProc.FileStatics;
    End;
  End;

Function TXInterp.GetVar(Const Nm: String; Out V: TXVal): Boolean;
  Var
    i, k: Integer;
    St: TXStatics;

  Begin
  k := FindStatic(Nm, St);
  If k >= 0 Then
    Begin
    V := St.Vals[k];
    Result := True;
    Exit;
    End;
  i := FindVar(Nm);
  If i >= 0 Then
    Begin
    V := VVal[i];
    Result := True;
    Exit;
    End;
  k := PubNames.IndexOf(Nm);
  If k >= 0 Then
    Begin
    V := PubVals[PtrInt(PubNames.Objects[k])];
    Result := True;
    Exit;
    End;
  V := VNil;
  Result := False;
  End;

Procedure TXInterp.SetVar(Const Nm: String; Const V: TXVal);
  Var
    i, k: Integer;
    St: TXStatics;

  Begin
  k := FindStatic(Nm, St);
  If k >= 0 Then
    Begin
    St.Vals[k] := V;
    Exit;
    End;
  i := FindVar(Nm);
  If i >= 0 Then
    Begin
    VVal[i] := V;
    Exit;
    End;
  k := PubNames.IndexOf(Nm);
  If k >= 0 Then
    Begin
    PubVals[PtrInt(PubNames.Objects[k])] := V;
    Exit;
    End;
  Declare(Nm, V, False);
  End;

{ ---------------- output ---------------- }

Procedure TXInterp.PutText(Const S: AnsiString);
  Var
    i, p: Integer;

  Begin
  If S = '' Then
    Exit;
  If Scr <> Nil Then
    Begin
    Scr.Write(S);
    OutCol := Scr.Col;
    Exit;
    End;
  Write(S);
  p := 0;
  For i := Length(S) downto 1 Do
    If S[i] = #10 Then
      Begin
      p := i;
      Break;
      End;
  If p > 0 Then
    OutCol := Length(S) - p
  Else
    OutCol := OutCol + Length(S);
  End;

Procedure TXInterp.NewLine;
  Begin
  If Scr <> Nil Then
    Begin
    Scr.NewLine;
    Scr.Flush;
    OutCol := 0;
    Exit;
    End;
  WriteLn;
  OutCol := 0;
  End;

{ ---------------- areas ---------------- }

Function TXInterp.Cur: TArea;
  Begin
  Result := Areas[CurArea];
  If RelOn[CurArea] Then
    SyncRel(Result);
  End;

{ A child area follows its parent: when the parent record has changed since the last time, the child
  is positioned again (SEEK on its controlling order, or the record number when it has none). }
Procedure TXInterp.SyncRel(A: TArea);
  Var
    n, Saved: Integer;
    P: TArea;
    V: TXVal;

  Begin
  n := A.Num;
  If (n < 1) or Not RelOn[n] or RelBusy[n] Then
    Exit;
  P := Areas[RelParent[n]];
  If Not P.Used or Not A.Used or (A.Alias <> RelAlias[n]) Then
    Begin
    RelOn[n] := False;
    Exit;
    End;
  RelBusy[n] := True;
  Try
    If RelOn[P.Num] Then
      SyncRel(P);
    If (P.RecNo = RelLast[n]) and (P.Eof = (RelLast[n] > P.RecCount)) and (RelLast[n] >= 0) Then
      Exit;
    RelLast[n] := P.RecNo;
    If P.Eof Then
      Begin
      A.GoRec(A.RecCount + 1);
      A.Found := False;
      Exit;
      End;
    Saved := CurArea;
    CurArea := P.Num;
    Try
      V := Eval(RelE[n], Self);
    Finally
      CurArea := Saved;
    End;
    If A.Ord > 0 Then
      A.SeekVal(V, False)
    Else
      If V.Kind = xkNum Then
        Begin
        A.GoRec(Round(V.N));
        A.Found := Not A.Eof;
        End
      Else
        Begin
        A.GoRec(A.RecCount + 1);
        A.Found := False;
        End;
  Finally
    RelBusy[n] := False;
  End;
  End;

{ SET SKIP: a SKIP of the parent first goes on through the records of the child that match it.
  True when the child had another one, so the parent stays where it is. }
Function TXInterp.SkipChild(Parent: TArea): Boolean;
  Var
    i, Saved: Integer;
    C: TArea;
    KP, KC: TXVal;
    Nd: TXNode;

  Begin
  Result := False;
  For i := 1 to 250 Do
    If RelOn[i] and RelSkip[i] and (RelParent[i] = Parent.Num) Then
      Begin
      C := Areas[i];
      SyncRel(C);
      If C.Eof or (C.Ord = 0) Then
        Continue;
      C.SkipRaw(1);
      If C.Eof Then
        Continue;
      Saved := CurArea;
      Nd := ParseExpression(C.CurrentKeyExpr);
      Try
        CurArea := C.Num;
        KC := Eval(Nd, Self);
        CurArea := Parent.Num;
        KP := Eval(RelE[i], Self);
      Finally
        CurArea := Saved;
        Nd.Free;
      End;
      If ValEqual(KC, KP, False) Then
        Begin
        Result := True;
        Exit;
        End;
      RelLast[i] := -1;                          { no more: it is positioned again for the next parent record }
      End;
  End;

Procedure TXInterp.ClearRelations(Parent: Integer);
  Var
    i: Integer;

  Begin
  For i := 1 to 250 Do
    If RelOn[i] and ((Parent = 0) or (RelParent[i] = Parent) or (i = Parent)) Then
      Begin
      RelOn[i] := False;
      FreeAndNil(RelE[i]);
      End;
  End;

{ SET RELATION TO expr INTO alias [, expr INTO alias] [ADDITIVE] ; SET RELATION TO clears }
Procedure TXInterp.SetRelation(S: TXStmt);
  Var
    i, n: Integer;
    C: TArea;

  Begin
  If Pos(' ADDITIVE ', S.Opts) = 0 Then
    Begin
    For i := 1 to 250 Do
      If RelOn[i] and (RelParent[i] = CurArea) Then
        Begin
        RelOn[i] := False;
        FreeAndNil(RelE[i]);
        End;
    End;
  For i := 0 to (Length(S.Names) - 1) div 2 - 1 Do
    Begin
    C := AreaFor(S.Names[2 * i + 1]);
    If (C = Nil) or Not C.Used Then
      XError('Alias does not exist: ' + S.Names[2 * i + 1], 1002);
    n := C.Num;
    If n = CurArea Then
      XError('A work area cannot be related to itself', 1);
    RelOn[n] := True;
    RelParent[n] := CurArea;
    RelAlias[n] := C.Alias;
    FreeAndNil(RelE[n]);
    RelE[n] := ParseExpression(S.Names[2 * i + 2]);       { its own copy: the statement may run again }
    RelLast[n] := -1;
    End;
  End;

Function TXInterp.AreaFor(Const Alias: String): TArea;
  Begin
  Result := AreaRaw(Alias);
  If (Result <> Nil) and RelOn[Result.Num] Then
    SyncRel(Result);
  End;

Function TXInterp.AreaRaw(Const Alias: String): TArea;
  Var
    i, n: Integer;
    U: String;

  Begin
  Result := Nil;
  U := UpperS(Alias);
  If IsDigits(U) Then
    Begin
    n := StrToInt(U);
    If n = 0 Then
      Begin
      For i := 1 to 250 Do
        If Not Areas[i].Used Then
          Begin
          Result := Areas[i];
          Exit;
          End;
      End
    Else
      If (n >= 1) and (n <= 250) Then
        Result := Areas[n];
    Exit;
    End;
  For i := 1 to 250 Do
    If Areas[i].Used and (Areas[i].Alias = U) Then
      Begin
      Result := Areas[i];
      Exit;
      End;
  If (Length(U) = 1) and (U[1] in ['A'..'J']) Then
    Result := Areas[Ord(U[1]) - 64];
  End;

{ ---------------- context ---------------- }

Function TXInterp.LookupName(Const Nm: String; Out V: TXVal): Boolean;
  Var
    A: TArea;
    k: Integer;

  Begin
  A := Cur;
  If A.Used Then
    Begin
    k := A.FieldIndex(Nm);
    If k > 0 Then
      Begin
      V := A.GetFieldVal(k);
      Result := True;
      Exit;
      End;
    End;
  Result := GetVar(Nm, V);
  End;

Function TXInterp.LookupAlias(Const Alias, Fld: String; Out V: TXVal): Boolean;
  Var
    A: TArea;
    k: Integer;

  Begin
  Result := False;
  If (Alias = 'M') or (Alias = 'MEMVAR') Then
    Begin
    Result := GetVar(Fld, V);
    Exit;
    End;
  If (Alias = 'FIELD') or (Alias = '_FIELD') Then
    A := Cur
  Else
    A := AreaFor(Alias);
  If (A = Nil) or Not A.Used Then
    XError('Alias does not exist: ' + Alias, 1002);
  k := A.FieldIndex(Fld);
  If k = 0 Then
    Exit;
  V := A.GetFieldVal(k);
  Result := True;
  End;

{ c:__enumIndex() / __enumValue() / __enumBase() for the variable c of a FOR EACH that is running }
Function TXInterp.EnumQuery(Const VarName, Member: String; Out V: TXVal): Boolean;
  Var
    k: Integer;
    U: String;

  Begin
  Result := False;
  V := VNil;
  U := UpperS(VarName);
  For k := EnumCnt - 1 downto 0 Do
    If EnumNm[k] = U Then
      Begin
      If Member = '__ENUMINDEX' Then
        V := VInt(EnumIdx[k])
      Else
        If (Member = '__ENUMKEY') and (EnumBase[k].Kind = xkHash) Then
          V := VHashOf(EnumBase[k]).Keys[EnumIdx[k] - 1]
        Else
        If Member = '__ENUMBASE' Then
          V := EnumBase[k]
        Else
          If Member = '__ENUMVALUE' Then
            Begin
            If Not GetVar(U, V) Then
              Exit;
            End
          Else
            Exit;
      Result := True;
      Exit;
      End;
  End;

Function TXInterp.EvalIn(Const Alias: String; N: TXNode): TXVal;
  Var
    A: TArea;
    Saved: Integer;

  Begin
  A := AreaFor(Alias);
  If A = Nil Then
    XError('Alias does not exist: ' + Alias, 1002);
  Saved := CurArea;
  CurArea := A.Num;
  Try
    Result := Eval(N, Self);
  Finally
    CurArea := Saved;
  End;
  End;

Function TXInterp.EvalN(N: TXNode): TXVal;
  Begin
  Result := Eval(N, Self);
  End;

Function TXInterp.EvalStr(N: TXNode): String;
  Var
    V: TXVal;

  Begin
  V := Eval(N, Self);
  If V.Kind <> xkChar Then
    XError('character value expected', 1099);
  Result := V.S;
  End;

Function TXInterp.EvalCond(N: TXNode): Boolean;
  Var
    V: TXVal;

  Begin
  V := Eval(N, Self);
  If V.Kind <> xkLogic Then
    XError('Data type mismatch: logical expression expected', 1066);
  Result := V.B;
  End;

{ ---------------- loading ---------------- }

Function TXInterp.FindProc(Const Nm: String): TXProc;
  Var
    k: Integer;

  Begin
  Result := Nil;
  k := Procs.IndexOf(UpperCase(Nm));
  If k >= 0 Then
    Result := TXProc(Procs.Objects[k]);
  End;

Type
  TOpen = Record
    Kind: Char;                      { I if, W while, F for, C case }
    Start: Integer;
    Branches: Array of Integer;
    Loops: Array of Integer;
    End;

Procedure LinkProc(P: TXProc);
  Var
    St: Array of TOpen;
    Sp, i, j, b, Last: Integer;
    S: TXStmt;

  Procedure Push(K: Char; Start: Integer);
    Begin
    If Sp >= Length(St) Then
      SetLength(St, Sp * 2 + 8);
    St[Sp].Kind := K;
    St[Sp].Start := Start;
    SetLength(St[Sp].Branches, 1);
    St[Sp].Branches[0] := Start;
    SetLength(St[Sp].Loops, 0);
    Inc(Sp);
    End;

  Function LoopTop: Integer;
    Var
      k: Integer;

    Begin
    Result := -1;
    For k := Sp - 1 downto 0 Do
      If St[k].Kind in ['W', 'F'] Then
        Begin
        Result := k;
        Exit;
        End;
    End;

  Function ExitTop: Integer;                        { EXIT also leaves a SWITCH }
    Var
      k: Integer;

    Begin
    Result := -1;
    For k := Sp - 1 downto 0 Do
      If St[k].Kind in ['W', 'F', 'K'] Then
        Begin
        Result := k;
        Exit;
        End;
    End;

  Procedure Fail(L: Integer; Const Msg: String);
    Begin
    XError(Msg + ' (line ' + IntToStr(L) + ')', 1);
    End;

  Begin
  Sp := 0;
  SetLength(St, 8);
  For i := 0 to High(P.Stmts) Do
    Begin
    S := P.Stmts[i];
    { a bare END closes whatever is open }
    If (S.Kind = skNop) and (S.Opts = 'END') Then
      Begin
      If Sp = 0 Then
        Fail(S.Line, 'END without an open construct');
      Case St[Sp - 1].Kind Of
        'I': S.Kind := skEndIf;
        'W': S.Kind := skEndDo;
        'F': S.Kind := skNext;
        'C': S.Kind := skEndCase;
        'S': S.Kind := skEndSeq;
        'K': S.Kind := skEndSwitch;
      End;
      End;
    Case S.Kind Of
      skBegin: Push('S', i);
      skRecover:
        Begin
        If (Sp = 0) or (St[Sp - 1].Kind <> 'S') Then
          Fail(S.Line, 'RECOVER without BEGIN SEQUENCE');
        P.Stmts[St[Sp - 1].Start].Jump := i;
        St[Sp - 1].Branches[0] := i;
        End;
      skEndSeq:
        Begin
        If (Sp = 0) or (St[Sp - 1].Kind <> 'S') Then
          Fail(S.Line, 'END SEQUENCE without BEGIN SEQUENCE');
        j := St[Sp - 1].Start;
        P.Stmts[j].Jump2 := i;
        If St[Sp - 1].Branches[0] = j Then
          P.Stmts[j].Jump := i                         { no RECOVER }
        Else
          P.Stmts[St[Sp - 1].Branches[0]].Jump := i;
        Dec(Sp);
        End;
      skSwitch: Push('K', i);
      skCase, skOtherwise:
        If (Sp > 0) and (St[Sp - 1].Kind = 'K') Then
          Begin
          If S.Kind = skCase Then S.Kind := skSwCase Else S.Kind := skSwOther;
          P.Stmts[St[Sp - 1].Branches[High(St[Sp - 1].Branches)]].Jump := i;     { the chain of cases }
          SetLength(St[Sp - 1].Branches, Length(St[Sp - 1].Branches) + 1);
          St[Sp - 1].Branches[High(St[Sp - 1].Branches)] := i;
          End
        Else
          Begin
          If (Sp = 0) or (St[Sp - 1].Kind <> 'C') Then
            Fail(S.Line, 'CASE without DO CASE');
          P.Stmts[St[Sp - 1].Branches[High(St[Sp - 1].Branches)]].Jump := i;
          SetLength(St[Sp - 1].Branches, Length(St[Sp - 1].Branches) + 1);
          St[Sp - 1].Branches[High(St[Sp - 1].Branches)] := i;
          End;
      skEndSwitch:
        Begin
        If (Sp = 0) or (St[Sp - 1].Kind <> 'K') Then
          Fail(S.Line, 'ENDSWITCH without SWITCH');
        P.Stmts[St[Sp - 1].Branches[High(St[Sp - 1].Branches)]].Jump := i;
        For b := 0 to High(St[Sp - 1].Loops) Do
          P.Stmts[St[Sp - 1].Loops[b]].Jump := i + 1;
        Dec(Sp);
        End;
      skIf: Push('I', i);
      skDoCase: Push('C', i);
      skWhile: Push('W', i);
      skFor: Push('F', i);
      skElseIf, skElse:
        Begin
        If (Sp = 0) or (St[Sp - 1].Kind <> 'I') Then
          Fail(S.Line, 'ELSE without IF');
        P.Stmts[St[Sp - 1].Branches[High(St[Sp - 1].Branches)]].Jump := i;
        SetLength(St[Sp - 1].Branches, Length(St[Sp - 1].Branches) + 1);
        St[Sp - 1].Branches[High(St[Sp - 1].Branches)] := i;
        End;
      skEndIf, skEndCase:
        Begin
        If (Sp = 0) or ((S.Kind = skEndIf) and (St[Sp - 1].Kind <> 'I')) or
           ((S.Kind = skEndCase) and (St[Sp - 1].Kind <> 'C')) Then
          Fail(S.Line, 'ENDIF / ENDCASE without a matching open construct');
        Last := High(St[Sp - 1].Branches);
        P.Stmts[St[Sp - 1].Branches[Last]].Jump := i;
        For b := 1 to Last Do
          P.Stmts[St[Sp - 1].Branches[b]].Jump2 := i;
        Dec(Sp);
        End;
      skLoop, skExit:
        Begin
        If S.Kind = skExit Then j := ExitTop Else j := LoopTop;
        If j < 0 Then
          Fail(S.Line, 'LOOP / EXIT outside a loop');
        SetLength(St[j].Loops, Length(St[j].Loops) + 1);
        St[j].Loops[High(St[j].Loops)] := i;
        End;
      skEndDo, skNext:
        Begin
        If (Sp = 0) or ((S.Kind = skEndDo) and (St[Sp - 1].Kind <> 'W')) or
           ((S.Kind = skNext) and (St[Sp - 1].Kind <> 'F')) Then
          Fail(S.Line, 'ENDDO / NEXT without a matching loop');
        j := St[Sp - 1].Start;
        P.Stmts[j].Jump := i + 1;
        S.Jump := j;
        For b := 0 to High(St[Sp - 1].Loops) Do
          Begin
          If P.Stmts[St[Sp - 1].Loops[b]].Kind = skLoop Then
            Begin
            If S.Kind = skNext Then
              P.Stmts[St[Sp - 1].Loops[b]].Jump := i
            Else
              P.Stmts[St[Sp - 1].Loops[b]].Jump := j;
            End
          Else
            P.Stmts[St[Sp - 1].Loops[b]].Jump := i + 1;
          End;
        Dec(Sp);
        End;
    End;
    End;
  If Sp > 0 Then
    Fail(P.Stmts[St[Sp - 1].Start].Line, 'unclosed IF / DO / FOR');
  End;

Function TXInterp.LoadText(Const Text, Name: String): TXProc;
  Var
    Lines: TStringList;
    i, StartLine: Integer;
    Logical, Phys: AnsiString;
    Toks: TTokens;
    BC: Boolean;
    Cur_: TXProc;
    Main: TXProc;
    L: Integer;
    T: TToken;
    St: TXStmt;
    Nm: String;
    HasMain: Boolean;
    FileSt: TXStatics;
    k: Integer;
    Body: String;

  Procedure Finish;
    Begin
    If Cur_ <> Nil Then
      Begin
      LinkProc(Cur_);
      Cur_ := Nil;
      End;
    End;

  Procedure StartProc(Const PNm: String; IsFunc: Boolean);
    Begin
    Finish;
    Cur_ := TXProc.Create;
    Cur_.Name := UpperCase(PNm);
    Cur_.FileName := Name;
    Cur_.IsFunc := IsFunc;
    Cur_.FileStatics := FileSt;
    Procs.AddObject(Cur_.Name, Cur_);
    End;

  Procedure AddStmt(S: TXStmt);
    Begin
    SetLength(Cur_.Stmts, Length(Cur_.Stmts) + 1);
    Cur_.Stmts[High(Cur_.Stmts)] := S;
    End;

  Begin
  Lines := TStringList.Create;
  Try
    Lines.Text := Preprocess(Text, Name, PreDefs, SearchPath + PathSeparator + GetEnvironmentVariable('XB_INCLUDE'));
    Main := TXProc.Create;
    Main.Name := UpperCase(ChangeFileExt(ExtractFileName(Name), ''));
    Main.FileName := Name;
    FileSt := Nil;
    Cur_ := Main;
    HasMain := False;
    BC := False;
    i := 0;
    While i < Lines.Count Do
      Begin
      StartLine := i + 1;
      Phys := Lines[i];
      Inc(i);
      Logical := Phys;
      Repeat
        Toks := Tokenize(Logical, BC);
        If (Length(Toks) > 0) and IsOp(Toks[High(Toks)], ';') Then
          Begin
          Logical := Copy(Logical, 1, Toks[High(Toks)].Pos - 1);
          If i < Lines.Count Then
            Begin
            Logical := Logical + ' ' + Lines[i];
            Inc(i);
            End
          Else
            Break;
          End
        Else
          Break;
      Until False;
      If LexError <> '' Then
        XError(LexError + ' (line ' + IntToStr(StartLine) + ')', 1);
      If Length(Toks) = 0 Then
        Continue;
      T := Toks[0];
      If (T.Kind = tkIdent) and (T.Text = 'TEXT') and ((Length(Toks) = 1) or IsKw(Toks[1], 'TO', 2)) Then
        Begin
        { TEXT ... ENDTEXT: the lines are printed as they are }
        Body := '';
        While i < Lines.Count Do
          Begin
          If UpperCase(Trim(Lines[i])) = 'ENDTEXT' Then
            Begin
            Inc(i);
            Break;
            End;
          Body := Body + #10 + Lines[i];                 { each line as ? would print it }
          Inc(i);
          End;
        St := TXStmt.Create;
        St.Line := StartLine;
        St.Kind := skPrint;
        St.Opts := 'NONL';
        St.E := Nil;
        SetLength(St.E, 1);
        St.E[0] := MakeLit(Body);
        If Cur_ = Nil Then
          StartProc('$' + IntToStr(Procs.Count), False);
        AddStmt(St);
        Continue;
        End;
      If IsOp(T, '#') Then
        Continue;                                  { preprocessor lines: not yet }
      { STATIC FUNCTION / PROCEDURE }
      L := 0;
      If (T.Kind = tkIdent) and (T.Text = 'STATIC') and (Length(Toks) > 1) and
         ((Toks[1].Text = 'FUNCTION') or (Toks[1].Text = 'PROCEDURE')) Then
        L := 1;
      If (Toks[L].Kind = tkIdent) and ((Toks[L].Text = 'PROCEDURE') or (Toks[L].Text = 'FUNCTION') or
         ((Toks[L].Text = 'PROC') and False)) Then
        Begin
        If (Length(Toks) <= L + 1) or (Toks[L + 1].Kind <> tkIdent) Then
          XError('procedure name expected (line ' + IntToStr(StartLine) + ')', 1);
        If (Cur_ = Main) and Not HasMain Then
          Begin
          HasMain := Length(Main.Stmts) > 0;
          If Not HasMain Then
            ;
          End;
        If Cur_ = Main Then
          Begin
          { statements before the first procedure form the main program }
          If Length(Main.Stmts) > 0 Then
            LinkProc(Main);
          Cur_ := Nil;
          End;
        StartProc(Toks[L + 1].Text, Toks[L].Text = 'FUNCTION');
        { parameters in parentheses }
        If (Length(Toks) > L + 2) and IsOp(Toks[L + 2], '(') Then
          Begin
          L := L + 3;
          While (L < Length(Toks)) and Not IsOp(Toks[L], ')') Do
            Begin
            If Toks[L].Kind = tkIdent Then
              Begin
              SetLength(Cur_.Params, Length(Cur_.Params) + 1);
              Cur_.Params[High(Cur_.Params)] := Toks[L].Text;
              End;
            Inc(L);
            End;
          End;
        Continue;
        End;
      St := ParseStatement(Logical, Toks, StartLine);
      If (St.Kind = skDecl) and ((St.Cmd = 'MEMVAR') or (St.Cmd = 'FIELD')) and (Cur_ = Main) and (Length(Main.Stmts) = 0) Then
        Begin
        St.Free;                                    { a declaration outside any procedure: nothing to run }
        Continue;
        End;
      If (St.Kind = skDecl) and (St.Cmd = 'STATIC') and (Cur_ = Main) and (Length(Main.Stmts) = 0) Then
        Begin
        { a STATIC outside every procedure belongs to the file: set up now, seen by all its procedures }
        If FileSt = Nil Then
          Begin
          FileSt := TXStatics.Create;
          Main.FileStatics := FileSt;
          FileStatics.Add(FileSt);
          End;
        For k := 0 to High(St.Names) Do
          Begin
          SetLength(FileSt.Vals, FileSt.Names.Count + 1);
          If (k <= High(St.E2)) and (St.E2[k] <> Nil) Then
            FileSt.Vals[FileSt.Names.Count] := DimArray(St.E2[k])
          Else
            If St.E[k] <> Nil Then
              FileSt.Vals[FileSt.Names.Count] := EvalN(St.E[k])
            Else
              FileSt.Vals[FileSt.Names.Count] := VNil;
          FileSt.Names.Add(UpperCase(St.Names[k]));
          End;
        St.Free;
        Continue;
        End;
      If Cur_ = Nil Then
        StartProc('$' + IntToStr(Procs.Count), False);
      AddStmt(St);
      End;
    Finish;
    If Length(Main.Stmts) = 0 Then
      FreeAndNil(Main)
    Else
      Begin
      MainProcs.Add(Main);
      Procs.AddObject('$MAIN:' + UpperCase(Name), Main);
      End;
    Result := Main;
  Finally
    Lines.Free;
  End;
  End;

Function TXInterp.LoadFile(Const FileName: String): TXProc;
  Var
    SL: TStringList;

  Begin
  SL := TStringList.Create;
  Try
    SL.LoadFromFile(FileName);
    Result := LoadText(SL.Text, FileName);
  Finally
    SL.Free;
  End;
  End;

{ ---------------- running ---------------- }

Function TXInterp.RunProc(P: TXProc; Var Args: Array of TXVal): TXVal;
  Var
    pc: Integer;
    S: TXStmt;
    Arrive, A: Boolean;
    SavedProc: TXProc;
    SavedLine, SavedPC: Integer;
    SavedArgs: Array of TXVal;
    KeepVars: Boolean;
    Cnt: Integer;
    SeqBeg: Array of Integer;
    SeqTop: Integer;
    Redo: Boolean;
    EB: EXBreak;
    ForEnd, ForStep: Array of Double;
    ForVar: Double;
    i: Integer;
    V, W: TXVal;
    Ok: Boolean;
    Nm: String;
    EArgs: Array of TXVal;
    EachVal: Array of TXVal;
    EachSrc: Array of Array of TXVal;
    EachSlot: Array of Integer;
    SavedEnum, k: Integer;

  { the name of the k-th variable of a FOR EACH statement }
  Function EachName(Const St: TXStmt; k: Integer): String;
    Begin
    If k = 0 Then Result := St.TargetName Else Result := St.Names[k - 1];
    End;

  { set the variables of the FOR EACH at pc to the elements at its current place }
  Procedure EachSetVars(pc: Integer);
    Var
      k, At: Integer;

    Begin
    At := Round(ForStep[pc]);
    For k := 0 to High(EachSrc[pc]) Do
      If EachSrc[pc][k].Kind = xkArray Then
        SetVar(EachName(P.Stmts[pc], k), VArrayOf(EachSrc[pc][k]).Items[At - 1])
      Else
      If EachSrc[pc][k].Kind = xkHash Then
        SetVar(EachName(P.Stmts[pc], k), VHashOf(EachSrc[pc][k]).Vals[At - 1])
      Else
        SetVar(EachName(P.Stmts[pc], k), VChar(EachSrc[pc][k].S[At]));
    End;

  { what the variables hold now goes back into the arrays they came from }
  Procedure EachFlush(pc: Integer);
    Var
      k, At: Integer;
      W: TXVal;

    Begin
    At := Round(ForStep[pc]);
    For k := 0 to High(EachSrc[pc]) Do
      If (EachSrc[pc][k].Kind = xkArray) and (At >= 1) and (At <= Length(VArrayOf(EachSrc[pc][k]).Items)) and
         GetVar(EachName(P.Stmts[pc], k), W) Then
        VArrayOf(EachSrc[pc][k]).Items[At - 1] := W
      Else
        If (EachSrc[pc][k].Kind = xkHash) and (At >= 1) and (At <= Length(VHashOf(EachSrc[pc][k]).Keys)) and
           GetVar(EachName(P.Stmts[pc], k), W) Then
          VHashOf(EachSrc[pc][k]).Vals[At - 1] := W;
    End;

  { the loop is over: the variables get back what they held before it, and it is no longer asked about }
  Procedure EachEnd(pc: Integer);
    Var
      k: Integer;

    Begin
    For k := 0 to High(EachSrc[pc]) Do
      SetVar(EachName(P.Stmts[pc], k), EnumSaved[EachSlot[pc] + k]);
    EnumCnt := EachSlot[pc];
    End;

  Begin
  Result := VNil;
  KeepVars := NoRelease;
  NoRelease := False;
  Inc(Level);
  If Level > 200 Then
    XError('Stack overflow: procedure calls nested too deeply', 1);
  Inc(ActSerial);
  ActStack[Level] := ActSerial;
  SavedProc := CurProc;
  SavedLine := CurLine;
  SavedPC := PCount;
  SavedEnum := EnumCnt;
  SavedArgs := FrameArgs;
  SetLength(FrameArgs, Length(Args));
  For i := 0 to High(Args) Do
    FrameArgs[i] := Args[i];
  PCount := Length(Args);
  CurProc := P;
  Try
    For i := 0 to High(P.Params) Do
      Begin
      NextLocal := True;
      If i <= High(Args) Then
        Declare(P.Params[i], Args[i], False)
      Else
        Declare(P.Params[i], VNil, False);
      End;
    SetLength(EachVal, Length(P.Stmts));
    SetLength(EachSlot, Length(P.Stmts));
    SetLength(EachSrc, Length(P.Stmts));
    SetLength(ForEnd, Length(P.Stmts));
    SetLength(ForStep, Length(P.Stmts));
    pc := 0;
    Arrive := False;
    SeqTop := 0;
    Repeat
    Redo := False;
    Try
    While pc < Length(P.Stmts) Do
      Begin
      While (SeqTop > 0) and ((pc < SeqBeg[SeqTop - 1]) or (pc > P.Stmts[SeqBeg[SeqTop - 1]].Jump2)) Do
        Dec(SeqTop);                                { a jump left the sequence }
      S := P.Stmts[pc];
      CurLine := S.Line;
      A := Arrive;
      Arrive := False;
      Case S.Kind Of
        skNop, skEndIf, skEndCase: Inc(pc);
        skIf:
          Begin
          If EvalCond(S.E[0]) Then
            Inc(pc)
          Else
            Begin
            pc := S.Jump;
            Arrive := True;
            End;
          End;
        skElseIf, skCase:
          Begin
          If A Then
            Begin
            If EvalCond(S.E[0]) Then
              Inc(pc)
            Else
              Begin
              pc := S.Jump;
              Arrive := True;
              End;
            End
          Else
            pc := S.Jump2;
          End;
        skElse, skOtherwise:
          Begin
          If A Then
            Inc(pc)
          Else
            pc := S.Jump2;
          End;
        skDoCase:
          Begin
          pc := S.Jump;
          Arrive := True;
          End;
        skWhile:
          Begin
          If EvalCond(S.E[0]) Then
            Inc(pc)
          Else
            pc := S.Jump;
          End;
        skEndDo: pc := S.Jump;
        skLoop, skExit:
          Begin
          If (S.Kind = skExit) and (S.Jump >= 1) and (P.Stmts[S.Jump - 1].Kind = skNext) and
             (Pos('EACH', P.Stmts[P.Stmts[S.Jump - 1].Jump].Opts) = 1) Then
            Begin
            i := P.Stmts[S.Jump - 1].Jump;
            EachFlush(i);
            EachEnd(i);
            End;
          pc := S.Jump;
          End;
        skSwitch:
          Begin
          V := EvalN(S.E[0]);
          i := S.Jump;                                 { the chain of CASE / OTHERWISE }
          k := -1;
          While (i >= 0) and (i < Length(P.Stmts)) and (P.Stmts[i].Kind in [skSwCase, skSwOther]) Do
            Begin
            If (P.Stmts[i].Kind = skSwCase) and ValEqual(V, EvalN(P.Stmts[i].E[0]), True) Then
              Begin
              k := i;
              Break;
              End;
            i := P.Stmts[i].Jump;
            End;
          If k < 0 Then
            Begin
            i := S.Jump;
            While (i >= 0) and (i < Length(P.Stmts)) and (P.Stmts[i].Kind in [skSwCase, skSwOther]) Do
              Begin
              If P.Stmts[i].Kind = skSwOther Then
                Begin
                k := i;
                Break;
                End;
              i := P.Stmts[i].Jump;
              End;
            End;
          If k >= 0 Then
            pc := k + 1
          Else
            Begin
            i := S.Jump;                               { to the ENDSWITCH: follow the chain }
            While (i >= 0) and (i < Length(P.Stmts)) and (P.Stmts[i].Kind in [skSwCase, skSwOther]) Do
              i := P.Stmts[i].Jump;
            pc := i + 1;
            End;
          End;
        skSwCase, skSwOther, skEndSwitch: Inc(pc);
        skFor:
          If Pos('EACH', S.Opts) = 1 Then
            Begin
            SetLength(EachSrc[pc], Length(S.E));
            ForEnd[pc] := -1;
            For k := 0 to High(S.E) Do
              Begin
              V := EvalN(S.E[k]);
              If V.Kind = xkArray Then
                i := Length(VArrayOf(V).Items)
              Else
                If V.Kind = xkHash Then
                  i := Length(VHashOf(V).Keys)
                Else
                If V.Kind = xkChar Then
                  i := Length(V.S)
                Else
                  XError('FOR EACH needs an array or a string', 1066);
              EachSrc[pc][k] := V;
              If (ForEnd[pc] < 0) or (i < ForEnd[pc]) Then ForEnd[pc] := i;     { side by side: as far as the shortest goes }
              End;
            EachVal[pc] := EachSrc[pc][0];
            If ForEnd[pc] = 0 Then
              pc := S.Jump
            Else
              Begin
              If Pos('DESC', S.Opts) > 0 Then ForStep[pc] := ForEnd[pc] Else ForStep[pc] := 1;
              If EnumCnt + Length(S.E) > Length(EnumNm) Then
                Begin
                SetLength(EnumNm, EnumCnt + Length(S.E) + 8);
                SetLength(EnumBase, EnumCnt + Length(S.E) + 8);
                SetLength(EnumIdx, EnumCnt + Length(S.E) + 8);
                SetLength(EnumSaved, EnumCnt + Length(S.E) + 8);
                End;
              EachSlot[pc] := EnumCnt;
              For k := 0 to High(S.E) Do
                Begin
                EnumNm[EnumCnt] := UpperS(EachName(S, k));
                EnumBase[EnumCnt] := EachSrc[pc][k];
                EnumIdx[EnumCnt] := Round(ForStep[pc]);
                If Not GetVar(EachName(S, k), EnumSaved[EnumCnt]) Then EnumSaved[EnumCnt] := VNil;
                Inc(EnumCnt);
                End;
              EachSetVars(pc);
              Inc(pc);
              End;
            End
          Else
          Begin
          V := EvalN(S.E[0]);
          W := EvalN(S.E[1]);
          If (V.Kind <> xkNum) or (W.Kind <> xkNum) Then
            XError('FOR needs numeric bounds', 1066);
          ForEnd[pc] := W.N;
          ForStep[pc] := 1;
          If Length(S.E) > 2 Then
            Begin
            W := EvalN(S.E[2]);
            If W.Kind <> xkNum Then
              XError('FOR needs a numeric step', 1066);
            ForStep[pc] := W.N;
            End;
          SetVar(S.TargetName, V);
          If ((ForStep[pc] >= 0) and (V.N <= ForEnd[pc])) or ((ForStep[pc] < 0) and (V.N >= ForEnd[pc])) Then
            Inc(pc)
          Else
            pc := S.Jump;
          End;
        skNext:
          If Pos('EACH', P.Stmts[S.Jump].Opts) = 1 Then
            Begin
            i := S.Jump;
            EachFlush(i);
            If Pos('DESC', P.Stmts[i].Opts) > 0 Then ForStep[i] := ForStep[i] - 1 Else ForStep[i] := ForStep[i] + 1;
            If (ForStep[i] >= 1) and (ForStep[i] <= ForEnd[i]) Then
              Begin
              For k := 0 to High(EachSrc[i]) Do
                EnumIdx[EachSlot[i] + k] := Round(ForStep[i]);
              EachSetVars(i);
              pc := i + 1;
              End
            Else
              Begin
              EachEnd(i);
              Inc(pc);
              End;
            End
          Else
          Begin
          i := S.Jump;                              { the FOR }
          If Not GetVar(P.Stmts[i].TargetName, V) or (V.Kind <> xkNum) Then
            XError('FOR variable lost', 1066);
          ForVar := V.N + ForStep[i];
          SetVar(P.Stmts[i].TargetName, VNum(ForVar, V.D));
          If ((ForStep[i] >= 0) and (ForVar <= ForEnd[i])) or ((ForStep[i] < 0) and (ForVar >= ForEnd[i])) Then
            pc := i + 1
          Else
            Inc(pc);
          End;
        skReturn:
          Begin
          If Length(S.E) > 0 Then
            Result := EvalN(S.E[0]);
          Break;
          End;
        skBegin:
          Begin
          If SeqTop >= Length(SeqBeg) Then
            SetLength(SeqBeg, SeqTop + 8);
          SeqBeg[SeqTop] := pc;
          Inc(SeqTop);
          Inc(pc);
          End;
        skRecover: pc := S.Jump;                     { reached by falling through: skip the recover code }
        skEndSeq:
          Begin
          If (SeqTop > 0) and (P.Stmts[SeqBeg[SeqTop - 1]].Jump2 = pc) Then
            Dec(SeqTop);
          Inc(pc);
          End;
        skBreak:
          Begin
          EB := EXBreak.Create('BREAK');
          If Length(S.E) > 0 Then
            EB.Val := EvalN(S.E[0])
          Else
            EB.Val := VNil;
          Raise EB;
          End;
      Else
        Begin
        ExecStmt(S);
        Inc(pc);
        End;
      End;
      End;
    Except
      On EE: EXError Do
        Begin
        { ErrorBlock: it gets the error object; usually it BREAKs to a RECOVER }
        If (ErrBlock.Kind = xkBlock) and Not InErrBlock Then
          Begin
          InErrBlock := True;
          SetLength(EArgs, 1);
          EArgs[0] := MakeErrObj(EE);
          Try
            Try
              RunBlock(TXBlock(ErrBlock.Obj.Instance), EArgs);
            Finally
              InErrBlock := False;
            End;
          Except
            On EB2: EXBreak Do
              Begin
              If SeqTop = 0 Then
                Raise;
              Dec(SeqTop);
              pc := P.Stmts[SeqBeg[SeqTop]].Jump;
              If P.Stmts[pc].Kind = skRecover Then
                If Length(P.Stmts[pc].Names) > 0 Then
                  SetVar(P.Stmts[pc].Names[0], EB2.Val);
              Inc(pc);
              Redo := True;
              End;
          End;
          If Redo Then
            Continue;
          End;
        { ON ERROR: run the command, then go on with the statement after the one that failed }
        If (ErrorCmd = '') or InErrorCmd Then
          Raise;
        ErrCode := EE.Code;
        LastErr := EE.Message;
        ErrLine := CurLine;
        If CurProc <> Nil Then ErrProc := CurProc.Name;
        InErrorCmd := True;
        Try
          ExecLine(ErrorCmd);
        Finally
          InErrorCmd := False;
        End;
        Inc(pc);
        Redo := True;
        End;
      On EBr: EXBreak Do
        Begin
        If SeqTop = 0 Then
          Raise;
        Dec(SeqTop);
        pc := P.Stmts[SeqBeg[SeqTop]].Jump;
        If P.Stmts[pc].Kind = skRecover Then
          Begin
          If Length(P.Stmts[pc].Names) > 0 Then
            SetVar(P.Stmts[pc].Names[0], EBr.Val);
          End;
        Inc(pc);
        Redo := True;
        End;
    End;
    Until Not Redo;
  Finally
    { the parameters as they are now, for arguments passed with @ }
    SetLength(RefOut, 0);
    If Length(P.Params) > 0 Then
      Begin
      SetLength(RefOut, Length(P.Params));
      For i := 0 to High(P.Params) Do
        If Not GetVar(P.Params[i], RefOut[i]) Then
          RefOut[i] := VNil;
      End
    Else
      For i := 0 to High(P.Stmts) Do
        If P.Stmts[i].Kind = skParams Then
          Begin
          SetLength(RefOut, Length(P.Stmts[i].Names));
          For Cnt := 0 to High(RefOut) Do
            If Not GetVar(P.Stmts[i].Names[Cnt], RefOut[Cnt]) Then
              RefOut[Cnt] := VNil;
          Break;
          End;
    EnumCnt := SavedEnum;
    If Not KeepVars Then
      ReleaseLevel(Level);
    Dec(Level);
    CurProc := SavedProc;
    CurLine := SavedLine;
    PCount := SavedPC;
    FrameArgs := SavedArgs;
  End;
  End;

Function TXInterp.RunFile(Const FileName: String): Integer;
  Var
    P: TXProc;
    NoArgs: Array of TXVal;
    Where_: String;

  Begin
  ExitCode := 0;
  SetLength(NoArgs, 0);
  Try
    Try
      P := LoadFile(FileName);
      If (P = Nil) or (Length(P.Stmts) = 0) Then
        Begin
        { Clipper style: no top level statements, start with MAIN or the first procedure }
        P := FindProc('MAIN');
        If P = Nil Then
          XError('nothing to run in ' + FileName, 1);
        End;
      RunProc(P, NoArgs);
    Except
      On E: EXQuit Do ;
      On E: Exception Do
        Begin
        If CurProc <> Nil Then
          Where_ := ' (' + CurProc.Name + ' line ' + IntToStr(CurLine) + ')'
        Else
          Where_ := '';
        If OutCol > 0 Then
          NewLine;
        WriteLn('Error: ', E.Message, Where_);
        ExitCode := 1;
        End;
    End;
  Finally
    CloseScreen;
    Result := ExitCode;
  End;
  End;

Procedure TXInterp.ExecLine(Const Line: String);
  Var
    Toks: TTokens;
    BC: Boolean;
    S: TXStmt;
    P: TXProc;
    NoArgs: Array of TXVal;

  Begin
  BC := False;
  Toks := Tokenize(Line, BC);
  If (LexError <> '') Then
    XError(LexError, 1);
  If Length(Toks) = 0 Then
    Exit;
  P := TXProc.Create;
  P.Name := 'COMMAND';
  S := ParseStatement(Line, Toks, 1);
  SetLength(P.Stmts, 1);
  P.Stmts[0] := S;
  SetLength(NoArgs, 0);
  Try
    LinkProc(P);
    NoRelease := True;
    RunProc(P, NoArgs);
  Finally
    P.Free;
  End;
  End;

{ LOCAL a[3, 4]: an array of 3 arrays of 4 }
Function TXInterp.DimArray(N: TXNode): TXVal;
  Var
    Dims: Array of TXVal;
    i: Integer;

  Begin
  SetLength(Dims, Length(N.Args));
  For i := 0 to High(N.Args) Do
    Dims[i] := EvalN(N.Args[i]);
  Result := MakeDims(Dims, 0, 'ARRAY');
  End;

{ a[i][j] := V }
Procedure TXInterp.SetElement(Target: TXNode; Const V: TXVal);
  Var
    Arr, Idx: TXVal;
    i, n: Integer;
    Fld, Al: String;
    Ar_: TArea;

  Begin
  If (Target.Kind = nkMsg) or (Target.Kind = nkMacro) Then
    Begin
    StoreTo(Target, V, Self);
    Exit;
    End;
  If Target.Kind = nkAlias Then
    Begin                                          { alias->&field := value }
    Fld := Target.Field;
    If Target.FieldText <> Nil Then
      Fld := UpperS(Trim(MacroText(Target.FieldText, Self)));
    If Target.AliasExpr <> Nil Then
      Begin
      Idx := EvalN(Target.AliasExpr);
      If Idx.Kind = xkNum Then Al := IntToStr(Round(Idx.N)) Else Al := UpperS(RTrimS(Idx.S));
      End
    Else
      Al := Target.Name;
    If (Al = 'M') or (Al = 'MEMVAR') Then
      SetVar(Fld, V)
    Else
      Begin
      If (Al = 'FIELD') or (Al = '_FIELD') Then Ar_ := Cur Else Ar_ := AreaFor(Al);
      If (Ar_ = Nil) or Not Ar_.Used Then
        XError('Alias does not exist: ' + Al, 1002);
      n := Ar_.FieldIndex(Fld);
      If n = 0 Then
        XError('Variable does not exist: ' + Fld, 1003);
      StoreField(Ar_, n, V);
      End;
    Exit;
    End;
  Arr := EvalN(Target.L);
  For i := 0 to High(Target.Args) Do
    Begin
    Idx := EvalN(Target.Args[i]);
    If Arr.Kind = xkHash Then
      Begin
      If i = High(Target.Args) Then
        VHashOf(Arr).Put(Idx, V)
      Else
        Arr := ArrayGet(Arr, Idx);
      Continue;
      End;
    If (Arr.Kind <> xkArray) or (Idx.Kind <> xkNum) Then
      XError('Bound error: array access', 1068);
    n := Round(Idx.N);
    If (n < 1) or (n > Length(VArrayOf(Arr).Items)) Then
      XError('Bound error: array access', 1133);
    If i = High(Target.Args) Then
      VArrayOf(Arr).Items[n - 1] := V
    Else
      Arr := VArrayOf(Arr).Items[n - 1];
    End;
  End;

{ the error object Harbour gives to ErrorBlock and to RECOVER USING }
Function TXInterp.MakeErrObj(E: EXError): TXVal;
  Var
    O: TXRecord;
    Msg, Desc, Op, Fn: String;
    Gen, Sub, k: Integer;
    CanDef: Boolean;
    OsC: Integer;

  Begin
  OsC := 0;
  Msg := E.Message;
  Desc := Msg;
  Op := '';
  Fn := '';
  Gen := 0;
  Sub := E.Code;
  CanDef := False;
  k := Pos(': ', Msg);
  If k > 0 Then
    Begin
    Desc := Copy(Msg, 1, k - 1);
    Op := Copy(Msg, k + 2, Length(Msg));
    End;
  Case E.Code Of
    1340, 1341: Begin Gen := 5; Desc := 'Zero divisor'; Op := '/'; Sub := 1340; End;
    1003: Begin Gen := 14; Desc := 'Variable does not exist'; End;
    1001: Begin Gen := 12; Desc := 'Undefined function'; End;
    1002: Begin Gen := 15; Desc := 'Alias does not exist'; End;
    1066: Begin Gen := 1; End;
    1068, 1132: Begin Gen := 2; End;
    1006: Begin Gen := 35; Desc := 'No table is open in this work area'; End;
  Else
    Gen := 0;
  End;
  If (Pos('Cannot open', Msg) > 0) or (Pos('does not exist', Msg) > 0) and (E.Code = 1) Then
    Begin
    Gen := 21;
    Desc := 'Open error';
    CanDef := True;
    If Pos('File does not exist: ', Msg) = 1 Then
      Begin
      Fn := Copy(Msg, 22, Length(Msg));
      If ExtractFileExt(Fn) = '' Then
        Fn := Fn + '.dbf';
      OsC := 2;
      End;
    Op := '';
    End;
  O := TXRecord.Create;
  O.SetMember('DESCRIPTION', VChar(Desc));
  O.SetMember('OPERATION', VChar(Op));
  O.SetMember('GENCODE', VInt(Gen));
  O.SetMember('SUBCODE', VInt(Sub));
  O.SetMember('SEVERITY', VInt(2));
  O.SetMember('CANDEFAULT', VLogic(CanDef));
  O.SetMember('CANRETRY', VLogic(False));
  O.SetMember('CANSUBSTITUTE', VLogic(False));
  O.SetMember('FILENAME', VChar(Fn));
  O.SetMember('OSCODE', VInt(OsC));
  O.SetMember('TRIES', VInt(0));
  O.SetMember('SUBSYSTEM', VChar('BASE'));
  O.SetMember('MESSAGE', VChar(Msg));
  Result := VNil;
  Result.Kind := xkObject;
  Result.Obj := O;
  End;

Function TXInterp.Activation: Int64;
  Begin
  If (Level >= 0) and (Level <= 201) Then
    Result := ActStack[Level]
  Else
    Result := 0;
  End;

Function TXInterp.IsActive(Id: Int64): Boolean;
  Var
    i: Integer;

  Begin
  Result := False;
  For i := 0 to Level Do
    If (i <= 201) and (ActStack[i] = Id) Then
      Result := True;
  End;

Function TXInterp.RunBlock(B: TXBlock; Var Args: Array of TXVal): TXVal;
  Var
    i: Integer;
    W: TXVal;
    Alive: Boolean;
    Own: Array of Integer;

  Begin
  Alive := IsActive(B.Origin);
  Inc(Level);
  If (Level >= 1) and (Level <= 201) Then
    If Alive Then
      ActStack[Level] := B.Origin             { the locals of the call that made the block are in reach }
    Else
      ActStack[Level] := ActStack[Level - 1];
  Try
    For i := 0 to High(B.Params) Do
      If i <= High(Args) Then
        Declare(B.Params[i], Args[i], False)
      Else
        Declare(B.Params[i], VNil, False);
    { variables of the procedure that made the block: the live ones are used; when it has ended, the kept ones }
    SetLength(Own, 0);
    For i := 0 to High(B.CapNames) Do
      If Not Alive or Not GetVar(B.CapNames[i], W) Then
        Begin
        Declare(B.CapNames[i], B.CapVals[i], False);
        SetLength(Own, Length(Own) + 1);
        Own[High(Own)] := i;
        End;
    Try
      Result := EvalN(B.Body);
    Finally
      For i := 0 to High(Own) Do
        If GetVar(B.CapNames[Own[i]], W) Then
          B.CapVals[Own[i]] := W;
    End;
  Finally
    ReleaseLevel(Level);
    Dec(Level);
  End;
  End;

Procedure TXInterp.SetName(Const Nm: String; Const V: TXVal);
  Begin
  SetVar(Nm, V);
  End;

Procedure TXInterp.DoAssign(S: TXStmt);
  Var
    V, Old, R: TXVal;
    A: TArea;
    k: Integer;
    Op: String;

  Begin
  If (S.Op = '++') or (S.Op = '--') Then
    R := VInt(1)
  Else
    R := EvalN(S.E[0]);
  Op := S.Op;
  If S.ExtraE <> Nil Then
    Begin
    { an array element }
    If (Op = ':=') or (Op = '=') Then
      V := R
    Else
      Begin
      Old := EvalN(S.ExtraE);
      V := ApplyBinary(String(Op[1]), Old, R);
      End;
    SetElement(S.ExtraE, V);
    Exit;
    End;
  { work out the new value }
  If (Op = ':=') or (Op = '=') Then
    V := R
  Else
    Begin
    If S.TargetAlias <> '' Then
      Begin
      If Not LookupAlias(S.TargetAlias, S.TargetName, Old) Then
        XError('Variable does not exist: ' + S.TargetName, 1003);
      End
    Else
      If Not LookupName(S.TargetName, Old) Then
        XError('Variable does not exist: ' + S.TargetName, 1003);
    Case Op[1] Of
      '+': V := ApplyBinary('+', Old, R);
      '-': V := ApplyBinary('-', Old, R);
      '*': V := ApplyBinary('*', Old, R);
      '/': V := ApplyBinary('/', Old, R);
      '%': V := ApplyBinary('%', Old, R);
      '^': V := ApplyBinary('^', Old, R);
    End;
    End;
  If S.TargetAlias <> '' Then
    Begin
    If (S.TargetAlias = 'M') or (S.TargetAlias = 'MEMVAR') Then
      SetVar(S.TargetName, V)
    Else
      Begin
      If (S.TargetAlias = 'FIELD') or (S.TargetAlias = '_FIELD') Then
        A := Cur
      Else
        A := AreaFor(S.TargetAlias);
      If (A = Nil) or Not A.Used Then
        XError('Alias does not exist: ' + S.TargetAlias, 1002);
      k := A.FieldIndex(S.TargetName);
      If k = 0 Then
        XError('Variable does not exist: ' + S.TargetName, 1003);
      StoreField(A, k, V);
      End;
    End
  Else
    SetVar(S.TargetName, V);
  End;
