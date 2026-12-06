{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit XBRun;
{$MODE OBJFPC}{$H+}

{ XBRun - the xBase interpreter: statements, procedures, variables, work areas and the commands.

  A program is parsed once into statements (TXStmt) held in procedures (TXProc); control flow is a flat list
  with jump targets worked out when a procedure is loaded.  Variables are dynamically scoped as in dBase:
  PRIVATE variables are visible to the procedures called from the one that made them. }

Interface

Uses SysUtils, Classes, XBVal, XBLex, XBExpr, XBFunc, XBData, XBScr, XBPre;

Type
  TXStmtKind = (skNop, skAssign, skStore, skPrint, skIf, skElseIf, skElse, skEndIf, skWhile, skEndDo,
                skLoop, skExit, skFor, skNext, skDoCase, skCase, skOtherwise, skEndCase, skReturn,
                skParams, skDecl, skCallExpr, skDoProc, skCmd, skBegin, skRecover, skEndSeq, skBreak,
                skSwitch, skSwCase, skSwOther, skEndSwitch);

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

  { the STATIC variables of a procedure, or of a whole file: they live between the calls }
  TXStatics = Class
    Names: TStringList;
    Vals: Array of TXVal;
    Constructor Create;
    Destructor Destroy; Override;
    Function IndexOf(Const Nm: String): Integer;
    End;

  TXProc = Class
    Statics, FileStatics: TXStatics;
    Name: String;
    FileName: String;
    Params: Array of String;
    Stmts: Array of TXStmt;
    IsFunc: Boolean;
    Destructor Destroy; Override;
    End;

  { one @ ... GET waiting for READ }
  TGetItem = Class
    Row, Col: Integer;
    Target, Pic, Valid, When, Lo, Hi: TXNode;       { owned by the statement that made the GET }
    Attr: Integer;                                    { -1: the unselected colour }
    Kind: Char;                                       { C N D L }
    Buf: String;                                      { what is on the screen }
    Tpl: String;                                      { one placeholder or literal per position }
    Flags: String;                                    { picture flags, upper case: R, !, Z ... }
    Pos: Integer;
    Fresh: Boolean;                                   { a number's first key clears it }
    Changed: Boolean;
    Dec, Width: Integer;
    OldVal: TXVal;
    End;

  TIntArr = Array of Integer;

  EXQuit = Class(Exception);
  EXBreak = Class(Exception)
    Val: TXVal;
    End;

  TXInterp = Class(TXContext)
    Procs: TStringList;              { name -> TXProc }
    MainProcs: TList;
    PreDefs: TPreDefs;                        { #define names, kept from file to file }
    FileStatics: TList;                       { the STATIC stores of the files, owned here }
    Areas: Array[1..250] of TArea;
    FileH: Array[0..63] of TFileStream;       { FOPEN / FCREATE handles }
    FErr: Integer;
    KeyKeys: Array of Integer;                { SETKEY: the key and its block }
    KeyBlocks: Array of TXVal;
    InKeyHandler: Boolean;
    ActSerial: Int64;                         { numbers the procedure calls }
    ActStack: Array[0..201] of Int64;         { the call running at each level }
    RelOn: Array[1..250] of Boolean;          { SET RELATION: the child area has a parent }
    RelBusy: Array[1..250] of Boolean;
    RelSkip: Array[1..250] of Boolean;        { SET SKIP: the parent steps through the child's matching records }
    RelParent: Array[1..250] of Integer;
    RelAlias: Array[1..250] of String;
    RelE: Array[1..250] of TXNode;
    RelLast: Array[1..250] of LongInt;        { the parent record when the child was last positioned }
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
    EnumNm: Array of String;                  { the FOR EACH loops that are running: variable, what it goes through, where it is }
    EnumBase: Array of TXVal;
    EnumIdx: Array of Integer;
    EnumSaved: Array of TXVal;                { what the variable held before the loop }
    EnumCnt: Integer;
    ErrBlock: TXVal;                          { ErrorBlock(): called with the error object when a runtime error happens }
    InErrBlock: Boolean;
    ErrCode, ErrLine: Integer;
    ErrProc: String;
    ErrorCmd: String;                { ON ERROR command, '' for none }
    InErrorCmd: Boolean;
    Scr: TXScreen;                   { the text screen, Nil until a screen command is used }
    Gets: TList;                     { TGetItem: the GETs of the next READ }
    ReadUpdated: Boolean;
    ReadVarName: String;
    MessageRow: Integer;
    Confirm: Boolean;
    InsertMode: Boolean;
    Prompts: TList;                  { TGetItem: the @ PROMPTs of the next MENU TO }
    ReadValTmp: TXVal;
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
    VDead: Array of Boolean;
    VLocal: Array of Int64;                   { LOCAL: the call it belongs to, 0 for the others }
    NextLocal: Boolean;                       { the next Declare makes a LOCAL }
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
    Function EvalIn(Const Alias: String; N: TXNode): TXVal; Override;
    Function EnumQuery(Const VarName, Member: String; Out V: TXVal): Boolean; Override;
    Function Activation: Int64; Override;
    Function IsActive(Id: Int64): Boolean; Override;
    Function CallFunction(Const Nm: String; Var Args: Array of TXVal; Out R: TXVal): Boolean; Override;
    Function RunBlock(B: TXBlock; Var Args: Array of TXVal): TXVal; Override;
    Procedure SetName(Const Nm: String; Const V: TXVal); Override;
    { output }
    Procedure PutText(Const S: AnsiString);
    Function RunBrowser(Const Start, Keys: String): Integer;       { the program xbrowse }
    Procedure CloseScreen;                        { at the end: leave the terminal, or print the grid when there was none }
    Function Screen: TXScreen;                    { makes it on first use }
    Procedure NewLine;
    { variables }
    Procedure SetVar(Const Nm: String; Const V: TXVal);
    Function GetVar(Const Nm: String; Out V: TXVal): Boolean;
    Procedure Declare(Const Nm: String; Const V: TXVal; Pub: Boolean);
    Private
    Function FindVar(Const Nm: String): Integer;
    Procedure ReleaseLevel(L: Integer);
    Procedure ReleaseVar(Const Nm: String);
    Procedure ReleaseAll(Const Mask: String; Except_: Boolean; All: Boolean);
    Function Cur: TArea;
    Function FindStatic(Const Nm: String; Out St: TXStatics): Integer;
    Procedure SyncRel(A: TArea);
    Procedure SetRelation(S: TXStmt);
    Function SkipChild(Parent: TArea): Boolean;
    Function LibFunc(Const Nm: String; Var A: Array of TXVal; Out R: TXVal): Boolean;
    Function RunBlockV(Const B: TXVal): TXVal;
    Function KeyHandler(K: Integer): Boolean;
    Function AlertBox(Var A: Array of TXVal): Integer;
    Function MakeErrObj(E: EXError): TXVal;
    Procedure ClearRelations(Parent: Integer);
    Function AreaFor(Const Alias: String): TArea;
    Function AreaRaw(Const Alias: String): TArea;
    Procedure ExecStmt(S: TXStmt);
    Procedure ExecCmd(S: TXStmt);
    Function EvalN(N: TXNode): TXVal;
    Function EvalStr(N: TXNode): String;
    Function EvalCond(N: TXNode): Boolean;
    Procedure CopyTo(S: TXStmt);
    Procedure CopyFile_(S: TXStmt);
    Procedure AppendFromFile(S: TXStmt);
    Procedure SortTo(S: TXStmt);
    Procedure TotalTo(S: TXStmt);
    Procedure CopyStructExt(A: TArea; Const Idx: TIntArr; Const Nm: String);
    Procedure CreateFrom(S: TXStmt);
    Procedure UpdateFrom(S: TXStmt);
    Procedure ReportForm(S: TXStmt);
    Procedure LabelForm(S: TXStmt);
    Procedure CreateForm(S: TXStmt);
    Procedure ModifyStructure(S: TXStmt);
    Procedure JoinWith(S: TXStmt);
    Procedure SaveMemory(S: TXStmt);
    Procedure RestoreMemory(S: TXStmt);
    Procedure BrowseCmd(S: TXStmt);
    Procedure EditCmd(S: TXStmt);
    Procedure ExecAt(S: TXStmt);
    Procedure DoRead(Save: Boolean);
    Procedure DoMenu(Const VarName: String);
    Function ScrFunc(Const Nm: String; Var A: Array of TXVal; Out R: TXVal): Boolean;
    Function ScrReadLine(Const Def: String): String;
    Function AChoice(T, L, B, R: Integer; Items: TXArray; Sel: TXArray; Initial: Integer): Integer;
    Procedure WriteTarget(N: TXNode; Const V: TXVal);
    Procedure GetLoad(G: TGetItem);
    Procedure GetShow(G: TGetItem; Current: Boolean);
    Function GetKeyHandle(G: TGetItem; K: Integer): Integer;
    Function GetFinish(G: TGetItem): Boolean;
    Procedure ClearGets;
    Procedure DoAssign(S: TXStmt);
    Function DimArray(N: TXNode): TXVal;
    Procedure SetElement(Target: TXNode; Const V: TXVal);
    Procedure StoreField(A: TArea; k: Integer; Const V: TXVal);
    Procedure ExecSet(S: TXStmt);
    Function TryLoadProc(Const Nm: String): TXProc;
    Function DbFunc(Const Nm: String; Var A: Array of TXVal; Out R: TXVal): Boolean;
    End;

Function IsDigits(Const S: String): Boolean;

Implementation

Uses MKExpr, MKIdxAbs, MKIdxOpn, MKFile, MKDBF, XBTerm, XBPict, XBWidget, XBHb;

{$I xbparse.inc}
{$I xbexec.inc}
{$I xbcmds.inc}
{$I xbcmds2.inc}
{$I xbcopy.inc}
{$I xbscreen.inc}
{$I xbbrowse.inc}
{$I xbmem.inc}
{$I xbjoin.inc}
{$I xbreport.inc}
{$I xbmodstru.inc}
{$I xbbrowser.inc}
{$I xblib.inc}

End.
