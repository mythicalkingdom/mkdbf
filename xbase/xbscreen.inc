{ xbscreen.inc - the screen commands: @ SAY / GET / PROMPT / TO / CLEAR, READ, MENU TO, CLS, INKEY, KEYBOARD, colours,
  boxes, ACHOICE and the screen functions.  Included by XBRun.  The grid and the terminal are in XBScr / XBTerm. }

Const
  CBoxS: String = #218#196#191#179#217#196#192#179;     { single: top left, top, top right, right, bottom right, bottom, bottom left, left }
  CBoxD: String = #201#205#187#186#188#205#200#186;

Function TXInterp.Screen: TXScreen;
  Begin
  If Scr = Nil Then
    Scr := TXScreen.Create(TermIsTty and (GetEnvironmentVariable('XB_VIRTUAL') = ''));
    Scr.KeyHook := @KeyHandler;
  Result := Scr;
  End;

Procedure TXInterp.CloseScreen;
  Var
    D: AnsiString;

  Begin
  If Scr = Nil Then
    Exit;
  Try
    If Scr.Real Then
      Scr.Close
    Else
      Begin
      D := Scr.Dump;
      If D <> '' Then
        System.Write(D);
      End;
  Finally
    FreeAndNil(Scr);
  End;
  End;

Procedure TXInterp.ClearGets;
  Var
    i: Integer;

  Begin
  For i := 0 to Gets.Count - 1 Do
    TObject(Gets[i]).Free;
  Gets.Clear;
  End;

Function ColorOf(Scr: TXScreen; Const S: String; Const Def: Byte): Byte;
  Var
    p: Integer;
    T: String;

  Begin
  T := S;
  p := Pos(',', T);
  If p > 0 Then
    T := Copy(T, 1, p - 1);
  Result := ParseColor(T, Def);
  End;

{ the cells hold CP437 box characters; the terminal wants UTF-8 }
Function ToTerminal(Const S: AnsiString): AnsiString;
  Begin
  Result := S;
  End;

Procedure DrawBox(Scr: TXScreen; R1, C1, R2, C2: Integer; Const B: String; Attr: Byte);
  Var
    r, c: Integer;

  Begin
  If (R2 < R1) or (C2 < C1) Then
    Exit;
  For c := C1 + 1 to C2 - 1 Do
    Begin
    Scr.Put(R1, c, B[2], Attr);
    Scr.Put(R2, c, B[6], Attr);
    End;
  For r := R1 + 1 to R2 - 1 Do
    Begin
    Scr.Put(r, C1, B[8], Attr);
    Scr.Put(r, C2, B[4], Attr);
    End;
  Scr.Put(R1, C1, B[1], Attr);
  Scr.Put(R1, C2, B[3], Attr);
  Scr.Put(R2, C1, B[7], Attr);
  Scr.Put(R2, C2, B[5], Attr);
  End;

{ ---------------- GET ---------------- }

Function IsPh(G: TGetItem; i: Integer): Boolean;           { is position i (1 based) one the user can type in }
  Begin
  Result := (i >= 1) and (i <= Length(G.Tpl)) and (G.Tpl[i] in ['9', '#', 'A', 'N', 'X', '!', 'L', 'Y', '$', '*',
                                                                 'a', 'n', 'x', 'l', 'y']);
  If G.Kind = 'N' Then
    Result := Result and (G.Tpl[i] in ['9', '#', '$', '*']);
  If G.Kind = 'D' Then
    Result := Result and (G.Tpl[i] = '9');
  End;

Function FirstPh(G: TGetItem): Integer;
  Var
    i: Integer;

  Begin
  Result := 0;
  For i := 1 to Length(G.Tpl) Do
    If IsPh(G, i) Then
      Begin
      Result := i;
      Exit;
      End;
  End;

Function NextPh(G: TGetItem; From: Integer): Integer;
  Var
    i: Integer;

  Begin
  Result := 0;
  For i := From + 1 to Length(G.Tpl) Do
    If IsPh(G, i) Then
      Begin
      Result := i;
      Exit;
      End;
  End;

Function PrevPh(G: TGetItem; From: Integer): Integer;
  Var
    i: Integer;

  Begin
  Result := 0;
  For i := From - 1 downto 1 Do
    If IsPh(G, i) Then
      Begin
      Result := i;
      Exit;
      End;
  End;

Procedure TXInterp.GetLoad(G: TGetItem);
  Var
    V: TXVal;
    Pic, Fl, T: String;
    i, p, W, D: Integer;

  Begin
  V := Eval(G.Target, Self);
  G.OldVal := V;
  G.Kind := KindChar(V);
  If Not (G.Kind in ['C', 'N', 'D', 'L']) Then
    XError('Data type error: a GET needs a character, number, date or logical variable', 1);
  Pic := '';
  If G.Pic <> Nil Then
    Pic := EvalStr(G.Pic);
  Fl := '';
  T := Pic;
  If (Pic <> '') and (Pic[1] = '@') Then
    Begin
    p := Pos(' ', Pic);
    If p = 0 Then
      Begin
      Fl := UpperCase(Copy(Pic, 2, 50));
      T := '';
      End
    Else
      Begin
      Fl := UpperCase(Copy(Pic, 2, p - 2));
      T := Copy(Pic, p + 1, 200);
      End;
    End;
  G.Flags := Fl;
  G.Tpl := T;
  G.Dec := 0;
  Case G.Kind Of
    'C':
      Begin
      If T = '' Then
        G.Tpl := StringOfChar('X', Length(V.S));
      G.Buf := G.Tpl;
      p := 1;
      For i := 1 to Length(G.Tpl) Do
        Begin
        If IsPh(G, i) Then
          Begin
          If Pos('R', Fl) > 0 Then
            Begin
            If p <= Length(V.S) Then G.Buf[i] := V.S[p] Else G.Buf[i] := ' ';
            Inc(p);
            End
          Else
            If i <= Length(V.S) Then G.Buf[i] := V.S[i] Else G.Buf[i] := ' ';
          End;
        End;
      End;
    'N':
      Begin
      If T <> '' Then
        Begin
        G.Buf := Transform(V, '@' + Fl + ' ' + T);
        If Length(G.Buf) < Length(T) Then
          G.Buf := StringOfChar(' ', Length(T) - Length(G.Buf)) + G.Buf;
        G.Tpl := T;
        p := Pos('.', T);
        If p > 0 Then
          G.Dec := Length(T) - p;
        End
      Else
        Begin
        W := V.W;
        D := V.D;
        If W = 0 Then
          W := NumDigitsWidth(V.N, D);
        G.Buf := NumToText(V.N, W, D);
        G.Dec := D;
        If D > 0 Then
          G.Tpl := StringOfChar('9', W - D - 1) + '.' + StringOfChar('9', D)
        Else
          G.Tpl := StringOfChar('9', W);
        End;
      End;
    'D':
      Begin
      G.Buf := DateToText(Round(V.N));
      G.Tpl := G.Buf;
      For i := 1 to Length(G.Tpl) Do
        If G.Tpl[i] in ['0'..'9', ' '] Then
          G.Tpl[i] := '9';
      End;
    'L':
      Begin
      G.Tpl := 'L';
      If V.B Then G.Buf := 'T' Else G.Buf := 'F';
      End;
  End;
  G.Width := Length(G.Buf);
  G.Pos := FirstPh(G);
  G.Fresh := G.Kind = 'N';
  G.Changed := False;
  End;

Procedure TXInterp.GetShow(G: TGetItem; Current: Boolean);
  Var
    A: Byte;

  Begin
  If G.Attr >= 0 Then
    A := Byte(G.Attr)
  Else
    If Current Then
      A := Scr.Colors[1]
    Else
      A := Scr.Colors[4];
  Scr.Put(G.Row, G.Col, G.Buf, A);
  End;

{ convert the buffer to a value, store it; False when RANGE refuses it }
Function TXInterp.GetFinish(G: TGetItem): Boolean;
  Var
    V, Lo, Hi: TXVal;
    S, T: String;
    i: Integer;
    d: Double;

  Begin
  Result := True;
  V := G.OldVal;
  If Not G.Changed Then
    Exit;
  Case G.Kind Of
    'C':
      Begin
      If Pos('R', G.Flags) > 0 Then
        Begin
        S := '';
        For i := 1 to Length(G.Buf) Do
          If IsPh(G, i) Then
            S := S + G.Buf[i];
        End
      Else
        S := G.Buf;
      If Length(S) < Length(G.OldVal.S) Then
        S := S + StringOfChar(' ', Length(G.OldVal.S) - Length(S));
      V := VChar(S);
      End;
    'N':
      Begin
      T := '';
      For i := 1 to Length(G.Buf) Do
        If G.Buf[i] in ['0'..'9', '-', '.'] Then
          T := T + G.Buf[i];
      If Pos('E', G.Flags) > 0 Then
        Begin
        T := '';
        For i := 1 to Length(G.Buf) Do
          If G.Buf[i] in ['0'..'9', '-'] Then
            T := T + G.Buf[i]
          Else
            If G.Buf[i] = ',' Then
              T := T + '.';
        End;
      d := StrToFloatDef(T, 0);
      V := VNumW(d, G.OldVal.W, G.Dec);
      End;
    'D': V := VDate(TextToDate(G.Buf));
    'L':
      Begin
      If G.Buf[1] in ['T', 't', 'Y', 'y'] Then V := VLogic(True)
      Else If G.Buf[1] in ['F', 'f', 'N', 'n'] Then V := VLogic(False);
      End;
  End;
  If (G.Lo <> Nil) and (G.Hi <> Nil) Then
    Begin
    Lo := Eval(G.Lo, Self);
    Hi := Eval(G.Hi, Self);
    If (V.Kind = Lo.Kind) and ((ValCompare(V, Lo) < 0) or (ValCompare(V, Hi) > 0)) Then
      Begin
      Result := False;
      Exit;
      End;
    End;
  WriteTarget(G.Target, V);
  ReadUpdated := True;
  End;

Procedure TXInterp.WriteTarget(N: TXNode; Const V: TXVal);
  Var
    A: TArea;
    k: Integer;

  Begin
  Case N.Kind Of
    nkName:
      Begin
      A := Cur;
      If A.Used Then
        Begin
        k := A.FieldIndex(N.Name);
        If k > 0 Then
          Begin
          StoreField(A, k, V);
          Exit;
          End;
        End;
      SetVar(N.Name, V);
      End;
    nkAlias:
      Begin
      A := AreaFor(N.Name);
      If (A = Nil) or Not A.Used Then
        XError('Alias does not exist: ' + N.Name, 1002);
      k := A.FieldIndex(N.Field);
      If k = 0 Then
        XError('Variable does not exist: ' + N.Field, 1003);
      StoreField(A, k, V);
      End;
    nkIndex: StoreTo(N, V, Self);
  Else
    XError('Cannot GET that', 1);
  End;
  End;

{ 0 stay, 1 next, 2 previous, 3 finish READ saving, 4 Esc }
Function TXInterp.GetKeyHandle(G: TGetItem; K: Integer): Integer;
  Var
    ch: Char;
    i, p, n: Integer;
    Ok: Boolean;
    Allowed: Boolean;

  Procedure ClearBuf;
    Var
      j: Integer;

    Begin
    For j := 1 to Length(G.Buf) Do
      If IsPh(G, j) Then
        G.Buf[j] := ' ';
    End;

  Begin
  Result := 0;
  Case K Of
    13, 24, 9: Begin Result := 1; Exit; End;
    5, 271: Begin Result := 2; Exit; End;
    27: Begin Result := 4; Exit; End;
    23, 18, 3: Begin Result := 3; Exit; End;
    19:
      Begin
      p := PrevPh(G, G.Pos);
      If p > 0 Then G.Pos := p;
      G.Fresh := False;
      Exit;
      End;
    4:
      Begin
      p := NextPh(G, G.Pos);
      If p > 0 Then G.Pos := p;
      G.Fresh := False;
      Exit;
      End;
    1:
      Begin
      G.Pos := FirstPh(G);
      G.Fresh := False;
      Exit;
      End;
    6:
      Begin
      p := FirstPh(G);
      For i := 1 to Length(G.Buf) Do
        If IsPh(G, i) and (G.Buf[i] <> ' ') Then
          p := NextPh(G, i);
      If p = 0 Then
        Begin
        p := Length(G.Buf);
        While (p > 1) and Not IsPh(G, p) Do Dec(p);
        End;
      G.Pos := p;
      G.Fresh := False;
      Exit;
      End;
    8, 7:
      Begin
      If K = 8 Then
        Begin
        p := PrevPh(G, G.Pos);
        If p = 0 Then Exit;
        G.Pos := p;
        End;
      { remove the character at Pos, the ones after it move left among the places }
      p := G.Pos;
      While p > 0 Do
        Begin
        n := NextPh(G, p);
        If n > 0 Then
          G.Buf[p] := G.Buf[n]
        Else
          G.Buf[p] := ' ';
        p := n;
        End;
      G.Changed := True;
      G.Fresh := False;
      Exit;
      End;
    25:
      Begin
      For i := G.Pos to Length(G.Buf) Do
        If IsPh(G, i) Then
          G.Buf[i] := ' ';
      G.Changed := True;
      Exit;
      End;
    22:
      Begin
      InsertMode := Not InsertMode;
      Exit;
      End;
  End;
  If (K < 32) or (K > 255) Then
    Exit;
  ch := Chr(K);
  If G.Pos = 0 Then
    Exit;
  If G.Kind = 'N' Then
    Begin
    If Not (ch in ['0'..'9', '-', '.', '+']) Then
      Exit;
    If G.Fresh Then
      Begin
      ClearBuf;
      G.Pos := FirstPh(G);
      G.Fresh := False;
      End;
    If ch = '.' Then
      Begin
      p := Pos('.', G.Tpl);
      If p > 0 Then
        G.Pos := p + 1;
      Exit;
      End;
    If ch = '+' Then
      Exit;
    If (ch = '-') and (G.Pos > 0) Then
      ;
    End;
  If G.Kind = 'D' Then
    If Not (ch in ['0'..'9']) Then
      Exit;
  If G.Kind = 'L' Then
    Begin
    If Not (UpCase(ch) in ['T', 'F', 'Y', 'N']) Then
      Exit;
    ch := UpCase(ch);
    End;
  { may this place take this character? }
  Allowed := True;
  Case G.Tpl[G.Pos] Of
    '9': Allowed := (ch in ['0'..'9']) or ((G.Kind = 'N') and (ch = '-'));
    '#': Allowed := ch in ['0'..'9', ' ', '-', '+'];
    'A', 'a': Allowed := UpCase(ch) in ['A'..'Z'];
    'N', 'n': Allowed := UpCase(ch) in ['A'..'Z', '0'..'9'];
    'L', 'l': Allowed := UpCase(ch) in ['T', 'F', 'Y', 'N'];
    'Y', 'y': Allowed := UpCase(ch) in ['Y', 'N'];
  End;
  If G.Kind = 'N' Then
    If Not (ch in ['0'..'9', '-']) Then
      Allowed := False;
  If Not Allowed Then
    Exit;
  If (G.Tpl[G.Pos] = '!') or (Pos('!', G.Flags) > 0) or (G.Tpl[G.Pos] in ['L', 'l', 'Y', 'y']) Then
    ch := UpCase(ch);
  If InsertMode and (G.Kind <> 'L') Then
    Begin
    p := G.Pos;
    While NextPh(G, p) > 0 Do p := NextPh(G, p);       { the last place }
    While p > G.Pos Do
      Begin
      G.Buf[p] := G.Buf[PrevPh(G, p)];
      p := PrevPh(G, p);
      End;
    End;
  G.Buf[G.Pos] := ch;
  G.Changed := True;
  p := NextPh(G, G.Pos);
  If p > 0 Then
    G.Pos := p
  Else
    If Not Confirm Then
      Result := 1;                                      { the field is full: on to the next }
  Ok := True;
  If Ok Then;
  End;

Procedure TXInterp.DoRead(Save: Boolean);
  Var
    n, i, Dir: Integer;
    G: TGetItem;
    K, Action: Integer;
    Done, Ok: Boolean;
    Guard: Integer;

  Begin
  Screen;
  n := Gets.Count;
  ReadUpdated := False;
  If n = 0 Then
    Exit;
  For i := 0 to n - 1 Do
    GetLoad(TGetItem(Gets[i]));
  i := 0;
  Dir := 1;
  Done := False;
  Guard := 0;
  Repeat
    G := TGetItem(Gets[i]);
    If (G.When <> Nil) and Not EvalCond(G.When) Then
      Begin
      i := i + Dir;
      Inc(Guard);
      If (i >= n) or (i < 0) or (Guard > n * 2 + 2) Then
        Begin
        If i < 0 Then
          Begin
          i := 0;
          Dir := 1;
          End
        Else
          Done := True;
        End;
      Continue;
      End;
    Guard := 0;
    G.Pos := FirstPh(G);
    G.Fresh := G.Kind = 'N';
    For K := 0 to n - 1 Do
      GetShow(TGetItem(Gets[K]), TGetItem(Gets[K]) = G);
    Repeat
      Scr.GoTo_(G.Row, G.Col + G.Pos - 1);
      K := Scr.Key(-1);
      Action := GetKeyHandle(G, K);
      GetShow(G, True);
    Until Action <> 0;
    If Action = 4 Then
      Begin
      GetShow(G, False);
      Done := True;
      Continue;
      End;
    Ok := GetFinish(G);
    If Ok and (G.Valid <> Nil) Then
      Ok := EvalCond(G.Valid);
    GetLoad(G);
    GetShow(G, False);
    If Not Ok Then
      Begin
      Dir := 0;
      Continue;
      End;
    Case Action Of
      1:
        Begin
        Dir := 1;
        If i >= n - 1 Then
          Done := True
        Else
          Inc(i);
        End;
      2:
        Begin
        Dir := -1;
        If i > 0 Then
          Dec(i);
        End;
      3: Done := True;
    End;
  Until Done;
  For i := 0 to n - 1 Do
    Begin
    GetLoad(TGetItem(Gets[i]));
    GetShow(TGetItem(Gets[i]), False);
    End;
  Scr.Flush;
  If Not Save Then
    ClearGets;
  End;

{ ---------------- the @ command ---------------- }

Procedure TXInterp.ExecAt(S: TXStmt);
  Var
    r, c, r2, c2, i: Integer;
    V: TXVal;
    T: String;
    Attr: Byte;
    G: TGetItem;
    Box: String;

  Begin
  Screen;
  r := Round(EvalN(S.E[0]).N);
  c := Round(EvalN(S.E[1]).N);
  Attr := Scr.Standard;
  If S.E2[1] <> Nil Then
    Attr := ColorOf(Scr, EvalStr(S.E2[1]), Attr);
  If Pos(' CLEAR ', S.Opts) > 0 Then
    Begin
    If Length(S.E) >= 4 Then
      Begin
      r2 := Round(EvalN(S.E[2]).N);
      c2 := Round(EvalN(S.E[3]).N);
      End
    Else
      Begin
      r2 := Scr.Rows - 1;
      c2 := Scr.Cols - 1;
      End;
    For i := r to r2 Do
      Scr.Put(i, c, StringOfChar(' ', c2 - c + 1), Attr);
    Scr.GoTo_(r, c);
    Exit;
    End;
  If (Pos(' TO ', S.Opts) > 0) and (Pos(' SAY ', S.Opts) = 0) Then
    Begin
    r2 := Round(EvalN(S.E[2]).N);
    c2 := Round(EvalN(S.E[3]).N);
    If Pos(' DOUBLE ', S.Opts) > 0 Then Box := CBoxD Else Box := CBoxS;
    DrawBox(Scr, r, c, r2, c2, Box, Attr);
    Scr.GoTo_(r + 1, c + 1);
    Exit;
    End;
  If Pos(' PROMPT ', S.Opts) > 0 Then
    Begin
    G := TGetItem.Create;
    G.Row := r;
    G.Col := c;
    G.Buf := ValToText(EvalN(S.ExtraE));
    If S.E2[8] <> Nil Then
      G.Tpl := ValToText(EvalN(S.E2[8]));
    Prompts.Add(G);
    Scr.Put(r, c, G.Buf, Scr.Standard);
    Exit;
    End;
  T := '';
  If Pos(' SAY ', S.Opts) > 0 Then
    Begin
    V := EvalN(S.ExtraE);
    If S.E2[0] <> Nil Then
      T := Transform(V, EvalStr(S.E2[0]))
    Else
      T := ValToText(V);
    Scr.Put(r, c, T, Attr);
    Scr.GoTo_(r, c + Length(T));
    End;
  If Pos(' GET ', S.Opts) > 0 Then
    Begin
    G := TGetItem.Create;
    G.Row := r;
    G.Col := c;
    If Pos(' SAY ', S.Opts) > 0 Then
      G.Col := c + Length(T) + 1;
    G.Target := S.ToE;
    G.Pic := S.E2[2];
    G.Valid := S.E2[3];
    G.When := S.E2[4];
    G.Lo := S.E2[5];
    G.Hi := S.E2[6];
    G.Attr := -1;
    If S.E2[7] <> Nil Then
      G.Attr := ColorOf(Scr, EvalStr(S.E2[7]), Scr.Colors[4]);
    GetLoad(G);
    Gets.Add(G);
    GetShow(G, False);
    End;
  Scr.Flush;
  End;

{ ---------------- menus ---------------- }

Procedure TXInterp.DoMenu(Const VarName: String);
  Var
    n, i, Cur_, K, Sel: Integer;
    G: TGetItem;
    Msg: String;

  Procedure Draw;
    Var
      j: Integer;

    Begin
    For j := 0 to n - 1 Do
      Begin
      G := TGetItem(Prompts[j]);
      If j = Cur_ Then
        Scr.Put(G.Row, G.Col, G.Buf, Scr.Enhanced)
      Else
        Scr.Put(G.Row, G.Col, G.Buf, Scr.Standard);
      End;
    If MessageRow >= 0 Then
      Begin
      G := TGetItem(Prompts[Cur_]);
      Msg := G.Tpl;
      Scr.Put(MessageRow, 0, StringOfChar(' ', Scr.Cols), Scr.Standard);
      If Msg <> '' Then
        Scr.Put(MessageRow, (Scr.Cols - Length(Msg)) div 2, Msg, Scr.Standard);
      End;
    G := TGetItem(Prompts[Cur_]);
    Scr.GoTo_(G.Row, G.Col);
    End;

  Begin
  Screen;
  n := Prompts.Count;
  Sel := 0;
  If n > 0 Then
    Begin
    If GetVar(VarName, ReadValTmp) and (ReadValTmp.Kind = xkNum) Then
      Cur_ := Round(ReadValTmp.N) - 1
    Else
      Cur_ := 0;
    If (Cur_ < 0) or (Cur_ >= n) Then
      Cur_ := 0;
    Repeat
      Draw;
      K := Scr.Key(-1);
      Case K Of
        4, 24: Cur_ := (Cur_ + 1) mod n;
        19, 5: Cur_ := (Cur_ + n - 1) mod n;
        1: Cur_ := 0;
        6: Cur_ := n - 1;
        13: Sel := Cur_ + 1;
        27: Sel := -1;
      Else
        If (K >= 32) and (K < 256) Then
          For i := 0 to n - 1 Do
            If UpCase(Chr(K)) = UpCase(TGetItem(Prompts[i]).Buf[1]) Then
              Begin
              Cur_ := i;
              Sel := i + 1;
              Break;
              End;
      End;
    Until Sel <> 0;
    If Sel < 0 Then
      Sel := 0;
    Draw;
    End;
  For i := 0 to Prompts.Count - 1 Do
    TObject(Prompts[i]).Free;
  Prompts.Clear;
  SetVar(VarName, VInt(Sel));
  Scr.Flush;
  End;

Function TXInterp.AChoice(T, L, B, R: Integer; Items: TXArray; Sel: TXArray; Initial: Integer): Integer;
  Var
    n, Cur_, Top, K, h, w, i: Integer;
    Txt: String;

  Function Selectable(j: Integer): Boolean;
    Begin
    Result := True;
    If (Sel <> Nil) and (j < Length(Sel.Items)) and (Sel.Items[j].Kind = xkLogic) Then
      Result := Sel.Items[j].B;
    End;

  Procedure Draw;
    Var
      j, row: Integer;
      A: Byte;

    Begin
    For row := 0 to h - 1 Do
      Begin
      j := Top + row;
      If j < n Then
        Begin
        Txt := ValToText(Items.Items[j]);
        If j = Cur_ Then A := Scr.Enhanced Else A := Scr.Standard;
        Scr.Put(T + row, L, Copy(Txt + StringOfChar(' ', w), 1, w), A);
        End
      Else
        Scr.Put(T + row, L, StringOfChar(' ', w), Scr.Standard);
      End;
    Scr.GoTo_(T + Cur_ - Top, L);
    End;

  Begin
  Screen;
  n := Length(Items.Items);
  h := B - T + 1;
  w := R - L + 1;
  Result := 0;
  If n = 0 Then
    Exit;
  Cur_ := Initial - 1;
  If (Cur_ < 0) or (Cur_ >= n) Then
    Cur_ := 0;
  Top := 0;
  Repeat
    If Cur_ < Top Then Top := Cur_;
    If Cur_ >= Top + h Then Top := Cur_ - h + 1;
    Draw;
    K := Scr.Key(-1);
    Case K Of
      24:
        Begin
        i := Cur_ + 1;
        While (i < n) and Not Selectable(i) Do Inc(i);
        If i < n Then Cur_ := i;
        End;
      5:
        Begin
        i := Cur_ - 1;
        While (i >= 0) and Not Selectable(i) Do Dec(i);
        If i >= 0 Then Cur_ := i;
        End;
      1: Cur_ := 0;
      6: Cur_ := n - 1;
      3: Cur_ := Cur_ + h - 1;
      18: Cur_ := Cur_ - h + 1;
      13: If Selectable(Cur_) Then Begin Result := Cur_ + 1; Break; End;
      27: Break;
    Else
      If (K >= 32) and (K < 256) Then
        For i := 1 to n Do
          Begin
          Txt := ValToText(Items.Items[(Cur_ + i) mod n]);
          If (Txt <> '') and (UpCase(Txt[1]) = UpCase(Chr(K))) and Selectable((Cur_ + i) mod n) Then
            Begin
            Cur_ := (Cur_ + i) mod n;
            Break;
            End;
          End;
    End;
    If Cur_ < 0 Then Cur_ := 0;
    If Cur_ >= n Then Cur_ := n - 1;
  Until False;
  End;

{ a line typed at the cursor: ACCEPT, INPUT, WAIT in screen mode }
Function TXInterp.ScrReadLine(Const Def: String): String;
  Var
    K: Integer;
    Col0: Integer;

  Begin
  Screen;
  Result := Def;
  Col0 := Scr.Col;
  Scr.Put(Scr.Row, Scr.Col, Result, Scr.Standard);
  Repeat
    Scr.GoTo_(Scr.Row, Col0 + Length(Result));
    K := Scr.Key(-1);
    If K = 13 Then
      Break;
    If K = 27 Then
      Begin
      Result := '';
      Break;
      End;
    If K = 8 Then
      Begin
      If Result <> '' Then
        Begin
        Scr.Put(Scr.Row, Col0 + Length(Result) - 1, ' ', Scr.Standard);
        Delete(Result, Length(Result), 1);
        End;
      End
    Else
      If (K >= 32) and (K < 256) and (Col0 + Length(Result) < Scr.Cols - 1) Then
        Begin
        Result := Result + Chr(K);
        Scr.Put(Scr.Row, Col0 + Length(Result) - 1, Chr(K), Scr.Standard);
        End;
  Until False;
  Scr.GoTo_(Scr.Row, Col0 + Length(Result));
  OutCol := Scr.Col;
  End;

{ ---------------- functions ---------------- }

{ ALERT(message, options): a box in the middle of the screen; the number of the option chosen, 0 for Esc }
Function TXInterp.AlertBox(Var A: Array of TXVal): Integer;
  Var
    Lines, Opts: TStringList;
    i, w, ow, top, left, r, c, Sel, K: Integer;
    Msg: String;
    Saved: AnsiString;
    Attr, Hi: Byte;

  Begin
  Screen;
  Lines := TStringList.Create;
  Opts := TStringList.Create;
  Try
    If Length(A) > 0 Then
      Msg := ValToText(A[0])
    Else
      Msg := '';
    While Pos(';', Msg) > 0 Do
      Begin
      Lines.Add(Copy(Msg, 1, Pos(';', Msg) - 1));
      Msg := Copy(Msg, Pos(';', Msg) + 1, Length(Msg));
      End;
    Lines.Add(Msg);
    If (Length(A) > 1) and (A[1].Kind = xkArray) Then
      For i := 0 to High(VArrayOf(A[1]).Items) Do
        Opts.Add(ValToText(VArrayOf(A[1]).Items[i]))
    Else
      Opts.Add('Ok');
    w := 0;
    For i := 0 to Lines.Count - 1 Do
      If Length(Lines[i]) > w Then w := Length(Lines[i]);
    ow := 0;
    For i := 0 to Opts.Count - 1 Do
      Inc(ow, Length(Opts[i]) + 4);
    If ow > w Then w := ow;
    Inc(w, 4);
    top := (Scr.Rows - (Lines.Count + 4)) div 2;
    left := (Scr.Cols - w) div 2;
    If top < 0 Then top := 0;
    If left < 0 Then left := 0;
    Saved := Scr.Save(top, left, top + Lines.Count + 3, left + w - 1);
    Attr := Scr.Colors[0];
    Hi := Scr.Colors[1];
    For r := top to top + Lines.Count + 3 Do
      Scr.Put(r, left, StringOfChar(' ', w), Attr);
    DrawBox(Scr, top, left, top + Lines.Count + 3, left + w - 1, CBoxS, Attr);
    For i := 0 to Lines.Count - 1 Do
      Scr.Put(top + 1 + i, left + (w - Length(Lines[i])) div 2, Lines[i], Attr);
    Sel := 1;
    Repeat
      c := left + (w - ow) div 2 + 1;
      For i := 0 to Opts.Count - 1 Do
        Begin
        If i + 1 = Sel Then Scr.Put(top + Lines.Count + 2, c, ' ' + Opts[i] + ' ', Hi)
        Else Scr.Put(top + Lines.Count + 2, c, ' ' + Opts[i] + ' ', Attr);
        Inc(c, Length(Opts[i]) + 4);
        End;
      K := Scr.Key(-1);
      Case K Of
        27: Begin Sel := 0; Break; End;
        13: Break;
        4, 9: If Sel < Opts.Count Then Inc(Sel) Else Sel := 1;
        19, 271: If Sel > 1 Then Dec(Sel) Else Sel := Opts.Count;
      Else
        For i := 0 to Opts.Count - 1 Do
          If (K >= 32) and (K < 256) and (Opts[i] <> '') and (UpCase(Chr(K)) = UpCase(Opts[i][1])) Then
            Begin
            Sel := i + 1;
            K := 13;
            End;
        If K = 13 Then Break;
      End;
    Until False;
    Scr.Restore(top, left, top + Lines.Count + 3, left + w - 1, Saved);
    Result := Sel;
  Finally
    Lines.Free;
    Opts.Free;
  End;
  End;

Function TXInterp.ScrFunc(Const Nm: String; Var A: Array of TXVal; Out R: TXVal): Boolean;
  Var
    i, n: Integer;
    T: String;
    Items, Sel: TXArray;
    Initial: Integer;
    Attr: Byte;
    Box: String;

  Function N_(k: Integer; Def: Integer): Integer;
    Begin
    If (k <= High(A)) and (A[k].Kind = xkNum) Then
      Result := Round(A[k].N)
    Else
      Result := Def;
    End;

  Begin
  Result := True;
  R := VNil;
  If Nm = 'INKEY' Then
    Begin
    Screen;
    If Length(A) = 0 Then
      n := 0
    Else
      If (A[0].Kind = xkNum) and (A[0].N > 0) Then
        n := Round(A[0].N * 1000)
      Else
        n := -1;
    R := VInt(Scr.Key(n));
    End
  Else If Nm = 'LASTKEY' Then
    Begin
    If Scr <> Nil Then R := VInt(Scr.LastKey) Else R := VInt(0);
    End
  Else If Nm = 'NEXTKEY' Then
    Begin
    If (Scr <> Nil) and (Length(Scr.Keys) > 0) Then R := VInt(Scr.Keys[0]) Else R := VInt(0);
    End
  Else If Nm = 'KEYBOARD' Then
    Begin
    If (Length(A) > 0) and (A[0].Kind = xkChar) Then
      Screen.PutKeys(A[0].S);
    End
  Else If (Nm = 'SETCOLOR') or (Nm = 'SETCOLOUR') Then
    Begin
    R := VChar(Screen.ColorText);
    If (Length(A) > 0) and (A[0].Kind = xkChar) Then
      Scr.SetColor(A[0].S);
    End
  Else If Nm = 'ROW' Then
    Begin
    If Scr <> Nil Then R := VInt(Scr.Row) Else R := VInt(0);
    End
  Else If Nm = 'COL' Then
    Begin
    If Scr <> Nil Then R := VInt(Scr.Col) Else R := VInt(OutCol);
    End
  Else If Nm = 'MAXROW' Then
    Begin
    If Scr <> Nil Then R := VInt(Scr.Rows - 1) Else R := VInt(24);
    End
  Else If Nm = 'MAXCOL' Then
    Begin
    If Scr <> Nil Then R := VInt(Scr.Cols - 1) Else R := VInt(79);
    End
  Else If (Nm = 'SETPOS') or (Nm = 'DEVPOS') Then
    Screen.GoTo_(N_(0, 0), N_(1, 0))
  Else If (Nm = 'DEVOUT') or (Nm = 'DISPOUT') Then
    Begin
    Screen;
    If Length(A) > 0 Then
      T := ValToText(A[0])
    Else
      T := '';
    Attr := Scr.Standard;
    If (Length(A) > 1) and (A[1].Kind = xkChar) Then
      Attr := ColorOf(Scr, A[1].S, Attr);
    Scr.Put(Scr.Row, Scr.Col, T, Attr);
    Scr.GoTo_(Scr.Row, Scr.Col + Length(T));
    OutCol := Scr.Col;
    End
  Else If Nm = 'DISPBOX' Then
    Begin
    Screen;
    Box := CBoxS;
    If (Length(A) > 4) and (A[4].Kind = xkChar) Then
      Begin
      If (A[4].S <> '') and (A[4].S[1] = #201) Then
        Box := CBoxD
      Else
        If Length(A[4].S) >= 8 Then
          Box := Copy(A[4].S, 1, 8);
      End;
    Attr := Scr.Standard;
    If (Length(A) > 5) and (A[5].Kind = xkChar) Then
      Attr := ColorOf(Scr, A[5].S, Attr);
    DrawBox(Scr, N_(0, 0), N_(1, 0), N_(2, 0), N_(3, 0), Box, Attr);
    End
  Else If Nm = 'SCROLL' Then
    Begin
    Screen;
    n := N_(4, 0);
    If n = 0 Then
      Begin
      For i := N_(0, 0) to N_(2, Scr.Rows - 1) Do
        Scr.Put(i, N_(1, 0), StringOfChar(' ', N_(3, Scr.Cols - 1) - N_(1, 0) + 1), Scr.Standard);
      End
    Else
      Scr.Scroll(N_(0, 0), N_(1, 0), N_(2, Scr.Rows - 1), N_(3, Scr.Cols - 1), n);
    End
  Else If Nm = 'SAVESCREEN' Then
    R := VChar(Screen.Save(N_(0, 0), N_(1, 0), N_(2, Scr.Rows - 1), N_(3, Scr.Cols - 1)))
  Else If Nm = 'RESTSCREEN' Then
    Begin
    If (Length(A) > 4) and (A[4].Kind = xkChar) Then
      Screen.Restore(N_(0, 0), N_(1, 0), N_(2, Scr.Rows - 1), N_(3, Scr.Cols - 1), A[4].S);
    End
  Else If Nm = 'SETCURSOR' Then
    Begin
    Screen;
    If Scr.CursorOn Then R := VInt(1) Else R := VInt(0);
    If Length(A) > 0 Then
      Scr.CursorOn := N_(0, 1) <> 0;
    End
  Else If Nm = 'UPDATED' Then
    R := VLogic(ReadUpdated)
  Else If Nm = 'READVAR' Then
    R := VChar(ReadVarName)
  Else If Nm = 'ALERT' Then
    Begin
    R := VInt(AlertBox(A));
    End
  Else If Nm = 'ACHOICE' Then
    Begin
    Items := NeedArr(Nm, A, 4);
    Sel := Nil;
    If (Length(A) > 5) and (A[5].Kind = xkArray) Then
      Sel := VArrayOf(A[5]);
    Initial := N_(7, 1);
    R := VInt(AChoice(N_(0, 0), N_(1, 0), N_(2, 0), N_(3, 0), Items, Sel, Initial));
    End
  Else If Nm = 'SCREENDUMP' Then
    Begin
    Screen;
    System.Write(Scr.Dump);
    System.WriteLn('----');
    End
  Else
    Result := False;
  End;
