{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit XBTerm;
{$MODE OBJFPC}{$H+}

{ XBTerm - the real terminal under the screen layer: raw keyboard, size, and text written with ANSI sequences.

  Unix: termios and the ANSI sequences every terminal emulator knows.
  Windows: the console API for keys; output as ANSI sequences (Windows 10 and later switch that on here).

  Keys come back as Clipper INKEY() codes: arrows 5 24 19 4, Home 1, End 6, PgUp 18, PgDn 3, Del 7, Ins 22,
  Enter 13, Esc 27, Backspace 8, Tab 9, Shift-Tab 271, F1 28, F2..F10 -1..-9, other keys their character code. }

Interface

Function TermIsTty: Boolean;                 { stdout and stdin are a terminal }
Procedure TermOpen;                          { raw keyboard, cursor and colours under our control }
Procedure TermClose;                         { everything back as it was }
Procedure TermSize(Var Rows, Cols: Integer);
Procedure TermWrite(Const S: AnsiString);    { raw bytes to the terminal }
Function TermKey(WaitMs: Integer): Integer;  { a key, 0 if none came in WaitMs (-1: wait for ever) }
{ The mouse, when asked for: a left click comes back from TermKey as MouseBase + row * 256 + column (0 based),
  the wheel as MouseWheelUp / MouseWheelDown. }
Const
  MouseBase = 100000;
  MouseWheelUp = 99001;
  MouseWheelDown = 99002;
Procedure TermMouse(On: Boolean);

Implementation

Uses SysUtils
{$IFDEF UNIX}, BaseUnix, Termio{$ENDIF}
{$IFDEF WINDOWS}, Windows{$ENDIF};

Var
  Opened: Boolean;
  MouseOn: Boolean;
{$IFDEF UNIX}
  OldTio: Termios;
  Pending: AnsiString;                       { bytes read but not used yet }
{$ENDIF}
{$IFDEF WINDOWS}
  HIn, HOut: THandle;
  OldInMode, OldOutMode: DWORD;
  KeyQueue: Array[0..63] of Integer;
  QHead, QTail: Integer;
  LeftDown: Boolean;
{$ENDIF}

{ ---------------- Unix ---------------- }
{$IFDEF UNIX}

Function TermIsTty: Boolean;
  Begin
  Result := (IsATTY(0) = 1) and (IsATTY(1) = 1);
  End;

Procedure TermSize(Var Rows, Cols: Integer);
  Var
    WS: TWinSize;

  Begin
  Rows := 25;
  Cols := 80;
  If fpIoctl(1, TIOCGWINSZ, @WS) = 0 Then
    If (WS.ws_row > 0) and (WS.ws_col > 0) Then
      Begin
      Rows := WS.ws_row;
      Cols := WS.ws_col;
      End;
  End;

Procedure TermOpen;
  Var
    T: Termios;

  Begin
  If Opened Then
    Exit;
  TCGetAttr(0, OldTio);
  T := OldTio;
  CFMakeRaw(T);
  T.c_cc[VMIN] := 0;
  T.c_cc[VTIME] := 0;
  TCSetAttr(0, TCSANOW, T);
  Opened := True;
  End;

Procedure TermWrite(Const S: AnsiString);
  Var
    p, n: Integer;

  Begin
  p := 1;
  While p <= Length(S) Do
    Begin
    n := fpWrite(1, S[p], Length(S) - p + 1);
    If n <= 0 Then
      Break;
    Inc(p, n);
    End;
  End;

Procedure TermClose;
  Begin
  If Not Opened Then
    Exit;
  If MouseOn Then
    TermMouse(False);
  TCSetAttr(0, TCSANOW, OldTio);
  Opened := False;
  End;

{ one byte from the keyboard, -1 when none is waiting }
Function RawByte: Integer;
  Var
    c: Byte;

  Begin
  If Pending <> '' Then
    Begin
    Result := Ord(Pending[1]);
    Delete(Pending, 1, 1);
    Exit;
    End;
  If fpRead(0, c, 1) = 1 Then
    Result := c
  Else
    Result := -1;
  End;

Function ByteWait(Ms: Integer): Integer;
  Var
    T: Integer;

  Begin
  T := 0;
  Repeat
    Result := RawByte;
    If Result >= 0 Then
      Exit;
    If (Ms >= 0) and (T >= Ms) Then
      Exit;
    Sleep(5);
    Inc(T, 5);
  Until False;
  End;

Procedure TermMouse(On: Boolean);
  Begin
  If On = MouseOn Then
    Exit;
  MouseOn := On;
  If On Then
    TermWrite(#27'[?1000h'#27'[?1006h')
  Else
    TermWrite(#27'[?1006l'#27'[?1000l');
  End;

Function TermKey(WaitMs: Integer): Integer;
  Var
    c, d, n, b, x, y, f: Integer;

  Begin
  Result := 0;
  c := ByteWait(WaitMs);
  If c < 0 Then
    Exit;
  If c = 127 Then
    Begin
    Result := 8;
    Exit;
    End;
  If c <> 27 Then
    Begin
    Result := c;
    Exit;
    End;
  d := ByteWait(40);                         { ESC alone, or the start of a sequence }
  If d < 0 Then
    Begin
    Result := 27;
    Exit;
    End;
  If d = Ord('[') Then
    Begin
    n := 0;
    Repeat
      c := ByteWait(40);
      If c < 0 Then
        Begin
        Result := 27;
        Exit;
        End;
      If (c >= Ord('0')) and (c <= Ord('9')) Then
        n := n * 10 + c - 48
      Else
        Break;
    Until False;
    If Chr(c) = '<' Then                     { SGR mouse: ESC [ < button ; column ; row M (press) or m (release) }
      Begin
      b := 0; x := 0; y := 0; f := 0;
      Repeat
        c := ByteWait(40);
        If (c >= Ord('0')) and (c <= Ord('9')) Then
          Case f Of
            0: b := b * 10 + c - 48;
            1: x := x * 10 + c - 48;
            2: y := y * 10 + c - 48;
          End
        Else If c = Ord(';') Then
          Inc(f)
        Else
          Break;
      Until False;
      If (c = Ord('M')) and (b = 0) and (x > 0) and (y > 0) Then
        Result := MouseBase + (y - 1) * 256 + (x - 1)
      Else If (c = Ord('M')) and (b = 64) Then
        Result := MouseWheelUp
      Else If (c = Ord('M')) and (b = 65) Then
        Result := MouseWheelDown
      Else
        Result := TermKey(WaitMs);           { a release, a drag, another button: not ours }
      Exit;
      End;
    Case Chr(c) Of
      'A': Result := 5;
      'B': Result := 24;
      'C': Result := 4;
      'D': Result := 19;
      'H': Result := 1;
      'F': Result := 6;
      'Z': Result := 271;
      '~':
        Case n Of
          1, 7: Result := 1;
          2: Result := 22;
          3: Result := 7;
          4, 8: Result := 6;
          5: Result := 18;
          6: Result := 3;
          11: Result := 28;
          12: Result := -1;
          13: Result := -2;
          14: Result := -3;
          15: Result := -4;
          17: Result := -5;
          18: Result := -6;
          19: Result := -7;
          20: Result := -8;
          21: Result := -9;
        End;
    End;
    Exit;
    End;
  If d = Ord('O') Then
    Begin
    c := ByteWait(40);
    Case Chr(c) Of
      'P': Result := 28;
      'Q': Result := -1;
      'R': Result := -2;
      'S': Result := -3;
      'H': Result := 1;
      'F': Result := 6;
    End;
    Exit;
    End;
  Pending := Chr(d) + Pending;               { Alt+key: give Esc now, the key next }
  Result := 27;
  End;

{$ENDIF}

{ ---------------- Windows ---------------- }
{$IFDEF WINDOWS}

Function TermIsTty: Boolean;
  Var
    M: DWORD;

  Begin
  Result := GetConsoleMode(GetStdHandle(STD_INPUT_HANDLE), M) and GetConsoleMode(GetStdHandle(STD_OUTPUT_HANDLE), M);
  End;

Procedure TermSize(Var Rows, Cols: Integer);
  Var
    Info: TConsoleScreenBufferInfo;

  Begin
  Rows := 25;
  Cols := 80;
  If GetConsoleScreenBufferInfo(HOut, Info) Then
    Begin
    Rows := Info.srWindow.Bottom - Info.srWindow.Top + 1;
    Cols := Info.srWindow.Right - Info.srWindow.Left + 1;
    End;
  End;

Procedure TermOpen;
  Begin
  If Opened Then
    Exit;
  HIn := GetStdHandle(STD_INPUT_HANDLE);
  HOut := GetStdHandle(STD_OUTPUT_HANDLE);
  GetConsoleMode(HIn, OldInMode);
  GetConsoleMode(HOut, OldOutMode);
  SetConsoleMode(HIn, 0);
  SetConsoleMode(HOut, OldOutMode or 4 or 1);      { ENABLE_VIRTUAL_TERMINAL_PROCESSING, ENABLE_PROCESSED_OUTPUT }
  Opened := True;
  End;

Procedure TermMouse(On: Boolean);
  Begin
  MouseOn := On;
  If Opened Then
    If On Then
      SetConsoleMode(HIn, $90)                    { ENABLE_MOUSE_INPUT or ENABLE_EXTENDED_FLAGS }
    Else
      SetConsoleMode(HIn, 0);
  End;

Procedure TermClose;
  Begin
  If Not Opened Then
    Exit;
  SetConsoleMode(HIn, OldInMode);
  SetConsoleMode(HOut, OldOutMode);
  Opened := False;
  End;

Procedure TermWrite(Const S: AnsiString);
  Var
    n: DWORD;

  Begin
  If S <> '' Then
    WriteFile(HOut, S[1], Length(S), n, Nil);
  End;

Procedure Enqueue(K: Integer);
  Begin
  KeyQueue[QTail] := K;
  QTail := (QTail + 1) mod 64;
  End;

Procedure Pump;
  Var
    N, Got: DWORD;
    R: TInputRecord;
    K: Integer;
    Info: TConsoleScreenBufferInfo;

  Begin
  If Not GetNumberOfConsoleInputEvents(HIn, N) Then
    Exit;
  While N > 0 Do
    Begin
    ReadConsoleInput(HIn, R, 1, Got);
    Dec(N);
    If (R.EventType = KEY_EVENT) and R.Event.KeyEvent.bKeyDown Then
      Begin
      K := 0;
      Case R.Event.KeyEvent.wVirtualKeyCode Of
        VK_UP: K := 5;
        VK_DOWN: K := 24;
        VK_LEFT: K := 19;
        VK_RIGHT: K := 4;
        VK_HOME: K := 1;
        VK_END: K := 6;
        VK_PRIOR: K := 18;
        VK_NEXT: K := 3;
        VK_DELETE: K := 7;
        VK_INSERT: K := 22;
        VK_F1: K := 28;
        VK_F2..VK_F10: K := -(R.Event.KeyEvent.wVirtualKeyCode - VK_F2 + 1);
        VK_TAB: If (R.Event.KeyEvent.dwControlKeyState and SHIFT_PRESSED) <> 0 Then K := 271 Else K := 9;
        VK_SHIFT, VK_CONTROL, VK_MENU, VK_CAPITAL: K := 0;
      Else
        K := Ord(R.Event.KeyEvent.AsciiChar);
      End;
      If K <> 0 Then
        Enqueue(K);
      End
    Else If (R.EventType = 2) and MouseOn Then
      Begin
      If (R.Event.MouseEvent.dwEventFlags and 4) <> 0 Then                    { MOUSE_WHEELED }
        Begin
        If SmallInt(R.Event.MouseEvent.dwButtonState shr 16) > 0 Then
          Enqueue(MouseWheelUp)
        Else
          Enqueue(MouseWheelDown);
        End
      Else If R.Event.MouseEvent.dwEventFlags = 0 Then
        Begin
        If ((R.Event.MouseEvent.dwButtonState and 1) <> 0) and Not LeftDown Then
          Begin
          GetConsoleScreenBufferInfo(HOut, Info);
          Enqueue(MouseBase + (R.Event.MouseEvent.dwMousePosition.Y - Info.srWindow.Top) * 256 +
            (R.Event.MouseEvent.dwMousePosition.X - Info.srWindow.Left));
          End;
        LeftDown := (R.Event.MouseEvent.dwButtonState and 1) <> 0;
        End;
      End;
    End;
  End;

Function TermKey(WaitMs: Integer): Integer;
  Var
    T: Integer;

  Begin
  T := 0;
  Repeat
    Pump;
    If QHead <> QTail Then
      Begin
      Result := KeyQueue[QHead];
      QHead := (QHead + 1) mod 64;
      Exit;
      End;
    If (WaitMs >= 0) and (T >= WaitMs) Then
      Begin
      Result := 0;
      Exit;
      End;
    Sleep(5);
    Inc(T, 5);
  Until False;
  End;

{$ENDIF}

End.
