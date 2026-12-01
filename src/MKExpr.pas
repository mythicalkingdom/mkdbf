{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit MKExpr;
{$I MKB.Def}

{
     MKExpr - evaluate the xBase expressions found in index headers against
     the current record of a DataBase (see MKDBF).

       GetRecord(n);
       If EvalExpr(DB, 'UPPER(lastname)+STR(id,6)', V) = 0 Then
         Write(V.S);                         (V.Kind = 'C')

     EvalKey turns the value into the bytes an index stores, KL of them:
       character   the text padded with blanks (or cut) to KL
       logical     T or F, padded with blanks
       number      KL = 4: a 4 byte integer, big endian, top bit flipped (I fields)
                   KL = 8: the 8 byte double, big endian, top bit set when it is
                           positive, every bit inverted when it is negative
       date        as a number: the Julian day (8 bytes; not checked against a file)

  Supported
       fields           C, N, F, I (4 byte), D, L and M (as text)
       literals         12.5   'text'   "text"   .T.   .F.
       operators        +  -  *  /   ==  =  <>  #  !=  <  >  <=  >=
                        .NOT.  !  .AND.  .OR.   ( )
       functions        UPPER LOWER TRIM RTRIM LTRIM ALLTRIM STR LEFT RIGHT
                        SUBSTR LEN VAL DTOS DELETED
     Errors: 1300 syntax, 1301 unknown field, 1302 unknown function or a
     value of the wrong type, 1303 expression too long.

     Not re-entrant (the parser state is held in unit variables).
}

Interface

Uses MKDBF;

Type
  ExprVal = Record
    Kind: Char;                       {C character, N number, L logical, D date as YYYYMMDD}
    S: String;                        {C and D}
    N: Double;                        {N}
    B: Boolean;                       {L}
    End;

Function EvalExpr(Var DB: DataBase; Expr: String; Var V: ExprVal): Word;
Function EvalCondition(Var DB: DataBase; Expr: String; Var Err: Word): Boolean;
Function EvalKey(Var DB: DataBase; Expr: String; KL: Word; Var Key): Word;
Function ExprKeyLength(Var DB: DataBase; Expr: String; Var Kind: Char): Word;

Implementation

Uses MKString;

Var
  Src: String;
  Pos: Word;
  PErr: Word;
  PDB: ^DataBase;

Procedure Fail(Code: Word);
  Begin
  If PErr = 0 Then
    PErr := Code;
  End;

Procedure SkipBlanks;
  Begin
  While (Pos <= Length(Src)) and (Src[Pos] = ' ') Do
    Inc(Pos);
  End;

Function Peek: Char;
  Begin
  SkipBlanks;
  If Pos <= Length(Src) Then
    Peek := Src[Pos]
  Else
    Peek := #0;
  End;

{does the text at the current position start with S (any case)?}
Function LookingAt(S: String): Boolean;
  Var
    i: Word;

  Begin
  SkipBlanks;
  LookingAt := False;
  If Pos + Length(S) - 1 > Length(Src) Then
    Exit;
  For i := 1 to Length(S) Do
    If UpCase(Src[Pos + i - 1]) <> UpCase(S[i]) Then
      Exit;
  LookingAt := True;
  End;

Function UpperStr(S: String): String;
  Var
    i: Word;

  Begin
  For i := 1 to Length(S) Do
    S[i] := UpCase(S[i]);
  UpperStr := S;
  End;

Function RTrimStr(S: String): String;
  Begin
  While (Length(S) > 0) and (S[Length(S)] = ' ') Do
    Dec(S[0]);
  RTrimStr := S;
  End;

Function LTrimStr(S: String): String;
  Begin
  While (Length(S) > 0) and (S[1] = ' ') Do
    Delete(S, 1, 1);
  LTrimStr := S;
  End;

Procedure MakeStr(Var V: ExprVal; S: String);
  Begin
  V.Kind := 'C';
  V.S := S;
  V.N := 0;
  V.B := False;
  End;

Procedure MakeNum(Var V: ExprVal; N: Double);
  Begin
  V.Kind := 'N';
  V.S := '';
  V.N := N;
  V.B := False;
  End;

Procedure MakeBool(Var V: ExprVal; B: Boolean);
  Begin
  V.Kind := 'L';
  V.S := '';
  V.N := 0;
  V.B := B;
  End;

Function AsNum(Var V: ExprVal): Double;
  Begin
  If V.Kind <> 'N' Then
    Begin
    Fail(1302);
    AsNum := 0;
    End
  Else
    AsNum := V.N;
  End;

Function AsStr(Var V: ExprVal): String;
  Begin
  If (V.Kind <> 'C') and (V.Kind <> 'D') Then
    Begin
    Fail(1302);
    AsStr := '';
    End
  Else
    AsStr := V.S;
  End;

Procedure ParseOr(Var V: ExprVal); Forward;

{value of a field of the current record}
Procedure FieldValue(Name: String; Var V: ExprVal);
  Var
    i, Num: Word;
    S: String;
    Code: Integer;
    D: Double;
    L: LongInt;
    T: Char;

  Begin
  Num := 0;
  For i := 1 to PDB^.DB^.NumFields Do
    If UpperStr(PDB^.FieldName(i)) = Name Then
      Begin
      Num := i;
      Break;
      End;
  If (Num = 0) and (Length(Name) > 10) Then
    For i := 1 to PDB^.DB^.NumFields Do                {Visual FoxPro tables kept in a database: the}
      If UpperStr(PDB^.FieldName(i)) = Copy(Name, 1, 10) Then    {DBF only has the first 10 characters}
        Begin
        Num := i;
        Break;
        End;
  If Num = 0 Then
    Begin
    Fail(1301);
    MakeStr(V, '');
    Exit;
    End;
  S := PDB^.GetField(Num);
  T := PDB^.DB^.DBFields[Num].FldType;
  Case T of
    'N', 'F':
      Begin
      S := StripBoth(S, ' ');
      D := 0;
      If S <> '' Then
        Begin
        Val(S, D, Code);
        If Code <> 0 Then
          D := 0;
        End;
      MakeNum(V, D);
      End;
    'I':
      Begin
      If Length(S) < 4 Then
        Fail(1302);
      L := LongInt(Ord(S[1])) Or (LongInt(Ord(S[2])) Shl 8) Or (LongInt(Ord(S[3])) Shl 16) Or
           (LongInt(Ord(S[4])) Shl 24);
      MakeNum(V, L);
      End;
    'L':
      MakeBool(V, (UpCase(S[1]) = 'T') or (UpCase(S[1]) = 'Y'));
    'D':
      Begin
      V.Kind := 'D';
      V.S := S;
      V.N := 0;
      V.B := False;
      End;
    Else
      MakeStr(V, S);                          {C, M, V: as text}
    End;
  End;

Function ParseNumberToken: Double;
  Var
    Start: Word;
    S: String;
    D: Double;
    Code: Integer;

  Begin
  Start := Pos;
  While (Pos <= Length(Src)) and (Src[Pos] in ['0'..'9', '.']) Do
    Inc(Pos);
  S := Copy(Src, Start, Pos - Start);
  Val(S, D, Code);
  If Code <> 0 Then
    Begin
    Fail(1300);
    D := 0;
    End;
  ParseNumberToken := D;
  End;

{arguments of a function call: Pos is just after the (}
Procedure ParseArgs(Var A: Array of ExprVal; Max: Word; Var Count: Word);
  Begin
  Count := 0;
  If Peek = ')' Then
    Begin
    Inc(Pos);
    Exit;
    End;
  While PErr = 0 Do
    Begin
    If Count >= Max Then
      Begin
      Fail(1300);
      Break;
      End;
    ParseOr(A[Count]);
    Inc(Count);
    If Peek = ',' Then
      Inc(Pos)
    Else
      Begin
      If Peek = ')' Then
        Inc(Pos)
      Else
        Fail(1300);
      Break;
      End;
    End;
  End;

Procedure CallFunction(Name: String; Var V: ExprVal);
  Var
    A: Array[0..3] of ExprVal;
    N: Word;
    S, R: String;
    Len, Dec, Start, Cnt: LongInt;
    X: Double;
    i: Word;

  Begin
  ParseArgs(A, 4, N);
  If PErr <> 0 Then
    Begin
    MakeStr(V, '');
    Exit;
    End;
  If Name = 'DELETED' Then
    MakeBool(V, PDB^.IsCurrRecDeleted)
  Else
  If (Name = 'UPPER') and (N = 1) Then
    MakeStr(V, UpperStr(AsStr(A[0])))
  Else
  If (Name = 'LOWER') and (N = 1) Then
    Begin
    S := AsStr(A[0]);
    For i := 1 to Length(S) Do
      If S[i] in ['A'..'Z'] Then
        S[i] := Chr(Ord(S[i]) + 32);
    MakeStr(V, S);
    End
  Else
  If ((Name = 'TRIM') or (Name = 'RTRIM')) and (N = 1) Then
    MakeStr(V, RTrimStr(AsStr(A[0])))
  Else
  If (Name = 'LTRIM') and (N = 1) Then
    MakeStr(V, LTrimStr(AsStr(A[0])))
  Else
  If (Name = 'ALLTRIM') and (N = 1) Then
    MakeStr(V, LTrimStr(RTrimStr(AsStr(A[0]))))
  Else
  If (Name = 'LEN') and (N = 1) Then
    MakeNum(V, Length(AsStr(A[0])))
  Else
  If (Name = 'DTOS') and (N = 1) Then
    Begin
    If A[0].Kind <> 'D' Then
      Fail(1302);
    MakeStr(V, A[0].S);
    End
  Else
  If (Name = 'VAL') and (N = 1) Then
    Begin
    S := StripBoth(AsStr(A[0]), ' ');
    X := 0;
    Val(S, X, i);
    If i <> 0 Then
      X := 0;
    MakeNum(V, X);
    End
  Else
  If (Name = 'STR') and (N >= 1) and (N <= 3) Then
    Begin
    X := AsNum(A[0]);
    Len := 10;
    Dec := 0;
    If N >= 2 Then
      Len := Round(AsNum(A[1]));
    If N >= 3 Then
      Dec := Round(AsNum(A[2]));
    If (Len < 1) or (Len > 60) or (Dec < 0) or (Dec > 15) Then
      Fail(1302)
    Else
      Begin
      Str(X:Len:Dec, S);
      If Length(S) > Len Then
        Begin
        S := '';
        For i := 1 to Len Do
          S := S + '*';
        End;
      MakeStr(V, S);
      End;
    End
  Else
  If ((Name = 'LEFT') or (Name = 'RIGHT')) and (N = 2) Then
    Begin
    S := AsStr(A[0]);
    Cnt := Round(AsNum(A[1]));
    If Cnt < 0 Then
      Cnt := 0;
    If Cnt > Length(S) Then
      Cnt := Length(S);
    If Name = 'LEFT' Then
      MakeStr(V, Copy(S, 1, Cnt))
    Else
      MakeStr(V, Copy(S, Length(S) - Cnt + 1, Cnt));
    End
  Else
  If (Name = 'SUBSTR') and ((N = 2) or (N = 3)) Then
    Begin
    S := AsStr(A[0]);
    Start := Round(AsNum(A[1]));
    Cnt := 255;
    If N = 3 Then
      Cnt := Round(AsNum(A[2]));
    If Start < 1 Then
      Start := 1;
    If Cnt < 0 Then
      Cnt := 0;
    MakeStr(V, Copy(S, Start, Cnt));
    End
  Else
    Fail(1302);
  End;

Procedure ParsePrimary(Var V: ExprVal);
  Var
    C: Char;
    Start: Word;
    Name: String;
    Quote: Char;
    S: String;

  Begin
  MakeStr(V, '');
  C := Peek;
  If C = '(' Then
    Begin
    Inc(Pos);
    ParseOr(V);
    If Peek = ')' Then
      Inc(Pos)
    Else
      Fail(1300);
    End
  Else
  If C in ['0'..'9'] Then
    MakeNum(V, ParseNumberToken)
  Else
  If (C = '.') and LookingAt('.T.') Then
    Begin
    Inc(Pos, 3);
    MakeBool(V, True);
    End
  Else
  If (C = '.') and LookingAt('.F.') Then
    Begin
    Inc(Pos, 3);
    MakeBool(V, False);
    End
  Else
  If C = '.' Then
    MakeNum(V, ParseNumberToken)
  Else
  If (C = '''') or (C = '"') Then
    Begin
    Quote := C;
    Inc(Pos);
    Start := Pos;
    While (Pos <= Length(Src)) and (Src[Pos] <> Quote) Do
      Inc(Pos);
    If Pos > Length(Src) Then
      Fail(1300)
    Else
      Begin
      S := Copy(Src, Start, Pos - Start);
      Inc(Pos);
      MakeStr(V, S);
      End;
    End
  Else
  If C in ['A'..'Z', 'a'..'z', '_'] Then
    Begin
    Start := Pos;
    While (Pos <= Length(Src)) and (Src[Pos] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) Do
      Inc(Pos);
    Name := UpperStr(Copy(Src, Start, Pos - Start));
    If (Copy(Src, Pos, 2) = '->') and (Pos + 2 <= Length(Src)) and
       (Src[Pos + 2] in ['A'..'Z', 'a'..'z', '_']) Then
      Begin                                   {alias->field, as Clipper writes it: the alias is dropped}
      Inc(Pos, 2);
      Start := Pos;
      While (Pos <= Length(Src)) and (Src[Pos] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) Do
        Inc(Pos);
      Name := UpperStr(Copy(Src, Start, Pos - Start));
      End;
    If Peek = '(' Then
      Begin
      Inc(Pos);
      CallFunction(Name, V);
      End
    Else
      FieldValue(Name, V);
    End
  Else
    Fail(1300);
  End;

Procedure ParseMul(Var V: ExprVal);
  Var
    R: ExprVal;
    Op: Char;

  Begin
  ParsePrimary(V);
  While (PErr = 0) and ((Peek = '*') or (Peek = '/')) Do
    Begin
    Op := Peek;
    Inc(Pos);
    ParsePrimary(R);
    If Op = '*' Then
      MakeNum(V, AsNum(V) * AsNum(R))
    Else
      If AsNum(R) = 0 Then
        Fail(1302)
      Else
        MakeNum(V, AsNum(V) / AsNum(R));
    End;
  End;

Procedure ParseAdd(Var V: ExprVal);
  Var
    R: ExprVal;
    Op: Char;

  Begin
  ParseMul(V);
  While (PErr = 0) and ((Peek = '+') or (Peek = '-')) Do
    Begin
    Op := Peek;
    Inc(Pos);
    ParseMul(R);
    If V.Kind = 'N' Then
      Begin
      If Op = '+' Then
        MakeNum(V, AsNum(V) + AsNum(R))
      Else
        MakeNum(V, AsNum(V) - AsNum(R));
      End
    Else
      If Op = '+' Then
        MakeStr(V, AsStr(V) + AsStr(R))
      Else
        Fail(1302);
    End;
  End;

Procedure ParseCompare(Var V: ExprVal);
  Var
    R: ExprVal;
    Op: String;
    TokLen: Word;
    C: Integer;
    A, B: String;
    Res: Boolean;

  Begin
  ParseAdd(V);
  If PErr <> 0 Then
    Exit;
  Op := '';
  TokLen := 2;
  If LookingAt('==') Then
    Op := '=='
  Else If LookingAt('<>') Then
    Op := '<>'
  Else If LookingAt('!=') Then
    Op := '<>'
  Else If LookingAt('<=') Then
    Op := '<='
  Else If LookingAt('>=') Then
    Op := '>='
  Else
    Begin
    TokLen := 1;
    If LookingAt('=') Then
      Op := '='
    Else If LookingAt('#') Then
      Op := '<>'
    Else If LookingAt('<') Then
      Op := '<'
    Else If LookingAt('>') Then
      Op := '>';
    End;
  If Op = '' Then
    Exit;
  Inc(Pos, TokLen);
  ParseAdd(R);
  If PErr <> 0 Then
    Exit;
  If (V.Kind = 'N') and (R.Kind = 'N') Then
    Begin
    If V.N < R.N Then
      C := -1
    Else If V.N > R.N Then
      C := 1
    Else
      C := 0;
    End
  Else
    Begin
    A := AsStr(V);
    B := AsStr(R);
    If Op = '=' Then
      Begin                                    {SET EXACT OFF: the right side may be shorter}
      Res := (Copy(A, 1, Length(B)) = B);
      MakeBool(V, Res);
      Exit;
      End;
    If Op = '==' Then
      Begin
      A := RTrimStr(A);
      B := RTrimStr(B);
      End;
    If A < B Then
      C := -1
    Else If A > B Then
      C := 1
    Else
      C := 0;
    End;
  Case Op[1] of
    '=': Res := (C = 0);
    '<': If Op = '<>' Then Res := (C <> 0)
         Else If Op = '<=' Then Res := (C <= 0)
         Else Res := (C < 0);
    Else
      If Op = '>=' Then
        Res := (C >= 0)
      Else
        Res := (C > 0);
    End;
  MakeBool(V, Res);
  End;

Procedure ParseNot(Var V: ExprVal);
  Begin
  If LookingAt('.NOT.') Then
    Begin
    Inc(Pos, 5);
    ParseNot(V);
    If V.Kind <> 'L' Then
      Fail(1302)
    Else
      MakeBool(V, Not V.B);
    End
  Else
    If (Peek = '!') and Not LookingAt('!=') Then
      Begin
      Inc(Pos);
      ParseNot(V);
      If V.Kind <> 'L' Then
        Fail(1302)
      Else
        MakeBool(V, Not V.B);
      End
    Else
      ParseCompare(V);
  End;

Procedure ParseAnd(Var V: ExprVal);
  Var
    R: ExprVal;

  Begin
  ParseNot(V);
  While (PErr = 0) and LookingAt('.AND.') Do
    Begin
    Inc(Pos, 5);
    ParseNot(R);
    If (V.Kind <> 'L') or (R.Kind <> 'L') Then
      Fail(1302)
    Else
      MakeBool(V, V.B and R.B);
    End;
  End;

Procedure ParseOr(Var V: ExprVal);
  Var
    R: ExprVal;

  Begin
  ParseAnd(V);
  While (PErr = 0) and LookingAt('.OR.') Do
    Begin
    Inc(Pos, 4);
    ParseAnd(R);
    If (V.Kind <> 'L') or (R.Kind <> 'L') Then
      Fail(1302)
    Else
      MakeBool(V, V.B or R.B);
    End;
  End;


Function EvalExpr(Var DB: DataBase; Expr: String; Var V: ExprVal): Word;
  Begin
  Src := Expr;
  Pos := 1;
  PErr := 0;
  PDB := @DB;
  ParseOr(V);
  If (PErr = 0) and (Peek <> #0) Then
    Fail(1300);                                {something left over}
  EvalExpr := PErr;
  End;


{a FOR condition: true when the record qualifies}
Function EvalCondition(Var DB: DataBase; Expr: String; Var Err: Word): Boolean;
  Var
    V: ExprVal;

  Begin
  EvalCondition := False;
  Err := EvalExpr(DB, Expr, V);
  If Err = 0 Then
    If V.Kind <> 'L' Then
      Err := 1302
    Else
      EvalCondition := V.B;
  End;


{Julian day number of a Gregorian date}
Function JulianDay(Y, M, D: LongInt): LongInt;
  Var
    A, Y2, M2: LongInt;

  Begin
  A := (14 - M) Div 12;
  Y2 := Y + 4800 - A;
  M2 := M + 12 * A - 3;
  JulianDay := D + (153 * M2 + 2) Div 5 + 365 * Y2 + Y2 Div 4 - Y2 Div 100 +
               Y2 Div 400 - 32045;
  End;


Function EvalKey(Var DB: DataBase; Expr: String; KL: Word; Var Key): Word;
  Type
    ByteArr = Array[0..255] of Byte;

  Var
    V: ExprVal;
    Err: Word;
    K: ^ByteArr;
    i: Word;
    L: LongInt;
    D: Double;
    B: Array[0..7] of Byte;
    Y, M, Dd, Code: LongInt;

  Begin
  K := @Key;
  Err := EvalExpr(DB, Expr, V);
  If Err = 0 Then
    Begin
    Case V.Kind of
      'C', 'L':
        Begin
        If V.Kind = 'L' Then
          If V.B Then
            V.S := 'T'
          Else
            V.S := 'F';
        For i := 0 to KL - 1 Do
          If i < Length(V.S) Then
            K^[i] := Ord(V.S[i + 1])
          Else
            K^[i] := 32;
        End;
      'N', 'D':
        Begin
        If V.Kind = 'D' Then
          Begin
          D := 0;
          If Length(V.S) >= 8 Then
            Begin
            Val(Copy(V.S, 1, 4), Y, Code);
            If Code = 0 Then
              Val(Copy(V.S, 5, 2), M, Code);
            If Code = 0 Then
              Val(Copy(V.S, 7, 2), Dd, Code);
            If (Code = 0) and (M >= 1) and (M <= 12) and (Dd >= 1) Then
              D := JulianDay(Y, M, Dd);
            End;
          V.N := D;
          End;
        If KL = 4 Then
          Begin
          L := Round(V.N);
          K^[0] := ((L Shr 24) And $FF) Xor $80;
          K^[1] := (L Shr 16) And $FF;
          K^[2] := (L Shr 8) And $FF;
          K^[3] := L And $FF;
          End
        Else
          If KL = 8 Then
            Begin
            Move(V.N, B, 8);                      {little endian machine: reverse}
            For i := 0 to 7 Do
              K^[i] := B[7 - i];
            If (K^[0] And $80) <> 0 Then
              For i := 0 to 7 Do
                K^[i] := Not K^[i]
            Else
              K^[0] := K^[0] Or $80;
            End
          Else
            Err := 1302;
        End;
      Else
        Err := 1302;
      End;
    End;
  EvalKey := Err;
  End;


{How long a key the expression makes, judged on the current record, and what
 kind of value it is (C, N, L or D)}
Function ExprKeyLength(Var DB: DataBase; Expr: String; Var Kind: Char): Word;
  Var
    V: ExprVal;

  Begin
  ExprKeyLength := 0;
  Kind := '?';
  If EvalExpr(DB, Expr, V) = 0 Then
    Begin
    Kind := V.Kind;
    Case V.Kind of
      'C': ExprKeyLength := Length(V.S);
      'L': ExprKeyLength := 1;
      'N', 'D': ExprKeyLength := 8;
      End;
    End;
  End;


End.
