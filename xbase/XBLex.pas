{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit XBLex;
{$MODE OBJFPC}{$H+}

{ XBLex - break one logical line of xBase source into tokens.

  Comments are removed here (&&, //, and the *, NOTE lines); the caller joins lines that end with ;
  and passes /* */ state between lines (InBlockComment). }

Interface

Type
  TTokKind = (tkEOL, tkIdent, tkNum, tkStr, tkLogic, tkOp, tkMacro, tkDateLit, tkMacroT, tkStampLit);

  TToken = Record
    Kind: TTokKind;
    Text: AnsiString;                { identifiers upper case, strings as written without quotes, operators as is }
    Num: Double;
    NumDec: Integer;                 { digits after the point of a number }
    B: Boolean;                      { logical }
    Sp: Boolean;                     { white space before the token }
    Pos: Integer;                    { where it starts in the line }
    End;

  TTokens = Array of TToken;

Var
  LexError: String;                  { set when a line cannot be tokenized (unfinished string) }

Function Tokenize(Const Line: AnsiString; Var InBlockComment: Boolean): TTokens;
Function IsKw(Const T: TToken; Const Kw: String; MinLen: Integer = 4): Boolean;
Function IsOp(Const T: TToken; Const Op: String): Boolean;

Implementation

Uses SysUtils;

{ StrUtils is not part of the plain RTL, so the cross builds do without it }
Function PosEx(Const Sub, S: String; From: Integer): Integer;
  Var
    i: Integer;

  Begin
  Result := 0;
  For i := From to Length(S) - Length(Sub) + 1 Do
    If Copy(S, i, Length(Sub)) = Sub Then
      Begin
      Result := i;
      Exit;
      End;
  End;

Function IsOp(Const T: TToken; Const Op: String): Boolean;
  Begin
  Result := (T.Kind = tkOp) and (T.Text = Op);
  End;

{ is T the identifier Kw, or an abbreviation of it of at least MinLen letters (dBase's four letter rule) }
Function IsKw(Const T: TToken; Const Kw: String; MinLen: Integer): Boolean;
  Begin
  Result := False;
  If T.Kind <> tkIdent Then
    Exit;
  If Length(Kw) < MinLen Then
    MinLen := Length(Kw);
  If (Length(T.Text) < MinLen) or (Length(T.Text) > Length(Kw)) Then
    Exit;
  Result := Copy(Kw, 1, Length(T.Text)) = T.Text;
  End;

{ the extent of a macro expression that starts at Line[i] (an & or the first letter of a name that runs into one):
  &name  &name.  &(expr)  and anything stuck to them (letters, digits, more of these).  Returns the index after it;
  Simple is True for just &name or &name. (the old form, where the token text is the name) }
Function MacroExtent(Const Line: AnsiString; i: Integer; Var Simple: Boolean): Integer;
  Var
    n, Depth, Pieces: Integer;
    Q: Char;
    Prefix: Boolean;

  Begin
  n := Length(Line);
  Pieces := 0;
  Prefix := False;
  While (i <= n) and (Line[i] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) Do
    Begin
    Prefix := True;
    Inc(i);
    End;
  While i <= n Do
    Begin
    If (Line[i] = '&') and (i < n) and (Line[i + 1] in ['A'..'Z', 'a'..'z', '_']) Then
      Begin
      Inc(i);
      While (i <= n) and (Line[i] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) Do
        Inc(i);
      If (i <= n) and (Line[i] = '.') Then
        Inc(i);
      Inc(Pieces);
      End
    Else
      If (Line[i] = '&') and (i < n) and (Line[i + 1] = '(') Then
        Begin
        Inc(i, 2);
        Depth := 1;
        While (i <= n) and (Depth > 0) Do
          Begin
          If Line[i] in ['"', ''''] Then
            Begin
            Q := Line[i];
            Inc(i);
            While (i <= n) and (Line[i] <> Q) Do
              Inc(i);
            End
          Else
            If Line[i] = '(' Then Inc(Depth)
            Else If Line[i] = ')' Then Dec(Depth);
          Inc(i);
          End;
        Inc(Pieces);
        Prefix := True;                               { &(expr) is never the simple form }
        End
      Else
        If Line[i] in ['A'..'Z', 'a'..'z', '0'..'9', '_'] Then
          Begin
          Prefix := True;                             { text stuck on after the macro }
          Inc(i);
          End
        Else
          Break;
    End;
  Simple := (Pieces = 1) and Not Prefix;
  Result := i;
  End;

Function Tokenize(Const Line: AnsiString; Var InBlockComment: Boolean): TTokens;
  Var
    i, n, Start, Cnt: Integer;
    Res: TTokens;
    Sp, Simple: Boolean;
    c, q: Char;
    T: TToken;
    S, W: AnsiString;
    Dot, Dec: Integer;
    FirstWord: Boolean;

  Procedure Add(Var Tk: TToken);
    Begin
    If Cnt >= Length(Res) Then
      SetLength(Res, Length(Res) * 2 + 16);
    Tk.Sp := Sp;
    Res[Cnt] := Tk;
    Inc(Cnt);
    Sp := False;
    End;

  Procedure AddOp(Const O: String; P: Integer);
    Var
      Tk: TToken;

    Begin
    Tk := Default(TToken);
    Tk.Kind := tkOp;
    Tk.Text := O;
    Tk.Pos := P;
    Add(Tk);
    End;

  Begin
  LexError := '';
  SetLength(Res, 16);
  Cnt := 0;
  n := Length(Line);
  i := 1;
  Sp := False;
  FirstWord := True;
  While i <= n Do
    Begin
    If InBlockComment Then
      Begin
      If (Line[i] = '*') and (i < n) and (Line[i + 1] = '/') Then
        Begin
        InBlockComment := False;
        Inc(i, 2);
        Sp := True;
        End
      Else
        Inc(i);
      Continue;
      End;
    c := Line[i];
    If c in [' ', #9] Then
      Begin
      Sp := True;
      Inc(i);
      Continue;
      End;
    { comments }
    If (c = '/') and (i < n) and (Line[i + 1] = '/') Then
      Break;
    If (c = '/') and (i < n) and (Line[i + 1] = '*') Then
      Begin
      InBlockComment := True;
      Inc(i, 2);
      Continue;
      End;
    If (c = '&') and (i < n) and (Line[i + 1] = '&') Then
      Break;
    If (c = '*') and (Cnt = 0) Then
      Break;                                  { a * comment line }
    T := Default(TToken);
    T.Pos := i;
    { identifiers }
    If c in ['A'..'Z', 'a'..'z', '_'] Then
      Begin
      Start := i;
      While (i <= n) and (Line[i] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) Do
        Inc(i);
      If (i < n) and (Line[i] = '&') and (Line[i + 1] in ['A'..'Z', 'a'..'z', '_', '(']) Then
        Begin
        i := MacroExtent(Line, Start, Simple);                 { name&macro: one macro expression }
        T.Kind := tkMacroT;
        T.Text := Copy(Line, Start, i - Start);
        Add(T);
        Continue;
        End;
      If (i - Start = 1) and (UpCase(Line[Start]) = 'T') and (i <= n) and (Line[i] in ['"', '''']) and
         (PosEx(Line[i], Line, i + 1) > 0) Then
        Begin                                          { t"2024-03-15 13:45:30" }
        T.Kind := tkStampLit;
        T.Text := Copy(Line, i + 1, PosEx(Line[i], Line, i + 1) - i - 1);
        i := PosEx(Line[i], Line, i + 1) + 1;
        Add(T);
        Continue;
        End;
      T.Kind := tkIdent;
      T.Text := UpperCase(Copy(Line, Start, i - Start));
      If (Cnt = 0) and (T.Text = 'NOTE') Then
        Break;                                { NOTE comment line }
      Add(T);
      Continue;
    End;
    { numbers }
    If (c in ['0'..'9']) or ((c = '.') and (i < n) and (Line[i + 1] in ['0'..'9'])) Then
      Begin
      { 0dYYYYMMDD date }
      If (c = '0') and (i + 9 <= n) and (Line[i + 1] in ['d', 'D']) and (Line[i + 2] in ['0'..'9']) Then
        Begin
        T.Kind := tkDateLit;
        T.Text := Copy(Line, i + 2, 8);
        Inc(i, 10);
        Add(T);
        Continue;
        End;
      Start := i;
      Dec := -1;
      While i <= n Do
        Begin
        If Line[i] in ['0'..'9'] Then
          Begin
          If Dec >= 0 Then
            Inc(Dec);
          End
        Else
          If (Line[i] = '.') and (Dec < 0) Then
            Begin
            { 5.AND. is 5 followed by .AND.: the point has to be followed by a digit or end the number }
            If (i < n) and (Line[i + 1] in ['A', 'a', 'O', 'o', 'N', 'n']) and (i + 3 <= n) and (Pos('.', Copy(Line, i + 1, 4)) > 0) Then
              Break;
            Dec := 0;
            End
          Else
            Break;
        Inc(i);
        End;
      T.Kind := tkNum;
      W := Copy(Line, Start, i - Start);
      T.Num := StrToFloatDef(W, 0, DefaultFormatSettings);
      If Dec < 0 Then
        Dec := 0;
      T.NumDec := Dec;
      T.Text := W;
      Add(T);
      Continue;
      End;
    { strings }
    If (c = '''') or (c = '"') Then
      Begin
      q := c;
      Inc(i);
      Start := i;
      While (i <= n) and (Line[i] <> q) Do
        Inc(i);
      If i > n Then
        Begin
        LexError := 'unterminated string';
        Break;
        End;
      T.Kind := tkStr;
      T.Text := Copy(Line, Start, i - Start);
      Inc(i);
      Add(T);
      Continue;
      End;
    { .T. .F. .AND. .OR. .NOT. }
    If c = '.' Then
      Begin
      Dot := PosEx('.', Line, i + 1);
      If Dot > 0 Then
        Begin
        W := UpperCase(Copy(Line, i + 1, Dot - i - 1));
        If (W = 'T') or (W = 'Y') Then
          Begin
          T.Kind := tkLogic; T.B := True; T.Text := '.T.';
          i := Dot + 1;
          Add(T);
          Continue;
          End;
        If (W = 'F') or (W = 'N') Then
          Begin
          T.Kind := tkLogic; T.B := False; T.Text := '.F.';
          i := Dot + 1;
          Add(T);
          Continue;
          End;
        If (W = 'AND') or (W = 'OR') or (W = 'NOT') Then
          Begin
          T.Kind := tkOp; T.Text := '.' + W + '.';
          i := Dot + 1;
          Add(T);
          Continue;
          End;
        End;
      End;
    { the date literal in braces with a caret }
    If (c = '{') and (i + 1 <= n) and (Line[i + 1] = '^') Then
      Begin
      Dot := PosEx('}', Line, i);
      If Dot > 0 Then
        Begin
        T.Kind := tkDateLit;
        W := Copy(Line, i + 2, Dot - i - 2);
        T.Text := StringReplace(StringReplace(W, '-', '', [rfReplaceAll]), '/', '', [rfReplaceAll]);
        i := Dot + 1;
        Add(T);
        Continue;
        End;
      End;
    { &name  &name.  &(expr) and what is stuck to them }
    If (c = '&') and (i < n) and (Line[i + 1] in ['A'..'Z', 'a'..'z', '_', '(']) Then
      Begin
      Start := i;
      i := MacroExtent(Line, i, Simple);
      If Simple Then
        Begin
        T.Kind := tkMacro;
        T.Text := Copy(Line, Start + 1, i - Start - 1);
        If (T.Text <> '') and (T.Text[Length(T.Text)] = '.') Then
          Delete(T.Text, Length(T.Text), 1);
        T.Text := UpperCase(T.Text);
        End
      Else
        Begin
        T.Kind := tkMacroT;
        T.Text := Copy(Line, Start, i - Start);
        End;
      Add(T);
      Continue;
      End;
    { operators }
    If i < n Then
      Begin
      S := Copy(Line, i, 2);
      If (S = ':=') or (S = '+=') or (S = '-=') or (S = '*=') or (S = '/=') or (S = '%=') or (S = '^=') or
         (S = '==') or (S = '!=') or (S = '<>') or (S = '<=') or (S = '>=') or (S = '->') or (S = '++') or
         (S = '--') or (S = '**') or (S = '=>') Then
        Begin
        If S = '**' Then
          AddOp('^', i)
        Else
          If S = '<>' Then
            AddOp('!=', i)
          Else
            AddOp(S, i);
        Inc(i, 2);
        Continue;
        End;
      End;
    If c in ['=', '<', '>', '+', '-', '*', '/', '%', '^', '#', '$', '!', '(', ')', ',', ';', ':', '@', '&', '.', '?', '{', '}', '[', ']', '|'] Then
      Begin
      If (c = '#') Then
        AddOp('!=', i)
      Else
        AddOp(c, i);
      Inc(i);
      Continue;
      End;
    LexError := 'unexpected character ' + c;
    Inc(i);
    End;
  SetLength(Res, Cnt);
  Result := Res;
  End;

End.
