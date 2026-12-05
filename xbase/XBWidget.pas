{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit XBWidget;
{$MODE OBJFPC}{$H+}

{ XBWidget - the small pieces the text-mode browser is built from, on top of the screen of XBScr: boxes, a message,
  a pick list and a one-line editor.  They take the screen as a parameter and know nothing of tables. }

Interface

Uses Classes, XBScr;

Var
  { colours: background * 16 + foreground, as on the PC screen; SetScheme changes them all }
  AttrBody: Byte = $1F;          { white on blue }
  AttrHead: Byte = $1E;          { yellow on blue }
  AttrSel: Byte = $30;           { black on cyan }
  AttrEdit: Byte = $70;          { black on grey }
  AttrBar: Byte = $07;           { grey on black }
  AttrHot: Byte = $70;           { black on grey: the hotkey bar }
  AttrHotKey: Byte = $74;        { the letter of a hotkey: red on grey }
  AttrBox: Byte = $1F;
  AttrDim: Byte = $19;           { light blue on blue }
  AttrWarn: Byte = $4F;          { white on red }

Const
  SchemeCount = 4;
  SchemeNames: Array[0..SchemeCount - 1] of String = ('Blue (the usual)', 'Black and white', 'Green on black', 'Light');
  MouseWheelUp = 99001;
  MouseWheelDown = 99002;

  KUp = 5; KDown = 24; KLeft = 19; KRight = 4; KHome = 1; KEnd = 6; KPgUp = 18; KPgDn = 3;
  KDel = 7; KIns = 22; KEnter = 13; KEsc = 27; KBack = 8; KTab = 9; KShiftTab = 271;
  KF1 = 28; KF2 = -1; KF3 = -2; KF4 = -3; KF5 = -4; KF6 = -5; KF7 = -6; KF8 = -7; KF9 = -8; KF10 = -9;

Procedure SetScheme(N: Integer);
{ a left click comes back from Scr.Key as a code above 100000: this unpicks it }
Function IsClick(K: Integer; Var R, C: Integer): Boolean;
{ the key behind the hotkey item at column C of a HotBar (F-keys, Esc, Enter, Ctrl-W, ^O), 0 when none }
Function HotBarKey(Scr: TXScreen; Const Items: Array of String; C: Integer): Integer;

Procedure PutPad(Scr: TXScreen; R, C, W: Integer; Const S: String; Attr: Byte);   { S cut or padded to W }
Procedure PutPadLeft(Scr: TXScreen; R, C, W: Integer; Const S: String; Attr: Byte);
Procedure BoxDraw(Scr: TXScreen; R1, C1, R2, C2: Integer; Attr: Byte; Const Title: String);
Procedure HotBar(Scr: TXScreen; R: Integer; Const Items: Array of String);       { 'F2 Form' : the key in red }
Procedure Notice(Scr: TXScreen; Const Msg: String; Warn: Boolean);               { a box, any key }
Function Ask(Scr: TXScreen; Const Msg: String): Boolean;                         { Y or N }
{ pick one of Items; Start is the first highlighted; -1 when Esc.  Typing letters jumps to a matching item. }
Function PickList(Scr: TXScreen; Const Title: String; Items: TStringList; Start: Integer): Integer;
{ edit Text on one line at R, C, W wide.  First is the key that started it (0 when Enter did).  True when
  accepted, False when Esc.  Key is the key that ended it (Enter, Up, Down, Tab ...). }
Function LineEdit(Scr: TXScreen; R, C, W: Integer; Var Text: String; First: Integer; Var EndKey: Integer): Boolean;

{ a small box with a question and a line to type the answer in; False when Esc }
Function Prompt(Scr: TXScreen; Const Title, Question: String; Var Text: String; W: Integer): Boolean;
{ a text of several lines: arrows, Enter, Backspace, Del, PgUp/PgDn, Home/End; F10 or Ctrl-W keeps it, Esc leaves it.
  True when the text was kept and is different. Lines end with CR LF. }
Function MemoEdit(Scr: TXScreen; Const Title: String; Var Text: String): Boolean;

{ read a text a screen at a time: arrows, PgUp/PgDn, Home/End; Esc closes }
Procedure TextView(Scr: TXScreen; Const Title: String; Lines: TStringList);

Implementation

Uses SysUtils;

Procedure SetScheme(N: Integer);
  Begin
  Case N Of
    1: Begin AttrBody := $07; AttrHead := $0F; AttrSel := $70; AttrEdit := $70; AttrBar := $70; AttrHot := $70;
         AttrHotKey := $78; AttrBox := $07; AttrDim := $08; AttrWarn := $0F; End;
    2: Begin AttrBody := $02; AttrHead := $0E; AttrSel := $20; AttrEdit := $20; AttrBar := $07; AttrHot := $20;
         AttrHotKey := $2E; AttrBox := $0A; AttrDim := $08; AttrWarn := $4F; End;
    3: Begin AttrBody := $70; AttrHead := $71; AttrSel := $1F; AttrEdit := $F0; AttrBar := $1F; AttrHot := $30;
         AttrHotKey := $34; AttrBox := $70; AttrDim := $78; AttrWarn := $4F; End;
  Else
    AttrBody := $1F; AttrHead := $1E; AttrSel := $30; AttrEdit := $70; AttrBar := $07; AttrHot := $70;
    AttrHotKey := $74; AttrBox := $1F; AttrDim := $19; AttrWarn := $4F;
  End;
  End;

Function IsClick(K: Integer; Var R, C: Integer): Boolean;
  Begin
  Result := (K >= 100000) and (K < 100000 + 256 * 256);
  If Result Then
    Begin
    R := (K - 100000) div 256;
    C := (K - 100000) mod 256;
    End;
  End;

Function HotBarKey(Scr: TXScreen; Const Items: Array of String; C: Integer): Integer;
  Var
    i, c0, p, w: Integer;
    K: String;

  Begin
  Result := 0;
  c0 := 1;
  For i := 0 to High(Items) Do
    Begin
    p := Pos(' ', Items[i]);
    If p = 0 Then p := Length(Items[i]) + 1;
    K := Copy(Items[i], 1, p - 1);
    w := Length(Items[i]) + 2;
    If c0 + Length(Items[i]) + 1 > Scr.Cols Then Break;
    If (C >= c0 - 1) and (C < c0 + w - 1) Then
      Begin
      If (Length(K) >= 2) and (K[1] = 'F') and (StrToIntDef(Copy(K, 2, 3), 0) > 0) Then
        Begin
        If K = 'F1' Then Result := 28 Else Result := -(StrToInt(Copy(K, 2, 3)) - 1);
        End
      Else If K = 'Esc' Then Result := 27
      Else If K = 'Enter' Then Result := 13
      Else If K = 'Ctrl-W' Then Result := 23
      Else If (K = '^O') or (K = '^O/F10') Then Result := 15;
      Exit;
      End;
    Inc(c0, w);
    End;
  End;

Procedure PutPad(Scr: TXScreen; R, C, W: Integer; Const S: String; Attr: Byte);
  Begin
  If Length(S) >= W Then
    Scr.Put(R, C, Copy(S, 1, W), Attr)
  Else
    Scr.Put(R, C, S + StringOfChar(' ', W - Length(S)), Attr);
  End;

Procedure PutPadLeft(Scr: TXScreen; R, C, W: Integer; Const S: String; Attr: Byte);
  Begin
  If Length(S) >= W Then
    Scr.Put(R, C, Copy(S, Length(S) - W + 1, W), Attr)
  Else
    Scr.Put(R, C, StringOfChar(' ', W - Length(S)) + S, Attr);
  End;

Procedure BoxDraw(Scr: TXScreen; R1, C1, R2, C2: Integer; Attr: Byte; Const Title: String);
  Var
    r: Integer;
    T: String;

  Begin
  Scr.Put(R1, C1, #218 + StringOfChar(#196, C2 - C1 - 1) + #191, Attr);
  For r := R1 + 1 to R2 - 1 Do
    Scr.Put(r, C1, #179 + StringOfChar(' ', C2 - C1 - 1) + #179, Attr);
  Scr.Put(R2, C1, #192 + StringOfChar(#196, C2 - C1 - 1) + #217, Attr);
  If Title <> '' Then
    Begin
    T := ' ' + Copy(Title, 1, C2 - C1 - 5) + ' ';
    Scr.Put(R1, C1 + 2, T, Attr or 8);
    End;
  End;

Procedure HotBar(Scr: TXScreen; R: Integer; Const Items: Array of String);
  Var
    i, c, p: Integer;
    K, L: String;

  Begin
  Scr.Put(R, 0, StringOfChar(' ', Scr.Cols), AttrHot);
  c := 1;
  For i := 0 to High(Items) Do
    Begin
    p := Pos(' ', Items[i]);
    If p = 0 Then
      Begin
      K := Items[i];
      L := '';
      End
    Else
      Begin
      K := Copy(Items[i], 1, p - 1);
      L := Copy(Items[i], p + 1, Length(Items[i]));
      End;
    If c + Length(K) + Length(L) + 1 > Scr.Cols Then
      Break;
    Scr.Put(R, c, K, AttrHotKey);
    Scr.Put(R, c + Length(K), ' ' + L, AttrHot);
    Inc(c, Length(K) + Length(L) + 3);
    End;
  End;

Procedure Notice(Scr: TXScreen; Const Msg: String; Warn: Boolean);
  Var
    W, R1, C1, R2, C2: Integer;
    Saved: AnsiString;
    Att: Byte;

  Begin
  If Warn Then Att := AttrWarn Else Att := AttrEdit;
  W := Length(Msg) + 6;
  If W < 30 Then W := 30;
  If W > Scr.Cols - 2 Then W := Scr.Cols - 2;
  R1 := (Scr.Rows - 5) div 2;
  C1 := (Scr.Cols - W) div 2;
  R2 := R1 + 4;
  C2 := C1 + W - 1;
  Saved := Scr.Save(R1, C1, R2, C2);
  BoxDraw(Scr, R1, C1, R2, C2, Att, '');
  PutPad(Scr, R1 + 1, C1 + 3, W - 6, Msg, Att);
  PutPad(Scr, R1 + 3, C1 + 3, W - 6, 'Press any key', Att);
  Scr.Key(-1);
  Scr.Restore(R1, C1, R2, C2, Saved);
  End;

Function Ask(Scr: TXScreen; Const Msg: String): Boolean;
  Var
    W, R1, C1, R2, C2, K: Integer;
    Saved: AnsiString;

  Begin
  W := Length(Msg) + 6;
  If W < 30 Then W := 30;
  If W > Scr.Cols - 2 Then W := Scr.Cols - 2;
  R1 := (Scr.Rows - 5) div 2;
  C1 := (Scr.Cols - W) div 2;
  R2 := R1 + 4;
  C2 := C1 + W - 1;
  Saved := Scr.Save(R1, C1, R2, C2);
  BoxDraw(Scr, R1, C1, R2, C2, AttrEdit, '');
  PutPad(Scr, R1 + 1, C1 + 3, W - 6, Msg, AttrEdit);
  PutPad(Scr, R1 + 3, C1 + 3, W - 6, 'Y = yes   N = no', AttrEdit);
  Repeat
    K := Scr.Key(-1);
  Until (K = Ord('Y')) or (K = Ord('y')) or (K = Ord('N')) or (K = Ord('n')) or (K = KEsc) or (K = KEnter);
  Result := (K = Ord('Y')) or (K = Ord('y'));
  Scr.Restore(R1, C1, R2, C2, Saved);
  End;

Function PickList(Scr: TXScreen; Const Title: String; Items: TStringList; Start: Integer): Integer;
  Var
    W, H, R1, C1, R2, C2, Top, Cur, K, i, n, mr, mc: Integer;
    Saved: AnsiString;
    Typed: String;

  Procedure Draw;
    Var
      r, idx: Integer;
      Att: Byte;

    Begin
    If Cur < Top Then Top := Cur;
    If Cur >= Top + H Then Top := Cur - H + 1;
    For r := 0 to H - 1 Do
      Begin
      idx := Top + r;
      If idx = Cur Then Att := AttrSel Else Att := AttrBox;
      If idx < Items.Count Then
        PutPad(Scr, R1 + 1 + r, C1 + 1, W - 2, ' ' + Items[idx], Att)
      Else
        PutPad(Scr, R1 + 1 + r, C1 + 1, W - 2, '', AttrBox);
      End;
    Scr.GoTo_(R1 + 1 + Cur - Top, C1 + 1);
    End;

  Begin
  n := Items.Count;
  W := Length(Title) + 6;
  For i := 0 to n - 1 Do
    If Length(Items[i]) + 4 > W Then W := Length(Items[i]) + 4;
  If W > Scr.Cols - 2 Then W := Scr.Cols - 2;
  H := n;
  If H > Scr.Rows - 6 Then H := Scr.Rows - 6;
  If H < 1 Then H := 1;
  R1 := (Scr.Rows - H - 2) div 2;
  C1 := (Scr.Cols - W) div 2;
  R2 := R1 + H + 1;
  C2 := C1 + W - 1;
  Saved := Scr.Save(R1, C1, R2, C2);
  BoxDraw(Scr, R1, C1, R2, C2, AttrBox, Title);
  Cur := Start;
  If (Cur < 0) or (Cur >= n) Then Cur := 0;
  Top := 0;
  Typed := '';
  Result := -1;
  Repeat
    Draw;
    K := Scr.Key(-1);
    Case K Of
      KUp: If Cur > 0 Then Dec(Cur);
      KDown: If Cur < n - 1 Then Inc(Cur);
      KPgUp: Cur := Cur - H + 1;
      KPgDn: Cur := Cur + H - 1;
      KHome: Cur := 0;
      KEnd: Cur := n - 1;
      KEnter:
        Begin
        Result := Cur;
        Break;
        End;
      KEsc: Break;
      KBack: If Typed <> '' Then SetLength(Typed, Length(Typed) - 1);
      MouseWheelUp: Dec(Cur, 3);
      MouseWheelDown: Inc(Cur, 3);
    Else
      If IsClick(K, mr, mc) Then
        Begin
        If (mr > R1) and (mr < R2) and (mc > C1) and (mc < C2) Then
          Begin
          If Top + mr - R1 - 1 < n Then
            Begin
            Result := Top + mr - R1 - 1;
            Break;
            End;
          End
        Else
          Break;                                       { a click outside the list leaves it }
        End
      Else If (K >= 32) and (K < 127) Then
        Begin
        Typed := Typed + Chr(K);
        For i := 0 to n - 1 Do
          If Pos(UpperCase(Typed), UpperCase(Items[i])) = 1 Then
            Begin
            Cur := i;
            Break;
            End;
        End;
    End;
    If Cur < 0 Then Cur := 0;
    If Cur > n - 1 Then Cur := n - 1;
    If (K <> KBack) and ((K < 32) or (K >= 127)) Then
      Typed := '';
  Until False;
  Scr.Restore(R1, C1, R2, C2, Saved);
  End;

Function LineEdit(Scr: TXScreen; R, C, W: Integer; Var Text: String; First: Integer; Var EndKey: Integer): Boolean;
  Var
    Buf: String;
    Pos_, K, Left: Integer;
    InsMode: Boolean;

  Procedure Show;
    Begin
    If Pos_ - Left > W - 1 Then Left := Pos_ - W + 1;
    If Pos_ < Left Then Left := Pos_;
    PutPad(Scr, R, C, W, Copy(Buf, Left + 1, W), AttrEdit);
    Scr.GoTo_(R, C + Pos_ - Left);
    End;

  Begin
  Buf := Text;
  Pos_ := Length(Buf);
  Left := 0;
  InsMode := True;
  If (First >= 32) and (First < 256) Then
    Begin
    Buf := Chr(First);                               { typing over a cell replaces what was there }
    Pos_ := 1;
    End;
  Result := False;
  Repeat
    Show;
    K := Scr.Key(-1);
    Case K Of
      KEnter, KTab, KUp, KDown, KShiftTab, KPgUp, KPgDn:
        Begin
        Text := Buf;
        EndKey := K;
        Result := True;
        Break;
        End;
      KEsc:
        Begin
        EndKey := K;
        Break;
        End;
      KLeft: If Pos_ > 0 Then Dec(Pos_);
      KRight: If Pos_ < Length(Buf) Then Inc(Pos_);
      KHome: Pos_ := 0;
      KEnd: Pos_ := Length(Buf);
      KBack:
        If Pos_ > 0 Then
          Begin
          Delete(Buf, Pos_, 1);
          Dec(Pos_);
          End;
      KDel: If Pos_ < Length(Buf) Then Delete(Buf, Pos_ + 1, 1);
      KIns: InsMode := Not InsMode;
    Else
      If (K >= 32) and (K < 256) Then
        Begin
        If InsMode or (Pos_ >= Length(Buf)) Then
          Begin
          If Length(Buf) < 250 Then
            Begin
            Insert(Chr(K), Buf, Pos_ + 1);
            Inc(Pos_);
            End;
          End
        Else
          Begin
          Buf[Pos_ + 1] := Chr(K);
          Inc(Pos_);
          End;
        End;
    End;
  Until False;
  End;

Function Prompt(Scr: TXScreen; Const Title, Question: String; Var Text: String; W: Integer): Boolean;
  Var
    BW, R1, C1, R2, C2, EndK: Integer;
    Saved: AnsiString;

  Begin
  BW := Length(Question) + 6;
  If BW < W + 6 Then BW := W + 6;
  If BW < Length(Title) + 8 Then BW := Length(Title) + 8;
  If BW > Scr.Cols - 2 Then BW := Scr.Cols - 2;
  R1 := (Scr.Rows - 5) div 2;
  C1 := (Scr.Cols - BW) div 2;
  R2 := R1 + 4;
  C2 := C1 + BW - 1;
  Saved := Scr.Save(R1, C1, R2, C2);
  BoxDraw(Scr, R1, C1, R2, C2, AttrEdit, Title);
  PutPad(Scr, R1 + 1, C1 + 3, BW - 6, Question, AttrEdit);
  If W > BW - 6 Then W := BW - 6;
  Result := LineEdit(Scr, R1 + 2, C1 + 3, W, Text, 0, EndK);
  Scr.Restore(R1, C1, R2, C2, Saved);
  End;

Function MemoEdit(Scr: TXScreen; Const Title: String; Var Text: String): Boolean;
  Var
    L: TStringList;
    Row, Col, Top, Left, K, H, W, i, mr, mc: Integer;
    Changed: Boolean;
    Orig, T: String;
    Saved: AnsiString;

  Procedure Draw;
    Var
      r: Integer;

    Begin
    If Row < Top Then Top := Row;
    If Row >= Top + H Then Top := Row - H + 1;
    If Col < Left Then Left := Col;
    If Col >= Left + W Then Left := Col - W + 1;
    For r := 0 to H - 1 Do
      If Top + r < L.Count Then
        PutPad(Scr, 2 + r, 2, W, Copy(L[Top + r], Left + 1, W), AttrEdit)
      Else
        PutPad(Scr, 2 + r, 2, W, '', AttrEdit);
    PutPad(Scr, Scr.Rows - 2, 2, W, 'Line ' + IntToStr(Row + 1) + ' of ' + IntToStr(L.Count) + '   column ' + IntToStr(Col + 1), AttrBox);
    Scr.GoTo_(2 + Row - Top, 2 + Col - Left);
    End;

  Function Joined: String;
    Var
      j: Integer;

    Begin
    Result := '';
    For j := 0 to L.Count - 1 Do
      Begin
      If j > 0 Then Result := Result + #13#10;
      Result := Result + L[j];
      End;
    End;

  Begin
  Result := False;
  Orig := Text;
  L := TStringList.Create;
  Saved := Scr.Save(0, 0, Scr.Rows - 1, Scr.Cols - 1);
  Begin
    T := StringReplace(Text, #13#10, #10, [rfReplaceAll]);
    T := StringReplace(T, #13, #10, [rfReplaceAll]);
    i := Pos(#10, T);
    While i > 0 Do
      Begin
      L.Add(Copy(T, 1, i - 1));
      T := Copy(T, i + 1, Length(T));
      i := Pos(#10, T);
      End;
    L.Add(T);
    H := Scr.Rows - 5;
    W := Scr.Cols - 4;
    BoxDraw(Scr, 0, 0, Scr.Rows - 3, Scr.Cols - 1, AttrBox, Title);
    HotBar(Scr, Scr.Rows - 1, ['F10 Keep', 'Ctrl-W Keep', 'Esc Leave']);
    Row := 0;
    Col := 0;
    Top := 0;
    Left := 0;
    Changed := False;
    Repeat
      Draw;
      K := Scr.Key(-1);
      Case K Of
        KUp: If Row > 0 Then Dec(Row);
        KDown: If Row < L.Count - 1 Then Inc(Row);
        KLeft:
          If Col > 0 Then Dec(Col)
          Else If Row > 0 Then Begin Dec(Row); Col := Length(L[Row]); End;
        KRight:
          If Col < Length(L[Row]) Then Inc(Col)
          Else If Row < L.Count - 1 Then Begin Inc(Row); Col := 0; End;
        KHome: Col := 0;
        KEnd: Col := Length(L[Row]);
        KPgUp: Begin Row := Row - H + 1; If Row < 0 Then Row := 0; End;
        KPgDn: Begin Row := Row + H - 1; If Row > L.Count - 1 Then Row := L.Count - 1; End;
        KEnter:
          Begin
          L.Insert(Row + 1, Copy(L[Row], Col + 1, Length(L[Row])));
          L[Row] := Copy(L[Row], 1, Col);
          Inc(Row);
          Col := 0;
          Changed := True;
          End;
        KBack:
          If Col > 0 Then
            Begin
            L[Row] := Copy(L[Row], 1, Col - 1) + Copy(L[Row], Col + 1, Length(L[Row]));
            Dec(Col);
            Changed := True;
            End
          Else If Row > 0 Then
            Begin
            Col := Length(L[Row - 1]);
            L[Row - 1] := L[Row - 1] + L[Row];
            L.Delete(Row);
            Dec(Row);
            Changed := True;
            End;
        KDel:
          If Col < Length(L[Row]) Then
            Begin
            L[Row] := Copy(L[Row], 1, Col) + Copy(L[Row], Col + 2, Length(L[Row]));
            Changed := True;
            End
          Else If Row < L.Count - 1 Then
            Begin
            L[Row] := L[Row] + L[Row + 1];
            L.Delete(Row + 1);
            Changed := True;
            End;
        MouseWheelUp: Begin Row := Row - 3; If Row < 0 Then Row := 0; End;
        MouseWheelDown: Begin Row := Row + 3; If Row > L.Count - 1 Then Row := L.Count - 1; End;
        KF10, 23:
          Begin
          T := Joined;
          If T <> Orig Then
            Begin
            Text := T;
            Result := True;
            End;
          Break;
          End;
        KEsc:
          Begin
          If Changed Then
            Begin
            If Ask(Scr, 'Throw away what you typed?') Then Break;
            End
          Else
            Break;
          End;
      Else
        If IsClick(K, mr, mc) Then
          Begin
          If (mr >= 2) and (mr < 2 + H) and (Top + mr - 2 < L.Count) Then
            Begin
            Row := Top + mr - 2;
            Col := Left + mc - 2;
            If Col < 0 Then Col := 0;
            End;
          End
        Else If (K >= 32) and (K < 256) Then
          Begin
          L[Row] := Copy(L[Row], 1, Col) + Chr(K) + Copy(L[Row], Col + 1, Length(L[Row]));
          Inc(Col);
          Changed := True;
          End;
      End;
      If Col > Length(L[Row]) Then Col := Length(L[Row]);
    Until False;
  Scr.Restore(0, 0, Scr.Rows - 1, Scr.Cols - 1, Saved);
  L.Free;
  End;
  End;


Procedure TextView(Scr: TXScreen; Const Title: String; Lines: TStringList);
  Var
    Top, Left, H, W, K, r, Mx, i: Integer;
    Saved: AnsiString;
    L: String;

  Begin
  Saved := Scr.Save(0, 0, Scr.Rows - 1, Scr.Cols - 1);
  H := Scr.Rows - 4;
  W := Scr.Cols - 4;
  Mx := 0;
  For i := 0 to Lines.Count - 1 Do
    If Length(Lines[i]) > Mx Then Mx := Length(Lines[i]);
  Top := 0;
  Left := 0;
  Repeat
    BoxDraw(Scr, 0, 0, Scr.Rows - 3, Scr.Cols - 1, AttrBox, Title + '  (' + IntToStr(Lines.Count) + ' lines)');
    For r := 0 to H - 1 Do
      Begin
      If Top + r < Lines.Count Then
        Begin
        L := StringReplace(Lines[Top + r], #12, '', [rfReplaceAll]);
        PutPad(Scr, 1 + r, 2, W, Copy(L, Left + 1, W), AttrBody);
        End
      Else
        PutPad(Scr, 1 + r, 2, W, '', AttrBody);
      End;
    HotBar(Scr, Scr.Rows - 1, ['Arrows PgUp PgDn Home End', 'Esc Close']);
    Scr.GoTo_(Scr.Rows - 1, Scr.Cols - 1);
    K := Scr.Key(-1);
    Case K Of
      KUp: If Top > 0 Then Dec(Top);
      KDown: If Top < Lines.Count - H Then Inc(Top);
      KPgUp: Begin Top := Top - H + 1; If Top < 0 Then Top := 0; End;
      KPgDn: Begin Top := Top + H - 1; If Top > Lines.Count - H Then Top := Lines.Count - H; If Top < 0 Then Top := 0; End;
      KHome: Begin Top := 0; Left := 0; End;
      KEnd: Begin Top := Lines.Count - H; If Top < 0 Then Top := 0; End;
      KLeft: If Left > 0 Then Dec(Left, 8);
      KRight: If Left + W < Mx Then Inc(Left, 8);
      MouseWheelUp: Top := Top - 3;
      MouseWheelDown: Top := Top + 3;
    End;
    If Top > Lines.Count - H Then Top := Lines.Count - H;
    If Top < 0 Then Top := 0;
  Until (K = KEsc) or (K = KEnter);
  If Left < 0 Then Left := 0;
  Scr.Restore(0, 0, Scr.Rows - 1, Scr.Cols - 1, Saved);
  End;

End.
