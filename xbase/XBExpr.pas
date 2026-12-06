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

  TXNodeKind = (nkLit, nkName, nkAlias, nkCall, nkBin, nkUn, nkMacro, nkRef, nkArr, nkBlock, nkIndex, nkAssign, nkIncr, nkMsg, nkSeq);

  TXNode = Class
    Kind: TXNodeKind;
    Lit: TXVal;
    Name: String;                    { name, function, alias, operator }
    Field: String;                   { nkAlias: the field }
    AliasExpr: TXNode;               { nkAlias with (expr)->name }
    FieldExpr: TXNode;               { nkAlias with alias->(expr) }
    FieldText: TXNode;               { nkAlias with alias->&name: the macro that gives the field name }
    Args: Array of TXNode;
    Params: Array of String;         { nkBlock }
    L, R: TXNode;
    CacheText: String;
    CacheNode: TXNode;
    Destructor Destroy; Override;
    End;
  TXNodeArray = Array of TXNode;

  (* a code block, as in a brace, bar, parameters, bar, expression, brace: run by RunBlock.
     It points into the tree it was parsed in. *)
  TXBlock = Class(TXObj)
    Params: Array of String;
    Body: TXNode;
    CapNames: Array of String;       { variables of the procedure that made the block, kept for when it has ended }
    CapVals: Array of TXVal;
    Origin: Int64;                   { the activation that made it }
    End;

  TXContext = Class
    NoLocals: Boolean;               { TYPE() and macros do not see LOCAL variables }
    RefOut: Array of TXVal;          { the parameters of the last procedure called, for @ arguments }
    Function RunBlock(B: TXBlock; Var Args: Array of TXVal): TXVal; Virtual; Abstract;
    Procedure SetName(Const Nm: String; Const V: TXVal); Virtual; Abstract;
    Function LookupName(Const Nm: String; Out V: TXVal): Boolean; Virtual; Abstract;
    Function LookupAlias(Const Alias, Fld: String; Out V: TXVal): Boolean; Virtual; Abstract;
    Function Activation: Int64; Virtual; Abstract;               { the running procedure call }
    Function IsActive(Id: Int64): Boolean; Virtual; Abstract;    { is that call still on the stack }
    Function EvalIn(Const Alias: String; N: TXNode): TXVal; Virtual; Abstract;     { alias->(expr) }
    { c:__enumIndex() and friends, for the variable of a FOR EACH that is running }
    Function EnumQuery(Const VarName, Member: String; Out V: TXVal): Boolean; Virtual; Abstract;
    Function CallFunction(Const Nm: String; Var Args: Array of TXVal; Out R: TXVal): Boolean; Virtual; Abstract;
    End;

Function ParseExpression(Const Text: AnsiString): TXNode;
Function Eval(N: TXNode; Ctx: TXContext): TXVal;
Function EvalText(Const Text: AnsiString; Ctx: TXContext): TXVal;
Function ArrayGet(Const Arr, Idx: TXVal): TXVal;
Procedure StoreTo(T: TXNode; Const V: TXVal; Ctx: TXContext);
Function GenCodeText(N: Integer): String;      { the description Harbour gives an error code (Error:genCode) }
Function ApplyBinary(Const Op: String; Const A, B: TXVal): TXVal;   { + - * / % ^ and the comparisons }

{ for the statement parser: parse one expression from Toks starting at P, which is left after it }
Function ParseExprAt(Const Toks: TTokens; Var P: Integer): TXNode;
Function MacroText(N: TXNode; Ctx: TXContext): String;
Function ParseTargetAt(Const Toks: TTokens; Var P: Integer): TXNode;     { the same, but stops at := }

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
  FieldText.Free;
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

{ ---------------- macros ---------------- }

{ does a string literal hold &name (a place for a variable's text)? }
Function HasMacroText(Const S: String): Boolean;
  Var
    i: Integer;

  Begin
  Result := False;
  For i := 1 to Length(S) - 1 Do
    If (S[i] = '&') and (S[i + 1] in ['A'..'Z', 'a'..'z', '_']) Then
      Begin
      Result := True;
      Exit;
      End;
  End;

{ "x&name.y": each &name (or &name.) whose variable holds text is replaced by it; the others stay as they are.
  Only the variables that macros can see (not LOCALs). }
Function SubstMacroText(Const S: String; Ctx: TXContext): String;
  Var
    i, j, n: Integer;
    Nm: String;
    V: TXVal;
    Saved: Boolean;

  Begin
  Result := '';
  i := 1;
  n := Length(S);
  Saved := Ctx.NoLocals;
  Ctx.NoLocals := True;
  Try
    While i <= n Do
      Begin
      If (S[i] = '&') and (i < n) and (S[i + 1] in ['A'..'Z', 'a'..'z', '_']) Then
        Begin
        j := i + 1;
        While (j <= n) and (S[j] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) Do
          Inc(j);
        Nm := UpperCase(Copy(S, i + 1, j - i - 1));
        If Ctx.LookupName(Nm, V) and (V.Kind = xkChar) Then
          Begin
          Result := Result + V.S;
          If (j <= n) and (S[j] = '.') Then
            Inc(j);
          i := j;
          Continue;
          End;
        Result := Result + Copy(S, i, j - i);
        i := j;
        Continue;
        End;
      Result := Result + S[i];
      Inc(i);
      End;
  Finally
    Ctx.NoLocals := Saved;
  End;
  End;

{ the text a macro stands for: the variable's text, or the pieces joined (the variable of &name is looked up
  where the macro is written, so it may be a LOCAL) }
Function MacroText(N: TXNode; Ctx: TXContext): String;
  Var
    A: TXVal;
    i: Integer;

  Begin
  If N.Field = 'STR' Then
    Begin
    Result := SubstMacroText(N.Name, Ctx);
    Exit;
    End;
  If Length(N.Args) = 0 Then
    Begin
    If Not Ctx.LookupName(N.Name, A) Then
      XError('Variable does not exist: ' + N.Name, 1003);
    If A.Kind <> xkChar Then
      XError('Argument error', 1068);
    Result := A.S;
    Exit;
    End;
  Result := '';
  For i := 0 to High(N.Args) Do
    Begin
    A := Eval(N.Args[i], Ctx);
    If A.Kind <> xkChar Then
      XError('Argument error', 1068);
    Result := Result + A.S;
    End;
  End;

{ the expression a macro compiles to now, kept while the text stays the same }
Function MacroNode(N: TXNode; Ctx: TXContext): TXNode;
  Var
    T: String;

  Begin
  T := MacroText(N, Ctx);
  If (N.CacheNode = Nil) or (N.CacheText <> T) Then
    Begin
    FreeAndNil(N.CacheNode);
    Try
      N.CacheNode := ParseExpression(T);
    Except
      On E: EXError Do
        XError('Syntax error', 1449);                  { Harbour's word for a macro that does not compile }
    End;
    N.CacheText := T;
    End;
  Result := N.CacheNode;
  End;

{ ---------------- parser ---------------- }

Type
  TParser = Class
    Toks: TTokens;
    P: Integer;
    Function Cur: TToken;
    Function AtOp(Const O: String): Boolean;
    Function NewNode(K: TXNodeKind): TXNode;
    Function ParseAssign: TXNode;
    Function ParseOr: TXNode;
    Function ParseAnd: TXNode;
    Function ParseNot: TXNode;
    Function ParseRel: TXNode;
    Function ParseAdd: TXNode;
    Function ParseMul: TXNode;
    Function ParsePow: TXNode;
    Function ParseUnary: TXNode;
    Function ParsePrimary: TXNode;
    Function ParsePostfix: TXNode;
    Function ParseBraces: TXNode;
    Function MacroNodeFrom(Const T: TToken): TXNode;
    Procedure ParseCallArgs(N: TXNode);
    Function Bin(Const O: String; A, B: TXNode): TXNode;
    End;

{ the pieces of the text of a macro expression: text as it is, &name and &name. as the variable, &(expr) as the expression }
Function MacroPieces(Const Raw: String): TXNodeArray;
  Var
    i, n, j, Depth: Integer;
    Lit, Nm, Inner: String;
    Q: Char;
    Nd: TXNode;

  Procedure FlushLit;
    Begin
    If Lit <> '' Then
      Begin
      Nd := TXNode.Create;
      Nd.Kind := nkLit;
      Nd.Lit := VChar(Lit);
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Nd;
      Lit := '';
      End;
    End;

  Begin
  SetLength(Result, 0);
  Lit := '';
  i := 1;
  n := Length(Raw);
  While i <= n Do
    Begin
    If (Raw[i] = '&') and (i < n) and (Raw[i + 1] in ['A'..'Z', 'a'..'z', '_']) Then
      Begin
      FlushLit;
      j := i + 1;
      While (j <= n) and (Raw[j] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) Do
        Inc(j);
      Nm := UpperCase(Copy(Raw, i + 1, j - i - 1));
      If (j <= n) and (Raw[j] = '.') Then
        Inc(j);
      Nd := TXNode.Create;
      Nd.Kind := nkName;
      Nd.Name := Nm;
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Nd;
      i := j;
      End
    Else
      If (Raw[i] = '&') and (i < n) and (Raw[i + 1] = '(') Then
        Begin
        FlushLit;
        j := i + 2;
        Depth := 1;
        While (j <= n) and (Depth > 0) Do
          Begin
          If Raw[j] in ['"', ''''] Then
            Begin
            Q := Raw[j];
            Inc(j);
            While (j <= n) and (Raw[j] <> Q) Do
              Inc(j);
            End
          Else
            If Raw[j] = '(' Then Inc(Depth)
            Else If Raw[j] = ')' Then Dec(Depth);
          Inc(j);
          End;
        Inner := Copy(Raw, i + 2, j - i - 3);
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := ParseExpression(Inner);
        i := j;
        End
      Else
        Begin
        Lit := Lit + Raw[i];
        Inc(i);
        End;
    End;
  FlushLit;
  End;

Function TParser.MacroNodeFrom(Const T: TToken): TXNode;
  Var
    Ps: TXNodeArray;
    i: Integer;

  Begin
  Result := NewNode(nkMacro);
  If T.Kind = tkMacro Then
    Result.Name := T.Text
  Else
    Begin
    Ps := MacroPieces(T.Text);
    SetLength(Result.Args, Length(Ps));
    For i := 0 to High(Ps) Do
      Result.Args[i] := Ps[i];
    End;
  End;

Procedure TParser.ParseCallArgs(N: TXNode);
  Var
    A: TXNode;

  Begin
  If AtOp(')') Then
    Begin
    Inc(P);
    Exit;
    End;
  Repeat
    If AtOp(',') or AtOp(')') Then
      Begin
      A := NewNode(nkLit);
      A.Lit := VNil;
      End
    Else
      A := ParseAssign;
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

{ target := value, target += value ...  (inside a code block or an argument) }
Function TParser.ParseAssign: TXNode;
  Var
    N: TXNode;
    O: String;

  Begin
  Result := ParseOr;
  If (Cur.Kind = tkOp) and ((Cur.Text = ':=') or (Cur.Text = '+=') or (Cur.Text = '-=') or (Cur.Text = '*=') or
     (Cur.Text = '/=') or (Cur.Text = '%=') or (Cur.Text = '^=')) and (Result.Kind in [nkName, nkIndex]) Then
    Begin
    O := Cur.Text;
    Inc(P);
    N := NewNode(nkAssign);
    N.Name := O;
    N.L := Result;
    N.R := ParseAssign();
    Result := N;
    End;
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
  If AtOp('++') or AtOp('--') Then
    Begin
    N := NewNode(nkIncr);
    N.Name := Cur.Text;
    N.Field := 'PRE';
    Inc(P);
    N.L := ParsePostfix;
    Result := N;
    End
  Else
  If AtOp('-') or AtOp('+') Then
    Begin
    N := NewNode(nkUn);
    N.Name := Cur.Text;
    Inc(P);
    N.L := ParseUnary();
    Result := N;
    End
  Else
    Result := ParsePostfix;
  End;

{ a primary followed by [i] [i, j] [i][j] }
Function TParser.ParsePostfix: TXNode;
  Var
    N: TXNode;

  Begin
  Result := ParsePrimary;
  While AtOp('[') or (AtOp(':') and (P + 1 < Length(Toks)) and (Toks[P + 1].Kind = tkIdent)) Do
    Begin
    If AtOp(':') Then
      Begin
      Inc(P);
      N := NewNode(nkMsg);
      N.L := Result;
      N.Name := UpperS(Cur.Text);
      Inc(P);
      If AtOp('(') and Not Cur.Sp Then
        Begin
        Inc(P);                                    { obj:method(args) }
        N.Field := 'CALL';
        ParseCallArgs(N);
        End;
      Result := N;
      Continue;
      End;
    Inc(P);
    N := NewNode(nkIndex);
    N.L := Result;
    Result := N;
    Repeat
      SetLength(N.Args, Length(N.Args) + 1);
      N.Args[High(N.Args)] := ParseOr;
      If AtOp(',') Then
        Begin
        Inc(P);
        Continue;
        End;
      Break;
    Until False;
    If Not AtOp(']') Then
      XError('syntax error: ] expected', 1);
    Inc(P);
    End;
  If (AtOp('++') or AtOp('--')) and (Result.Kind in [nkName, nkIndex]) Then
    Begin
    N := NewNode(nkIncr);
    N.Name := Cur.Text;
    N.Field := 'POST';
    N.L := Result;
    Inc(P);
    Result := N;
    End;
  End;

(* an array literal or a code block *)
Function TParser.ParseBraces: TXNode;
  Var
    N, Seq: TXNode;

  Begin
  Inc(P);                                          (* the opening brace *)
  If AtOp('|') Then
    Begin
    N := NewNode(nkBlock);
    Result := N;
    Inc(P);
    While Not AtOp('|') Do
      Begin
      If Cur.Kind <> tkIdent Then
        XError('syntax error in code block', 1);
      SetLength(N.Params, Length(N.Params) + 1);
      N.Params[High(N.Params)] := Cur.Text;
      Inc(P);
      If AtOp(',') Then
        Inc(P);
      End;
    Inc(P);
    N.L := ParseAssign;
    While AtOp(',') Do                             (* {|x| a, b} : all are worked out, the last is the value *)
      Begin
      Inc(P);
      Seq := NewNode(nkSeq);
      Seq.L := N.L;
      Seq.R := ParseAssign;
      N.L := Seq;
      End;
    If Not AtOp('}') Then
      XError('syntax error: } expected', 1);
    Inc(P);
    Exit;
    End;
  N := NewNode(nkArr);
  Result := N;
  If AtOp('}') Then
    Begin
    Inc(P);
    Exit;
    End;
  If AtOp('=>') and (P + 1 < Length(Toks)) and (Toks[P + 1].Kind = tkOp) and (Toks[P + 1].Text = '}') Then
    Begin
    Inc(P, 2);                                       { {=>} an empty hash }
    N.Field := 'HASH';
    Exit;
    End;
  Repeat
    SetLength(N.Args, Length(N.Args) + 1);
    N.Args[High(N.Args)] := ParseAssign;
    If AtOp('=>') Then
      Begin
      Inc(P);
      N.Field := 'HASH';
      SetLength(N.Args, Length(N.Args) + 1);
      N.Args[High(N.Args)] := ParseAssign;
      End
    Else
      If N.Field = 'HASH' Then
        XError('syntax error: => expected', 1);
    If AtOp(',') Then
      Begin
      Inc(P);
      Continue;
      End;
    Break;
  Until False;
  If Not AtOp('}') Then
    XError('syntax error: } expected', 1);
  Inc(P);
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
      If HasMacroText(T.Text) Then
        Begin
        N := NewNode(nkMacro);                    { "x&name." : the variable's text goes in when it is used }
        N.Field := 'STR';
        N.Name := T.Text;
        End
      Else
        Begin
        N := NewNode(nkLit);
        N.Lit := VChar(T.Text);
        End;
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
    tkStampLit:
      Begin
      Inc(P);
      N := NewNode(nkLit);
      If Not TextToStamp(T.Text, N.Lit) Then
        XError('syntax error: bad timestamp literal', 1);
      Result := N;
      End;
    tkMacro, tkMacroT:
      Begin
      Inc(P);
      N := MacroNodeFrom(T);
      If AtOp('(') and Not Cur.Sp Then
        Begin
        Inc(P);                                     { &name(args): the function is named by the macro }
        A := NewNode(nkCall);
        A.L := N;
        ParseCallArgs(A);
        N := A;
        End
      Else
        If AtOp('->') Then
          Begin
          Inc(P);                                   { &name->field }
          N.Field := 'TEXT';
          A := NewNode(nkAlias);
          A.AliasExpr := N;
          If Cur.Kind = tkIdent Then
            Begin
            A.Field := Cur.Text;
            Inc(P);
            End
          Else
            If (Cur.Kind = tkMacro) or (Cur.Kind = tkMacroT) Then
              Begin
              A.FieldText := MacroNodeFrom(Cur);
              A.FieldText.Field := 'TEXT';
              Inc(P);
              End
            Else
              XError('syntax error after ->', 1);
          N := A;
          End;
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
              A := ParseAssign;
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
            If (Cur.Kind = tkMacro) or (Cur.Kind = tkMacroT) Then
              Begin
              N.FieldText := MacroNodeFrom(Cur);
              N.FieldText.Field := 'TEXT';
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
        N := ParseAssign;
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
            If (Cur.Kind = tkMacro) or (Cur.Kind = tkMacroT) Then
              Begin
              A.FieldText := MacroNodeFrom(Cur);
              A.FieldText.Field := 'TEXT';
              Inc(P);
              End
            Else
              XError('syntax error after ->', 1);
          N := A;
          End;
        Result := N;
        End
      Else
        If T.Text = '{' Then
          Result := ParseBraces
        Else
        If T.Text = '@' Then
          Begin
          Inc(P);
          N := NewNode(nkRef);
          N.L := ParsePrimary();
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
    Result := Pr.ParseAssign;
    P := Pr.P;
  Finally
    Pr.Free;
  End;
  End;

Function ParseTargetAt(Const Toks: TTokens; Var P: Integer): TXNode;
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
  If (A.Kind in [xkDate, xkStamp]) and (B.Kind in [xkDate, xkStamp]) and (A.Kind <> B.Kind) Then
    Begin
    Result := ValEqual(ToStamp(A), ToStamp(B), Exact);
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
    xkStamp: Result := (A.N = B.N) and (A.W = B.W);
    xkLogic: Result := A.B = B.B;
    xkArray, xkBlock, xkObject, xkHash: Result := A.Obj = B.Obj;
  Else
    Result := True;
  End;
  End;

Function ValCompare(Const A, B: TXVal): Integer;
  Var
    n: Integer;

  Begin
  If (A.Kind in [xkDate, xkStamp]) and (B.Kind in [xkDate, xkStamp]) and (A.Kind <> B.Kind) Then
    Begin
    If A.N < B.N Then Result := -1 Else If A.N > B.N Then Result := 1 Else Result := 0;     { a date against a stamp: the days only }
    Exit;
    End;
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
    xkStamp:
      If A.N < B.N Then Result := -1 Else If A.N > B.N Then Result := 1
      Else If A.W < B.W Then Result := -1 Else If A.W > B.W Then Result := 1;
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
            If (A.Kind = xkStamp) and (B.Kind = xkNum) Then
              Result := StampShift(A, B.N)
            Else
              If (A.Kind = xkNum) and (B.Kind = xkStamp) Then
                Result := StampShift(B, A.N)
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
            If (A.Kind = xkStamp) and (B.Kind = xkNum) Then
              Result := StampShift(A, -B.N)
            Else
              If (A.Kind in [xkDate, xkStamp]) and (B.Kind in [xkDate, xkStamp]) Then
                Begin
                d := StampDiff(ToStamp(A), ToStamp(B));
                If Frac(d) = 0 Then Result := VNum(d, 0) Else Result := VNum(d, 6);
                End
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

{ element Idx (1 based) of an array value }
Function ArrayGet(Const Arr, Idx: TXVal): TXVal;
  Var
    k: Integer;

  Begin
  If Arr.Kind = xkHash Then
    Begin
    k := VHashOf(Arr).Find(Idx);
    If k < 0 Then
      XError('Bound error: array access', 1132);
    Result := VHashOf(Arr).Vals[k];
    Exit;
    End;
  If Arr.Kind <> xkArray Then
    XError('Bound error: array access', 1068);
  If Idx.Kind <> xkNum Then
    XError('Bound error: array access', 1068);
  If (Round(Idx.N) < 1) or (Round(Idx.N) > Length(VArrayOf(Arr).Items)) Then
    XError('Bound error: array access', 1132);
  Result := VArrayOf(Arr).Items[Round(Idx.N) - 1];
  End;

{ store V in a variable or an array element }
Function GenCodeText(N: Integer): String;
  Begin
  Case N Of
    0: Result := 'Unknown error';
    1: Result := 'Argument error';
    2: Result := 'Bound error';
    3: Result := 'String overflow';
    4: Result := 'Numeric overflow';
    5: Result := 'Zero divisor';
    6: Result := 'Numeric error';
    7: Result := 'Syntax error';
    8: Result := 'Operation too complex';
    11: Result := 'Memory low';
    12: Result := 'Undefined function';
    13: Result := 'No exported method';
    14: Result := 'Variable does not exist';
    15: Result := 'Alias does not exist';
    16: Result := 'No exported variable';
    17: Result := 'Illegal characters in alias';
    18: Result := 'Alias already in use';
    20: Result := 'Create error';
    21: Result := 'Open error';
    22: Result := 'Close error';
    23: Result := 'Read error';
    24: Result := 'Write error';
    25: Result := 'Print error';
    30: Result := 'Operation not supported';
    31: Result := 'Limit exceeded';
    32: Result := 'Corruption detected';
    33: Result := 'Data type error';
    34: Result := 'Data width error';
    35: Result := 'Workarea not in use';
    36: Result := 'Workarea not indexed';
    37: Result := 'Exclusive required';
    38: Result := 'Lock required';
    39: Result := 'Write not allowed';
    40: Result := 'Append lock failed';
    41: Result := 'Lock failure';
    45: Result := 'Object destructor failure';
  Else
    Result := '';
  End;
  End;

Procedure StoreTo(T: TXNode; Const V: TXVal; Ctx: TXContext);
  Var
    Arr, Old_: TXVal;
    i, n: Integer;

  Begin
  If T.Kind = nkName Then
    Begin
    Ctx.SetName(T.Name, V);
    Exit;
    End;
  If T.Kind = nkMacro Then
    Begin
    StoreTo(MacroNode(T, Ctx), V, Ctx);                     { &name := value }
    Exit;
    End;
  If T.Kind = nkMsg Then
    Begin
    Arr := Eval(T.L, Ctx);
    If Arr.Kind <> xkObject Then
      XError('No exported method: ' + T.Name, 1005);
    If Not TXRecord(Arr.Obj.Instance).GetMember(T.Name, Old_) Then
      XError('No exported variable: ' + T.Name, 1005);
    TXRecord(Arr.Obj.Instance).SetMember(T.Name, V);
    If (T.Name = 'GENCODE') and (V.Kind = xkNum) Then                 { a new code brings its own description }
      TXRecord(Arr.Obj.Instance).SetMember('DESCRIPTION', VChar(GenCodeText(Round(V.N))));
    Exit;
    End;
  Arr := Eval(T.L, Ctx);
  For i := 0 to High(T.Args) Do
    Begin
    If Arr.Kind = xkHash Then
      Begin
      Old_ := Eval(T.Args[i], Ctx);
      If i = High(T.Args) Then
        VHashOf(Arr).Put(Old_, V)
      Else
        Arr := ArrayGet(Arr, Old_);
      Continue;
      End;
    n := Round(Eval(T.Args[i], Ctx).N);
    If Arr.Kind <> xkArray Then
      XError('Bound error: array access', 1068);
    If (n < 1) or (n > Length(VArrayOf(Arr).Items)) Then
      XError('Bound error: array access', 1133);
    If i = High(T.Args) Then
      VArrayOf(Arr).Items[n - 1] := V
    Else
      Arr := VArrayOf(Arr).Items[n - 1];
    End;
  End;

{ the variables a block body names, with their values now }
Procedure CaptureNames(N: TXNode; Const Params: Array of String; Blk: TXBlock; Ctx: TXContext);
  Var
    i: Integer;
    V: TXVal;
    Known: Boolean;

  Begin
  If N = Nil Then
    Exit;
  If N.Kind = nkName Then
    Begin
    Known := False;
    For i := 0 to High(Params) Do
      If Params[i] = N.Name Then Known := True;
    For i := 0 to High(Blk.CapNames) Do
      If Blk.CapNames[i] = N.Name Then Known := True;
    If Not Known Then
      If Ctx.LookupName(N.Name, V) Then
        Begin
        SetLength(Blk.CapNames, Length(Blk.CapNames) + 1);
        SetLength(Blk.CapVals, Length(Blk.CapVals) + 1);
        Blk.CapNames[High(Blk.CapNames)] := N.Name;
        Blk.CapVals[High(Blk.CapVals)] := V;
        End;
    End;
  CaptureNames(N.L, Params, Blk, Ctx);
  CaptureNames(N.R, Params, Blk, Ctx);
  For i := 0 to High(N.Args) Do
    CaptureNames(N.Args[i], Params, Blk, Ctx);
  End;

Function Eval(N: TXNode; Ctx: TXContext): TXVal;
  Var
    Blk: TXBlock;
    A, B: TXVal;
    Args: Array of TXVal;
    i: Integer;
    R: TXVal;
    K: TXNode;
    SavedNL: Boolean;
    FnName, FldName: String;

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
    nkArr:
      If N.Field = 'HASH' Then
        Begin
        Result := VHash;
        i := 0;
        While i < High(N.Args) Do
          Begin
          A := Eval(N.Args[i], Ctx);
          If A.Kind in [xkNil, xkArray, xkBlock, xkObject, xkHash] Then
            XError('Argument error: hash key', 1069);
          VHashOf(Result).Put(A, Eval(N.Args[i + 1], Ctx));
          Inc(i, 2);
          End;
        End
      Else
      Begin
      Result := VArray(Length(N.Args));
      For i := 0 to High(N.Args) Do
        VArrayOf(Result).Items[i] := Eval(N.Args[i], Ctx);
      End;
    nkBlock:
      Begin
      Result := VNil;
      Result.Kind := xkBlock;
      Blk := TXBlock.Create;
      Blk.Params := N.Params;
      Blk.Body := N.L;
      Blk.Origin := Ctx.Activation;
      CaptureNames(N.L, N.Params, Blk, Ctx);
      Result.Obj := Blk;
      End;
    nkSeq:
      Begin
      Eval(N.L, Ctx);
      Result := Eval(N.R, Ctx);
      End;
    nkMsg:
      Begin
      If (N.Field = 'CALL') and (N.L.Kind = nkName) and (Copy(N.Name, 1, 6) = '__ENUM') and
         Ctx.EnumQuery(N.L.Name, N.Name, Result) Then
        Exit;
      If (N.Field = 'CALL') and (N.Name = 'NEW') and (N.L.Kind = nkCall) and (UpperS(N.L.Name) = 'ERROR') and
         (Length(N.L.Args) = 0) Then
        Begin                                        { Error():New(), the class of Harbour, not the dBase ERROR() }
        SetLength(Args, 0);
        If Not Ctx.CallFunction('ERRORNEW', Args, Result) Then
          XError('Undefined function: ERRORNEW', 1001);
        Exit;
        End;
      A := Eval(N.L, Ctx);
      If (N.Field = 'CALL') and (N.Name = 'CLASSNAME') and (A.Kind = xkObject) Then
        Begin
        Result := VChar('ERROR');
        Exit;
        End;
      If (A.Kind <> xkObject) or Not TXRecord(A.Obj.Instance).GetMember(N.Name, Result) Then
        XError('No exported method: ' + N.Name, 1005);
      If (N.Field = 'CALL') and (Result.Kind = xkBlock) Then
        Begin                                      { a block kept in a member is its method }
        SetLength(Args, Length(N.Args) + 1);
        Args[0] := A;
        For i := 0 to High(N.Args) Do
          Args[i + 1] := Eval(N.Args[i], Ctx);
        Result := Ctx.RunBlock(TXBlock(Result.Obj.Instance), Args);
        End;
      End;
    nkAssign:
      Begin
      B := Eval(N.R, Ctx);
      If N.Name <> ':=' Then
        B := EvalBin(Copy(N.Name, 1, 1), Eval(N.L, Ctx), B, Ctx);
      StoreTo(N.L, B, Ctx);
      Result := B;
      End;
    nkIncr:
      Begin
      A := Eval(N.L, Ctx);
      If A.Kind <> xkNum Then
        XError('operator/operand type mismatch for ' + N.Name, 1);
      If N.Name = '++' Then
        B := VNum(A.N + 1, A.D)
      Else
        B := VNum(A.N - 1, A.D);
      StoreTo(N.L, B, Ctx);
      If N.Field = 'PRE' Then
        Result := B
      Else
        Result := A;
      End;
    nkIndex:
      Begin
      Result := Eval(N.L, Ctx);
      For i := 0 to High(N.Args) Do
        Result := ArrayGet(Result, Eval(N.Args[i], Ctx));
      End;
    nkAlias:
      Begin
      FldName := N.Field;
      If N.FieldText <> Nil Then
        FldName := UpperS(Trim(MacroText(N.FieldText, Ctx)));
      If N.AliasExpr <> Nil Then
        Begin
        A := Eval(N.AliasExpr, Ctx);
        If A.Kind = xkNum Then
          Begin
          If Not Ctx.LookupAlias(IntToStr(Round(A.N)), FldName, Result) Then
            XError('Variable does not exist: ' + FldName, 1003);
          End
        Else
          If Not Ctx.LookupAlias(UpperS(RTrimS(A.S)), FldName, Result) Then
            XError('Variable does not exist: ' + FldName, 1003);
        End
      Else
        Begin
        If N.FieldExpr <> Nil Then
          Begin
          Result := Ctx.EvalIn(N.Name, N.FieldExpr);
          End
        Else
          If Not Ctx.LookupAlias(N.Name, FldName, Result) Then
            XError('Variable does not exist: ' + N.Name + '->' + FldName, 1003);
        End;
      End;
    nkMacro:
      Begin
      If (N.Field = 'STR') or (N.Field = 'TEXT') Then
        Result := VChar(MacroText(N, Ctx))
      Else
        Begin
        K := MacroNode(N, Ctx);
        SavedNL := Ctx.NoLocals;
        Ctx.NoLocals := True;                       { the text sees only what macros can see }
        Try
          Result := Eval(K, Ctx);
        Finally
          Ctx.NoLocals := SavedNL;
        End;
        End;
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
      FnName := N.Name;
      If N.L <> Nil Then
        FnName := UpperS(Trim(MacroText(N.L, Ctx)));         { &name(args) }
      { IIF evaluates only the branch it takes }
      If ((FnName = 'IIF') or (FnName = 'IF')) and (Length(N.Args) = 3) Then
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
      SetLength(Ctx.RefOut, 0);
      If Not Ctx.CallFunction(FnName, Args, R) Then
        XError('Undefined function: ' + FnName, 1001);
      { arguments passed with @: the procedure's parameters go back to the variables }
      For i := 0 to High(N.Args) Do
        If (N.Args[i].Kind = nkRef) and (N.Args[i].L.Kind = nkName) and (i <= High(Ctx.RefOut)) Then
          Ctx.SetName(N.Args[i].L.Name, Ctx.RefOut[i]);
      SetLength(Ctx.RefOut, 0);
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
  Result := VNil;
  Try
    Result := Eval(N, Ctx);
  Finally
    If Result.Kind <> xkBlock Then
      N.Free;                                        { a block keeps pointing into its tree }
  End;
  End;

End.
