{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit XBExpr;
{$MODE OBJFPC}{$H+}

{ XBExpr - expressions of the xBase interpreter: parse tokens into a tree, evaluate the tree.

  Precedence, lowest first:  .OR.   .AND.   .NOT. / !   = == != < > <= >= $   + -   * / %   ^ **   unary + -
  Names are looked up by the TXContext the interpreter supplies: a field of the current work area first, then
  a memory variable; alias->name and M->name say which. }

Interface

Uses SysUtils, Math, XBVal, XBLex;

Type
  EXError = Class(Exception)
    Code: Integer;
    End;

  TXNodeKind = (nkLit, nkName, nkAlias, nkCall, nkBin, nkUn, nkMacro, nkRef);

  TXNode = Class
    Kind: TXNodeKind;
    Lit: TXVal;
    Name: String;                    { name, function, alias, operator }
    Field: String;                   { nkAlias: the field }
    AliasExpr: TXNode;               { nkAlias with (expr)->name }
    FieldExpr: TXNode;               { nkAlias with alias->(expr) }
    Args: Array of TXNode;
    L, R: TXNode;
    CacheText: String;
    CacheNode: TXNode;
    Destructor Destroy; Override;
    End;

  TXContext = Class
    Function LookupName(Const Nm: String; Out V: TXVal): Boolean; Virtual; Abstract;
    Function LookupAlias(Const Alias, Fld: String; Out V: TXVal): Boolean; Virtual; Abstract;
    Function CallFunction(Const Nm: String; Var Args: Array of TXVal; Out R: TXVal): Boolean; Virtual; Abstract;
    End;

Function ParseExpression(Const Text: AnsiString): TXNode;
Function Eval(N: TXNode; Ctx: TXContext): TXVal;
Function EvalText(Const Text: AnsiString; Ctx: TXContext): TXVal;
Function ApplyBinary(Const Op: String; Const A, B: TXVal): TXVal;   { + - * / % ^ and the comparisons }

{ for the statement parser: parse one expression from Toks starting at P, which is left after it }
Function ParseExprAt(Const Toks: TTokens; Var P: Integer): TXNode;

Procedure XError(Const Msg: String; Code: Integer = 0);
Function ValEqual(Const A, B: TXVal; Exact: Boolean): Boolean;   { = and == }
Function ValCompare(Const A, B: TXVal): Integer;                 { < 0, 0, > 0, for the orderable kinds }

Implementation

Destructor TXNode.Destroy;
  Var
    i: Integer;

  Begin
  For i := 0 to High(Args) Do
    Args[i].Free;
  L.Free;
  R.Free;
  AliasExpr.Free;
  FieldExpr.Free;
  CacheNode.Free;
  Inherited Destroy;
  End;

Procedure XError(Const Msg: String; Code: Integer);
  Var
    E: EXError;

  Begin
  E := EXError.Create(Msg);
  E.Code := Code;
  Raise E;
  End;

{ ---------------- parser ---------------- }

Type
  TParser = Class
    Toks: TTokens;
    P: Integer;
    Function Cur: TToken;
    Function AtOp(Const O: String): Boolean;
    Function NewNode(K: TXNodeKind): TXNode;
    Function ParseOr: TXNode;
    Function ParseAnd: TXNode;
    Function ParseNot: TXNode;
    Function ParseRel: TXNode;
    Function ParseAdd: TXNode;
    Function ParseMul: TXNode;
    Function ParsePow: TXNode;
    Function ParseUnary: TXNode;
    Function ParsePrimary: TXNode;
    Function Bin(Const O: String; A, B: TXNode): TXNode;
    End;

Function TParser.Cur: TToken;
  Begin
  If P < Length(Toks) Then
    Result := Toks[P]
  Else
    Begin
    Result := Default(TToken);
    Result.Kind := tkEOL;
    End;
  End;

Function TParser.AtOp(Const O: String): Boolean;
  Begin
  Result := (P < Length(Toks)) and (Toks[P].Kind = tkOp) and (Toks[P].Text = O);
  End;

Function TParser.NewNode(K: TXNodeKind): TXNode;
  Begin
  Result := TXNode.Create;
  Result.Kind := K;
  End;

Function TParser.Bin(Const O: String; A, B: TXNode): TXNode;
  Begin
  Result := NewNode(nkBin);
  Result.Name := O;
  Result.L := A;
  Result.R := B;
  End;

Function TParser.ParseOr: TXNode;
  Begin
  Result := ParseAnd;
  While AtOp('.OR.') Do
    Begin
    Inc(P);
    Result := Bin('.OR.', Result, ParseAnd);
    End;
  End;

Function TParser.ParseAnd: TXNode;
  Begin
  Result := ParseNot;
  While AtOp('.AND.') Do
    Begin
    Inc(P);
    Result := Bin('.AND.', Result, ParseNot);
    End;
  End;

Function TParser.ParseNot: TXNode;
  Var
    N: TXNode;

  Begin
  Result := Nil;
  If AtOp('.NOT.') or AtOp('!') Then
    Begin
    Inc(P);
    N := NewNode(nkUn);
    N.Name := '!';
    N.L := ParseNot();
    Result := N;
    End
  Else
    Result := ParseRel;
  End;

Function TParser.ParseRel: TXNode;
  Var
    O: String;

  Begin
  Result := ParseAdd;
  While (Cur.Kind = tkOp) and ((Cur.Text = '=') or (Cur.Text = '==') or (Cur.Text = '!=') or (Cur.Text = '<') or
        (Cur.Text = '>') or (Cur.Text = '<=') or (Cur.Text = '>=') or (Cur.Text = '$')) Do
    Begin
    O := Cur.Text;
    Inc(P);
    Result := Bin(O, Result, ParseAdd);
    End;
  End;

Function TParser.ParseAdd: TXNode;
  Var
    O: String;

  Begin
  Result := ParseMul;
  While AtOp('+') or AtOp('-') Do
    Begin
    O := Cur.Text;
    Inc(P);
    Result := Bin(O, Result, ParseMul);
    End;
  End;

Function TParser.ParseMul: TXNode;
  Var
    O: String;

  Begin
  Result := ParsePow;
  While AtOp('*') or AtOp('/') or AtOp('%') Do
    Begin
    O := Cur.Text;
    Inc(P);
    Result := Bin(O, Result, ParsePow);
    End;
  End;

Function TParser.ParsePow: TXNode;
  Begin
  Result := ParseUnary;
  While AtOp('^') Do
    Begin
    Inc(P);
    Result := Bin('^', Result, ParseUnary);
    End;
  End;

Function TParser.ParseUnary: TXNode;
  Var
    N: TXNode;

  Begin
  If AtOp('-') or AtOp('+') Then
    Begin
    N := NewNode(nkUn);
    N.Name := Cur.Text;
    Inc(P);
    N.L := ParseUnary();
    Result := N;
    End
  Else
    Result := ParsePrimary;
  End;

Function TParser.ParsePrimary: TXNode;
  Var
    T: TToken;
    N, A: TXNode;
    Nm: String;

  Begin
  Result := Nil;
  T := Cur;
  Case T.Kind Of
    tkNum:
      Begin
      Inc(P);
      N := NewNode(nkLit);
      N.Lit := VNum(T.Num, T.NumDec);
      Result := N;
      End;
    tkStr:
      Begin
      Inc(P);
      N := NewNode(nkLit);
      N.Lit := VChar(T.Text);
      Result := N;
      End;
    tkLogic:
      Begin
      Inc(P);
      N := NewNode(nkLit);
      N.Lit := VLogic(T.B);
      Result := N;
      End;
    tkDateLit:
      Begin
      Inc(P);
      N := NewNode(nkLit);
      N.Lit := VDate(YMDToDate(T.Text));
      Result := N;
      End;
    tkMacro:
      Begin
      Inc(P);
      N := NewNode(nkMacro);
      N.Name := T.Text;
      Result := N;
      End;
    tkIdent:
      Begin
      Inc(P);
      Nm := T.Text;
      If AtOp('(') Then
        Begin
        { function call }
        Inc(P);
        N := NewNode(nkCall);
        N.Name := Nm;
        If AtOp(')') Then
          Inc(P)
        Else
          Begin
          Repeat
            If AtOp(',') or AtOp(')') Then
              Begin
              A := NewNode(nkLit);              { an omitted argument is NIL }
              A.Lit := VNil;
              End
            Else
              A := ParseOr;
            SetLength(N.Args, Length(N.Args) + 1);
            N.Args[High(N.Args)] := A;
            If AtOp(',') Then
              Begin
              Inc(P);
              Continue;
              End;
            Break;
          Until False;
          If Not AtOp(')') Then
            XError('syntax error: ) expected', 1);
          Inc(P);
          End;
        Result := N;
        End
      Else
        If AtOp('->') Then
          Begin
          Inc(P);
          N := NewNode(nkAlias);
          N.Name := Nm;
          If Cur.Kind = tkIdent Then
            Begin
            N.Field := Cur.Text;
            Inc(P);
            End
          Else
            If AtOp('(') Then
              Begin
              Inc(P);
              N.FieldExpr := ParseOr;
              If Not AtOp(')') Then
                XError('syntax error: ) expected', 1);
              Inc(P);
              End
            Else
              XError('syntax error after ->', 1);
          Result := N;
          End
        Else
          If Nm = 'NIL' Then
            Begin
            N := NewNode(nkLit);
            N.Lit := VNil;
            Result := N;
            End
          Else
            Begin
            N := NewNode(nkName);
            N.Name := Nm;
            Result := N;
            End;
      End;
    tkOp:
      Begin
      If T.Text = '(' Then
        Begin
        Inc(P);
        N := ParseOr;
        If Not AtOp(')') Then
          XError('syntax error: ) expected', 1);
        Inc(P);
        { (expr)->field }
        If AtOp('->') Then
          Begin
          Inc(P);
          A := NewNode(nkAlias);
          A.AliasExpr := N;
          If Cur.Kind = tkIdent Then
            Begin
            A.Field := Cur.Text;
            Inc(P);
            End
          Else
            XError('syntax error after ->', 1);
          N := A;
          End;
        Result := N;
        End
      Else
        If T.Text = '@' Then
          Begin
          Inc(P);
          N := NewNode(nkRef);
          N.L := ParsePrimary;
          Result := N;
          End
        Else
          Begin
          XError('syntax error at ' + T.Text, 1);
          Result := Nil;
          End;
      End;
  Else
    XError('syntax error: expression expected', 1);
    Result := Nil;
  End;
  End;

Function ParseExprAt(Const Toks: TTokens; Var P: Integer): TXNode;
  Var
    Pr: TParser;

  Begin
  Pr := TParser.Create;
  Try
    Pr.Toks := Toks;
    Pr.P := P;
    Result := Pr.ParseOr;
    P := Pr.P;
  Finally
    Pr.Free;
  End;
  End;

Function ParseExpression(Const Text: AnsiString): TXNode;
  Var
    Toks: TTokens;
    BC: Boolean;
    P: Integer;

  Begin
  BC := False;
  Toks := Tokenize(Text, BC);
  If LexError <> '' Then
    XError(LexError, 1);
  If Length(Toks) = 0 Then
    XError('syntax error: empty expression', 1);
  P := 0;
  Result := ParseExprAt(Toks, P);
  If P < Length(Toks) Then
    Begin
    Result.Free;
    XError('syntax error at ' + Toks[P].Text, 1);
    End;
  End;

{ ---------------- evaluator ---------------- }

Function ValEqual(Const A, B: TXVal; Exact: Boolean): Boolean;
  Var
    SA, SB: AnsiString;

  Begin
  If (A.Kind = xkNil) or (B.Kind = xkNil) Then
    Begin
    Result := (A.Kind = xkNil) and (B.Kind = xkNil);
    Exit;
    End;
  If A.Kind <> B.Kind Then
    XError('operator/operand type mismatch for =', 1072);
  Case A.Kind Of
    xkChar:
      Begin
      If Exact Then
        Result := A.S = B.S
      Else
        Begin
        SA := A.S;
        SB := B.S;
        If XSet.Exact Then
          Result := RTrimS(SA) = RTrimS(SB)
        Else
          Result := (SB = '') or (Copy(SA, 1, Length(SB)) = SB);
        End;
      End;
    xkNum, xkDate: Result := A.N = B.N;
    xkLogic: Result := A.B = B.B;
  Else
    Result := True;
  End;
  End;

Function ValCompare(Const A, B: TXVal): Integer;
  Var
    n: Integer;

  Begin
  If A.Kind <> B.Kind Then
    XError('operator/operand type mismatch', 1072);
  Result := 0;
  Case A.Kind Of
    xkChar:
      Begin
      n := Length(A.S);
      If Length(B.S) < n Then
        n := Length(B.S);
      Result := CompareByte(A.S[1], B.S[1], n);
      If Result = 0 Then
        Result := Length(A.S) - Length(B.S);
      End;
    xkNum, xkDate:
      If A.N < B.N Then Result := -1 Else If A.N > B.N Then Result := 1;
    xkLogic:
      Result := Ord(A.B) - Ord(B.B);
  End;
  End;

Function MaxI(A, B: Integer): Integer;
  Begin
  If A > B Then Result := A Else Result := B;
  End;

{ the - of two character values: the blanks at the end of the first move to the end of the result }
Function MinusStr(Const A, B: AnsiString): AnsiString;
  Var
    T: AnsiString;

  Begin
  T := RTrimS(A);
  Result := T + B + StringOfChar(' ', Length(A) - Length(T));
  End;

Function EvalBin(Const Op: String; Const A, B: TXVal; Ctx: TXContext): TXVal;
  Var
    d: Double;

  Begin
  If Op = '+' Then
    Begin
    If (A.Kind = xkChar) and (B.Kind = xkChar) Then
      Result := VChar(A.S + B.S)
    Else
      If (A.Kind = xkNum) and (B.Kind = xkNum) Then
        Result := VNum(A.N + B.N, MaxI(A.D, B.D))
      Else
        If (A.Kind = xkDate) and (B.Kind = xkNum) Then
          Result := VDate(Round(A.N + B.N))
        Else
          If (A.Kind = xkNum) and (B.Kind = xkDate) Then
            Result := VDate(Round(A.N + B.N))
          Else
            XError('operator/operand type mismatch for +', 1081);
    Exit;
    End;
  If Op = '-' Then
    Begin
    If (A.Kind = xkChar) and (B.Kind = xkChar) Then
      Result := VChar(MinusStr(A.S, B.S))
    Else
      If (A.Kind = xkNum) and (B.Kind = xkNum) Then
        Result := VNum(A.N - B.N, MaxI(A.D, B.D))
      Else
        If (A.Kind = xkDate) and (B.Kind = xkNum) Then
          Result := VDate(Round(A.N - B.N))
        Else
          If (A.Kind = xkDate) and (B.Kind = xkDate) Then
            Result := VNum(A.N - B.N, 0)
          Else
            XError('operator/operand type mismatch for -', 1082);
    Exit;
    End;
  If (Op = '*') or (Op = '/') or (Op = '%') or (Op = '^') Then
    Begin
    If (A.Kind <> xkNum) or (B.Kind <> xkNum) Then
      XError('operator/operand type mismatch for ' + Op, 1083);
    If Op = '*' Then
      Result := VNum(A.N * B.N, A.D + B.D)
    Else
      If Op = '/' Then
        Begin
        If B.N = 0 Then
          XError('Zero divisor', 1340);
        Result := VNum(A.N / B.N, XSet.Decimals);
        End
      Else
        If Op = '%' Then
          Begin
          If B.N = 0 Then
            XError('Zero divisor', 1341);
          d := A.N - Int(A.N / B.N) * B.N;
          Result := VNum(d, MaxI(A.D, B.D));
          End
        Else
          Result := VNil;
    If (Op = '^') Then
      Begin
      If A.N = 0 Then
        d := 0
      Else
        d := Power(A.N, B.N);
      Result := VNum(d, XSet.Decimals);
      End;
    Exit;
    End;
  If Op = '=' Then
    Result := VLogic(ValEqual(A, B, False))
  Else
    If Op = '==' Then
      Result := VLogic(ValEqual(A, B, True))
    Else
      If Op = '!=' Then
        Result := VLogic(Not ValEqual(A, B, False))
      Else
        If Op = '<' Then
          Result := VLogic(ValCompare(A, B) < 0)
        Else
          If Op = '>' Then
            Result := VLogic(ValCompare(A, B) > 0)
          Else
            If Op = '<=' Then
              Result := VLogic(ValCompare(A, B) <= 0)
            Else
              If Op = '>=' Then
                Result := VLogic(ValCompare(A, B) >= 0)
              Else
                If Op = '$' Then
                  Begin
                  If (A.Kind <> xkChar) or (B.Kind <> xkChar) Then
                    XError('operator/operand type mismatch for $', 1109);
                  Result := VLogic(Pos(A.S, B.S) > 0);
                  End
                Else
                  XError('unknown operator ' + Op, 1);
  End;

Function Eval(N: TXNode; Ctx: TXContext): TXVal;
  Var
    A, B: TXVal;
    Args: Array of TXVal;
    i: Integer;
    R: TXVal;

  Begin
  Result := VNil;
  Case N.Kind Of
    nkLit: Result := N.Lit;
    nkName:
      Begin
      If Not Ctx.LookupName(N.Name, Result) Then
        XError('Variable does not exist: ' + N.Name, 1003);
      End;
    nkRef: Result := Eval(N.L, Ctx);
    nkAlias:
      Begin
      If N.AliasExpr <> Nil Then
        Begin
        A := Eval(N.AliasExpr, Ctx);
        If A.Kind = xkNum Then
          Begin
          If Not Ctx.LookupAlias(IntToStr(Round(A.N)), N.Field, Result) Then
            XError('Variable does not exist: ' + N.Field, 1003);
          End
        Else
          If Not Ctx.LookupAlias(UpperS(RTrimS(A.S)), N.Field, Result) Then
            XError('Variable does not exist: ' + N.Field, 1003);
        End
      Else
        Begin
        If N.FieldExpr <> Nil Then
          Begin
          B := Eval(N.FieldExpr, Ctx);
          If Not Ctx.LookupAlias(N.Name, UpperS(RTrimS(B.S)), Result) Then
            XError('Variable does not exist: ' + B.S, 1003);
          End
        Else
          If Not Ctx.LookupAlias(N.Name, N.Field, Result) Then
            XError('Variable does not exist: ' + N.Name + '->' + N.Field, 1003);
        End;
      End;
    nkMacro:
      Begin
      If Not Ctx.LookupName(N.Name, A) Then
        XError('Variable does not exist: ' + N.Name, 1003);
      If A.Kind <> xkChar Then
        XError('macro variable is not character: ' + N.Name, 1);
      If (N.CacheNode = Nil) or (N.CacheText <> A.S) Then
        Begin
        FreeAndNil(N.CacheNode);
        N.CacheNode := ParseExpression(A.S);
        N.CacheText := A.S;
        End;
      Result := Eval(N.CacheNode, Ctx);
      End;
    nkUn:
      Begin
      A := Eval(N.L, Ctx);
      If N.Name = '!' Then
        Begin
        If A.Kind <> xkLogic Then
          XError('operator/operand type mismatch for .NOT.', 1077);
        Result := VLogic(Not A.B);
        End
      Else
        Begin
        If A.Kind <> xkNum Then
          XError('operator/operand type mismatch for unary ' + N.Name, 1080);
        If N.Name = '-' Then
          Result := VNum(-A.N, A.D)
        Else
          Result := A;
        End;
      End;
    nkBin:
      Begin
      A := Eval(N.L, Ctx);
      If N.Name = '.AND.' Then
        Begin
        If A.Kind <> xkLogic Then
          XError('operator/operand type mismatch for .AND.', 1078);
        If Not A.B Then
          Result := VLogic(False)
        Else
          Begin
          B := Eval(N.R, Ctx);
          If B.Kind <> xkLogic Then
            XError('operator/operand type mismatch for .AND.', 1078);
          Result := B;
          End;
        End
      Else
        If N.Name = '.OR.' Then
          Begin
          If A.Kind <> xkLogic Then
            XError('operator/operand type mismatch for .OR.', 1079);
          If A.B Then
            Result := VLogic(True)
          Else
            Begin
            B := Eval(N.R, Ctx);
            If B.Kind <> xkLogic Then
              XError('operator/operand type mismatch for .OR.', 1079);
            Result := B;
            End;
          End
        Else
          Begin
          B := Eval(N.R, Ctx);
          Result := EvalBin(N.Name, A, B, Ctx);
          End;
      End;
    nkCall:
      Begin
      { IIF evaluates only the branch it takes }
      If ((N.Name = 'IIF') or (N.Name = 'IF')) and (Length(N.Args) = 3) Then
        Begin
        A := Eval(N.Args[0], Ctx);
        If A.Kind <> xkLogic Then
          XError('IIF condition is not logical', 1066);
        If A.B Then
          Result := Eval(N.Args[1], Ctx)
        Else
          Result := Eval(N.Args[2], Ctx);
        Exit;
        End;
      SetLength(Args, Length(N.Args));
      For i := 0 to High(N.Args) Do
        Args[i] := Eval(N.Args[i], Ctx);
      R := VNil;
      If Not Ctx.CallFunction(N.Name, Args, R) Then
        XError('Undefined function: ' + N.Name, 1001);
      Result := R;
      End;
  End;
  End;

Function ApplyBinary(Const Op: String; Const A, B: TXVal): TXVal;
  Begin
  Result := EvalBin(Op, A, B, Nil);
  End;

Function EvalText(Const Text: AnsiString; Ctx: TXContext): TXVal;
  Var
    N: TXNode;

  Begin
  N := ParseExpression(Text);
  Try
    Result := Eval(N, Ctx);
  Finally
    N.Free;
  End;
  End;

End.
