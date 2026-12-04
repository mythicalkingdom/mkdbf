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
  Procs.Free;
  MainProcs.Free;
  VTop.Free;
  PubNames.Free;
  Inherited Destroy;
  End;

{ ---------------- variables ---------------- }

Function TXInterp.FindVar(Const Nm: String): Integer;
  Var
    k: Integer;

  Begin
  k := VTop.IndexOf(Nm);
  If k < 0 Then
    Result := -1
  Else
    Result := PtrInt(VTop.Objects[k]);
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
    End;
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

Procedure TXInterp.ReleaseLevel(L: Integer);
  Var
    k, i: Integer;

  Begin
  While (VCount > 0) and (VLevel[VCount - 1] >= L) Do
    Begin
    i := VCount - 1;
    k := VTop.IndexOf(VName[i]);
    If k >= 0 Then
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

Function TXInterp.GetVar(Const Nm: String; Out V: TXVal): Boolean;
  Var
    i, k: Integer;

  Begin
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

  Begin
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
  WriteLn;
  OutCol := 0;
  End;

{ ---------------- areas ---------------- }

Function TXInterp.Cur: TArea;
  Begin
  Result := Areas[CurArea];
  End;

Function TXInterp.AreaFor(Const Alias: String): TArea;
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
      End;
      End;
    Case S.Kind Of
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
      skCase, skOtherwise:
        Begin
        If (Sp = 0) or (St[Sp - 1].Kind <> 'C') Then
          Fail(S.Line, 'CASE without DO CASE');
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
        j := LoopTop;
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
    Lines.Text := Text;
    Main := TXProc.Create;
    Main.Name := UpperCase(ChangeFileExt(ExtractFileName(Name), ''));
    Main.FileName := Name;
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
    ForEnd, ForStep: Array of Double;
    ForVar: Double;
    i: Integer;
    V, W: TXVal;
    Ok: Boolean;
    Nm: String;

  Begin
  Result := VNil;
  KeepVars := NoRelease;
  NoRelease := False;
  Inc(Level);
  If Level > 200 Then
    XError('Stack overflow: procedure calls nested too deeply', 1);
  SavedProc := CurProc;
  SavedLine := CurLine;
  SavedPC := PCount;
  SavedArgs := FrameArgs;
  SetLength(FrameArgs, Length(Args));
  For i := 0 to High(Args) Do
    FrameArgs[i] := Args[i];
  PCount := Length(Args);
  CurProc := P;
  Try
    For i := 0 to High(P.Params) Do
      If i <= High(Args) Then
        Declare(P.Params[i], Args[i], False)
      Else
        Declare(P.Params[i], VNil, False);
    SetLength(ForEnd, Length(P.Stmts));
    SetLength(ForStep, Length(P.Stmts));
    pc := 0;
    Arrive := False;
    While pc < Length(P.Stmts) Do
      Begin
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
        skLoop, skExit: pc := S.Jump;
        skFor:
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
      Else
        Begin
        ExecStmt(S);
        Inc(pc);
        End;
      End;
      End;
  Finally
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
