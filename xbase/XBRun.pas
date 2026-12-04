{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit XBRun;
{$MODE OBJFPC}{$H+}

{ XBRun - the xBase interpreter: statements, procedures, variables, work areas and the commands.

  A program is parsed once into statements (TXStmt) held in procedures (TXProc); control flow is a flat list
  with jump targets worked out when a procedure is loaded.  Variables are dynamically scoped as in dBase:
  PRIVATE variables are visible to the procedures called from the one that made them. }

Interface

Uses SysUtils, Classes, XBVal, XBLex, XBExpr, XBFunc, XBData;

Type
  TXStmtKind = (skNop, skAssign, skStore, skPrint, skIf, skElseIf, skElse, skEndIf, skWhile, skEndDo,
                skLoop, skExit, skFor, skNext, skDoCase, skCase, skOtherwise, skEndCase, skReturn,
                skParams, skDecl, skCallExpr, skDoProc, skCmd);

  TXScope = (scNone, scAll, scNext, scRest, scRecord);

  TXStmt = Class
    Kind: TXStmtKind;
    Line: Integer;
    Jump, Jump2: Integer;
    Cmd: String;                     { command word, canonical }
    Op: String;                      { assignment operator }
    TargetName, TargetAlias: String;
    Names: Array of String;
    Texts: Array of String;          { source text of the expressions of LIST / DISPLAY }
    E: Array of TXNode;              { expressions }
    E2: Array of TXNode;             { second list: WITH values, INDEX files ... }
    ForE, WhileE, ScopeE, ToE, InE, ExtraE: TXNode;
    Scope: TXScope;
    ToName: String;
    Opts: String;                    { keywords seen, upper case, blank separated, with a blank at both ends }
    Destructor Destroy; Override;
    End;

  TXProc = Class
    Name: String;
    FileName: String;
    Params: Array of String;
    Stmts: Array of TXStmt;
    IsFunc: Boolean;
    Destructor Destroy; Override;
    End;

  EXQuit = Class(Exception);

  TXInterp = Class(TXContext)
    Procs: TStringList;              { name -> TXProc }
    MainProcs: TList;
    Areas: Array[1..250] of TArea;
    CurArea: Integer;
    Level: Integer;
    CurProc: TXProc;
    CurLine: Integer;
    PCount: Integer;
    OutCol: Integer;
    LastRow: Integer;
    ExitCode: Integer;
    HaltOnError: Boolean;
    LastErr: String;
    Echo: Boolean;
    DefaultDir: String;
    SearchPath: String;
    LastInput: String;
    CmdSeen: Boolean;
    NoRelease: Boolean;
    FilterNodes: Array[1..250] of TXNode;
    FrameArgs: Array of TXVal;
    PubNames: TStringList;
    PubVals: Array of TXVal;
    VName: Array of String;
    VVal: Array of TXVal;
    VPrev: Array of Integer;
    VLevel: Array of Integer;
    VCount: Integer;
    VTop: TStringList;
    Constructor Create;
    Destructor Destroy; Override;
    { loading }
    Function LoadFile(Const FileName: String): TXProc;           { returns the main procedure of the file }
    Function LoadText(Const Text, Name: String): TXProc;
    Function FindProc(Const Nm: String): TXProc;
    { running }
    Function RunProc(P: TXProc; Var Args: Array of TXVal): TXVal;
    Function RunFile(Const FileName: String): Integer;
    Procedure ExecLine(Const Line: String);                      { dot prompt: one command }
    { TXContext }
    Function LookupName(Const Nm: String; Out V: TXVal): Boolean; Override;
    Function LookupAlias(Const Alias, Fld: String; Out V: TXVal): Boolean; Override;
    Function CallFunction(Const Nm: String; Var Args: Array of TXVal; Out R: TXVal): Boolean; Override;
    { output }
    Procedure PutText(Const S: AnsiString);
    Procedure NewLine;
    { variables }
    Procedure SetVar(Const Nm: String; Const V: TXVal);
    Function GetVar(Const Nm: String; Out V: TXVal): Boolean;
    Procedure Declare(Const Nm: String; Const V: TXVal; Pub: Boolean);
    Private
    Function FindVar(Const Nm: String): Integer;
    Procedure ReleaseLevel(L: Integer);
    Function Cur: TArea;
    Function AreaFor(Const Alias: String): TArea;
    Procedure ExecStmt(S: TXStmt);
    Procedure ExecCmd(S: TXStmt);
    Function EvalN(N: TXNode): TXVal;
    Function EvalStr(N: TXNode): String;
    Function EvalCond(N: TXNode): Boolean;
    Procedure DoAssign(S: TXStmt);
    Procedure StoreField(A: TArea; k: Integer; Const V: TXVal);
    Procedure ExecSet(S: TXStmt);
    Function TryLoadProc(Const Nm: String): TXProc;
    Function DbFunc(Const Nm: String; Var A: Array of TXVal; Out R: TXVal): Boolean;
    End;

Function IsDigits(Const S: String): Boolean;

Implementation

Uses MKExpr, MKIdxAbs, MKIdxOpn, MKFile, MKDBF;

{$I xbparse.inc}
{$I xbexec.inc}
{$I xbcmds.inc}
{$I xbcmds2.inc}

End.
