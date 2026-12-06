{ xblib.inc - more of the Clipper / Harbour function library: the Db* and Ord* families, low level file functions,
  directories, times, SOUNDEX, DESCEND, BIN2x.  Included by XBRun. }

Function BinStr(N: Int64; Len: Integer): AnsiString;
  Var
    i: Integer;

  Begin
  SetLength(Result, Len);
  For i := 1 to Len Do
    Begin
    Result[i] := Chr(N and 255);
    N := N shr 8;
    End;
  End;

Function BinNum(Const S: AnsiString; Len: Integer; Signed: Boolean): Int64;
  Var
    i: Integer;

  Begin
  Result := 0;
  For i := Len downto 1 Do
    If i <= Length(S) Then
      Result := Result * 256 + Ord(S[i])
    Else
      Result := Result * 256;
  If Signed and (Result >= (Int64(1) shl (8 * Len - 1))) Then
    Result := Result - (Int64(1) shl (8 * Len));
  End;

Function SecsOf(Const T: String): Int64;
  Var
    p1, p2: Integer;
    h, m, s: Int64;

  Begin
  h := 0; m := 0; s := 0;
  p1 := Pos(':', T);
  If p1 = 0 Then
    Begin
    Result := 0;
    Exit;
    End;
  h := StrToIntDef(Copy(T, 1, p1 - 1), 0);
  p2 := Pos(':', Copy(T, p1 + 1, 20));
  If p2 = 0 Then
    m := StrToIntDef(Copy(T, p1 + 1, 2), 0)
  Else
    Begin
    m := StrToIntDef(Copy(T, p1 + 1, p2 - 1), 0);
    s := StrToIntDef(Copy(T, p1 + p2 + 1, 2), 0);
    End;
  Result := h * 3600 + m * 60 + s;
  End;

Function TimeStr(N: Int64): String;
  Begin
  N := ((N mod 86400) + 86400) mod 86400;
  Result := Format('%.2d:%.2d:%.2d', [N div 3600, (N div 60) mod 60, N mod 60]);
  End;

Function SoundexOf(Const S: String): String;
  Const
    Code = '01230120022455012623010202';          { A..Z }
  Var
    i: Integer;
    c, Last, d: Char;

  Begin
  Result := '';
  Last := '0';
  For i := 1 to Length(S) Do
    Begin
    c := UpCase(S[i]);
    If Not (c in ['A'..'Z']) Then
      Continue;
    d := Code[Ord(c) - 64];
    If Result = '' Then
      Begin
      Result := c;
      Last := d;
      End
    Else
      Begin
      If (d <> '0') and (d <> Last) Then
        Result := Result + d;
      Last := d;                                   { Harbour: H and W separate like a vowel }
      If Length(Result) = 4 Then
        Break;
      End;
    End;
  If Result = '' Then
    Result := '0000'
  Else
    While Length(Result) < 4 Do
      Result := Result + '0';
  End;

{ the lines of a text wrapped at Width (words are not cut unless longer than a line; CR LF ends a line) }
Procedure WrapLines(Const Text: String; Width, Tab: Integer; Wrap: Boolean; Lines: TStringList);
  Var
    i, n, col, brk, st: Integer;
    c: Char;
    Cur_: String;

  Begin
  Lines.Clear;
  Cur_ := '';
  col := 0;
  brk := 0;                               { position in Cur_ of the last space }
  n := Length(Text);
  i := 1;
  While i <= n Do
    Begin
    c := Text[i];
    If (c = #13) or (c = #10) Then
      Begin
      Lines.AddObject(Cur_, TObject(PtrInt(1)));          { ended by a hard return }
      Cur_ := '';
      col := 0;
      brk := 0;
      If (c = #13) and (i < n) and (Text[i + 1] = #10) Then
        Inc(i);
      Inc(i);
      Continue;
      End;
    If c = #9 Then
      Begin
      st := Tab - (col mod Tab);
      Cur_ := Cur_ + StringOfChar(' ', st);
      Inc(col, st);
      End
    Else
      Begin
      Cur_ := Cur_ + c;
      Inc(col);
      End;
    If c = ' ' Then
      brk := Length(Cur_);
    If col > Width Then
      Begin
      If Wrap and (brk > 0) and (brk < Length(Cur_)) Then
        Begin
        Lines.Add(Copy(Cur_, 1, brk - 1));
        Cur_ := Copy(Cur_, brk + 1, Length(Cur_));
        End
      Else
        Begin
        Lines.Add(Copy(Cur_, 1, Width));
        Cur_ := Copy(Cur_, Width + 1, Length(Cur_));
        End;
      col := Length(Cur_);
      brk := 0;
      End;
    Inc(i);
    End;
  If (Cur_ <> '') or (n = 0) or ((Lines.Count = 0)) Then
    Lines.Add(Cur_);
  End;

Function TXInterp.RunBlockV(Const B: TXVal): TXVal;
  Var
    NoArgs: Array of TXVal;

  Begin
  SetLength(NoArgs, 0);
  If B.Kind <> xkBlock Then
    XError('Argument error: block expected', 1);
  Result := RunBlock(TXBlock(B.Obj.Instance), NoArgs);
  End;

{ a SETKEY handler for the key: run it with the procedure name, line and READ variable }
Function TXInterp.KeyHandler(K: Integer): Boolean;
  Var
    i: Integer;
    Args: Array of TXVal;

  Begin
  Result := False;
  If InKeyHandler Then
    Exit;
  For i := 0 to High(KeyKeys) Do
    If (KeyKeys[i] = K) and (KeyBlocks[i].Kind = xkBlock) Then
      Begin
      SetLength(Args, 3);
      If CurProc <> Nil Then Args[0] := VChar(CurProc.Name) Else Args[0] := VChar('');
      Args[1] := VInt(CurLine);
      Args[2] := VChar(ReadVarName);
      InKeyHandler := True;
      Try
        RunBlock(TXBlock(KeyBlocks[i].Obj.Instance), Args);
      Finally
        InKeyHandler := False;
      End;
      Result := True;
      Exit;
      End;
  End;

Function TXInterp.LibFunc(Const Nm: String; Var A: Array of TXVal; Out R: TXVal): Boolean;
  Var
    Ar: TArea;
    i, k, n: Integer;
    S, T: String;
    V, Jv: TXVal;
    SR: TSearchRec;
    Row: TXVal;
    Items: Array of TXVal;
    Fs: TFileStream;
    Mode: Word;
    L: TStringList;

  Function HasArg(k_: Integer): Boolean;
    Begin
    Result := (k_ <= High(A)) and (A[k_].Kind <> xkNil);
    End;

  Function ArgS(k_: Integer): String;
    Begin
    If k_ <= High(A) Then
      Result := A[k_].S
    Else
      Result := '';
    End;

  Function ArgN(k_: Integer; Def: Int64): Int64;
    Begin
    If HasArg(k_) and (A[k_].Kind = xkNum) Then
      Result := Round(A[k_].N)
    Else
      Result := Def;
    End;

  Function Q(Const X: String): String;
    Begin
    Result := '"' + X + '"';
    End;

  Function NewHandle(F: TFileStream): Integer;
    Var
      q_: Integer;

    Begin
    Result := -1;
    For q_ := 3 to 63 Do
      If FileH[q_] = Nil Then
        Begin
        FileH[q_] := F;
        Result := q_;
        Exit;
        End;
    F.Free;
    End;

  Function GetH(k_: Integer): TFileStream;
    Var
      h: Int64;

    Begin
    h := ArgN(k_, -1);
    If (h >= 3) and (h <= 63) Then
      Result := FileH[h]
    Else
      Result := Nil;
    End;

  Begin
  Result := True;
  R := VNil;
  Ar := Cur;
  { ---- the Db family: the commands, as functions ---- }
  If Nm = 'DBAPPEND' Then ExecLine('APPEND BLANK')
  Else If Nm = 'DBDELETE' Then ExecLine('DELETE')
  Else If Nm = 'DBRECALL' Then ExecLine('RECALL')
  Else If Nm = 'DBCOMMIT' Then ExecLine('COMMIT')
  Else If Nm = 'DBPACK' Then ExecLine('PACK')
  Else If Nm = 'DBZAP' Then ExecLine('ZAP')
  Else If Nm = 'DBREINDEX' Then ExecLine('REINDEX')
  Else If Nm = 'DBCLOSEAREA' Then ExecLine('USE')
  Else If (Nm = 'DBUNLOCK') or (Nm = 'DBUNLOCKALL') Then
    Begin
    End
  Else If (Nm = 'DBRLOCK') or (Nm = 'RLOCK') or (Nm = 'FLOCK') or (Nm = 'DBFLOCK') Then R := VLogic(True)
  Else If Nm = 'NETERR' Then R := VLogic(False)
  Else If Nm = 'DBSELECTAREA' Then
    Begin
    If HasArg(0) and (A[0].Kind = xkNum) Then
      ExecLine('SELECT ' + IntToStr(Round(A[0].N)))
    Else
      ExecLine('SELECT ' + ArgS(0));
    End
  Else If Nm = 'DBUSEAREA' Then
    Begin
    S := 'USE ' + ArgS(2);
    If (Length(A) > 0) and (A[0].Kind = xkLogic) and A[0].B Then S := S + ' NEW';
    If HasArg(3) Then S := S + ' ALIAS ' + ArgS(3);
    If (Length(A) > 4) and (A[4].Kind = xkLogic) Then
      If A[4].B Then S := S + ' SHARED' Else S := S + ' EXCLUSIVE';
    If (Length(A) > 5) and (A[5].Kind = xkLogic) and A[5].B Then S := S + ' READONLY';
    ExecLine(S);
    End
  Else If Nm = 'DBSEEK' Then
    Begin
    NeedUsed(Ar);
    Ar.SeekVal(A[0], (Length(A) > 1) and (A[1].Kind = xkLogic) and A[1].B);
    R := VLogic(Ar.Found);
    End
  Else If Nm = 'DBSETORDER' Then
    Begin
    If (ArgN(0, 0) >= 0) and (ArgN(0, 0) <= Length(Ar.Orders)) Then      { out of range: left as it is }
      ExecLine('SET ORDER TO ' + IntToStr(ArgN(0, 0)));
    End
  Else If Nm = 'ORDSETFOCUS' Then
    Begin
    NeedUsed(Ar);
    If Ar.Ord > 0 Then R := VChar(Ar.Orders[Ar.Ord - 1].Name) Else R := VChar('');
    If HasArg(0) Then
      Begin
      If A[0].Kind = xkNum Then
        Ar.SetOrder(Round(A[0].N))
      Else
        Begin
        k := 0;
        For i := 0 to High(Ar.Orders) Do
          If UpperCase(Ar.Orders[i].Name) = UpperCase(Trim(A[0].S)) Then k := i + 1;
        Ar.SetOrder(k);
        End;
      End;
    End
  Else If Nm = 'ORDNAME' Then
    Begin
    k := ArgN(0, 0);
    If Ar.Used and (k >= 1) and (k <= Length(Ar.Orders)) Then R := VChar(Ar.Orders[k - 1].Name) Else R := VChar('');
    End
  Else If (Nm = 'ORDKEY') or (Nm = 'ORDFOR') Then
    Begin
    R := VChar('');
    k := ArgN(0, Ar.Ord);
    If Ar.Used and (Nm = 'ORDKEY') and (k >= 1) and (k <= Length(Ar.Orders)) Then
      Begin
      Ar.Orders[k - 1].Ix^.SelectTag(Ar.Orders[k - 1].Tag);
      R := VChar(Ar.Orders[k - 1].Ix^.GetKeyExpr);
      End;
    End
  Else If Nm = 'ORDCOUNT' Then R := VInt(Length(Ar.Orders))
  Else If Nm = 'ORDBAGNAME' Then
    Begin
    k := ArgN(0, Ar.Ord);
    R := VChar('');
    If Ar.Used and (k >= 1) and (k <= Length(Ar.Orders)) Then
      R := VChar(UpperCase(ChangeFileExt(ExtractFileName(Ar.Orders[k - 1].Ix^.GetFileName), '')));
    End
  Else If (Nm = 'ORDLISTADD') or (Nm = 'DBSETINDEX') Then
    Begin
    S := Ar.AddIndexFile(ArgS(0));
    If S <> '' Then XError(S, 1);
    End
  Else If (Nm = 'ORDLISTCLEAR') or (Nm = 'DBCLEARINDEX') Then Ar.ClearIndexes
  Else If Nm = 'DBCREATEINDEX' Then
    Begin
    S := 'INDEX ON ' + ArgS(1) + ' TO ' + ArgS(0);
    If (Length(A) > 3) and (A[3].Kind = xkLogic) and A[3].B Then S := S + ' UNIQUE';
    ExecLine(S);
    End
  Else If Nm = 'ORDCREATE' Then
    Begin
    { a bag of one order (NTX): the tag name becomes the name of the order }
    S := ArgS(0);
    If ExtractFileExt(S) = '' Then S := S + '.ntx';
    S := 'INDEX ON ' + ArgS(2) + ' TO ' + S;
    If (Length(A) > 4) and (A[4].Kind = xkLogic) and A[4].B Then S := S + ' UNIQUE';
    ExecLine(S);
    If (Length(Ar.Orders) > 0) and (ArgS(1) <> '') Then
      Ar.Orders[High(Ar.Orders)].Name := UpperCase(ArgS(1));
    End
  Else If (Nm = 'ORDKEYCOUNT') or (Nm = 'ORDKEYNO') Then
    Begin
    NeedUsed(Ar);
    n := 0;
    k := Ar.RecNo;
    i := 0;
    Ar.GoTopRaw;
    While Not Ar.Eof Do
      Begin
      Inc(n);
      If Ar.RecNo = k Then i := n;
      Ar.SkipRaw(1);
      End;
    Ar.GoRec(k);
    If Nm = 'ORDKEYCOUNT' Then R := VInt(n) Else R := VInt(i);
    End
  Else If Nm = 'DBSETFILTER' Then
    Begin
    If (Length(A) > 1) and (A[1].Kind = xkChar) and (A[1].S <> '') Then
      ExecLine('SET FILTER TO ' + A[1].S)
    Else
      ExecLine('SET FILTER TO');
    End
  Else If Nm = 'DBCLEARFILTER' Then ExecLine('SET FILTER TO')
  Else If Nm = 'DBFILTER' Then R := VChar(Ar.FilterText)
  Else If Nm = 'DBSETRELATION' Then
    Begin
    If (Length(A) > 0) and (A[0].Kind = xkNum) Then
      S := IntToStr(Round(A[0].N))
    Else
      S := ArgS(0);
    ExecLine('SET RELATION TO ' + ArgS(2) + ' INTO ' + S + ' ADDITIVE');
    End
  Else If Nm = 'DBCLEARRELATION' Then ExecLine('SET RELATION TO')
  Else If Nm = 'DBEVAL' Then
    Begin
    NeedUsed(Ar);
    k := ArgN(3, 0);                                  { NEXT }
    n := ArgN(4, 0);                                  { RECORD }
    If n > 0 Then
      Begin
      Ar.GoRec(n);
      If (Not HasArg(1)) or (RunBlockV(A[1]).B) Then
        RunBlockV(A[0]);
      End
    Else
      Begin
      If Not ((Length(A) > 5) and (A[5].Kind = xkLogic) and A[5].B) Then
        GoTopF(Self, Ar);
      i := 0;
      While Not Ar.Eof Do
        Begin
        If HasArg(2) and Not RunBlockV(A[2]).B Then Break;
        If (Not HasArg(1)) or RunBlockV(A[1]).B Then
          RunBlockV(A[0]);
        Inc(i);
        If (k > 0) and (i >= k) Then Break;
        SkipF(Self, Ar, 1);
        End;
      End;
    End
  Else If Nm = 'AFIELDS' Then
    Begin
    NeedUsed(Ar);
    n := 0;
    For i := 1 to Ar.FieldCount Do
      Begin
      k := 0;
      While k < 4 Do
        Begin
        If (k <= High(A)) and (A[k].Kind = xkArray) and (i <= Length(VArrayOf(A[k]).Items)) Then
          Case k Of
            0: VArrayOf(A[k]).Items[i - 1] := VChar(UpperS(Ar.FieldNameOf(i)));
            1: VArrayOf(A[k]).Items[i - 1] := VChar(Ar.FieldType(i));
            2: VArrayOf(A[k]).Items[i - 1] := VInt(Ar.FieldLen(i));
            3: VArrayOf(A[k]).Items[i - 1] := VInt(Ar.FieldDec(i));
          End;
        Inc(k);
        End;
      Inc(n);
      End;
    R := VInt(n);
    End
  { ---- low level files ---- }
  Else If Nm = 'FOPEN' Then
    Begin
    FErr := 0;
    k := ArgN(1, 0) and 3;
    If k = 0 Then Mode := fmOpenRead or fmShareDenyNone
    Else If k = 1 Then Mode := fmOpenWrite or fmShareDenyNone
    Else Mode := fmOpenReadWrite or fmShareDenyNone;
    Try
      Fs := TFileStream.Create(ArgS(0), Mode);
      R := VInt(NewHandle(Fs));
    Except
      FErr := 2;
      R := VInt(-1);
    End;
    End
  Else If Nm = 'FCREATE' Then
    Begin
    FErr := 0;
    Try
      Fs := TFileStream.Create(ArgS(0), fmCreate);
      R := VInt(NewHandle(Fs));
    Except
      FErr := 5;
      R := VInt(-1);
    End;
    End
  Else If Nm = 'FCLOSE' Then
    Begin
    Fs := GetH(0);
    If Fs = Nil Then
      Begin
      FErr := 6;
      R := VLogic(False);
      End
    Else
      Begin
      Fs.Free;
      FileH[ArgN(0, 0)] := Nil;
      R := VLogic(True);
      End;
    End
  Else If Nm = 'FWRITE' Then
    Begin
    Fs := GetH(0);
    If Fs = Nil Then
      Begin
      FErr := 6;
      R := VInt(0);
      End
    Else
      Begin
      S := ArgS(1);
      If HasArg(2) Then
        S := Copy(S, 1, ArgN(2, Length(S)));
      If S <> '' Then
        Fs.WriteBuffer(S[1], Length(S));
      R := VInt(Length(S));
      End;
    End
  Else If Nm = 'HB_JSONDECODE' Then
    Begin
    If (Length(A) < 1) or (A[0].Kind <> xkChar) Then
      XError('Argument error in HB_JSONDECODE', 1099);
    n := JsonDecode(A[0].S, Jv);
    R := VInt(n);
    SetLength(RefOut, Length(A));
    For i := 0 to High(A) Do
      RefOut[i] := A[i];
    If (n > 0) and (Length(A) > 1) Then
      RefOut[1] := Jv;
    Exit;                                    { RefOut carries the value back to the @ argument }
    End
  Else If Nm = 'FREAD' Then
    Begin
    Fs := GetH(0);
    If Fs = Nil Then
      Begin
      FErr := 6;
      R := VInt(0);
      End
    Else
      Begin
      n := ArgN(2, 0);
      SetLength(S, n);
      If n > 0 Then
        n := Fs.Read(S[1], n);
      SetLength(S, n);
      R := VInt(n);
      SetLength(RefOut, Length(A));
      For i := 0 to High(A) Do
        RefOut[i] := A[i];
      If Length(A) > 1 Then
        RefOut[1] := VChar(S);
      Exit;                                  { RefOut carries the buffer back to the @ argument }
      End;
    End
  Else If Nm = 'FSEEK' Then
    Begin
    Fs := GetH(0);
    If Fs = Nil Then
      R := VInt(-1)
    Else
      Begin
      k := ArgN(2, 0);
      If k = 0 Then R := VInt(Fs.Seek(ArgN(1, 0), soBeginning))
      Else If k = 1 Then R := VInt(Fs.Seek(ArgN(1, 0), soCurrent))
      Else R := VInt(Fs.Seek(ArgN(1, 0), soEnd));
      End;
    End
  Else If Nm = 'FERROR' Then R := VInt(FErr)
  Else If (Nm = 'HB_DIREXISTS') or (Nm = 'DIRECTORYEXISTS') Then R := VLogic(DirectoryExists(ArgS(0)))
  Else If Nm = 'HB_FILEEXISTS' Then R := VLogic(FileExists(ArgS(0)))
  Else If Nm = 'DIRCHANGE' Then
    Begin
    If SetCurrentDir(ArgS(0)) Then R := VInt(0) Else R := VInt(-1);
    End
  Else If Nm = 'MAKEDIR' Then
    Begin
    If CreateDir(ArgS(0)) Then R := VInt(0) Else R := VInt(-1);
    End
  Else If Nm = 'DIRREMOVE' Then
    Begin
    If RemoveDir(ArgS(0)) Then R := VInt(0) Else R := VInt(-1);
    End
  Else If (Nm = 'DIRECTORY') or (Nm = 'ADIR') Then
    Begin
    S := ArgS(0);
    If (Nm = 'DIRECTORY') and (S = '') Then S := '*';
    If (Nm = 'ADIR') and (S = '') Then S := '*';
    SetLength(Items, 0);
    If FindFirst(S, faAnyFile and not faDirectory, SR) = 0 Then
      Begin
      Repeat
        Row := VArray(5);
        VArrayOf(Row).Items[0] := VChar(SR.Name);
        VArrayOf(Row).Items[1] := VInt(SR.Size);
        VArrayOf(Row).Items[2] := VDate(Trunc(FileDateToDateTime(SR.Time)) + 2415019);
        VArrayOf(Row).Items[3] := VChar(FormatDateTime('hh:nn:ss', FileDateToDateTime(SR.Time)));
        VArrayOf(Row).Items[4] := VChar('A');
        SetLength(Items, Length(Items) + 1);
        Items[High(Items)] := Row;
      Until FindNext(SR) <> 0;
      FindClose(SR);
      End;
    { sorted by name, as the directory comes in on some systems in any order }
    For i := 0 to High(Items) - 1 Do
      For k := i + 1 to High(Items) Do
        If CompareStr(VArrayOf(Items[k]).Items[0].S, VArrayOf(Items[i]).Items[0].S) < 0 Then
          Begin
          Row := Items[i];
          Items[i] := Items[k];
          Items[k] := Row;
          End;
    If Nm = 'DIRECTORY' Then
      Begin
      R := VArray(Length(Items));
      For i := 0 to High(Items) Do
        VArrayOf(R).Items[i] := Items[i];
      End
    Else
      Begin
      For k := 1 to 5 Do
        If (k <= High(A) + 0) and (k - 1 <= High(A)) Then;
      For k := 0 to 4 Do
        If (k + 1 <= High(A)) and (A[k + 1].Kind = xkArray) Then
          Begin
          For i := 0 to High(Items) Do
            If i <= High(VArrayOf(A[k + 1]).Items) Then
              VArrayOf(A[k + 1]).Items[i] := VArrayOf(Items[i]).Items[k];
          End;
      R := VInt(Length(Items));
      End;
    End
  { ---- times, strings, numbers ---- }
  Else If Nm = 'SECS' Then R := VInt(SecsOf(ArgS(0)))
  Else If Nm = 'TSTRING' Then R := VChar(TimeStr(ArgN(0, 0)))
  Else If Nm = 'ELAPTIME' Then R := VChar(TimeStr(SecsOf(ArgS(1)) - SecsOf(ArgS(0))))
  Else If Nm = 'AMPM' Then
    Begin
    S := ArgS(0);
    k := StrToIntDef(Copy(S, 1, 2), 0);
    T := Copy(S, 3, Length(S));
    If k >= 12 Then
      Begin
      If k > 12 Then k := k - 12;
      R := VChar(Format('%2d', [k]) + T + ' pm');
      End
    Else
      Begin
      If k = 0 Then k := 12;
      R := VChar(Format('%2d', [k]) + T + ' am');
      End;
    End
  Else If Nm = 'SOUNDEX' Then R := VChar(SoundexOf(ArgS(0)))
  Else If Nm = 'DESCEND' Then
    Begin
    If Length(A) = 0 Then R := VNil
    Else Case A[0].Kind Of
      xkChar:
        Begin
        S := A[0].S;
        For i := 1 to Length(S) Do
          S[i] := Chr(256 - Ord(S[i]));
        R := VChar(S);
        End;
      xkNum: R := VNum(-A[0].N, XSet.Decimals);
      xkDate: R := VDate(5231808 - Round(A[0].N));
      xkLogic: R := VLogic(Not A[0].B);
    Else
      R := VNil;
    End;
    End
  Else If Nm = 'BIN2I' Then R := VInt(BinNum(ArgS(0), 2, True))
  Else If Nm = 'BIN2W' Then R := VInt(BinNum(ArgS(0), 2, False))
  Else If Nm = 'BIN2L' Then R := VInt(BinNum(ArgS(0), 4, True))
  Else If (Nm = 'I2BIN') Then R := VChar(BinStr(ArgN(0, 0), 2))
  Else If (Nm = 'L2BIN') Then R := VChar(BinStr(ArgN(0, 0), 4))
  Else If Nm = 'HB_NTOS' Then R := VChar(Trim(ValToText(A[0])))
  Else If Nm = 'HB_OSNEWLINE' Then R := VChar(#10)
  Else If (Nm = 'HB_RANDOM') or (Nm = 'RANDOM') Then
    Begin
    If HasArg(1) Then R := VNum(ArgN(0, 0) + Random * (ArgN(1, 1) - ArgN(0, 0)), 4)
    Else If HasArg(0) Then R := VNum(Random * ArgN(0, 1), 4)
    Else R := VNum(Random, 4);
    End
  Else If (Nm = 'MLCOUNT') or (Nm = 'MEMOLINE') Then
    Begin
    L := TStringList.Create;
    Try
      If Nm = 'MLCOUNT' Then
        WrapLines(ArgS(0), ArgN(1, 79), ArgN(2, 4), Not ((Length(A) > 3) and (A[3].Kind = xkLogic) and Not A[3].B), L)
      Else
        WrapLines(ArgS(0), ArgN(1, 79), ArgN(3, 4), Not ((Length(A) > 4) and (A[4].Kind = xkLogic) and Not A[4].B), L);
      If Nm = 'MLCOUNT' Then
        Begin
        If ArgS(0) = '' Then R := VInt(0) Else R := VInt(L.Count);
        End
      Else
        Begin
        k := ArgN(2, 1);
        If (k >= 1) and (k <= L.Count) and (ArgS(0) <> '') Then
          Begin
          n := ArgN(1, 79);
          S := L[k - 1];
          If L.Objects[k - 1] <> Nil Then S := S + #13;        { Harbour keeps the CR of a hard return in the line }
          R := VChar(Copy(S + StringOfChar(' ', n), 1, n));
          End
        Else
          R := VChar('');
        End;
    Finally
      L.Free;
    End;
    End
  Else If Nm = 'ISALNUM' Then R := VLogic((Length(ArgS(0)) > 0) and (UpCase(ArgS(0)[1]) in ['A'..'Z', '0'..'9']))
  Else If Nm = 'ISPUNCT' Then R := VLogic((Length(ArgS(0)) > 0) and (ArgS(0)[1] in [#33..#47, #58..#64, #91..#96, #123..#126]))
  Else If (Nm = 'HB_ISNIL') Then R := VLogic((Length(A) = 0) or (A[0].Kind = xkNil))
  Else If (Nm = 'HB_ISCHAR') or (Nm = 'ISCHARACTER') Then R := VLogic((Length(A) > 0) and (A[0].Kind = xkChar))
  Else If (Nm = 'HB_ISNUMERIC') or (Nm = 'ISNUMBER') Then R := VLogic((Length(A) > 0) and (A[0].Kind = xkNum))
  Else If (Nm = 'HB_ISDATE') or (Nm = 'ISDATE') Then R := VLogic((Length(A) > 0) and (A[0].Kind = xkDate))
  Else If (Nm = 'HB_ISLOGICAL') or (Nm = 'ISLOGICAL') Then R := VLogic((Length(A) > 0) and (A[0].Kind = xkLogic))
  Else If (Nm = 'HB_ISARRAY') or (Nm = 'ISARRAY') Then R := VLogic((Length(A) > 0) and (A[0].Kind = xkArray))
  Else If (Nm = 'HB_ISBLOCK') or (Nm = 'ISBLOCK') Then R := VLogic((Length(A) > 0) and (A[0].Kind = xkBlock))
  Else If Nm = 'HARDCR' Then
    Begin
    S := ArgS(0);
    k := Pos(#141#10, S);
    While k > 0 Do
      Begin
      S := Copy(S, 1, k - 1) + #13#10 + Copy(S, k + 2, Length(S));
      k := Pos(#141#10, S);
      End;
    R := VChar(S);
    End
  Else If Nm = 'SETKEY' Then
    Begin
    k := -1;
    For i := 0 to High(KeyKeys) Do
      If KeyKeys[i] = ArgN(0, 0) Then k := i;
    If k >= 0 Then R := KeyBlocks[k];
    If (Length(A) > 1) Then
      Begin
      If k < 0 Then
        Begin
        SetLength(KeyKeys, Length(KeyKeys) + 1);
        SetLength(KeyBlocks, Length(KeyBlocks) + 1);
        k := High(KeyKeys);
        KeyKeys[k] := ArgN(0, 0);
        End;
      KeyBlocks[k] := A[1];
      End;
    End
  Else If (Nm = 'ALTD') or (Nm = 'SETBLINK') or (Nm = 'SETCANCEL') or (Nm = 'DISPBEGIN') or (Nm = 'DISPEND') or
          (Nm = 'TONE') Then
    R := VNil
  Else If Nm = 'DISPCOUNT' Then R := VInt(0)
  Else If Nm = 'ERRORLEVEL' Then
    Begin
    R := VInt(ExitCode);
    If HasArg(0) Then ExitCode := ArgN(0, 0);
    End
  Else
    Result := False;
  End;
