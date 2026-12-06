{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit XBPict;
{$MODE OBJFPC}{$H+}

{ XBPict - TRANSFORM(): format a value with a picture, as dBase and Clipper do.

  A picture is  [@flags ] template.  Flags: B left justify a number, C add CR after a positive number,
  D date in the SET DATE format, E dates day first and numbers with the comma and point swapped, R insert the
  characters of the template that are not placeholders (the others replace the character in their place),
  X add DB after a negative number, Z blanks for zero, ( negative numbers in parentheses, ! upper case,
  S<n> cut to n characters, L / 0 leading zeros.
  Placeholders: 9 # A N X ! L Y . , $ *   (text), 9 # . , $ * (numbers).

  The same parsing is meant to serve the GET editor later. }

Interface

Uses XBVal;

Function Transform(Const V: TXVal; Const Pic: AnsiString): AnsiString;

Implementation

Uses SysUtils;

Type
  TPicFlags = Record
    B, C, D, E, R, X, Z, Paren, Up, L: Boolean;
    S: Integer;
    End;

Procedure ParsePic(Const Pic: AnsiString; Var F: TPicFlags; Var Tpl: AnsiString);
  Var
    i: Integer;
    Fl: AnsiString;

  Begin
  F := Default(TPicFlags);
  F.S := 0;
  Tpl := Pic;
  If (Pic <> '') and (Pic[1] = '@') Then
    Begin
    i := Pos(' ', Pic);
    If i = 0 Then
      Begin
      Fl := Copy(Pic, 2, Length(Pic));
      Tpl := '';
      End
    Else
      Begin
      Fl := Copy(Pic, 2, i - 2);
      Tpl := Copy(Pic, i + 1, Length(Pic));
      End;
    i := 1;
    While i <= Length(Fl) Do
      Begin
      Case UpCase(Fl[i]) Of
        'B': F.B := True;
        'C': F.C := True;
        'D': F.D := True;
        'E': F.E := True;
        'R': F.R := True;
        'X': F.X := True;
        'Z': F.Z := True;
        '(': F.Paren := True;
        '!': F.Up := True;
        'L', '0': F.L := True;
        'S':
          Begin
          F.S := 0;
          While (i < Length(Fl)) and (Fl[i + 1] in ['0'..'9']) Do
            Begin
            F.S := F.S * 10 + Ord(Fl[i + 1]) - 48;
            Inc(i);
            End;
          End;
      End;
      Inc(i);
      End;
    End;
  End;

Function IsPlace(c: Char): Boolean;
  Begin
  Result := c in ['9', '#', 'A', 'N', 'X', '!', 'L', 'Y', '$', '*', 'a', 'n', 'x', 'l', 'y'];
  End;

Function TransformChar(Const S: AnsiString; Const F: TPicFlags; Const Tpl: AnsiString): AnsiString;
  Var
    i, j: Integer;
    Res: AnsiString;
    c, t: Char;

  Begin
  If Tpl = '' Then
    Res := S
  Else
    Begin
    Res := '';
    If F.R Then
      Begin
      j := 1;
      For i := 1 to Length(Tpl) Do
        Begin
        t := Tpl[i];
        If IsPlace(t) or (t = '.') or (t = ',') Then
          Begin
          If j <= Length(S) Then
            Begin
            c := S[j];
            Inc(j);
            End
          Else
            c := ' ';
          If t = '!' Then
            c := UpCase(c);
          Res := Res + c;
          End
        Else
          Res := Res + t;
        End;
      End
    Else
      Begin
      { the template replaces the characters of the text it has a place for; the text ends the result }
      For i := 1 to Length(S) Do
        Begin
        If i <= Length(Tpl) Then
          Begin
          t := Tpl[i];
          c := S[i];
          If t = '!' Then
            c := UpCase(c)
          Else
            If Not (IsPlace(t) or (t = '.') or (t = ',')) Then
              c := t;
          Res := Res + c;
          End
        Else
          Break;
        End;
      End;
    End;
  If F.Up Then
    Res := UpperS(Res);
  If F.S > 0 Then
    Res := Copy(Res, 1, F.S);
  Result := Res;
  End;

Function SwapPointComma(Const S: AnsiString): AnsiString;
  Var
    i: Integer;

  Begin
  Result := S;
  For i := 1 to Length(Result) Do
    If Result[i] = '.' Then Result[i] := ','
    Else If Result[i] = ',' Then Result[i] := '.';
  End;

Function TransformNum(N: Double; D0, W0: Integer; Const F: TPicFlags; Const Tpl: AnsiString): AnsiString;
  Var
    Neg: Boolean;
    NDec, IntPos, i, k, p, Left: Integer;
    DigStr, IntStr, DecStr: String;
    Res: AnsiString;
    Pos_: Array of Integer;        { template positions that hold digits }
    Over: Boolean;
    Digits: String;                { integer digits then decimal digits, no point }
    Nd, DotAt, Di, FirstDigit: Integer;
    t: Char;
    Out_: Array of Char;
    HasPoint: Boolean;
    Total: Integer;
    SignDone: Boolean;

  Begin
  Neg := N < 0;
  If Tpl = '' Then
    Begin
    { no template: as ? shows it }
    If F.Z and (N = 0) Then
      Result := StringOfChar(' ', NumDigitsWidth(N, D0))
    Else
      Begin
      Result := NumToText(Abs(N), W0, D0);
      If Neg And Not F.X Then
        Begin
        If F.Paren Then
          Result := NumToText(Abs(N), W0, D0)
        Else
          Result := NumToText(N, W0, D0);
        End;
      End;
    If Neg and F.Paren and Not F.X Then
      Begin
      If Result[1] = ' ' Then
        Result[1] := '('
      Else
        Result := '(' + Result;
      Result := Result + ')';
      End;
    If F.X and Neg Then
      Result := Result + ' DB'
    Else
      If F.C and Not Neg and (N <> 0) Then
        Result := Result + ' CR';
    Exit;
    End;
  { decimals: placeholders after the first point }
  HasPoint := False;
  NDec := 0;
  For i := 1 to Length(Tpl) Do
    Begin
    If Tpl[i] = '.' Then
      HasPoint := True
    Else
      If HasPoint and (Tpl[i] in ['9', '#', '$', '*']) Then
        Inc(NDec);
    End;
  If F.Z and (N = 0) Then
    Begin
    Result := StringOfChar(' ', Length(Tpl));
    Exit;
    End;
  DigStr := FloatToStrF(Abs(RoundHalfUp(N, NDec)), ffFixed, 25, NDec);
  k := Pos('.', DigStr);
  If k > 0 Then
    Begin
    IntStr := Copy(DigStr, 1, k - 1);
    DecStr := Copy(DigStr, k + 1, NDec);
    End
  Else
    Begin
    IntStr := DigStr;
    DecStr := '';
    End;
  { how many integer placeholders are there? }
  IntPos := 0;
  HasPoint := False;
  For i := 1 to Length(Tpl) Do
    Begin
    If Tpl[i] = '.' Then
      HasPoint := True
    Else
      If (Not HasPoint) and (Tpl[i] in ['9', '#', '$', '*']) Then
        Inc(IntPos);
    End;
  If (IntStr = '0') and (IntPos = 0) Then
    IntStr := '';
  Digits := IntStr + DecStr;
  Nd := Length(Digits);
  Total := 0;
  For i := 1 to Length(Tpl) Do
    If Tpl[i] in ['9', '#', '$', '*'] Then
      Inc(Total);
  Over := Nd > Total;
  If (Not Over) and Neg and Not F.X and Not F.Paren Then
    Begin
    { the minus sign needs the blank in front of the leading digit }
    If Nd >= Total Then
      Over := True;
    End;
  If (Not Over) and Neg and F.Paren Then
    If Nd >= Total Then
      Over := True;
  If (IntStr = '0') and (IntPos > 0) Then
    Begin
    { the zero before the point is shown when there is a place for it }
    End;
  SetLength(Out_, Length(Tpl));
  Di := Nd;                                      { digits are used from the right }
  FirstDigit := 0;
  For i := Length(Tpl) downto 1 Do
    Begin
    t := Tpl[i];
    If t in ['9', '#', '$', '*'] Then
      Begin
      If Over Then
        Out_[i - 1] := '*'
      Else
        If Di > 0 Then
          Begin
          Out_[i - 1] := Digits[Di];
          Dec(Di);
          FirstDigit := i;
          End
        Else
          Begin
          If (t = '$') or (t = '*') Then
            Out_[i - 1] := t
          Else
            If F.L Then
              Out_[i - 1] := '0'
            Else
              Out_[i - 1] := ' ';
          End;
      End
    Else
      If t = '.' Then
        Out_[i - 1] := '.'
      Else
        If t = ',' Then
          Begin
          If Over Then
            Out_[i - 1] := '*'
          Else
            If Di > 0 Then
              Out_[i - 1] := ','
            Else
              If F.L Then Out_[i - 1] := '0' Else Out_[i - 1] := ' ';
          End
        Else
          Out_[i - 1] := t;
    End;
  SetLength(Res, Length(Tpl));
  For i := 1 to Length(Tpl) Do
    Res[i] := Out_[i - 1];
  { a single zero in front of the point: dBase shows it when there is a digit place for it }
  If (Not Over) and (IntStr <> '') and (FirstDigit = 0) Then
    Begin
    End;
  If Over Then
    Begin
    Result := Res;
    End
  Else
    Begin
    { the sign: in the blank just before the first digit }
    If Neg and Not F.X Then
      Begin
      p := 0;
      For i := Length(Res) downto 1 Do
        If Res[i] in ['0'..'9'] Then
          p := i;
      { the first digit position from the left that holds a digit }
      p := 0;
      For i := 1 to Length(Res) Do
        If (Res[i] in ['0'..'9']) and (Tpl[i] in ['9', '#', '$', '*', ',']) Then
          Begin
          p := i;
          Break;
          End;
      If p = 0 Then
        p := Length(Res) + 1;
      If F.Paren Then
        Begin
        If Res[1] = ' ' Then Res[1] := '(' Else Res := '(' + Res;
        Res := Res + ')';
        End
      Else
        If p > 1 Then
          Res[p - 1] := '-'
        Else
          Res := '-' + Res;
      End
    Else
      If Neg and F.X Then
        Res := Res + ' DB'
      Else
        If (Not Neg) and F.C Then
          Res := Res + ' CR';
    End;
  If F.B Then
    Begin
    k := Length(Res);
    Res := LTrimS(Res);
    Res := Res + StringOfChar(' ', k - Length(Res));
    End;
  If F.E Then
    Res := SwapPointComma(Res);
  Result := Res;
  Left := 0;
  If Left = 1 Then;
  SignDone := False;
  If SignDone Then;
  End;

Function Transform(Const V: TXVal; Const Pic: AnsiString): AnsiString;
  Var
    F: TPicFlags;
    Tpl, S: AnsiString;

  Begin
  ParsePic(Pic, F, Tpl);
  Case V.Kind Of
    xkChar:
      Result := TransformChar(V.S, F, Tpl);
    xkNum:
      Result := TransformNum(V.N, V.D, V.W, F, Tpl);
    xkStamp:
      Result := ValToText(V);
    xkDate:
      Begin
      If F.E Then
        Begin
        S := XSet.DateFmt;
        XSet.DateFmt := 'DD/MM/YY';
        Result := DateToText(Round(V.N));
        XSet.DateFmt := S;
        End
      Else
        Result := DateToText(Round(V.N));
      End;
    xkLogic:
      Begin
      If (Pos('Y', UpperS(Tpl)) > 0) Then
        Begin
        If V.B Then Result := 'Y' Else Result := 'N';
        End
      Else
        If V.B Then Result := 'T' Else Result := 'F';
      End;
  Else
    Result := 'NIL';
  End;
  End;

End.
