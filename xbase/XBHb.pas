{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit XBHb;
{$MODE OBJFPC}{$H+}

{ XBHb - the HB_* functions of Harbour and the hash functions. }

Interface

Uses XBVal, XBExpr;

Function HbCall(Ctx: TXContext; Const Nm: String; Var A: Array of TXVal; Out R: TXVal): Boolean;
Function JsonEncode(Const V: TXVal; Human: Boolean): AnsiString;
Function JsonDecode(Const S: AnsiString; Out V: TXVal): Integer;   { how far it read, 0 when it is not JSON }

Implementation

Uses SysUtils, Classes, md5, sha1, base64, RegExpr;

Function CompareStr_(List: TStringList; i, j: Integer): Integer;
  Begin
  Result := CompareStr(List[i], List[j]);
  End;

Procedure ArgErr(Const Nm: String);
  Begin
  XError('Argument error in ' + Nm, 1099);
  End;

Function IsC(Var A: Array of TXVal; i: Integer): Boolean;
  Begin
  Result := (i <= High(A)) and (A[i].Kind = xkChar);
  End;

Function IsN(Var A: Array of TXVal; i: Integer): Boolean;
  Begin
  Result := (i <= High(A)) and (A[i].Kind = xkNum);
  End;

Function NeedHash(Const Nm: String; Var A: Array of TXVal; i: Integer): TXHash;
  Begin
  If (i > High(A)) or (A[i].Kind <> xkHash) Then ArgErr(Nm);
  Result := VHashOf(A[i]);
  End;

Function NeedKey(Const Nm: String; Var A: Array of TXVal; i: Integer): TXVal;
  Begin
  If (i > High(A)) or (A[i].Kind in [xkNil, xkArray, xkBlock, xkObject, xkHash]) Then ArgErr(Nm);
  Result := A[i];
  End;

Function ValToStr(Const V: TXVal): AnsiString;
  Begin
  Case V.Kind Of
    xkChar: Result := V.S;
    xkNil: Result := 'NIL';
    xkArray: Result := '{...}';
    xkHash: Result := '{...}';
    xkBlock: Result := '{||...}';
    xkObject: Result := '';
  Else
    Result := ValToText(V);
  End;
  End;

Function HexOf(Const S: AnsiString): AnsiString;
  Var
    i: Integer;

  Begin
  Result := '';
  For i := 1 to Length(S) Do
    Result := Result + LowerCase(IntToHex(Ord(S[i]), 2));
  End;

Function WildMatch(Const Pat, S: String; PI, SI: Integer; NoCase: Boolean): Boolean;
  Begin
  While PI <= Length(Pat) Do
    Begin
    If Pat[PI] = '*' Then
      Begin
      While (PI <= Length(Pat)) and (Pat[PI] = '*') Do
        Inc(PI);
      If PI > Length(Pat) Then
        Begin
        Result := True;
        Exit;
        End;
      While SI <= Length(S) + 1 Do
        Begin
        If WildMatch(Pat, S, PI, SI, NoCase) Then
          Begin
          Result := True;
          Exit;
          End;
        Inc(SI);
        End;
      Result := False;
      Exit;
      End;
    If SI > Length(S) Then
      Begin
      Result := False;
      Exit;
      End;
    If Not ((Pat[PI] = '?') or (Pat[PI] = S[SI]) or (NoCase and (UpCase(Pat[PI]) = UpCase(S[SI])))) Then
      Begin
      Result := False;
      Exit;
      End;
    Inc(PI);
    Inc(SI);
    End;
  Result := SI > Length(S);
  End;

Function Crc32Of(Const S: AnsiString): Cardinal;
  Var
    i, k: Integer;
    c: Cardinal;

  Begin
  c := $FFFFFFFF;
  For i := 1 to Length(S) Do
    Begin
    c := c xor Ord(S[i]);
    For k := 1 to 8 Do
      If (c and 1) <> 0 Then c := (c shr 1) xor $EDB88320 Else c := c shr 1;
    End;
  Result := c xor $FFFFFFFF;
  End;

{ the UTF-8 characters of a string, each as its bytes }
Procedure Utf8Split(Const S: AnsiString; L: TStringList);
  Var
    i, n: Integer;

  Begin
  i := 1;
  While i <= Length(S) Do
    Begin
    n := 1;
    If Ord(S[i]) >= $F0 Then n := 4 Else If Ord(S[i]) >= $E0 Then n := 3 Else If Ord(S[i]) >= $C0 Then n := 2;
    L.Add(Copy(S, i, n));
    Inc(i, n);
    End;
  End;


{ ---------------- JSON ---------------- }

Function StampText(Const V: TXVal): AnsiString; Forward;

Function JsonStr(Const S: AnsiString): AnsiString;
  Var
    i: Integer;

  Begin
  Result := '"';
  For i := 1 to Length(S) Do
    Case S[i] Of
      '"': Result := Result + '\"';
      '\': Result := Result + '\\';
      #8: Result := Result + '\b';
      #9: Result := Result + '\t';
      #10: Result := Result + '\n';
      #12: Result := Result + '\f';
      #13: Result := Result + '\r';
    Else
      If S[i] < ' ' Then
        Result := Result + '\u00' + IntToHex(Ord(S[i]), 2)
      Else
        Result := Result + S[i];
    End;
  Result := Result + '"';
  End;

Function JsonEnc(Const V: TXVal; Human: Boolean; Level: Integer): AnsiString;
  Var
    i, k: Integer;
    L: TStringList;
    H: TXHash;
    Pad, Pad1, Item: AnsiString;

  Begin
  Pad := StringOfChar(' ', Level * 2);
  Pad1 := StringOfChar(' ', Level * 2 + 2);
  Case V.Kind Of
    xkNil: Result := 'null';
    xkLogic: If V.B Then Result := 'true' Else Result := 'false';
    xkNum: Result := Trim(ValToText(V));
    xkChar: Result := JsonStr(V.S);
    xkDate: Result := JsonStr(DateToYMD(Round(V.N)));
    xkStamp: Result := JsonStr(StampText(V));
    xkArray:
      Begin
      If Length(VArrayOf(V).Items) = 0 Then
        Result := '[]'
      Else
        Begin
        Result := '[';
        If Human Then Result := Result + LineEnding;
        For i := 0 to High(VArrayOf(V).Items) Do
          Begin
          If i > 0 Then
            Begin
            Result := Result + ',';
            If Human Then Result := Result + LineEnding;
            End;
          If Human Then Result := Result + Pad1;
          Result := Result + JsonEnc(VArrayOf(V).Items[i], Human, Level + 1);
          End;
        If Human Then Result := Result + LineEnding + Pad;
        Result := Result + ']';
        End;
      End;
    xkHash:
      Begin
      H := VHashOf(V);
      L := TStringList.Create;
      Try
        L.CaseSensitive := True;
        For i := 0 to High(H.Keys) Do
          If H.Keys[i].Kind = xkChar Then L.AddObject(H.Keys[i].S, TObject(PtrInt(i)));
        L.CustomSort(@CompareStr_);
        If L.Count = 0 Then
          Result := '{}'
        Else
          Begin
          Result := '{';
          If Human Then Result := Result + LineEnding;
          For i := 0 to L.Count - 1 Do
            Begin
            If i > 0 Then
              Begin
              Result := Result + ',';
              If Human Then Result := Result + LineEnding;
              End;
            k := PtrInt(L.Objects[i]);
            If Human Then Result := Result + Pad1;
            Result := Result + JsonStr(L[i]);
            If Human Then
              Begin
              Result := Result + ' : ';
              If H.Vals[k].Kind in [xkArray, xkHash] Then
                Result := Result + LineEnding + Pad1;
              End
            Else
              Result := Result + ':';
            Result := Result + JsonEnc(H.Vals[k], Human, Level + 1);
            End;
          If Human Then Result := Result + LineEnding + Pad;
          Result := Result + '}';
          End;
      Finally
        L.Free;
      End;
      End;
  Else
    Result := 'null';
  End;
  End;

Function JsonEncode(Const V: TXVal; Human: Boolean): AnsiString;
  Begin
  Result := JsonEnc(V, Human, 0);
  End;

Function JsonDecode(Const S: AnsiString; Out V: TXVal): Integer;
  Var
    P: Integer;
    Bad: Boolean;

  Procedure Skip;
    Begin
    While (P <= Length(S)) and (S[P] in [' ', #9, #10, #13]) Do
      Inc(P);
    End;

  Function Utf8Of(n: Integer): AnsiString;
    Begin
    If n < $80 Then Result := Chr(n)
    Else If n < $800 Then Result := Chr($C0 or (n shr 6)) + Chr($80 or (n and $3F))
    Else Result := Chr($E0 or (n shr 12)) + Chr($80 or ((n shr 6) and $3F)) + Chr($80 or (n and $3F));
    End;

  Function Value: TXVal;
    Var
      T: AnsiString;
      Key, Item: TXVal;
      St, Dec: Integer;
      c: Char;
      Num: Double;

    Begin
    Result := VNil;
    Skip;
    If (P > Length(S)) or Bad Then
      Begin
      Bad := True;
      Exit;
      End;
    c := S[P];
    If c = '"' Then
      Begin
      Inc(P);
      T := '';
      While (P <= Length(S)) and (S[P] <> '"') Do
        Begin
        If S[P] = '\' Then
          Begin
          Inc(P);
          If P > Length(S) Then Break;
          Case S[P] Of
            'n': T := T + #10;
            't': T := T + #9;
            'r': T := T + #13;
            'b': T := T + #8;
            'f': T := T + #12;
            'u':
              Begin
              T := T + Utf8Of(StrToIntDef('$' + Copy(S, P + 1, 4), 63));
              Inc(P, 4);
              End;
          Else
            T := T + S[P];
          End;
          End
        Else
          T := T + S[P];
        Inc(P);
        End;
      If P > Length(S) Then Bad := True Else Inc(P);
      Result := VChar(T);
      End
    Else
      If c = '[' Then
        Begin
        Inc(P);
        Result := VArray(0);
        Skip;
        If (P <= Length(S)) and (S[P] = ']') Then
          Inc(P)
        Else
          Repeat
            Item := Value();
            If Bad Then Exit;
            SetLength(VArrayOf(Result).Items, Length(VArrayOf(Result).Items) + 1);
            VArrayOf(Result).Items[High(VArrayOf(Result).Items)] := Item;
            Skip;
            If (P <= Length(S)) and (S[P] = ',') Then
              Begin
              Inc(P);
              Continue;
              End;
            If (P <= Length(S)) and (S[P] = ']') Then
              Begin
              Inc(P);
              Break;
              End;
            Bad := True;
            Exit;
          Until False;
        End
      Else
        If c = '{' Then
          Begin
          Inc(P);
          Result := VHash;
          Skip;
          If (P <= Length(S)) and (S[P] = '}') Then
            Inc(P)
          Else
            Repeat
              Skip;
              If (P > Length(S)) or (S[P] <> '"') Then
                Begin
                Bad := True;
                Exit;
                End;
              Key := Value();
              Skip;
              If (P > Length(S)) or (S[P] <> ':') Then
                Begin
                Bad := True;
                Exit;
                End;
              Inc(P);
              Item := Value();
              If Bad Then Exit;
              VHashOf(Result).Put(Key, Item);
              Skip;
              If (P <= Length(S)) and (S[P] = ',') Then
                Begin
                Inc(P);
                Continue;
                End;
              If (P <= Length(S)) and (S[P] = '}') Then
                Begin
                Inc(P);
                Break;
                End;
              Bad := True;
              Exit;
            Until False;
          End
        Else
          If Copy(S, P, 4) = 'true' Then
            Begin
            Inc(P, 4);
            Result := VLogic(True);
            End
          Else
            If Copy(S, P, 5) = 'false' Then
              Begin
              Inc(P, 5);
              Result := VLogic(False);
              End
            Else
              If Copy(S, P, 4) = 'null' Then
                Inc(P, 4)
              Else
                If c in ['-', '0'..'9'] Then
                  Begin
                  St := P;
                  Dec := 0;
                  If S[P] = '-' Then Inc(P);
                  While (P <= Length(S)) and (S[P] in ['0'..'9']) Do
                    Inc(P);
                  If (P <= Length(S)) and (S[P] = '.') Then
                    Begin
                    Inc(P);
                    While (P <= Length(S)) and (S[P] in ['0'..'9']) Do
                      Begin
                      Inc(P);
                      Inc(Dec);
                      End;
                    End;
                  T := Copy(S, St, P - St);
                  Num := StrToFloatDef(StringReplace(T, '.', DefaultFormatSettings.DecimalSeparator, []), 0);
                  If Dec = 0 Then Result := VInt(Round(Num)) Else Result := VNum(Num, XSet.Decimals);
                  End
                Else
                  Bad := True;
    End;

  Begin
  P := 1;
  Bad := False;
  V := Value();
  If Bad Then
    Begin
    V := VNil;
    Result := 0;
    End
  Else
    Result := P - 1;
  End;

{ ---------------- regular expressions ---------------- }

Function MakeRe(Var A: Array of TXVal; Const Nm: String): TRegExpr;
  Const
    Cls: Array[0..6, 0..1] of String = (('[:alpha:]', 'a-zA-Z'), ('[:digit:]', '0-9'), ('[:alnum:]', 'a-zA-Z0-9'),
          ('[:space:]', '\s'), ('[:upper:]', 'A-Z'), ('[:lower:]', 'a-z'), ('[:xdigit:]', '0-9A-Fa-f'));
  Var
    T: String;
    k: Integer;

  Begin
  If Not (IsC(A, 0) and IsC(A, 1)) Then ArgErr(Nm);
  Result := TRegExpr.Create;
  Result.ModifierS := False;                          { a dot does not match a line end }
  Result.ModifierI := (Length(A) > 2) and (A[2].Kind = xkLogic) and Not A[2].B;
  Result.ModifierM := (Length(A) > 3) and (A[3].Kind = xkLogic) and A[3].B;
  Try
    T := A[0].S;
    For k := 0 to 6 Do
      T := StringReplace(T, Cls[k, 0], Cls[k, 1], [rfReplaceAll]);       { POSIX classes in a set }
    Result.Expression := T;
  Except
    Result.Free;
    XError('Argument error in ' + Nm + ': bad regular expression', 1099);
  End;
  End;

{ the groups of the last match: the whole match first, the groups after it as far as the last one that matched }
Function GroupsOf(Re: TRegExpr; Pos: Boolean): TXVal;
  Var
    i, n: Integer;
    G: TXVal;

  Begin
  n := Re.SubExprMatchCount;
  While (n > 0) and (Re.MatchPos[n] <= 0) Do
    Dec(n);                                           { groups at the end that did not take part are left out }
  Result := VArray(n + 1);
  For i := 0 to n Do
    If Pos Then
      Begin
      G := VArray(3);
      VArrayOf(G).Items[0] := VChar(Re.Match[i]);
      VArrayOf(G).Items[1] := VInt(Re.MatchPos[i]);
      VArrayOf(G).Items[2] := VInt(Re.MatchPos[i] + Re.MatchLen[i] - 1);
      VArrayOf(Result).Items[i] := G;
      End
    Else
      VArrayOf(Result).Items[i] := VChar(Re.Match[i]);
  End;

Function RegexCall(Const Nm: String; Var A: Array of TXVal; Out R: TXVal): Boolean;
  Var
    Re: TRegExpr;
    S: AnsiString;
    k, Max, Cnt, From: Integer;
    Found: Boolean;
    Last: Integer;

  Begin
  Result := True;
  R := VNil;
  Re := MakeRe(A, Nm);
  Try
    S := A[1].S;
    If (Nm = 'HB_REGEXMATCH') or (Nm = 'HB_REGEXHAS') Then
      R := VLogic(Re.Exec(S))
    Else
      If Nm = 'HB_REGEXLIKE' Then
        R := VLogic(Re.Exec(S) and (Re.MatchPos[0] = 1) and (Re.MatchLen[0] = Length(S)))
      Else
        If (Nm = 'HB_REGEX') or (Nm = 'HB_REGEXATX') Then
          Begin
          If Re.Exec(S) Then
            R := GroupsOf(Re, Nm = 'HB_REGEXATX')
          Else
            R := VArray(0);
          End
        Else
          If Nm = 'HB_REGEXALL' Then
            Begin
            R := VArray(0);
            Max := 0;
            If (Length(A) > 4) and (A[4].Kind = xkNum) Then Max := Round(A[4].N);
            Found := Re.Exec(S);
            While Found and ((Max <= 0) or (Length(VArrayOf(R).Items) < Max)) Do
              Begin
              SetLength(VArrayOf(R).Items, Length(VArrayOf(R).Items) + 1);
              VArrayOf(R).Items[High(VArrayOf(R).Items)] := GroupsOf(Re, False);
              Found := Re.ExecNext;
              End;
            End
          Else
            Begin                                       { HB_REGEXSPLIT }
            R := VArray(0);
            Max := 0;
            If (Length(A) > 4) and (A[4].Kind = xkNum) Then Max := Round(A[4].N);
            Cnt := 0;
            From := 1;
            Found := Re.Exec(S);
            While Found and ((Max <= 0) or (Cnt < Max)) Do
              Begin
              SetLength(VArrayOf(R).Items, Length(VArrayOf(R).Items) + 1);
              VArrayOf(R).Items[High(VArrayOf(R).Items)] := VChar(Copy(S, From, Re.MatchPos[0] - From));
              From := Re.MatchPos[0] + Re.MatchLen[0];
              Inc(Cnt);
              Found := Re.ExecNext;
              End;
            SetLength(VArrayOf(R).Items, Length(VArrayOf(R).Items) + 1);
            VArrayOf(R).Items[High(VArrayOf(R).Items)] := VChar(Copy(S, From, Length(S)));
            End;
  Finally
    Re.Free;
  End;
  End;

{ ---------------- hb_StrFormat ---------------- }

Function StrFormat(Var A: Array of TXVal): AnsiString;
  Var
    F, Sp, Body: AnsiString;
    i, j, k, Idx, Next, Width, Prec: Integer;
    Left, Zero, Plus, Blank: Boolean;
    Ty: Char;
    V: TXVal;
    Num: Double;

  Begin
  F := A[0].S;
  Result := '';
  Next := 1;
  i := 1;
  While i <= Length(F) Do
    Begin
    If F[i] <> '%' Then
      Begin
      Result := Result + F[i];
      Inc(i);
      Continue;
      End;
    If (i < Length(F)) and (F[i + 1] = '%') Then
      Begin
      Result := Result + '%';
      Inc(i, 2);
      Continue;
      End;
    j := i + 1;
    Idx := 0;
    k := j;
    While (k <= Length(F)) and (F[k] in ['0'..'9']) Do
      Inc(k);
    If (k > j) and (k <= Length(F)) and (F[k] = '$') Then
      Begin
      Idx := StrToInt(Copy(F, j, k - j));
      j := k + 1;
      End;
    Left := False;
    Zero := False;
    Plus := False;
    Blank := False;
    While (j <= Length(F)) and (F[j] in ['-', '0', '+', ' ']) Do
      Begin
      Case F[j] Of
        '-': Left := True;
        '0': Zero := True;
        '+': Plus := True;
        ' ': Blank := True;
      End;
      Inc(j);
      End;
    Width := 0;
    While (j <= Length(F)) and (F[j] in ['0'..'9']) Do
      Begin
      Width := Width * 10 + Ord(F[j]) - 48;
      Inc(j);
      End;
    Prec := -1;
    If (j <= Length(F)) and (F[j] = '.') Then
      Begin
      Inc(j);
      Prec := 0;
      While (j <= Length(F)) and (F[j] in ['0'..'9']) Do
        Begin
        Prec := Prec * 10 + Ord(F[j]) - 48;
        Inc(j);
        End;
      End;
    If j > Length(F) Then
      Begin
      Result := Result + Copy(F, i, Length(F));
      Break;
      End;
    Ty := F[j];
    If Not (Ty in ['d', 's', 'f', 'c', 'x', 'X']) Then
      Begin                                            { not a type Harbour knows: left as it is }
      Result := Result + Copy(F, i, j - i + 1);
      i := j + 1;
      Continue;
      End;
    If Idx = 0 Then
      Begin
      Idx := Next;
      Inc(Next);
      End;
    If Idx <= High(A) Then V := A[Idx] Else V := VNil;
    Body := '';
    Case Ty Of
      's':
        Begin
        If V.Kind = xkChar Then Body := V.S;
        If (Prec >= 0) and (Length(Body) > Prec) Then Body := Copy(Body, 1, Prec);
        Zero := False;
        End;
      'c':
        Begin
        If V.Kind = xkNum Then Body := Chr(Round(V.N) and 255);
        Zero := False;
        End;
      'd', 'x', 'X':
        Begin
        If V.Kind = xkNum Then
          Begin
          If Ty = 'd' Then Body := IntToStr(Round(V.N)) Else Body := IntToHex(Round(V.N), 1);
          If (Ty = 'x') Then Body := LowerCase(Body);
          End;
        End;
      'f':
        Begin
        If V.Kind = xkNum Then
          Begin
          If Prec < 0 Then Prec := V.D;
          Body := FloatToStrF(V.N, ffFixed, 20, Prec);
          End;
        End;
    End;
    If (Body <> '') and (Ty in ['d', 'f']) and (Body[1] <> '-') Then
      Begin
      If Plus Then Body := '+' + Body
      Else If Blank Then Body := ' ' + Body;
      End;
    If Length(Body) < Width Then
      Begin
      If Left Then
        Body := Body + StringOfChar(' ', Width - Length(Body))
      Else
        If Zero Then
          Begin
          Sp := '';
          If (Body <> '') and (Body[1] in ['-', '+', ' ']) Then
            Begin
            Sp := Body[1];
            Body := Copy(Body, 2, Length(Body));
            End;
          Body := Sp + StringOfChar('0', Width - Length(Body) - Length(Sp)) + Body;
          End
        Else
          Body := StringOfChar(' ', Width - Length(Body)) + Body;
      End;
    Result := Result + Body;
    i := j + 1;
    End;
  End;

{ ---------------- Set() ---------------- }

Var
  SetVals: Array[0..200] of TXVal;
  SetInit: Boolean;

Procedure InitSets;
  Var
    i: Integer;

  Procedure L(n: Integer; b: Boolean);
    Begin
    SetVals[n] := VLogic(b);
    End;

  Begin
  For i := 0 to 200 Do
    SetVals[i] := VNil;
  L(8, True); L(9, False); L(10, False); L(12, True); L(13, False);
  SetVals[14] := VInt(50);
  SetVals[15] := VChar('W/N,N/W,N/N,N/N,N/W');
  SetVals[16] := VInt(1);
  L(17, True); L(18, False);
  SetVals[19] := VChar('');
  SetVals[20] := VChar('SCREEN');
  L(21, False);
  SetVals[22] := VChar('');
  L(23, False);
  SetVals[24] := VChar('|lpr');
  SetVals[25] := VInt(0);
  L(26, False); L(27, False); L(28, True); L(29, False); L(30, False); L(31, True); L(32, True); L(33, False);
  SetVals[34] := VChar('::');
  L(35, False);
  SetVals[36] := VInt(0);
  L(37, False); L(38, True);
  SetVals[39] := VInt(128);
  SetVals[40] := VInt(0);
  SetVals[41] := VInt(64);
  SetVals[42] := VChar('');
  L(43, False); L(44, True); L(45, True);
  SetVals[46] := VInt(0);
  SetVals[47] := VInt(0);
  SetVals[6] := VChar('');
  SetVals[7] := VChar('');
  SetInit := True;
  End;

Function SetCall(Var A: Array of TXVal): TXVal;
  Var
    n: Integer;
    New_: TXVal;
    Has: Boolean;
    F: String;

  Begin
  If Not SetInit Then InitSets;
  If (Length(A) < 1) or (A[0].Kind <> xkNum) Then
    ArgErr('SET');
  n := Round(A[0].N);
  Has := Length(A) > 1;
  If Has Then New_ := A[1];
  Result := VNil;
  Case n Of
    1: Begin
       Result := VLogic(XSet.Exact);
       If Has and (New_.Kind = xkLogic) Then XSet.Exact := New_.B;
       End;
    2: Begin
       Result := VLogic(XSet.Fixed);
       If Has and (New_.Kind = xkLogic) Then XSet.Fixed := New_.B;
       End;
    3: Begin
       Result := VInt(XSet.Decimals);
       If Has and (New_.Kind = xkNum) and (New_.N >= 0) Then XSet.Decimals := Round(New_.N);
       End;
    4: Begin
       F := LowerCase(XSet.DateFmt);
       If XSet.Century and (Pos('yyyy', F) = 0) Then F := StringReplace(F, 'yy', 'yyyy', []);
       Result := VChar(F);
       If Has and (New_.Kind = xkChar) Then SetDateFormat(New_.S);
       End;
    5: Begin
       Result := VInt(XSet.Epoch);
       If Has and (New_.Kind = xkNum) Then XSet.Epoch := Round(New_.N);
       End;
    9: Begin
       Result := VLogic(XSet.SoftSeek);
       If Has and (New_.Kind = xkLogic) Then XSet.SoftSeek := New_.B;
       End;
    11: Begin
        Result := VLogic(XSet.Deleted);
        If Has and (New_.Kind = xkLogic) Then XSet.Deleted := New_.B;
        End;
  Else
    If (n >= 0) and (n <= 200) Then
      Begin
      Result := SetVals[n];
      If Has and (New_.Kind = SetVals[n].Kind) Then SetVals[n] := New_;
      End;
  End;
  End;

{ ---------------- arrays and text ---------------- }

{ the time as t\"...\" shows it: seconds and milliseconds only when they are there }
Function TrimMs(Ms: Integer): AnsiString;
  Begin
  Result := MsToText(Ms);
  If Ms mod 1000 = 0 Then
    Begin
    Result := Copy(Result, 1, 8);
    If (Ms div 1000) mod 60 = 0 Then Result := Copy(Result, 1, 5);
    End
  Else
    While Result[Length(Result)] = '0' Do
      Delete(Result, Length(Result), 1);
  End;

Function ExpText(Const V: TXVal): AnsiString;
  Var
    i: Integer;
    H: TXHash;

  Begin
  Case V.Kind Of
    xkNil: Result := 'NIL';
    xkChar: Result := '"' + V.S + '"';
    xkNum: Result := Trim(ValToText(V));
    xkLogic: If V.B Then Result := '.T.' Else Result := '.F.';
    xkDate: If V.N <= 0 Then Result := '0d00000000' Else Result := '0d' + DateToYMD(Round(V.N));
    xkArray:
      Begin
      Result := '{';
      For i := 0 to High(VArrayOf(V).Items) Do
        Begin
        If i > 0 Then Result := Result + ', ';
        Result := Result + ExpText(VArrayOf(V).Items[i]);
        End;
      Result := Result + '}';
      End;
    xkHash:
      Begin
      H := VHashOf(V);
      Result := '{';
      If Length(H.Keys) = 0 Then Result := Result + '=>';
      For i := 0 to High(H.Keys) Do
        Begin
        If i > 0 Then Result := Result + ', ';
        Result := Result + ExpText(H.Keys[i]) + '=>' + ExpText(H.Vals[i]);
        End;
      Result := Result + '}';
      End;
    xkStamp:
      Begin
      Result := 't"' + Copy(DateToYMD(Round(V.N)), 1, 4) + '-' + Copy(DateToYMD(Round(V.N)), 5, 2) + '-' + Copy(DateToYMD(Round(V.N)), 7, 2);
      If V.W <> 0 Then Result := Result + ' ' + TrimMs(V.W);
      Result := Result + '"';
      End;
    xkBlock: Result := '{||...}';
  Else
    Result := 'NIL';
  End;
  End;

{ MEMOTRAN: hard returns become Hard, soft ones Soft }
Function MemoTran(Const S, Hard, Soft: AnsiString): AnsiString;
  Var
    i: Integer;

  Begin
  Result := '';
  i := 1;
  While i <= Length(S) Do
    Begin
    If (S[i] = #13) and (i < Length(S)) and (S[i + 1] = #10) Then
      Begin
      Result := Result + Hard;
      Inc(i, 2);
      End
    Else
      If (S[i] = #141) and (i < Length(S)) and (S[i + 1] = #10) Then
        Begin
        Result := Result + Soft;
        Inc(i, 2);
        End
      Else
        Begin
        Result := Result + S[i];
        Inc(i);
        End;
    End;
  End;

{ where line N of S begins when it is cut into lines Width wide at spaces; 0 when there are not that many }
Function MLPosOf(Const S: AnsiString; Width, N: Integer): Integer;
  Var
    Start, i, Last, Line: Integer;

  Begin
  Result := 0;
  If (Width < 1) or (N < 1) Then Exit;
  Start := 1;
  Line := 1;
  While Start <= Length(S) Do
    Begin
    If Line = N Then
      Begin
      Result := Start;
      Exit;
      End;
    i := Start;
    Last := 0;
    While (i <= Length(S)) and (i - Start < Width) and Not (S[i] in [#13, #10]) Do
      Begin
      If S[i] = ' ' Then Last := i;
      Inc(i);
      End;
    If (i <= Length(S)) and (S[i] in [#13, #10]) Then
      Begin
      If (S[i] = #13) and (i < Length(S)) and (S[i + 1] = #10) Then Inc(i);
      Start := i + 1;
      End
    Else
      If i > Length(S) Then
        Start := Length(S) + 1
      Else
        Begin
        If (S[i] = ' ') Then
          Start := i + 1
        Else
          If Last > 0 Then Start := Last + 1 Else Start := i;
        End;
    Inc(Line);
    End;
  End;


{ ---------------- timestamps ---------------- }

Function StampText(Const V: TXVal): AnsiString;                 { YYYYMMDDHHMMSSFFF }
  Begin
  Result := DateToYMD(Round(V.N));
  If Round(V.N) <= 0 Then Result := '00000000';
  Result := Result + Format('%.2d%.2d%.2d%.3d', [V.W div 3600000, (V.W div 60000) mod 60, (V.W div 1000) mod 60, V.W mod 1000]);
  End;

Function StampFmt(Const V: TXVal; DFmt, TFmt: String): AnsiString;
  Var
    Y, M, D, i: Integer;
    F, Res, T: String;

  Begin
  If DFmt = #1 Then
    Result := DateToText(Round(V.N))
  Else
    Begin
    JDToCivil(Round(V.N), Y, M, D);
    F := LowerCase(DFmt);
    Res := '';
    i := 1;
    While i <= Length(F) Do
      Begin
      If Copy(F, i, 4) = 'yyyy' Then Begin Res := Res + Format('%.4d', [Y]); Inc(i, 4); End
      Else If Copy(F, i, 2) = 'yy' Then Begin Res := Res + Format('%.2d', [Y mod 100]); Inc(i, 2); End
      Else If Copy(F, i, 2) = 'mm' Then Begin Res := Res + Format('%.2d', [M]); Inc(i, 2); End
      Else If Copy(F, i, 2) = 'dd' Then Begin Res := Res + Format('%.2d', [D]); Inc(i, 2); End
      Else Begin Res := Res + F[i]; Inc(i); End;
      End;
    Result := Res;
    If Round(V.N) <= 0 Then Result := StringOfChar(' ', Length(Res));
    End;
  If TFmt = #1 Then
    T := MsToText(V.W)
  Else
    If TFmt = '' Then
      T := ''
    Else
    Begin
    F := LowerCase(TFmt);
    T := '';
    i := 1;
    While i <= Length(F) Do
      Begin
      If Copy(F, i, 2) = 'hh' Then Begin T := T + Format('%.2d', [V.W div 3600000]); Inc(i, 2); End
      Else If Copy(F, i, 2) = 'mm' Then Begin T := T + Format('%.2d', [(V.W div 60000) mod 60]); Inc(i, 2); End
      Else If Copy(F, i, 2) = 'ss' Then Begin T := T + Format('%.2d', [(V.W div 1000) mod 60]); Inc(i, 2); End
      Else If Copy(F, i, 3) = 'fff' Then Begin T := T + Format('%.3d', [V.W mod 1000]); Inc(i, 3); End
      Else Begin T := T + F[i]; Inc(i); End;
      End;
    End;
  If T <> '' Then
    Result := Result + ' ' + T;
  End;

{ the time of day in text: hh[:mm[:ss[.fff]]] }
Function TimePart(Const T: String; Out Ms: Integer): Boolean;
  Var
    H, Mi, Sc, k: Integer;
    Fr, Rest: String;

  Begin
  Result := False;
  Ms := 0;
  Rest := Trim(T);
  If Rest = '' Then Exit;
  H := StrToIntDef(Copy(Rest, 1, 2), -1);
  If H < 0 Then Exit;
  Mi := 0;
  Sc := 0;
  If Length(Rest) >= 5 Then Mi := StrToIntDef(Copy(Rest, 4, 2), 0);
  If Length(Rest) >= 8 Then Sc := StrToIntDef(Copy(Rest, 7, 2), 0);
  If Length(Rest) > 9 Then
    Begin
    Fr := Copy(Rest, 10, 3);
    While Length(Fr) < 3 Do
      Fr := Fr + '0';
    k := StrToIntDef(Fr, 0);
  End Else k := 0;
  Ms := ((H * 60 + Mi) * 60 + Sc) * 1000 + k;
  Result := True;
  End;

Var
  PRowV, PColV: Integer;
  BlinkV: Boolean = True;

Function IsEmptyOrFalse(Const V: TXVal): Boolean;
  Begin
  Result := (V.Kind <> xkLogic) or Not V.B;
  End;

Function HbCall(Ctx: TXContext; Const Nm: String; Var A: Array of TXVal; Out R: TXVal): Boolean;
  Var
    H, H2: TXHash;
    Y_, M_, D_, H_, Mi_, Sc_, Ms_: Word;
    Args_: Array[0..6] of Integer;
    i, j, k, n, St, En: Integer;
    S, T: AnsiString;
    V: TXVal;
    Args: Array of TXVal;
    L: TStringList;
    x, y: Int64;

  Begin
  Result := True;
  R := VNil;
  { ---- hashes ---- }
  If Nm = 'HB_HASH' Then
    Begin
    R := VHash;
    i := 0;
    While i + 1 <= High(A) Do
      Begin
      VHashOf(R).Put(NeedKey(Nm, A, i), A[i + 1]);
      Inc(i, 2);
      End;
    End
  Else If Nm = 'HB_HGET' Then
    Begin
    H := NeedHash(Nm, A, 0);
    k := H.Find(NeedKey(Nm, A, 1));
    If k < 0 Then XError('Bound error: array access', 1132);
    R := H.Vals[k];
    End
  Else If Nm = 'HB_HGETDEF' Then
    Begin
    H := NeedHash(Nm, A, 0);
    k := H.Find(NeedKey(Nm, A, 1));
    If k < 0 Then
      Begin
      If Length(A) > 2 Then R := A[2];
      End
    Else
      R := H.Vals[k];
    End
  Else If Nm = 'HB_HSET' Then
    Begin
    H := NeedHash(Nm, A, 0);
    If Length(A) < 3 Then ArgErr(Nm);
    H.Put(NeedKey(Nm, A, 1), A[2]);
    R := A[0];
    End
  Else If Nm = 'HB_HHASKEY' Then
    Begin
    H := NeedHash(Nm, A, 0);
    R := VLogic(H.Find(NeedKey(Nm, A, 1)) >= 0);
    End
  Else If Nm = 'HB_HPOS' Then
    Begin
    H := NeedHash(Nm, A, 0);
    R := VInt(H.Find(NeedKey(Nm, A, 1)) + 1);
    End
  Else If Nm = 'HB_HDEL' Then
    Begin
    H := NeedHash(Nm, A, 0);
    k := H.Find(NeedKey(Nm, A, 1));
    If k >= 0 Then H.Delete(k);
    R := A[0];
    End
  Else If (Nm = 'HB_HKEYS') or (Nm = 'HB_HVALUES') Then
    Begin
    H := NeedHash(Nm, A, 0);
    R := VArray(Length(H.Keys));
    For i := 0 to High(H.Keys) Do
      If Nm = 'HB_HKEYS' Then VArrayOf(R).Items[i] := H.Keys[i] Else VArrayOf(R).Items[i] := H.Vals[i];
    End
  Else If (Nm = 'HB_HKEYAT') or (Nm = 'HB_HVALUEAT') or (Nm = 'HB_HPAIRAT') Then
    Begin
    H := NeedHash(Nm, A, 0);
    If Not IsN(A, 1) Then ArgErr(Nm);
    k := Round(A[1].N) - 1;
    If (k < 0) or (k > High(H.Keys)) Then XError('Bound error: array access', 1132);
    If Nm = 'HB_HKEYAT' Then
      R := H.Keys[k]
    Else
      If Nm = 'HB_HVALUEAT' Then
        Begin
        If Length(A) > 2 Then H.Vals[k] := A[2];
        R := H.Vals[k];
        End
      Else
        Begin
        R := VArray(2);
        VArrayOf(R).Items[0] := H.Keys[k];
        VArrayOf(R).Items[1] := H.Vals[k];
        End;
    End
  Else If Nm = 'HB_HCLONE' Then
    Begin
    H := NeedHash(Nm, A, 0);
    R := VHash;
    H2 := VHashOf(R);
    H2.CaseMatch := H.CaseMatch;
    SetLength(H2.Keys, Length(H.Keys));
    SetLength(H2.Vals, Length(H.Vals));
    For i := 0 to High(H.Keys) Do
      Begin
      H2.Keys[i] := H.Keys[i];
      H2.Vals[i] := H.Vals[i];
      End;
    End
  Else If Nm = 'HB_HMERGE' Then
    Begin
    H := NeedHash(Nm, A, 0);
    H2 := NeedHash(Nm, A, 1);
    For i := 0 to High(H2.Keys) Do
      H.Put(H2.Keys[i], H2.Vals[i]);
    R := A[0];
    End
  Else If Nm = 'HB_HEVAL' Then
    Begin
    H := NeedHash(Nm, A, 0);
    If (Length(A) < 2) or (A[1].Kind <> xkBlock) Then ArgErr(Nm);
    For i := 0 to High(H.Keys) Do
      Begin
      SetLength(Args, 3);
      Args[0] := H.Keys[i];
      Args[1] := H.Vals[i];
      Args[2] := VInt(i + 1);
      Ctx.RunBlock(TXBlock(A[1].Obj.Instance), Args);
      End;
    R := A[0];
    End
  Else If Nm = 'HB_HSETCASEMATCH' Then
    Begin
    H := NeedHash(Nm, A, 0);
    R := VLogic(H.CaseMatch);
    If (Length(A) > 1) and (A[1].Kind = xkLogic) Then H.CaseMatch := A[1].B;
    End
  Else If Nm = 'HB_HCASEMATCH' Then
    R := VLogic(NeedHash(Nm, A, 0).CaseMatch)
  { ---- types ---- }
  Else If Nm = 'HB_JSONENCODE' Then
    Begin
    If Length(A) < 1 Then ArgErr(Nm);
    R := VChar(JsonEncode(A[0], (Length(A) > 1) and (A[1].Kind = xkLogic) and A[1].B));
    End
  Else If (Nm = 'HB_REGEX') or (Nm = 'HB_REGEXATX') or (Nm = 'HB_REGEXALL') or (Nm = 'HB_REGEXSPLIT') or
          (Nm = 'HB_REGEXMATCH') or (Nm = 'HB_REGEXLIKE') or (Nm = 'HB_REGEXHAS') Then
    RegexCall(Nm, A, R)
  Else If (Nm = 'HB_ASCAN') or (Nm = 'HB_RASCAN') Then
    Begin
    If (Length(A) < 2) or (A[0].Kind <> xkArray) Then ArgErr(Nm);
    n := Length(VArrayOf(A[0]).Items);
    St := 1;
    If IsN(A, 2) Then St := Round(A[2].N);
    If St < 1 Then St := 1;
    En := n;
    If IsN(A, 3) Then En := St + Round(A[3].N) - 1;
    If En > n Then En := n;
    k := 0;
    j := St;
    If Nm = 'HB_RASCAN' Then j := En;
    While (j >= St) and (j <= En) Do
      Begin
      V := VArrayOf(A[0]).Items[j - 1];
      If A[1].Kind = xkBlock Then
        Begin
        SetLength(Args, 2);
        Args[0] := V;
        Args[1] := VInt(j);
        If Not IsEmptyOrFalse(Ctx.RunBlock(TXBlock(A[1].Obj.Instance), Args)) Then k := j;
        End
      Else
        If V.Kind = A[1].Kind Then
          Case V.Kind Of
            xkChar:
              If ((Length(A) > 4) and (A[4].Kind = xkLogic) and A[4].B) or XSet.Exact Then
                Begin
                If V.S = A[1].S Then k := j;
                End
              Else
                If (A[1].S <> '') and (Copy(V.S, 1, Length(A[1].S)) = A[1].S) Then k := j;
            xkNum, xkDate: If V.N = A[1].N Then k := j;
            xkLogic: If V.B = A[1].B Then k := j;
            xkNil: k := j;
          Else
            If V.Obj = A[1].Obj Then k := j;
          End;
      If k > 0 Then Break;
      If Nm = 'HB_RASCAN' Then Dec(j) Else Inc(j);
      End;
    R := VInt(k);
    End
  Else If (Nm = 'HB_AINS') or (Nm = 'HB_ADEL') Then
    Begin
    If (Length(A) < 2) or (A[0].Kind <> xkArray) or Not IsN(A, 1) Then ArgErr(Nm);
    n := Length(VArrayOf(A[0]).Items);
    k := Round(A[1].N);
    If (k >= 1) and (k <= n) Then
      Begin
      If Nm = 'HB_AINS' Then
        Begin
        If (Length(A) > 3) and (A[3].Kind = xkLogic) and A[3].B Then
          SetLength(VArrayOf(A[0]).Items, n + 1);
        For j := Length(VArrayOf(A[0]).Items) - 1 downto k Do
          VArrayOf(A[0]).Items[j] := VArrayOf(A[0]).Items[j - 1];
        If Length(A) > 2 Then VArrayOf(A[0]).Items[k - 1] := A[2] Else VArrayOf(A[0]).Items[k - 1] := VNil;
        End
      Else
        Begin
        For j := k to n - 1 Do
          VArrayOf(A[0]).Items[j - 1] := VArrayOf(A[0]).Items[j];
        VArrayOf(A[0]).Items[n - 1] := VNil;
        If (Length(A) > 2) and (A[2].Kind = xkLogic) and A[2].B Then
          SetLength(VArrayOf(A[0]).Items, n - 1);
        End;
      End;
    R := A[0];
    End
  Else If Nm = 'HB_VALTOEXP' Then
    Begin
    If Length(A) < 1 Then ArgErr(Nm);
    R := VChar(ExpText(A[0]));
    End
  Else If Nm = 'HB_DIREXISTS' Then
    Begin
    If Not IsC(A, 0) Then ArgErr(Nm);
    R := VLogic(DirectoryExists(A[0].S));
    End
  Else If Nm = 'HB_FILEEXISTS' Then
    Begin
    If Not IsC(A, 0) Then ArgErr(Nm);
    R := VLogic(FileExists(A[0].S));
    End
  Else If Nm = 'MEMOTRAN' Then
    Begin
    If Not IsC(A, 0) Then ArgErr(Nm);
    S := ';';
    T := ' ';
    If IsC(A, 1) Then S := A[1].S;
    If IsC(A, 2) Then T := A[2].S;
    R := VChar(MemoTran(A[0].S, S, T));
    End
  Else If Nm = 'MLPOS' Then
    Begin
    If Not (IsC(A, 0) and IsN(A, 1) and IsN(A, 2)) Then ArgErr(Nm);
    R := VInt(MLPosOf(A[0].S, Round(A[1].N), Round(A[2].N)));
    End
  Else If Nm = 'FIELDBLOCK' Then
    Begin
    If Not IsC(A, 0) Then ArgErr(Nm);
    R := EvalText('{|x| IIF(x == NIL, FieldGet(FieldPos("' + UpperCase(Trim(A[0].S)) + '")), FieldPut(FieldPos("' +
                  UpperCase(Trim(A[0].S)) + '"), x))}', Ctx);
    End
  Else If Nm = 'MEMVARBLOCK' Then
    Begin
    If Not IsC(A, 0) Then ArgErr(Nm);
    R := EvalText('{|x| IIF(x == NIL, ' + Trim(A[0].S) + ', ' + Trim(A[0].S) + ' := x)}', Ctx);
    End
  Else If Nm = 'ISCOLOR' Then R := VLogic(False)
  Else If Nm = 'ISPRINTER' Then R := VLogic(False)
  Else If Nm = 'HB_DATETIME' Then
    Begin
    If Length(A) = 0 Then
      Begin
      DecodeDate(Now, Y_, M_, D_);
      DecodeTime(Now, H_, Mi_, Sc_, Ms_);
      R := VStamp(CivilToJD(Y_, M_, D_), ((H_ * 60 + Mi_) * 60 + Sc_) * 1000 + Ms_);
      End
    Else
      Begin
      For i := 0 to 6 Do
        Args_[i] := 0;
      For i := 0 to High(A) Do
        If (i <= 6) and IsN(A, i) Then Args_[i] := Round(A[i].N);
      If (Args_[3] < 0) or (Args_[3] > 23) or (Args_[4] < 0) or (Args_[4] > 59) or (Args_[5] < 0) or (Args_[5] > 59) or
         (Args_[6] < 0) or (Args_[6] > 999) Then
        Begin Args_[3] := 0; Args_[4] := 0; Args_[5] := 0; Args_[6] := 0; End;
      R := VStamp(CivilToJD(Args_[0], Args_[1], Args_[2]), ((Args_[3] * 60 + Args_[4]) * 60 + Args_[5]) * 1000 + Args_[6]);
      End;
    End
  Else If Nm = 'HB_TTOS' Then
    Begin
    If (Length(A) < 1) or (A[0].Kind <> xkStamp) Then ArgErr(Nm);
    R := VChar(StampText(A[0]));
    End
  Else If Nm = 'HB_STOT' Then
    Begin
    If Not IsC(A, 0) Then ArgErr(Nm);
    S := A[0].S;
    k := 0;
    If Length(S) >= 8 Then k := Round(YMDToDate(Copy(S, 1, 8)));
    St := 0;
    If Length(S) >= 10 Then St := StrToIntDef(Copy(S, 9, 2), 0) * 3600000;
    If Length(S) >= 12 Then St := St + StrToIntDef(Copy(S, 11, 2), 0) * 60000;
    If Length(S) >= 14 Then St := St + StrToIntDef(Copy(S, 13, 2), 0) * 1000;
    If Length(S) >= 15 Then
      Begin
      T := Copy(S, 15, 3);
      While Length(T) < 3 Do
        T := T + '0';
      St := St + StrToIntDef(T, 0);
      End;
    R := VStamp(k, St);
    End
  Else If Nm = 'HB_TTOC' Then
    Begin
    If (Length(A) < 1) or (A[0].Kind <> xkStamp) Then ArgErr(Nm);
    S := #1;                                          { not given: the default }
    T := #1;
    If IsC(A, 1) Then S := A[1].S;
    If IsC(A, 2) Then T := A[2].S;
    R := VChar(StampFmt(A[0], S, T));
    End
  Else If Nm = 'HB_CTOT' Then
    Begin
    If Not IsC(A, 0) Then ArgErr(Nm);
    S := Trim(A[0].S);
    k := Pos(' ', S);
    St := 0;
    If k > 0 Then
      Begin
      T := Copy(S, k + 1, Length(S));
      S := Copy(S, 1, k - 1);
      If Not TimePart(T, St) Then St := 0;
      End;
    R := VStamp(TextToDate(S), St);
    End
  Else If Nm = 'HB_DTOT' Then
    Begin
    If (Length(A) < 1) or (A[0].Kind <> xkDate) Then ArgErr(Nm);
    St := 0;
    If IsN(A, 1) Then St := Round(A[1].N * 1000);
    R := VStamp(Round(A[0].N), St);
    End
  Else If Nm = 'HB_TTOD' Then
    Begin
    If (Length(A) < 1) or (A[0].Kind <> xkStamp) Then ArgErr(Nm);
    R := VDate(Round(A[0].N));
    End
  Else If Nm = 'HB_TTON' Then
    Begin
    If (Length(A) < 1) or (A[0].Kind <> xkStamp) Then ArgErr(Nm);
    R := VNum(A[0].N + A[0].W / 86400000.0, XSet.Decimals);
    End
  Else If Nm = 'HB_NTOT' Then
    Begin
    If Not IsN(A, 0) Then ArgErr(Nm);
    R := VStamp(Trunc(A[0].N), Round(Frac(A[0].N) * 86400000));
    End
  Else If (Nm = 'HB_HOUR') or (Nm = 'HB_MINUTE') or (Nm = 'HB_SEC') Then
    Begin
    If (Length(A) < 1) or (A[0].Kind <> xkStamp) Then ArgErr(Nm);
    If Nm = 'HB_HOUR' Then R := VNumW(A[0].W div 3600000, 3, 0)
    Else If Nm = 'HB_MINUTE' Then R := VNumW((A[0].W div 60000) mod 60, 3, 0)
    Else R := VNumW(((A[0].W div 1000) mod 60) + (A[0].W mod 1000) / 1000.0, 7, 3);
    End
  Else If Nm = 'HB_ISDATETIME' Then R := VLogic((Length(A) > 0) and (A[0].Kind in [xkDate, xkStamp]))
  Else If Nm = 'SETPRC' Then
    Begin
    If Not (IsN(A, 0) and IsN(A, 1)) Then ArgErr(Nm);
    PRowV := Round(A[0].N);
    PColV := Round(A[1].N);
    End
  Else If Nm = 'PROW' Then R := VInt(PRowV)
  Else If Nm = 'PCOL' Then R := VInt(PColV)
  Else If Nm = 'SETBLINK' Then
    Begin
    R := VLogic(BlinkV);
    If (Length(A) > 0) and (A[0].Kind = xkLogic) Then BlinkV := A[0].B;
    End
  Else If Nm = 'SETMODE' Then R := VLogic(False)
  Else If Nm = 'SETCANCEL' Then
    Begin
    If Not SetInit Then InitSets;
    R := SetVals[12];
    If (Length(A) > 0) and (A[0].Kind = xkLogic) Then SetVals[12] := A[0];
    End
  Else If Nm = 'SET' Then R := SetCall(A)
  Else If Nm = 'HB_STRFORMAT' Then
    Begin
    If Not IsC(A, 0) Then ArgErr(Nm);
    R := VChar(StrFormat(A));
    End
  Else If Nm = 'HB_ISHASH' Then R := VLogic((Length(A) > 0) and (A[0].Kind = xkHash))
  Else If Nm = 'HB_ISSTRING' Then R := VLogic((Length(A) > 0) and (A[0].Kind = xkChar))
  Else If Nm = 'HB_ISOBJECT' Then R := VLogic((Length(A) > 0) and (A[0].Kind = xkObject))
  Else If Nm = 'HB_ISEVALITEM' Then R := VLogic((Length(A) > 0) and (A[0].Kind = xkBlock))
  Else If Nm = 'HB_ISNULL' Then
    R := VLogic((Length(A) > 0) and (((A[0].Kind = xkChar) and (A[0].S = '')) or
               ((A[0].Kind = xkArray) and (Length(VArrayOf(A[0]).Items) = 0)) or
               ((A[0].Kind = xkHash) and (Length(VHashOf(A[0]).Keys) = 0))))
  Else If Nm = 'HB_DEFAULTVALUE' Then
    Begin
    If Length(A) < 2 Then ArgErr(Nm);
    If KindChar(A[0]) = KindChar(A[1]) Then R := A[0] Else R := A[1];
    End
  { ---- strings ---- }
  Else If (Nm = 'HB_AT') or (Nm = 'HB_RAT') Then
    Begin
    If Not (IsC(A, 0) and IsC(A, 1)) Then ArgErr(Nm);
    S := A[1].S;
    St := 1;
    En := Length(S);
    If IsN(A, 2) Then St := Round(A[2].N);
    If IsN(A, 3) Then En := Round(A[3].N);
    If St < 1 Then St := 1;
    If En > Length(S) Then En := Length(S);
    k := 0;
    If (A[0].S <> '') and (St <= En) Then
      Begin
      T := Copy(S, St, En - St + 1);
      If Nm = 'HB_AT' Then
        Begin
        k := Pos(A[0].S, T);
        If k > 0 Then k := k + St - 1;
        End
      Else
        Begin
        For i := Length(T) - Length(A[0].S) + 1 downto 1 Do
          If Copy(T, i, Length(A[0].S)) = A[0].S Then
            Begin
            k := i + St - 1;
            Break;
            End;
        End;
      End;
    R := VInt(k);
    End
  Else If (Nm = 'HB_ATOKENS') or (Nm = 'HB_TOKENCOUNT') or (Nm = 'HB_TOKENGET') Then
    Begin
    If Not IsC(A, 0) Then ArgErr(Nm);
    S := A[0].S;
    If Nm = 'HB_TOKENGET' Then
      Begin
      If Not IsN(A, 1) Then ArgErr(Nm);
      j := 2;
      End
    Else
      j := 1;
    T := ' ';
    If IsC(A, j) Then T := A[j].S;
    L := TStringList.Create;
    Try
      k := 1;
      i := 1;
      While i <= Length(S) + 1 Do
        Begin
        If (T <> '') and (Copy(S, i, Length(T)) = T) Then
          Begin
          L.Add(Copy(S, k, i - k));
          Inc(i, Length(T));
          k := i;
          End
        Else
          If i > Length(S) Then
            Begin
            L.Add(Copy(S, k, i - k));
            Inc(i);
            End
          Else
            Inc(i);
        End;
      If T = ' ' Then                                 { spaces between words count once }
        For i := L.Count - 1 downto 0 Do
          If (L[i] = '') and (L.Count > 1) Then L.Delete(i);
      If Nm = 'HB_ATOKENS' Then
        Begin
        R := VArray(L.Count);
        For i := 0 to L.Count - 1 Do
          VArrayOf(R).Items[i] := VChar(L[i]);
        End
      Else
        If Nm = 'HB_TOKENCOUNT' Then
          R := VInt(L.Count)
        Else
          Begin
          k := Round(A[1].N);
          If (k >= 1) and (k <= L.Count) Then R := VChar(L[k - 1]) Else R := VChar('');
          End;
    Finally
      L.Free;
    End;
    End
  Else If Nm = 'HB_STRREPLACE' Then
    Begin
    If Not IsC(A, 0) Then ArgErr(Nm);
    S := A[0].S;
    R := VChar('');
    T := '';
    If IsC(A, 1) Then
      Begin
      For i := 1 to Length(S) Do
        Begin
        k := Pos(S[i], A[1].S);
        If k = 0 Then
          T := T + S[i]
        Else
          If IsC(A, 2) and (k <= Length(A[2].S)) Then
            T := T + A[2].S[k];
        End;
      End
    Else
      T := S;
    R := VChar(T);
    End
  Else If Nm = 'HB_VALTOSTR' Then
    Begin
    If Length(A) < 1 Then ArgErr(Nm);
    R := VChar(ValToStr(A[0]));
    End
  Else If Nm = 'HB_EOL' Then R := VChar(LineEnding)
  Else If (Nm = 'HB_PS') or (Nm = 'HB_OSPATHSEPARATOR') Then R := VChar(DirectorySeparator)
  Else If Nm = 'HB_MILLISECONDS' Then R := VInt(Round(Now * 86400000.0))
  Else If Nm = 'HB_RANDOMINT' Then
    Begin
    If IsN(A, 0) and (Round(A[0].N) > 0) Then R := VInt(Random(Round(A[0].N)))
    Else R := VInt(Random(2147483647));
    End
  Else If Nm = 'HB_GETENV' Then
    Begin
    If Not IsC(A, 0) Then ArgErr(Nm);
    S := GetEnvironmentVariable(A[0].S);
    If (S = '') and IsC(A, 1) Then S := A[1].S;
    R := VChar(S);
    End
  { ---- bits ---- }
  Else If (Nm = 'HB_BITAND') or (Nm = 'HB_BITOR') or (Nm = 'HB_BITXOR') Then
    Begin
    If Length(A) < 2 Then ArgErr(Nm);
    x := 0;
    For i := 0 to High(A) Do
      Begin
      If Not IsN(A, i) Then ArgErr(Nm);
      y := Round(A[i].N);
      If i = 0 Then x := y
      Else If Nm = 'HB_BITAND' Then x := x and y
      Else If Nm = 'HB_BITOR' Then x := x or y
      Else x := x xor y;
      End;
    R := VInt(x);
    End
  Else If Nm = 'HB_BITNOT' Then
    Begin
    If Not IsN(A, 0) Then ArgErr(Nm);
    R := VInt(Int64(Not Int32(Round(A[0].N))));
    End
  Else If Nm = 'HB_BITSHIFT' Then
    Begin
    If Not (IsN(A, 0) and IsN(A, 1)) Then ArgErr(Nm);
    n := Round(A[1].N);
    If n >= 0 Then R := VInt(Round(A[0].N) shl n) Else R := VInt(Round(A[0].N) shr (-n));
    End
  Else If (Nm = 'HB_BITTEST') or (Nm = 'HB_BITSET') or (Nm = 'HB_BITRESET') Then
    Begin
    If Not (IsN(A, 0) and IsN(A, 1)) Then ArgErr(Nm);
    x := Round(A[0].N);
    y := Int64(1) shl Round(A[1].N);
    If Nm = 'HB_BITTEST' Then R := VLogic((x and y) <> 0)
    Else If Nm = 'HB_BITSET' Then R := VInt(x or y)
    Else R := VInt(x and (Not y));
    End
  { ---- hex, hashes, encodings ---- }
  Else If Nm = 'HB_STRTOHEX' Then
    Begin
    If Not IsC(A, 0) Then ArgErr(Nm);
    R := VChar(HexOf(A[0].S));
    End
  Else If Nm = 'HB_HEXTOSTR' Then
    Begin
    If Not IsC(A, 0) Then ArgErr(Nm);
    S := '';
    i := 1;
    While i < Length(A[0].S) Do
      Begin
      S := S + Chr(StrToIntDef('$' + Copy(A[0].S, i, 2), 0));
      Inc(i, 2);
      End;
    R := VChar(S);
    End
  Else If Nm = 'HB_NUMTOHEX' Then
    Begin
    If Not IsN(A, 0) Then ArgErr(Nm);
    n := 0;
    If IsN(A, 1) Then n := Round(A[1].N);
    S := IntToHex(Round(A[0].N), 1);
    While Length(S) < n Do
      S := '0' + S;
    R := VChar(S);
    End
  Else If Nm = 'HB_HEXTONUM' Then
    Begin
    If Not IsC(A, 0) Then ArgErr(Nm);
    R := VInt(StrToInt64Def('$' + A[0].S, 0));
    End
  Else If Nm = 'HB_MD5' Then
    Begin
    If Not IsC(A, 0) Then ArgErr(Nm);
    R := VChar(MD5Print(MD5String(A[0].S)));
    End
  Else If Nm = 'HB_SHA1' Then
    Begin
    If Not IsC(A, 0) Then ArgErr(Nm);
    R := VChar(SHA1Print(SHA1String(A[0].S)));
    End
  Else If Nm = 'HB_CRC32' Then
    Begin
    If Not IsC(A, 0) Then ArgErr(Nm);
    R := VInt(Crc32Of(A[0].S));
    End
  Else If Nm = 'HB_BASE64ENCODE' Then
    Begin
    If Not IsC(A, 0) Then ArgErr(Nm);
    R := VChar(EncodeStringBase64(A[0].S));
    End
  Else If Nm = 'HB_BASE64DECODE' Then
    Begin
    If Not IsC(A, 0) Then ArgErr(Nm);
    Try
      R := VChar(DecodeStringBase64(A[0].S));
    Except
      R := VChar('');
    End;
    End
  Else If (Nm = 'HB_WILDMATCH') or (Nm = 'HB_WILDMATCHI') Then
    Begin
    If Not (IsC(A, 0) and IsC(A, 1)) Then ArgErr(Nm);
    R := VLogic(WildMatch(A[0].S, A[1].S, 1, 1, Nm = 'HB_WILDMATCHI'));
    End
  Else If Nm = 'HB_ASCIIUPPER' Then
    Begin
    If Not IsC(A, 0) Then ArgErr(Nm);
    S := A[0].S;
    For i := 1 to Length(S) Do
      If S[i] in ['a'..'z'] Then S[i] := Chr(Ord(S[i]) - 32);
    R := VChar(S);
    End
  Else If Nm = 'HB_ASCIILOWER' Then
    Begin
    If Not IsC(A, 0) Then ArgErr(Nm);
    S := A[0].S;
    For i := 1 to Length(S) Do
      If S[i] in ['A'..'Z'] Then S[i] := Chr(Ord(S[i]) + 32);
    R := VChar(S);
    End
  Else If Nm = 'HB_UTF8LEN' Then
    Begin
    If Not IsC(A, 0) Then ArgErr(Nm);
    L := TStringList.Create;
    Try
      Utf8Split(A[0].S, L);
      R := VInt(L.Count);
    Finally
      L.Free;
    End;
    End
  Else If Nm = 'HB_UTF8SUBSTR' Then
    Begin
    If Not (IsC(A, 0) and IsN(A, 1)) Then ArgErr(Nm);
    L := TStringList.Create;
    Try
      Utf8Split(A[0].S, L);
      St := Round(A[1].N);
      If St < 0 Then St := L.Count + St + 1;
      If St < 1 Then St := 1;
      If IsN(A, 2) Then En := St + Round(A[2].N) - 1 Else En := L.Count;
      If En > L.Count Then En := L.Count;
      S := '';
      For i := St to En Do
        S := S + L[i - 1];
      R := VChar(S);
    Finally
      L.Free;
    End;
    End
  Else If Nm = 'HB_UTF8CHR' Then
    Begin
    If Not IsN(A, 0) Then ArgErr(Nm);
    n := Round(A[0].N);                              { by hand: no code page in the way }
    If n < $80 Then S := Chr(n)
    Else If n < $800 Then S := Chr($C0 or (n shr 6)) + Chr($80 or (n and $3F))
    Else If n < $10000 Then S := Chr($E0 or (n shr 12)) + Chr($80 or ((n shr 6) and $3F)) + Chr($80 or (n and $3F))
    Else S := Chr($F0 or (n shr 18)) + Chr($80 or ((n shr 12) and $3F)) + Chr($80 or ((n shr 6) and $3F)) + Chr($80 or (n and $3F));
    R := VChar(S);
    End
  Else If Nm = 'HB_UTF8ASC' Then
    Begin
    If Not IsC(A, 0) Then ArgErr(Nm);
    S := A[0].S;
    If S = '' Then
      R := VInt(0)
    Else
      Begin
      n := Ord(S[1]);
      If (n >= $F0) and (Length(S) >= 4) Then n := ((n and 7) shl 18) or ((Ord(S[2]) and $3F) shl 12) or ((Ord(S[3]) and $3F) shl 6) or (Ord(S[4]) and $3F)
      Else If (n >= $E0) and (Length(S) >= 3) Then n := ((n and $F) shl 12) or ((Ord(S[2]) and $3F) shl 6) or (Ord(S[3]) and $3F)
      Else If (n >= $C0) and (Length(S) >= 2) Then n := ((n and $1F) shl 6) or (Ord(S[2]) and $3F);
      R := VInt(n);
      End;
    End
  Else
    Result := False;
  End;

End.
