{ xbreport.inc - REPORT FORM: reads a dBase III / Clipper .FRM report form and prints it.  Included by XBRun.

  The .FRM file is 1990 bytes:
     1  signature 2 (word)           1989  the same signature again
     5  lengths of the expressions, 55 words     (a length counts the closing NUL, 0 = no expression)
   115  offsets of the expressions, 55 words
   225  the expressions, 1440 bytes, NUL ended
  1665  field records, 12 bytes each, the first one is not used:
          +0 width, +4 totals (Y), +6 decimals, +8 content expression, +10 heading expression
  1965  parameters: words 1 page header, 3 group expression, 5 subgroup expression, 7 group header,
          9 subgroup header (all expression numbers, from 0), 11 page width, 13 lines per page,
          15 left margin, 17 right margin, 19 number of columns; bytes 21 double space (Y), 22 summary (Y),
          23 eject before, 24 option bits (4 = plain page)                                                  }

Type
  TRepCol = Record
    W, D: Integer;
    Tot: Boolean;
    Expr: TXNode;
    Hdr: Array of String;
    IsNum: Boolean;
    End;

Function FrmWord(Const B: AnsiString; Pos1: Integer): Integer;       { Pos1 counts from 1 }
  Begin
  If (Pos1 < 1) or (Pos1 + 1 > Length(B)) Then
    Result := 0
  Else
    Result := Ord(B[Pos1]) + 256 * Ord(B[Pos1 + 1]);
  End;

Function SplitSemi(Const S: String): TStringList;
  Var
    p: Integer;
    T: String;

  Begin
  Result := TStringList.Create;
  T := S;
  Repeat
    p := Pos(';', T);
    If p = 0 Then
      Begin
      Result.Add(T);
      Break;
      End;
    Result.Add(Copy(T, 1, p - 1));
    T := Copy(T, p + 1, Length(T));
  Until False;
  End;

Function PadRight(Const S: String; W: Integer): String;
  Begin
  If Length(S) >= W Then
    Result := Copy(S, 1, W)
  Else
    Result := S + StringOfChar(' ', W - Length(S));
  End;

{ words fitted into lines of at most W characters }
Function WrapWords(Const S: String; W: Integer): TStringList;
  Var
    Words: TStringList;
    i: Integer;
    Cur: String;

  Begin
  Result := TStringList.Create;
  Words := TStringList.Create;
  Try
    Words.Delimiter := ' ';
    Words.StrictDelimiter := True;
    Words.DelimitedText := Trim(S);
    Cur := '';
    For i := 0 to Words.Count - 1 Do
      Begin
      If Words[i] = '' Then
        Continue;
      If Cur = '' Then
        Cur := Words[i]
      Else
        If Length(Cur) + 1 + Length(Words[i]) <= W Then
          Cur := Cur + ' ' + Words[i]
        Else
          Begin
          Result.Add(Cur);
          Cur := Words[i];
          End;
      End;
    If Cur <> '' Then
      Result.Add(Cur);
  Finally
    Words.Free;
  End;
  End;

Function PadCentre(Const S: String; W: Integer): String;
  Var
    n: Integer;

  Begin
  If Length(S) >= W Then
    Result := Copy(S, 1, W)
  Else
    Begin
    n := (W - Length(S)) div 2;
    Result := StringOfChar(' ', n) + S + StringOfChar(' ', W - Length(S) - n);
    End;
  End;

{ a number in a column; an overflow is stars around the decimal point, as TRANSFORM shows it }
Function RepNum(N: Double; W, D: Integer): String;
  Begin
  Result := NumToText(N, W, D);
  If (Result <> '') and (Result[1] = '*') and (D > 0) and (W > D + 1) Then
    Result := StringOfChar('*', W - D - 1) + '.' + StringOfChar('*', D);
  End;

Function PadLeft(Const S: String; W: Integer): String;
  Begin
  If Length(S) >= W Then
    Result := Copy(S, 1, W)
  Else
    Result := StringOfChar(' ', W - Length(S)) + S;
  End;

{ the value of a group expression as the group header shows it }
Function GroupText(Const V: TXVal): String;
  Begin
  Case V.Kind Of
    xkChar: Result := V.S;
    xkNum: Result := NumToText(V.N, V.W, V.D);
    xkDate: Result := DateToText(Round(V.N));
    xkLogic: If V.B Then Result := 'T' Else Result := 'F';
  Else
    Result := '';
  End;
  End;

Procedure TXInterp.ReportForm(S: TXStmt);
  Var
    A: TArea;
    It: TIter;
    Fn, Frm, Txt, Buf, Margin, Heading, RowS: String;
    Exprs: Array of String;
    Cols: Array of TRepCol;
    Tot: Array[0..2] of Array of Double;       { 0 report, 1 group, 2 subgroup }
    PageHdr: TStringList;
    GExpr, SExpr: TXNode;
    GHdr, SHdr: String;
    Width, Lpp, LMargin, RMargin, NCols, Page, Left, i, k, p, nExpr: Integer;
    Dbl, Summary, Plain, NoCon, ToPrinter, Any, ToFile, FirstPass: Boolean;
    GKey, SKey, NewG, NewS: String;
    Pre: TStringList;
    GChg, SChg, HasTot: Boolean;
    V: TXVal;
    Ofs, Len: Integer;
    LineW: Integer;
    HasGroup: Boolean;
    Today: TDateTime;
    yy, mm, dd: Word;

  Procedure Emit(Const L: String);
    Begin
    Buf := Buf + #10 + L;
    Dec(Left);
    End;

  Function ExprAt(n: Integer): String;
    Begin
    If (n >= 0) and (n < Length(Exprs)) Then
      Result := Exprs[n]
    Else
      Result := '';
    End;

  Function Centre(Const L: String; W: Integer): String;
    Var
      n: Integer;

    Begin
    n := (W - Length(L)) div 2;
    If n < 0 Then
      n := 0;
    Result := StringOfChar(' ', n) + L;
    End;

  Procedure PageTop;
    Var
      r, h, j, c: Integer;
      L: String;
      HL: TStringList;

    Begin
    Inc(Page);
    Left := Lpp;
    If Not Plain Then
      Begin
      HL := WrapWords(Heading, Width - LMargin - 30);
      Try
        If HL.Count = 0 Then
          HL.Add('');
        For j := 0 to HL.Count - 1 Do
          Begin
          If j = 0 Then
            L := 'Page No.' + PadLeft(IntToStr(Page), 6)
          Else
            L := StringOfChar(' ', 14);
          If Heading <> '' Then
            L := L + ' ' + PadCentre(HL[j], Width - LMargin - 30);
          Emit(Margin + L);
          End;
      Finally
        HL.Free;
      End;
      Emit(Margin + DateToText(CivilToJD(yy, mm, dd)));
      End;
    For j := 0 to PageHdr.Count - 1 Do
      Emit(Margin + Centre(PageHdr[j], Width - LMargin));
    Emit(Margin);
    h := 0;
    For c := 0 to High(Cols) Do
      If Length(Cols[c].Hdr) > h Then
        h := Length(Cols[c].Hdr);
    For r := 0 to h - 1 Do
      Begin
      L := '';
      For c := 0 to High(Cols) Do
        Begin
        If c > 0 Then
          L := L + ' ';
        If r < Length(Cols[c].Hdr) Then
          Txt := Cols[c].Hdr[r]
        Else
          Txt := '';
        If Cols[c].IsNum Then
          L := L + PadLeft(Txt, Cols[c].W)
        Else
          L := L + PadRight(Txt, Cols[c].W);
        End;
      Emit(Margin + L);
      End;
    Emit(Margin);
    Emit(Margin);
    End;

  Procedure Need(n: Integer);
    Begin
    If (Left < n) and Not Plain Then
      PageTop;
    End;

  Function RowText: String;
    Var
      c, j: Integer;
      T: String;
      Vv: TXVal;

    Begin
    Result := '';
    For c := 0 to High(Cols) Do
      Begin
      If c > 0 Then
        Result := Result + ' ';
      Vv := EvalN(Cols[c].Expr);
      Case Vv.Kind Of
        xkNum: T := RepNum(Vv.N, Cols[c].W, Cols[c].D);
        xkDate: T := DateToText(Round(Vv.N));
        xkLogic: If Vv.B Then T := 'T' Else T := 'F';
        xkChar: T := Vv.S;
      Else
        T := '';
      End;
      If Vv.Kind = xkNum Then
        Result := Result + PadLeft(T, Cols[c].W)
      Else
        Result := Result + PadRight(T, Cols[c].W);
      If Cols[c].Tot and (Vv.Kind = xkNum) Then
        For j := 0 to 2 Do
          Tot[j][c] := Tot[j][c] + Vv.N;
      End;
    End;

  Function TotLine(Lv: Integer): String;
    Var
      c: Integer;

    Begin
    Result := '';
    For c := 0 to High(Cols) Do
      Begin
      If c > 0 Then
        Result := Result + ' ';
      If Cols[c].Tot Then
        Result := Result + PadLeft(RepNum(Tot[Lv][c], Cols[c].W, Cols[c].D), Cols[c].W)
      Else
        Result := Result + StringOfChar(' ', Cols[c].W);
      End;
    End;

  Procedure ClearTot(Lv: Integer);
    Var
      c: Integer;

    Begin
    For c := 0 to High(Cols) Do
      Tot[Lv][c] := 0;
    End;

  Procedure AddSub;
    Begin
    If HasTot Then
      Begin
      Pre.Add(Margin + '* Subsubtotal *');
      Pre.Add(Margin + TotLine(2));
      End;
    ClearTot(2);
    End;

  Procedure AddGroup;
    Begin
    If HasTot Then
      Begin
      Pre.Add(Margin + '** Subtotal **');
      Pre.Add(Margin + TotLine(1));
      End;
    ClearTot(1);
    End;

  { the lines in Pre go out together: a page is started first when they do not fit }
  Procedure FlushPre(Extra: Integer);
    Var
      j: Integer;

    Begin
    Need(Pre.Count + Extra);
    For j := 0 to Pre.Count - 1 Do
      Emit(Pre[j]);
    Pre.Clear;
    End;

  Begin
  A := NeedUsed(Cur);
  Fn := EvalStr(S.E[0]);
  If (DefaultDir <> '') and (ExtractFilePath(Fn) = '') Then
    Fn := IncludeTrailingPathDelimiter(DefaultDir) + Fn;
  Frm := ReadWholeFile(Fn);
  If Frm = '' Then
    Frm := ReadWholeFile(Fn + '.frm');
  If Frm = '' Then
    Frm := ReadWholeFile(Fn + '.FRM');
  If Frm = '' Then
    XError('Cannot open the report form ' + Fn, 1);
  If (Length(Frm) < 1990) or (FrmWord(Frm, 1) <> 2) Then
    XError('Not a report form: ' + Fn, 1);
  { the expressions }
  nExpr := 0;
  SetLength(Exprs, 55);
  For i := 0 to 54 Do
    Begin
    Len := FrmWord(Frm, 5 + 2 * i);
    Ofs := FrmWord(Frm, 115 + 2 * i);
    If Len > 0 Then
      Begin
      Txt := Copy(Frm, 225 + Ofs, Len);
      p := Pos(#0, Txt);
      If p > 0 Then
        Txt := Copy(Txt, 1, p - 1);
      Exprs[i] := Txt;
      End
    Else
      Exprs[i] := '';
    End;
  Width := FrmWord(Frm, 1965 + 10);
  Lpp := FrmWord(Frm, 1965 + 12);
  LMargin := FrmWord(Frm, 1965 + 14);
  RMargin := FrmWord(Frm, 1965 + 16);
  NCols := FrmWord(Frm, 1965 + 18);
  Dbl := UpCase(Frm[1965 + 20]) = 'Y';
  Summary := (UpCase(Frm[1965 + 21]) = 'Y') or (Pos(' SUMMARY ', S.Opts) > 0);
  Plain := ((Ord(Frm[1965 + 23]) and 4) <> 0) or (Pos(' PLAIN ', S.Opts) > 0);
  NoCon := Pos(' NOCONSOLE ', S.Opts) > 0;
  ToPrinter := Pos(' PRINTER ', S.Opts) > 0;
  ToFile := S.ToE <> Nil;
  Margin := StringOfChar(' ', LMargin);
  PageHdr := SplitSemi(ExprAt(FrmWord(Frm, 1965)));
  If (PageHdr.Count = 1) and (PageHdr[0] = '') Then
    PageHdr.Clear;
  Heading := '';
  If S.ExtraE <> Nil Then
    Heading := EvalStr(S.ExtraE);
  GHdr := ExprAt(FrmWord(Frm, 1965 + 6));
  SHdr := ExprAt(FrmWord(Frm, 1965 + 8));
  GExpr := Nil;
  SExpr := Nil;
  If ExprAt(FrmWord(Frm, 1965 + 2)) <> '' Then
    GExpr := ParseExpression(ExprAt(FrmWord(Frm, 1965 + 2)));
  If ExprAt(FrmWord(Frm, 1965 + 4)) <> '' Then
    SExpr := ParseExpression(ExprAt(FrmWord(Frm, 1965 + 4)));
  HasGroup := GExpr <> Nil;
  { the columns }
  SetLength(Cols, 0);
  For i := 1 to 24 Do
    Begin
    p := 1665 + 12 * i;
    If FrmWord(Frm, p) = 0 Then
      Continue;
    k := Length(Cols);
    SetLength(Cols, k + 1);
    Cols[k].W := FrmWord(Frm, p);
    Cols[k].D := FrmWord(Frm, p + 6);
    Cols[k].Tot := UpCase(Frm[p + 5]) = 'Y';
    Cols[k].Expr := ParseExpression(ExprAt(FrmWord(Frm, p + 8)));
    With SplitSemi(ExprAt(FrmWord(Frm, p + 10))) Do
      Begin
      SetLength(Cols[k].Hdr, Count);
      For p := 0 to Count - 1 Do
        Cols[k].Hdr[p] := Strings[p];
      Free;
      End;
    End;
  HasTot := False;
  For k := 0 to High(Cols) Do
    If Cols[k].Tot Then
      HasTot := True;
  For k := 0 to 2 Do
    Begin
    SetLength(Tot[k], Length(Cols));
    ClearTot(k);
    End;
  DecodeDate(Date, yy, mm, dd);
  Pre := TStringList.Create;
  Buf := '';
  Page := 0;
  Left := 0;
  Any := False;
  GKey := '';
  SKey := '';
  IterStart(Self, S, A, True, It);
  { the type of a column is known from its value in the first record }
  For k := 0 to High(Cols) Do
    Cols[k].IsNum := EvalN(Cols[k].Expr).Kind = xkNum;
  While IterNext(Self, S, A, It) Do
    Begin
    If Not Any Then
      PageTop;
    NewG := '';
    NewS := '';
    If GExpr <> Nil Then
      NewG := GroupText(EvalN(GExpr));
    If SExpr <> Nil Then
      NewS := GroupText(EvalN(SExpr));
    GChg := (GExpr <> Nil) and (Not Any or (NewG <> GKey));
    SChg := (SExpr <> Nil) and (Not Any or (NewS <> SKey));
    If Any Then
      Begin
      If (SExpr <> Nil) and (GChg or SChg) Then
        AddSub;
      If GChg Then
        AddGroup;
      End;
    If GChg Then
      Begin
      Pre.Add(Margin);
      Pre.Add(Margin + '** ' + GHdr + ' ' + NewG);
      End;
    If SChg Then
      Begin
      Pre.Add(Margin);
      Pre.Add(Margin + '* ' + SHdr + ' ' + NewS);
      End;
    GKey := NewG;
    SKey := NewS;
    Any := True;
    RowS := RowText;
    FlushPre(0);
    If Not Summary Then
      Begin
      Need(1);
      Emit(Margin + RowS);
      If Dbl and (Left > 0) Then
        Emit('');
      End;
    End;
  If Not Any Then
    PageTop
  Else
    Begin
    If SExpr <> Nil Then
      AddSub;
    If GExpr <> Nil Then
      AddGroup;
    End;
  If HasTot Then
    Begin
    Pre.Add(Margin + '*** Total ***');
    Pre.Add(Margin + TotLine(0));
    End;
  Need(2);                                       { the end of the report is not held to the page length }
  For i := 0 to Pre.Count - 1 Do
    Emit(Pre[i]);
  Pre.Clear;
  Buf := Buf + #10;
  If Not NoCon Then
    Begin
    Txt := Buf;
    While Txt <> '' Do
      Begin
      p := Pos(#10, Txt);
      If p = 0 Then
        Begin
        PutText(Txt);
        Break;
        End;
      PutText(Copy(Txt, 1, p - 1));
      NewLine;
      Txt := Copy(Txt, p + 1, Length(Txt));
      End;
    End;
  If ToFile Then
    Begin
    Txt := EvalStr(S.ToE);
    If ExtractFileExt(Txt) = '' Then
      Txt := Txt + '.txt';
    If (DefaultDir <> '') and (ExtractFilePath(Txt) = '') Then
      Txt := IncludeTrailingPathDelimiter(DefaultDir) + Txt;
    WriteWholeFile(Txt, Buf + #26);
    End;
  PageHdr.Free;
  Pre.Free;
  End;

{ LABEL FORM: a dBase III / Clipper .LBL file is 1034 bytes:
     2  remarks, 60 bytes (positions count from 1)
    62  height, 64 width, 66 left margin, 68 lines between labels, 70 spaces between labels, 72 labels across (words)
    74  the label lines, 60 bytes each, up to 16: expressions }
Procedure TXInterp.LabelForm(S: TXStmt);
  Var
    A: TArea;
    It: TIter;
    Fn, Frm, Txt, Buf, Margin, Ln: String;
    Lines: Array of TXNode;
    Band: Array of Array of String;
    Height, Width, LMargin, Between, Spaces, Across, i, j, n, p: Integer;
    NoCon: Boolean;

  Procedure FlushBand(Full: Boolean);
    Var
      l, c: Integer;
      Row, Cell: String;
      Out_: Array of String;
      m: Integer;

    Begin
    If n = 0 Then
      Exit;
    SetLength(Out_, 0);
    For l := 0 to Height - 1 Do
      Begin
      Row := Margin;
      For c := 0 to n - 1 Do
        Begin
        Cell := Copy(Band[c][l], 1, Width);
        If c = Across - 1 Then
          Row := Row + TrimRight(Cell)
        Else
          Row := Row + PadRight(Cell, Width) + StringOfChar(' ', Spaces);
        End;
      If TrimRight(Row) = '' Then
        Continue;                                  { a line with nothing in it is left out }
      SetLength(Out_, Length(Out_) + 1);
      Out_[High(Out_)] := Row;
      End;
    For l := 0 to High(Out_) Do
      Buf := Buf + Out_[l] + #10;
    If Full Then
      For l := 1 to Between + Height - Length(Out_) Do
        Buf := Buf + #10;
    n := 0;
    End;

  Begin
  A := NeedUsed(Cur);
  Fn := EvalStr(S.E[0]);
  If (DefaultDir <> '') and (ExtractFilePath(Fn) = '') Then
    Fn := IncludeTrailingPathDelimiter(DefaultDir) + Fn;
  Frm := ReadWholeFile(Fn);
  If Frm = '' Then
    Frm := ReadWholeFile(Fn + '.lbl');
  If Frm = '' Then
    Frm := ReadWholeFile(Fn + '.LBL');
  If Frm = '' Then
    XError('Cannot open the label form ' + Fn, 1);
  If Length(Frm) < 1034 Then
    XError('Not a label form: ' + Fn, 1);
  Height := FrmWord(Frm, 62);
  Width := FrmWord(Frm, 64);
  LMargin := FrmWord(Frm, 66);
  Between := FrmWord(Frm, 68);
  Spaces := FrmWord(Frm, 70);
  Across := FrmWord(Frm, 72);
  If Across < 1 Then
    Across := 1;
  If Height > 16 Then
    Height := 16;
  Margin := StringOfChar(' ', LMargin);
  SetLength(Lines, Height);
  For i := 0 to Height - 1 Do
    Begin
    Ln := Copy(Frm, 74 + 60 * i, 60);
    p := Pos(#0, Ln);
    If p > 0 Then
      Ln := Copy(Ln, 1, p - 1);
    Ln := TrimRight(Ln);
    If Ln = '' Then
      Lines[i] := Nil
    Else
      Lines[i] := ParseExpression(Ln);
    End;
  NoCon := Pos(' NOCONSOLE ', S.Opts) > 0;
  SetLength(Band, Across);
  For i := 0 to Across - 1 Do
    SetLength(Band[i], Height);
  n := 0;
  Buf := '';
  IterStart(Self, S, A, True, It);
  While IterNext(Self, S, A, It) Do
    Begin
    For j := 0 to Height - 1 Do
      If Lines[j] = Nil Then
        Band[n][j] := ''
      Else
        Band[n][j] := ValToText(EvalN(Lines[j]));
    Inc(n);
    If n = Across Then
      FlushBand(True);
    End;
  FlushBand(False);
  If Not NoCon Then
    Begin
    Txt := Buf;
    While Txt <> '' Do
      Begin
      p := Pos(#10, Txt);
      If p = 0 Then
        Begin
        PutText(Txt);
        Break;
        End;
      PutText(Copy(Txt, 1, p - 1));
      NewLine;
      Txt := Copy(Txt, p + 1, Length(Txt));
      End;
    End;
  If S.ToE <> Nil Then
    Begin
    Txt := EvalStr(S.ToE);
    If ExtractFileExt(Txt) = '' Then
      Txt := Txt + '.txt';
    If (DefaultDir <> '') and (ExtractFilePath(Txt) = '') Then
      Txt := IncludeTrailingPathDelimiter(DefaultDir) + Txt;
    WriteWholeFile(Txt, Buf + #26);
    End;
  End;

{ CREATE REPORT / CREATE LABEL name [FROM table] [HEADING text] [TOTAL fields]
  Builds a .FRM / .LBL from the fields of a table (the one in the work area when there is no FROM): a column or a
  label line for each field.  There is no designer; the files come out in the layout REPORT FORM and LABEL FORM read. }
Procedure PutWord(Var B: AnsiString; Pos0, V: Integer);
  Begin
  B[Pos0 + 1] := Chr(V and 255);
  B[Pos0 + 2] := Chr((V shr 8) and 255);
  End;

Procedure TXInterp.CreateForm(S: TXStmt);
  Var
    A, Own: TArea;
    Fn, Tbl, Heading, B, Nm, Ext: String;
    Exprs: Array of String;
    i, k, n, Off, W, D, MaxW, Cols: Integer;
    IsReport: Boolean;
    Err: String;

  Function FieldWidth(Idx: Integer): Integer;
    Begin
    Case A.FieldType(Idx) Of
      'D': Result := 8;
      'L': Result := 1;
      'M', 'G', 'P': Result := 10;
    Else
      Result := A.FieldLen(Idx);
    End;
    End;

  Function Wanted(Const N: String): Boolean;
    Var
      j: Integer;

    Begin
    Result := False;
    For j := 0 to High(S.Names) Do
      If UpperCase(S.Names[j]) = UpperCase(N) Then
        Result := True;
    End;

  Procedure AddExpr(Const E: String);
    Begin
    SetLength(Exprs, Length(Exprs) + 1);
    Exprs[High(Exprs)] := E;
    End;

  Begin
  IsReport := Pos(' REPORT ', S.Opts) > 0;
  Fn := EvalStr(S.ToE);
  If IsReport Then Ext := '.frm' Else Ext := '.lbl';
  If ExtractFileExt(Fn) = '' Then
    Fn := Fn + Ext;
  If (DefaultDir <> '') and (ExtractFilePath(Fn) = '') Then
    Fn := IncludeTrailingPathDelimiter(DefaultDir) + Fn;
  Own := Nil;
  If S.ExtraE <> Nil Then
    Begin
    Tbl := EvalStr(S.ExtraE);
    If (DefaultDir <> '') and (ExtractFilePath(Tbl) = '') Then
      Tbl := IncludeTrailingPathDelimiter(DefaultDir) + Tbl;
    If (Length(Tbl) > 4) and (UpperCase(Copy(Tbl, Length(Tbl) - 3, 4)) = '.DBF') Then
      Tbl := Copy(Tbl, 1, Length(Tbl) - 4);
    Own := TArea.Create;
    Err := Own.Open(Tbl, 'CREATEFORM', False, False);
    If Err <> '' Then
      Begin
      Own.Free;
      XError(Err, 1);
      End;
    A := Own;
    End
  Else
    A := NeedUsed(Cur);
  Try
    SetLength(Exprs, 0);
    If IsReport Then
      Begin
      Heading := '';
      If S.E <> Nil Then
        If Length(S.E) > 0 Then
          Heading := EvalStr(S.E[0]);
      AddExpr(Heading);
      For i := 1 to 4 Do
        AddExpr('');
      Cols := A.FieldCount;
      If Cols > 25 Then
        Cols := 25;
      B := StringOfChar(#0, 1990);
      PutWord(B, 0, 2);
      PutWord(B, 1988, 2);
      W := 0;
      For i := 1 to Cols Do
        Begin
        Nm := UpperCase(A.FieldNameOf(i));
        AddExpr(Nm);
        AddExpr(Nm);
        k := 1664 + 12 * i;
        PutWord(B, k, FieldWidth(i));
        If A.FieldType(i) in ['N', 'F'] Then
          Begin
          PutWord(B, k + 6, A.FieldDec(i));
          If Wanted(Nm) Then
            B[k + 6] := 'Y';
          End;
        PutWord(B, k + 8, 3 + 2 * i);
        PutWord(B, k + 10, 4 + 2 * i);
        Inc(W, FieldWidth(i) + 1);
        End;
      PutWord(B, 1964 + 0, 0);
      PutWord(B, 1964 + 2, 1);
      PutWord(B, 1964 + 4, 2);
      PutWord(B, 1964 + 6, 3);
      PutWord(B, 1964 + 8, 4);
      If W + 8 > 80 Then
        PutWord(B, 1964 + 10, W + 8)
      Else
        PutWord(B, 1964 + 10, 80);
      PutWord(B, 1964 + 12, 58);
      PutWord(B, 1964 + 14, 8);
      PutWord(B, 1964 + 16, 0);
      PutWord(B, 1964 + 18, Cols);
      End
    Else
      Begin
      B := StringOfChar(#0, 1034);
      n := A.FieldCount;
      If n > 16 Then
        n := 16;
      MaxW := 0;
      For i := 1 to n Do
        Begin
        If FieldWidth(i) > MaxW Then
          MaxW := FieldWidth(i);
        If A.FieldType(i) in ['N', 'F'] Then
          Nm := 'LTrim(Str(' + UpperCase(A.FieldNameOf(i)) + '))'
        Else
          If A.FieldType(i) = 'D' Then
            Nm := 'DToC(' + UpperCase(A.FieldNameOf(i)) + ')'
          Else
            If A.FieldType(i) = 'L' Then
              Nm := 'IIF(' + UpperCase(A.FieldNameOf(i)) + ',"T","F")'
            Else
              Nm := 'Trim(' + UpperCase(A.FieldNameOf(i)) + ')';
        Nm := Copy(Nm, 1, 59);
        For k := 1 to Length(Nm) Do
          B[73 + 60 * (i - 1) + k] := Nm[k];
        End;
      PutWord(B, 61, n);
      PutWord(B, 63, MaxW);
      PutWord(B, 65, 0);
      PutWord(B, 67, 1);
      PutWord(B, 69, 1);
      PutWord(B, 71, 1);
      Nm := ExtractFileName(Fn);
      For k := 1 to Length(Nm) do
        If k <= 60 Then
          B[1 + k] := Nm[k];
      End;
    If IsReport Then
      Begin
      Off := 0;
      For i := 0 to High(Exprs) Do
        Begin
        If i > 54 Then
          Break;
        If Exprs[i] <> '' Then
          PutWord(B, 4 + 2 * i, Length(Exprs[i]) + 1);
        PutWord(B, 114 + 2 * i, Off);
        For k := 1 to Length(Exprs[i]) Do
          B[224 + Off + k] := Exprs[i][k];
        Inc(Off, Length(Exprs[i]) + 1);
        End;
      End;
    If Not WriteWholeFile(Fn, B) Then
      XError('Cannot create ' + Fn, 1);
  Finally
    If Own <> Nil Then
      Own.Free;
  End;
  End;
