{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit XBPre;
{$MODE OBJFPC}{$H+}

{ XBPre - the part of the Clipper preprocessor that programs really use:
    #define NAME [value]          a constant
    #define NAME(a, b) body       a macro with parameters
    #undef NAME
    #ifdef / #ifndef / #else / #endif
    #include "file"  or  <file>   (the folder of the including file, then the search folders)
  #command, #xcommand, #translate and #xtranslate: see XBPat.  #pragma is skipped.  Names are case sensitive, as in Clipper.
  Lines keep their number (a directive becomes an empty line); an #include puts the included lines in its place. }

Interface

Uses Classes, XBPat;

Type
  TPreDefs = Class
    Rules: TRuleSet;                  { #command and #translate }
    Names: TStringList;               { the defined names }
    Bodies: TStringList;              { the replacement text of each }
    Params: TStringList;              { '' for a constant, else the parameter names of a macro: '(a,b)' }
    Constructor Create;
    Destructor Destroy; Override;
    Procedure Define(Const Nm, Pars, Body: String);
    Procedure Undef(Const Nm: String);
    End;

Function Preprocess(Const Text, FileName: String; Defs: TPreDefs; Const SearchDirs: String): String;

Implementation

Uses SysUtils;

{$I xbset.inc}

Constructor TPreDefs.Create;
  Begin
  Names := TStringList.Create;
  Names.CaseSensitive := True;
  Bodies := TStringList.Create;
  Params := TStringList.Create;
  Rules := TRuleSet.Create;
  End;

Destructor TPreDefs.Destroy;
  Begin
  Names.Free;
  Bodies.Free;
  Params.Free;
  Rules.Free;
  Inherited Destroy;
  End;

Procedure TPreDefs.Define(Const Nm, Pars, Body: String);
  Var
    k: Integer;

  Begin
  k := Names.IndexOf(Nm);
  If k < 0 Then
    Begin
    Names.Add(Nm);
    Bodies.Add(Body);
    Params.Add(Pars);
    End
  Else
    Begin
    Bodies[k] := Body;
    Params[k] := Pars;
    End;
  End;

Procedure TPreDefs.Undef(Const Nm: String);
  Var
    k: Integer;

  Begin
  k := Names.IndexOf(Nm);
  If k >= 0 Then
    Begin
    Names.Delete(k);
    Bodies.Delete(k);
    Params.Delete(k);
    End;
  End;

Function IsIdStart(c: Char): Boolean;
  Begin
  Result := c in ['A'..'Z', 'a'..'z', '_'];
  End;

Function IsIdChar(c: Char): Boolean;
  Begin
  Result := c in ['A'..'Z', 'a'..'z', '_', '0'..'9'];
  End;

Function Expand(Const Line: String; Defs: TPreDefs; Depth: Integer): String; Forward;

{ the body of a macro with its parameters replaced by the arguments }
Function Substitute(Const Body: String; Pars, Args: TStringList): String;
  Var
    i, j, k, n: Integer;
    Id: String;
    q: Char;

  Begin
  Result := '';
  n := Length(Body);
  i := 1;
  While i <= n Do
    Begin
    If (Body[i] = '"') or (Body[i] = '''') Then
      Begin
      q := Body[i];
      j := i + 1;
      While (j <= n) and (Body[j] <> q) Do
        Inc(j);
      Result := Result + Copy(Body, i, j - i + 1);
      i := j + 1;
      Continue;
      End;
    If IsIdStart(Body[i]) and ((i = 1) or Not IsIdChar(Body[i - 1])) Then
      Begin
      j := i;
      While (j <= n) and IsIdChar(Body[j]) Do
        Inc(j);
      Id := Copy(Body, i, j - i);
      k := Pars.IndexOf(Id);
      If (k >= 0) and (k < Args.Count) Then
        Result := Result + Args[k]
      Else
        Result := Result + Id;
      i := j;
      Continue;
      End;
    Result := Result + Body[i];
    Inc(i);
    End;
  End;

Function Expand(Const Line: String; Defs: TPreDefs; Depth: Integer): String;
  Var
    i, j, k, n, lvl: Integer;
    Id, Arg: String;
    Args, Pars: TStringList;
    q: Char;

  Begin
  If (Depth > 8) or (Defs.Names.Count = 0) Then
    Begin
    Result := Line;
    Exit;
    End;
  Result := '';
  i := 1;
  n := Length(Line);
  While i <= n Do
    Begin
    If (Line[i] = '"') or (Line[i] = '''') Then
      Begin
      q := Line[i];
      j := i + 1;
      While (j <= n) and (Line[j] <> q) Do
        Inc(j);
      Result := Result + Copy(Line, i, j - i + 1);
      i := j + 1;
      Continue;
      End;
    If ((Line[i] = '/') and (i < n) and (Line[i + 1] = '/')) or ((Line[i] = '&') and (i < n) and (Line[i + 1] = '&')) Then
      Begin
      Result := Result + Copy(Line, i, n);
      Break;
      End;
    If IsIdStart(Line[i]) and ((i = 1) or Not (IsIdChar(Line[i - 1]) or (Line[i - 1] = '.'))) Then
      Begin
      j := i;
      While (j <= n) and IsIdChar(Line[j]) Do
        Inc(j);
      Id := Copy(Line, i, j - i);
      k := Defs.Names.IndexOf(Id);
      If k < 0 Then
        Begin
        Result := Result + Id;
        i := j;
        Continue;
        End;
      If Defs.Params[k] = '' Then
        Begin
        Result := Result + Expand(Defs.Bodies[k], Defs, Depth + 1);
        i := j;
        Continue;
        End;
      { a macro with parameters needs its ( straight after the name }
      If (j > n) or (Line[j] <> '(') Then
        Begin
        Result := Result + Id;
        i := j;
        Continue;
        End;
      Args := TStringList.Create;
      Pars := TStringList.Create;
      Try
        Pars.CommaText := Copy(Defs.Params[k], 2, Length(Defs.Params[k]) - 2);
        Inc(j);
        lvl := 1;
        Arg := '';
        While (j <= n) and (lvl > 0) Do
          Begin
          If (Line[j] = '"') or (Line[j] = '''') Then
            Begin
            q := Line[j];
            Arg := Arg + q;
            Inc(j);
            While (j <= n) and (Line[j] <> q) Do
              Begin
              Arg := Arg + Line[j];
              Inc(j);
              End;
            If j <= n Then
              Arg := Arg + q;
            Inc(j);
            Continue;
            End;
          If (Line[j] = '(') or (Line[j] = '{') or (Line[j] = '[') Then
            Inc(lvl);
          If (Line[j] = ')') or (Line[j] = '}') or (Line[j] = ']') Then
            Begin
            Dec(lvl);
            If lvl = 0 Then
              Break;
            End;
          If (Line[j] = ',') and (lvl = 1) Then
            Begin
            Args.Add(Trim(Arg));
            Arg := '';
            End
          Else
            Arg := Arg + Line[j];
          Inc(j);
          End;
        If (Trim(Arg) <> '') or (Args.Count > 0) Then
          Args.Add(Trim(Arg));
        Result := Result + Expand(Substitute(Defs.Bodies[k], Pars, Args), Defs, Depth + 1);
      Finally
        Args.Free;
        Pars.Free;
      End;
      i := j + 1;
      Continue;
      End;
    Result := Result + Line[i];
    Inc(i);
    End;
  End;

{ the first word of a directive and the rest of the line }
Procedure SplitWord(Const S: String; Out W, Rest: String);
  Var
    i: Integer;

  Begin
  i := 1;
  While (i <= Length(S)) and (S[i] in [' ', #9]) Do
    Inc(i);
  W := '';
  While (i <= Length(S)) and Not (S[i] in [' ', #9]) Do
    Begin
    W := W + S[i];
    Inc(i);
    End;
  Rest := Trim(Copy(S, i, Length(S)));
  End;

Function FindInclude(Const Nm, FromFile, Dirs: String): String;
  Var
    L: TStringList;
    i: Integer;

  Begin
  Result := '';
  If FileExists(Nm) Then
    Begin
    Result := Nm;
    Exit;
    End;
  If (ExtractFilePath(FromFile) <> '') and FileExists(ExtractFilePath(FromFile) + Nm) Then
    Begin
    Result := ExtractFilePath(FromFile) + Nm;
    Exit;
    End;
  L := TStringList.Create;
  Try
    L.Delimiter := PathSeparator;
    L.StrictDelimiter := True;
    L.DelimitedText := Dirs;
    For i := 0 to L.Count - 1 Do
      If (L[i] <> '') and FileExists(IncludeTrailingPathDelimiter(L[i]) + Nm) Then
        Begin
        Result := IncludeTrailingPathDelimiter(L[i]) + Nm;
        Exit;
        End;
  Finally
    L.Free;
  End;
  End;

Procedure ProcessInto(Out_: TStringList; Const Text, FileName: String; Defs: TPreDefs; Const Dirs: String; Depth: Integer);
  Var
    Src, Inc_: TStringList;
    i, k, Skip, Nest: Integer;
    Line, W, Rest, Nm, Pars, Body, Dir, F: String;
    Taking: Array[0..63] of Boolean;     { for each open #ifdef: is its branch being taken }
    Seen: Array[0..63] of Boolean;
    Live: Boolean;

  Function AllLive: Boolean;
    Var
      q: Integer;

    Begin
    Result := True;
    For q := 1 to Nest Do
      If Not Taking[q] Then
        Result := False;
    End;

  Begin
  Src := TStringList.Create;
  Try
    Src.Text := Text;
    Nest := 0;
    Skip := 0;
    i := 0;
    While i < Src.Count Do
      Begin
      Line := Src[i];
      Inc(i);
      If (Trim(Line) <> '') and (Trim(Line)[1] = '#') Then
        Begin
        Dir := Trim(Line);
        { a directive may go on over several lines with ; }
        While (Dir <> '') and (Dir[Length(Dir)] = ';') and (i < Src.Count) Do
          Begin
          Dir := Trim(Copy(Dir, 1, Length(Dir) - 1)) + ' ' + Trim(Src[i]);
          Out_.Add('');
          Inc(i);
          End;
        SplitWord(Copy(Dir, 2, Length(Dir)), W, Rest);
        W := LowerCase(W);
        Live := AllLive;
        If (W = 'ifdef') or (W = 'ifndef') Then
          Begin
          If Nest < 63 Then
            Inc(Nest);
          Taking[Nest] := (Defs.Names.IndexOf(Rest) >= 0) = (W = 'ifdef');
          Seen[Nest] := Taking[Nest];
          End
        Else
        If W = 'else' Then
          Begin
          If Nest > 0 Then
            Taking[Nest] := Not Seen[Nest];
          End
        Else
        If W = 'endif' Then
          Begin
          If Nest > 0 Then
            Dec(Nest);
          End
        Else
        If Live Then
          Begin
          If W = 'define' Then
            Begin
            SplitWord(Rest, Nm, Body);
            Pars := '';
            k := Pos('(', Nm);
            If k > 0 Then
              Begin
              { NAME(a, b) body : the parameter list may hold spaces }
              Rest := Trim(Rest);
              k := Pos('(', Rest);
              Nm := Copy(Rest, 1, k - 1);
              Body := Copy(Rest, k, Length(Rest));
              k := Pos(')', Body);
              Pars := '(' + StringReplace(Trim(Copy(Body, 2, k - 2)), ' ', '', [rfReplaceAll]) + ')';
              Body := Trim(Copy(Body, k + 1, Length(Body)));
              End;
            If Nm <> '' Then
              Defs.Define(Nm, Pars, Body);
            End
          Else
          If W = 'undef' Then
            Defs.Undef(Rest)
          Else
          If (W = 'uncommand') or (W = 'xuncommand') or (W = 'untranslate') or (W = 'xuntranslate') Then
            Defs.Rules.Remove((W = 'uncommand') or (W = 'xuncommand'), Rest)
          Else
          If (W = 'command') or (W = 'xcommand') or (W = 'translate') or (W = 'xtranslate') Then
            Begin
            k := Pos('=>', Rest);
            If k = 0 Then
              Raise Exception.Create('#' + W + ' needs a =>');
            Defs.Rules.Add((W = 'command') or (W = 'xcommand'), (W = 'xcommand') or (W = 'xtranslate'),
                           Trim(Copy(Rest, 1, k - 1)), Trim(Copy(Rest, k + 2, Length(Rest))));
            End
          Else
          If (W = 'include') and (Depth < 10) Then
            Begin
            Nm := Rest;
            If (Length(Nm) >= 2) and (Nm[1] in ['"', '<']) Then
              Nm := Copy(Nm, 2, Length(Nm) - 2);
            F := FindInclude(Nm, FileName, Dirs);
            If (F = '') and (LowerCase(Nm) <> 'set.ch') Then
              Raise Exception.Create('Cannot find #include file: ' + Nm);
            Inc_ := TStringList.Create;
            Try
              If F = '' Then
                Inc_.Text := SetChText
              Else
                Inc_.LoadFromFile(F);
              ProcessInto(Out_, Inc_.Text, F, Defs, Dirs, Depth + 1);
            Finally
              Inc_.Free;
            End;
            Continue;
            End;
          End;
        Out_.Add('');
        Continue;
        End;
      If Not AllLive Then
        Out_.Add('')
      Else
        Begin
        Nm := '';
        { with #command rules about, a line that goes on after a ; is one statement }
        While (Defs.Rules.Count > 0) and (i < Src.Count) and (TrimRight(Line) <> '') and
              (TrimRight(Line)[Length(TrimRight(Line))] = ';') Do
          Begin
          Line := Copy(TrimRight(Line), 1, Length(TrimRight(Line)) - 1) + ' ' + Trim(Src[i]);
          Nm := Nm + #10;
          Inc(i);
          End;
        Line := Expand(Line, Defs, 0);
        If Defs.Rules.Count > 0 Then
          Line := Expand(Defs.Rules.Apply(Line), Defs, 0);
        Out_.Add(SplitStatements(Line));
        For k := 1 to Length(Nm) Do
          Out_.Add('');
        End;
      End;
  Finally
    Src.Free;
  End;
  End;

Function Preprocess(Const Text, FileName: String; Defs: TPreDefs; Const SearchDirs: String): String;
  Var
    O: TStringList;

  Begin
  O := TStringList.Create;
  Try
    ProcessInto(O, Text, FileName, Defs, SearchDirs, 0);
    Result := O.Text;
  Finally
    O.Free;
  End;
  End;

End.
