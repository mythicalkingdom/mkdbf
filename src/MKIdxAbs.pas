{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit MKIdxAbs;       {Abstract Index Object}

{$I MKB.Def}

{
     MKIdxAbs - the abstract index object.

     Every index format of MKDBF is a descendant of AbsIdxObj, in the way the
     message bases of MK-FPC are descendants of AbsMsgObj:

       MKIdxNdx   NdxIdxObj   dBase III / IV   one index per file
       MKIdxMdx   MdxIdxObj   dBase IV / for Windows   up to 48 tags per file
       MKIdxCdx   CdxIdxObj   FoxPro / Visual FoxPro   up to 32 tags per file
       MKIdxNtx   NtxIdxObj   Clipper   one index per file
       MKIdxNsx   NsxIdxObj   Six / Apollo / Harbour   up to 50 tags per file

     Program against AbsIdxObj (or AbsIdxPtr) and the format does not matter:

       Idx := New(CdxIdxPtr, Init('ROOMS'));          or  OpenIdxFile (MKIdxOpn)
       Idx^.OpenIdxRead;
       Idx^.SelectTag(Idx^.FindTag('ROOMNAME'));
       Idx^.SeekFirst;
       While Idx^.IdxError = 0 Do
         Begin
         WriteLn(Idx^.GetCurrRecord, ' ', Idx^.GetCurrKeyStr);
         Idx^.SeekNext;                        (IdxError = 9999 at the end)
         End;

     Errors are reported in IdxError (0 = ok, 9999 = no more keys).  A call that
     a format does not have sets IdxError to 1220 (not supported).  Index files
     with one index only (NDX, NTX) answer as a file with one tag: GetNumTags is
     1, SelectTag(1) works, the tag has no name of its own.

     Key values are handled in two ways: FindKey, InsertKey and DeleteKey take
     the key as bytes in a string (padded to the key length), and
     FindNumKey, InsertNumKey and DeleteNumKey take a number, which each format
     turns into its own key bytes (the 8 byte double of NDX, CDX, NSX and MDX D/F
     tags, Clipper's text of NTX).  GetCurrKeyStr returns the key bytes as stored.

     Creating an index: AddTag once per tag (NDX and NTX take one only), then
     Build(DB) writes the whole file from the table.  Reindex(DB) builds the same
     index again, which also gets rid of pages that went out of use.

     This unit holds no data: every method does nothing (or answers with an empty
     value), and the descendants override what their format has.
}

Interface

Uses MKDBF;


Type IdxFormatType = (ifNone, ifNdx, ifMdx, ifCdx, ifNtx, ifNsx);


Type AbsIdxObj = Object
  IdxError: Word;                           {0 = ok, 9999 = no more keys}
  TableFlagged: Boolean;                    {Build set the production index flag of the DBF}
  Constructor Init(Nm: String);             {Initialize; Nm = file name without extension}
  Destructor Done; Virtual;                 {Close and free everything}
  {-------- the file}
  Function  GetFormat: IdxFormatType; Virtual;       {Which format this is}
  Function  GetFileName: String; Virtual;            {Name of the file as opened}
  Function  IdxFileExists: Boolean; Virtual;         {Is there an index file of this name}
  Procedure OpenIdx; Virtual;                        {Open for reading and changing}
  Procedure OpenIdxRead; Virtual;                    {Open read only}
  Procedure CloseIdx; Virtual;                       {Close the file, keep the object}
  Function  IsOpen: Boolean; Virtual;                {Is the file open}
  Function  IsReadOnly: Boolean; Virtual;            {Opened with OpenIdxRead}
  {-------- the tags}
  Function  GetNumTags: Word; Virtual;               {Number of tags (1 for NDX, NTX)}
  Function  GetTagName(N: Word): String; Virtual;    {Name of tag N ('' for NDX, NTX)}
  Function  FindTag(Nm: String): Word; Virtual;      {Tag number, 0 if there is none}
  Procedure SelectTag(N: Word); Virtual;             {Make tag N the one to work on}
  Function  GetCurrTag: Word; Virtual;               {Selected tag, 0 = none}
  Function  GetKeyExpr: String; Virtual;             {Key expression of the selected tag}
  Function  GetForExpr: String; Virtual;             {FOR condition ('' if there is none)}
  Function  GetKeyType: Char; Virtual;               {C character, N number, D date, L logical, + auto increment}
  Function  GetKeyLength: Word; Virtual;             {Length of a key in bytes}
  Function  GetKeyDecimals: Word; Virtual;           {Decimals of a numeric key (NTX), else 0}
  Procedure SetKeyDecimals(Dec: Word); Virtual;      {NTX: decimals of the numeric key of the next AddTag}
  Function  IsUnique: Boolean; Virtual;
  Function  IsDescending: Boolean; Virtual;
  Function  HasFor: Boolean; Virtual;
  Function  GetTreeHeight: Word; Virtual;            {Levels, root to leaf}
  Procedure SetKeyKind(Kind: Char); Virtual;         {CDX only: N or D for tags of numbers (decides how the
                                                      end of a short key is filled); the others ignore it}
  {-------- looking at the keys}
  Procedure SeekFirst; Virtual;                      {First key of the selected tag}
  Procedure SeekLast; Virtual;                       {Last key}
  Procedure SeekNext; Virtual;                       {Next key, IdxError 9999 after the last}
  Procedure SeekPrior; Virtual;                      {Prior key, 9999 before the first}
  Procedure FindKey(KeyVal: String; Var RecNum: LongInt; Var ExactMatch: Boolean); Virtual;
    {First key that is not below KeyVal, which is padded to the key length}
  Procedure FindNumKey(V: Double; Var RecNum: LongInt; Var ExactMatch: Boolean); Virtual;
  Function  GetCurrRecord: LongInt; Virtual;         {Record number of the current key}
  Function  GetCurrKeyStr: String; Virtual;          {Current key as stored}
  Function  GetCurrKeyNum: Double; Virtual;          {Current key as a number}
  {-------- changing the keys}
  Procedure InsertKey(KeyVal: String; RecNum: LongInt); Virtual;     {Add a key to the selected tag}
  Procedure InsertNumKey(V: Double; RecNum: LongInt); Virtual;
  Procedure DeleteKey(KeyVal: String; RecNum: LongInt); Virtual;     {Remove a key}
  Procedure DeleteNumKey(V: Double; RecNum: LongInt); Virtual;
  {-------- making an index}
  Procedure ClearTags; Virtual;                      {Forget the tags added so far}
  Procedure AddTag(Nm, KeyExpr, ForExpr: String; KeyLen: Word; Unique: Boolean); Virtual;
    {Describe a tag.  KeyLen 0 = as long as the expression gives.  Formats without
     tag names, FOR conditions or unique tags refuse what they cannot hold (1190).}
  Procedure Build(Var DB: DataBase); Virtual;        {Write the whole index file from the table}
  Procedure Reindex(Var DB: DataBase); Virtual;      {Build it again with the same tags}
  End;


Type AbsIdxPtr = ^AbsIdxObj;


{error codes shared by all index objects, besides the ones in the README}
Const
  idxErrNotSupported = 1220;                {the format does not have this call}


Implementation


Constructor AbsIdxObj.Init(Nm: String);
  Begin
  IdxError := 0;
  TableFlagged := False;
  End;


Destructor AbsIdxObj.Done;
  Begin
  End;


Function AbsIdxObj.GetFormat: IdxFormatType;
  Begin
  GetFormat := ifNone;
  End;


Function AbsIdxObj.GetFileName: String;
  Begin
  GetFileName := '';
  End;


Function AbsIdxObj.IdxFileExists: Boolean;
  Begin
  IdxFileExists := False;
  End;


Procedure AbsIdxObj.OpenIdx;
  Begin
  IdxError := idxErrNotSupported;
  End;


Procedure AbsIdxObj.OpenIdxRead;
  Begin
  IdxError := idxErrNotSupported;
  End;


Procedure AbsIdxObj.CloseIdx;
  Begin
  IdxError := 0;
  End;


Function AbsIdxObj.IsOpen: Boolean;
  Begin
  IsOpen := False;
  End;


Function AbsIdxObj.IsReadOnly: Boolean;
  Begin
  IsReadOnly := False;
  End;


Function AbsIdxObj.GetNumTags: Word;
  Begin
  GetNumTags := 0;
  End;


Function AbsIdxObj.GetTagName(N: Word): String;
  Begin
  GetTagName := '';
  End;


Function AbsIdxObj.FindTag(Nm: String): Word;
  Begin
  FindTag := 0;
  End;


Procedure AbsIdxObj.SelectTag(N: Word);
  Begin
  IdxError := idxErrNotSupported;
  End;


Function AbsIdxObj.GetCurrTag: Word;
  Begin
  GetCurrTag := 0;
  End;


Function AbsIdxObj.GetKeyExpr: String;
  Begin
  GetKeyExpr := '';
  End;


Function AbsIdxObj.GetForExpr: String;
  Begin
  GetForExpr := '';
  End;


Function AbsIdxObj.GetKeyType: Char;
  Begin
  GetKeyType := 'C';
  End;


Function AbsIdxObj.GetKeyLength: Word;
  Begin
  GetKeyLength := 0;
  End;


Function AbsIdxObj.GetKeyDecimals: Word;
  Begin
  GetKeyDecimals := 0;
  End;


Function AbsIdxObj.IsUnique: Boolean;
  Begin
  IsUnique := False;
  End;


Function AbsIdxObj.IsDescending: Boolean;
  Begin
  IsDescending := False;
  End;


Function AbsIdxObj.HasFor: Boolean;
  Begin
  HasFor := False;
  End;


Function AbsIdxObj.GetTreeHeight: Word;
  Begin
  GetTreeHeight := 0;
  End;


Procedure AbsIdxObj.SetKeyDecimals(Dec: Word);
  Begin
  End;


Procedure AbsIdxObj.SetKeyKind(Kind: Char);
  Begin
  End;


Procedure AbsIdxObj.SeekFirst;
  Begin
  IdxError := idxErrNotSupported;
  End;


Procedure AbsIdxObj.SeekLast;
  Begin
  IdxError := idxErrNotSupported;
  End;


Procedure AbsIdxObj.SeekNext;
  Begin
  IdxError := idxErrNotSupported;
  End;


Procedure AbsIdxObj.SeekPrior;
  Begin
  IdxError := idxErrNotSupported;
  End;


Procedure AbsIdxObj.FindKey(KeyVal: String; Var RecNum: LongInt; Var ExactMatch: Boolean);
  Begin
  RecNum := 0;
  ExactMatch := False;
  IdxError := idxErrNotSupported;
  End;


Procedure AbsIdxObj.FindNumKey(V: Double; Var RecNum: LongInt; Var ExactMatch: Boolean);
  Begin
  RecNum := 0;
  ExactMatch := False;
  IdxError := idxErrNotSupported;
  End;


Function AbsIdxObj.GetCurrRecord: LongInt;
  Begin
  GetCurrRecord := 0;
  End;


Function AbsIdxObj.GetCurrKeyStr: String;
  Begin
  GetCurrKeyStr := '';
  End;


Function AbsIdxObj.GetCurrKeyNum: Double;
  Begin
  GetCurrKeyNum := 0;
  End;


Procedure AbsIdxObj.InsertKey(KeyVal: String; RecNum: LongInt);
  Begin
  IdxError := idxErrNotSupported;
  End;


Procedure AbsIdxObj.InsertNumKey(V: Double; RecNum: LongInt);
  Begin
  IdxError := idxErrNotSupported;
  End;


Procedure AbsIdxObj.DeleteKey(KeyVal: String; RecNum: LongInt);
  Begin
  IdxError := idxErrNotSupported;
  End;


Procedure AbsIdxObj.DeleteNumKey(V: Double; RecNum: LongInt);
  Begin
  IdxError := idxErrNotSupported;
  End;


Procedure AbsIdxObj.ClearTags;
  Begin
  End;


Procedure AbsIdxObj.AddTag(Nm, KeyExpr, ForExpr: String; KeyLen: Word; Unique: Boolean);
  Begin
  IdxError := idxErrNotSupported;
  End;


Procedure AbsIdxObj.Build(Var DB: DataBase);
  Begin
  IdxError := idxErrNotSupported;
  End;


{The tags of the open index are read, the file is closed and made again from the table, and
 opened again for reading and changing.}
Procedure AbsIdxObj.Reindex(Var DB: DataBase);
  Type
    TagDef = Record
      Nm: String[32];
      Ex, Fo: String[200];
      Kl, Dc: Word;
      Un: Boolean;
      End;

  Var
    Defs: Array[1..64] of TagDef;
    N, i, Was: Word;
    Ro: Boolean;

  Begin
  IdxError := 0;
  If Not IsOpen Then
    Begin
    IdxError := 1210;
    Exit;
    End;
  N := GetNumTags;
  If (N < 1) or (N > 64) Then
    Begin
    IdxError := 1040;
    Exit;
    End;
  Ro := IsReadOnly;
  Was := GetCurrTag;
  For i := 1 to N Do
    Begin
    SelectTag(i);
    If IdxError <> 0 Then
      Exit;
    Defs[i].Nm := GetTagName(i);
    Defs[i].Ex := GetKeyExpr;
    Defs[i].Fo := GetForExpr;
    Defs[i].Kl := GetKeyLength;
    Defs[i].Dc := GetKeyDecimals;
    Defs[i].Un := IsUnique;
    End;
  CloseIdx;
  ClearTags;
  For i := 1 to N Do
    If IdxError = 0 Then
      Begin
      SetKeyDecimals(Defs[i].Dc);
      AddTag(Defs[i].Nm, Defs[i].Ex, Defs[i].Fo, Defs[i].Kl, Defs[i].Un);
      End;
  If IdxError = 0 Then
    Build(DB);
  If IdxError = 0 Then
    If Ro Then
      OpenIdxRead
    Else
      OpenIdx;
  If (IdxError = 0) and (Was >= 1) and (Was <= N) Then
    SelectTag(Was);
  End;


End.
