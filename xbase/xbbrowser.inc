{ xbbrowser.inc - the text-mode browser (program xbrowse): choose a table, look at its records as a grid or as a form,
  change them in either place.  Included by XBRun, after xbbrowse.inc.  The pieces it draws with are in XBWidget. }

{ the number of records a .dbf says it has, -1 when the file cannot be read }
Type
  TLongIntArray = Array of LongInt;

Function DbfRecordCount(Const Fn: String): Int64;
  Var
    F: TFileStream;
    B: Array[0..7] of Byte;

  Begin
  Result := -1;
  Try
    F := TFileStream.Create(Fn, fmOpenRead or fmShareDenyNone);
    Try
      If F.Read(B, 8) = 8 Then
        Result := B[4] + 256 * B[5] + 65536 * B[6] + 16777216 * Int64(B[7]);
    Finally
      F.Free;
    End;
  Except
    Result := -1;
  End;
  End;

{ what a field takes, for the form }
Function FieldHintOf(A: TArea; k: Integer): String;
  Begin
  Case A.FieldType(k) Of
    'C': Result := 'text, up to ' + IntToStr(A.FieldLen(k)) + ' characters';
    'N', 'F': If A.FieldDec(k) > 0 Then Result := 'number, ' + IntToStr(A.FieldDec(k)) + ' decimals' Else Result := 'whole number';
    'D': Result := 'date, like ' + DateToText(CivilToJD(2001, 2, 3));
    'L': Result := 'T or F (yes or no)';
    'M': Result := 'memo: Enter to read or write';
  Else
    Result := '';
  End;
  End;

{ the text a field starts with when it is edited }
Function EditText(A: TArea; k: Integer): String;
  Var
    V: TXVal;

  Begin
  V := A.GetFieldVal(k);
  Case V.Kind Of
    xkChar: Result := TrimRight(V.S);
    xkNum: Result := Trim(NumToText(V.N, A.FieldLen(k), A.FieldDec(k)));
    xkDate: If V.N = 0 Then Result := '' Else Result := DateToText(Round(V.N));
    xkLogic: If V.B Then Result := 'T' Else Result := 'F';
  Else
    Result := '';
  End;
  End;

{ the text typed into a field as a value; Err says what is wrong with it }
Function ParseEdit(A: TArea; k: Integer; Const Txt: String; Out V: TXVal; Out Err: String): Boolean;
  Var
    W0, D0, i: Integer;
    N: Double;
    T: String;

  Begin
  Result := False;
  Err := '';
  V := VNil;
  T := Trim(Txt);
  Case A.FieldType(k) Of
    'C': V := VChar(Txt);
    'N', 'F':
      Begin
      For i := 1 to Length(T) Do
        If Not (T[i] in ['0'..'9', '.', '-', '+']) Then
          Begin
          Err := 'A number is expected here';
          Exit;
          End;
      If T = '' Then
        N := 0
      Else
        N := TextToNum(T, W0, D0);
      If (Pos('*', NumToText(N, A.FieldLen(k), A.FieldDec(k))) > 0) Then
        Begin
        Err := 'That number does not fit in the field';
        Exit;
        End;
      V := VNum(N, A.FieldDec(k));
      End;
    'D':
      Begin
      If T = '' Then
        V := VDate(0)
      Else
        Begin
        N := TextToDate(T);
        If N = 0 Then
          Begin
          Err := 'That is not a date (' + DateToText(CivilToJD(2001, 2, 3)) + ' is the form)';
          Exit;
          End;
        V := VDate(Round(N));
        End;
      End;
    'L':
      Begin
      If (T <> '') and (UpCase(T[1]) in ['T', 'Y']) Then
        V := VLogic(True)
      Else
        If (T = '') or (UpCase(T[1]) in ['F', 'N']) Then
          V := VLogic(False)
        Else
          Begin
          Err := 'Type T or F (yes or no)';
          Exit;
          End;
      End;
  Else
    Begin
    Err := 'This kind of field cannot be changed here';
    Exit;
    End;
  End;
  Result := True;
  End;

{ keys fed to the screen from a text: letters as they are, <Enter> <Esc> <Up> <Down> <Left> <Right> <Home> <End>
  <PgUp> <PgDn> <Del> <Ins> <Tab> <BTab> <Bksp> <F1> .. <F10>, <Ctrl-O>, <Ctrl-P>, <Ctrl-W>, <Ctrl-Z>, <Ctrl-Y>, and << for a < }
{ the colour scheme is kept in a small file: $XBROWSE_INI, else .xbrowse in the home folder (xbrowse.ini in APPDATA) }
Function SettingsFile: String;
  Begin
  Result := GetEnvironmentVariable('XBROWSE_INI');
  If Result <> '' Then Exit;
{$IFDEF WINDOWS}
  Result := GetEnvironmentVariable('APPDATA');
  If Result <> '' Then Result := IncludeTrailingPathDelimiter(Result) + 'xbrowse.ini';
{$ELSE}
  Result := GetEnvironmentVariable('HOME');
  If Result <> '' Then Result := IncludeTrailingPathDelimiter(Result) + '.xbrowse';
{$ENDIF}
  End;

Procedure LoadSettings;
  Var
    L: TStringList;
    Fn: String;
    n: Integer;

  Begin
  Fn := SettingsFile;
  If (Fn = '') or Not FileExists(Fn) Then Exit;
  L := TStringList.Create;
  Try
    Try
      L.LoadFromFile(Fn);
      n := StrToIntDef(Trim(L.Values['colours']), 0);
      If (n >= 0) and (n < SchemeCount) Then SetScheme(n);
    Except
      ;
    End;
  Finally
    L.Free;
  End;
  End;

Procedure SaveSettings(Colours: Integer);
  Var
    L: TStringList;
    Fn: String;

  Begin
  Fn := SettingsFile;
  If Fn = '' Then Exit;
  L := TStringList.Create;
  Try
    L.Add('colours=' + IntToStr(Colours));
    Try
      L.SaveToFile(Fn);
    Except
      ;
    End;
  Finally
    L.Free;
  End;
  End;

Procedure FeedKeys(Scr: TXScreen; Const T: String);
  Const
    Names: Array[0..29] of String = ('ENTER', 'ESC', 'UP', 'DOWN', 'LEFT', 'RIGHT', 'HOME', 'END', 'PGUP', 'PGDN',
      'DEL', 'INS', 'TAB', 'BTAB', 'BKSP', 'CTRL-O', 'CTRL-P', 'CTRL-W', 'CTRL-Z', 'CTRL-Y', 'F1', 'F2', 'F3', 'F4', 'F5', 'F6', 'F7', 'F8', 'F9', 'F10');
    Codes: Array[0..29] of Integer = (13, 27, 5, 24, 19, 4, 1, 6, 18, 3, 7, 22, 9, 271, 8, 15, 16, 23, 26, 25, 28, -1, -2, -3, -4, -5, -6, -7, -8, -9);
  Var
    i, p, k: Integer;
    N: String;

  Begin
  i := 1;
  While i <= Length(T) Do
    Begin
    If (T[i] = '<') and (i < Length(T)) and (T[i + 1] = '<') Then
      Begin
      Scr.PutKey(Ord('<'));
      Inc(i, 2);
      Continue;
      End;
    If T[i] = '<' Then
      Begin
      p := Pos('>', Copy(T, i, 20));
      If p > 0 Then
        Begin
        N := UpperCase(Copy(T, i + 1, p - 2));
        If Copy(N, 1, 6) = 'CLICK ' Then          { <Click row,column> }
          Begin
          k := Pos(',', N);
          Scr.PutKey(100000 + StrToIntDef(Trim(Copy(N, 7, k - 7)), 0) * 256 + StrToIntDef(Trim(Copy(N, k + 1, 9)), 0));
          Inc(i, p);
          Continue;
          End;
        If N = 'WHEELUP' Then Scr.PutKey(99001);
        If N = 'WHEELDOWN' Then Scr.PutKey(99002);
        For k := 0 to High(Names) Do
          If Names[k] = N Then
            Scr.PutKey(Codes[k]);
        Inc(i, p);
        Continue;
        End;
      End;
    Scr.PutKey(Ord(T[i]));
    Inc(i);
    End;
  End;

Type
  { one change that Ctrl-Z can take back: a field value (Fld > 0), the deleted mark (Fld = 0) or a new record (Fld = -1) }
  TUndo = Record
    Ar: TArea;
    Rec, ARec: LongInt;                 { the record in Ar, and the record of the table on the screen to go back to }
    Fld, Grp: Integer;
    Old, New: TXVal;
    End;

Function TXInterp.RunBrowser(Const Start, Keys: String): Integer;
  Var
    Dir: String;
    A: TArea;
    TableName: String;
    S: TXScreen;
    Done, Reload, DesignFirst: Boolean;
    { one-to-many: the table open now shows only the records that point at a record of the table before it }
    CurPath, DetFilter, DetFK, DetLit, DetTitle: String;
    PendRec: LongInt;
    StPath, StFilter, StFK, StLit, StTitle: Array of String;
    StRec: Array of LongInt;

  Function Fit(Const T: String; W: Integer): String;
    Begin
    If Length(T) > W Then Result := Copy(T, 1, W) Else Result := T;
    End;

  { ---- the list of tables ---- }
  Function ChooseTable(Out Path: String): Boolean;
    Var
      Names, Shown: TStringList;
      SR: TSearchRec;
      Sel, n, i2: Integer;
      Base, NewName: String;

    Begin
    Result := False;
    Path := '';
    Repeat
      Names := TStringList.Create;
      Shown := TStringList.Create;
      Try
        Names.Add('..');
        Shown.Add('<up>  (the folder above)');
        If FindFirst(IncludeTrailingPathDelimiter(Dir) + '*', faAnyFile, SR) = 0 Then
          Begin
          Repeat
            If (SR.Name = '.') or (SR.Name = '..') Then
              Continue;
            If (SR.Attr and faDirectory) <> 0 Then
              Begin
              Names.AddObject(SR.Name, TObject(1));
              Shown.Add('<dir> ' + SR.Name);
              End
            Else
              If UpperCase(ExtractFileExt(SR.Name)) = '.DBF' Then
                Begin
                Base := IncludeTrailingPathDelimiter(Dir) + SR.Name;
                n := DbfRecordCount(Base);
                Names.AddObject(SR.Name, TObject(2));
                If n >= 0 Then
                  Shown.Add(Format('%-24s %9d records', [ChangeFileExt(SR.Name, ''), n]))
                Else
                  Shown.Add(Format('%-24s (cannot be read)', [ChangeFileExt(SR.Name, '')]));
                End;
          Until FindNext(SR) <> 0;
          FindClose(SR);
          End;
        For n := 2 to Names.Count - 1 Do                { directories first, then by name }
          Begin
          Base := Names[n];
          Sel := PtrInt(Names.Objects[n]);
          i2 := n;
          While (i2 > 1) and ((PtrInt(Names.Objects[i2 - 1]) > Sel) or
            ((PtrInt(Names.Objects[i2 - 1]) = Sel) and (UpperCase(Names[i2 - 1]) > UpperCase(Base)))) Do
            Begin
            Names.Exchange(i2 - 1, i2);
            Shown.Exchange(i2 - 1, i2);
            Dec(i2);
            End;
          End;
        Names.AddObject('', TObject(3));
        Shown.Add('<new>  make a new table');
        S.Clear(AttrBody);
        PutPad(S, 0, 0, S.Cols, ' Choose a table  in ' + Fit(Dir, S.Cols - 22), AttrBar);
        PutPad(S, 2, 2, S.Cols - 4, 'Pick a table with the arrow keys and Enter, or type its first letters.', AttrBody);
        HotBar(S, S.Rows - 1, ['Enter Open', 'Esc Quit']);
        Sel := PickList(S, 'Tables', Shown, 1);
        If Sel < 0 Then
          Exit;
        If Sel = 0 Then
          Dir := ExpandFileName(IncludeTrailingPathDelimiter(Dir) + '..')
        Else
          If PtrInt(Names.Objects[Sel]) = 1 Then
            Dir := ExpandFileName(IncludeTrailingPathDelimiter(Dir) + Names[Sel])
          Else If PtrInt(Names.Objects[Sel]) = 3 Then
            Begin
            NewName := '';
            If Prompt(S, 'New table', 'Name of the new table:', NewName, 24) and (Trim(NewName) <> '') Then
              Begin
              NewName := ChangeFileExt(Trim(NewName), '');
              Base := IncludeTrailingPathDelimiter(Dir) + NewName + '.dbf';
              If FileExists(Base) Then
                Notice(S, 'There is a table of that name already', True)
              Else
                Try
                  ExecLine('CLOSE ALL');
                  ExecLine('DBCREATE("' + Base + '", {{"FIELD1", "C", 20, 0}})');
                  Path := Base;
                  DesignFirst := True;
                  Result := True;
                  Exit;
                Except
                  On E: Exception Do
                    Notice(S, E.Message, True);
                End;
              End;
            End
          Else
            Begin
            Path := IncludeTrailingPathDelimiter(Dir) + Names[Sel];
            Result := True;
            Exit;
            End;
      Finally
        Names.Free;
        Shown.Free;
      End;
    Until False;
    End;

  { ---- one table ---- }
  Procedure Browse(Const Path: String);
    Var
      Wid: Array of Integer;
      NOwn, NRel: Integer;
      Jr: Array of TUndo;                       { the changes made, oldest first; the first JrN can be undone, the rest redone }
      JrN, Grp: Integer;
      XArea: Array of TArea;
      XFld: Array of Integer;
      XName: Array of String;
      Recs: Array of LongInt;
      TopRec, CurRec: LongInt;
      CurRow, ColIdx, FirstCol, H, nVis, FormTop: Integer;
      FormMode, Leave: Boolean;
      Msg: String;
      FindCol: Integer;
      FindText: String;
      i, Key: Integer;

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

    Procedure FirstRecord;
      Begin
      GoTopF(Self, A);
      If A.Eof Then CurRec := 0 Else CurRec := A.RecNo;
      TopRec := CurRec;
      CurRow := 0;
      End;

    Procedure Layout;
      Var
        q, Used: Integer;

      Begin
      If ColIdx < FirstCol Then
        FirstCol := ColIdx;
      Repeat
        Used := 3;
        nVis := 0;
        For q := FirstCol to High(Wid) Do
          Begin
          If (Used + Wid[q] > S.Cols) and (nVis > 0) Then
            Break;
          Inc(Used, Wid[q] + 1);
          Inc(nVis);
          End;
        If (ColIdx >= FirstCol + nVis) and (FirstCol < High(Wid)) Then
          Inc(FirstCol)
        Else
          Break;
      Until False;
      End;

    Function CellX(c: Integer): Integer;
      Var
        j: Integer;

      Begin
      Result := 3;
      For j := FirstCol to c - 1 Do
        Inc(Result, Wid[j] + 1);
      End;

    { both keys when the line has room (84 columns), else just Ctrl-O }
    Function MenuLabel: String;
      Begin
      If S.Cols >= 84 Then Result := '^O/F10 Menu' Else Result := '^O Menu';
      End;

    Procedure StatusBars;
      Var
        T: String;

      Begin
      If CurRec > 0 Then
        Begin
        A.GoRec(CurRec);
        T := ' ' + TableName + '   Record ' + IntToStr(CurRec) + ' of ' + IntToStr(A.RecCount);
        If A.DB^.IsDeleted(CurRec) Then T := T + '   (deleted)';
        End
      Else
        T := ' ' + TableName + '   no records';
      If A.Ord > 0 Then T := T + '   in order of ' + A.Orders[A.Ord - 1].Name;
      If DetTitle <> '' Then T := T + '   of ' + DetTitle + ' (Esc: back)'
      Else If A.FilterText <> '' Then T := T + '   filter: ' + Copy(A.FilterText, 1, 30);
      If FormMode Then T := T + '   [Form]' Else T := T + '   [Table]';
      If Msg <> '' Then
        Begin
        If Length(T) > S.Cols - Length(Msg) - 4 Then T := Copy(T, 1, S.Cols - Length(Msg) - 4);
        PutPad(S, S.Rows - 2, 0, S.Cols, T, AttrBar);
        PutPad(S, S.Rows - 2, S.Cols - Length(Msg) - 2, Length(Msg) + 2, ' ' + Msg, AttrWarn);
        Msg := '';
        End
      Else
        PutPad(S, S.Rows - 2, 0, S.Cols, T, AttrBar);
      If FormMode Then
        HotBar(S, S.Rows - 1, ['F1 Help', 'F2 Table', 'F3 Goto', 'F4 Find', 'F5 Add', 'F6 Del', 'F7 Sort', 'F9 Filter', MenuLabel])
      Else
        HotBar(S, S.Rows - 1, ['F1 Help', 'F2 Form', 'F3 Goto', 'F4 Find', 'F5 Add', 'F6 Del', 'F7 Sort', 'F9 Filter', MenuLabel]);
      End;

    { ---- the columns: the fields of the table, then fields of related tables ---- }
    Function CCount: Integer;
      Begin
      Result := NOwn + Length(XArea);
      End;

    Function CArea(k: Integer): TArea;
      Begin
      If k <= NOwn Then Result := A Else Result := XArea[k - NOwn - 1];
      End;

    Function CFld(k: Integer): Integer;
      Begin
      If k <= NOwn Then Result := k Else Result := XFld[k - NOwn - 1];
      End;

    Function CName(k: Integer): String;
      Begin
      If k <= NOwn Then
        Result := UpperCase(A.FieldNameOf(k))
      Else
        Result := XName[k - NOwn - 1];
      End;

    Function CType(k: Integer): Char;
      Begin
      Result := CArea(k).FieldType(CFld(k));
      End;

    { column k as it is written in an expression: NAME, or REL1->NAME for a field of a related table }
    Function CExpr(k: Integer): String;
      Begin
      If k <= NOwn Then
        Result := UpperCase(A.FieldNameOf(k))
      Else
        Result := UpperCase(CArea(k).Alias) + '->' + UpperCase(CArea(k).FieldNameOf(CFld(k)));
      End;

    Function CLen(k: Integer): Integer;
      Begin
      Result := CArea(k).FieldLen(CFld(k));
      End;

    { the related record for the record the table stands on; False when nothing matches }
    Function Linked(k: Integer): Boolean;
      Var
        Ar: TArea;

      Begin
      Result := True;
      If k <= NOwn Then Exit;
      Ar := CArea(k);
      SyncRel(Ar);
      Result := Ar.Used and Not Ar.Eof;
      End;

    Function CCell(k: Integer): String;
      Begin
      If Linked(k) Then
        Result := CellText(CArea(k), CFld(k))
      Else
        Result := '';
      End;

    Function CMemo(k: Integer): String;
      Begin
      If Linked(k) Then
        Result := CArea(k).MemoText(CFld(k))
      Else
        Result := '';
      End;

    Function CWidth(k: Integer): Integer;
      Begin
      Result := CArea(k).FieldLen(CFld(k));
      If CType(k) in ['M', 'G', 'P'] Then Result := 6;
      If CType(k) = 'D' Then Result := 10;
      If Length(CName(k)) > Result Then Result := Length(CName(k));
      If Result > 30 Then Result := 30;
      End;

    Procedure SetupCols;
      Var
        q: Integer;

      Begin
      SetLength(Wid, CCount);
      For q := 1 to CCount Do
        Wid[q - 1] := CWidth(q);
      End;

    Procedure DrawGrid;
      Var
        row, j, cx: Integer;
        r: LongInt;
        T: String;
        Att: Byte;

      Begin
      Layout;
      H := S.Rows - 4;
      SetLength(Recs, H);
      r := TopRec;
      For row := 0 to H - 1 Do
        Begin
        Recs[row] := r;
        If r <> 0 Then
          r := NextRec(r);
        End;
      S.Clear(AttrBody);
      PutPad(S, 0, 0, S.Cols, ' ' + TableName + '  in ' + Fit(Dir, S.Cols - 20), AttrBar);
      PutPad(S, 1, 0, S.Cols, '', AttrHead);
      For j := FirstCol to FirstCol + nVis - 1 Do
        Begin
        If j = ColIdx Then Att := AttrHead or $20 Else Att := AttrHead;
        PutPad(S, 1, CellX(j), Wid[j], CName(j + 1), Att);
        End;
      For row := 0 to H - 1 Do
        Begin
        If Recs[row] = 0 Then
          Continue;
        A.GoRec(Recs[row]);
        If A.DB^.IsDeleted(Recs[row]) Then
          S.Put(row + 2, 1, '*', AttrBody);
        For j := FirstCol to FirstCol + nVis - 1 Do
          Begin
          T := CCell(j + 1);
          If (Recs[row] = CurRec) and (j = ColIdx) Then Att := AttrSel
          Else If Recs[row] = CurRec Then Att := AttrSel and $F0 or $0F
          Else Att := AttrBody;
          If (Recs[row] = CurRec) and (j <> ColIdx) Then Att := $1B;
          If CType(j + 1) in ['N', 'F'] Then
            PutPadLeft(S, row + 2, CellX(j), Wid[j], T, Att)
          Else
            PutPad(S, row + 2, CellX(j), Wid[j], T, Att);
          End;
        End;
      If CurRec > 0 Then A.GoRec(CurRec);
      StatusBars;
      S.GoTo_(CurRow + 2, CellX(ColIdx));
      End;

    Procedure ShowRecord(Rec: LongInt); Forward;

    { ---- undo ---- }
    Procedure Journal(Ar: TArea; Rec: LongInt; Fld: Integer; Const Old, New: TXVal);
      Var
        q: Integer;

      Begin
      SetLength(Jr, JrN);                              { a new change ends the redo list }
      If JrN >= 500 Then
        Begin
        For q := 1 to JrN - 1 Do
          Jr[q - 1] := Jr[q];
        Dec(JrN);
        SetLength(Jr, JrN);
        End;
      SetLength(Jr, JrN + 1);
      Jr[JrN].Ar := Ar;
      Jr[JrN].Rec := Rec;
      Jr[JrN].ARec := CurRec;
      Jr[JrN].Fld := Fld;
      Jr[JrN].Grp := Grp;
      Jr[JrN].Old := Old;
      Jr[JrN].New := New;
      Inc(JrN);
      End;

    { StoreField that remembers the old value }
    Procedure PutField(Ar: TArea; k: Integer; Const V: TXVal);
      Var
        Old: TXVal;

      Begin
      If Ar.FieldType(k) = 'M' Then Old := VChar(Ar.MemoText(k)) Else Old := Ar.GetFieldVal(k);
      StoreField(Ar, k, V);
      Journal(Ar, Ar.RecNo, k, Old, V);
      End;

    Procedure ApplyUndo(Const E: TUndo; Back: Boolean);
      Var
        V: TXVal;
        Del: Boolean;

      Begin
      E.Ar.GoRec(E.Rec);
      If E.Fld > 0 Then
        Begin
        If Back Then V := E.Old Else V := E.New;
        StoreField(E.Ar, E.Fld, V);
        End
      Else
        Begin
        If E.Fld = 0 Then
          Begin
          If Back Then Del := E.Old.B Else Del := E.New.B;
          End
        Else
          Del := Back;                                 { a new record: undoing it marks it deleted }
        ExecLine('SELECT ' + IntToStr(E.Ar.Num));
        If Del Then ExecLine('DELETE') Else ExecLine('RECALL');
        End;
      End;

    Procedure UndoRedo(Back: Boolean);
      Var
        g, n, Rec: Integer;
        R: LongInt;

      Begin
      If (Back and (JrN = 0)) or ((Not Back) and (JrN >= Length(Jr))) Then
        Begin
        If Back Then Msg := 'Nothing to undo' Else Msg := 'Nothing to redo';
        Exit;
        End;
      n := 0;
      R := 0;
      Try
        If Back Then g := Jr[JrN - 1].Grp Else g := Jr[JrN].Grp;
        While (Back and (JrN > 0) and (Jr[JrN - 1].Grp = g)) or ((Not Back) and (JrN < Length(Jr)) and (Jr[JrN].Grp = g)) Do
          Begin
          If Back Then Dec(JrN);
          ApplyUndo(Jr[JrN], Back);
          R := Jr[JrN].ARec;
          If Jr[JrN].Fld = -1 Then R := Jr[JrN].Rec;
          If Not Back Then Inc(JrN);
          Inc(n);
          End;
      Except
        On E: Exception Do
          Notice(S, E.Message, True);
      End;
      A := Cur;
      If (R > 0) and (R <= A.RecCount) Then
        Begin
        A.GoRec(R);
        If PassFilter(Self, A) Then ShowRecord(R) Else A.GoRec(CurRec);
        End;
      If Back Then Msg := 'Undone' Else Msg := 'Done again';
      If n > 1 Then Msg := Msg + ' (' + IntToStr(n) + ' changes)';
      End;

    { ---- changing a value ---- }
    { edit field k of the current record at the screen place R, C; the key that ended it comes back, 0 for none }
    Function EditMemo(k: Integer): Integer;
      Var
        Txt: String;

      Begin
      Result := 0;
      A.GoRec(CurRec);
      If Not Linked(k) Then
        Begin
        Msg := 'No matching record in the related table';
        Exit;
        End;
      Txt := CArea(k).MemoText(CFld(k));
      If MemoEdit(S, 'Memo ' + CName(k) + '  (record ' + IntToStr(CurRec) + ')', Txt) Then
        Try
          Inc(Grp);
          PutField(CArea(k), CFld(k), VChar(Txt));
          Msg := 'The memo was saved';
          Result := KEnter;
        Except
          On E: Exception Do
            Notice(S, E.Message, True);
        End;
      A.GoRec(CurRec);
      End;

    Function EditAt(k, R, C, W: Integer; First: Integer): Integer;
      Var
        Txt, Err: String;
        EndK: Integer;
        V: TXVal;

      Begin
      Result := 0;
      If (CurRec <> 0) and (CType(k) = 'M') Then
        Begin
        If (First = 0) or (First = -1) Then
          Result := EditMemo(k);
        Exit;
        End;
      If (CurRec = 0) or (CType(k) in ['G', 'P', 'B', '0']) Then
        Exit;
      A.GoRec(CurRec);
      If Not Linked(k) Then
        Begin
        Msg := 'No matching record in the related table';
        Exit;
        End;
      Txt := EditText(CArea(k), CFld(k));
      Repeat
        If Not LineEdit(S, R, C, W, Txt, First, EndK) Then
          Begin
          Result := 0;
          Exit;
          End;
        If ParseEdit(CArea(k), CFld(k), Txt, V, Err) Then
          Break;
        Notice(S, Err, True);
        First := 0;
      Until False;
      Try
        Inc(Grp);
        PutField(CArea(k), CFld(k), V);
        Result := EndK;
        If Result = 0 Then Result := KEnter;
      Except
        On E: Exception Do
          Begin
          Notice(S, E.Message, True);
          Result := 0;
          End;
      End;
      A.GoRec(CurRec);
      End;

    Procedure MoveDown;
      Var
        r: LongInt;

      Begin
      If CurRec = 0 Then Exit;
      r := NextRec(CurRec);
      If r <> 0 Then
        Begin
        CurRec := r;
        If CurRow < H - 1 Then Inc(CurRow) Else TopRec := NextRec(TopRec);
        End;
      End;

    Procedure MoveUp;
      Var
        r: LongInt;

      Begin
      If CurRec = 0 Then Exit;
      r := PrevRec(CurRec);
      If r <> 0 Then
        Begin
        CurRec := r;
        If CurRow > 0 Then Dec(CurRow) Else TopRec := r;
        End;
      End;

    Procedure ShowRecord(Rec: LongInt);              { make Rec the current one, near the middle }
      Var
        k: Integer;
        r: LongInt;

      Begin
      CurRec := Rec;
      TopRec := Rec;
      CurRow := 0;
      For k := 1 to H div 2 Do
        Begin
        r := PrevRec(TopRec);
        If r = 0 Then Break;
        TopRec := r;
        Inc(CurRow);
        End;
      End;

    Procedure PageDown;
      Var
        k: Integer;
        r: LongInt;

      Begin
      For k := 1 to H - 1 Do
        Begin
        r := NextRec(CurRec);
        If r = 0 Then Break;
        CurRec := r;
        End;
      TopRec := CurRec;
      CurRow := 0;
      End;

    Procedure PageUp;
      Var
        k: Integer;
        r: LongInt;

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

    Procedure GoToRecord;
      Var
        Txt: String;
        EndK, n: Integer;
        Saved: AnsiString;

      Begin
      Saved := S.Save(S.Rows - 6, 10, S.Rows - 3, 50);
      BoxDraw(S, S.Rows - 6, 10, S.Rows - 3, 50, AttrEdit, 'Go to record');
      PutPad(S, S.Rows - 5, 12, 30, 'Record number (1 to ' + IntToStr(A.RecCount) + ')', AttrEdit);
      Txt := '';
      If LineEdit(S, S.Rows - 4, 12, 10, Txt, 0, EndK) Then
        Begin
        n := StrToIntDef(Trim(Txt), 0);
        If (n >= 1) and (n <= A.RecCount) Then
          ShowRecord(n)
        Else
          Msg := 'There is no such record';
        End;
      S.Restore(S.Rows - 6, 10, S.Rows - 3, 50, Saved);
      End;

    Procedure AddRecord;
      Begin
      Try
        ExecLine('APPEND BLANK');
        If DetFK <> '' Then
          ExecLine('REPLACE ' + DetFK + ' WITH ' + DetLit);          { it belongs to the record we came from }
        Inc(Grp);
        Journal(A, A.RecNo, -1, VLogic(False), VLogic(False));
        ShowRecord(A.RecNo);
        ColIdx := 0;
        FormTop := 0;
        Msg := 'A new record was added';
      Except
        On E: Exception Do
          Notice(S, E.Message, True);
      End;
      End;

    Procedure ToggleDelete;
      Begin
      If CurRec = 0 Then Exit;
      A.GoRec(CurRec);
      Inc(Grp);
      Try
        If A.DB^.IsDeleted(CurRec) Then
          Begin
          ExecLine('RECALL');
          Journal(A, CurRec, 0, VLogic(True), VLogic(False));
          End
        Else
          Begin
          ExecLine('DELETE');
          Journal(A, CurRec, 0, VLogic(False), VLogic(True));
          End;
      Except
        On E: Exception Do
          Notice(S, E.Message, True);
      End;
      A.GoRec(CurRec);
      End;

    { does field k of the record we stand on hold this text? }
    Function Holds(k: Integer; Const What: String): Boolean;
      Var
        T: String;

      Begin
      If CType(k) in ['M', 'G', 'P'] Then
        T := CMemo(k)
      Else
        T := CCell(k);
      Result := Pos(UpperCase(What), UpperCase(T)) > 0;
      End;

    Procedure FindRecord(Again: Boolean);
      Var
        L: TStringList;
        Sel, j: Integer;
        Txt: String;
        r, Stop: LongInt;
        Wrapped: Boolean;

      Begin
      If CurRec = 0 Then Exit;
      If Not Again Then
        Begin
        L := TStringList.Create;
        Try
          For j := 1 to CCount Do
            L.Add(CName(j));
          Sel := PickList(S, 'Look in which field?', L, ColIdx);
        Finally
          L.Free;
        End;
        If Sel < 0 Then Exit;
        Txt := FindText;
        If Not Prompt(S, 'Find', 'Find records containing (any part of the value):', Txt, 30) Then Exit;
        If Trim(Txt) = '' Then Exit;
        FindCol := Sel;
        FindText := Trim(Txt);
        End
      Else
        If FindText = '' Then
          Begin
          Msg := 'Nothing to find again: use F4 first';
          Exit;
          End;
      Stop := CurRec;
      r := CurRec;
      Wrapped := False;
      Repeat
        r := NextRec(r);
        If r = 0 Then
          Begin
          If Wrapped Then Break;
          Wrapped := True;
          GoTopF(Self, A);
          If A.Eof Then Break;
          r := A.RecNo;
          End;
        A.GoRec(r);
        If Holds(FindCol + 1, FindText) Then
          Begin
          ShowRecord(r);
          ColIdx := FindCol;
          If Wrapped Then Msg := 'Found (went round from the top)' Else Msg := 'Found';
          Exit;
          End;
        If Wrapped and (r = Stop) Then Break;
      Until False;
      A.GoRec(CurRec);
      Msg := 'Not found';
      End;

    { an index with a name of the user's choosing, on one or more fields, or on an expression typed in }
    Procedure MakeIndex;
      Var
        L: TStringList;
        Parts: TStringList;
        Sel, j, Dir_: Integer;
        Key, Nm, Fn, Def, Ex, Cmd, T: String;
        Existed: Boolean;
        Ok: Boolean;

      Function PartOf(k: Integer; Many: Boolean): String;
        Begin
        Result := UpperCase(A.FieldNameOf(k));
        Case A.FieldType(k) Of
          'C': Result := 'UPPER(' + Result + ')';
          'N', 'F': If Many Then Result := 'STR(' + Result + ', ' + IntToStr(A.FieldLen(k)) + ', ' + IntToStr(A.FieldDec(k)) + ')';
          'D': If Many Then Result := 'DTOS(' + Result + ')';
          'L': Result := 'IIF(' + Result + ', "T", "F")';
        End;
        End;

      Begin
      Parts := TStringList.Create;
      Try
        Def := LowerCase(ChangeFileExt(ExtractFileName(Path), ''));
        Repeat
          L := TStringList.Create;
          Try
            L.Add('(type an expression instead)');
            For j := 1 to NOwn Do
              L.Add(UpperCase(A.FieldNameOf(j)));
            If Parts.Count = 0 Then T := 'Index on which field?' Else T := 'Then on which field? (Esc when done)';
            Sel := PickList(S, T, L, 1);
          Finally
            L.Free;
          End;
          If Sel < 0 Then Break;
          If Sel = 0 Then
            Begin
            Ex := '';
            If Not Prompt(S, 'Index key', 'Expression, like UPPER(NAME)+DEPT :', Ex, 36) Then Continue;
            If Trim(Ex) = '' Then Continue;
            Parts.AddObject(Trim(Ex), TObject(1));
            Def := Def + '_key';
            End
          Else
            Begin
            If A.FieldType(Sel) in ['M', 'G', 'P', 'B', '0'] Then
              Begin
              Notice(S, 'An index cannot be made on this kind of field', True);
              Continue;
              End;
            Parts.AddObject(IntToStr(Sel), TObject(0));
            Def := Def + '_' + LowerCase(A.FieldNameOf(Sel));
            End;
        Until False;
        If Parts.Count = 0 Then Exit;
        Key := '';
        For j := 0 to Parts.Count - 1 Do
          Begin
          If j > 0 Then Key := Key + ' + ';
          If PtrInt(Parts.Objects[j]) = 1 Then
            Key := Key + Parts[j]
          Else
            Key := Key + PartOf(StrToInt(Parts[j]), Parts.Count > 1);
          End;
      Finally
        Parts.Free;
      End;
      L := TStringList.Create;
      Try
        L.Add('Smallest first  (A to Z, oldest first)');
        L.Add('Largest first   (Z to A, newest first)');
        Dir_ := PickList(S, 'Which way?', L, 0);
      Finally
        L.Free;
      End;
      If Dir_ < 0 Then Exit;
      Nm := Def;
      If Not Prompt(S, 'Name of the index', 'File name (' + Fit(Key, 36) + '):', Nm, 34) Then Exit;
      Nm := Trim(Nm);
      Ok := Nm <> '';
      For j := 1 to Length(Nm) Do
        If Nm[j] in ['*', '?', '"', '<', '>', '|'] Then Ok := False;
      If Not Ok Then
        Begin
        Notice(S, 'That is not a file name', True);
        Exit;
        End;
      If ExtractFileExt(Nm) = '' Then Nm := Nm + '.ndx';
      If ExtractFilePath(Nm) = '' Then Fn := IncludeTrailingPathDelimiter(Dir) + Nm Else Fn := Nm;
      Existed := FileExists(Fn);
      If SameText(ExpandFileName(Fn), ExpandFileName(Path)) Then
        Begin
        Notice(S, 'That is the table itself', True);
        Exit;
        End;
      If Existed and Not Ask(S, 'Replace ' + ExtractFileName(Fn) + '?') Then Exit;
      Cmd := 'INDEX ON ' + Key + ' TO "' + Fn + '" ADDITIVE';
      If Dir_ = 1 Then Cmd := Cmd + ' DESCENDING';
      Try
        ExecLine(Cmd);
        Msg := 'Made ' + ExtractFileName(Fn);
      Except
        On E: Exception Do
          Begin
          Notice(S, E.Message, True);
          If (Not Existed) and FileExists(Fn) Then DeleteFile(Fn);
          End;
      End;
      A := Cur;
      If CurRec > 0 Then ShowRecord(CurRec) Else FirstRecord;
      End;

    Procedure SortMenu;
      Var
        L, F: TStringList;
        Sel, k, j, Dir_: Integer;
        Key, Fn, Cmd: String;

      Begin
      L := TStringList.Create;
      Try
        L.Add('Original order (the order they were typed in)');
        For j := 0 to High(A.Orders) Do
          L.Add('Index: ' + A.Orders[j].Name);
        L.Add('Sort by a field...');
        L.Add('Make an index with a name of my own...');
        Sel := PickList(S, 'Show the records in which order?', L, A.Ord);
      Finally
        L.Free;
      End;
      If Sel < 0 Then Exit;
      Try
        If Sel <= Length(A.Orders) Then
          Begin
          ExecLine('SET ORDER TO ' + IntToStr(Sel));
          End
        Else If Sel = Length(A.Orders) + 2 Then
          Begin
          MakeIndex;
          Exit;
          End
        Else
          Begin
          F := TStringList.Create;
          Try
            For j := 1 to CCount Do
              F.Add(CName(j));
            k := PickList(S, 'Sort by which field?', F, ColIdx);
            If k >= NOwn Then
              Begin
              Notice(S, 'Sort by the field here that points at it', True);
              Exit;
              End;
          Finally
            F.Free;
          End;
          If k < 0 Then Exit;
          If CType(k + 1) in ['M', 'G', 'P', 'L', 'B', '0'] Then
            Begin
            Notice(S, 'Records cannot be sorted on this kind of field', True);
            Exit;
            End;
          L := TStringList.Create;
          Try
            L.Add('Smallest first  (A to Z, oldest first)');
            L.Add('Largest first   (Z to A, newest first)');
            Dir_ := PickList(S, 'Which way?', L, 0);
          Finally
            L.Free;
          End;
          If Dir_ < 0 Then Exit;
          Key := CExpr(k + 1);
          If CType(k + 1) = 'C' Then Key := 'UPPER(' + Key + ')';
          Fn := ChangeFileExt(Path, '') + '_' + LowerCase(A.FieldNameOf(k + 1));
          If Dir_ = 1 Then Fn := Fn + '_desc';
          Fn := Fn + '.ndx';
          Cmd := 'INDEX ON ' + Key + ' TO "' + Fn + '" ADDITIVE';
          If Dir_ = 1 Then Cmd := Cmd + ' DESCENDING';
          ExecLine(Cmd);
          Msg := 'Made ' + ExtractFileName(Fn);
          End;
      Except
        On E: Exception Do
          Notice(S, E.Message, True);
      End;
      A := Cur;
      If CurRec > 0 Then ShowRecord(CurRec) Else FirstRecord;
      End;

    { the records the filter lets through, as record numbers }
    Procedure ShownRecs(Out R: TLongIntArray);
      Var
        r1: LongInt;
        n: Integer;

      Begin
      SetLength(R, 0);
      GoTopF(Self, A);
      n := 0;
      While Not A.Eof Do
        Begin
        If n >= Length(R) Then SetLength(R, n + 256);
        R[n] := A.RecNo;
        Inc(n);
        r1 := A.RecNo;
        SkipF(Self, A, 1);
        If (Not A.Eof) and (A.RecNo = r1) Then Break;
        End;
      SetLength(R, n);
      End;

    Procedure FilterMenu;
      Const
        Ops: Array[0..8] of String = ('contains', 'is', 'is not', 'is more than', 'is less than', 'is at least',
          'is at most', 'is empty', 'is not empty');
      Var
        L: TStringList;
        Sel, k, Op: Integer;
        Txt, Lit, Fld, E, Err: String;
        V: TXVal;
        R: TLongIntArray;
        T: Char;
        Narrow: Boolean;

      Begin
      Narrow := False;
      L := TStringList.Create;
      Try
        L.Add('Show only records where a field ...');
        If A.FilterText <> '' Then
          Begin
          L.Add('Narrow it further: also require ...');
          L.Add('Show all the records again');
          End;
        Sel := PickList(S, 'Filter', L, 0);
      Finally
        L.Free;
      End;
      If Sel < 0 Then Exit;
      If (Sel = 2) and (A.FilterText <> '') Then
        Begin
        ExecLine('SET FILTER TO');
        FirstRecord;
        Msg := 'All the records are shown';
        Exit;
        End;
      Narrow := (Sel = 1) and (A.FilterText <> '');
      L := TStringList.Create;
      Try
        For k := 1 to CCount Do
          L.Add(CName(k));
        k := PickList(S, 'Which field?', L, ColIdx);
      Finally
        L.Free;
      End;
      If k < 0 Then Exit;
      Inc(k);
      T := CType(k);
      If T in ['M', 'G', 'P', 'B', '0'] Then
        Begin
        Notice(S, 'Records cannot be chosen by this kind of field', True);
        Exit;
        End;
      L := TStringList.Create;
      Try
        If T = 'C' Then
          For Op := 0 to 8 Do
            L.Add(Ops[Op])
        Else If T = 'L' Then
          Begin
          L.Add(Ops[1]);
          L.Add(Ops[2]);
          End
        Else
          For Op := 1 to 8 Do
            L.Add(Ops[Op]);
        Op := PickList(S, CName(k) + ' ...', L, 0);
      Finally
        L.Free;
      End;
      If Op < 0 Then Exit;
      If T = 'C' Then Op := Op Else If T = 'L' Then Op := Op + 1 Else Op := Op + 1;
      Fld := CExpr(k);
      If Op >= 7 Then
        Begin
        E := 'EMPTY(' + Fld + ')';
        If Op = 8 Then E := '!' + E;
        End
      Else
        Begin
        Txt := '';
        If Not Prompt(S, 'Filter', CName(k) + ' ' + Ops[Op] + ' ...', Txt, 30) Then Exit;
        If Op = 0 Then
          Begin
          If (Pos('"', Txt) > 0) Then Begin Notice(S, 'Leave the quote marks out', True); Exit; End;
          E := 'AT("' + UpperCase(Txt) + '", UPPER(' + Fld + ')) > 0';
          End
        Else
          Begin
          If T <> 'C' Then
            If Not ParseEdit(CArea(k), CFld(k), Txt, V, Err) Then
              Begin
              Notice(S, Err, True);
              Exit;
              End;
          Case T Of
            'C':
              Begin
              If Pos('"', Txt) > 0 Then Begin Notice(S, 'Leave the quote marks out', True); Exit; End;
              Lit := '"' + UpperCase(Trim(Txt)) + '"';
              Fld := 'UPPER(RTRIM(' + Fld + '))';
              End;
            'N', 'F': Lit := Trim(Txt);
            'D': Lit := 'CTOD("' + Trim(Txt) + '")';
            'L': If Pos(Copy(UpperCase(Trim(Txt)) + ' ', 1, 1), 'TY') > 0 Then Lit := '.T.' Else Lit := '.F.';
          Else
            Lit := '"' + Trim(Txt) + '"';
          End;
          Case Op Of
            1: E := Fld + ' == ' + Lit;
            2: E := Fld + ' != ' + Lit;
            3: E := Fld + ' > ' + Lit;
            4: E := Fld + ' < ' + Lit;
            5: E := Fld + ' >= ' + Lit;
            6: E := Fld + ' <= ' + Lit;
          End;
          End;
        End;
      If Narrow Then E := '(' + A.FilterText + ') .AND. (' + E + ')';
      Try
        ExecLine('SET FILTER TO ' + E);
      Except
        On Ex: Exception Do
          Begin
          Notice(S, Ex.Message, True);
          Exit;
          End;
      End;
      A := Cur;
      ShownRecs(R);
      FirstRecord;
      Msg := IntToStr(Length(R)) + ' records match';
      End;

    { change a field, or delete / bring back, in every record that is shown }
    Procedure GlobalChange(What: Integer);
      Var
        L: TStringList;
        k, j: Integer;
        Txt, Err: String;
        V: TXVal;
        R: TLongIntArray;
        Back: LongInt;

      Begin
      If CurRec = 0 Then Exit;
      ShownRecs(R);
      If What = 0 Then
        Begin
        L := TStringList.Create;
        Try
          For j := 1 to A.FieldCount Do
            L.Add(UpperCase(A.FieldNameOf(j)));
          k := PickList(S, 'Change which field?', L, ColIdx);
        Finally
          L.Free;
        End;
        If k < 0 Then Exit;
        Inc(k);
        If A.FieldType(k) in ['M', 'G', 'P', 'B', '0'] Then
          Begin
          Notice(S, 'Change memos one at a time', True);
          Exit;
          End;
        Txt := '';
        If Not Prompt(S, 'Change ' + UpperCase(A.FieldNameOf(k)), 'New value for all ' + IntToStr(Length(R)) + ' records shown:', Txt, 30) Then Exit;
        If Not ParseEdit(A, k, Txt, V, Err) Then
          Begin
          Notice(S, Err, True);
          Exit;
          End;
        If Not Ask(S, 'Change ' + IntToStr(Length(R)) + ' records?') Then Exit;
        Inc(Grp);
        Try
          For j := 0 to High(R) Do
            Begin
            A.GoRec(R[j]);
            PutField(A, k, V);
            End;
        Except
          On E: Exception Do
            Notice(S, E.Message, True);
        End;
        Msg := IntToStr(Length(R)) + ' records changed';
        End
      Else
        Begin
        If What = 1 Then Txt := 'Delete' Else Txt := 'Bring back';
        If Not Ask(S, Txt + ' ' + IntToStr(Length(R)) + ' records?') Then Exit;
        Inc(Grp);
        For j := 0 to High(R) Do
          Begin
          A.GoRec(R[j]);
          If What = 1 Then ExecLine('DELETE') Else ExecLine('RECALL');
          Journal(A, R[j], 0, VLogic(What <> 1), VLogic(What = 1));
          End;
        Msg := IntToStr(Length(R)) + ' records done';
        End;
      Back := CurRec;
      A := Cur;
      ShowRecord(Back);
      End;

    { ---- print and export ---- }
    { show lines on the screen, or keep them in a text file }
    Procedure Deliver(Const What: String; Lines: TStringList);
      Var
        L: TStringList;
        Sel: Integer;
        Fn: String;

      Begin
      L := TStringList.Create;
      Try
        L.Add('Look at it on the screen');
        L.Add('Save it in a text file');
        Sel := PickList(S, What, L, 0);
      Finally
        L.Free;
      End;
      If Sel = 0 Then
        TextView(S, What, Lines)
      Else If Sel = 1 Then
        Begin
        Fn := LowerCase(ChangeFileExt(TableName, '')) + '.txt';
        If Not Prompt(S, 'Save as', 'File name (in ' + Fit(Dir, 30) + '):', Fn, 30) Then Exit;
        If Trim(Fn) = '' Then Exit;
        If ExtractFilePath(Fn) = '' Then Fn := IncludeTrailingPathDelimiter(Dir) + Fn;
        If FileExists(Fn) and Not Ask(S, 'Replace ' + ExtractFileName(Fn) + '?') Then Exit;
        Try
          Lines.SaveToFile(Fn);
          Msg := 'Saved ' + ExtractFileName(Fn);
        Except
          On E: Exception Do
            Notice(S, E.Message, True);
        End;
        End;
      End;

    { a table of the shown records, columns as wide as their widest value }
    Procedure QuickList;
      Var
        R: TLongIntArray;
        Lines: TStringList;
        Wd: Array of Integer;
        j, n: Integer;
        T, Row: String;

      Begin
      ShownRecs(R);
      SetLength(Wd, CCount);
      For j := 1 to CCount Do
        Begin
        Wd[j - 1] := Length(CName(j));
        If CType(j) in ['M', 'G', 'P'] Then
          Begin
          If Wd[j - 1] < 4 Then Wd[j - 1] := 4;
          End
        Else
          If CLen(j) > Wd[j - 1] Then Wd[j - 1] := CLen(j);
        If CType(j) = 'D' Then
          If Wd[j - 1] < 10 Then Wd[j - 1] := 10;
        End;
      Lines := TStringList.Create;
      Try
        Row := '';
        For j := 1 to CCount Do
          Row := Row + PadRight(CName(j), Wd[j - 1]) + ' ';
        Lines.Add(TrimRight(Row));
        For n := 0 to High(R) Do
          Begin
          A.GoRec(R[n]);
          Row := '';
          For j := 1 to CCount Do
            Begin
            T := StringReplace(CCell(j), #13#10, ' ', [rfReplaceAll]);
            If CType(j) in ['N', 'F'] Then
              Row := Row + StringOfChar(' ', Wd[j - 1] - Length(T)) + T + ' '
            Else
              Row := Row + PadRight(T, Wd[j - 1]) + ' ';
            End;
          Lines.Add(TrimRight(Row));
          End;
        A.GoRec(CurRec);
        Deliver('List of ' + IntToStr(Length(R)) + ' records', Lines);
      Finally
        Lines.Free;
      End;
      End;

    { a report or label layout from the folder, run on the shown records }
    Procedure RunLayout(Ext: String);
      Var
        L, Files: TStringList;
        SR: TSearchRec;
        Sel: Integer;
        Tmp, Nm: String;
        Out_: TStringList;

      Begin
      Files := TStringList.Create;
      L := TStringList.Create;
      Try
        If FindFirst(IncludeTrailingPathDelimiter(Dir) + '*' + Ext, faAnyFile, SR) = 0 Then
          Repeat
            Files.Add(SR.Name);
          Until FindNext(SR) <> 0;
        FindClose(SR);
        Files.Sort;
        If Files.Count = 0 Then
          Begin
          Notice(S, 'There are no ' + Ext + ' files in this folder', False);
          Exit;
          End;
        Sel := PickList(S, 'Which layout?', Files, 0);
        If Sel < 0 Then Exit;
        Nm := Files[Sel];
      Finally
        Files.Free;
        L.Free;
      End;
      Tmp := GetTempFileName(Dir, 'xbr');
      Out_ := TStringList.Create;
      Try
        Try
          GoTopF(Self, A);
          If Ext = '.frm' Then
            ExecLine('REPORT FORM "' + IncludeTrailingPathDelimiter(Dir) + Nm + '" TO FILE "' + Tmp + '" NOCONSOLE')
          Else
            ExecLine('LABEL FORM "' + IncludeTrailingPathDelimiter(Dir) + Nm + '" TO FILE "' + Tmp + '" NOCONSOLE');
          If FileExists(Tmp) Then Out_.LoadFromFile(Tmp);
        Except
          On E: Exception Do
            Begin
            Notice(S, E.Message, True);
            Exit;
            End;
        End;
        A := Cur;
        If CurRec > 0 Then A.GoRec(CurRec);
        Deliver(Nm, Out_);
      Finally
        Out_.Free;
        If FileExists(Tmp) Then DeleteFile(Tmp);
      End;
      End;

    { a copy of the shown records, as a table or a comma-separated file }
    Procedure SaveCopy(Kind: Integer);
      Var
        Fn, Ext: String;
        R: TLongIntArray;
        Lines: TStringList;
        j, n: Integer;
        Row, T: String;
        V: TXVal;
        Y, M, D: Integer;

      Begin
      ShownRecs(R);
      Case Kind Of
        0: Ext := '.dbf';
        1: Ext := '.csv';
      Else
        Ext := '.txt';
      End;
      Fn := LowerCase(ChangeFileExt(TableName, '')) + '_copy' + Ext;
      If Not Prompt(S, 'Save ' + IntToStr(Length(R)) + ' records', 'File name (in ' + Fit(Dir, 30) + '):', Fn, 30) Then Exit;
      If Trim(Fn) = '' Then Exit;
      If ExtractFilePath(Fn) = '' Then Fn := IncludeTrailingPathDelimiter(Dir) + Fn;
      If SameText(ExpandFileName(Fn), ExpandFileName(Path)) Then
        Begin
        Notice(S, 'That is the table you are looking at', True);
        Exit;
        End;
      If FileExists(Fn) and Not Ask(S, 'Replace ' + ExtractFileName(Fn) + '?') Then Exit;
      Try
        If Kind = 0 Then
          Begin
          GoTopF(Self, A);
          ExecLine('COPY TO "' + Fn + '"');
          End
        Else If Kind = 2 Then
          Begin
          GoTopF(Self, A);
          ExecLine('COPY TO "' + Fn + '" SDF');
          End
        Else
          Begin
          Lines := TStringList.Create;
          Try
            Row := '';
            For j := 1 to CCount Do
              Begin
              If j > 1 Then Row := Row + ',';
              Row := Row + '"' + CName(j) + '"';
              End;
            Lines.Add(Row);
            For n := 0 to High(R) Do
              Begin
              A.GoRec(R[n]);
              Row := '';
              For j := 1 to CCount Do
                Begin
                If j > 1 Then Row := Row + ',';
                If Not Linked(j) Then
                  Begin
                  If CType(j) in ['C', 'M', 'G', 'P', 'D'] Then Row := Row + '""' Else Row := Row + '';
                  Continue;
                  End;
                V := CArea(j).GetFieldVal(CFld(j));
                If CType(j) in ['M', 'G', 'P'] Then
                  T := '"' + StringReplace(CMemo(j), '"', '""', [rfReplaceAll]) + '"'
                Else
                  Case V.Kind Of
                    xkChar: T := '"' + StringReplace(TrimRight(V.S), '"', '""', [rfReplaceAll]) + '"';
                    xkNum: T := Trim(NumToText(V.N, CLen(j), CArea(j).FieldDec(CFld(j))));
                    xkDate:
                      If Round(V.N) = 0 Then T := ''
                      Else
                        Begin
                        JDToCivil(Round(V.N), Y, M, D);
                        T := Format('%.4d-%.2d-%.2d', [Y, M, D]);
                        End;
                    xkLogic: If V.B Then T := 'true' Else T := 'false';
                  Else
                    T := '';
                  End;
                Row := Row + T;
                End;
              Lines.Add(Row);
              End;
            Lines.SaveToFile(Fn);
          Finally
            Lines.Free;
          End;
          End;
        A := Cur;
        A.GoRec(CurRec);
        Msg := 'Saved ' + ExtractFileName(Fn);
      Except
        On E: Exception Do
          Notice(S, E.Message, True);
      End;
      End;

    Procedure PrintMenu;
      Var
        L: TStringList;
        Sel: Integer;

      Begin
      If CurRec = 0 Then Exit;
      L := TStringList.Create;
      Try
        L.Add('A list of the records shown');
        L.Add('A report (a .frm layout from this folder)');
        L.Add('Labels (a .lbl layout from this folder)');
        L.Add('Save the records shown as a new table');
        L.Add('Save them as a comma-separated file (for a spreadsheet)');
        L.Add('Save them as a fixed-width text file');
        Sel := PickList(S, 'Print or save', L, 0);
      Finally
        L.Free;
      End;
      Case Sel Of
        0: QuickList;
        1: RunLayout('.frm');
        2: RunLayout('.lbl');
        3: SaveCopy(0);
        4: SaveCopy(1);
        5: SaveCopy(2);
      End;
      End;

    { a click on the key bar is the key it shows }
    Function BarKey(C: Integer): Integer;
      Begin
      Result := HotBarKey(S, ['F1 Help', 'F2 Form', 'F3 Goto', 'F4 Find', 'F5 Add', 'F6 Del', 'F7 Sort', 'F9 Filter', MenuLabel], C);
      End;

    Procedure Help;
      Var
        L: TStringList;

      Begin
      L := TStringList.Create;
      Try
        L.Add('Arrow keys      move around');
        L.Add('PgUp / PgDn     a page up or down');
        L.Add('Enter           change the value under the cursor');
        L.Add('(type)          start typing to replace the value');
        L.Add('Tab             next column (Shift-Tab: previous)');
        L.Add('F2              switch between the table and the form');
        L.Add('F3              go to a record number');
        L.Add('F4              find a record (F8 finds the next one)');
        L.Add('F5              add a record');
        L.Add('F7              choose the order the records are shown in, or make an index');
        L.Add('F9              show only some records (a filter)');
        L.Add('Ctrl-P          print or save the records shown');
        L.Add('Mouse           click a cell to go there, click it again to change it,');
        L.Add('                click a key on the bottom line, the wheel scrolls');
        L.Add('Ctrl-O / F10    the menu, also: fields from a related table (shown to the right,');
        L.Add('                and changeable), change the fields of the table, colours');
        L.Add('F6              mark the record deleted / bring it back');
        L.Add('Ctrl-Z / Ctrl-Y take back the last change / do it again (this table, until you leave it)');
        L.Add('Ctrl-O          menu "records of another table that point at this one": a table of those');
        L.Add('                records only; new ones get the key; Esc comes back to this record');
        L.Add('Ctrl-O or F10   the menu (F10 is taken by some terminals)');
        L.Add('Esc             stop changing, or go back to the table list');
        PickList(S, 'Help - press Esc', L, 0);
      Finally
        L.Free;
      End;
      End;

    { ---- one-to-many: the records of another table that point at this one ---- }
    Procedure ClearDrill;
      Begin
      SetLength(StPath, 0);
      SetLength(StRec, 0);
      SetLength(StFilter, 0);
      SetLength(StFK, 0);
      SetLength(StLit, 0);
      SetLength(StTitle, 0);
      DetFilter := '';
      DetFK := '';
      DetLit := '';
      DetTitle := '';
      PendRec := 0;
      End;

    Procedure GoBack;
      Var
        k: Integer;

      Begin
      Leave := True;
      k := Length(StPath) - 1;
      If k < 0 Then Exit;
      CurPath := StPath[k];                          { back to the table above, on the record we left }
      PendRec := StRec[k];
      DetFilter := StFilter[k];
      DetFK := StFK[k];
      DetLit := StLit[k];
      DetTitle := StTitle[k];
      SetLength(StPath, k);
      SetLength(StRec, k);
      SetLength(StFilter, k);
      SetLength(StFK, k);
      SetLength(StLit, k);
      SetLength(StTitle, k);
      Reload := True;
      End;

    { a value as text that can go into an expression }
    Function LiteralOf(Const V: TXVal): String;
      Begin
      Case V.Kind Of
        xkChar:
          If Pos('"', RTrimS(V.S)) = 0 Then Result := '"' + RTrimS(V.S) + '"' Else Result := Chr(39) + RTrimS(V.S) + Chr(39);
        xkNum: Result := Trim(ValToText(V));
        xkDate: Result := 'STOD("' + DateToYMD(Round(V.N)) + '")';
        xkLogic: If V.B Then Result := '.T.' Else Result := '.F.';
      Else
        Result := 'NIL';
      End;
      End;

    Procedure DrillDown;
      Var
        Files, L: TStringList;
        SR: TSearchRec;
        Sel, PK, CK, j, n, k: Integer;
        Child, ChildName, FKName: String;
        C: TArea;
        V: TXVal;
        Lit: String;
        FKType: Char;

      Begin
      If CurRec = 0 Then Exit;
      n := A.Num;
      Files := TStringList.Create;
      Try
        If FindFirst(IncludeTrailingPathDelimiter(Dir) + '*.dbf', faAnyFile, SR) = 0 Then
          Repeat
            Files.Add(SR.Name);
          Until FindNext(SR) <> 0;
        FindClose(SR);
        Files.Sort;
        Sel := PickList(S, 'Show the records of which table that point at this one?', Files, 0);
        If Sel < 0 Then Exit;
        Child := IncludeTrailingPathDelimiter(Dir) + Files[Sel];
      Finally
        Files.Free;
      End;
      ChildName := UpperCase(ChangeFileExt(ExtractFileName(Child), ''));
      Try
        ExecLine('SELECT 0');
        ExecLine('USE "' + Child + '" ALIAS DRILLTMP');
        C := Cur;
      Except
        On E: Exception Do
          Begin
          Notice(S, E.Message, True);
          ExecLine('SELECT ' + IntToStr(n));
          A := Cur;
          Exit;
          End;
      End;
      CK := -1;
      FKName := '';
      FKType := ' ';
      L := TStringList.Create;
      Try
        For j := 1 to C.FieldCount Do
          L.Add(UpperCase(C.FieldNameOf(j)));
        CK := PickList(S, 'Which field of ' + ChildName + ' holds the key?', L, 0);
        If CK >= 0 Then
          Begin
          Inc(CK);
          FKName := UpperCase(C.FieldNameOf(CK));
          FKType := C.FieldType(CK);
          End;
      Finally
        L.Free;
      End;
      ExecLine('SELECT ' + IntToStr(C.Num));
      ExecLine('USE');
      ExecLine('SELECT ' + IntToStr(n));
      A := Cur;
      If CK < 0 Then Exit;
      L := TStringList.Create;
      Try
        For j := 1 to NOwn Do
          L.Add(UpperCase(A.FieldNameOf(j)));
        PK := PickList(S, 'It points at which field of ' + TableName + '?', L, ColIdx);
      Finally
        L.Free;
      End;
      If PK < 0 Then Exit;
      Inc(PK);
      If A.FieldType(PK) <> FKType Then
        Begin
        Notice(S, 'The two fields are not the same kind of data', True);
        Exit;
        End;
      A.GoRec(CurRec);
      V := EvalText(UpperCase(A.FieldNameOf(PK)), Self);
      Lit := LiteralOf(V);
      k := Length(StPath);
      SetLength(StPath, k + 1);
      SetLength(StRec, k + 1);
      SetLength(StFilter, k + 1);
      SetLength(StFK, k + 1);
      SetLength(StLit, k + 1);
      SetLength(StTitle, k + 1);
      StPath[k] := Path;
      StRec[k] := CurRec;
      StFilter[k] := DetFilter;
      StFK[k] := DetFK;
      StLit[k] := DetLit;
      StTitle[k] := DetTitle;
      If V.Kind = xkChar Then
        DetFilter := 'RTRIM(' + FKName + ') == ' + Lit
      Else
        DetFilter := FKName + ' == ' + Lit;
      DetFK := FKName;
      DetLit := Lit;
      DetTitle := TableName + '.' + UpperCase(A.FieldNameOf(PK)) + ' = ' + Trim(ValToText(V));
      CurPath := Child;
      PendRec := 0;
      Reload := True;
      Leave := True;
      End;

    { ---- fields from related tables ---- }
    Procedure Unrelate;
      Var
        q, n: Integer;
        Ar: TArea;

      Begin
      If Pos('->', A.FilterText) > 0 Then
        Begin
        PendRec := CurRec;                       { a filter uses them: open the table afresh }
        Reload := True;
        Leave := True;
        Exit;
        End;
      SetLength(Jr, 0);                          { the related areas it points at are going }
      JrN := 0;
      n := A.Num;
      For q := 0 to High(XArea) Do
        Begin
        Ar := XArea[q];
        If Ar.Used Then
          Begin
          ExecLine('SELECT ' + IntToStr(Ar.Num));
          ExecLine('USE');
          End;
        End;
      ExecLine('SELECT ' + IntToStr(n));
      ExecLine('SET RELATION TO');
      SetLength(XArea, 0);
      SetLength(XFld, 0);
      SetLength(XName, 0);
      A := Cur;
      SetupCols;
      FirstCol := 0;
      If ColIdx > CCount - 1 Then ColIdx := CCount - 1;
      End;

    Procedure Relate;
      Var
        Files, L: TStringList;
        SR: TSearchRec;
        Sel, PK, CK, j, n, Added: Integer;
        Child, Al, Nd: String;
        C: TArea;
        Done_: Boolean;

      Procedure Abandon;
        Begin
        If (C <> Nil) and C.Used Then
          Begin
          ExecLine('SELECT ' + IntToStr(C.Num));
          ExecLine('USE');
          End;
        ExecLine('SELECT ' + IntToStr(n));
        A := Cur;
        End;

      Begin
      If CurRec = 0 Then Exit;
      n := A.Num;
      C := Nil;
      Files := TStringList.Create;
      Try
        If FindFirst(IncludeTrailingPathDelimiter(Dir) + '*.dbf', faAnyFile, SR) = 0 Then
          Repeat
            If Not SameText(IncludeTrailingPathDelimiter(Dir) + SR.Name, Path) Then
              Files.Add(SR.Name);
          Until FindNext(SR) <> 0;
        FindClose(SR);
        Files.Sort;
        If Files.Count = 0 Then
          Begin
          Notice(S, 'There is no other table in this folder', False);
          Exit;
          End;
        Sel := PickList(S, 'Show fields from which table?', Files, 0);
        If Sel < 0 Then Exit;
        Child := IncludeTrailingPathDelimiter(Dir) + Files[Sel];
      Finally
        Files.Free;
      End;
      L := TStringList.Create;
      Try
        For j := 1 to NOwn Do
          L.Add(UpperCase(A.FieldNameOf(j)));
        PK := PickList(S, 'Which field of ' + TableName + ' points to it?', L, ColIdx);
      Finally
        L.Free;
      End;
      If PK < 0 Then Exit;
      Inc(PK);
      If A.FieldType(PK) in ['M', 'G', 'P', 'B', '0'] Then
        Begin
        Notice(S, 'A field of that kind cannot link tables', True);
        Exit;
        End;
      Inc(NRel);
      Al := 'REL' + IntToStr(NRel);
      Try
        ExecLine('SELECT 0');
        ExecLine('USE "' + Child + '" ALIAS ' + Al);
        C := Cur;
      Except
        On E: Exception Do
          Begin
          Notice(S, E.Message, True);
          ExecLine('SELECT ' + IntToStr(n));
          A := Cur;
          Exit;
          End;
      End;
      L := TStringList.Create;
      Try
        For j := 1 to C.FieldCount Do
          L.Add(UpperCase(C.FieldNameOf(j)));
        CK := PickList(S, 'It matches which field of ' + UpperCase(ChangeFileExt(ExtractFileName(Child), '')) + '?', L, 0);
      Finally
        L.Free;
      End;
      If CK < 0 Then Begin Abandon; Exit; End;
      Inc(CK);
      If C.FieldType(CK) <> A.FieldType(PK) Then
        Begin
        Notice(S, 'The two fields are not the same kind of data', True);
        Abandon;
        Exit;
        End;
      Nd := ChangeFileExt(Child, '') + '_' + LowerCase(C.FieldNameOf(CK)) + '_rel.ndx';
      Try
        ExecLine('INDEX ON ' + UpperCase(C.FieldNameOf(CK)) + ' TO "' + Nd + '"');
        ExecLine('SELECT ' + IntToStr(n));
        ExecLine('SET RELATION TO ' + UpperCase(A.FieldNameOf(PK)) + ' INTO ' + Al + ' ADDITIVE');
      Except
        On E: Exception Do
          Begin
          Notice(S, E.Message, True);
          Abandon;
          Exit;
          End;
      End;
      A := Cur;
      Added := 0;
      Repeat
        L := TStringList.Create;
        Try
          L.Add('(all the other fields)');
          For j := 1 to C.FieldCount Do
            If j <> CK Then
              L.Add(UpperCase(C.FieldNameOf(j)));
          Sel := PickList(S, 'Show which field? (Esc when done)', L, 0);
        Finally
          L.Free;
        End;
        If Sel < 0 Then Break;
        { Sel counts the "all" line first, then the fields without the key }
        n := 0;
        For j := 1 to C.FieldCount Do
          Begin
          If j = CK Then Continue;
          Inc(n);
          If (Sel = 0) or (Sel = n) Then
            Begin
            SetLength(XArea, Length(XArea) + 1);
            SetLength(XFld, Length(XFld) + 1);
            SetLength(XName, Length(XName) + 1);
            XArea[High(XArea)] := C;
            XFld[High(XFld)] := j;
            XName[High(XName)] := Al + '.' + UpperCase(C.FieldNameOf(j));
            Inc(Added);
            End;
          End;
        n := A.Num;
        Done_ := Sel = 0;
      Until Done_ or (Added >= 12);
      If Added = 0 Then
        Begin
        ExecLine('SELECT ' + IntToStr(A.Num));
        ExecLine('SET RELATION TO');
        Abandon;
        Exit;
        End;
      SetupCols;
      Msg := IntToStr(Added) + ' fields added at the right';
      End;

    Procedure DesignTable(Confirm: Boolean);
      Begin
      If Confirm and Not Ask(S, 'Change the fields? (indexes are not rebuilt)') Then Exit;
      SetLength(Jr, 0);
      JrN := 0;
      Try
        ExecLine('MODIFY STRUCTURE');
      Except
        On E: Exception Do
          Notice(S, E.Message, True);
      End;
      Reload := True;
      Leave := True;
      End;

    Procedure SettingsMenu;
      Var
        L: TStringList;
        i, Sel: Integer;

      Begin
      L := TStringList.Create;
      Try
        For i := 0 to SchemeCount - 1 Do
          L.Add(SchemeNames[i]);
        Sel := PickList(S, 'Colours', L, 0);
      Finally
        L.Free;
      End;
      If Sel < 0 Then Exit;
      SetScheme(Sel);
      SaveSettings(Sel);
      S.Colors[0] := AttrBody;
      S.Colors[1] := AttrSel;
      End;

    Procedure Menu;
      Var
        L: TStringList;
        Sel: Integer;

      Begin
      L := TStringList.Create;
      Try
        L.Add('Change the table to a form / back');
        L.Add('Go to record');
        L.Add('Find a record');
        L.Add('Find the next one');
        L.Add('Order of the records (sort)');
        L.Add('Filter: show only some records');
        L.Add('Change a field in every shown record');
        L.Add('Delete every shown record');
        L.Add('Bring back every shown record');
        L.Add('Print or save the records shown');
        L.Add('Add a record');
        L.Add('Delete / bring back this record');
        L.Add('Show fields from another table (a relation)');
        L.Add('Stop showing related tables');
        L.Add('Show the records of another table that point at this one');
        L.Add('Change the structure of the table (fields)');
        L.Add('Settings (colours)');
        L.Add('Choose another table');
        L.Add('Quit');
        Sel := PickList(S, 'Menu', L, 0);
      Finally
        L.Free;
      End;
      Case Sel Of
        0: FormMode := Not FormMode;
        1: GoToRecord;
        2: FindRecord(False);
        3: FindRecord(True);
        4: SortMenu;
        5: FilterMenu;
        6: GlobalChange(0);
        7: GlobalChange(1);
        8: GlobalChange(2);
        9: PrintMenu;
        10: AddRecord;
        11: ToggleDelete;
        12: Relate;
        13: Unrelate;
        14: DrillDown;
        15: DesignTable(True);
        16: SettingsMenu;
        17: Begin Leave := True; ClearDrill; End;
        18: Begin Leave := True; Done := True; ClearDrill; End;
      End;
      End;

    { ---- the table view ---- }
    Procedure GridEdit(First: Integer);
      Var
        EndK: Integer;

      Begin
      EndK := EditAt(ColIdx + 1, CurRow + 2, CellX(ColIdx), Wid[ColIdx], First);
      Case EndK Of
        KTab: If ColIdx < High(Wid) Then Inc(ColIdx);
        KShiftTab: If ColIdx > 0 Then Dec(ColIdx);
        KDown: MoveDown;
        KUp: MoveUp;
      End;
      End;

    Procedure GridKey(K: Integer);
      Var
        EndK: Integer;

      Begin
      Case K Of
        KUp: MoveUp;
        KDown: MoveDown;
        KPgDn: PageDown;
        KPgUp: PageUp;
        KLeft, KShiftTab: If ColIdx > 0 Then Dec(ColIdx);
        KRight, KTab: If ColIdx < High(Wid) Then Inc(ColIdx);
        KHome: ColIdx := 0;
        KEnd: ColIdx := High(Wid);
        KEnter: GridEdit(-1);
      Else
        If (K >= 32) and (K < 256) Then
          GridEdit(K);
      End;
      End;

    { ---- the form view ---- }
    Procedure DrawForm;
      Var
        j, row, LW, VW, top: Integer;
        Att: Byte;
        T: String;

      Begin
      H := S.Rows - 5;
      LW := 0;
      For j := 1 to CCount Do
        If Length(CName(j)) > LW Then LW := Length(CName(j));
      If ColIdx < FormTop Then FormTop := ColIdx;
      If ColIdx >= FormTop + H Then FormTop := ColIdx - H + 1;
      S.Clear(AttrBody);
      PutPad(S, 0, 0, S.Cols, ' ' + TableName + '  in ' + Fit(Dir, S.Cols - 20), AttrBar);
      If CurRec > 0 Then
        Begin
        A.GoRec(CurRec);
        If A.DB^.IsDeleted(CurRec) Then
          PutPad(S, 1, 2, 20, '*** deleted ***', AttrWarn);
        For row := 0 to H - 1 Do
          Begin
          j := FormTop + row + 1;
          If j > CCount Then Break;
          VW := CArea(j).FieldLen(CFld(j));
          If CType(j) in ['M', 'G', 'P'] Then VW := 40;
          If CType(j) = 'D' Then VW := 10;
          If VW > S.Cols - LW - 6 Then VW := S.Cols - LW - 6;
          S.Put(row + 2, 2, CName(j) + StringOfChar(' ', LW - Length(CName(j))), AttrHead);
          If j = ColIdx + 1 Then Att := AttrSel Else Att := AttrEdit;
          T := CCell(j);
          If CType(j) in ['M', 'G', 'P'] Then
            T := Trim(Copy(CMemo(j), 1, 200));
          PutPad(S, row + 2, LW + 4, VW, StringReplace(T, #13#10, ' ', [rfReplaceAll]), Att);
          If LW + 4 + VW + 3 < S.Cols Then
            PutPad(S, row + 2, LW + 4 + VW + 2, S.Cols - (LW + 4 + VW + 3), FieldHintOf(CArea(j), CFld(j)), AttrDim);
          End;
        End
      Else
        PutPad(S, 3, 4, 30, 'There are no records. F5 adds one.', AttrBody);
      StatusBars;
      S.GoTo_(ColIdx - FormTop + 2, LW + 4);
      End;

    Procedure FormEdit(First: Integer);
      Var
        j, LW, VW, EndK, q: Integer;

      Begin
      j := ColIdx + 1;
      LW := 0;
      For q := 1 to CCount Do
        If Length(CName(q)) > LW Then LW := Length(CName(q));
      VW := CArea(j).FieldLen(CFld(j));
      If CType(j) = 'D' Then VW := 10;
      If VW > S.Cols - LW - 6 Then VW := S.Cols - LW - 6;
      EndK := EditAt(j, ColIdx - FormTop + 2, LW + 4, VW, First);
      Case EndK Of
        KTab, KDown, KEnter: If ColIdx < CCount - 1 Then Inc(ColIdx);
        KShiftTab, KUp: If ColIdx > 0 Then Dec(ColIdx);
      End;
      End;

    Procedure FormKey(K: Integer);
      Begin
      Case K Of
        KUp, KShiftTab: If ColIdx > 0 Then Dec(ColIdx);
        KDown, KTab: If ColIdx < CCount - 1 Then Inc(ColIdx);
        KPgDn: Begin MoveDown; End;
        KPgUp: Begin MoveUp; End;
        KHome: ColIdx := 0;
        KEnd: ColIdx := CCount - 1;
        KEnter: FormEdit(0);
      Else
        If (K >= 32) and (K < 256) Then
          FormEdit(K);
      End;
      End;

    { a click or the wheel in the table or the form; the key to act on comes back, 0 when it was dealt with }
    Function MouseKey(K: Integer): Integer;
      Var
        mr, mc, j, q: Integer;

      Begin
      Result := 0;
      If (K = MouseWheelUp) or (K = MouseWheelDown) Then
        Begin
        For q := 1 to 3 Do
          If K = MouseWheelUp Then MoveUp Else MoveDown;
        Exit;
        End;
      If Not IsClick(K, mr, mc) Then
        Begin
        Result := K;
        Exit;
        End;
      If mr = S.Rows - 1 Then
        Begin
        Result := BarKey(mc);
        Exit;
        End;
      If FormMode Then
        Begin
        j := FormTop + mr - 2;
        If (mr >= 2) and (j >= 0) and (j < CCount) Then
          If j = ColIdx Then FormEdit(0) Else ColIdx := j;
        Exit;
        End;
      If mr = 1 Then
        Begin
        For j := FirstCol to FirstCol + nVis - 1 Do
          If (mc >= CellX(j)) and (mc < CellX(j) + Wid[j]) Then ColIdx := j;
        Exit;
        End;
      If (mr >= 2) and (mr - 2 < Length(Recs)) and (Recs[mr - 2] <> 0) Then
        For j := FirstCol to FirstCol + nVis - 1 Do
          If (mc >= CellX(j)) and (mc < CellX(j) + Wid[j]) Then
            Begin
            If (Recs[mr - 2] = CurRec) and (j = ColIdx) Then
              GridEdit(-1)
            Else
              Begin
              CurRec := Recs[mr - 2];
              CurRow := mr - 2;
              ColIdx := j;
              End;
            End;
      End;

    Begin
    Try
      ExecLine('CLOSE ALL');
      ExecLine('USE "' + Path + '"');
    Except
      On E: Exception Do
        Begin
        Notice(S, E.Message, True);
        Exit;
        End;
    End;
    A := Cur;
    TableName := UpperCase(ChangeFileExt(ExtractFileName(Path), ''));
    NOwn := A.FieldCount;
    NRel := 0;
    SetLength(Jr, 0);
    JrN := 0;
    Grp := 0;
    SetLength(XArea, 0);
    SetLength(XFld, 0);
    SetLength(XName, 0);
    SetupCols;
    ColIdx := 0;
    FirstCol := 0;
    FormTop := 0;
    FormMode := False;
    Leave := False;
    Msg := '';
    FirstRecord;
    If DetFilter <> '' Then
      Begin
      Try
        ExecLine('SET FILTER TO ' + DetFilter);
      Except
        On E: Exception Do
          Notice(S, E.Message, True);
      End;
      FirstRecord;
      End;
    If PendRec > 0 Then
      Begin
      If PendRec <= A.RecCount Then
        Begin
        A.GoRec(PendRec);
        ShowRecord(PendRec);
        End;
      PendRec := 0;
      End;
    If DesignFirst Then
      Begin
      DesignFirst := False;
      Notice(S, 'Name the fields, then Ctrl-W to save', False);
      DesignTable(False);
      End;
    Repeat
      If Leave Then Break;
      If FormMode Then DrawForm Else DrawGrid;
      Key := MouseKey(S.Key(-1));
      Case Key Of
        0: ;
        KEsc: GoBack;
        KF1: Help;
        KF2: FormMode := Not FormMode;
        KF3: GoToRecord;
        KF4: FindRecord(False);
        KF8: FindRecord(True);
        KF7: SortMenu;
        KF9: FilterMenu;
        16: PrintMenu;
        26: UndoRedo(True);
        25: UndoRedo(False);
        KF5: AddRecord;
        KF6: ToggleDelete;
        KF10, 15: Menu;
      Else
        If FormMode Then FormKey(Key) Else GridKey(Key);
      End;
    Until Leave;
    ExecLine('CLOSE ALL');
    End;

  Var
    Path: String;

  Begin
  Result := 0;
  S := Screen;
  XSet.Century := True;
  LoadSettings;
  S.Colors[0] := AttrBody;
  S.Colors[1] := AttrSel;
  S.Mouse(True);
  If Keys <> '' Then
    Begin
    FeedKeys(S, Keys);
    S.StopWhenEmpty := True;
    End;
  If (Start <> '') and DirectoryExists(Start) Then
    Dir := ExpandFileName(Start)
  Else
    If (Start <> '') and FileExists(Start) Then
      Dir := ExtractFilePath(ExpandFileName(Start))
    Else
      Dir := GetCurrentDir;
  Done := False;
  Reload := False;
  DesignFirst := False;
  Try
    If (Start <> '') and FileExists(Start) Then
      CurPath := ExpandFileName(Start);
    If (Start <> '') and FileExists(Start) Then
      Repeat
        Reload := False;
        Browse(CurPath);
      Until Not Reload;
    While Not Done Do
      Begin
      If Not ChooseTable(Path) Then
        Break;
      CurPath := Path;
      SetLength(StPath, 0);
      SetLength(StRec, 0);
      SetLength(StFilter, 0);
      SetLength(StFK, 0);
      SetLength(StLit, 0);
      SetLength(StTitle, 0);
      DetFilter := '';
      DetFK := '';
      DetLit := '';
      DetTitle := '';
      PendRec := 0;
      Repeat
        Reload := False;
        Browse(CurPath);
      Until Not Reload;
      End;
  Except
    On EScrKeysEnd Do ExecLine('CLOSE ALL');        { the screen stays as it is for the test to read }
  End;
  End;
