{ xbbrowse.inc - BROWSE (a grid of records) and EDIT / CHANGE (one record as a form).  Included by XBRun. }

Function FieldNode(Const Nm: String): TXNode;
  Begin
  Result := TXNode.Create;
  Result.Kind := nkName;
  Result.Name := Nm;
  End;

{ the text a field shows in a BROWSE cell }
Function CellText(A: TArea; k: Integer): String;
  Var
    V: TXVal;

  Begin
  If A.FieldType(k) in ['M', 'G', 'P'] Then
    Begin
    If Trim(A.MemoText(k)) = '' Then Result := 'memo' Else Result := 'MEMO';
    Exit;
    End;
  V := A.GetFieldVal(k);
  Case V.Kind Of
    xkChar: Result := V.S;
    xkNum: Result := NumToText(V.N, A.FieldLen(k), A.FieldDec(k));
    xkDate: Result := DateToText(Round(V.N));
    xkLogic: If V.B Then Result := 'T' Else Result := 'F';
  Else
    Result := '';
  End;
  End;

Procedure TXInterp.BrowseCmd(S: TXStmt);
  Const
    Hint = ' Arrows move  Enter/type = change  Ins = add  Del = delete/recall  Esc = leave ';

  Var
    A: TArea;
    Flds: TIntArr;
    Wid: Array of Integer;
    i, k, H, ColIdx, FirstCol, CurRow, Key, X, Used, nVis, Action: Integer;
    TopRec, CurRec, r: LongInt;
    Recs: Array of LongInt;
    NoAppend, NoEdit, NoDelete, Done: Boolean;
    G: TGetItem;
    Txt: String;
    Attr: Byte;
    Saved: Integer;

  Function NextRec(Rec: LongInt): LongInt;
    Begin
    A.GoRec(Rec);
    SkipF(Self, A, 1);
    If A.Eof Then Result := 0 Else Result := A.RecNo;
    End;

  Function PrevRec(Rec: LongInt): LongInt;
    Begin
    A.GoRec(Rec);
    SkipF(Self, A, -1);
    If A.Bof or (A.RecNo = Rec) Then Result := 0 Else Result := A.RecNo;
    End;

  Procedure Layout;                              { which columns are on the screen }
    Var
      q: Integer;

    Begin
    If ColIdx < FirstCol Then
      FirstCol := ColIdx;
    Repeat
      Used := 2;
      nVis := 0;
      For q := FirstCol to High(Flds) Do
        Begin
        If (Used + Wid[q] > Scr.Cols) and (nVis > 0) Then
          Break;
        Inc(Used, Wid[q] + 1);
        Inc(nVis);
        End;
      If (ColIdx >= FirstCol + nVis) and (FirstCol < High(Flds)) Then
        Inc(FirstCol)
      Else
        Break;
    Until False;
    End;

  Procedure Draw;
    Var
      row, j, cx: Integer;
      T: String;
      Del: Boolean;

    Begin
    Layout;
    H := Scr.Rows - 3;
    SetLength(Recs, H);
    r := TopRec;
    For row := 0 to H - 1 Do
      Begin
      Recs[row] := r;
      If r <> 0 Then
        r := NextRec(r);
      End;
    { headings }
    Scr.Put(0, 0, StringOfChar(' ', Scr.Cols), Scr.Standard or 8);
    cx := 2;
    For j := FirstCol to FirstCol + nVis - 1 Do
      Begin
      T := Copy(UpperS(A.FieldNameOf(Flds[j])) + StringOfChar(' ', Wid[j]), 1, Wid[j]);
      Scr.Put(0, cx, T, Scr.Standard or 8);
      Inc(cx, Wid[j] + 1);
      End;
    For row := 0 to H - 1 Do
      Begin
      Scr.Put(row + 1, 0, StringOfChar(' ', Scr.Cols), Scr.Standard);
      If Recs[row] = 0 Then
        Continue;
      A.GoRec(Recs[row]);
      Del := A.DB^.IsDeleted(Recs[row]);
      If Del Then
        Scr.Put(row + 1, 0, '*', Scr.Standard);
      cx := 2;
      For j := FirstCol to FirstCol + nVis - 1 Do
        Begin
        T := CellText(A, Flds[j]);
        If A.FieldType(Flds[j]) = 'N' Then
          T := StringOfChar(' ', Wid[j]) + T
        Else
          T := T + StringOfChar(' ', Wid[j]);
        If A.FieldType(Flds[j]) = 'N' Then
          T := Copy(T, Length(T) - Wid[j] + 1, Wid[j])
        Else
          T := Copy(T, 1, Wid[j]);
        If (row = CurRow) and (j = ColIdx) Then
          Attr := Scr.Enhanced
        Else
          Attr := Scr.Standard;
        Scr.Put(row + 1, cx, T, Attr);
        Inc(cx, Wid[j] + 1);
        End;
      End;
    A.GoRec(CurRec);
    Txt := ' BROWSE   ' + A.Alias + '   Record : ' + IntToStr(CurRec) + ' of ' + IntToStr(A.RecCount);
    If A.DB^.IsDeleted(CurRec) Then
      Txt := Txt + '   (deleted)';
    Scr.Put(Scr.Rows - 2, 0, Copy(Txt + StringOfChar(' ', Scr.Cols), 1, Scr.Cols), 12);
    Scr.Put(Scr.Rows - 1, 0, Copy(Hint + StringOfChar(' ', Scr.Cols), 1, Scr.Cols), $70);
    cx := 2;
    For j := FirstCol to ColIdx - 1 Do
      Inc(cx, Wid[j] + 1);
    Scr.GoTo_(CurRow + 1, cx);
    End;

  Procedure CellEdit(First: Integer);
    Var
      cx, j: Integer;
      Nd: TXNode;
      Act, K2: Integer;

    Begin
    If NoEdit or (A.FieldType(Flds[ColIdx]) in ['M', 'G', 'P', 'B', '0']) Then
      Exit;
    cx := 2;
    For j := FirstCol to ColIdx - 1 Do
      Inc(cx, Wid[j] + 1);
    Nd := FieldNode(UpperS(A.FieldNameOf(Flds[ColIdx])));
    G := TGetItem.Create;
    Try
      G.Row := CurRow + 1;
      G.Col := cx;
      G.Target := Nd;
      G.Attr := Scr.Enhanced;
      A.GoRec(CurRec);
      GetLoad(G);
      If First >= 0 Then
        Act := GetKeyHandle(G, First)
      Else
        Act := 0;
      If Act = 0 Then
        Repeat
          GetShow(G, True);
          Scr.GoTo_(G.Row, G.Col + G.Pos - 1);
          K2 := Scr.Key(-1);
          Act := GetKeyHandle(G, K2);
        Until Act <> 0;
      If Act <> 4 Then
        Begin
        If GetFinish(G) Then
          If (Act = 1) and (ColIdx < High(Flds)) Then
            Inc(ColIdx);
        End;
    Finally
      G.Free;
      Nd.Free;
    End;
    End;

  Begin
  A := NeedUsed(InArea(Self, S));
  Screen;
  NoAppend := Pos(' NOAPPEND ', S.Opts) > 0;
  NoEdit := Pos(' NOEDIT ', S.Opts) > 0;
  NoDelete := Pos(' NODELETE ', S.Opts) > 0;
  Flds := FieldSubset(A, S);
  If Length(Flds) = 0 Then
    Exit;
  SetLength(Wid, Length(Flds));
  For i := 0 to High(Flds) Do
    Begin
    Wid[i] := A.FieldLen(Flds[i]);
    If A.FieldType(Flds[i]) in ['M', 'G', 'P'] Then
      Wid[i] := 4;
    If Length(A.FieldNameOf(Flds[i])) > Wid[i] Then
      Wid[i] := Length(A.FieldNameOf(Flds[i]));
    If Wid[i] > 30 Then
      Wid[i] := 30;
    End;
  Saved := CurArea;
  Scr.Clear(Scr.Standard);
  If A.Eof or (A.RecNo < 1) Then
    Begin
    GoTopF(Self, A);
    If A.Eof Then
      Begin
      If NoAppend Then
        Exit;
      A.ReadBlank;
      A.DB^.AppendRecord;
      A.GoRec(A.RecCount);
      End;
    End;
  CurRec := A.RecNo;
  TopRec := CurRec;
  CurRow := 0;
  ColIdx := 0;
  FirstCol := 0;
  Done := False;
  Repeat
    Draw;
    Key := Scr.Key(-1);
    Case Key Of
      27, 23: Done := True;
      24:
        Begin
        r := NextRec(CurRec);
        If r <> 0 Then
          Begin
          CurRec := r;
          If CurRow < H - 1 Then
            Inc(CurRow)
          Else
            TopRec := NextRec(TopRec);
          End;
        End;
      5:
        Begin
        r := PrevRec(CurRec);
        If r <> 0 Then
          Begin
          CurRec := r;
          If CurRow > 0 Then
            Dec(CurRow)
          Else
            TopRec := r;
          End;
        End;
      3:
        Begin
        For k := 1 to H - 1 Do
          Begin
          r := NextRec(CurRec);
          If r = 0 Then Break;
          CurRec := r;
          End;
        TopRec := CurRec;                          { the window starts at the new record }
        CurRow := 0;
        End;
      18:
        Begin
        For k := 1 to H - 1 Do
          Begin
          r := PrevRec(CurRec);
          If r = 0 Then Break;
          CurRec := r;
          End;
        TopRec := CurRec;
        CurRow := 0;
        End;
      19: If ColIdx > 0 Then Dec(ColIdx);
      4, 9: If ColIdx < High(Flds) Then Inc(ColIdx);
      271: If ColIdx > 0 Then Dec(ColIdx);
      1: ColIdx := 0;
      6: ColIdx := High(Flds);
      13: CellEdit(-1);
      7:
        If Not NoDelete Then
          Begin
          A.GoRec(CurRec);
          If A.DB^.IsDeleted(CurRec) Then
            A.DB^.UnDeleteRecord(CurRec)
          Else
            A.DB^.DeleteRecord(CurRec);
          A.RefreshRecord;
          End;
      22, 14:
        If Not NoAppend Then
          Begin
          A.ReadBlank;
          A.DB^.AppendRecord;
          A.GoRec(A.RecCount);
          CurRec := A.RecNo;
          { show it at the bottom of the window }
          TopRec := CurRec;
          CurRow := 0;
          For k := 1 to H - 1 Do
            Begin
            r := PrevRec(TopRec);
            If r = 0 Then Break;
            TopRec := r;
            Inc(CurRow);
            End;
          ColIdx := 0;
          End;
    Else
      If (Key >= 32) and (Key < 256) Then
        CellEdit(Key);
    End;
  Until Done;
  A.GoRec(CurRec);
  CurArea := Saved;
  Scr.GoTo_(Scr.Rows - 1, 0);
  Scr.Flush;
  OutCol := 0;
  End;

{ EDIT / CHANGE: one record as a form, PgDn and PgUp change the record }
Procedure TXInterp.EditCmd(S: TXStmt);
  Var
    A: TArea;
    Flds: TIntArr;
    Nodes: TList;
    i, Row, MaxF: Integer;
    G: TGetItem;
    Nd: TXNode;
    Done: Boolean;
    LW, Dummy: Integer;
    Rec: LongInt;
    Txt: String;
    Single: Boolean;

  Begin
  A := NeedUsed(InArea(Self, S));
  Screen;
  Flds := FieldSubset(A, S);
  If Length(Flds) = 0 Then
    Exit;
  Single := S.Scope = scRecord;
  If Single Then
    A.GoRec(Round(EvalN(S.ScopeE).N))
  Else
    If A.Eof or (A.RecNo < 1) Then
      GoTopF(Self, A);
  If A.Eof Then
    XError('No record to edit', 1);
  LW := 0;
  For i := 0 to High(Flds) Do
    If Length(A.FieldNameOf(Flds[i])) > LW Then
      LW := Length(A.FieldNameOf(Flds[i]));
  MaxF := Scr.Rows - 3;
  Nodes := TList.Create;
  Try
    Repeat
      Done := False;
      Scr.Clear(Scr.Standard);
      Rec := A.RecNo;
      Txt := ' EDIT   ' + A.Alias + '   Record : ' + IntToStr(Rec) + ' of ' + IntToStr(A.RecCount);
      If A.DB^.IsDeleted(Rec) Then
        Txt := Txt + '   (deleted)';
      Scr.Put(Scr.Rows - 2, 0, Copy(Txt + StringOfChar(' ', Scr.Cols), 1, Scr.Cols), 12);
      Scr.Put(Scr.Rows - 1, 0, Copy(' Enter/Down = next  Up = previous  PgDn/PgUp = other record  Esc = leave ' +
              StringOfChar(' ', Scr.Cols), 1, Scr.Cols), $70);
      For i := 0 to High(Flds) Do
        Begin
        If i >= MaxF Then
          Break;
        Row := i;
        Scr.Put(Row, 1, Copy(UpperS(A.FieldNameOf(Flds[i])) + StringOfChar(' ', LW), 1, LW) + ' :', Scr.Standard);
        If A.FieldType(Flds[i]) in ['M', 'G', 'P', 'B', '0'] Then
          Scr.Put(Row, LW + 5, CellText(A, Flds[i]), Scr.Standard)
        Else
          Begin
          Nd := FieldNode(UpperS(A.FieldNameOf(Flds[i])));
          Nodes.Add(Nd);
          G := TGetItem.Create;
          G.Row := Row;
          G.Col := LW + 5;
          G.Target := Nd;
          G.Attr := -1;
          GetLoad(G);
          Gets.Add(G);
          GetShow(G, False);
          End;
        End;
      DoRead(False);
      Case Scr.LastKey Of
        3, 13:
          If Single Then
            Done := True
          Else
            Begin
            SkipF(Self, A, 1);
            If A.Eof Then
              Begin
              GoBottomF(Self, A);
              If Scr.LastKey = 13 Then Done := True;
              End;
            End;
        18:
          If Not Single Then
            SkipF(Self, A, -1);
      Else
        Done := True;
      End;
      For i := 0 to Nodes.Count - 1 Do
        TXNode(Nodes[i]).Free;
      Nodes.Clear;
    Until Done;
  Finally
    ClearGets;
    For i := 0 to Nodes.Count - 1 Do
      TXNode(Nodes[i]).Free;
    Nodes.Free;
  End;
  Scr.GoTo_(Scr.Rows - 1, 0);
  Scr.Flush;
  OutCol := 0;
  Dummy := 0;
  If Dummy = 1 Then;
  End;
