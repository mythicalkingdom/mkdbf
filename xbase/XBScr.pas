{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit XBScr;
{$MODE OBJFPC}{$H+}

{ XBScr - the text screen of the xBase interpreter: a grid of character cells with colours, a cursor, a keyboard
  buffer (KEYBOARD), and the terminal behind it.

  The grid is the truth.  On a real terminal it is drawn on it (rows that changed, ANSI sequences); without one
  (a pipe, the tests) the grid just stays in memory and Dump gives its text, so a program that uses @ SAY and
  READ can be run and checked with keys fed by KEYBOARD.

  Colours are the Clipper strings "W+/B,N/W,..." : standard, enhanced, border, background, unselected.  A colour
  in a cell is one byte, foreground in the low four bits and background in the high four, as on the PC screen. }

Interface

Uses SysUtils;

Type
  EScrKeysEnd = Class(Exception);       { a test run: the fed keys are used up and the program wants another }

  TXScreen = Class
    Rows, Cols: Integer;
    Row, Col: Integer;               { the cursor, 0 based }
    Chars: Array of AnsiString;      { one string per row, Cols bytes }
    Attrs: Array of Array of Byte;
    Dirty: Array of Boolean;
    Colors: Array[0..4] of Byte;     { standard, enhanced, border, background, unselected }
    ColorText: String;
    Real: Boolean;
    CursorOn: Boolean;
    Keys: Array of Integer;          { the typeahead: KEYBOARD puts keys here }
    LastKey: Integer;
    StopWhenEmpty: Boolean;          { raise EScrKeysEnd instead of answering Esc when no key is left (without a terminal) }
    KeyHook: Function(K: Integer): Boolean Of Object;      { SETKEY handlers: True when the key was used up }
    Constructor Create(AReal: Boolean);
    Destructor Destroy; Override;
    Procedure SetColor(Const S: String);
    Function Standard: Byte;
    Function Enhanced: Byte;
    Procedure Clear(Attr: Byte);
    Procedure Put(R, C: Integer; Const S: AnsiString; Attr: Byte);      { no cursor movement }
    Procedure Write(Const S: AnsiString);                               { at the cursor, standard colour, scrolls }
    Procedure NewLine;
    Procedure GoTo_(R, C: Integer);
    Procedure Scroll(R1, C1, R2, C2, N: Integer);
    Function Save(R1, C1, R2, C2: Integer): AnsiString;
    Procedure Restore(R1, C1, R2, C2: Integer; Const Data: AnsiString);
    Procedure Flush;                                                    { draw what changed }
    Procedure Mouse(On: Boolean);       { ask the terminal for clicks and the wheel (keys above 99000) }
    Procedure PutKeys(Const S: AnsiString);
    Procedure PutKey(K: Integer);
    Function Key(WaitMs: Integer): Integer;
    Function KeyRaw(WaitMs: Integer): Integer;                            { 0 when none; -1 waits for ever }
    Function Dump: AnsiString;                                          { the rows as text, trailing blanks and empty rows cut }
    Procedure Close;
    Private
    Opened: Boolean;
    Procedure DrawRow(R: Integer; Var Buf: AnsiString);
    End;

Function ParseColor(Const S: String; Const Def: Byte): Byte;     { "W+/B" }
Function Cp437ToAscii(Const S: AnsiString): AnsiString;          { box and block characters as + - | = # for text output }
Function Cp437ToUtf8(C: Char): AnsiString;

Implementation

Uses XBTerm;

{ the PC line drawing characters (CP437 179..223) }
Const
  Utf8Box: Array[176..223] of String = (
    #$E2#$96#$91, #$E2#$96#$92, #$E2#$96#$93, #$E2#$94#$82, #$E2#$94#$A4, #$E2#$95#$A1, #$E2#$95#$A2, #$E2#$95#$96,
    #$E2#$95#$95, #$E2#$95#$A3, #$E2#$95#$91, #$E2#$95#$97, #$E2#$95#$9D, #$E2#$95#$9C, #$E2#$95#$9B, #$E2#$94#$90,
    #$E2#$94#$94, #$E2#$94#$B4, #$E2#$94#$AC, #$E2#$94#$9C, #$E2#$94#$80, #$E2#$94#$BC, #$E2#$95#$9E, #$E2#$95#$9F,
    #$E2#$95#$9A, #$E2#$95#$94, #$E2#$95#$A9, #$E2#$95#$A6, #$E2#$95#$A0, #$E2#$95#$90, #$E2#$95#$AC, #$E2#$95#$A7,
    #$E2#$95#$A8, #$E2#$95#$A4, #$E2#$95#$A5, #$E2#$95#$99, #$E2#$95#$98, #$E2#$95#$92, #$E2#$95#$93, #$E2#$95#$AB,
    #$E2#$95#$AA, #$E2#$94#$98, #$E2#$94#$8C, #$E2#$96#$88, #$E2#$96#$84, #$E2#$96#$8C, #$E2#$96#$90, #$E2#$96#$80);

Function Cp437ToUtf8(C: Char): AnsiString;
  Begin
  If (Ord(C) >= 176) and (Ord(C) <= 223) Then
    Result := Utf8Box[Ord(C)]
  Else
    If Ord(C) >= 128 Then
      Result := '?'
    Else
      Result := C;
  End;

Function Cp437ToAscii(Const S: AnsiString): AnsiString;
  Var
    i: Integer;

  Begin
  Result := S;
  For i := 1 to Length(Result) Do
    Case Ord(Result[i]) Of
      176: Result[i] := '.';
      177: Result[i] := ':';
      178, 219: Result[i] := '#';
      179, 186: Result[i] := '|';
      196: Result[i] := '-';
      205: Result[i] := '=';
      180..185, 187..195, 197..204, 206..218: Result[i] := '+';
      220..223: Result[i] := '#';
    End;
  End;

Const
  AnsiFg: Array[0..7] of Integer = (0, 4, 2, 6, 1, 5, 3, 7);       { IBM colour number to ANSI }

{ one colour pair like W+/B ; a missing half keeps Def's }
Function ParseColor(Const S: String; Const Def: Byte): Byte;
  Var
    F, B: Integer;
    Part, T: String;
    p: Integer;

  Function One(Const N: String; Var Bright: Boolean): Integer;
    Var
      U: String;

    Begin
    U := UpperCase(Trim(N));
    Bright := False;
    If (U <> '') and (U[Length(U)] in ['+', '*']) Then
      Begin
      Bright := U[Length(U)] = '+';
      U := Copy(U, 1, Length(U) - 1);
      End;
    If U = 'N' Then Result := 0
    Else If U = 'B' Then Result := 1
    Else If U = 'G' Then Result := 2
    Else If U = 'BG' Then Result := 3
    Else If U = 'R' Then Result := 4
    Else If U = 'RB' Then Result := 5
    Else If U = 'GR' Then Result := 6
    Else If U = 'W' Then Result := 7
    Else If U = 'U' Then Result := 1
    Else If U = 'I' Then Result := 7
    Else If (U <> '') and (U[1] in ['0'..'9']) Then Result := StrToIntDef(U, 0) and 7
    Else Result := -1;
    End;

  Var
    BrF, BrB: Boolean;

  Begin
  F := Def and 15;
  B := (Def shr 4) and 7;
  Part := Trim(S);
  If Part = '' Then
    Begin
    Result := Def;
    Exit;
    End;
  p := Pos('/', Part);
  If p = 0 Then
    Begin
    T := Part;
    Part := '';
    End
  Else
    Begin
    T := Copy(Part, 1, p - 1);
    Part := Copy(Part, p + 1, 20);
    End;
  If T <> '' Then
    Begin
    F := One(T, BrF);
    If F < 0 Then
      F := Def and 15
    Else
      If BrF Then
        F := F or 8;
    End;
  If Part <> '' Then
    Begin
    B := One(Part, BrB);
    If B < 0 Then
      B := (Def shr 4) and 7;
    End;
  Result := Byte(F or (B shl 4));
  End;

Constructor TXScreen.Create(AReal: Boolean);
  Var
    r: Integer;

  Begin
  Inherited Create;
  Real := AReal;
  Rows := 25;
  Cols := 80;
  If Real Then
    Begin
    TermOpen;
    TermSize(Rows, Cols);
    Opened := True;
    End;
  SetLength(Chars, Rows);
  SetLength(Attrs, Rows);
  SetLength(Dirty, Rows);
  SetColor('W/N,N/W,N,N,N/W');
  For r := 0 to Rows - 1 Do
    Begin
    SetLength(Attrs[r], Cols);
    End;
  Clear(Standard);
  CursorOn := True;
  End;

Destructor TXScreen.Destroy;
  Begin
  Close;
  Inherited Destroy;
  End;

Procedure TXScreen.Close;
  Begin
  If Real and Opened Then
    Begin
    Flush;
    TermWrite(#27'[0m'#27'[?25h'#27'[' + IntToStr(Rows) + ';1H'#13#10);
    TermClose;
    Opened := False;
    End;
  End;

Procedure TXScreen.SetColor(Const S: String);
  Var
    Parts: Array[0..4] of String;
    n, p, i: Integer;
    T: String;

  Begin
  For i := 0 to 4 Do
    Parts[i] := '';
  T := S;
  n := 0;
  While (n < 5) Do
    Begin
    p := Pos(',', T);
    If p = 0 Then
      Begin
      Parts[n] := T;
      Break;
      End;
    Parts[n] := Copy(T, 1, p - 1);
    T := Copy(T, p + 1, 200);
    Inc(n);
    End;
  Colors[0] := ParseColor(Parts[0], Colors[0]);
  Colors[1] := ParseColor(Parts[1], Colors[1]);
  Colors[2] := ParseColor(Parts[2], Colors[2]);
  Colors[3] := ParseColor(Parts[3], Colors[3]);
  If Parts[4] <> '' Then
    Colors[4] := ParseColor(Parts[4], Colors[4])
  Else
    Colors[4] := Colors[1];
  ColorText := S;
  End;

Function TXScreen.Standard: Byte;
  Begin
  Result := Colors[0];
  End;

Function TXScreen.Enhanced: Byte;
  Begin
  Result := Colors[1];
  End;

Procedure TXScreen.Clear(Attr: Byte);
  Var
    r, c: Integer;

  Begin
  For r := 0 to Rows - 1 Do
    Begin
    Chars[r] := StringOfChar(' ', Cols);
    For c := 0 to Cols - 1 Do
      Attrs[r][c] := Attr;
    Dirty[r] := True;
    End;
  Row := 0;
  Col := 0;
  End;

Procedure TXScreen.Put(R, C: Integer; Const S: AnsiString; Attr: Byte);
  Var
    i: Integer;

  Begin
  If (R < 0) or (R >= Rows) Then
    Exit;
  For i := 1 to Length(S) Do
    If (C + i - 1 >= 0) and (C + i - 1 < Cols) Then
      Begin
      Chars[R][C + i] := S[i];
      Attrs[R][C + i - 1] := Attr;
      Dirty[R] := True;
      End;
  End;

Procedure TXScreen.Scroll(R1, C1, R2, C2, N: Integer);
  Var
    r, c: Integer;
    Src: Integer;

  Begin
  If R1 < 0 Then R1 := 0;
  If C1 < 0 Then C1 := 0;
  If R2 >= Rows Then R2 := Rows - 1;
  If C2 >= Cols Then C2 := Cols - 1;
  If N = 0 Then
    Exit;
  If N > 0 Then
    Begin
    For r := R1 to R2 Do
      Begin
      Src := r + N;
      For c := C1 to C2 Do
        If Src <= R2 Then
          Begin
          Chars[r][c + 1] := Chars[Src][c + 1];
          Attrs[r][c] := Attrs[Src][c];
          End
        Else
          Begin
          Chars[r][c + 1] := ' ';
          Attrs[r][c] := Standard;
          End;
      Dirty[r] := True;
      End;
    End
  Else
    For r := R2 downto R1 Do
      Begin
      Src := r + N;
      For c := C1 to C2 Do
        If Src >= R1 Then
          Begin
          Chars[r][c + 1] := Chars[Src][c + 1];
          Attrs[r][c] := Attrs[Src][c];
          End
        Else
          Begin
          Chars[r][c + 1] := ' ';
          Attrs[r][c] := Standard;
          End;
      Dirty[r] := True;
      End;
  End;

Procedure TXScreen.GoTo_(R, C: Integer);
  Begin
  If R < 0 Then R := 0;
  If R >= Rows Then R := Rows - 1;
  If C < 0 Then C := 0;
  If C >= Cols Then C := Cols - 1;
  Row := R;
  Col := C;
  End;

Procedure TXScreen.NewLine;
  Begin
  Col := 0;
  If Row >= Rows - 1 Then
    Scroll(0, 0, Rows - 1, Cols - 1, 1)
  Else
    Inc(Row);
  End;

Procedure TXScreen.Write(Const S: AnsiString);
  Var
    i: Integer;

  Begin
  For i := 1 to Length(S) Do
    Case S[i] Of
      #10: NewLine;
      #13: Col := 0;
      #7: ;
      #8: If Col > 0 Then Dec(Col);
    Else
      Begin
      If Col >= Cols Then
        NewLine;
      Put(Row, Col, S[i], Standard);
      Inc(Col);
      End;
    End;
  End;

{ the cells of a rectangle as a string: char, attribute, char, attribute ... row by row }
Function TXScreen.Save(R1, C1, R2, C2: Integer): AnsiString;
  Var
    r, c: Integer;

  Begin
  Result := '';
  If R1 < 0 Then R1 := 0;
  If C1 < 0 Then C1 := 0;
  If R2 >= Rows Then R2 := Rows - 1;
  If C2 >= Cols Then C2 := Cols - 1;
  For r := R1 to R2 Do
    For c := C1 to C2 Do
      Result := Result + Chars[r][c + 1] + Chr(Attrs[r][c]);
  End;

Procedure TXScreen.Restore(R1, C1, R2, C2: Integer; Const Data: AnsiString);
  Var
    r, c, p: Integer;

  Begin
  If R1 < 0 Then R1 := 0;
  If C1 < 0 Then C1 := 0;
  If R2 >= Rows Then R2 := Rows - 1;
  If C2 >= Cols Then C2 := Cols - 1;
  p := 1;
  For r := R1 to R2 Do
    For c := C1 to C2 Do
      Begin
      If p + 1 > Length(Data) Then
        Exit;
      Chars[r][c + 1] := Data[p];
      Attrs[r][c] := Ord(Data[p + 1]);
      Dirty[r] := True;
      Inc(p, 2);
      End;
  End;

Procedure TXScreen.DrawRow(R: Integer; Var Buf: AnsiString);
  Var
    c, A, LastA: Integer;
    Fg, Bg: Integer;

  Begin
  Buf := Buf + #27'[' + IntToStr(R + 1) + ';1H';
  LastA := -1;
  For c := 0 to Cols - 1 Do
    Begin
    A := Attrs[R][c];
    If A <> LastA Then
      Begin
      Fg := AnsiFg[A and 7];
      Bg := AnsiFg[(A shr 4) and 7];
      If (A and 8) <> 0 Then
        Buf := Buf + #27'[0;' + IntToStr(90 + Fg) + ';' + IntToStr(40 + Bg) + 'm'
      Else
        Buf := Buf + #27'[0;' + IntToStr(30 + Fg) + ';' + IntToStr(40 + Bg) + 'm';
      LastA := A;
      End;
    If Ord(Chars[R][c + 1]) >= 128 Then
      Buf := Buf + Cp437ToUtf8(Chars[R][c + 1])
    Else
      Buf := Buf + Chars[R][c + 1];
    End;
  Dirty[R] := False;
  End;

Procedure TXScreen.Flush;
  Var
    r: Integer;
    Buf: AnsiString;

  Begin
  If Not Real Then
    Exit;
  Buf := #27'[?25l';
  For r := 0 to Rows - 1 Do
    If Dirty[r] Then
      DrawRow(r, Buf);
  Buf := Buf + #27'[0m' + #27'[' + IntToStr(Row + 1) + ';' + IntToStr(Col + 1) + 'H';
  If CursorOn Then
    Buf := Buf + #27'[?25h';
  TermWrite(Buf);
  End;

Procedure TXScreen.Mouse(On: Boolean);
  Begin
  If Real Then
    TermMouse(On);
  End;

Procedure TXScreen.PutKey(K: Integer);
  Begin
  SetLength(Keys, Length(Keys) + 1);
  Keys[High(Keys)] := K;
  End;

Procedure TXScreen.PutKeys(Const S: AnsiString);
  Var
    i: Integer;

  Begin
  For i := 1 to Length(S) Do
    PutKey(Ord(S[i]));
  End;

Function TXScreen.Key(WaitMs: Integer): Integer;
  Begin
  Result := KeyRaw(WaitMs);
  While (Result <> 0) and Assigned(KeyHook) and KeyHook(Result) Do
    Result := KeyRaw(WaitMs);
  End;

Function TXScreen.KeyRaw(WaitMs: Integer): Integer;
  Var
    i: Integer;

  Begin
  Result := 0;
  If Length(Keys) > 0 Then
    Begin
    Result := Keys[0];
    For i := 1 to High(Keys) Do
      Keys[i - 1] := Keys[i];
    SetLength(Keys, Length(Keys) - 1);
    LastKey := Result;
    Exit;
    End;
  If Real Then
    Begin
    Flush;
    Result := TermKey(WaitMs);
    End;
  { without a terminal there is nobody to press a key: INKEY(0) with nothing typed ahead gives Esc, so a
    program waiting for a key ends instead of hanging }
  If (Result = 0) and Not Real and (WaitMs < 0) Then
    Begin
    If StopWhenEmpty Then
      Raise EScrKeysEnd.Create('keys used up');
    Result := 27;
    End;
  If Result <> 0 Then
    LastKey := Result;
  End;

Function TXScreen.Dump: AnsiString;
  Var
    r, Last: Integer;
    L: AnsiString;

  Begin
  Result := '';
  Last := -1;
  For r := 0 to Rows - 1 Do
    If TrimRight(Chars[r]) <> '' Then
      Last := r;
  For r := 0 to Last Do
    Begin
    L := Cp437ToAscii(TrimRight(Chars[r]));
    Result := Result + L + LineEnding;
    End;
  End;

End.
