{ xbmodstru.inc - MODIFY STRUCTURE: a grid of the fields of the table in the work area.  Included by XBRun.

  Arrows move, Enter or a character changes a cell, Ins puts a new field before the current one, Ctrl-U removes a
  field, Ctrl-W saves and rebuilds the table, Esc leaves it as it was.  Fields keep their data by position, so a
  renamed field keeps its values; a changed type converts what it can.  The old files stay as .bak / .tbk. }

Type
  TModField = Record
    Name: String;
    Kind: Char;
    Len, Dec: Integer;
    Orig: Integer;                       { the field of the old table it came from, 0 for a new one }
    End;
  TModFields = Array of TModField;

{ the file Base.Ext (either case) moves to Base.BakExt, and Tmp.Ext takes its place }
Procedure ModSwap(Const Base, Tmp, Ext, BakExt: String);
  Var
    k: Integer;
    E, Old, New_: String;

  Begin
  For k := 0 to 1 Do
    Begin
    If k = 0 Then E := LowerCase(Ext) Else E := UpperCase(Ext);
    New_ := Tmp + '.' + E;
    If Not FileExists(New_) Then
      Continue;
    Old := Base + '.' + E;
    If FileExists(Old) Then
      Begin
      If FileExists(Base + '.' + BakExt) Then
        DeleteFile(Base + '.' + BakExt);
      If FileExists(Base + '.' + UpperCase(BakExt)) Then
        DeleteFile(Base + '.' + UpperCase(BakExt));
      RenameFile(Old, Base + '.' + BakExt);
      End;
    RenameFile(New_, Base + '.' + E);
    End;
  End;

Function ModCheck(Const F: TModFields; Out Msg: String): Boolean;
  Var
    i, j: Integer;
    c: Char;

  Begin
  Result := False;
  If Length(F) = 0 Then
    Begin
    Msg := 'A table needs at least one field';
    Exit;
    End;
  For i := 0 to High(F) Do
    Begin
    If F[i].Name = '' Then
      Begin
      Msg := 'Field ' + IntToStr(i + 1) + ' has no name';
      Exit;
      End;
    For j := 1 to Length(F[i].Name) Do
      Begin
      c := F[i].Name[j];
      If Not ((c in ['A'..'Z', '_']) or ((j > 1) and (c in ['0'..'9']))) Then
        Begin
        Msg := 'Bad field name: ' + F[i].Name;
        Exit;
        End;
      End;
    For j := 0 to i - 1 Do
      If F[j].Name = F[i].Name Then
        Begin
        Msg := 'Duplicate field name: ' + F[i].Name;
        Exit;
        End;
    If Not (F[i].Kind in ['C', 'N', 'F', 'D', 'L', 'M']) Then
      Begin
      Msg := 'Field type must be C, N, F, D, L or M (' + F[i].Name + ')';
      Exit;
      End;
    If (F[i].Kind = 'C') and ((F[i].Len < 1) or (F[i].Len > 254)) Then
      Begin
      Msg := 'Character width is 1 to 254 (' + F[i].Name + ')';
      Exit;
      End;
    If (F[i].Kind in ['N', 'F']) and ((F[i].Len < 1) or (F[i].Len > 19) or (F[i].Dec < 0) or
       ((F[i].Dec > 0) and (F[i].Dec > F[i].Len - 2))) Then
      Begin
      Msg := 'Numeric width is 1 to 19, decimals at most width - 2 (' + F[i].Name + ')';
      Exit;
      End;
    End;
  Result := True;
  End;

{ the value of an old field as the new field's type holds it }
Function ModConvert(Const V: TXVal; Const NF: TModField): TXVal;
  Var
    W0, D0: Integer;

  Begin
  Result := VNil;
  Case NF.Kind Of
    'C', 'M':
      Case V.Kind Of
        xkChar: Result := V;
        xkNum: Result := VChar(Trim(NumToText(V.N, V.W, V.D)));
        xkDate: Result := VChar(DateToText(Round(V.N)));
        xkLogic: If V.B Then Result := VChar('T') Else Result := VChar('F');
      End;
    'N', 'F':
      Case V.Kind Of
        xkNum: Result := V;
        xkChar: Result := VNum(TextToNum(V.S, W0, D0), NF.Dec);
      End;
    'D':
      Case V.Kind Of
        xkDate: Result := V;
        xkChar: Result := VDate(TextToDate(V.S));
      End;
    'L':
      If V.Kind = xkLogic Then
        Result := V;
  End;
  End;

Procedure TXInterp.ModifyStructure(S: TXStmt);
  Var
    A, T: TArea;
    F: TModFields;
    Orig: TModFields;
    i, j, Row, Col, Top, Key, H, n: Integer;
    Done, Save: Boolean;
    Msg, Base, Alias, Tmp, Err: String;
    Defs: TFieldDefs;
    V: TXVal;
    Rec: LongInt;

  Function CellStr(r, c: Integer): String;
    Begin
    Case c Of
      0: Result := F[r].Name;
      1: Result := F[r].Kind;
      2: Result := IntToStr(F[r].Len);
      3: Result := IntToStr(F[r].Dec);
    End;
    End;

  Procedure SetCell(r, c: Integer; Const Txt: String);
    Var
      k: Integer;

    Begin
    Case c Of
      0: F[r].Name := UpperCase(Trim(Txt));
      1:
        If Txt <> '' Then
          Begin
          k := Ord(UpCase(Txt[1]));
          If Chr(k) <> F[r].Kind Then
            Begin
            F[r].Kind := Chr(k);
            Case F[r].Kind Of
              'D': Begin F[r].Len := 8; F[r].Dec := 0; End;
              'L': Begin F[r].Len := 1; F[r].Dec := 0; End;
              'M': Begin F[r].Len := 10; F[r].Dec := 0; End;
              'C': Begin If F[r].Len > 254 Then F[r].Len := 254; F[r].Dec := 0; End;
            End;
            End;
          End;
      2: F[r].Len := StrToIntDef(Trim(Txt), F[r].Len);
      3: F[r].Dec := StrToIntDef(Trim(Txt), F[r].Dec);
    End;
    End;

  Function ColX(c: Integer): Integer;
    Begin
    Case c Of
      0: Result := 6;
      1: Result := 18;
      2: Result := 23;
      3: Result := 29;
    Else
      Result := 6;
    End;
    End;

  Function ColW(c: Integer): Integer;
    Begin
    Case c Of
      0: Result := 10;
      1: Result := 1;
      2: Result := 3;
    Else
      Result := 3;
    End;
    End;

  Procedure Draw;
    Var
      r, c, rr: Integer;
      Att: Byte;
      Txt: String;

    Begin
    H := Scr.Rows - 4;
    If Row < Top Then Top := Row;
    If Row >= Top + H Then Top := Row - H + 1;
    Scr.Clear(Scr.Standard);
    Scr.Put(0, 0, Copy(' MODIFY STRUCTURE   ' + Base + StringOfChar(' ', Scr.Cols), 1, Scr.Cols), 12);
    Scr.Put(1, 0, '  Field  Name        Type  Width  Dec', Scr.Standard or 8);
    For r := Top to Top + H - 1 Do
      Begin
      If r > High(F) Then
        Break;
      rr := r - Top + 2;
      Scr.Put(rr, 1, Format('%4d', [r + 1]), Scr.Standard);
      For c := 0 to 3 Do
        Begin
        If (r = Row) and (c = Col) Then Att := Scr.Enhanced Else Att := Scr.Standard;
        Txt := CellStr(r, c);
        Scr.Put(rr, ColX(c), Copy(Txt + StringOfChar(' ', 12), 1, ColW(c)), Att);
        End;
      End;
    Scr.Put(Scr.Rows - 2, 0, Copy(' ' + Msg + StringOfChar(' ', Scr.Cols), 1, Scr.Cols), 12);
    Scr.Put(Scr.Rows - 1, 0, Copy(' Ins = add  Ctrl-U = remove  Ctrl-W = save  Esc = abandon' +
      StringOfChar(' ', Scr.Cols), 1, Scr.Cols), $70);
    Scr.GoTo_(Row - Top + 2, ColX(Col));
    End;

  { edit one cell: First is the key that started it, or -1 for Enter }
  Procedure EditCell(First: Integer);
    Var
      Buf: String;
      K2: Integer;
      Fresh: Boolean;

    Begin
    Buf := CellStr(Row, Col);
    Fresh := First >= 0;
    If First >= 32 Then
      Begin
      Buf := Chr(First);
      Fresh := False;
      End;
    Repeat
      Scr.Put(Row - Top + 2, ColX(Col), Copy(Buf + StringOfChar(' ', 12), 1, ColW(Col)), Scr.Enhanced);
      Scr.GoTo_(Row - Top + 2, ColX(Col) + Length(Buf));
      If (First >= 32) and (Length(Buf) >= ColW(Col)) Then
        K2 := 13
      Else
        K2 := Scr.Key(-1);
      First := -1;
      Case K2 Of
        13, 9, 4, 24, 5:
          Begin
          SetCell(Row, Col, Buf);
          Break;
          End;
        27: Break;
        8, 127: If Buf <> '' Then SetLength(Buf, Length(Buf) - 1);
      Else
        If (K2 >= 32) and (K2 < 256) and (Length(Buf) < ColW(Col)) Then
          Buf := Buf + Chr(K2);
      End;
    Until False;
    End;

  Begin
  A := NeedUsed(Cur);
  Screen;
  n := A.FieldCount;
  SetLength(F, n);
  For i := 1 to n Do
    Begin
    F[i - 1].Name := UpperCase(A.FieldNameOf(i));
    F[i - 1].Kind := A.FieldType(i);
    F[i - 1].Len := A.FieldLen(i);
    F[i - 1].Dec := A.FieldDec(i);
    F[i - 1].Orig := i;
    End;
  Orig := Copy(F, 0, n);
  Base := A.FileName;
  Row := 0;
  Col := 0;
  Top := 0;
  Msg := '';
  Done := False;
  Save := False;
  Repeat
    Draw;
    Key := Scr.Key(-1);
    Msg := '';
    Case Key Of
      27: Done := True;
      23:
        If ModCheck(F, Msg) Then
          Begin
          Save := True;
          Done := True;
          End;
      24: If Row < High(F) Then Inc(Row);
      5: If Row > 0 Then Dec(Row);
      19, 271: If Col > 0 Then Dec(Col);
      4, 9: If Col < 3 Then Inc(Col);
      13: EditCell(-1);
      22:
        Begin
        SetLength(F, Length(F) + 1);
        For i := High(F) downto Row + 1 Do
          F[i] := F[i - 1];
        F[Row].Name := '';
        F[Row].Kind := 'C';
        F[Row].Len := 10;
        F[Row].Dec := 0;
        F[Row].Orig := 0;
        Col := 0;
        End;
      21:
        If Length(F) > 1 Then
          Begin
          For i := Row to High(F) - 1 Do
            F[i] := F[i + 1];
          SetLength(F, Length(F) - 1);
          If Row > High(F) Then Row := High(F);
          End;
    Else
      If (Key >= 32) and (Key < 256) Then
        EditCell(Key);
    End;
  Until Done;
  Scr.Clear(Scr.Standard);
  Scr.GoTo_(0, 0);
  If Not Save Then
    Exit;
  { build the new table next to the old one }
  Alias := A.Alias;
  Tmp := Base + '_mod';
  SetLength(Defs, Length(F));
  For i := 0 to High(F) Do
    Begin
    Defs[i].Name := F[i].Name;
    Defs[i].Kind := F[i].Kind;
    Defs[i].Len := F[i].Len;
    Defs[i].Dec := F[i].Dec;
    End;
  T := NewTableFromDefs(Tmp, Defs);
  Try
    For Rec := 1 to A.RecCount Do
      Begin
      A.GoRec(Rec);
      T.ReadBlank;
      For i := 0 to High(F) Do
        If F[i].Orig > 0 Then
          Begin
          V := ModConvert(A.GetFieldVal(F[i].Orig), F[i]);
          If V.Kind <> xkNil Then
            Try
              T.PutFieldVal(i + 1, V);
            Except
              On Exception Do ;
            End;
          End;
      T.DB^.AppendRecord;
      If A.DB^.IsDeleted(Rec) Then
        T.DB^.DeleteRecord(T.RecCount);
      End;
  Finally
    T.Free;
  End;
  A.Close;
  { the old files become .bak / .tbk, the new ones take the name }
  ModSwap(Base, Tmp, 'dbf', 'bak');
  ModSwap(Base, Tmp, 'dbt', 'tbk');
  ModSwap(Base, Tmp, 'fpt', 'bak');
  Err := A.Open(Base, Alias, False, False);
  If Err <> '' Then
    XError(Err, 1);
  End;
