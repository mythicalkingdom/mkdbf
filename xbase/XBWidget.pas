{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit XBWidget;
{$MODE OBJFPC}{$H+}

{ XBWidget - the small pieces the text-mode browser is built from, on top of the screen of XBScr: boxes, a message,
  a pick list and a one-line editor.  They take the screen as a parameter and know nothing of tables. }

Interface

Uses Classes, XBScr;

Const
  { colours: background * 16 + foreground, as on the PC screen }
  AttrBody = $1F;          { white on blue }
  AttrHead = $1E;          { yellow on blue }
  AttrSel = $30;           { black on cyan }
  AttrEdit = $70;          { black on grey }
  AttrBar = $07;           { grey on black }
  AttrHot = $70;           { black on grey: the hotkey bar }
  AttrHotKey = $74;        { the letter of a hotkey: red on grey }
  AttrBox = $1F;
  AttrDim = $19;           { light blue on blue }
  AttrWarn = $4F;          { white on red }

  KUp = 5; KDown = 24; KLeft = 19; KRight = 4; KHome = 1; KEnd = 6; KPgUp = 18; KPgDn = 3;
  KDel = 7; KIns = 22; KEnter = 13; KEsc = 27; KBack = 8; KTab = 9; KShiftTab = 271;
  KF1 = 28; KF2 = -1; KF3 = -2; KF4 = -3; KF5 = -4; KF6 = -5; KF7 = -6; KF8 = -7; KF9 = -8; KF10 = -9;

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

Implementation

Uses SysUtils;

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
    W, H, R1, C1, R2, C2, Top, Cur, K, i, n: Integer;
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
    Else
      If (K >= 32) and (K < 127) Then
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

End.
