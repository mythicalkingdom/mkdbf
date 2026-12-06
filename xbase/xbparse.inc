{ xbparse.inc - statements: tokens to TXStmt, and the loader that works out jump targets.  Part of XBRun. }

Function IsDigits(Const S: String): Boolean;
  Var
    i: Integer;

  Begin
  Result := S <> '';
  For i := 1 to Length(S) Do
    If Not (S[i] in ['0'..'9']) Then
      Result := False;
  End;

Destructor TXStmt.Destroy;
  Var
    i: Integer;

  Begin
  For i := 0 to High(E) Do E[i].Free;
  For i := 0 to High(E2) Do E2[i].Free;
  ForE.Free;
  WhileE.Free;
  ScopeE.Free;
  ToE.Free;
  InE.Free;
  ExtraE.Free;
  Inherited Destroy;
  End;

Constructor TXStatics.Create;
  Begin
  Names := TStringList.Create;
  End;

Destructor TXStatics.Destroy;
  Begin
  Names.Free;
  Inherited Destroy;
  End;

Function TXStatics.IndexOf(Const Nm: String): Integer;
  Begin
  Result := Names.IndexOf(UpperCase(Nm));
  End;

Destructor TXProc.Destroy;
  Var
    i: Integer;

  Begin
  For i := 0 to High(Stmts) Do Stmts[i].Free;
  Statics.Free;
  Inherited Destroy;
  End;

Type
  TCmdDef = Record
    Nm: String;
    Min: Integer;
    End;

Const
  CmdTable: Array[1..58] of TCmdDef = (
    (Nm: 'USE'; Min: 3), (Nm: 'SELECT'; Min: 4), (Nm: 'GOTO'; Min: 4), (Nm: 'GO'; Min: 2),
    (Nm: 'SKIP'; Min: 4), (Nm: 'APPEND'; Min: 4), (Nm: 'REPLACE'; Min: 4), (Nm: 'DELETE'; Min: 4),
    (Nm: 'RECALL'; Min: 4), (Nm: 'LIST'; Min: 4), (Nm: 'DISPLAY'; Min: 4), (Nm: 'LOCATE'; Min: 4),
    (Nm: 'CONTINUE'; Min: 4), (Nm: 'COUNT'; Min: 4), (Nm: 'SUM'; Min: 3), (Nm: 'AVERAGE'; Min: 4),
    (Nm: 'SEEK'; Min: 4), (Nm: 'INDEX'; Min: 4), (Nm: 'REINDEX'; Min: 4), (Nm: 'PACK'; Min: 4),
    (Nm: 'ZAP'; Min: 3), (Nm: 'SET'; Min: 3), (Nm: 'CLEAR'; Min: 4), (Nm: 'CLOSE'; Min: 4),
    (Nm: 'QUIT'; Min: 4), (Nm: 'CANCEL'; Min: 4), (Nm: 'WAIT'; Min: 4), (Nm: 'ACCEPT'; Min: 4),
    (Nm: 'INPUT'; Min: 4), (Nm: 'ERASE'; Min: 4), (Nm: 'COPY'; Min: 4), (Nm: 'TYPE'; Min: 4),
    (Nm: 'RUN'; Min: 3), (Nm: 'RENAME'; Min: 4), (Nm: 'COMMIT'; Min: 4), (Nm: 'UNLOCK'; Min: 4),
    (Nm: 'CREATE'; Min: 4), (Nm: 'BROWSE'; Min: 4), (Nm: 'ON'; Min: 2), (Nm: 'SORT'; Min: 4), (Nm: 'RELEASE'; Min: 4),
    (Nm: 'TOTAL'; Min: 4), (Nm: 'CLS'; Min: 3), (Nm: 'READ'; Min: 4), (Nm: 'MENU'; Min: 4), (Nm: 'KEYBOARD'; Min: 4),
    (Nm: 'SCREENDUMP'; Min: 10), (Nm: 'EDIT'; Min: 4), (Nm: 'CHANGE'; Min: 4),
    (Nm: 'SAVE'; Min: 4), (Nm: 'RESTORE'; Min: 4), (Nm: 'JOIN'; Min: 4), (Nm: 'UPDATE'; Min: 4),
    (Nm: 'FIND'; Min: 4), (Nm: 'EJECT'; Min: 4), (Nm: 'REPORT'; Min: 4), (Nm: 'LABEL'; Min: 4), (Nm: 'MODIFY'; Min: 4));

  { words that end a list of expressions in a command }
  ClauseWords: Array[1..22] of String = ('FOR', 'WHILE', 'ALL', 'NEXT', 'REST', 'RECORD', 'TO', 'OFF', 'FIELDS',
    'INDEX', 'ALIAS', 'IN', 'WITH', 'TAG', 'UNIQUE', 'DESCENDING', 'ASCENDING', 'EXCLUSIVE', 'SHARED',
    'NEW', 'NOUPDATE', 'HEADING');

Function CanonCmd(Const T: TToken): String;
  Var
    i: Integer;

  Begin
  Result := '';
  If T.Kind <> tkIdent Then
    Exit;
  For i := Low(CmdTable) to High(CmdTable) Do
    If IsKw(T, CmdTable[i].Nm, CmdTable[i].Min) Then
      Begin
      Result := CmdTable[i].Nm;
      If Result = 'GOTO' Then
        Result := 'GO';
      Exit;
      End;
  End;

Function IsClauseWord(Const T: TToken): Boolean;
  Var
    i: Integer;

  Begin
  Result := False;
  If T.Kind <> tkIdent Then
    Exit;
  For i := Low(ClauseWords) to High(ClauseWords) Do
    If T.Text = ClauseWords[i] Then
      Begin
      Result := True;
      Exit;
      End;
  End;

Type
  TParse = Record
    Toks: TTokens;
    P: Integer;
    Line: AnsiString;
    End;

Function PMore(Var Ps: TParse): Boolean;
  Begin
  Result := Ps.P < Length(Ps.Toks);
  End;

Function PTok(Var Ps: TParse): TToken;
  Begin
  If Ps.P < Length(Ps.Toks) Then
    Result := Ps.Toks[Ps.P]
  Else
    Begin
    Result := Default(TToken);
    Result.Kind := tkEOL;
    End;
  End;

Function PNext(Var Ps: TParse; k: Integer): TToken;
  Begin
  If Ps.P + k < Length(Ps.Toks) Then
    Result := Ps.Toks[Ps.P + k]
  Else
    Begin
    Result := Default(TToken);
    Result.Kind := tkEOL;
    End;
  End;

Function PIsOp(Var Ps: TParse; Const O: String): Boolean;
  Begin
  Result := PMore(Ps) and IsOp(Ps.Toks[Ps.P], O);
  End;

Function PKw(Var Ps: TParse; Const Kw: String; Min: Integer = 4): Boolean;
  Begin
  Result := PMore(Ps) and IsKw(Ps.Toks[Ps.P], Kw, Min);
  End;

Function PExpr(Var Ps: TParse): TXNode;
  Begin
  Result := ParseExprAt(Ps.Toks, Ps.P);
  End;

Procedure AddE(S: TXStmt; N: TXNode);
  Begin
  SetLength(S.E, Length(S.E) + 1);
  S.E[High(S.E)] := N;
  End;

Procedure AddE2(S: TXStmt; N: TXNode);
  Begin
  SetLength(S.E2, Length(S.E2) + 1);
  S.E2[High(S.E2)] := N;
  End;

Procedure AddName(S: TXStmt; Const Nm: String);
  Begin
  SetLength(S.Names, Length(S.Names) + 1);
  S.Names[High(S.Names)] := Nm;
  End;

Function MakeLit(Const Str: AnsiString): TXNode;
  Begin
  Result := TXNode.Create;
  Result.Kind := nkLit;
  Result.Lit := VChar(Str);
  End;

{ a file name in a command: a string, (expression), &macro, or bare text up to the next blank or comma }
Function PFileSpec(Var Ps: TParse): TXNode;
  Var
    T: TToken;
    StartP, EndP, k: Integer;
    Txt: AnsiString;

  Begin
  T := PTok(Ps);
  If T.Kind = tkStr Then
    Begin
    Inc(Ps.P);
    Result := MakeLit(T.Text);
    Exit;
    End;
  If IsOp(T, '(') Then
    Begin
    Result := PExpr(Ps);
    Exit;
    End;
  If T.Kind = tkMacro Then
    Begin
    Result := PExpr(Ps);
    Exit;
    End;
  StartP := T.Pos;
  k := Ps.P;
  Inc(Ps.P);
  While PMore(Ps) and Not Ps.Toks[Ps.P].Sp and Not IsOp(Ps.Toks[Ps.P], ',') Do
    Inc(Ps.P);
  If Ps.P < Length(Ps.Toks) Then
    EndP := Ps.Toks[Ps.P].Pos
  Else
    EndP := Length(Ps.Line) + 1;
  Txt := Trim(Copy(Ps.Line, StartP, EndP - StartP));
  Result := MakeLit(Txt);
  End;

{ names after TO and similar: a b, c d }
Procedure PNameList(Var Ps: TParse; S: TXStmt);
  Begin
  Repeat
    If PTok(Ps).Kind <> tkIdent Then
      XError('syntax error: name expected', 1);
    AddName(S, PTok(Ps).Text);
    Inc(Ps.P);
    If PIsOp(Ps, '->') Then
      Begin
      Inc(Ps.P);
      S.Names[High(S.Names)] := S.Names[High(S.Names)] + '->' + PTok(Ps).Text;
      Inc(Ps.P);
      End;
    If PIsOp(Ps, ',') Then
      Begin
      Inc(Ps.P);
      Continue;
      End;
    Break;
  Until False;
  End;

{ scope, FOR, WHILE, TO and the other trailing clauses.  ToVars: TO takes variable names, else a file }
Procedure PClauses(Var Ps: TParse; S: TXStmt; ToVars: Boolean);
  Var
    T: TToken;

  Begin
  While PMore(Ps) Do
    Begin
    T := PTok(Ps);
    If T.Kind <> tkIdent Then
      XError('syntax error at ' + T.Text, 1);
    If T.Text = 'FOR' Then
      Begin
      Inc(Ps.P);
      S.ForE := PExpr(Ps);
      End
    Else
      If T.Text = 'WHILE' Then
        Begin
        Inc(Ps.P);
        S.WhileE := PExpr(Ps);
        End
      Else
        If T.Text = 'ALL' Then
          Begin
          Inc(Ps.P);
          S.Scope := scAll;
          End
        Else
          If T.Text = 'REST' Then
            Begin
            Inc(Ps.P);
            S.Scope := scRest;
            End
          Else
            If T.Text = 'NEXT' Then
              Begin
              Inc(Ps.P);
              S.Scope := scNext;
              S.ScopeE := PExpr(Ps);
              End
            Else
              If T.Text = 'RECORD' Then
                Begin
                Inc(Ps.P);
                S.Scope := scRecord;
                S.ScopeE := PExpr(Ps);
                End
              Else
                If T.Text = 'IN' Then
                  Begin
                  Inc(Ps.P);
                  S.InE := PExpr(Ps);
                  End
                Else
                  If T.Text = 'TO' Then
                    Begin
                    Inc(Ps.P);
                    If ToVars Then
                      PNameList(Ps, S)
                    Else
                      Begin
                      If PKw(Ps, 'PRINTER', 4) Then
                        Begin
                        Inc(Ps.P);
                        S.Opts := S.Opts + 'PRINTER ';
                        End
                      Else
                        Begin
                        If PKw(Ps, 'FILE', 4) Then
                          Inc(Ps.P);
                        S.ToE := PFileSpec(Ps);
                        End;
                      End;
                    End
                  Else
                    If (T.Text = 'HEADING') and (S.Cmd = 'REPORT') Then
                      Begin
                      Inc(Ps.P);
                      S.ExtraE := PExpr(Ps);
                      End
                    Else
                    If T.Text = 'FIELDS' Then
                      Begin
                      Inc(Ps.P);
                      Repeat
                        AddE(S, PExpr(Ps));
                        If PIsOp(Ps, ',') Then
                          Begin
                          Inc(Ps.P);
                          Continue;
                          End;
                        Break;
                      Until False;
                      End
                    Else
                      If (T.Text = 'WITH') and (Ps.P + 1 < Length(Ps.Toks)) Then
                        Begin                          { DELIMITED WITH "'" / BLANK / TAB }
                        Inc(Ps.P);
                        S.TargetName := PTok(Ps).Text;
                        S.Opts := S.Opts + 'WITH ';
                        Inc(Ps.P);
                        End
                      Else
                        Begin
                        { a flag word: OFF, UNIQUE, DESCENDING, EXCLUSIVE ... }
                        S.Opts := S.Opts + T.Text + ' ';
                        Inc(Ps.P);
                        End;
    End;
  S.Opts := ' ' + S.Opts;
  End;

Function ParseStatement(Const Line: AnsiString; Const Toks: TTokens; LineNo: Integer): TXStmt;
  Var
    Ps: TParse;
    S: TXStmt;
    T, T2: TToken;
    Cmd: String;
    N, DimN: TXNode;
    A, B: Integer;

  Procedure ExprList(Dest: TXStmt; Stop2: Boolean);
    Var
      X0, X1: Integer;

    Begin
    While PMore(Ps) and Not IsClauseWord(PTok(Ps)) Do
      Begin
      X0 := Ps.P;
      AddE(Dest, PExpr(Ps));
      X1 := Ps.P;
      SetLength(Dest.Texts, Length(Dest.Texts) + 1);
      If X1 < Length(Ps.Toks) Then
        Dest.Texts[High(Dest.Texts)] := Trim(Copy(Ps.Line, Ps.Toks[X0].Pos, Ps.Toks[X1].Pos - Ps.Toks[X0].Pos))
      Else
        Dest.Texts[High(Dest.Texts)] := Trim(Copy(Ps.Line, Ps.Toks[X0].Pos, Length(Ps.Line)));
      If (Dest.Texts[High(Dest.Texts)] <> '') and (Dest.Texts[High(Dest.Texts)][Length(Dest.Texts[High(Dest.Texts)])] = ',') Then
        Dest.Texts[High(Dest.Texts)] := Trim(Copy(Dest.Texts[High(Dest.Texts)], 1, Length(Dest.Texts[High(Dest.Texts)]) - 1));
      If PIsOp(Ps, ',') Then
        Inc(Ps.P)
      Else
        Break;
      End;
    End;

  Begin
  S := TXStmt.Create;
  S.Line := LineNo;
  S.Kind := skNop;
  S.Scope := scNone;
  Result := S;
  Ps.Toks := Toks;
  Ps.P := 0;
  Ps.Line := Line;
  If Length(Toks) = 0 Then
    Exit;
  T := Toks[0];
  Try
    { ? and ?? }
    If IsOp(T, '?') Then
      Begin
      S.Kind := skPrint;
      Inc(Ps.P);
      If PIsOp(Ps, '?') and Not PTok(Ps).Sp Then
        Begin
        S.Opts := 'NONL';
        Inc(Ps.P);
        End;
      While PMore(Ps) Do
        Begin
        If PIsOp(Ps, ',') Then
          AddE(S, ParseExpression('NIL'))               { an item left out, as a #command can leave one }
        Else
          AddE(S, PExpr(Ps));
        If PIsOp(Ps, ',') Then
          Begin
          Inc(Ps.P);
          If Not PMore(Ps) Then
            AddE(S, ParseExpression('NIL'));
          End
        Else
          Break;
        End;
      If PMore(Ps) Then
        XError('syntax error at ' + PTok(Ps).Text, 1);
      Exit;
      End;
    { @ row, col [, row2, col2] [SAY expr] [GET var] [PICTURE p] [VALID e] [WHEN e] [RANGE a, b] [COLOR c] [MESSAGE m]
      @ row, col CLEAR [TO row2, col2]      @ row, col TO row2, col2 [DOUBLE]      @ row, col PROMPT text [MESSAGE m]
      E[0..1] row and column, E[2..3] the second corner; E2: 0 SAY picture, 1 colour, 2 GET picture, 3 VALID,
      4 WHEN, 5 RANGE low, 6 RANGE high, 7 GET colour, 8 MESSAGE; ExtraE the SAY expression, ToE the GET variable }
    If IsOp(T, '@') Then
      Begin
      S.Kind := skCmd;
      S.Cmd := '@';
      S.Opts := ' ';
      Inc(Ps.P);
      AddE(S, PExpr(Ps));
      If Not PIsOp(Ps, ',') Then
        XError('syntax error: , expected', 1);
      Inc(Ps.P);
      AddE(S, PExpr(Ps));
      For A := 0 to 9 Do
        AddE2(S, Nil);
      B := 0;                                       { 0 SAY, 1 GET: which a PICTURE or COLOR belongs to }
      If PIsOp(Ps, ',') Then
        Begin
        Inc(Ps.P);
        AddE(S, PExpr(Ps));
        If Not PIsOp(Ps, ',') Then
          XError('syntax error: , expected', 1);
        Inc(Ps.P);
        AddE(S, PExpr(Ps));
        End;
      While PMore(Ps) Do
        Begin
        If PKw(Ps, 'SAY', 3) Then
          Begin
          Inc(Ps.P);
          S.ExtraE := PExpr(Ps);
          S.Opts := S.Opts + 'SAY ';
          B := 0;
          End
        Else
        If PKw(Ps, 'GET', 3) Then
          Begin
          Inc(Ps.P);
          S.ToE := ParseTargetAt(Ps.Toks, Ps.P);
          S.Opts := S.Opts + 'GET ';
          B := 1;
          End
        Else
        If PKw(Ps, 'PICTURE', 4) Then
          Begin
          Inc(Ps.P);
          S.E2[B * 2] := PExpr(Ps);
          End
        Else
        If PKw(Ps, 'COLOR', 4) Then
          Begin
          Inc(Ps.P);
          If B = 1 Then S.E2[7] := PExpr(Ps) Else S.E2[1] := PExpr(Ps);
          End
        Else
        If PKw(Ps, 'VALID', 4) Then
          Begin
          Inc(Ps.P);
          S.E2[3] := PExpr(Ps);
          End
        Else
        If PKw(Ps, 'WHEN', 4) Then
          Begin
          Inc(Ps.P);
          S.E2[4] := PExpr(Ps);
          End
        Else
        If PKw(Ps, 'RANGE', 4) Then
          Begin
          Inc(Ps.P);
          S.E2[5] := PExpr(Ps);
          If Not PIsOp(Ps, ',') Then
            XError('syntax error: , expected', 1);
          Inc(Ps.P);
          S.E2[6] := PExpr(Ps);
          End
        Else
        If PKw(Ps, 'MESSAGE', 4) Then
          Begin
          Inc(Ps.P);
          S.E2[8] := PExpr(Ps);
          End
        Else
        If PKw(Ps, 'CLEAR', 4) Then
          Begin
          Inc(Ps.P);
          S.Opts := S.Opts + 'CLEAR ';
          End
        Else
        If PKw(Ps, 'TO', 2) Then
          Begin
          Inc(Ps.P);
          AddE(S, PExpr(Ps));
          If Not PIsOp(Ps, ',') Then
            XError('syntax error: , expected', 1);
          Inc(Ps.P);
          AddE(S, PExpr(Ps));
          S.Opts := S.Opts + 'TO ';
          End
        Else
        If PKw(Ps, 'DOUBLE', 4) Then
          Begin
          Inc(Ps.P);
          S.Opts := S.Opts + 'DOUBLE ';
          End
        Else
        If PKw(Ps, 'PROMPT', 4) Then
          Begin
          Inc(Ps.P);
          S.ExtraE := PExpr(Ps);
          S.Opts := S.Opts + 'PROMPT ';
          End
        Else
          XError('syntax error at ' + PTok(Ps).Text, 1);
        End;
      Exit;
      End;
    If (((T.Kind = tkMacro) or (T.Kind = tkMacroT)) or
        (IsOp(PNext(Ps, 1), '->') and ((PNext(Ps, 2).Kind = tkMacro) or (PNext(Ps, 2).Kind = tkMacroT)))) and
       ((T.Kind = tkMacroT) or IsOp(PNext(Ps, 1), '->') or ((PNext(Ps, 1).Kind = tkOp) and
        ((PNext(Ps, 1).Text = ':=') or (PNext(Ps, 1).Text = '+=') or (PNext(Ps, 1).Text = '-=') or
         (PNext(Ps, 1).Text = '*=') or (PNext(Ps, 1).Text = '/=') or (PNext(Ps, 1).Text = '=') or
         (PNext(Ps, 1).Text = '++') or (PNext(Ps, 1).Text = '--')))) Then
      Begin                                            { &name := value, n&x := value }
      S.ExtraE := ParseTargetAt(Ps.Toks, Ps.P);
      If PTok(Ps).Kind <> tkOp Then
        XError('syntax error at ' + PTok(Ps).Text, 1);
      S.Kind := skAssign;
      S.Op := PTok(Ps).Text;
      If Not ((S.Op = ':=') or (S.Op = '=') or (S.Op = '+=') or (S.Op = '-=') or (S.Op = '*=') or (S.Op = '/=') or
              (S.Op = '%=') or (S.Op = '^=') or (S.Op = '++') or (S.Op = '--')) Then
        XError('syntax error at ' + S.Op, 1);
      Inc(Ps.P);
      If (S.Op <> '++') and (S.Op <> '--') Then
        AddE(S, PExpr(Ps));
      If PMore(Ps) Then
        XError('syntax error at ' + PTok(Ps).Text, 1);
      Exit;
      End;
    If T.Kind = tkMacro Then
      Begin
      S.Kind := skCmd;
      S.Cmd := '&';
      S.TargetName := T.Text;
      Exit;
      End;
    If T.Kind <> tkIdent Then
      XError('syntax error at ' + T.Text, 1);
    T2 := PNext(Ps, 1);
    { an array element:  a[i] := expr, a[i][j] += expr, a[i]++ }
    If IsOp(T2, '[') or (IsOp(T2, ':') and (PNext(Ps, 2).Kind = tkIdent)) Then
      Begin
      S.ExtraE := ParseTargetAt(Ps.Toks, Ps.P);
      If (S.ExtraE.Kind = nkIncr) and Not PMore(Ps) Then
        Begin                                          { a[i]++ was read as an expression }
        N := S.ExtraE;
        S.ExtraE := N.L;
        N.L := Nil;
        S.Kind := skAssign;
        S.Op := N.Name;
        N.Free;
        Exit;
        End;
      If (S.ExtraE.Kind = nkMsg) and (S.ExtraE.Field = 'CALL') and Not PMore(Ps) Then
        Begin                                          { obj:method(args) as a statement }
        S.Kind := skCallExpr;
        AddE(S, S.ExtraE);
        S.ExtraE := Nil;
        Exit;
        End;
      If Not (S.ExtraE.Kind in [nkIndex, nkMsg]) or (PTok(Ps).Kind <> tkOp) Then
        XError('syntax error at ' + PTok(Ps).Text, 1);
      S.Kind := skAssign;
      S.Op := PTok(Ps).Text;
      If Not ((S.Op = ':=') or (S.Op = '=') or (S.Op = '+=') or (S.Op = '-=') or (S.Op = '*=') or (S.Op = '/=') or
              (S.Op = '%=') or (S.Op = '^=') or (S.Op = '++') or (S.Op = '--')) Then
        XError('syntax error at ' + S.Op, 1);
      Inc(Ps.P);
      If (S.Op <> '++') and (S.Op <> '--') Then
        AddE(S, PExpr(Ps));
      If PMore(Ps) Then
        XError('syntax error at ' + PTok(Ps).Text, 1);
      Exit;
      End;
    { assignment:  name = expr, name := expr, name += expr, alias->name = expr, name++ }
    If (T2.Kind = tkOp) and ((T2.Text = ':=') or (T2.Text = '+=') or (T2.Text = '-=') or (T2.Text = '*=') or
       (T2.Text = '/=') or (T2.Text = '%=') or (T2.Text = '^=') or (T2.Text = '++') or (T2.Text = '--') or
       (T2.Text = '=')) Then
      Begin
      S.Kind := skAssign;
      S.TargetName := T.Text;
      S.Op := T2.Text;
      Ps.P := 2;
      If (S.Op = '++') or (S.Op = '--') Then
        Exit;
      AddE(S, PExpr(Ps));
      If PMore(Ps) Then
        XError('syntax error at ' + PTok(Ps).Text, 1);
      Exit;
    End;
    If IsOp(T2, '->') and (PNext(Ps, 2).Kind = tkIdent) and (PNext(Ps, 3).Kind = tkOp) and
       ((PNext(Ps, 3).Text = ':=') or (PNext(Ps, 3).Text = '=') or (PNext(Ps, 3).Text = '+=') or (PNext(Ps, 3).Text = '-=')) Then
      Begin
      S.Kind := skAssign;
      S.TargetAlias := T.Text;
      S.TargetName := PNext(Ps, 2).Text;
      S.Op := PNext(Ps, 3).Text;
      Ps.P := 4;
      AddE(S, PExpr(Ps));
      Exit;
      End;
    { control flow }
    If T.Text = 'IF' Then
      Begin
      S.Kind := skIf;
      Inc(Ps.P);
      AddE(S, PExpr(Ps));
      Exit;
      End;
    If T.Text = 'ELSEIF' Then
      Begin
      S.Kind := skElseIf;
      Inc(Ps.P);
      AddE(S, PExpr(Ps));
      Exit;
      End;
    If T.Text = 'ELSE' Then
      Begin
      S.Kind := skElse;
      Exit;
      End;
    If T.Text = 'ENDIF' Then
      Begin
      S.Kind := skEndIf;
      Exit;
      End;
    If (T.Text = 'END') Then
      Begin
      T2 := PNext(Ps, 1);
      If T2.Kind = tkEOL Then
        S.Kind := skNop                        { a bare END closes whatever the loader finds open }
      Else
        If IsKw(T2, 'IF', 2) Then S.Kind := skEndIf
        Else If IsKw(T2, 'DO', 2) Then S.Kind := skEndDo
        Else If IsKw(T2, 'CASE', 4) Then S.Kind := skEndCase
        Else If IsKw(T2, 'SEQUENCE', 4) Then S.Kind := skEndSeq
        Else XError('syntax error after END', 1);
      If S.Kind = skNop Then
        S.Opts := 'END';
      Exit;
      End;
    If (T.Text = 'BEGIN') and IsKw(PNext(Ps, 1), 'SEQUENCE', 4) Then
      Begin
      S.Kind := skBegin;
      Exit;
      End;
    If (T.Text = 'RECOVER') Then
      Begin
      S.Kind := skRecover;
      Inc(Ps.P);
      If PKw(Ps, 'USING', 4) Then
        Begin
        Inc(Ps.P);
        PNameList(Ps, S);
        End;
      Exit;
      End;
    If (T.Text = 'BREAK') Then
      Begin
      S.Kind := skBreak;
      Inc(Ps.P);
      If PMore(Ps) Then
        AddE(S, PExpr(Ps));
      Exit;
      End;
    If (T.Text = 'ENDDO') Then
      Begin
      S.Kind := skEndDo;
      Exit;
      End;
    If T.Text = 'SWITCH' Then
      Begin
      S.Kind := skSwitch;
      Inc(Ps.P);
      AddE(S, PExpr(Ps));
      Exit;
      End;
    If T.Text = 'ENDSWITCH' Then
      Begin
      S.Kind := skEndSwitch;
      Exit;
      End;
    If (T.Text = 'ENDCASE') Then
      Begin
      S.Kind := skEndCase;
      Exit;
      End;
    If (T.Text = 'DO') Then
      Begin
      T2 := PNext(Ps, 1);
      If IsKw(T2, 'WHILE', 4) Then
        Begin
        S.Kind := skWhile;
        Inc(Ps.P, 2);
        AddE(S, PExpr(Ps));
        Exit;
        End;
      If IsKw(T2, 'CASE', 4) Then
        Begin
        S.Kind := skDoCase;
        Exit;
        End;
      S.Kind := skDoProc;
      Inc(Ps.P);
      If PTok(Ps).Kind = tkMacro Then
        Begin
        S.TargetName := '&' + PTok(Ps).Text;
        Inc(Ps.P);
        End
      Else
        Begin
        If PTok(Ps).Kind <> tkIdent Then
          XError('syntax error: procedure name expected', 1);
        S.TargetName := PTok(Ps).Text;
        Inc(Ps.P);
        { names like a.b }
        While PIsOp(Ps, '.') And (PNext(Ps, 1).Kind = tkIdent) Do
          Begin
          S.TargetName := S.TargetName + '.' + PNext(Ps, 1).Text;
          Inc(Ps.P, 2);
          End;
        End;
      If PKw(Ps, 'WITH', 4) Then
        Begin
        Inc(Ps.P);
        Repeat
          { a plain variable name is passed by reference, as DO ... WITH does; (name) passes the value }
          SetLength(S.Texts, Length(S.Texts) + 1);
          If (PTok(Ps).Kind = tkIdent) and ((PNext(Ps, 1).Kind = tkEOL) or IsOp(PNext(Ps, 1), ',')) Then
            S.Texts[High(S.Texts)] := 'R'
          Else
            S.Texts[High(S.Texts)] := 'V';
          AddE(S, PExpr(Ps));
          If PIsOp(Ps, ',') Then
            Begin
            Inc(Ps.P);
            Continue;
            End;
          Break;
        Until False;
        End;
      Exit;
      End;
    If T.Text = 'WHILE' Then
      Begin
      S.Kind := skWhile;
      Inc(Ps.P);
      AddE(S, PExpr(Ps));
      Exit;
      End;
    If T.Text = 'CASE' Then
      Begin
      S.Kind := skCase;
      Inc(Ps.P);
      AddE(S, PExpr(Ps));
      Exit;
      End;
    If T.Text = 'OTHERWISE' Then
      Begin
      S.Kind := skOtherwise;
      Exit;
      End;
    If T.Text = 'LOOP' Then
      Begin
      S.Kind := skLoop;
      Exit;
      End;
    If T.Text = 'EXIT' Then
      Begin
      S.Kind := skExit;
      Exit;
      End;
    If T.Text = 'NEXT' Then
      Begin
      S.Kind := skNext;
      Exit;
      End;
    If (T.Text = 'FOR') and IsKw(PNext(Ps, 1), 'EACH', 4) and (PNext(Ps, 2).Kind = tkIdent) Then
      Begin
      { FOR EACH v [, w ...] IN collection [, collection ...] [DESCEND] }
      S.Kind := skFor;
      S.Opts := 'EACH';
      S.TargetName := PNext(Ps, 2).Text;
      Inc(Ps.P, 3);
      While IsOp(PTok(Ps), ',') and (PNext(Ps, 1).Kind = tkIdent) Do
        Begin
        SetLength(S.Names, Length(S.Names) + 1);
        S.Names[High(S.Names)] := PNext(Ps, 1).Text;
        Inc(Ps.P, 2);
        End;
      If Not IsKw(PTok(Ps), 'IN', 2) Then
        XError('syntax error at ' + PTok(Ps).Text, 1);
      Inc(Ps.P);
      AddE(S, PExpr(Ps));
      While IsOp(PTok(Ps), ',') Do
        Begin
        Inc(Ps.P);
        AddE(S, PExpr(Ps));
        End;
      If Length(S.E) <> Length(S.Names) + 1 Then
        XError('FOR EACH needs as many collections as variables', 1);
      If PKw(Ps, 'DESCEND', 4) Then
        Begin
        S.Opts := 'EACH DESC';
        Inc(Ps.P);
        End;
      Exit;
      End;
    If T.Text = 'FOR' Then
      Begin
      { FOR v := a TO b [STEP c] }
      S.Kind := skFor;
      Inc(Ps.P);
      If PTok(Ps).Kind <> tkIdent Then
        XError('syntax error: loop variable expected', 1);
      S.TargetName := PTok(Ps).Text;
      Inc(Ps.P);
      If Not (PIsOp(Ps, ':=') or PIsOp(Ps, '=')) Then
        XError('syntax error: := expected', 1);
      Inc(Ps.P);
      AddE(S, PExpr(Ps));
      If Not PKw(Ps, 'TO', 2) Then
        XError('syntax error: TO expected', 1);
      Inc(Ps.P);
      AddE(S, PExpr(Ps));
      If PKw(Ps, 'STEP', 4) Then
        Begin
        Inc(Ps.P);
        AddE(S, PExpr(Ps));
        End;
      Exit;
      End;
    If T.Text = 'RETURN' Then
      Begin
      S.Kind := skReturn;
      Inc(Ps.P);
      If PMore(Ps) Then
        AddE(S, PExpr(Ps));
      Exit;
      End;
    If (T.Text = 'PARAMETERS') or (T.Text = 'LPARAMETERS') Then
      Begin
      S.Kind := skParams;
      Inc(Ps.P);
      PNameList(Ps, S);
      Exit;
      End;
    If (T.Text = 'PUBLIC') or (T.Text = 'PRIVATE') or (T.Text = 'LOCAL') or (T.Text = 'STATIC') or
       (T.Text = 'MEMVAR') or (T.Text = 'FIELD') or (T.Text = 'DECLARE') or (T.Text = 'DIMENSION') Then
      Begin
      S.Kind := skDecl;
      S.Cmd := T.Text;
      If (T.Text = 'DECLARE') or (T.Text = 'DIMENSION') Then
        S.Cmd := 'PRIVATE';
      Inc(Ps.P);
      Repeat
        If PTok(Ps).Kind <> tkIdent Then
          XError('syntax error: name expected', 1);
        AddName(S, PTok(Ps).Text);
        Inc(Ps.P);
        DimN := Nil;
        While PIsOp(Ps, '[') Do                        { name[n] or name[n, m] }
          Begin
          Inc(Ps.P);
          If DimN = Nil Then
            DimN := TXNode.Create;
          DimN.Kind := nkArr;
          Repeat
            SetLength(DimN.Args, Length(DimN.Args) + 1);
            DimN.Args[High(DimN.Args)] := PExpr(Ps);
            If PIsOp(Ps, ',') Then
              Begin
              Inc(Ps.P);
              Continue;
              End;
            Break;
          Until False;
          If Not PIsOp(Ps, ']') Then
            XError('syntax error: ] expected', 1);
          Inc(Ps.P);
          End;
        AddE2(S, DimN);
        If PIsOp(Ps, ':=') Then
          Begin
          Inc(Ps.P);
          AddE(S, PExpr(Ps));
          End
        Else
          AddE(S, Nil);
        If PIsOp(Ps, ',') Then
          Begin
          Inc(Ps.P);
          Continue;
          End;
        Break;
      Until False;
      Exit;
      End;
    If T.Text = 'STORE' Then
      Begin
      S.Kind := skStore;
      Inc(Ps.P);
      AddE(S, PExpr(Ps));
      If Not PKw(Ps, 'TO', 2) Then
        XError('syntax error: TO expected', 1);
      Inc(Ps.P);
      PNameList(Ps, S);
      Exit;
    End;
    { a function call as a statement }
    If IsOp(T2, '(') and (CanonCmd(T) = '') Then
      Begin
      S.Kind := skCallExpr;
      AddE(S, PExpr(Ps));
      Exit;
      End;
    { commands }
    Cmd := CanonCmd(T);
    If Cmd = '' Then
      Begin
      S.Kind := skCmd;
      S.Cmd := '?UNKNOWN';
      S.TargetName := T.Text;
      Exit;
      End;
    S.Kind := skCmd;
    S.Cmd := Cmd;
    Inc(Ps.P);
    If Cmd = 'USE' Then
      Begin
      If PMore(Ps) and Not IsClauseWord(PTok(Ps)) Then
        AddE(S, PFileSpec(Ps));
      While PMore(Ps) Do
        Begin
        If PKw(Ps, 'INDEX', 4) Then
          Begin
          Inc(Ps.P);
          Repeat
            AddE2(S, PFileSpec(Ps));
            If PIsOp(Ps, ',') Then
              Begin
              Inc(Ps.P);
              Continue;
              End;
            Break;
          Until False;
          End
        Else
          If PKw(Ps, 'ALIAS', 4) Then
            Begin
            Inc(Ps.P);
            S.ToName := PTok(Ps).Text;
            Inc(Ps.P);
            End
          Else
            If PKw(Ps, 'IN', 2) Then
              Begin
              Inc(Ps.P);
              S.InE := PExpr(Ps);
              End
            Else
              Begin
              S.Opts := S.Opts + PTok(Ps).Text + ' ';
              Inc(Ps.P);
              End;
        End;
      S.Opts := ' ' + S.Opts;
      Exit;
      End;
    If Cmd = 'SELECT' Then
      Begin
      If (PTok(Ps).Kind = tkIdent) and (PNext(Ps, 1).Kind = tkEOL) Then
        Begin
        AddName(S, PTok(Ps).Text);
        Inc(Ps.P);
        End
      Else
        AddE(S, PExpr(Ps));
      Exit;
      End;
    If Cmd = 'GO' Then
      Begin
      If PKw(Ps, 'TOP', 3) Then
        Begin
        S.Opts := ' TOP ';
        Inc(Ps.P);
        End
      Else
        If PKw(Ps, 'BOTTOM', 4) Then
          Begin
          S.Opts := ' BOTTOM ';
          Inc(Ps.P);
          End
        Else
          Begin
          If PKw(Ps, 'RECORD', 4) Then
            Inc(Ps.P);
          AddE(S, PExpr(Ps));
          End;
      If PKw(Ps, 'IN', 2) Then
        Begin
        Inc(Ps.P);
        S.InE := PExpr(Ps);
        End;
      Exit;
      End;
    If Cmd = 'SKIP' Then
      Begin
      If PMore(Ps) and Not PKw(Ps, 'IN', 2) Then
        AddE(S, PExpr(Ps));
      If PKw(Ps, 'IN', 2) Then
        Begin
        Inc(Ps.P);
        S.InE := PExpr(Ps);
        End;
      Exit;
      End;
    If Cmd = 'APPEND' Then
      Begin
      If PKw(Ps, 'FROM', 4) Then
        Begin
        Inc(Ps.P);
        S.ToE := PFileSpec(Ps);
        S.Opts := 'FROM ';
        PClauses(Ps, S, False);
        Exit;
        End;
      If PKw(Ps, 'BLANK', 4) Then
        Begin
        S.Opts := ' BLANK ';
        Inc(Ps.P);
        End;
      If PKw(Ps, 'IN', 2) Then
        Begin
        Inc(Ps.P);
        S.InE := PExpr(Ps);
        End;
      Exit;
      End;
    If Cmd = 'REPLACE' Then
      Begin
      { [scope] f WITH e [, f WITH e ...] [FOR] [WHILE] }
      If PKw(Ps, 'ALL', 3) or PKw(Ps, 'NEXT', 4) or PKw(Ps, 'REST', 4) or PKw(Ps, 'RECORD', 4) Then
        Begin
        If PKw(Ps, 'ALL', 3) Then S.Scope := scAll
        Else If PKw(Ps, 'REST', 4) Then S.Scope := scRest
        Else If PKw(Ps, 'NEXT', 4) Then S.Scope := scNext
        Else S.Scope := scRecord;
        Inc(Ps.P);
        If S.Scope in [scNext, scRecord] Then
          S.ScopeE := PExpr(Ps);
        End;
      Repeat
        If PTok(Ps).Kind <> tkIdent Then
          XError('syntax error: field name expected', 1);
        AddName(S, PTok(Ps).Text);
        Inc(Ps.P);
        If PIsOp(Ps, '->') Then
          Begin
          Inc(Ps.P);
          S.Names[High(S.Names)] := S.Names[High(S.Names)] + '->' + PTok(Ps).Text;
          Inc(Ps.P);
          End;
        If Not PKw(Ps, 'WITH', 4) Then
          XError('syntax error: WITH expected', 1);
        Inc(Ps.P);
        AddE2(S, PExpr(Ps));
        If PIsOp(Ps, ',') Then
          Begin
          Inc(Ps.P);
          Continue;
          End;
        Break;
      Until False;
      PClauses(Ps, S, True);
      Exit;
      End;
    If (Cmd = 'DELETE') or (Cmd = 'RECALL') or (Cmd = 'PACK') or (Cmd = 'ZAP') or (Cmd = 'CONTINUE') or
       (Cmd = 'LOCATE') or (Cmd = 'COUNT') or (Cmd = 'REINDEX') Then
      Begin
      PClauses(Ps, S, True);
      Exit;
      End;
    If (Cmd = 'LIST') or (Cmd = 'DISPLAY') Then
      Begin
      If PKw(Ps, 'STRUCTURE', 4) Then
        Begin
        S.Opts := ' STRUCTURE ';
        Inc(Ps.P);
        Exit;
        End;
      If PKw(Ps, 'MEMORY', 3) or PKw(Ps, 'STATUS', 4) or PKw(Ps, 'FILES', 4) Then
        Begin
        S.Opts := ' ' + PTok(Ps).Text + ' ';
        Inc(Ps.P);
        Exit;
        End;
      ExprList(S, False);
      PClauses(Ps, S, False);
      Exit;
      End;
    If (Cmd = 'SUM') or (Cmd = 'AVERAGE') Then
      Begin
      ExprList(S, False);
      PClauses(Ps, S, True);
      Exit;
      End;
    If Cmd = 'EJECT' Then
      Exit;
    If (Cmd = 'REPORT') or (Cmd = 'LABEL') Then
      Begin
      If PKw(Ps, 'FORM', 4) Then
        Inc(Ps.P);
      AddE(S, PFileSpec(Ps));
      PClauses(Ps, S, False);
      Exit;
      End;
    If Cmd = 'FIND' Then
      Begin
      { FIND text  /  FIND "text"  /  FIND &macro : bare text is the key }
      If (PTok(Ps).Kind = tkStr) or (PTok(Ps).Kind = tkMacro) Then
        AddE(S, PExpr(Ps))
      Else
        Begin
        AddE(S, MakeLit(Trim(Copy(Ps.Line, PTok(Ps).Pos, Length(Ps.Line)))));
        Ps.P := Length(Ps.Toks);
        End;
      Exit;
      End;
    If Cmd = 'SEEK' Then
      Begin
      AddE(S, PExpr(Ps));
      PClauses(Ps, S, True);
      Exit;
      End;
    If Cmd = 'INDEX' Then
      Begin
      If Not PKw(Ps, 'ON', 2) Then
        XError('syntax error: ON expected', 1);
      Inc(Ps.P);
      A := Ps.P;
      N := PExpr(Ps);
      B := Ps.P;
      AddE(S, N);
      { the expression text, for the index header }
      If B < Length(Ps.Toks) Then
        S.ToName := Trim(Copy(Ps.Line, Ps.Toks[A].Pos, Ps.Toks[B].Pos - Ps.Toks[A].Pos))
      Else
        S.ToName := Trim(Copy(Ps.Line, Ps.Toks[A].Pos, Length(Ps.Line)));
      While PMore(Ps) Do
        Begin
        If PKw(Ps, 'TO', 2) Then
          Begin
          Inc(Ps.P);
          S.ToE := PFileSpec(Ps);
          End
        Else
          If PKw(Ps, 'TAG', 3) Then
            Begin
            Inc(Ps.P);
            S.ExtraE := MakeLit(PTok(Ps).Text);
            Inc(Ps.P);
            If PKw(Ps, 'OF', 2) Then
              Begin
              Inc(Ps.P);
              S.ToE := PFileSpec(Ps);
              End;
            End
          Else
            If PKw(Ps, 'FOR', 3) Then
              Begin
              Inc(Ps.P);
              A := Ps.P;
              S.ForE := PExpr(Ps);
              B := Ps.P;
              If B < Length(Ps.Toks) Then
                S.TargetAlias := Trim(Copy(Ps.Line, Ps.Toks[A].Pos, Ps.Toks[B].Pos - Ps.Toks[A].Pos))
              Else
                S.TargetAlias := Trim(Copy(Ps.Line, Ps.Toks[A].Pos, Length(Ps.Line)));
              End
            Else
              Begin
              S.Opts := S.Opts + PTok(Ps).Text + ' ';
              Inc(Ps.P);
              End;
        End;
      S.Opts := ' ' + S.Opts;
      Exit;
      End;
    If Cmd = 'SET' Then
      Begin
      If PTok(Ps).Kind <> tkIdent Then
        XError('syntax error: SET what?', 1);
      AddName(S, PTok(Ps).Text);
      Inc(Ps.P);
      If PKw(Ps, 'TO', 2) Then
        Begin
        Inc(Ps.P);
        S.Opts := ' TO ';
        If PMore(Ps) and (S.Names[0] = 'RELATION') Then
          Begin
          While PMore(Ps) Do
            Begin
            If PKw(Ps, 'ADDITIVE', 4) Then
              Begin
              S.Opts := S.Opts + 'ADDITIVE ';
              Inc(Ps.P);
              Continue;
              End;
            A := Ps.P;
            PExpr(Ps).Free;
            B := Ps.P;
            If Not PKw(Ps, 'INTO', 4) Then
              XError('syntax error: INTO expected', 1);
            Inc(Ps.P);
            If PTok(Ps).Kind <> tkIdent Then
              XError('syntax error: alias expected', 1);
            AddName(S, PTok(Ps).Text);
            AddName(S, Trim(Copy(Ps.Line, Ps.Toks[A].Pos, Ps.Toks[B].Pos - Ps.Toks[A].Pos)));
            Inc(Ps.P);
            If PIsOp(Ps, ',') Then
              Inc(Ps.P);
            End;
          S.Opts := ' TO ' + S.Opts;
          End
        Else
        If PMore(Ps) and ((S.Names[0] = 'COLOR') or (S.Names[0] = 'COLOUR')) Then
          Begin
          If PTok(Ps).Kind = tkStr Then
            AddE(S, PExpr(Ps))
          Else
            S.ToName := Trim(Copy(Ps.Line, PTok(Ps).Pos, Length(Ps.Line)));       { W+/B,N/W }
          Ps.P := Length(Ps.Toks);
          End
        Else
        If PMore(Ps) Then
          Begin
          { SET INDEX TO a, b  /  SET DEFAULT TO dir: file names; the rest: expressions }
          If (S.Names[0] = 'INDEX') or (S.Names[0] = 'DEFAULT') or (S.Names[0] = 'PATH') or
             (S.Names[0] = 'ALTERNATE') or (S.Names[0] = 'PRINTER') or (S.Names[0] = 'FORMAT') Then
            Repeat
              AddE(S, PFileSpec(Ps));
              If PIsOp(Ps, ',') Then
                Begin
                Inc(Ps.P);
                Continue;
                End;
              Break;
            Until False
          Else
            If (S.Names[0] = 'ORDER') or (S.Names[0] = 'DATE') or (S.Names[0] = 'EPOCH') or
               (S.Names[0] = 'DECIMALS') or (S.Names[0] = 'FILTER') or (S.Names[0] = 'CENTURY') Then
              Begin
              If (S.Names[0] <> 'FILTER') and (PTok(Ps).Kind = tkIdent) and (PNext(Ps, 1).Kind = tkEOL) Then
                Begin
                AddE(S, MakeLit(PTok(Ps).Text));
                S.Opts := S.Opts + 'NAME ';
                Inc(Ps.P);
                End
              Else
                Begin
                If S.Names[0] = 'FILTER' Then
                  Begin
                  A := Ps.P;
                  S.ToName := Trim(Copy(Ps.Line, Ps.Toks[A].Pos, Length(Ps.Line)));
                  End;
                AddE(S, PExpr(Ps));
                End;
              End
            Else
              While PMore(Ps) Do
                Begin
                If PTok(Ps).Kind = tkIdent Then
                  Begin
                  AddE(S, MakeLit(PTok(Ps).Text));
                  Inc(Ps.P);
                  End
                Else
                  AddE(S, PExpr(Ps));
                If PIsOp(Ps, ',') Then
                  Inc(Ps.P);
                End;
          End;
        End
      Else
        Begin
        While PMore(Ps) Do
          Begin
          If PTok(Ps).Kind = tkIdent Then
            S.Opts := S.Opts + PTok(Ps).Text + ' '
          Else
            AddE(S, PExpr(Ps));
          If Ps.P < Length(Ps.Toks) Then
            If Ps.Toks[Ps.P].Kind = tkIdent Then
              Inc(Ps.P);
          End;
        S.Opts := ' ' + S.Opts;
        End;
      Exit;
      End;
    If (Cmd = 'CLS') or (Cmd = 'SCREENDUMP') Then
      Exit;
    If Cmd = 'READ' Then
      Begin
      While PMore(Ps) Do
        Begin
        S.Opts := S.Opts + PTok(Ps).Text + ' ';
        Inc(Ps.P);
        End;
      S.Opts := ' ' + S.Opts;
      Exit;
      End;
    If Cmd = 'MENU' Then
      Begin
      If Not PKw(Ps, 'TO', 2) Then
        XError('syntax error: TO expected', 1);
      Inc(Ps.P);
      PNameList(Ps, S);
      Exit;
      End;
    If Cmd = 'KEYBOARD' Then
      Begin
      AddE(S, PExpr(Ps));
      Exit;
      End;
    If Cmd = 'SAVE' Then
      Begin
      If PKw(Ps, 'TO', 2) Then
        Inc(Ps.P);
      S.ToE := PFileSpec(Ps);
      If PKw(Ps, 'ALL', 3) Then
        Begin
        S.Opts := ' ALL ';
        Inc(Ps.P);
        If PKw(Ps, 'LIKE', 4) or PKw(Ps, 'EXCEPT', 6) Then
          Begin
          S.Opts := S.Opts + UpperCase(PTok(Ps).Text) + ' ';
          Inc(Ps.P);
          S.ToName := UpperCase(Trim(Copy(Ps.Line, PTok(Ps).Pos, Length(Ps.Line))));
          Ps.P := Length(Ps.Toks);
          End;
        End;
      Exit;
      End;
    If Cmd = 'RESTORE' Then
      Begin
      If PKw(Ps, 'FROM', 4) Then
        Inc(Ps.P);
      S.ToE := PFileSpec(Ps);
      If PKw(Ps, 'ADDITIVE', 4) Then
        Begin
        S.Opts := ' ADDITIVE ';
        Inc(Ps.P);
        End;
      Exit;
      End;
    If Cmd = 'RELEASE' Then
      Begin
      If PKw(Ps, 'ALL', 3) Then
        Begin
        S.Opts := ' ALL ';
        Inc(Ps.P);
        If PKw(Ps, 'LIKE', 4) or PKw(Ps, 'EXCEPT', 6) Then
          Begin
          S.Opts := S.Opts + UpperCase(PTok(Ps).Text) + ' ';
          Inc(Ps.P);
          S.ToName := UpperCase(Trim(Copy(Ps.Line, PTok(Ps).Pos, Length(Ps.Line))));
          Ps.P := Length(Ps.Toks);
          End;
        End
      Else
        If PKw(Ps, 'MODULE', 4) Then
          Ps.P := Length(Ps.Toks)
        Else
          PNameList(Ps, S);
      Exit;
      End;
    If (Cmd = 'CLEAR') or (Cmd = 'CLOSE') Then
      Begin
      While PMore(Ps) Do
        Begin
        S.Opts := S.Opts + PTok(Ps).Text + ' ';
        Inc(Ps.P);
        End;
      S.Opts := ' ' + S.Opts;
      Exit;
      End;
    If (Cmd = 'QUIT') or (Cmd = 'CANCEL') or (Cmd = 'COMMIT') or (Cmd = 'UNLOCK') Then
      Exit;
    If (Cmd = 'WAIT') or (Cmd = 'ACCEPT') or (Cmd = 'INPUT') Then
      Begin
      If PMore(Ps) and Not PKw(Ps, 'TO', 2) Then
        AddE(S, PExpr(Ps));
      If PKw(Ps, 'TO', 2) Then
        Begin
        Inc(Ps.P);
        PNameList(Ps, S);
        End;
      Exit;
      End;
    If (Cmd = 'ERASE') or (Cmd = 'TYPE') or (Cmd = 'RUN') Then
      Begin
      If PMore(Ps) Then
        AddE(S, PFileSpec(Ps));
      Exit;
      End;
    If Cmd = 'RENAME' Then
      Begin
      AddE(S, PFileSpec(Ps));
      If PKw(Ps, 'TO', 2) Then
        Inc(Ps.P);
      AddE(S, PFileSpec(Ps));
      Exit;
      End;
    If Cmd = 'ON' Then
      Begin
      S.Opts := ' ON ';
      If PKw(Ps, 'ERROR', 4) Then
        Begin
        S.Opts := ' ON ERROR ';
        Inc(Ps.P);
        If PMore(Ps) Then
          S.ToName := Trim(Copy(Ps.Line, PTok(Ps).Pos, Length(Ps.Line)));
        End;
      Ps.P := Length(Ps.Toks);
      Exit;
      End;
    If Cmd = 'COPY' Then
      Begin
      If PKw(Ps, 'FILE', 4) Then
        Begin
        Inc(Ps.P);
        S.Opts := ' FILE ';
        AddE(S, PFileSpec(Ps));
        If Not PKw(Ps, 'TO', 2) Then
          XError('syntax error: TO expected', 1);
        Inc(Ps.P);
        S.ToE := PFileSpec(Ps);
        Exit;
        End;
      PClauses(Ps, S, False);
      Exit;
      End;
    If Cmd = 'TOTAL' Then
      Begin
      If Not PKw(Ps, 'ON', 2) Then
        XError('syntax error: ON expected', 1);
      Inc(Ps.P);
      S.ExtraE := PExpr(Ps);
      PClauses(Ps, S, False);
      Exit;
      End;
    If Cmd = 'SORT' Then
      Begin
      { SORT TO file ON field [/AD C] [, ...] [scope] [FOR] [WHILE]   (ON first is accepted too) }
      While PKw(Ps, 'TO', 2) or PKw(Ps, 'ON', 2) Do
        Begin
        If PKw(Ps, 'TO', 2) Then
          Begin
          Inc(Ps.P);
          S.ToE := PFileSpec(Ps);
          End
        Else
          Begin
          Inc(Ps.P);
          Repeat
            If PTok(Ps).Kind <> tkIdent Then
              XError('syntax error: field name expected', 1);
            AddName(S, PTok(Ps).Text);
            SetLength(S.Texts, Length(S.Texts) + 1);
            Inc(Ps.P);
            If PIsOp(Ps, '/') Then
              Begin
              Inc(Ps.P);
              S.Texts[High(S.Texts)] := PTok(Ps).Text;
              Inc(Ps.P);
              End;
            If PIsOp(Ps, ',') Then
              Begin
              Inc(Ps.P);
              Continue;
              End;
            Break;
          Until False;
          End;
        End;
      PClauses(Ps, S, False);
      Exit;
      End;
    If (Cmd = 'BROWSE') or (Cmd = 'EDIT') or (Cmd = 'CHANGE') Then
      Begin
      PClauses(Ps, S, False);
      If Cmd = 'CHANGE' Then
        S.Cmd := 'EDIT';
      Exit;
      End;
    If Cmd = 'JOIN' Then
      Begin
      PClauses(Ps, S, False);
      Exit;
      End;
    If Cmd = 'UPDATE' Then
      Begin
      { UPDATE [ON key] FROM alias [ON key] REPLACE f WITH e [, ...] [RANDOM] }
      While PMore(Ps) Do
        Begin
        If PKw(Ps, 'ON', 2) Then
          Begin
          Inc(Ps.P);
          S.ExtraE := PExpr(Ps);
          End
        Else
        If PKw(Ps, 'FROM', 4) Then
          Begin
          Inc(Ps.P);
          S.TargetName := PTok(Ps).Text;
          Inc(Ps.P);
          End
        Else
        If PKw(Ps, 'RANDOM', 4) Then
          Begin
          S.Opts := ' RANDOM ';
          Inc(Ps.P);
          End
        Else
        If PKw(Ps, 'REPLACE', 4) Then
          Begin
          Inc(Ps.P);
          Repeat
            AddName(S, PTok(Ps).Text);
            Inc(Ps.P);
            If Not PKw(Ps, 'WITH', 4) Then
              XError('syntax error: WITH expected', 1);
            Inc(Ps.P);
            AddE(S, PExpr(Ps));
            If PIsOp(Ps, ',') Then
              Begin
              Inc(Ps.P);
              Continue;
              End;
            Break;
          Until False;
          End
        Else
          XError('syntax error at ' + PTok(Ps).Text, 1);
        End;
      Exit;
      End;
    If Cmd = 'MODIFY' Then
      Begin
      If Not PKw(Ps, 'STRUCTURE', 4) Then
        XError('MODIFY STRUCTURE is the only MODIFY here', 1);
      While PMore(Ps) Do
        Inc(Ps.P);
      Exit;
      End;
    If (Cmd = 'CREATE') and (PKw(Ps, 'REPORT', 4) or PKw(Ps, 'LABEL', 4)) Then
      Begin
      S.Opts := ' CREATE ' + UpperCase(PTok(Ps).Text) + ' ';
      If Pos(' REPO', S.Opts) > 0 Then S.Opts := ' CREATE REPORT ' Else S.Opts := ' CREATE LABEL ';
      Inc(Ps.P);
      S.ToE := PFileSpec(Ps);
      While PMore(Ps) Do
        Begin
        If PKw(Ps, 'FROM', 4) Then
          Begin
          Inc(Ps.P);
          S.ExtraE := PFileSpec(Ps);
          End
        Else
          If PKw(Ps, 'HEADING', 4) Then
            Begin
            Inc(Ps.P);
            AddE(S, PExpr(Ps));
            End
          Else
            If PKw(Ps, 'TOTAL', 4) Then
              Begin
              Inc(Ps.P);
              PNameList(Ps, S);
              End
            Else
              Inc(Ps.P);
        End;
      Exit;
      End;
    If (Cmd = 'CREATE') Then
      Begin
      S.Opts := ' ' + Cmd + ' ';
      If PMore(Ps) Then
        S.ToE := PFileSpec(Ps);
      If PKw(Ps, 'FROM', 4) Then
        Begin
        Inc(Ps.P);
        S.ExtraE := PFileSpec(Ps);
        End;
      While PMore(Ps) Do
        Inc(Ps.P);
      Exit;
      End;
  Except
    On E: EXError Do
      Begin
      S.Kind := skCmd;
      S.Cmd := '?SYNTAX';
      S.TargetName := E.Message;
      End;
  End;
  End;
