{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit XBPat;
{$MODE OBJFPC}{$H+}

{ XBPat - #command / #xcommand / #translate / #xtranslate.

  A rule is  PATTERN => RESULT.  In the pattern:
    word                  a keyword, case does not matter (#command and #translate also take the first word
                          cut down to its first four letters, the x forms need the whole word)
    <x>                   an expression
    <x,...>               a list of expressions
    <*x*>                 the rest of the line
    <(x)>                 an expression or a file name
    <x: A, B>             one of the words listed
    [ ... ]               optional, and may repeat
  In the result:
    <x>  <"x">  <(x)>  <[x]>  <.x.>  #<x>
                          the text as it is / as a string / as a string unless it is in parentheses /
                          as a code block (written with curly braces) / .T. when it was there, .F. when not
    [ ... ]               written once for each time its markers matched
  A #command has to match from the start of a statement to its end; a #translate matches anywhere in the line
  and replaces only what it matched. }

Interface

Uses Classes;

Type
  TRuleSet = Class
    Rules: TList;
    Constructor Create;
    Destructor Destroy; Override;
    Procedure Add(IsCmd, Full: Boolean; Const Pat, Res: String);
    Procedure Remove(IsCmd: Boolean; Const Pat: String);          { #uncommand, #untranslate }
    Function Count: Integer;
    Function Apply(Const Line: String): String;
    End;

{ a line holding several statements apart with ; becomes one line for each }
Function SplitStatements(Const Line: String): String;

Implementation

Uses SysUtils;

Type
  TTok = Record
    S, E: Integer;                     { where it is in the line }
    Txt, Up: String;
    End;
  TToks = Array of TTok;

  TElemKind = (ekWord, ekMarker, ekGroup);
  TMarkKind = (mkReg, mkList, mkWild, mkExt, mkRestrict);

  TPElem = Class                       { an element of a pattern }
    Kind: TElemKind;
    Up: String;                        { the word }
    MK: TMarkKind;
    Name: String;
    Restr: TStringList;
    Subs: TList;
    Constructor Create(K: TElemKind);
    Destructor Destroy; Override;
    End;

  TRElem = Class                       { an element of a result }
    Kind: TElemKind;                   { ekWord: text }
    Txt: String;
    Style: Char;                       { p, quote, paren, brace, dot }
    Name: String;
    Subs: TList;
    Constructor Create(K: TElemKind);
    Destructor Destroy; Override;
    End;

  TRule = Class
    IsCmd, Full: Boolean;
    Src: String;                       { the pattern as it was written, squeezed }
    Pat, Res: TList;
    Constructor Create;
    Destructor Destroy; Override;
    End;

  TCap = Class
    Name: String;
    IsList: Boolean;
    Vals: TStringList;
    Constructor Create(Const Nm: String);
    Destructor Destroy; Override;
    End;

Constructor TPElem.Create(K: TElemKind);
  Begin
  Kind := K;
  Subs := TList.Create;
  Restr := Nil;
  End;

Destructor TPElem.Destroy;
  Var
    i: Integer;

  Begin
  For i := 0 to Subs.Count - 1 Do
    TObject(Subs[i]).Free;
  Subs.Free;
  Restr.Free;
  Inherited Destroy;
  End;

Constructor TRElem.Create(K: TElemKind);
  Begin
  Kind := K;
  Subs := TList.Create;
  Style := 'p';
  End;

Destructor TRElem.Destroy;
  Var
    i: Integer;

  Begin
  For i := 0 to Subs.Count - 1 Do
    TObject(Subs[i]).Free;
  Subs.Free;
  Inherited Destroy;
  End;

Constructor TRule.Create;
  Begin
  Pat := TList.Create;
  Res := TList.Create;
  End;

Destructor TRule.Destroy;
  Var
    i: Integer;

  Begin
  For i := 0 to Pat.Count - 1 Do
    TObject(Pat[i]).Free;
  For i := 0 to Res.Count - 1 Do
    TObject(Res[i]).Free;
  Pat.Free;
  Res.Free;
  Inherited Destroy;
  End;

Constructor TCap.Create(Const Nm: String);
  Begin
  Name := Nm;
  Vals := TStringList.Create;
  End;

Destructor TCap.Destroy;
  Begin
  Vals.Free;
  Inherited Destroy;
  End;

Function PosEx(Const Sub, S: String; From: Integer): Integer;
  Var
    k: Integer;

  Begin
  k := Pos(Sub, Copy(S, From, Length(S)));
  If k = 0 Then Result := 0 Else Result := k + From - 1;
  End;

Function IsIdStart(c: Char): Boolean;
  Begin
  Result := c in ['A'..'Z', 'a'..'z', '_'];
  End;

Function IsIdChar(c: Char): Boolean;
  Begin
  Result := c in ['A'..'Z', 'a'..'z', '_', '0'..'9'];
  End;

{ the words, numbers, strings and signs of a line; Cmt is where a comment starts, or 0 }
Procedure Lex(Const L: String; Out T: TToks; Out Cmt: Integer);
  Var
    i, j, k, n: Integer;
    ch: Char;
    Two: String;

  Begin
  SetLength(T, 0);
  Cmt := 0;
  n := Length(L);
  i := 1;
  While i <= n Do
    Begin
    ch := L[i];
    If ch in [' ', #9] Then
      Begin
      Inc(i);
      Continue;
      End;
    If ((ch = '/') and (i < n) and (L[i + 1] = '/')) or ((ch = '&') and (i < n) and (L[i + 1] = '&')) Then
      Begin
      Cmt := i;
      Break;
      End;
    j := i;
    If ch in ['"', ''''] Then
      Begin
      j := i + 1;
      While (j <= n) and (L[j] <> ch) Do
        Inc(j);
      If j > n Then j := n;
      End
    Else
      If IsIdStart(ch) Then
        Begin
        While (j < n) and IsIdChar(L[j + 1]) Do
          Inc(j);
        End
      Else
        If ch in ['0'..'9'] Then
          Begin
          While (j < n) and (L[j + 1] in ['0'..'9']) Do
            Inc(j);
          If (j + 2 <= n) and (L[j + 1] = '.') and (L[j + 2] in ['0'..'9']) Then
            Begin
            Inc(j);
            While (j < n) and (L[j + 1] in ['0'..'9']) Do
              Inc(j);
            End;
          End
        Else
          If ch = '.' Then
            Begin
            k := i + 1;
            While (k <= n) and (L[k] in ['A'..'Z', 'a'..'z']) Do
              Inc(k);
            If (k > i + 1) and (k <= n) and (L[k] = '.') Then
              j := k;
            End
          Else
            Begin
            Two := Copy(L, i, 2);
            If Pos(' ' + Two + ' ', ' := == != <> <= >= -> ++ -- += -= *= /= %= ^= ** => ') > 0 Then
              j := i + 1;
            End;
    SetLength(T, Length(T) + 1);
    T[High(T)].S := i;
    T[High(T)].E := j;
    T[High(T)].Txt := Copy(L, i, j - i + 1);
    T[High(T)].Up := UpperCase(T[High(T)].Txt);
    i := j + 1;
    End;
  End;

{ ---------------- reading a rule ---------------- }

Procedure ParsePat(Const S: String; Elems: TList);
  Var
    i, n, d, j, k, Cm: Integer;
    Seg, C: String;
    E: TPElem;
    T: TToks;
    L: TStringList;

  Procedure Flush;
    Var
      q: Integer;

    Begin
    If Trim(Seg) <> '' Then
      Begin
      Lex(Seg, T, Cm);
      For q := 0 to High(T) Do
        Begin
        E := TPElem.Create(ekWord);
        E.Up := T[q].Up;
        Elems.Add(E);
        End;
      End;
    Seg := '';
    End;

  Begin
  i := 1;
  n := Length(S);
  Seg := '';
  While i <= n Do
    Begin
    If S[i] = '[' Then
      Begin
      Flush;
      d := 1;
      j := i + 1;
      While (j <= n) and (d > 0) Do
        Begin
        If S[j] = '[' Then Inc(d) Else If S[j] = ']' Then Dec(d);
        Inc(j);
        End;
      If d <> 0 Then
        Raise Exception.Create('Missing ] in a #command pattern');
      E := TPElem.Create(ekGroup);
      ParsePat(Copy(S, i + 1, j - i - 2), E.Subs);
      Elems.Add(E);
      i := j;
      Continue;
      End;
    If (S[i] = '<') and (i < n) and (IsIdStart(S[i + 1]) or (S[i + 1] = '*') or (S[i + 1] = '(')) Then
      Begin
      j := PosEx('>', S, i + 1);
      If j > 0 Then
        Begin
        Flush;
        C := Trim(Copy(S, i + 1, j - i - 1));
        E := TPElem.Create(ekMarker);
        If (C[1] = '*') and (Length(C) > 2) and (C[Length(C)] = '*') Then
          Begin
          E.MK := mkWild;
          E.Name := Trim(Copy(C, 2, Length(C) - 2));
          End
        Else
          If (C[1] = '(') and (C[Length(C)] = ')') Then
            Begin
            E.MK := mkExt;
            E.Name := Trim(Copy(C, 2, Length(C) - 2));
            End
          Else
            Begin
            k := Pos(':', C);
            If k > 0 Then
              Begin
              E.MK := mkRestrict;
              E.Name := Trim(Copy(C, 1, k - 1));
              E.Restr := TStringList.Create;
              L := TStringList.Create;
              Try
                L.Delimiter := ',';
                L.StrictDelimiter := True;
                L.DelimitedText := Copy(C, k + 1, Length(C));
                For k := 0 to L.Count - 1 Do
                  E.Restr.Add(UpperCase(Trim(L[k])));
              Finally
                L.Free;
              End;
              End
            Else
              If (Length(C) > 4) and (Copy(C, Length(C) - 3, 4) = ',...') Then
                Begin
                E.MK := mkList;
                E.Name := Trim(Copy(C, 1, Length(C) - 4));
                End
              Else
                Begin
                E.MK := mkReg;
                E.Name := C;
                End;
            End;
        Elems.Add(E);
        i := j + 1;
        Continue;
        End;
      End;
    Seg := Seg + S[i];
    Inc(i);
    End;
  Flush;
  End;

Procedure ParseRes(Const S: String; Items: TList);
  Var
    i, n, d, j: Integer;
    Seg, C, Nm: String;
    E: TRElem;
    St: Char;
    Hash: Boolean;

  Procedure Flush;
    Begin
    If Seg <> '' Then
      Begin
      E := TRElem.Create(ekWord);
      E.Txt := Seg;
      Items.Add(E);
      Seg := '';
      End;
    End;

  Begin
  i := 1;
  n := Length(S);
  Seg := '';
  While i <= n Do
    Begin
    If S[i] = '[' Then
      Begin
      d := 1;
      j := i + 1;
      While (j <= n) and (d > 0) Do
        Begin
        If S[j] = '[' Then Inc(d) Else If S[j] = ']' Then Dec(d);
        Inc(j);
        End;
      If (d = 0) and (Pos('<', Copy(S, i, j - i)) > 0) Then
        Begin
        Flush;
        E := TRElem.Create(ekGroup);
        ParseRes(Copy(S, i + 1, j - i - 2), E.Subs);
        Items.Add(E);
        i := j;
        Continue;
        End;
      End;
    Hash := (S[i] = '#') and (i < n) and (S[i + 1] = '<');
    If Hash or (S[i] = '<') Then
      Begin
      j := i;
      If Hash Then Inc(j);
      C := '';
      d := PosEx('>', S, j + 1);
      If d > 0 Then
        Begin
        C := Copy(S, j + 1, d - j - 1);
        St := 'p';
        Nm := C;
        If Hash Then
          St := '"'
        Else
          If (Length(C) > 2) and (C[1] = '"') and (C[Length(C)] = '"') Then
            Begin St := '"'; Nm := Copy(C, 2, Length(C) - 2); End
          Else
            If (Length(C) > 2) and (C[1] = '(') and (C[Length(C)] = ')') Then
              Begin St := '('; Nm := Copy(C, 2, Length(C) - 2); End
            Else
              If (Length(C) > 2) and (C[1] = '{') and (C[Length(C)] = '}') Then
                Begin St := '{'; Nm := Copy(C, 2, Length(C) - 2); End
              Else
                If (Length(C) > 2) and (C[1] = '.') and (C[Length(C)] = '.') Then
                  Begin St := '.'; Nm := Copy(C, 2, Length(C) - 2); End;
        Nm := Trim(Nm);
        If (Nm <> '') and IsIdStart(Nm[1]) and (Pos(' ', Nm) = 0) Then
          Begin
          Flush;
          E := TRElem.Create(ekMarker);
          E.Style := St;
          E.Name := Nm;
          Items.Add(E);
          i := d + 1;
          Continue;
          End;
        End;
      End;
    Seg := Seg + S[i];
    Inc(i);
    End;
  Flush;
  End;

{ ---------------- matching ---------------- }

Function FindCap(M: TList; Const Nm: String): TCap;
  Var
    i: Integer;

  Begin
  For i := 0 to M.Count - 1 Do
    If SameText(TCap(M[i]).Name, Nm) Then
      Begin
      Result := TCap(M[i]);
      Exit;
      End;
  Result := Nil;
  End;

Function AddCap(M: TList; Const Nm: String): TCap;
  Begin
  Result := FindCap(M, Nm);
  If Result = Nil Then
    Begin
    Result := TCap.Create(Nm);
    M.Add(Result);
    End;
  End;

Type
  TSnap = Array of Integer;

Function Snapshot(M: TList): TSnap;
  Var
    i: Integer;

  Begin
  SetLength(Result, M.Count);
  For i := 0 to M.Count - 1 Do
    Result[i] := TCap(M[i]).Vals.Count;
  End;

Procedure Restore(M: TList; Const Sn: TSnap);
  Var
    i: Integer;

  Begin
  For i := M.Count - 1 downto Length(Sn) Do
    Begin
    TCap(M[i]).Free;
    M.Delete(i);
    End;
  For i := 0 to High(Sn) Do
    While TCap(M[i]).Vals.Count > Sn[i] Do
      TCap(M[i]).Vals.Delete(TCap(M[i]).Vals.Count - 1);
  End;

Procedure CollectWords(Elems: TList; From: Integer; Words: TStringList);
  Var
    i: Integer;
    E: TPElem;

  Begin
  For i := From to Elems.Count - 1 Do
    Begin
    E := TPElem(Elems[i]);
    If E.Kind = ekWord Then
      Words.Add(E.Up)
    Else
      If E.Kind = ekGroup Then
        CollectWords(E.Subs, 0, Words)
      Else
        If E.MK = mkRestrict Then
          Words.AddStrings(E.Restr);
    End;
  End;

Function MatchSeq(Elems: TList; Const T: TToks; Const Src: String; Var P: Integer; M: TList;
                  Outer: TStringList; Full, Top: Boolean): Boolean;
  Var
    i, j, d, P2: Integer;
    E: TPElem;
    Stops: TStringList;
    Txt, U: String;
    Sn: TSnap;
    Cap: TCap;

  Begin
  Result := False;
  For i := 0 to Elems.Count - 1 Do
    Begin
    E := TPElem(Elems[i]);
    If E.Kind = ekWord Then
      Begin
      If P > High(T) Then Exit;
      If T[P].Up <> E.Up Then
        If Not (Top and (i = 0) and Not Full and (Length(E.Up) >= 4) and (Length(T[P].Up) >= 4) and
                (Copy(E.Up, 1, Length(T[P].Up)) = T[P].Up)) Then
          Exit;
      Inc(P);
      Continue;
      End;
    Stops := TStringList.Create;
    Try
      Stops.AddStrings(Outer);
      CollectWords(Elems, i + 1, Stops);
      If E.Kind = ekGroup Then
        Begin
        While P <= High(T) Do
          Begin
          P2 := P;
          Sn := Snapshot(M);
          If MatchSeq(E.Subs, T, Src, P2, M, Stops, Full, False) and (P2 > P) Then
            P := P2
          Else
            Begin
            Restore(M, Sn);
            Break;
            End;
          End;
        Continue;
        End;
      { a marker }
      If P > High(T) Then Exit;
      Case E.MK Of
        mkRestrict:
          Begin
          If E.Restr.IndexOf(T[P].Up) < 0 Then Exit;
          Txt := T[P].Txt;
          Inc(P);
          End;
        mkWild:
          Begin
          Txt := Copy(Src, T[P].S, T[High(T)].E - T[P].S + 1);
          P := High(T) + 1;
          End;
      Else
        Begin
        j := P;
        d := 0;
        While j <= High(T) Do
          Begin
          U := T[j].Txt;
          If d = 0 Then
            Begin
            If Stops.IndexOf(T[j].Up) >= 0 Then Break;
            If U = ';' Then Break;
            If (U = ',') and (E.MK <> mkList) Then Break;
            If (U = ')') or (U = ']') or (U = '}') Then Break;
            End;
          { two operands side by side: the expression is over }
          If (d = 0) and (j > P) and (T[j].Txt[1] in ['A'..'Z', 'a'..'z', '_', '0'..'9', '"', '''']) and
             (T[j - 1].Txt[1] in ['A'..'Z', 'a'..'z', '_', '0'..'9', '"', '''', ')', ']', '}']) Then Break;
          If (U = '(') or (U = '[') or (U = '{') Then Inc(d);
          If (U = ')') or (U = ']') or (U = '}') Then Dec(d);
          Inc(j);
          End;
        If j = P Then Exit;
        Txt := Copy(Src, T[P].S, T[j - 1].E - T[P].S + 1);
        P := j;
        End;
      End;
      Cap := AddCap(M, E.Name);
      Cap.IsList := E.MK = mkList;
      Cap.Vals.Add(Txt);
    Finally
      Stops.Free;
    End;
    End;
  Result := True;
  End;

{ ---------------- writing the result ---------------- }

Function Quote(Const S: String): String;
  Begin
  If Pos('"', S) = 0 Then
    Result := '"' + S + '"'
  Else
    If Pos('''', S) = 0 Then
      Result := '''' + S + ''''
    Else
      Result := '[' + S + ']';
  End;

{ is the whole of S one parenthesis? }
Function InParens(Const S: String): Boolean;
  Var
    i, d: Integer;

  Begin
  Result := False;
  If (Length(S) < 2) or (S[1] <> '(') or (S[Length(S)] <> ')') Then Exit;
  d := 0;
  For i := 1 to Length(S) Do
    Begin
    If S[i] = '(' Then Inc(d);
    If S[i] = ')' Then Dec(d);
    If (d = 0) and (i < Length(S)) Then Exit;
    End;
  Result := True;
  End;

Function StyleOne(Const V: String; St: Char): String;
  Begin
  Case St Of
    '"': Result := Quote(V);
    '(': If InParens(V) or ((Length(V) > 1) and (V[1] in ['"', '''']) and (V[Length(V)] = V[1])) Then
           Result := V
         Else
           Result := Quote(V);
    '{': Result := '{|| ' + V + '}';
  Else
    Result := V;
  End;
  End;

Function StyleValue(Const V: String; St: Char; IsList: Boolean): String;
  Var
    i, d, From: Integer;
    q: Char;

  Begin
  If (St = 'p') or Not IsList Then
    Begin
    Result := StyleOne(V, St);
    Exit;
    End;
  Result := '';
  d := 0;
  From := 1;
  q := #0;
  i := 1;
  While i <= Length(V) + 1 Do
    Begin
    If (i > Length(V)) or ((V[i] = ',') and (d = 0) and (q = #0)) Then
      Begin
      If Result <> '' Then Result := Result + ',';
      Result := Result + StyleOne(Trim(Copy(V, From, i - From)), St);
      From := i + 1;
      End
    Else
      Begin
      If q <> #0 Then
        Begin
        If V[i] = q Then q := #0;
        End
      Else
        If V[i] in ['"', ''''] Then q := V[i]
        Else
          If V[i] in ['(', '[', '{'] Then Inc(d)
          Else
            If V[i] in [')', ']', '}'] Then Dec(d);
      End;
    Inc(i);
    End;
  End;

{ how many times the markers of a result group matched }
Function GroupCount(Items: TList; M: TList): Integer;
  Var
    i, k: Integer;
    E: TRElem;
    C: TCap;

  Begin
  Result := 0;
  For i := 0 to Items.Count - 1 Do
    Begin
    E := TRElem(Items[i]);
    k := 0;
    If E.Kind = ekMarker Then
      Begin
      C := FindCap(M, E.Name);
      If C <> Nil Then k := C.Vals.Count;
      End
    Else
      If E.Kind = ekGroup Then
        k := GroupCount(E.Subs, M);
    If k > Result Then Result := k;
    End;
  End;

Function Emit(Items: TList; M: TList; Iter: Integer; InGroup: Boolean): String;
  Var
    i, k, n: Integer;
    E: TRElem;
    C: TCap;

  Begin
  Result := '';
  For i := 0 to Items.Count - 1 Do
    Begin
    E := TRElem(Items[i]);
    Case E.Kind Of
      ekWord: Result := Result + E.Txt;
      ekMarker:
        Begin
        C := FindCap(M, E.Name);
        If (C = Nil) or (C.Vals.Count = 0) Then
          Begin
          If E.Style = '.' Then Result := Result + '.F.';
          End
        Else
          Begin
          k := 0;
          If InGroup Then k := Iter;
          If k >= C.Vals.Count Then k := C.Vals.Count - 1;
          If E.Style = '.' Then
            Result := Result + '.T.'
          Else
            Result := Result + StyleValue(C.Vals[k], E.Style, C.IsList);
          End;
        End;
      ekGroup:
        Begin
        n := GroupCount(E.Subs, M);
        For k := 0 to n - 1 Do
          Result := Result + Emit(E.Subs, M, k, True);
        End;
    End;
    End;
  End;

{ ---------------- the rules ---------------- }

Constructor TRuleSet.Create;
  Begin
  Rules := TList.Create;
  End;

Destructor TRuleSet.Destroy;
  Var
    i: Integer;

  Begin
  For i := 0 to Rules.Count - 1 Do
    TObject(Rules[i]).Free;
  Rules.Free;
  Inherited Destroy;
  End;

Function SplitStatements(Const Line: String): String;
  Var
    T: TToks;
    Cm, k, From: Integer;

  Begin
  Result := Line;
  If (Pos(';', Line) = 0) or (Copy(TrimLeft(Line), 1, 1) = '*') or (UpperCase(Copy(TrimLeft(Line), 1, 5)) = 'NOTE ') Then Exit;
  Lex(Line, T, Cm);
  From := 1;
  Result := '';
  For k := 0 to High(T) - 1 Do                    { a ; with nothing after it is a continuation, not a separator }
    If T[k].Txt = ';' Then
      Begin
      Result := Result + Trim(Copy(Line, From, T[k].S - From)) + #10;
      From := T[k + 1].S;
      End;
  Result := Result + Copy(Line, From, Length(Line));
  End;

Function TRuleSet.Count: Integer;
  Begin
  Result := Rules.Count;
  End;

Function Squeeze(Const S: String): String;
  Var
    T: TToks;
    Cm, i: Integer;

  Begin
  Lex(S, T, Cm);
  Result := '';
  For i := 0 to High(T) Do
    Result := Result + ' ' + T[i].Up;
  End;

Procedure TRuleSet.Remove(IsCmd: Boolean; Const Pat: String);
  Var
    i: Integer;
    K: String;

  Begin
  K := Squeeze(Pat);
  For i := Rules.Count - 1 downto 0 Do
    If (TRule(Rules[i]).IsCmd = IsCmd) and (TRule(Rules[i]).Src = K) Then
      Begin
      TRule(Rules[i]).Free;
      Rules.Delete(i);
      End;
  End;

Procedure TRuleSet.Add(IsCmd, Full: Boolean; Const Pat, Res: String);
  Var
    R: TRule;

  Begin
  R := TRule.Create;
  R.IsCmd := IsCmd;
  R.Full := Full;
  R.Src := Squeeze(Pat);
  ParsePat(Pat, R.Pat);
  ParseRes(Res, R.Res);
  If R.Pat.Count = 0 Then
    Begin
    R.Free;
    Raise Exception.Create('Empty pattern in #command / #translate');
    End;
  Rules.Add(R);
  End;

Function TRuleSet.Apply(Const Line: String): String;
  Var
    Cur: String;
    Iter: Integer;

  { one replacement, if there is one to make }
  Function Step(Var L: String): Boolean;
    Var
      T: TToks;
      Cm, s, r, P: Integer;
      Ru: TRule;
      M: TList;
      Empty: TStringList;
      Res: String;
      Ok: Boolean;
      k: Integer;

    Begin
    Result := False;
    Lex(L, T, Cm);
    If Length(T) = 0 Then Exit;
    Empty := TStringList.Create;
    Try
      For s := 0 to High(T) Do
        For r := Rules.Count - 1 downto 0 Do
          Begin
          Ru := TRule(Rules[r]);
          If Ru.IsCmd and Not ((s = 0) or (T[s - 1].Txt = ';')) Then Continue;
          M := TList.Create;
          Try
            P := s;
            Ok := MatchSeq(Ru.Pat, T, L, P, M, Empty, Ru.Full, True) and (P > s);
            If Ok and Ru.IsCmd and (P <= High(T)) and (T[P].Txt <> ';') Then Ok := False;
            If Ok Then
              Begin
              Res := Emit(Ru.Res, M, 0, False);
              L := Copy(L, 1, T[s].S - 1) + Res + Copy(L, T[P - 1].E + 1, Length(L));
              Result := True;
              Exit;
              End;
          Finally
            For k := 0 to M.Count - 1 Do
              TObject(M[k]).Free;
            M.Free;
          End;
          End;
    Finally
      Empty.Free;
    End;
    End;

  Begin
  Cur := Line;
  For Iter := 1 to 32 Do
    If Not Step(Cur) Then Break;
  Result := Cur;
  End;

End.
