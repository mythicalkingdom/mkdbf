{ xbmem.inc - SAVE TO / RESTORE FROM (.mem files), MEMOREAD and MEMOWRIT.  Included by XBRun.

  The .mem layout is the one Clipper and Harbour write: for each variable a 32 byte header (name in 11 bytes, then the
  type with bit 7 set: C N L D; the length of a character value including its zero at offset 16, the width and decimals of a
  number at 16 and 17), then the value (characters and a zero, an 8 byte double, one byte, a date as an 8 byte double
  of its Julian day), and a final Ctrl-Z.  Arrays are not saved. }

Procedure TXInterp.SaveMemory(S: TXStmt);
  Var
    F: File;
    Names: TStringList;
    i, k, j: Integer;
    Nm, Fn, Mask: String;
    V: TXVal;
    Hdr: Array[0..31] of Byte;
    Dat: AnsiString;
    D: Double;
    Dec_: Integer;
    All, Except_: Boolean;
    Buf: AnsiString;

  Begin
  Fn := WithExt(EvalStr(S.ToE), 'mem');
  Mask := S.ToName;
  Except_ := Pos(' EXCEPT ', S.Opts) > 0;
  All := Mask = '';
  Names := TStringList.Create;
  Buf := '';
  Try
    For i := 0 to VTop.Count - 1 Do
      If FindVar(VTop[i]) >= 0 Then
        Names.Add(VTop[i]);
    For i := 0 to PubNames.Count - 1 Do
      If Names.IndexOf(PubNames[i]) < 0 Then
        Names.Add(PubNames[i]);
    For i := 0 to Names.Count - 1 Do
      Begin
      Nm := UpperCase(Names[i]);
      If Not All Then
        If MaskMatch(Mask, Nm) = Except_ Then
          Continue;
      If Not GetVar(Names[i], V) Then
        Continue;
      FillChar(Hdr, SizeOf(Hdr), 0);
      For j := 1 to Length(Nm) do
        If j <= 10 Then
          Hdr[j - 1] := Ord(Nm[j]);
      Dat := '';
      Case V.Kind Of
        xkChar:
          Begin
          Hdr[11] := $C3;
          k := Length(V.S) + 1;
          Hdr[16] := k and 255;
          Hdr[17] := k shr 8;
          Dat := V.S + #0;
          End;
        xkNum:
          Begin
          Hdr[11] := $CE;
          Dec_ := 0;
          If Frac(V.N) <> 0 Then
            Begin
            Dec_ := Length(FloatToStr(Abs(Frac(V.N)))) - 2;
            If Dec_ < 1 Then Dec_ := 1;
            If Dec_ > 15 Then Dec_ := 15;
            End;
          Hdr[16] := 10;
          If Dec_ > 0 Then
            Hdr[16] := 10 + Dec_ + 1;
          Hdr[17] := Dec_;
          D := V.N;
          SetLength(Dat, 8);
          Move(D, Dat[1], 8);
          End;
        xkLogic:
          Begin
          Hdr[11] := $CC;
          Hdr[16] := 1;
          Dat := Chr(Ord(V.B));
          End;
        xkDate:
          Begin
          Hdr[11] := $C4;
          Hdr[16] := 1;
          D := V.N;
          SetLength(Dat, 8);
          Move(D, Dat[1], 8);
          End;
      Else
        Continue;                                  { arrays, blocks and NIL are not saved }
      End;
      SetLength(Buf, Length(Buf) + 32);
      Move(Hdr[0], Buf[Length(Buf) - 31], 32);
      Buf := Buf + Dat;
      End;
    Buf := Buf + #26;
    AssignFile(F, Fn);
    {$I-}
    Rewrite(F, 1);
    {$I+}
    If IOResult <> 0 Then
      XError('Cannot create ' + Fn, 1);
    BlockWrite(F, Buf[1], Length(Buf));
    CloseFile(F);
  Finally
    Names.Free;
  End;
  End;

Procedure TXInterp.RestoreMemory(S: TXStmt);
  Var
    F: File;
    Buf: AnsiString;
    Fn, Nm: String;
    p, j, n: Integer;
    V: TXVal;
    D: Double;
    T: Byte;
    W, Dc: Integer;

  Begin
  Fn := WithExt(EvalStr(S.ToE), 'mem');
  If Not FileExists(Fn) Then
    XError('File does not exist: ' + Fn, 1);
  AssignFile(F, Fn);
  FileMode := 0;
  Reset(F, 1);
  SetLength(Buf, FileSize(F));
  If Length(Buf) > 0 Then
    BlockRead(F, Buf[1], Length(Buf));
  CloseFile(F);
  If Pos(' ADDITIVE ', S.Opts) = 0 Then
    Begin
    ReleaseAll('', False, True);
    PubNames.Clear;                                 { without ADDITIVE the PUBLIC ones go too }
    SetLength(PubVals, 0);
    End;
  p := 1;
  While p + 31 <= Length(Buf) Do
    Begin
    Nm := '';
    For j := 0 to 10 Do
      Begin
      If Buf[p + j] = #0 Then Break;
      Nm := Nm + Buf[p + j];
      End;
    T := Ord(Buf[p + 11]) and $7F;
    n := Ord(Buf[p + 16]) + 256 * Ord(Buf[p + 17]);
    W := Ord(Buf[p + 16]);
    Dc := Ord(Buf[p + 17]);
    Inc(p, 32);
    Case Chr(T) Of
      'C':
        Begin
        V := VChar(Copy(Buf, p, n - 1));
        Inc(p, n);
        End;
      'N', 'D':
        Begin
        Move(Buf[p], D, 8);
        If Chr(T) = 'N' Then V := VNumW(D, W, Dc) Else V := VDate(Round(D));
        Inc(p, 8);
        End;
      'L':
        Begin
        V := VLogic(Buf[p] <> #0);
        Inc(p);
        End;
    Else
      Break;
    End;
    Declare(UpperCase(Nm), V, False);
    End;
  End;
