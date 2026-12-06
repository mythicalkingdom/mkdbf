{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit XBHb;
{$MODE OBJFPC}{$H+}

{ XBHb - the HB_* functions of Harbour and the hash functions. }

Interface

Uses XBVal, XBExpr;

Function HbCall(Ctx: TXContext; Const Nm: String; Var A: Array of TXVal; Out R: TXVal): Boolean;

Implementation

Uses SysUtils, Classes, md5, sha1, base64;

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

Function HbCall(Ctx: TXContext; Const Nm: String; Var A: Array of TXVal; Out R: TXVal): Boolean;
  Var
    H, H2: TXHash;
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
