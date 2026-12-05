{ SPDX-License-Identifier: GPL-3.0-or-later }
Program xb;
{$MODE OBJFPC}{$H+}

{ xb - the xBase interpreter.

    xb file.prg      run a program
    xb               the dot prompt: type commands, QUIT leaves

  Needs the DBF, index and memo units in src/ (see build.sh). }

Uses SysUtils, XBVal, XBExpr, XBRun;

Var
  I: TXInterp;
  Line: String;
  Code: Integer;

Begin
  I := TXInterp.Create;
  Code := 0;
  Try
    If ParamCount >= 1 Then
      Code := I.RunFile(ParamStr(1))
    Else
      Begin
      WriteLn('xb - xBase interpreter.  QUIT leaves.');
      Repeat
        Write('. ');
        If Eof(Input) Then
          Break;
        ReadLn(Line);
        If Trim(Line) = '' Then
          Continue;
        Try
          I.OutCol := 0;
          I.ExecLine(Line);
          If I.OutCol > 0 Then
            WriteLn;
        Except
          On E: EXQuit Do
            Break;
          On E: Exception Do
            Begin
            If I.OutCol > 0 Then
              WriteLn;
            WriteLn('Error: ', E.Message);
            End;
        End;
      Until False;
      End;
  Finally
    I.CloseScreen;
    I.Free;
  End;
  Halt(Code);
End.
