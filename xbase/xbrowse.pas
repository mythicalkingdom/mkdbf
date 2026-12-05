{ SPDX-License-Identifier: GPL-3.0-or-later }
Program xbrowse;
{$MODE OBJFPC}{$H+}

{ xbrowse - a text-mode browser for dBase / xBase tables.

    xbrowse              the tables in the current directory
    xbrowse folder       the tables in a folder
    xbrowse table.dbf    that table
    xbrowse -k "keys" ...   feed these keys first (for tests)

  Needs the DBF, index and memo units in src/ (see build.sh). }

Uses SysUtils, XBRun;

{$I xbver.inc}

Var
  I: TXInterp;
  Start, Keys: String;
  n: Integer;

Begin
  If (ParamCount >= 1) and ((ParamStr(1) = '--version') or (ParamStr(1) = '-V')) Then
    Begin
    WriteLn('xbrowse ', XBVersion);
    Halt(0);
    End;
  If (ParamCount >= 1) and ((ParamStr(1) = '--help') or (ParamStr(1) = '-h')) Then
    Begin
    WriteLn('xbrowse ', XBVersion, ' - a text-mode browser for dBase / xBase tables');
    WriteLn('usage: xbrowse             the tables in the current folder');
    WriteLn('       xbrowse folder      the tables in a folder');
    WriteLn('       xbrowse table.dbf   that table');
    WriteLn('Inside: F1 is the help, Ctrl-O (or F10) the menu, Esc goes back.');
    Halt(0);
  End;
  Start := '';
  Keys := '';
  n := 1;
  While n <= ParamCount Do
    Begin
    If (ParamStr(n) = '-k') and (n < ParamCount) Then
      Begin
      Keys := ParamStr(n + 1);
      Inc(n);
      End
    Else
      Start := ParamStr(n);
    Inc(n);
    End;
  I := TXInterp.Create;
  Try
    Try
      I.RunBrowser(Start, Keys);
    Except
      On E: Exception Do
        Begin
        I.CloseScreen;
        WriteLn(E.Message);
        Halt(1);
        End;
    End;
  Finally
    I.CloseScreen;
  End;
End.
