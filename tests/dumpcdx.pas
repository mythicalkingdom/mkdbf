{ SPDX-License-Identifier: GPL-3.0-or-later }
Program DumpCDX;
{$I MKB.Def}

{ DumpCDX - list the tags of a CDX file and walk each one.

  Usage: dumpcdx <file[.cdx]> [maxkeys]

  For every tag: expression, FOR condition, key length, options, tree height,
  number of keys, whether the keys come out in ascending order, and the first
  and last key.  Files are opened read only.  Exit code 2 if the file or a
  tag cannot be read. }

Uses MKIdxCdx, MKString;

Var
  X: CdxIdxObj;
  Name: String;
  t: Word;
  Cnt, Limit, Bad: LongInt;
  Prev, K, First, Last: String;
  Sorted: Boolean;
  n: Word;
  Err: Integer;
  Code: Word;

Begin
  If ParamCount < 1 Then
    Begin
    WriteLn('Usage: dumpcdx <file[.cdx]> [maxkeys]');
    Halt(1);
    End;
  Name := ParamStr(1);
  n := Length(Name);
  If (n > 4) and (Name[n - 3] = '.') and (Upper(Copy(Name, n - 2, 3)) = 'CDX') Then
    Name := Copy(Name, 1, n - 4);
  Limit := 100000000;
  If ParamCount > 1 Then
    Begin
    Val(ParamStr(2), Limit, Code);
    If Code <> 0 Then
      Limit := 100000000;
    End;
  Err := 0;
  X.Init(Name);
  X.OpenIdxRead;
  If X.IdxError <> 0 Then
    Begin
    WriteLn(Name, ': open failed, error ', X.IdxError);
    Halt(2);
    End;
  WriteLn('File : ', Name, '   tags: ', X.GetNumTags);
  For t := 1 to X.GetNumTags Do
    Begin
    X.SelectTag(t);
    If X.IdxError <> 0 Then
      Begin
      WriteLn('  ', X.GetTagName(t), ': select failed, error ', X.IdxError);
      Err := 2;
      Continue;
      End;
    Write('  ', PadRight(X.GetTagName(t), ' ', 11), 'key ', X.GetKeyExpr, '  len ', X.GetKeyLength,
          '  opt $', HexByte(X.TagOptions));
    If X.HasFor Then
      Write('  FOR ', X.GetForExpr);
    If X.IsDescending Then
      Write('  DESCENDING');
    WriteLn;
    Cnt := 0;
    Sorted := True;
    Prev := '';
    First := '';
    Last := '';
    X.SeekFirst;
    While ((X.IdxError = 0) and (Cnt < Limit)) Do
      Begin
      K := X.GetCurrKeyStr;
      If (Cnt > 0) and (K < Prev) Then
        Sorted := False;
      If Cnt = 0 Then
        First := K;
      Last := K;
      Prev := K;
      Inc(Cnt);
      X.SeekNext;
      End;
    Bad := 0;
    If ((X.IdxError <> 9999) and (Cnt < Limit)) Then
      Begin
      WriteLn('      ERROR ', X.IdxError, ' after ', Cnt, ' keys');
      Err := 2;
      End;
    WriteLn('      height ', X.GetTreeHeight, '  keys ', Cnt, '  ascending ', Sorted);
    If Cnt > 0 Then
      WriteLn('      first [', StripTrail(Copy(First, 1, 40), ' '), ']  last [', StripTrail(Copy(Last, 1, 40), ' '), ']');
    End;
  X.Done;
  Halt(Err);
End.
