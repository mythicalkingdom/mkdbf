{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit XBFunc;
{$MODE OBJFPC}{$H+}

{ XBFunc - the functions of the language that do not need a table: strings, numbers, dates, types.
  The ones that do (EOF, RECNO, FIELD ...) and the user's own live in XBRun. }

Interface

Uses XBVal, XBExpr;

Function BuiltinCall(Ctx: TXContext; Const Nm: String; Var A: Array of TXVal; Out R: TXVal): Boolean;
Function MakeDims(Var A: Array of TXVal; From: Integer; Const Nm: String): TXVal;
Function NeedArr(Const Nm: String; Var A: Array of TXVal; i: Integer): TXArray;

Implementation

Uses SysUtils, Math, XBPict, XBHb;

Procedure ArgErr(Const Nm: String);
  Begin
  XError('Argument error in ' + Nm, 1099);
  End;

Function NeedC(Const Nm: String; Var A: Array of TXVal; i: Integer): AnsiString;
  Begin
  If (i > High(A)) or (A[i].Kind <> xkChar) Then
    ArgErr(Nm);
  Result := A[i].S;
  End;

Function NeedN(Const Nm: String; Var A: Array of TXVal; i: Integer): Double;
  Begin
  If (i > High(A)) or (A[i].Kind <> xkNum) Then
    ArgErr(Nm);
  Result := A[i].N;
  End;

Function NeedD(Const Nm: String; Var A: Array of TXVal; i: Integer): Int64;
  Begin
  If (i > High(A)) or Not (A[i].Kind in [xkDate, xkStamp]) Then
    ArgErr(Nm);
  Result := Round(A[i].N);
  End;

Function OptN(Var A: Array of TXVal; i: Integer; Def: Double): Double;
  Begin
  If (i <= High(A)) and (A[i].Kind = xkNum) Then
    Result := A[i].N
  Else
    Result := Def;
  End;

Function Has(Var A: Array of TXVal; i: Integer): Boolean;
  Begin
  Result := (i <= High(A)) and (A[i].Kind <> xkNil);
  End;

{ a value as the text PADR and friends make of it }
Function AsText(Const V: TXVal): AnsiString;
  Begin
  If V.Kind = xkNum Then
    Result := LTrimS(ValToText(V))
  Else
    Result := ValToText(V);
  End;

Function PadChar(Var A: Array of TXVal; i: Integer): Char;
  Begin
  Result := ' ';
  If (i <= High(A)) and (A[i].Kind = xkChar) and (A[i].S <> '') Then
    Result := A[i].S[1];
  End;

Function IsEmptyVal(Const V: TXVal): Boolean;
  Var
    i: Integer;

  Begin
  Case V.Kind Of
    xkNil: Result := True;
    xkChar:
      Begin
      Result := True;
      For i := 1 to Length(V.S) Do
        If Not (V.S[i] in [' ', #9, #10, #13]) Then
          Result := False;
      End;
    xkNum: Result := V.N = 0;
    xkDate: Result := V.N <= 0;
    xkStamp: Result := (V.N <= 0) and (V.W = 0);
    xkLogic: Result := Not V.B;
    xkArray: Result := Length(VArrayOf(V).Items) = 0;
    xkHash: Result := Length(VHashOf(V).Keys) = 0;
  Else
    Result := False;
  End;
  End;

Function Substr(Const S: AnsiString; Start: Integer; Len: Integer; HasLen: Boolean): AnsiString;
  Begin
  If Start < 0 Then
    Begin
    Start := Length(S) + Start + 1;
    If Start < 1 Then
      Start := 1;
    End
  Else
    If Start = 0 Then
      Start := 1;
  If Start > Length(S) Then
    Begin
    Result := '';
    Exit;
    End;
  If Not HasLen Then
    Len := Length(S) - Start + 1;
  If Len < 0 Then
    Len := 0;
  Result := Copy(S, Start, Len);
  End;


{ ---------------- arrays and code blocks ---------------- }

Function NeedArr(Const Nm: String; Var A: Array of TXVal; i: Integer): TXArray;
  Begin
  If (i > High(A)) or (A[i].Kind <> xkArray) Then
    ArgErr(Nm);
  Result := VArrayOf(A[i]);
  End;

Function DeepCopy(Const V: TXVal): TXVal;
  Var
    i: Integer;
    Src, Dst: TXArray;

  Begin
  If V.Kind <> xkArray Then
    Begin
    Result := V;
    Exit;
    End;
  Src := VArrayOf(V);
  Result := VArray(Length(Src.Items));
  Dst := VArrayOf(Result);
  For i := 0 to High(Src.Items) Do
    Dst.Items[i] := DeepCopy(Src.Items[i]);
  End;

{ ARRAY(2, 3) makes an array of 2 arrays of 3 }
Function MakeDims(Var A: Array of TXVal; From: Integer; Const Nm: String): TXVal;
  Var
    i, n: Integer;

  Begin
  If (From > High(A)) or (A[From].Kind <> xkNum) Then
    ArgErr(Nm);
  n := Round(A[From].N);
  If n < 0 Then
    n := 0;
  Result := VArray(n);
  If From < High(A) Then
    For i := 0 to n - 1 Do
      VArrayOf(Result).Items[i] := MakeDims(A, From + 1, Nm);
  End;

Function CallBlk(Ctx: TXContext; Const B: TXVal; Var Args: Array of TXVal): TXVal;
  Begin
  If B.Kind <> xkBlock Then
    XError('Argument error: code block expected', 1068);
  Result := Ctx.RunBlock(TXBlock(B.Obj.Instance), Args);
  End;

Function SortBefore(Ctx: TXContext; Const Blk, X, Y: TXVal): Boolean;
  Var
    Args: Array of TXVal;
    V: TXVal;

  Begin
  If Blk.Kind = xkBlock Then
    Begin
    SetLength(Args, 2);
    Args[0] := X;
    Args[1] := Y;
    V := CallBlk(Ctx, Blk, Args);
    Result := (V.Kind = xkLogic) and V.B;
    End
  Else
    Result := ValCompare(X, Y) <= 0;       { <= keeps equal elements in order }
  End;

Procedure MergeSort(Ctx: TXContext; Var Items: Array of TXVal; Lo, Hi: Integer; Const Blk: TXVal);
  Var
    Mid, i, j, k: Integer;
    Tmp: Array of TXVal;

  Begin
  If Hi <= Lo Then
    Exit;
  Mid := (Lo + Hi) div 2;
  MergeSort(Ctx, Items, Lo, Mid, Blk);
  MergeSort(Ctx, Items, Mid + 1, Hi, Blk);
  SetLength(Tmp, Hi - Lo + 1);
  i := Lo;
  j := Mid + 1;
  k := 0;
  While (i <= Mid) and (j <= Hi) Do
    Begin
    If SortBefore(Ctx, Blk, Items[i], Items[j]) Then
      Begin
      Tmp[k] := Items[i];
      Inc(i);
      End
    Else
      Begin
      Tmp[k] := Items[j];
      Inc(j);
      End;
    Inc(k);
    End;
  While i <= Mid Do
    Begin
    Tmp[k] := Items[i];
    Inc(i);
    Inc(k);
    End;
  While j <= Hi Do
    Begin
    Tmp[k] := Items[j];
    Inc(j);
    Inc(k);
    End;
  For k := 0 to High(Tmp) Do
    Items[Lo + k] := Tmp[k];
  End;

{ the start and count arguments of AEVAL, ASCAN, ASORT, AFILL: 1 based start, clipped to the array }
Procedure Range(Var A: Array of TXVal; iStart: Integer; Len: Integer; Out First, Last: Integer);
  Var
    c: Integer;

  Begin
  First := 1;
  If (iStart <= High(A)) and (A[iStart].Kind = xkNum) Then
    First := Round(A[iStart].N);
  If First < 1 Then
    First := 1;
  Last := Len;
  If (iStart + 1 <= High(A)) and (A[iStart + 1].Kind = xkNum) Then
    Begin
    c := Round(A[iStart + 1].N);
    If First + c - 1 < Last Then
      Last := First + c - 1;
    End;
  End;

Function ArrayCall(Ctx: TXContext; Const Nm: String; Var A: Array of TXVal; Out R: TXVal): Boolean;
  Var
    Arr, Arr2: TXArray;
    i, n, F, L: Integer;
    Args: Array of TXVal;
    V: TXVal;

  Begin
  Result := True;
  R := VNil;
  If Nm = 'ARRAY' Then
    R := MakeDims(A, 0, Nm)
  Else
    If Nm = 'AADD' Then
      Begin
      Arr := NeedArr(Nm, A, 0);
      If Length(A) < 2 Then ArgErr(Nm);
      SetLength(Arr.Items, Length(Arr.Items) + 1);
      Arr.Items[High(Arr.Items)] := A[1];
      R := A[1];
      End
    Else
      If Nm = 'ASIZE' Then
        Begin
        Arr := NeedArr(Nm, A, 0);
        n := Round(NeedN(Nm, A, 1));
        If n < 0 Then n := 0;
        i := Length(Arr.Items);
        SetLength(Arr.Items, n);
        While i < n Do
          Begin
          Arr.Items[i] := VNil;
          Inc(i);
          End;
        R := A[0];
        End
      Else
        If Nm = 'ATAIL' Then
          Begin
          Arr := NeedArr(Nm, A, 0);
          If Length(Arr.Items) > 0 Then
            R := Arr.Items[High(Arr.Items)];
          End
        Else
          If Nm = 'AINS' Then
            Begin
            Arr := NeedArr(Nm, A, 0);
            n := Round(NeedN(Nm, A, 1));
            If (n < 1) or (n > Length(Arr.Items)) Then
              XError('Bound error: array access', 1132);
            For i := High(Arr.Items) downto n Do
              Arr.Items[i] := Arr.Items[i - 1];
            Arr.Items[n - 1] := VNil;
            R := A[0];
            End
          Else
            If Nm = 'ADEL' Then
              Begin
              Arr := NeedArr(Nm, A, 0);
              n := Round(NeedN(Nm, A, 1));
              If (n < 1) or (n > Length(Arr.Items)) Then
                XError('Bound error: array access', 1132);
              For i := n to High(Arr.Items) Do
                Arr.Items[i - 1] := Arr.Items[i];
              Arr.Items[High(Arr.Items)] := VNil;
              R := A[0];
              End
            Else
              If Nm = 'ACLONE' Then
                Begin
                NeedArr(Nm, A, 0);
                R := DeepCopy(A[0]);
                End
              Else
                If Nm = 'AFILL' Then
                  Begin
                  Arr := NeedArr(Nm, A, 0);
                  If Length(A) < 2 Then ArgErr(Nm);
                  Range(A, 2, Length(Arr.Items), F, L);
                  For i := F to L Do
                    Arr.Items[i - 1] := A[1];
                  R := A[0];
                  End
                Else
                  If Nm = 'ACOPY' Then
                    Begin
                    Arr := NeedArr(Nm, A, 0);
                    Arr2 := NeedArr(Nm, A, 1);
                    Range(A, 2, Length(Arr.Items), F, L);
                    n := 1;
                    If (Length(A) > 4) and (A[4].Kind = xkNum) Then
                      n := Round(A[4].N);
                    For i := F to L Do
                      Begin
                      If (n < 1) or (n > Length(Arr2.Items)) Then
                        Break;
                      Arr2.Items[n - 1] := Arr.Items[i - 1];
                      Inc(n);
                      End;
                    R := A[1];
                    End
                  Else
                    If Nm = 'ASCAN' Then
                      Begin
                      Arr := NeedArr(Nm, A, 0);
                      If Length(A) < 2 Then ArgErr(Nm);
                      Range(A, 2, Length(Arr.Items), F, L);
                      R := VInt(0);
                      For i := F to L Do
                        Begin
                        If A[1].Kind = xkBlock Then
                          Begin
                          SetLength(Args, 1);
                          Args[0] := Arr.Items[i - 1];
                          V := CallBlk(Ctx, A[1], Args);
                          If (V.Kind = xkLogic) and V.B Then
                            Begin
                            R := VInt(i);
                            Break;
                            End;
                          End
                        Else
                          If (Arr.Items[i - 1].Kind = A[1].Kind) and ValEqual(Arr.Items[i - 1], A[1], False) Then
                            Begin
                            R := VInt(i);
                            Break;
                            End;
                        End;
                      End
                    Else
                      If Nm = 'AEVAL' Then
                        Begin
                        Arr := NeedArr(Nm, A, 0);
                        If (Length(A) < 2) or (A[1].Kind <> xkBlock) Then ArgErr(Nm);
                        Range(A, 2, Length(Arr.Items), F, L);
                        i := F;
                        While (i <= L) and (i <= Length(Arr.Items)) Do
                          Begin
                          SetLength(Args, 2);
                          Args[0] := Arr.Items[i - 1];
                          Args[1] := VInt(i);
                          CallBlk(Ctx, A[1], Args);
                          Inc(i);
                          End;
                        R := A[0];
                        End
                      Else
                        If Nm = 'ASORT' Then
                          Begin
                          Arr := NeedArr(Nm, A, 0);
                          Range(A, 1, Length(Arr.Items), F, L);
                          V := VNil;
                          If (Length(A) > 3) and (A[3].Kind = xkBlock) Then
                            V := A[3];
                          If L >= F Then
                            MergeSort(Ctx, Arr.Items, F - 1, L - 1, V);
                          R := A[0];
                          End
                        Else
                          If Nm = 'EVAL' Then
                            Begin
                            If Length(A) < 1 Then ArgErr(Nm);
                            SetLength(Args, Length(A) - 1);
                            For i := 1 to High(A) Do
                              Args[i - 1] := A[i];
                            R := CallBlk(Ctx, A[0], Args);
                            End
                          Else
                            Result := False;
  End;

Function BuiltinCall(Ctx: TXContext; Const Nm: String; Var A: Array of TXVal; Out R: TXVal): Boolean;
  Var
    S, T: AnsiString;
    n, d, w, i, p: Integer;
    x: Double;
    JD: Int64;
    Y, M, DD: Integer;
    Ok: Boolean;
    N0: TXNode;
    V: TXVal;
    Cnt: Integer;
    H, Mi, Se, Ms: Word;

  Begin
  Result := True;
  R := VNil;
  If ArrayCall(Ctx, Nm, A, R) Then
    Exit;
  If HbCall(Ctx, Nm, A, R) Then
    Exit;
  Case Nm Of
    'LEN':
      Begin
      If (Length(A) >= 1) and (A[0].Kind = xkArray) Then
        Begin
        R := VInt(Length(VArrayOf(A[0]).Items));
        Exit;
        End;
      If (Length(A) >= 1) and (A[0].Kind = xkHash) Then
        Begin
        R := VInt(Length(VHashOf(A[0]).Keys));
        Exit;
        End;
      If (Length(A) < 1) or (A[0].Kind <> xkChar) Then ArgErr(Nm);
      R := VInt(Length(A[0].S));
      End;
    'SUBSTR':
      R := VChar(Substr(NeedC(Nm, A, 0), Round(NeedN(Nm, A, 1)), Round(OptN(A, 2, 0)), Has(A, 2)));
    'LEFT':
      Begin
      S := NeedC(Nm, A, 0);
      n := Round(NeedN(Nm, A, 1));
      If n < 0 Then n := 0;
      R := VChar(Copy(S, 1, n));
      End;
    'RIGHT':
      Begin
      S := NeedC(Nm, A, 0);
      n := Round(NeedN(Nm, A, 1));
      If n < 0 Then n := 0;
      If n >= Length(S) Then R := VChar(S) Else R := VChar(Copy(S, Length(S) - n + 1, n));
      End;
    'UPPER': R := VChar(UpperS(NeedC(Nm, A, 0)));
    'LOWER': R := VChar(LowerS(NeedC(Nm, A, 0)));
    'TRIM', 'RTRIM': R := VChar(RTrimS(NeedC(Nm, A, 0)));
    'LTRIM': R := VChar(LTrimS(NeedC(Nm, A, 0)));
    'ALLTRIM': R := VChar(LTrimS(RTrimS(NeedC(Nm, A, 0))));
    'AT':
      Begin
      S := NeedC(Nm, A, 0);
      T := NeedC(Nm, A, 1);
      If S = '' Then R := VInt(0) Else R := VInt(Pos(S, T));
      End;
    'RAT':
      Begin
      S := NeedC(Nm, A, 0);
      T := NeedC(Nm, A, 1);
      p := 0;
      If S <> '' Then
        For i := Length(T) - Length(S) + 1 downto 1 Do
          If Copy(T, i, Length(S)) = S Then
            Begin
            p := i;
            Break;
            End;
      R := VInt(p);
      End;
    'REPLICATE':
      Begin
      S := NeedC(Nm, A, 0);
      n := Round(NeedN(Nm, A, 1));
      T := '';
      For i := 1 to n Do T := T + S;
      R := VChar(T);
      End;
    'SPACE':
      Begin
      n := Round(NeedN(Nm, A, 0));
      If n < 0 Then n := 0;
      R := VChar(StringOfChar(' ', n));
      End;
    'PADR', 'PADL', 'PADC':
      Begin
      If Length(A) < 2 Then ArgErr(Nm);
      S := AsText(A[0]);
      n := Round(NeedN(Nm, A, 1));
      If n < 0 Then n := 0;
      If Length(S) >= n Then
        Begin
        If Nm = 'PADL' Then
          S := Copy(S, Length(S) - n + 1, n)
        Else
          S := Copy(S, 1, n);
        End
      Else
        If Nm = 'PADR' Then
          S := S + StringOfChar(PadChar(A, 2), n - Length(S))
        Else
          If Nm = 'PADL' Then
            S := StringOfChar(PadChar(A, 2), n - Length(S)) + S
          Else
            Begin
            w := (n - Length(S)) Div 2;
            S := StringOfChar(PadChar(A, 2), w) + S;
            S := S + StringOfChar(PadChar(A, 2), n - Length(S));
            End;
      R := VChar(S);
      End;
    'CHR':
      Begin
      n := Round(NeedN(Nm, A, 0));
      R := VChar(Chr(n And 255));
      End;
    'ASC':
      Begin
      S := NeedC(Nm, A, 0);
      If S = '' Then R := VInt(0) Else R := VInt(Ord(S[1]));
      End;
    'STR', 'STRZERO':
      Begin
      x := NeedN(Nm, A, 0);
      If Has(A, 1) Then
        Begin
        w := Round(NeedN(Nm, A, 1));
        d := Round(OptN(A, 2, 0));
        End
      Else
        Begin
        w := A[0].W;
        d := A[0].D;
        If w = 0 Then w := NumDigitsWidth(x, d);
        If Has(A, 2) Then d := Round(A[2].N);
        End;
      If (w > 0) and (d >= w - 1) and (d > 0) Then d := Max(0, w - 2);
      S := NumToText(x, w, d);
      If (Nm = 'STRZERO') and (Pos('*', S) = 0) Then
        Begin
        S := LTrimS(S);
        If (S <> '') and (S[1] = '-') Then
          S := '-' + StringOfChar('0', w - Length(S)) + Copy(S, 2, Length(S))
        Else
          S := StringOfChar('0', w - Length(S)) + S;
        End;
      R := VChar(S);
      End;
    'VAL':
      Begin
      S := NeedC(Nm, A, 0);
      x := TextToNum(S, w, d);
      R := VNum(x, d);
      If Length(S) > 10 Then R.W := Length(S) Else If d > 0 Then R.W := Length(S) Else R.W := Length(S);
      If R.W < 1 Then R.W := 1;
      End;
    'ISALPHA': Begin S := NeedC(Nm, A, 0); R := VLogic((S <> '') and (S[1] in ['A'..'Z', 'a'..'z'])); End;
    'ISDIGIT': Begin S := NeedC(Nm, A, 0); R := VLogic((S <> '') and (S[1] in ['0'..'9'])); End;
    'ISUPPER': Begin S := NeedC(Nm, A, 0); R := VLogic((S <> '') and (S[1] in ['A'..'Z'])); End;
    'ISLOWER': Begin S := NeedC(Nm, A, 0); R := VLogic((S <> '') and (S[1] in ['a'..'z'])); End;
    'STRTRAN':
      Begin
      S := NeedC(Nm, A, 0);
      T := NeedC(Nm, A, 1);
      If Has(A, 2) Then Result := True;
      If T = '' Then
        R := VChar(S)
      Else
        Begin
        Cnt := 0;
        i := 1;
        p := Round(OptN(A, 3, 1));
        n := Round(OptN(A, 4, 0));
        Ok := Has(A, 4);
        R := VChar('');
        w := 0;
        { p is the first occurrence to replace, n how many (all when not given) }
        Begin
          Cnt := 0;
          d := 0;
          While i <= Length(S) Do
            Begin
            If Copy(S, i, Length(T)) = T Then
              Begin
              Inc(Cnt);
              If (Cnt >= p) and ((Not Ok) or (Cnt < p + n)) Then
                Begin
                If Has(A, 2) Then R.S := R.S + A[2].S;
                Inc(i, Length(T));
                Continue;
                End;
              End;
            R.S := R.S + S[i];
            Inc(i);
            End;
        End;
        End;
      End;
    'STUFF':
      Begin
      S := NeedC(Nm, A, 0);
      p := Round(NeedN(Nm, A, 1));
      n := Round(NeedN(Nm, A, 2));
      T := NeedC(Nm, A, 3);
      If p < 1 Then p := 1;
      If p > Length(S) + 1 Then p := Length(S) + 1;
      R := VChar(Copy(S, 1, p - 1) + T + Copy(S, p + n, Length(S)));
      End;
    'ABS':
      Begin
      x := NeedN(Nm, A, 0);
      R := VNum(Abs(x), A[0].D);
      End;
    'INT':
      Begin
      x := NeedN(Nm, A, 0);
      R := VNum(Int(x), 0);
      End;
    'ROUND':
      Begin
      x := NeedN(Nm, A, 0);
      n := Round(NeedN(Nm, A, 1));
      If n < 0 Then R := VNum(RoundHalfUp(x, n), 0) Else R := VNum(RoundHalfUp(x, n), n);
      End;
    'SQRT':
      Begin
      x := NeedN(Nm, A, 0);
      If x < 0 Then x := 0;
      R := VNum(Sqrt(x), XSet.Decimals);
      End;
    'EXP': R := VNum(Exp(NeedN(Nm, A, 0)), XSet.Decimals);
    'LOG':
      Begin
      x := NeedN(Nm, A, 0);
      If x <= 0 Then R := VNum(0, XSet.Decimals) Else R := VNum(Ln(x), XSet.Decimals);
      End;
    'FLOOR': R := VNum(Floor(NeedN(Nm, A, 0)), 0);
    'CEILING': R := VNum(Ceil(NeedN(Nm, A, 0)), 0);
    'MAX', 'MIN':
      Begin
      If Length(A) < 2 Then ArgErr(Nm);
      If A[0].Kind <> A[1].Kind Then ArgErr(Nm);
      p := ValCompare(A[0], A[1]);
      If ((Nm = 'MAX') and (p >= 0)) or ((Nm = 'MIN') and (p <= 0)) Then
        R := A[0]
      Else
        R := A[1];
      If A[0].Kind = xkNum Then
        R := VNum(R.N, Max(A[0].D, A[1].D));
      End;
    'MOD':
      Begin
      x := NeedN(Nm, A, 0);
      T := '';
      If NeedN(Nm, A, 1) = 0 Then
        R := VNum(x, XSet.Decimals)
      Else
        R := VNum(x - Floor(x / A[1].N) * A[1].N, XSet.Decimals);
      End;
    'DATE':
      Begin
      DecodeDate(Now, H, Mi, Se);
      R := VDate(CivilToJD(H, Mi, Se));
      End;
    'TIME':
      Begin
      DecodeTime(Now, H, Mi, Se, Ms);
      R := VChar(Format('%.2d:%.2d:%.2d', [H, Mi, Se]));
      End;
    'SECONDS':
      Begin
      DecodeTime(Now, H, Mi, Se, Ms);
      R := VNum(H * 3600 + Mi * 60 + Se + Ms / 1000, 2);
      End;
    'CTOD': R := VDate(TextToDate(NeedC(Nm, A, 0)));
    'DTOC': R := VChar(DateToText(NeedD(Nm, A, 0)));
    'DTOS': R := VChar(DateToYMD(NeedD(Nm, A, 0)));
    'STOD': R := VDate(YMDToDate(NeedC(Nm, A, 0)));
    'DAY', 'MONTH', 'YEAR', 'DOW', 'CDOW', 'CMONTH':
      Begin
      If Length(A) < 1 Then ArgErr(Nm);
      JD := NeedD(Nm, A, 0);
      JDToCivil(JD, Y, M, DD);
      If Nm = 'DAY' Then R := VNumW(DD, 3, 0)
      Else If Nm = 'MONTH' Then R := VNumW(M, 3, 0)
      Else If Nm = 'YEAR' Then R := VNumW(Y, 5, 0)
      Else If Nm = 'DOW' Then
        Begin
        If JD <= 0 Then R := VNumW(0, 3, 0) Else R := VNumW(DayOfWeek1(JD), 3, 0);
        End
      Else If Nm = 'CDOW' Then
        Begin
        If JD <= 0 Then R := VChar('') Else R := VChar(DefaultFormatSettings.LongDayNames[DayOfWeek1(JD)]);
        End
      Else
        Begin
        If JD <= 0 Then R := VChar('') Else R := VChar(DefaultFormatSettings.LongMonthNames[M]);
        End;
      End;
    'EMPTY':
      Begin
      If Length(A) < 1 Then ArgErr(Nm);
      R := VLogic(IsEmptyVal(A[0]));
      End;
    'VALTYPE':
      Begin
      If Length(A) < 1 Then ArgErr(Nm);
      R := VChar(KindChar(A[0]));
      End;
    'TYPE':
      Begin
      S := NeedC(Nm, A, 0);
      Try
        N0 := ParseExpression(S);
        Ctx.NoLocals := True;
        Try
          V := Eval(N0, Ctx);
        Finally
          Ctx.NoLocals := False;
          N0.Free;
        End;
        R := VChar(KindChar(V));
      Except
        On EXError Do R := VChar('U');
      End;
      End;
    'ISNIL': R := VLogic((Length(A) > 0) and (A[0].Kind = xkNil));
    'TRANSFORM':
      Begin
      If Length(A) < 2 Then ArgErr(Nm);
      R := VChar(Transform(A[0], NeedC(Nm, A, 1)));
      End;
  Else
    Result := False;
  End;
  End;

End.
