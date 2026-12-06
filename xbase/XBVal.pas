{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit XBVal;
{$MODE OBJFPC}{$H+}

{ XBVal - values of the xBase interpreter: character, number, date, logical, NIL.

  Numbers carry their decimals (and a width when it came from a field or STR()), as Clipper and Harbour
  do, because the way a number is shown depends on them: 5 is shown in 10 columns, 3.5 in 12 (10 + point +
  decimals), 10/3 gets SET DECIMALS decimals.  Dates are Julian day numbers; 0 is the empty date. }

Interface

Type
  TXKind = (xkNil, xkChar, xkNum, xkDate, xkLogic, xkArray, xkBlock, xkObject, xkHash, xkStamp);

  { arrays and code blocks are shared by reference, counted by the interface }
  IXObj = Interface
    ['{6A1F0C3E-5B7D-4E21-9C33-1D2E4F5A6B7C}']
    Function Instance: TObject;
    End;

  TXObj = Class(TInterfacedObject, IXObj)
    Function Instance: TObject;
    End;

  TXVal = Record
    Kind: TXKind;
    S: AnsiString;                   { character }
    N: Double;                       { number; the Julian day for a date }
    W: Integer;                      { width of a number, 0 = the default for its value }
    D: Integer;                      { decimals of a number }
    B: Boolean;                      { logical }
    Obj: IXObj;                      { array or code block }
    End;

  TXArray = Class(TXObj)
    Items: Array of TXVal;
    End;

  { a hash: keys of any kind but NIL and arrays, kept in the order they came in }
  TXHash = Class(TXObj)
    Keys: Array of TXVal;
    Vals: Array of TXVal;
    CaseMatch: Boolean;              { string keys are told apart by case }
    Constructor Create;
    Function Find(Const K: TXVal): Integer;             { 0 based, -1 when the key is not there }
    Procedure Put(Const K, V: TXVal);                   { sets the key, adding it when it is new }
    Procedure Delete(i: Integer);
    End;

  { an object with named members (the error object) }
  TXRecord = Class(TXObj)
    Names: Array of String;          { upper case }
    Vals: Array of TXVal;
    Procedure SetMember(Const Nm: String; Const V: TXVal);
    Function GetMember(Const Nm: String; Out V: TXVal): Boolean;
    End;

  { the SET environment the values depend on }
  TXSettings = Record
    Decimals: Integer;               { SET DECIMALS, 2 }
    Exact: Boolean;                  { SET EXACT, off }
    Century: Boolean;                { SET CENTURY, off }
    DateFmt: String;                 { 'MM/DD/YY' style, century added by SET CENTURY }
    Deleted: Boolean;                { SET DELETED }
    SoftSeek: Boolean;
    Fixed: Boolean;
    Epoch: Integer;                  { SET EPOCH, 1900 }
    End;

Var
  XSet: TXSettings;

Function VNil: TXVal;
Function VChar(Const S: AnsiString): TXVal;
Function VNum(N: Double; D: Integer = 0): TXVal;
Function VNumW(N: Double; W, D: Integer): TXVal;
Function VInt(N: Int64): TXVal;
Function VDate(JD: Int64): TXVal;
Function VStamp(JD: Int64; Ms: Integer): TXVal;      { a date and time: Julian day in N, milliseconds into the day in W }
Function MsToText(Ms: Integer): AnsiString;          { HH:MM:SS.mmm }
Function ToStamp(Const V: TXVal): TXVal;             { a date as the stamp at its midnight }
Function StampShift(Const V: TXVal; Days: Double): TXVal;
Function StampDiff(Const A, B: TXVal): Double;       { days }
Function TextToStamp(Const S: AnsiString; Out St: TXVal): Boolean;   { 2024-03-15 13:45:30.25 }
Function VLogic(B: Boolean): TXVal;
Function VArray(N: Integer): TXVal;                  { new array of N NIL elements }
Function VArrayOf(Const A: TXVal): TXArray;          { the array of a value; error when it is not one }
Function VHash: TXVal;                               { a new empty hash }
Function VHashOf(Const A: TXVal): TXHash;

Function KindChar(Const V: TXVal): Char;             { 'C' 'N' 'D' 'L' 'U' }
Function RoundHalfUp(X: Double; D: Integer): Double;     { half away from zero }
Function NumDigitsWidth(N: Double; D: Integer): Integer;   { the width a number gets without one of its own }
Function NumToText(N: Double; W, D: Integer): AnsiString;  { STR(): W wide, D decimals; stars on overflow }
Function ValToText(Const V: TXVal): AnsiString;      { as ? shows it }
Function ValToStrCat(Const V: TXVal): AnsiString;

{ dates }
Function CivilToJD(Y, M, D: Integer): Int64;         { 0 when it is not a date }
Procedure JDToCivil(JD: Int64; Var Y, M, D: Integer);
Function DateToText(JD: Int64): AnsiString;          { as SET DATE and SET CENTURY say }
Function DateToTextCentury(JD: Int64; Century: Boolean): AnsiString;
Function TextToDate(Const S: AnsiString): Int64;     { CTOD }
Function DateToYMD(JD: Int64): AnsiString;           { DTOS: YYYYMMDD, blanks for the empty date }
Function YMDToDate(Const S: AnsiString): Int64;      { STOD }
Function DayOfWeek1(JD: Int64): Integer;             { 1 Sunday .. 7 Saturday }
Procedure SetDateFormat(Const F: String);            { SET DATE: AMERICAN, ANSI, BRITISH, ... or a mask }

Function UpperS(Const S: AnsiString): AnsiString;
Function LowerS(Const S: AnsiString): AnsiString;
Function RTrimS(Const S: AnsiString): AnsiString;
Function LTrimS(Const S: AnsiString): AnsiString;
Function TextToNum(Const S: AnsiString; Var W, D: Integer): Double;   { VAL() }

Implementation

Uses SysUtils, Math;

Function TXObj.Instance: TObject;
  Begin
  Result := Self;
  End;

Function VArray(N: Integer): TXVal;
  Var
    A: TXArray;
    i: Integer;

  Begin
  Result := VNil;
  A := TXArray.Create;
  SetLength(A.Items, N);
  For i := 0 to N - 1 Do
    A.Items[i] := VNil;
  Result.Kind := xkArray;
  Result.Obj := A;
  End;

Procedure TXRecord.SetMember(Const Nm: String; Const V: TXVal);
  Var
    i: Integer;

  Begin
  For i := 0 to High(Names) Do
    If Names[i] = Nm Then
      Begin
      Vals[i] := V;
      Exit;
      End;
  SetLength(Names, Length(Names) + 1);
  SetLength(Vals, Length(Vals) + 1);
  Names[High(Names)] := Nm;
  Vals[High(Vals)] := V;
  End;

Function TXRecord.GetMember(Const Nm: String; Out V: TXVal): Boolean;
  Var
    i: Integer;

  Begin
  For i := 0 to High(Names) Do
    If Names[i] = Nm Then
      Begin
      V := Vals[i];
      Result := True;
      Exit;
      End;
  Result := False;
  End;

Constructor TXHash.Create;
  Begin
  Inherited Create;
  CaseMatch := True;
  End;

Function TXHash.Find(Const K: TXVal): Integer;
  Var
    i: Integer;

  Begin
  Result := -1;
  For i := 0 to High(Keys) Do
    If Keys[i].Kind = K.Kind Then
      Begin
      Case K.Kind Of
        xkChar: If (CaseMatch and (Keys[i].S = K.S)) or (Not CaseMatch and (UpperCase(Keys[i].S) = UpperCase(K.S))) Then Result := i;
        xkNum, xkDate: If Keys[i].N = K.N Then Result := i;
        xkStamp: If (Keys[i].N = K.N) and (Keys[i].W = K.W) Then Result := i;
        xkLogic: If Keys[i].B = K.B Then Result := i;
      Else
        If Keys[i].Obj = K.Obj Then Result := i;
      End;
      If Result >= 0 Then Exit;
      End;
  End;

Procedure TXHash.Put(Const K, V: TXVal);
  Var
    i: Integer;

  Begin
  i := Find(K);
  If i < 0 Then
    Begin
    SetLength(Keys, Length(Keys) + 1);
    SetLength(Vals, Length(Vals) + 1);
    i := High(Keys);
    Keys[i] := K;
    End;
  Vals[i] := V;
  End;

Procedure TXHash.Delete(i: Integer);
  Var
    j: Integer;

  Begin
  For j := i to High(Keys) - 1 Do
    Begin
    Keys[j] := Keys[j + 1];
    Vals[j] := Vals[j + 1];
    End;
  SetLength(Keys, Length(Keys) - 1);
  SetLength(Vals, Length(Vals) - 1);
  End;

Function VHash: TXVal;
  Begin
  Result := VNil;
  Result.Kind := xkHash;
  Result.Obj := TXHash.Create;
  End;

Function VHashOf(Const A: TXVal): TXHash;
  Begin
  If (A.Kind <> xkHash) or (A.Obj = Nil) Then
    Raise Exception.Create('hash expected');
  Result := TXHash(A.Obj.Instance);
  End;

Function VArrayOf(Const A: TXVal): TXArray;
  Begin
  If (A.Kind <> xkArray) or (A.Obj = Nil) Then
    Raise Exception.Create('array expected');
  Result := TXArray(A.Obj.Instance);
  End;

Function VNil: TXVal;
  Begin
  Result := Default(TXVal);
  Result.Kind := xkNil;
  End;

Function VChar(Const S: AnsiString): TXVal;
  Begin
  Result := Default(TXVal);
  Result.Kind := xkChar;
  Result.S := S;
  End;

Function VNum(N: Double; D: Integer): TXVal;
  Begin
  Result := Default(TXVal);
  Result.Kind := xkNum;
  Result.N := N;
  Result.D := D;
  End;

Function VNumW(N: Double; W, D: Integer): TXVal;
  Begin
  Result := VNum(N, D);
  Result.W := W;
  End;

Function VInt(N: Int64): TXVal;
  Begin
  Result := VNum(N, 0);
  End;

Function VDate(JD: Int64): TXVal;
  Begin
  Result := Default(TXVal);
  Result.Kind := xkDate;
  Result.N := JD;
  End;

Function VStamp(JD: Int64; Ms: Integer): TXVal;
  Begin
  Result := Default(TXVal);
  Result.Kind := xkStamp;
  Result.N := JD;
  Result.W := Ms;
  End;

Function MsToText(Ms: Integer): AnsiString;
  Begin
  Result := Format('%.2d:%.2d:%.2d.%.3d', [Ms div 3600000, (Ms div 60000) mod 60, (Ms div 1000) mod 60, Ms mod 1000]);
  End;

Function ToStamp(Const V: TXVal): TXVal;
  Begin
  If V.Kind = xkDate Then Result := VStamp(Round(V.N), 0) Else Result := V;
  End;

Function StampShift(Const V: TXVal; Days: Double): TXVal;
  Var
    T: Int64;

  Begin
  T := Round(V.N) * 86400000 + V.W + Round(Days * 86400000);
  Result := VStamp(T div 86400000, T mod 86400000);
  If T < 0 Then Result := VStamp(0, 0);
  End;

Function StampDiff(Const A, B: TXVal): Double;
  Begin
  Result := ((Round(A.N) - Round(B.N)) * 86400000.0 + (A.W - B.W)) / 86400000.0;
  End;

Function TextToStamp(Const S: AnsiString; Out St: TXVal): Boolean;
  Var
    Y, M, D, H, Mi, Sc, Ms, k: Integer;
    T, TimeP, Frac: String;

  Begin
  Result := False;
  St := VStamp(0, 0);
  T := Trim(S);
  k := Pos(' ', T);
  TimeP := '';
  If k > 0 Then
    Begin
    TimeP := Trim(Copy(T, k + 1, Length(T)));
    T := Copy(T, 1, k - 1);
    End;
  If (Length(T) <> 10) or (T[5] <> '-') or (T[8] <> '-') Then Exit;
  Y := StrToIntDef(Copy(T, 1, 4), -1);
  M := StrToIntDef(Copy(T, 6, 2), -1);
  D := StrToIntDef(Copy(T, 9, 2), -1);
  If (Y < 0) or (M < 0) or (D < 0) Then Exit;
  H := 0; Mi := 0; Sc := 0; Ms := 0;
  If TimeP <> '' Then
    Begin
    H := StrToIntDef(Copy(TimeP, 1, 2), -1);
    Mi := StrToIntDef(Copy(TimeP, 4, 2), 0);
    If Length(TimeP) >= 8 Then Sc := StrToIntDef(Copy(TimeP, 7, 2), 0);
    If Length(TimeP) > 9 Then
      Begin
      Frac := Copy(TimeP, 10, 3);
      While Length(Frac) < 3 Do
        Frac := Frac + '0';
      Ms := StrToIntDef(Frac, 0);
      End;
    If H < 0 Then Exit;
    End;
  If (Y = 0) and (M = 0) and (D = 0) Then k := 0 Else k := CivilToJD(Y, M, D);
  St := VStamp(k, ((H * 60 + Mi) * 60 + Sc) * 1000 + Ms);
  Result := True;
  End;

Function VLogic(B: Boolean): TXVal;
  Begin
  Result := Default(TXVal);
  Result.Kind := xkLogic;
  Result.B := B;
  End;

Function KindChar(Const V: TXVal): Char;
  Begin
  Case V.Kind Of
    xkChar: Result := 'C';
    xkNum: Result := 'N';
    xkDate: Result := 'D';
    xkStamp: Result := 'T';
    xkLogic: Result := 'L';
    xkArray: Result := 'A';
    xkBlock: Result := 'B';
    xkObject: Result := 'O';
    xkHash: Result := 'H';
  Else
    Result := 'U';
  End;
  End;

Function UpperS(Const S: AnsiString): AnsiString;
  Var
    i: Integer;

  Begin
  Result := S;
  For i := 1 to Length(Result) Do
    If Result[i] in ['a'..'z'] Then
      Dec(Result[i], 32);
  End;

Function LowerS(Const S: AnsiString): AnsiString;
  Var
    i: Integer;

  Begin
  Result := S;
  For i := 1 to Length(Result) Do
    If Result[i] in ['A'..'Z'] Then
      Inc(Result[i], 32);
  End;

Function RTrimS(Const S: AnsiString): AnsiString;
  Var
    n: Integer;

  Begin
  n := Length(S);
  While (n > 0) and (S[n] = ' ') Do
    Dec(n);
  Result := Copy(S, 1, n);
  End;

Function LTrimS(Const S: AnsiString): AnsiString;
  Var
    i: Integer;

  Begin
  i := 1;
  While (i <= Length(S)) and (S[i] = ' ') Do
    Inc(i);
  Result := Copy(S, i, Length(S));
  End;

Function RoundHalfUp(X: Double; D: Integer): Double;
  Var
    P, T: Extended;

  Begin
  If D > 15 Then
    D := 15;
  If D >= 0 Then
    Begin
    P := IntPower(10, D);
    T := Abs(X) * P;
    T := Int(T + 0.5);                             { half away from zero }
    If (Abs(X) * P < 1e7) and (Abs(Abs(X) * P - Int(Abs(X) * P) - 0.5) < 1e-7) Then
      T := Int(Abs(X) * P) + 1;                    { 2.5 and 0.125 round up although the binary value is a hair below }
    If X < 0 Then
      Result := -T / P
    Else
      Result := T / P;
    End
  Else
    Begin
    P := IntPower(10, -D);
    T := Int(Abs(X) / P + 0.5);
    If X < 0 Then
      Result := -T * P
    Else
      Result := T * P;
    End;
  End;

Function NumDigitsWidth(N: Double; D: Integer): Integer;
  Var
    S: String;
    IntDigits: Integer;

  Begin
  S := FloatToStrF(Abs(RoundHalfUp(N, D)), ffFixed, 25, D);
  IntDigits := Pos('.', S) - 1;
  If IntDigits < 0 Then
    IntDigits := Length(S);
  If D > 0 Then
    Result := 11 + D
  Else
    Result := 10;
  { more than ten digits: as many as there are, and one more }
  If IntDigits > 10 Then
    Begin
    Result := IntDigits + 1;
    If D > 0 Then
      Result := Result + D + 1;
    End;
  End;

Function NumToText(N: Double; W, D: Integer): AnsiString;
  Var
    S: String;

  Begin
  If D < 0 Then
    D := 0;
  If W <= 0 Then
    W := NumDigitsWidth(N, D);
  S := FloatToStrF(RoundHalfUp(N, D), ffFixed, 25, D);
  If (Length(S) > 1) and (S[1] = '-') and (StrToFloatDef(S, 1) = 0) Then
    S := Copy(S, 2, Length(S));                    { -0.00 is shown as 0.00 }
  If Length(S) > W Then
    Begin
    { the leading zero of 0.5 goes before stars do }
    If (Length(S) = W + 1) and (Copy(S, 1, 2) = '0.') Then
      S := Copy(S, 2, W)
    Else
      If (Length(S) = W + 2) and (Copy(S, 1, 3) = '-0.') Then
        S := '-' + Copy(S, 3, W)
      Else
        Begin
        Result := StringOfChar('*', W);
        Exit;
        End;
    End;
  Result := StringOfChar(' ', W - Length(S)) + S;
  End;

Function ValToText(Const V: TXVal): AnsiString;
  Begin
  Case V.Kind Of
    xkChar: Result := V.S;
    xkNum: Result := NumToText(V.N, V.W, V.D);
    xkDate: Result := DateToText(Round(V.N));
    xkStamp: Result := DateToText(Round(V.N)) + ' ' + MsToText(V.W);
    xkLogic: If V.B Then Result := '.T.' Else Result := '.F.';
  Else
    Result := 'NIL';
  End;
  End;

Function ValToStrCat(Const V: TXVal): AnsiString;
  Begin
  Result := ValToText(V);
  End;

{ ---- dates ---- }

Function CivilToJD(Y, M, D: Integer): Int64;
  Var
    A, YY, MM: Int64;

  Begin
  Result := 0;
  If (Y < 1) or (M < 1) or (M > 12) or (D < 1) Then
    Exit;
  Case M Of
    1, 3, 5, 7, 8, 10, 12: If D > 31 Then Exit;
    4, 6, 9, 11: If D > 30 Then Exit;
    2: If D > 28 + Ord(((Y Mod 4 = 0) and (Y Mod 100 <> 0)) or (Y Mod 400 = 0)) Then Exit;
  End;
  A := (14 - M) Div 12;
  YY := Y + 4800 - A;
  MM := M + 12 * A - 3;
  Result := D + (153 * MM + 2) Div 5 + 365 * YY + YY Div 4 - YY Div 100 + YY Div 400 - 32045;
  End;

Procedure JDToCivil(JD: Int64; Var Y, M, D: Integer);
  Var
    A, B, C, DD, E, MM: Int64;

  Begin
  If JD <= 0 Then
    Begin
    Y := 0; M := 0; D := 0;
    Exit;
    End;
  A := JD + 32044;
  B := (4 * A + 3) Div 146097;
  C := A - 146097 * B Div 4;
  DD := (4 * C + 3) Div 1461;
  E := C - 1461 * DD Div 4;
  MM := (5 * E + 2) Div 153;
  D := E - (153 * MM + 2) Div 5 + 1;
  M := MM + 3 - 12 * (MM Div 10);
  Y := 100 * B + DD - 4800 + MM Div 10;
  End;

Function DateToTextCentury(JD: Int64; Century: Boolean): AnsiString;
  Var
    Y, M, D, i: Integer;
    F, Res: String;
    YS: String;

  Begin
  F := XSet.DateFmt;
  JDToCivil(JD, Y, M, D);
  Res := '';
  i := 1;
  While i <= Length(F) Do
    Begin
    Case F[i] Of
      'D': Begin
           If JD > 0 Then Res := Res + Format('%.2d', [D]) Else Res := Res + '  ';
           Inc(i, 1);
           While (i <= Length(F)) and (F[i] = 'D') Do Inc(i);
           End;
      'M': Begin
           If JD > 0 Then Res := Res + Format('%.2d', [M]) Else Res := Res + '  ';
           Inc(i, 1);
           While (i <= Length(F)) and (F[i] = 'M') Do Inc(i);
           End;
      'Y': Begin
           If JD > 0 Then
             Begin
             YS := Format('%.4d', [Y]);
             If Not Century Then
               YS := Copy(YS, 3, 2);
             End
           Else
             If Century Then YS := '    ' Else YS := '  ';
           Res := Res + YS;
           While (i <= Length(F)) and (F[i] = 'Y') Do Inc(i);
           End;
    Else
      Res := Res + F[i];
      Inc(i);
    End;
    End;
  Result := Res;
  End;

Function DateToText(JD: Int64): AnsiString;
  Begin
  Result := DateToTextCentury(JD, XSet.Century);
  End;

Function TextToDate(Const S: AnsiString): Int64;
  Var
    F: String;
    i, Nm: Integer;
    Parts: Array[1..3] of Integer;
    Kinds: String;
    Y, M, D: Integer;
    Cur: String;
    k: Integer;
    Digits: Array[1..3] of Integer;

  Begin
  Result := 0;
  { the order of day, month and year comes from the format, the numbers from the digits in S }
  Kinds := '';
  F := XSet.DateFmt;
  i := 1;
  While i <= Length(F) Do
    Begin
    If F[i] in ['D', 'M', 'Y'] Then
      Begin
      Kinds := Kinds + F[i];
      While (i <= Length(F)) and (F[i] = Kinds[Length(Kinds)]) Do Inc(i);
      End
    Else
      Inc(i);
    End;
  If Length(Kinds) <> 3 Then
    Exit;
  Nm := 0;
  i := 1;
  Y := 0; M := 0; D := 0;
  While (i <= Length(S)) and (Nm < 3) Do
    Begin
    If S[i] in ['0'..'9'] Then
      Begin
      Cur := '';
      While (i <= Length(S)) and (S[i] in ['0'..'9']) Do
        Begin
        Cur := Cur + S[i];
        Inc(i);
        End;
      Inc(Nm);
      Parts[Nm] := StrToIntDef(Cur, 0);
      Digits[Nm] := Length(Cur);
      End
    Else
      Inc(i);
    End;
  If Nm < 3 Then
    Exit;
  For k := 1 to 3 Do
    Case Kinds[k] Of
      'D': D := Parts[k];
      'M': M := Parts[k];
      'Y': Begin
           Y := Parts[k];
           If Digits[k] <= 2 Then
             Begin
             { two digit years: the epoch decides the century }
             If Y + (XSet.Epoch Div 100) * 100 < XSet.Epoch Then
               Y := Y + (XSet.Epoch Div 100 + 1) * 100
             Else
               Y := Y + (XSet.Epoch Div 100) * 100;
             End;
           End;
    End;
  Result := CivilToJD(Y, M, D);
  End;

Function DateToYMD(JD: Int64): AnsiString;
  Var
    Y, M, D: Integer;

  Begin
  If JD <= 0 Then
    Result := '        '
  Else
    Begin
    JDToCivil(JD, Y, M, D);
    Result := Format('%.4d%.2d%.2d', [Y, M, D]);
    End;
  End;

Function YMDToDate(Const S: AnsiString): Int64;
  Begin
  Result := 0;
  If (Length(S) >= 8) Then
    Result := CivilToJD(StrToIntDef(Copy(S, 1, 4), 0), StrToIntDef(Copy(S, 5, 2), 0), StrToIntDef(Copy(S, 7, 2), 0));
  End;

Function DayOfWeek1(JD: Int64): Integer;
  Begin
  Result := Integer((JD + 1) Mod 7) + 1;
  End;

Procedure SetDateFormat(Const F: String);
  Var
    U: String;

  Begin
  U := UpperCase(F);
  If U = 'AMERICAN' Then XSet.DateFmt := 'MM/DD/YY'
  Else If U = 'USA' Then XSet.DateFmt := 'MM-DD-YY'
  Else If U = 'ANSI' Then XSet.DateFmt := 'YY.MM.DD'
  Else If U = 'BRITISH' Then XSet.DateFmt := 'DD/MM/YY'
  Else If U = 'FRENCH' Then XSet.DateFmt := 'DD/MM/YY'
  Else If U = 'GERMAN' Then XSet.DateFmt := 'DD.MM.YY'
  Else If U = 'ITALIAN' Then XSet.DateFmt := 'DD-MM-YY'
  Else If U = 'JAPAN' Then XSet.DateFmt := 'YY/MM/DD'
  Else If U = 'YMD' Then XSet.DateFmt := 'YY/MM/DD'
  Else If U = 'DMY' Then XSet.DateFmt := 'DD/MM/YY'
  Else If U = 'MDY' Then XSet.DateFmt := 'MM/DD/YY'
  Else XSet.DateFmt := U;
  End;

Function TextToNum(Const S: AnsiString; Var W, D: Integer): Double;
  Var
    i, Start, Stop: Integer;
    Seen, Dot: Boolean;
    T: String;
    Dec: Integer;

  Begin
  Result := 0;
  W := 0;
  D := 0;
  i := 1;
  While (i <= Length(S)) and (S[i] = ' ') Do
    Inc(i);
  Start := i;
  If (i <= Length(S)) and (S[i] in ['+', '-']) Then
    Inc(i);
  Seen := False;
  Dot := False;
  Dec := 0;
  While i <= Length(S) Do
    Begin
    If S[i] in ['0'..'9'] Then
      Begin
      Seen := True;
      If Dot Then
        Inc(Dec);
      End
    Else
      If (S[i] = '.') and Not Dot Then
        Dot := True
      Else
        Break;
    Inc(i);
    End;
  Stop := i - 1;
  If Not Seen Then
    Exit;
  T := Copy(S, Start, Stop - Start + 1);
  If T[Length(T)] = '.' Then
    T := T + '0';
  Result := StrToFloatDef(T, 0, DefaultFormatSettings);
  D := Dec;
  If Dot Then
    W := 0;
  End;

Initialization
  XSet.Decimals := 2;
  XSet.Exact := False;
  XSet.Century := False;
  XSet.DateFmt := 'MM/DD/YY';
  XSet.Deleted := False;
  XSet.SoftSeek := False;
  XSet.Fixed := False;
  XSet.Epoch := 1900;
  DefaultFormatSettings.DecimalSeparator := '.';
End.
