{ SPDX-License-Identifier: GPL-3.0-or-later }
Unit MKIdxNdx;       {dBase NDX Index Object}
{$I MKB.Def}

{
     MKIdxNdx - dBase III / IV NDX index files, one index per file.

     NdxIdxObj is a descendant of AbsIdxObj (MKIdxAbs).  An NDX file is a
     B+ tree of 512 byte nodes whose branch keys are the highest key below
     the child; keys of a character index are blank padded text, keys of a
     numeric or date index are 8 byte doubles (dates as Julian day numbers).

       Ix.Init('PEOPLE');  Ix.OpenIdxRead;               (file PEOPLE.NDX)
       Ix.SeekFirst;
       While Ix.IdxError = 0 Do
         Begin
         WriteLn(Ix.GetCurrRecord, ' ', Ix.GetCurrKeyStr);
         Ix.SeekNext;
         End;

     Besides the calls every index object has there are the ones that belong
     to NDX: IdxCreate (an empty index of a given key length and type),
     Compact, ReindexField, and the node level calls (GetNode, GetKeyStr and
     so on) the tests use.

     Build writes the file from the table, with any expression MKExpr
     evaluates; Reindex builds the open index again from the table (a plain
     field name or UPPER(field) takes a shorter way, the rest goes through
     MKExpr).  An NDX file holds one index, with no name, no FOR condition and
     no unique flag: AddTag refuses the last two (1190).
}

Interface

Uses MKDBF, MKIdxAbs;

Type IdxHdrType = Record
  Root: LongInt;
  NextEmpty: LongInt;
  Extra: LongInt;
  KeyLgth: Word;
  KeysPerNode: Word;
  DataType: Word;
  KeySize: Word;
  Extra2: LongInt;
  Expression: Array[1..488] of Char;
  End;


Type IdxNodeType = Record
  NumItems: Word;
  Extra: Word;
  Data: Array[1..508] of Byte;
  End;


Type IdxKeyType = Record
  Block: LongInt;
  RecNum: LongInt;
  Case Word of
    0: (Str: Array[1..255] of Char);
    1: (Num: Double);
  End;

Const
  MaxIdxLvl = 60;


Type IdxPathType = Record
  IdxRecNum: LongInt;
  IdxCtr: Word;
  NumKeys: Word;
  End;

Const
  MaxNodeBuff = 30;


Type IdxType = Record
  IdxName: String[128];
  IdxFile: File;
  FName: String[255];            {name of the open .NDX file}
  IdxHdr: IdxHdrType;
  NodeBuff: Array[1..MaxNodeBuff] of ^IdxNodeType;
  NodeNum: Array[1..MaxNodeBuff] of LongInt;
  BuffUsed: Array[1..MaxNodeBuff] of Word;
  Node: ^IdxNodeType;
  ExtraNode: IdxNodeType;
  IdxPath: Array[1..MaxIdxLvl] of IdxPathType;
  Opened: Boolean;
  ReadOnly: Boolean;
  CurrNum: LongInt;
  ExtraNum: LongInt;
  Level: Word;
  BuffCount: Word;
  BExpr: String[200];             {tag described by AddTag, for Build}
  BKeyLen: Word;
  BTags: Word;
  End;



Type NdxIdxObj = Object(AbsIdxObj)
  Idx: ^IdxType;
  Constructor Init(Nm: String); {Initializes}
  Destructor Done; Virtual; {Also closes}
  Function  GetFormat: IdxFormatType; Virtual;
  Function  GetFileName: String; Virtual;
  Function  IdxFileExists: Boolean; Virtual;
  Procedure OpenIdx; Virtual; {Open existing NDX file for read/write}
  Procedure OpenIdxRead; Virtual; {Open existing NDX file read only}
  Procedure CloseIdx; Virtual;
  Function  IsOpen: Boolean; Virtual;
  Function  IsReadOnly: Boolean; Virtual; {Opened with OpenIdxRead}
  Function  GetNumTags: Word; Virtual;
  Function  GetTagName(N: Word): String; Virtual;
  Function  FindTag(Nm: String): Word; Virtual;
  Procedure SelectTag(N: Word); Virtual;
  Function  GetCurrTag: Word; Virtual;
  Function  GetKeyExpr: String; Virtual;
  Function  GetKeyType: Char; Virtual;
  Function  GetKeyLength: Word; Virtual;
  Function  GetTreeHeight: Word; Virtual; {Moves to the first key}
  Procedure OpenFile(RO: Boolean); {Internal use}
  Procedure IdxCreate(Expr: String; KeyL: Word; DType: Word); {Create NDX File}
  Procedure SeekNode(Num: LongInt);
  Procedure GetNode(Num: LongInt);
  Procedure PutNode(Num: LongInt);
  Procedure AppendNode;
  Function  GetRootNode: LongInt;
  Function  GetKeyRecord(Num: Word): LongInt;
  Function  GetKeyBlock(Num: Word): LongInt;
  Function  GetKeyStr(Num: Word): String;
  Function  GetKeyNum(Num: Word): Double;
  Function  GetNodeType: Word;
  Function  GetNumKeys: Word;
  Procedure FindKey(KeyVal: String; Var RecNum: LongInt; Var ExactMatch: Boolean); Virtual;
  Procedure FindNumKey(Num: Double; Var RecNum: LongInt; Var ExactMatch: Boolean); Virtual;
  Procedure SeekFirst; Virtual; {get first key in an index}
  Procedure SeekLast; Virtual; {get last key in an index}
  Procedure SeekNext; Virtual; {get next key in an index}
  Procedure SeekPrior; Virtual; {get prior key in an index}
  Function  GetCurrCtr: Word;
  Procedure WriteHeader;                {Write the index header back to disk}
  Procedure PutFrom(Num: LongInt; Var Src; Count, Items: Word); {Internal use}
  Procedure InsertRaw(Var KeyBuf; RecNum: LongInt); {Internal use}
  Procedure DeleteRaw(Var KeyBuf; RecNum: LongInt); {Internal use}
  Procedure BuildFile(Ents, Ord: Pointer; Total: LongInt); {Internal use}
  Procedure InsertKey(KeyVal: String; RecNum: LongInt); Virtual; {Add key to character index}
  Procedure InsertNumKey(Num: Double; RecNum: LongInt); Virtual; {Add key to numeric/date index}
  Procedure DeleteKey(KeyVal: String; RecNum: LongInt); Virtual; {Remove key + record from character index}
  Procedure DeleteNumKey(Num: Double; RecNum: LongInt); Virtual; {Remove key + record from numeric/date index}
  Procedure Compact;                    {Rewrite the index packed: drops unused blocks}
  Procedure ClearTags; Virtual;
  Procedure AddTag(Nm, KeyExpr, ForExpr: String; KeyLen: Word; Unique: Boolean); Virtual;
  Procedure Build(Var DB: DataBase); Virtual; {Write the file from the table, any expression}
  Procedure Reindex(Var DB: DataBase); Virtual; {Rebuild from the DBF}
  Procedure ReindexField(Var DB: DataBase; FldNum: Word; Upper: Boolean); {Rebuild from one field; Upper = keys in capitals}
  Procedure ReindexExpr(Var DB: DataBase; Expr: String); {Rebuild from an expression (MKExpr)}
  Procedure ReindexCore(Var DB: DataBase; FldNum: Word; Upper: Boolean; Expr: String; UseExpr: Boolean); {Internal use}
  Function  GetCurrKeyStr: String; Virtual;
  Function  GetCurrKeyNum: Double; Virtual;
  Function  GetCurrRecord: LongInt; Virtual;
  Procedure SetNodePtr(NP: Word); {set buffer number NP to be active}
  Function  GetOldestBuff: Word; {get lru buffer number}
  Function  CurrBuff: Word; {buffer number the active node is in}
  Function  FindNodeBuff(NN: Word): Word; {return buffer num for node, 0= not found}
  End;

Type NdxIdxPtr = ^NdxIdxObj;


Implementation


Uses MKFile, MKString, MKExpr;


Procedure NdxIdxObj.SetNodePtr(NP: Word);
  Begin
  Idx^.Node := Idx^.NodeBuff[NP];
  End;


Function NdxIdxObj.CurrBuff: Word;
  Var
    i: Word;

  Begin
  CurrBuff := 1;
  For i := 1 to Idx^.BuffCount Do
    If Idx^.NodeBuff[i] = Idx^.Node Then
      CurrBuff := i;
  End;


Function NdxIdxObj.FindNodeBuff(NN: Word): Word;
  Var
    i: Word;

  Begin
  FindNodeBuff := 0;
  For i := 1 to Idx^.BuffCount Do
    Begin
    If NN = Idx^.NodeNum[i] Then
      FindNodeBuff := i;
    End;
  End;


Function NdxIdxObj.GetOldestBuff: Word;
  Var
    Tmp: Word;
    i: Word;

  Begin
  GetOldestBuff := 1;
  Tmp := Idx^.BuffUsed[1];
  For i := 2 To Idx^.BuffCount Do
    Begin
    If Idx^.BuffUsed[i] > Tmp Then
      Begin
      Tmp := Idx^.BuffUsed[i];
      GetOldestBuff := i;
      End;
    End;
  End;


Constructor NdxIdxObj.Init(Nm: String);
  Var
    i: Word;

  Begin
  New(Idx);
  Idx^.BuffCount := MaxNodeBuff;
  For i := 1 to Idx^.BuffCount Do
    Begin
    Idx^.NodeNum[i] := 0;
    Idx^.BuffUsed[i] := 0;
    New(Idx^.NodeBuff[i]);
    End;
  SetNodePtr(1);
  Idx^.IdxName := Nm;
  For i := 1 to MaxIdxLvl Do
    Idx^.IdxPath[i].IdxRecNum := 0;
  Idx^.Opened  := False;
  Idx^.ReadOnly := False;
  IdxError := 0;
  Idx^.CurrNum := 0;
  Idx^.ExtraNum := 0;
  Idx^.Level := 0;
  Idx^.BExpr := '';
  Idx^.BKeyLen := 0;
  Idx^.BTags := 0;
  TableFlagged := False;
  End;


Procedure NdxIdxObj.OpenIdx;
  Begin
  OpenFile(False);
  End;


Procedure NdxIdxObj.OpenIdxRead;
  Begin
  OpenFile(True);
  End;


Function NdxIdxObj.IsReadOnly: Boolean;
  Begin
  IsReadOnly := Idx^.ReadOnly;
  End;


Procedure NdxIdxObj.OpenFile(RO: Boolean);
  Var
    NumRead: Word;
    i: Word;

  Begin
  IdxError := 0;
  Idx^.FName := DataFileName(Idx^.IdxName, 'NDX', False);
  mfAssign(Idx^.IdxFile, Idx^.FName);
  IdxError := IoResult;
  If IdxError = 0 Then
    Begin
    If RO Then
      FileMode := fmReadOnly + fmDenyNone
    Else
      FileMode := fmReadWrite + fmDenyNone;
    mfReset(Idx^.IdxFile, 512);
    IdxError := IoResult;
    End;
  If IdxError = 0 Then
    Begin
    BlockRead(Idx^.IdxFile, Idx^.IdxHdr, 1, NumRead);
    IdxError := IoResult;
    If ((IdxError = 0) and (NumRead <> 1)) Then
      IdxError := 1030;
    End;
  If IdxError = 0 Then
    Begin
    Idx^.Opened := True;
    Idx^.ReadOnly := RO;
    End
  Else
    Begin
    Close(Idx^.IdxFile);
    If IoResult <> 0 Then;
    End;
  End;


Procedure NdxIdxObj.IdxCreate(Expr: String; KeyL: Word; DType: Word);
  Var
    i: Word;

  Begin
  If Idx^.Opened Then
    IdxError := 1200
  Else
    IdxError := 0;
  If IdxError = 0 Then
    Begin
    Idx^.IdxHdr.Root := 1;
    Idx^.IdxHdr.NextEmpty := 2;
    Idx^.IdxHdr.Extra := 0;
    Idx^.IdxHdr.Extra2 := 0;
    Idx^.IdxHdr.KeyLgth := KeyL;
    {dBase rounds the entry size (8 byte pointers + key) up to a multiple of 4}
    Idx^.IdxHdr.KeySize := ((KeyL + 8 + 3) Div 4) * 4;
    Idx^.IdxHdr.DataType := DType;
    For i := 1 to Length(Expr) Do
      Idx^.IdxHdr.Expression[i] := Expr[i];
    For i := (Length(Expr) + 1) to 488 Do
      Idx^.IdxHdr.Expression[i] := #0;
    Idx^.IdxHdr.KeysPerNode := 504 Div Idx^.IdxHdr.KeySize; {leaves room for the extra pointer}
    Idx^.Node^.NumItems := 0;
    Idx^.Node^.Extra := 0;
    For i := 1 to 508 Do
      Idx^.Node^.Data[i] := 0;
    Idx^.FName := DataFileName(Idx^.IdxName, 'NDX', True);
    mfAssign(Idx^.IdxFile, Idx^.FName);
    IdxError := IoResult;
    End;
  If IdxError = 0 Then
    Begin
    mfRewrite(Idx^.IdxFile,512);
    IdxError := IoResult;
    End;
  If IdxError = 0 Then
    Begin
    BlockWrite(Idx^.IdxFile, Idx^.IdxHdr, 1);
    IdxError := IoResult;
    End;
  If IdxError = 0 Then
    Begin
    BlockWrite(Idx^.IdxFile, Idx^.Node^, 1);
    IdxError := IoResult;
    End;
  Idx^.Opened := True;
  Idx^.ReadOnly := False;
  End;


Function NdxIdxObj.GetRootNode: LongInt;
  Begin
  GetRootNode := Idx^.IdxHdr.Root;
  End;


Procedure NdxIdxObj.SeekNode(Num: LongInt);
  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210;
  If IdxError = 0 Then
    Begin
    If Num < Idx^.IdxHdr.NextEmpty Then
      Begin
      Seek(Idx^.IdxFile, Num);
      IdxError := IoResult;
      End
    Else
      IdxError := 1000;
    End;
  End;


Procedure NdxIdxObj.GetNode(Num: LongInt);
  Var
    NumRead: Word;
    Tmp: Word;
    i: Word;

  Begin
  IdxError := 0;
  Tmp := FindNodeBuff(Num);
  If Tmp = 0 Then
    Tmp := GetOldestBuff;
  For i := 1 to Idx^.BuffCount Do          {age every buffer, this one is newest}
    If Idx^.BuffUsed[i] < $fff0 Then
      Inc(Idx^.BuffUsed[i]);
  Idx^.BuffUsed[Tmp] := 0;
  SetNodePtr(Tmp);
  If Idx^.NodeNum[Tmp] = Num Then
    Idx^.CurrNum := Num                      {already in memory}
  Else
    Begin
    Idx^.NodeNum[Tmp] := 0;                  {buffer is invalid until read ok}
    SeekNode(Num);
    If IdxError = 0 Then
      Begin
      BlockRead(Idx^.IdxFile, Idx^.Node^, 1, NumRead);
      IdxError := IoResult;
      If IdxError = 0 Then
        If NumRead <> 1 Then
          IdxError := 1010;
      If IdxError = 0 Then
        Begin
        Idx^.CurrNum := Num;
        Idx^.NodeNum[Tmp] := Num;
        End;
      End;
    End;
  End;


Procedure NdxIdxObj.PutNode(Num: LongInt);
  Var
    Tmp: Word;
    i: Word;

  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210;
  If IdxError = 0 Then
    If Idx^.ReadOnly Then
      IdxError := 1090;
  If IdxError = 0 Then
    If Num >= Idx^.IdxHdr.NextEmpty Then
      IdxError := 1080;
  If IdxError = 0 Then
    SeekNode(Num);
  If IdxError = 0 Then
    Begin
    BlockWrite(Idx^.IdxFile, Idx^.Node^, 1);
    IdxError := IoResult;
    Idx^.CurrNum := Num;
    If IdxError = 0 Then
      Begin
      Tmp := CurrBuff;
      For i := 1 to Idx^.BuffCount Do
        If Idx^.NodeNum[i] = Num Then
          Idx^.NodeNum[i] := 0;              {no stale copy of this node}
      Idx^.NodeNum[Tmp] := Num;
      End;
    End;
  End;


Procedure NdxIdxObj.AppendNode;
  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210
  Else
  If Idx^.ReadOnly Then
    IdxError := 1090
  Else
    Begin
    Inc(Idx^.IdxHdr.NextEmpty);
    PutNode(Idx^.IdxHdr.NextEmpty - 1);
    End;
  End;


Function NdxIdxObj.GetKeyRecord(Num: Word): LongInt;
  Type
    LPtr = ^LongInt;

  Var
    LP: LPtr;

  Begin
  If ((Idx^.CurrNum = 0) or (Num > GetNumKeys)) Then
    Begin
    IdxError := 1020;
    GetKeyRecord := -1;
    End
  Else
    Begin
    LP := LPtr(@Idx^.Node^.Data[((Num - 1) * Idx^.IdxHdr.KeySize) + 5]);
    GetKeyRecord := LP^;
    End;
  End;


Function NdxIdxObj.GetKeyBlock(Num: Word): LongInt;
  Type
    LPtr = ^LongInt;

  Var
    LP: LPtr;

  Begin
  If ((Idx^.CurrNum = 0) or (Num > Idx^.IdxHdr.KeysPerNode + 1)) Then
    Begin
    IdxError := 1020;
    GetKeyBlock := 0;
    End
  Else
    Begin
    LP := LPtr(@Idx^.Node^.Data[((Num - 1) * Idx^.IdxHdr.KeySize) + 1]);
    GetKeyBlock := LP^;
    End;
  End;


Function NdxIdxObj.GetKeyStr(Num: Word): String;
  Var
    i: Word;
    Strt: Word;

  Begin
  If ((Idx^.CurrNum = 0) or (Num > GetNumKeys)) Then
    Begin
    IdxError := 1020;
    GetKeyStr := '';
    End
  Else
    Begin
    Strt := ((Num - 1) * Idx^.IdxHdr.KeySize) + 8;
    For i := 1 to Idx^.IdxHdr.KeyLgth Do
      Begin
      GetKeyStr[i] := Char(Idx^.Node^.Data[Strt + i]);
      End;
    GetKeyStr[0] := Char(Idx^.IdxHdr.KeyLgth);
    End;
  End;


Function NdxIdxObj.GetKeyNum(Num: Word): Double;
  Var
    i: Word;
    Strt: Word;
    TmpPtr: ^Double;

  Begin
  If ((Idx^.CurrNum = 0) or (Num > GetNumKeys)) Then
    Begin
    IdxError := 1020;
    GetKeyNum := 0;
    End
  Else
    Begin
    Strt := ((Num - 1) * Idx^.IdxHdr.KeySize) + 9;
    TmpPtr := Addr(Idx^.Node^.Data[Strt]);
    GetKeyNum := TmpPtr^;
    End;
  End;


Function NdxIdxObj.GetNodeType: Word;
  {0 = leaf, 1 = branch.  A branch can hold no keys at all (one pointer) after
   deletes, so look at the first pointer rather than at NumItems.}
  Begin
  If GetKeyBlock(1) = 0 Then
    GetNodeType := 0
  Else
    GetNodeType := 1;
  End;


Function NdxIdxObj.GetNumKeys: Word;
  Begin
  If GetNodeType = 0 Then
    GetNumKeys := Idx^.Node^.NumItems
  Else
    GetNumKeys := (Idx^.Node^.NumItems + 1);
  End;


Procedure NdxIdxObj.SeekPrior; {get next key in an index}
  Var
    CLevel: Word;
    ok: Boolean;

  Begin
  Ok := True;
  IdxError := 0;
  CLevel := Idx^.Level;
  While ((CLevel > 0) and (Idx^.IdxPath[CLevel].IdxCtr = 1)) Do
    Dec(CLevel);
  If CLevel > 0 Then
    Begin
    Dec(Idx^.IdxPath[CLevel].IdxCtr);
    If Idx^.Level <> CLevel Then
      Begin
      GetNode(Idx^.IdxPath[CLevel].IdxRecNum);
      Idx^.Level := CLevel + 1;
      Idx^.IdxPath[Idx^.Level].IdxRecNum := GetKeyBlock(Idx^.IdxPath[CLevel].IdxCtr);
      GetNode(Idx^.IdxPath[Idx^.Level].IdxRecNum);
      Idx^.IdxPath[Idx^.Level].NumKeys := GetNumKeys;
      Idx^.IdxPath[Idx^.Level].IdxCtr := GetNumKeys;
      While ((GetNodeType = 1) and (ok)) Do
        Begin
        If Idx^.Level < MaxIdxLvl Then
          Begin
          Inc(Idx^.Level);
          Idx^.IdxPath[Idx^.Level].IdxRecNum := GetKeyBlock(GetNumKeys);
          GetNode(Idx^.IdxPath[Idx^.Level].IdxRecNum);
          Idx^.IdxPath[Idx^.Level].NumKeys := GetNumKeys;
          Idx^.IdxPath[Idx^.Level].IdxCtr := GetNumKeys;
          End
        Else
          Ok := False;
        End;
      End;
    End
  Else
    IdxError := 9999;
  End;




Procedure NdxIdxObj.SeekNext; {get next key in an index}
  Var
    CLevel: Word;
    ok: Boolean;

  Begin
  Ok := True;
  IdxError := 0;
  CLevel := Idx^.Level;
  While ((CLevel > 0) and
         (Idx^.IdxPath[CLevel].IdxCtr = Idx^.IdxPath[CLevel].NumKeys)) Do
    Dec(CLevel);
  If CLevel > 0 Then
    Begin
    Inc(Idx^.IdxPath[CLevel].IdxCtr);
    If Idx^.Level <> CLevel Then
      Begin
      GetNode(Idx^.IdxPath[CLevel].IdxRecNum);
      Idx^.Level := CLevel + 1;
      Idx^.IdxPath[Idx^.Level].IdxRecNum := GetKeyBlock(Idx^.IdxPath[CLevel].IdxCtr);
      GetNode(Idx^.IdxPath[Idx^.Level].IdxRecNum);
      Idx^.IdxPath[Idx^.Level].NumKeys := GetNumKeys;
      Idx^.IdxPath[Idx^.Level].IdxCtr := 1;
      While ((GetNodeType = 1) and (ok)) Do
        Begin
        If Idx^.Level < MaxIdxLvl Then
          Begin
          Inc(Idx^.Level);
          Idx^.IdxPath[Idx^.Level].IdxRecNum := GetKeyBlock(1);
          GetNode(Idx^.IdxPath[Idx^.Level].IdxRecNum);
          Idx^.IdxPath[Idx^.Level].NumKeys := GetNumKeys;
          Idx^.IdxPath[Idx^.Level].IdxCtr := 1;
          End
        Else
          Ok := False;
        End;
      End;
    End
  Else
    IdxError := 9999;
  End;



Procedure NdxIdxObj.SeekFirst;
  Var
    OK: Boolean;

  Begin
  IdxError := 0;
  Idx^.Level := 1;
  Ok := True;
  Idx^.IdxPath[Idx^.Level].IdxRecNum := GetRootNode;
  If Idx^.IdxPath[Idx^.Level].IdxRecNum <> 0 Then
    Begin
    GetNode(Idx^.IdxPath[Idx^.Level].IdxRecNum);
    Idx^.IdxPath[Idx^.Level].NumKeys := GetNumKeys;
    While ((GetNodeType = 1) and (ok)) Do
      Begin
      Idx^.IdxPath[Idx^.Level].IdxCtr := 1;
      If Idx^.Level < MaxIdxLvl Then
        Begin
        Inc(Idx^.Level);
        Idx^.IdxPath[Idx^.Level].IdxRecNum := GetKeyBlock(1);
        GetNode(Idx^.IdxPath[Idx^.Level].IdxRecNum);
        Idx^.IdxPath[Idx^.Level].NumKeys := GetNumKeys;
        End
      Else
        Ok := False;
      End;
    If OK Then
      Begin
      Idx^.IdxPath[Idx^.Level].IdxCtr := 1;
      End;
    End
  Else
    Begin
    Ok := False;
    End;
  End;


Procedure NdxIdxObj.SeekLast;
  Var
    Ok: Boolean;

  Begin
  IdxError := 0;
  Idx^.Level := 1;
  Ok := True;
  Idx^.IdxPath[Idx^.Level].IdxRecNum := GetRootNode;
  If Idx^.IdxPath[Idx^.Level].IdxRecNum <> 0 Then
    Begin
    GetNode(Idx^.IdxPath[Idx^.Level].IdxRecNum);
    Idx^.IdxPath[Idx^.Level].NumKeys := GetNumKeys;
    While ((GetNodeType = 1) and (ok)) Do
      Begin
      Idx^.IdxPath[Idx^.Level].IdxCtr := GetNumKeys;
      If Idx^.Level < MaxIdxLvl Then
        Begin
        Inc(Idx^.Level);
        Idx^.IdxPath[Idx^.Level].IdxRecNum := GetKeyBlock(GetNumKeys);
        GetNode(Idx^.IdxPath[Idx^.Level].IdxRecNum);
        Idx^.IdxPath[Idx^.Level].NumKeys := GetNumKeys;
        End
      Else
        Ok := False;
      End;
    If OK Then
      Idx^.IdxPath[Idx^.Level].IdxCtr := GetNumKeys;
    End
  Else
    Ok := False;
  End;


Procedure NdxIdxObj.FindNumKey(Num: Double; Var RecNum: LongInt; Var ExactMatch: Boolean);
  Var
    Ok: Boolean;
    Ctr: Word;

  Begin
  IdxError := 0;
  ExactMatch := False;
  Idx^.Level := 1;
  Ok := True;
  Idx^.IdxPath[Idx^.Level].IdxRecNum := GetRootNode;
  If Idx^.IdxPath[Idx^.Level].IdxRecNum <> 0 Then
    Begin
    GetNode(Idx^.IdxPath[Idx^.Level].IdxRecNum);
    Idx^.IdxPath[Idx^.Level].NumKeys := GetNumKeys;
    While ((GetNodeType = 1) and (ok)) Do
      Begin
      Ctr := 1;
      While ((Num > GetKeyNum(Ctr)) and (Ctr < GetNumKeys)) Do
        Inc(Ctr);
      Idx^.IdxPath[Idx^.Level].IdxCtr := Ctr;
      If Idx^.Level < MaxIdxLvl Then
        Begin
        Inc(Idx^.Level);
        Idx^.IdxPath[Idx^.Level].IdxRecNum := GetKeyBlock(Ctr);
        GetNode(Idx^.IdxPath[Idx^.Level].IdxRecNum);
        Idx^.IdxPath[Idx^.Level].NumKeys := GetNumKeys;
        End
      Else
        Begin
        Ok := False;
        RecNum := -4;
        End;
      End;
    If OK Then
      Begin
      Ctr := 1;
      While ((Num > GetKeyNum(Ctr)) and (Ctr < GetNumKeys)) Do
        Inc(Ctr);
      Idx^.IdxPath[Idx^.Level].IdxCtr := Ctr;
      If (Ctr > GetNumKeys) or (Num > GetKeyNum(Ctr)) Then
        Begin
        ok := False;                          {every key is lower, or there is none}
        RecNum := 0;
        IdxError := 9999;
        End
      Else
        Begin
        If (GetKeyNum(Ctr) = Num) Then
          Begin
          ExactMatch := (Num = GetKeyNum(Ctr));
          RecNum := GetKeyRecord(Ctr);
          End
        Else
          Begin
          ok := false;
          ExactMatch := False;
          RecNum := GetKeyRecord(Ctr);
          End;
        End;
      End;
    End
  Else
    Begin
    Ok := False;
    RecNum := -3;
    End;
  End;


Procedure NdxIdxObj.FindKey(KeyVal: String; Var RecNum: LongInt; Var ExactMatch: Boolean);
  Var
    Ok: Boolean;
    Ctr: Word;
    OrigLen: Word;
    WorkKey: String;

  Begin
  IdxError := 0;
  ExactMatch := False;
  OrigLen := Length(KeyVal);
  WorkKey := PadRight(KeyVal, ' ',Idx^.IdxHdr.KeyLgth);
  Idx^.Level := 1;
  Ok := True;
  Idx^.IdxPath[Idx^.Level].IdxRecNum := GetRootNode;
  If Idx^.IdxPath[Idx^.Level].IdxRecNum <> 0 Then
    Begin
    GetNode(Idx^.IdxPath[Idx^.Level].IdxRecNum);
    Idx^.IdxPath[Idx^.Level].NumKeys := GetNumKeys;
    While ((GetNodeType = 1) and (ok)) Do
      Begin
      Ctr := 1;
      While ((WorkKey > GetKeyStr(Ctr)) and (Ctr < GetNumKeys)) Do
        Inc(Ctr);
      Idx^.IdxPath[Idx^.Level].IdxCtr := Ctr;
      If Idx^.Level < MaxIdxLvl Then
        Begin
        Inc(Idx^.Level);
        Idx^.IdxPath[Idx^.Level].IdxRecNum := GetKeyBlock(Ctr);
        GetNode(Idx^.IdxPath[Idx^.Level].IdxRecNum);
        Idx^.IdxPath[Idx^.Level].NumKeys := GetNumKeys;
        End
      Else
        Begin
        Ok := False;
        RecNum := -4;
        End;
      End;
    If OK Then
      Begin
      Ctr := 1;
      While ((WorkKey > GetKeyStr(Ctr)) and (Ctr < GetNumKeys)) Do
        Inc(Ctr);
      Idx^.IdxPath[Idx^.Level].IdxCtr := Ctr;
      If (Ctr > GetNumKeys) or (WorkKey > GetKeyStr(Ctr)) Then
        Begin
        ok := False;                          {every key is lower, or there is none}
        RecNum := 0;
        IdxError := 9999;
        End
      Else
        Begin
        If Copy(GetKeyStr(Ctr),1, OrigLen) = KeyVal Then
          Begin
          ExactMatch := (WorkKey = GetKeyStr(Ctr));
          RecNum := GetKeyRecord(Ctr);
          End
        Else
          Begin
          ok := false;
          ExactMatch := False;
          RecNum := GetKeyRecord(Ctr);
          End;
        End;
      End;
    End
  Else
    Begin
    Ok := False;
    RecNum := -3;
    End;
  End;


Function NdxIdxObj.GetCurrCtr: Word;
  Begin
  GetCurrCtr := Idx^.IdxPath[Idx^.Level].IdxCtr;
  End;


Function NdxIdxObj.GetCurrKeyStr: String;
  Begin
  GetCurrKeyStr := GetKeyStr(GetCurrCtr);
  End;


Function NdxIdxObj.GetCurrKeyNum: Double;
  Begin
  GetCurrKeyNum := GetKeyNum(GetCurrCtr);
  End;

Function NdxIdxObj.GetCurrRecord: LongInt;
  Begin
  GetCurrRecord := GetKeyRecord(GetCurrCtr);
  End;


{ ---- NDX key insertion ----
  Node layout: NumItems keyed entries of KeySize bytes (LongInt child block,
  LongInt record number, key).  Leaf entries have child = 0.  A branch node
  has NumItems + 1 pointers: the last entry holds only a child block.  A
  branch key is the highest key found below its child, so a search takes the
  first branch key that is >= the search key.  Leaves are not chained.}

Type
  WorkBuf = Array[0..1599] of Byte;     {room for a full node plus one entry}
  PLong = ^LongInt;


Function WGetL(Var W: WorkBuf; Ofs: Word): LongInt;
  Begin
  WGetL := PLong(@W[Ofs])^;
  End;


Procedure WPutL(Var W: WorkBuf; Ofs: Word; V: LongInt);
  Begin
  PLong(@W[Ofs])^ := V;
  End;


Procedure WPutEntry(Var W: WorkBuf; Ent, KS, KL: Word; Child, Rec: LongInt; Var Key: WorkBuf);
  Begin
  FillChar(W[(Ent - 1) * KS], KS, 0);
  WPutL(W, (Ent - 1) * KS, Child);
  WPutL(W, (Ent - 1) * KS + 4, Rec);
  Move(Key, W[(Ent - 1) * KS + 8], KL);
  End;


{Compare key of entry Ent in W with search key SK: -1, 0, 1 for <, =, >}
Function WCmpKey(Var W: WorkBuf; Ent, KS, KL: Word; IsNum: Boolean; Var SK: WorkBuf): Integer;
  Var
    i: Word;
    A, B: Double;
    Ofs: Word;

  Begin
  WCmpKey := 0;
  Ofs := (Ent - 1) * KS + 8;
  If IsNum Then
    Begin
    Move(W[Ofs], A, SizeOf(Double));
    Move(SK, B, SizeOf(Double));
    If A < B Then
      WCmpKey := -1
    Else
      If A > B Then
        WCmpKey := 1;
    End
  Else
    Begin
    i := 0;
    While (i < KL) and (W[Ofs + i] = SK[i]) Do
      Inc(i);
    If i < KL Then
      If W[Ofs + i] < SK[i] Then
        WCmpKey := -1
      Else
        WCmpKey := 1;
    End;
  End;


Procedure NdxIdxObj.WriteHeader;
  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210
  Else
    If Idx^.ReadOnly Then
      IdxError := 1090;
  If IdxError = 0 Then
    Begin
    Seek(Idx^.IdxFile, 0);
    IdxError := IoResult;
    End;
  If IdxError = 0 Then
    Begin
    BlockWrite(Idx^.IdxFile, Idx^.IdxHdr, 1);
    IdxError := IoResult;
    End;
  End;


Procedure NdxIdxObj.PutFrom(Num: LongInt; Var Src; Count, Items: Word);
  {Store Count entries from Src as node Num holding Items keys}
  Var
    Tmp: Word;
    i: Word;
    Bytes: Word;

  Begin
  Tmp := FindNodeBuff(Num);
  If Tmp = 0 Then
    Tmp := GetOldestBuff;
  For i := 1 to Idx^.BuffCount Do
    If Idx^.BuffUsed[i] < $fff0 Then
      Inc(Idx^.BuffUsed[i]);
  Idx^.BuffUsed[Tmp] := 0;
  Idx^.NodeNum[Tmp] := 0;
  SetNodePtr(Tmp);
  Idx^.Node^.NumItems := Items;
  Idx^.Node^.Extra := 0;
  FillChar(Idx^.Node^.Data, SizeOf(Idx^.Node^.Data), 0);
  Bytes := Count * Idx^.IdxHdr.KeySize;
  If Bytes > SizeOf(Idx^.Node^.Data) Then
    Bytes := SizeOf(Idx^.Node^.Data);
  Move(Src, Idx^.Node^.Data, Bytes);
  PutNode(Num);
  End;


Procedure NdxIdxObj.InsertRaw(Var KeyBuf; RecNum: LongInt);
  Var
    KS, KL, KPN: Word;
    IsNum: Boolean;
    SK, PK, W: WorkBuf;
    Blk: Array[1..MaxIdxLvl] of LongInt;
    Pos: Array[1..MaxIdxLvl] of Word;
    Lv, p, q, n, Left, Mid: Word;
    OldBlk, NewBlk, RootBlk: LongInt;
    Leaf: Boolean;
    Split: Boolean;

  Function NewBlock: LongInt;
    Begin
    NewBlock := Idx^.IdxHdr.NextEmpty;
    Inc(Idx^.IdxHdr.NextEmpty);
    End;

  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210
  Else
    If Idx^.ReadOnly Then
      IdxError := 1090;
  If IdxError <> 0 Then
    Exit;
  KS := Idx^.IdxHdr.KeySize;
  KL := Idx^.IdxHdr.KeyLgth;
  KPN := Idx^.IdxHdr.KeysPerNode;
  If KPN > 504 Div KS Then
    KPN := 504 Div KS;
  IsNum := (Idx^.IdxHdr.DataType <> 0);
  If ((KL = 0) or (KPN < 2) or (KS < KL + 8) or (KS > 264)) Then
    Begin
    IdxError := 1040;                  {header is not usable}
    Exit;
    End;
  FillChar(SK, SizeOf(SK), 0);
  Move(KeyBuf, SK, KL);

  {Walk down to the leaf, remembering the way}
  Lv := 1;
  Blk[1] := Idx^.IdxHdr.Root;
  Repeat
    FillChar(W, SizeOf(W), 0);
    GetNode(Blk[Lv]);
    If IdxError <> 0 Then
      Exit;
    n := Idx^.Node^.NumItems;
    If n * KS > SizeOf(Idx^.Node^.Data) Then
      Begin
      IdxError := 1040;
      Exit;
      End;
    Move(Idx^.Node^.Data, W, SizeOf(Idx^.Node^.Data));
    Leaf := (WGetL(W, 0) = 0);
    If Not Leaf Then
      Begin
      p := 1;
      While ((p <= n) and (WCmpKey(W, p, KS, KL, IsNum, SK) <= 0)) Do
        Inc(p);
      Pos[Lv] := p;
      If Lv >= MaxIdxLvl Then
        Begin
        IdxError := 1100;              {tree deeper than we can track}
        Exit;
        End;
      Blk[Lv + 1] := WGetL(W, (p - 1) * KS);
      Inc(Lv);
      End;
  Until Leaf;

  {Insert after any equal keys}
  q := 1;
  While ((q <= n) and (WCmpKey(W, q, KS, KL, IsNum, SK) <= 0)) Do
    Inc(q);
  Move(W[(q - 1) * KS], W[q * KS], (n - q + 1) * KS);
  WPutEntry(W, q, KS, KL, 0, RecNum, SK);
  Inc(n);
  If n <= KPN Then
    Begin
    PutFrom(Blk[Lv], W, n, n);
    Exit;
    End;

  {Leaf is over full: split it, left half stays in the old block}
  Left := (n + 1) Div 2;
  Move(W[(Left - 1) * KS + 8], PK, KL);      {highest key left behind}
  OldBlk := Blk[Lv];
  NewBlk := NewBlock;
  PutFrom(OldBlk, W, Left, Left);
  If IdxError = 0 Then
    PutFrom(NewBlk, W[Left * KS], n - Left, n - Left);

  {Push the split up until a parent has room}
  Split := True;
  While ((IdxError = 0) and Split) Do
    Begin
    If Lv = 1 Then
      Begin
      RootBlk := NewBlock;                    {tree grows one level}
      FillChar(W, SizeOf(W), 0);
      WPutEntry(W, 1, KS, KL, OldBlk, 0, PK);
      WPutL(W, KS, NewBlk);
      PutFrom(RootBlk, W, 2, 1);
      Idx^.IdxHdr.Root := RootBlk;
      Split := False;
      End
    Else
      Begin
      Dec(Lv);
      FillChar(W, SizeOf(W), 0);
      GetNode(Blk[Lv]);
      If IdxError = 0 Then
        Begin
        n := Idx^.Node^.NumItems;
        Move(Idx^.Node^.Data, W, SizeOf(Idx^.Node^.Data));
        p := Pos[Lv];
        {the pointer that led down here now needs a left sibling in front of it}
        Move(W[(p - 1) * KS], W[p * KS], (n - p + 2) * KS);
        WPutEntry(W, p, KS, KL, OldBlk, 0, PK);
        WPutL(W, p * KS, NewBlk);
        Inc(n);
        If n <= KPN Then
          Begin
          PutFrom(Blk[Lv], W, n + 1, n);
          Split := False;
          End
        Else
          Begin
          Mid := (n + 1) Div 2;                {this key moves up}
          Move(W[(Mid - 1) * KS + 8], PK, KL);
          FillChar(W[(Mid - 1) * KS + 4], KS - 4, 0);   {becomes pointer only}
          OldBlk := Blk[Lv];
          NewBlk := NewBlock;
          PutFrom(OldBlk, W, Mid, Mid - 1);
          If IdxError = 0 Then
            PutFrom(NewBlk, W[Mid * KS], n + 1 - Mid, n - Mid);
          End;
        End;
      End;
    End;
  If IdxError = 0 Then
    WriteHeader;
  Idx^.Level := 1;                           {position is no longer valid}
  Idx^.IdxPath[1].IdxCtr := 1;
  End;


Procedure NdxIdxObj.InsertKey(KeyVal: String; RecNum: LongInt);
  Var
    K: WorkBuf;
    Padded: String;
    Rn: LongInt;
    Ex, Dup: Boolean;

  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210
  Else
    If Idx^.IdxHdr.DataType <> 0 Then
      IdxError := 1050;                      {not a character index}
  If IdxError = 0 Then
    Begin
    FillChar(K, SizeOf(K), ' ');
    If Length(KeyVal) > Idx^.IdxHdr.KeyLgth Then
      KeyVal[0] := Char(Idx^.IdxHdr.KeyLgth);
    If Length(KeyVal) > 0 Then
      Move(KeyVal[1], K, Length(KeyVal));
    {the same key for the same record twice is an error, as in the other formats}
    Padded := PadRight(KeyVal, ' ', Idx^.IdxHdr.KeyLgth);
    FindKey(Padded, Rn, Ex);
    Dup := False;
    While (IdxError = 0) and Ex and Not Dup Do
      Begin
      If GetCurrRecord = RecNum Then
        Dup := True
      Else
        Begin
        SeekNext;
        Ex := (IdxError = 0) and (GetCurrKeyStr = Padded);
        End;
      End;
    IdxError := 0;
    If Dup Then
      IdxError := 1112
    Else
      InsertRaw(K, RecNum);
    End;
  End;


Procedure NdxIdxObj.InsertNumKey(Num: Double; RecNum: LongInt);
  Var
    Rn: LongInt;
    Ex, Dup: Boolean;

  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210
  Else
    If ((Idx^.IdxHdr.DataType = 0) or (Idx^.IdxHdr.KeyLgth <> SizeOf(Double))) Then
      IdxError := 1050;                      {not a numeric index}
  If IdxError = 0 Then
    Begin
    FindNumKey(Num, Rn, Ex);
    Dup := False;
    While (IdxError = 0) and Ex and Not Dup Do
      Begin
      If GetCurrRecord = RecNum Then
        Dup := True
      Else
        Begin
        SeekNext;
        Ex := (IdxError = 0) and (GetCurrKeyNum = Num);
        End;
      End;
    IdxError := 0;
    If Dup Then
      IdxError := 1112
    Else
      InsertRaw(Num, RecNum);
    End;
  End;


Procedure NdxIdxObj.DeleteRaw(Var KeyBuf; RecNum: LongInt);
  {Remove the entry holding this key and record number, then repair the tree:
   a node left under half full takes entries from a neighbour, or is merged
   into it when both fit in one node (the emptied block is left unused: the
   NDX format has no free list).  A branch key always equals the highest key
   below its child, so every change to a node's highest key is carried up to
   the key that describes it.}
  Var
    KS, KL, KPN, MinLeaf, MinBr: Word;
    IsNum: Boolean;
    SK, H, PK, W, WP, WS, C: WorkBuf;
    Blk: Array[1..MaxIdxLvl] of LongInt;
    Pos, Cnt: Array[1..MaxIdxLvl] of Word;
    Lv, j, l, p, q, n, np, ns, T, a, b, pL, pR: Word;
    Leaf, Found, Stop, WasLast, HasH, RootMoved, Dirty, Under, Finished, XLeft: Boolean;
    LBlk, RBlk, SBlk: LongInt;

  Procedure Load(Lvl: Word);
    Begin
    FillChar(W, SizeOf(W), 0);
    GetNode(Blk[Lvl]);
    If IdxError = 0 Then
      Begin
      n := Idx^.Node^.NumItems;
      Move(Idx^.Node^.Data, W, SizeOf(Idx^.Node^.Data));
      Cnt[Lvl] := n;
      End;
    End;

  {Read a node into Dst}
  Procedure LoadInto(Num: LongInt; Var Dst: WorkBuf; Var Items: Word);
    Begin
    FillChar(Dst, SizeOf(Dst), 0);
    GetNode(Num);
    If IdxError = 0 Then
      Begin
      Items := Idx^.Node^.NumItems;
      Move(Idx^.Node^.Data, Dst, SizeOf(Idx^.Node^.Data));
      End;
    End;

  {Write the node held in W}
  Procedure PutX(Lvl: Word);
    Begin
    If Lvl = Lv Then
      PutFrom(Blk[Lvl], W, n, n)
    Else
      PutFrom(Blk[Lvl], W, n + 1, n);
    End;

  {Join two neighbouring nodes into C.  A branch node's last pointer needs a
   key of its own once another node follows it: the parent already holds it.}
  Procedure Join(Var L, R: WorkBuf; nl, nr: Word; Leafs: Boolean);
    Begin
    FillChar(C, SizeOf(C), 0);
    If Leafs Then
      Begin
      Move(L, C, nl * KS);
      Move(R, C[nl * KS], nr * KS);
      T := nl + nr;
      End
    Else
      Begin
      Move(L, C, nl * KS);
      WPutL(C, nl * KS, WGetL(L, nl * KS));
      Move(WP[(pL - 1) * KS + 8], C[nl * KS + 8], KL);
      Move(R, C[(nl + 1) * KS], (nr + 1) * KS);
      T := nl + nr + 1;
      End;
    End;

  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210
  Else
    If Idx^.ReadOnly Then
      IdxError := 1090;
  If IdxError <> 0 Then
    Exit;
  KS := Idx^.IdxHdr.KeySize;
  KL := Idx^.IdxHdr.KeyLgth;
  KPN := Idx^.IdxHdr.KeysPerNode;
  If KPN > 504 Div KS Then
    KPN := 504 Div KS;
  IsNum := (Idx^.IdxHdr.DataType <> 0);
  If ((KL = 0) or (KPN < 2) or (KS < KL + 8) or (KS > 264)) Then
    Begin
    IdxError := 1040;
    Exit;
    End;
  MinLeaf := (KPN + 1) Div 2;
  MinBr := KPN Div 2;
  FillChar(SK, SizeOf(SK), 0);
  Move(KeyBuf, SK, KL);
  FillChar(H, SizeOf(H), 0);
  RootMoved := False;

  {Down to the first leaf that can hold this key}
  Lv := 1;
  Blk[1] := Idx^.IdxHdr.Root;
  Repeat
    Load(Lv);
    If IdxError <> 0 Then
      Exit;
    If n * KS > SizeOf(Idx^.Node^.Data) Then
      Begin
      IdxError := 1040;
      Exit;
      End;
    Leaf := (WGetL(W, 0) = 0);
    If Not Leaf Then
      Begin
      p := 1;
      While ((p <= n) and (WCmpKey(W, p, KS, KL, IsNum, SK) < 0)) Do
        Inc(p);
      Pos[Lv] := p;
      If Lv >= MaxIdxLvl Then
        Begin
        IdxError := 1100;
        Exit;
        End;
      Blk[Lv + 1] := WGetL(W, (p - 1) * KS);
      Inc(Lv);
      End;
  Until Leaf;

  {Find the entry with this key and record number; equal keys can run on into
   the next leaf, so step sideways when needed}
  q := 1;
  While ((q <= n) and (WCmpKey(W, q, KS, KL, IsNum, SK) < 0)) Do
    Inc(q);
  Found := False;
  Stop := False;
  While ((Not Found) and (Not Stop)) Do
    Begin
    If q > n Then
      Begin
      j := Lv;
      If j > 1 Then
        Dec(j);
      While ((j > 1) and (Pos[j] > Cnt[j])) Do
        Dec(j);
      If ((Lv = 1) or (Pos[j] > Cnt[j])) Then
        Stop := True                      {no further leaf}
      Else
        Begin
        Inc(Pos[j]);
        Load(j);
        If IdxError <> 0 Then
          Exit;
        Blk[j + 1] := WGetL(W, (Pos[j] - 1) * KS);
        For l := j + 1 to Lv Do
          Begin
          Load(l);
          If IdxError <> 0 Then
            Exit;
          If l < Lv Then
            Begin
            Pos[l] := 1;
            Blk[l + 1] := WGetL(W, 0);
            End;
          End;
        q := 1;
        End;
      End
    Else
      If WCmpKey(W, q, KS, KL, IsNum, SK) <> 0 Then
        Stop := True                      {passed all equal keys}
      Else
        If WGetL(W, (q - 1) * KS + 4) = RecNum Then
          Found := True
        Else
          Inc(q);
    End;
  If Not Found Then
    Begin
    IdxError := 1110;                     {key / record not in the index}
    Exit;
    End;

  {Take it out of the leaf; W now holds the changed node, not yet written}
  WasLast := (q = n);
  Move(W[q * KS], W[(q - 1) * KS], (n - q + 1) * KS);
  FillChar(W[(n - 1) * KS], KS, 0);
  Dec(n);
  Dirty := True;
  HasH := False;
  If WasLast and (n > 0) Then
    Begin
    Move(W[(n - 1) * KS + 8], H, KL);
    HasH := True;
    End;

  {Repair upward, one level per pass; W is the node at level j}
  j := Lv;
  Finished := False;
  While ((IdxError = 0) and (Not Finished)) Do
    Begin
    Leaf := (j = Lv);
    If j = 1 Then
      Begin
      If Dirty Then
        PutX(1);
      Finished := True;
      End
    Else
      Begin
      Under := Dirty and ((Leaf and (n < MinLeaf)) or ((Not Leaf) and (n < MinBr)));
      If Not Under Then
        Begin
        If Dirty Then
          PutX(j);
        If Not HasH Then
          Finished := True
        Else
          Begin                             {its highest key changed}
          LoadInto(Blk[j - 1], WP, np);
          If IdxError = 0 Then
            Begin
            p := Pos[j - 1];
            If p <= np Then
              Begin
              Move(H, WP[(p - 1) * KS + 8], KL);
              PutFrom(Blk[j - 1], WP, np + 1, np);
              Finished := True;
              End
            Else
              Begin                         {last child: parent's highest changed too}
              W := WP;
              n := np;
              Dirty := False;
              Dec(j);
              End;
            End;
          End;
        End
      Else
        Begin                               {under half full: borrow or merge}
        LoadInto(Blk[j - 1], WP, np);
        If IdxError <> 0 Then
          Exit;
        p := Pos[j - 1];
        If np = 0 Then
          Begin                             {nobody to share with}
          PutX(j);
          Finished := True;
          End
        Else
          Begin
          If HasH and (p <= np) Then
            Begin
            Move(H, WP[(p - 1) * KS + 8], KL);   {parent's key for this node}
            HasH := False;
            End;
          XLeft := (p <= np);
          If XLeft Then
            Begin
            pL := p;
            SBlk := WGetL(WP, p * KS);
            End
          Else
            Begin
            pL := p - 1;
            SBlk := WGetL(WP, (p - 2) * KS);
            End;
          pR := pL + 1;
          LoadInto(SBlk, WS, ns);
          If IdxError <> 0 Then
            Exit;
          If XLeft Then
            Begin
            LBlk := Blk[j];
            RBlk := SBlk;
            Join(W, WS, n, ns, Leaf);
            End
          Else
            Begin
            LBlk := SBlk;
            RBlk := Blk[j];
            Join(WS, W, ns, n, Leaf);
            End;
          If T <= KPN Then
            Begin                           {both fit in one node: merge}
            If Leaf Then
              PutFrom(LBlk, C, T, T)
            Else
              PutFrom(LBlk, C, T + 1, T);
            Move(WP[pL * KS], WP[(pL - 1) * KS], (np + 1 - pL) * KS);
            FillChar(WP[np * KS], KS, 0);
            WPutL(WP, (pL - 1) * KS, LBlk);       {survivor takes the right node's place}
            If pR <= np Then
              Begin
              If Leaf and (T > 0) Then
                Move(C[(T - 1) * KS + 8], WP[(pL - 1) * KS + 8], KL);
              End
            Else
              If Leaf and (T > 0) Then
                Begin                       {merged node is now the last child}
                Move(C[(T - 1) * KS + 8], H, KL);
                HasH := True;
                End;
            Dec(np);
            W := WP;
            n := np;
            Dirty := True;
            Dec(j);
            End
          Else
            Begin                           {too many for one node: share evenly}
            If Leaf Then
              Begin
              a := T Div 2;
              b := T - a;
              PutFrom(LBlk, C, a, a);
              PutFrom(RBlk, C[a * KS], b, b);
              Move(C[(a - 1) * KS + 8], WP[(pL - 1) * KS + 8], KL);
              If pR <= np Then
                Move(C[(T - 1) * KS + 8], WP[(pR - 1) * KS + 8], KL);
              End
            Else
              Begin
              a := (T - 1) Div 2;
              b := T - 1 - a;
              Move(C[a * KS + 8], PK, KL);           {middle key goes up}
              FillChar(C[a * KS + 4], KS - 4, 0);    {left keeps only its pointer}
              PutFrom(LBlk, C, a + 1, a);
              PutFrom(RBlk, C[(a + 1) * KS], b + 1, b);
              Move(PK, WP[(pL - 1) * KS + 8], KL);
              End;
            PutFrom(Blk[j - 1], WP, np + 1, np);
            If HasH Then
              Begin
              W := WP;
              n := np;
              Dirty := False;
              Dec(j);
              End
            Else
              Finished := True;
            End;
          End;
        End;
      End;
    End;

  {a root left with a single pointer only adds a level: drop it}
  While IdxError = 0 Do
    Begin
    GetNode(Idx^.IdxHdr.Root);
    If IdxError = 0 Then
      If ((Idx^.Node^.NumItems = 0) and (PLong(@Idx^.Node^.Data)^ <> 0)) Then
        Begin
        Idx^.IdxHdr.Root := PLong(@Idx^.Node^.Data)^;
        RootMoved := True;
        End
      Else
        Break;
    End;
  If ((IdxError = 0) and RootMoved) Then
    WriteHeader;
  Idx^.Level := 1;                           {position is no longer valid}
  Idx^.IdxPath[1].IdxCtr := 1;
  End;


Procedure NdxIdxObj.DeleteKey(KeyVal: String; RecNum: LongInt);
  Var
    K: WorkBuf;

  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210
  Else
    If Idx^.IdxHdr.DataType <> 0 Then
      IdxError := 1050;
  If IdxError = 0 Then
    Begin
    FillChar(K, SizeOf(K), ' ');
    If Length(KeyVal) > Idx^.IdxHdr.KeyLgth Then
      KeyVal[0] := Char(Idx^.IdxHdr.KeyLgth);
    If Length(KeyVal) > 0 Then
      Move(KeyVal[1], K, Length(KeyVal));
    DeleteRaw(K, RecNum);
    End;
  End;


Procedure NdxIdxObj.DeleteNumKey(Num: Double; RecNum: LongInt);
  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210
  Else
    If ((Idx^.IdxHdr.DataType = 0) or (Idx^.IdxHdr.KeyLgth <> SizeOf(Double))) Then
      IdxError := 1050;
  If IdxError = 0 Then
    DeleteRaw(Num, RecNum);
  End;


{ ---- rebuilding an index ---- }

{Julian day number of a Gregorian date: the key dBase stores for date indexes}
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


{Write the index again from Total entries held in memory, packed full.  Entry
 i is KeyLgth key bytes followed by a LongInt record number, at
 Ents + (i - 1) * (KeyLgth + 4).  Ord, when not nil, lists the entry numbers
 in key order (array of LongInt from 1); nil means Ents is already in order.
 The new file is built beside the old one, which is only replaced once the
 new one is complete.}
Procedure NdxIdxObj.BuildFile(Ents, Ord: Pointer; Total: LongInt);
  Type
    PByteArr = ^Byte;

  Var
    KS, KL, KPN, Per: Word;
    F: File;
    TmpName: String;
    Nd: IdxNodeType;
    Hdr: IdxHdrType;
    Kids, NewKids: Pointer;       {block number + highest key, per node of a level}
    KidSize: Word;
    NKids, NNodes, Base, Extra, Cnt, i, k, e, NextBlock, Sz: LongInt;
    Ok: Boolean;

  Function EntryPtr(Idx_: LongInt): Pointer;
    Var
      E_: LongInt;

    Begin
    If Ord = Nil Then
      E_ := Idx_
    Else
      E_ := PLong(PtrUInt(Ord) + (Idx_ - 1) * 4)^;
    EntryPtr := Pointer(PtrUInt(Ents) + (E_ - 1) * (KL + 4));
    End;

  Function KidPtr(Buf: Pointer; Num: LongInt): Pointer;
    Begin
    KidPtr := Pointer(PtrUInt(Buf) + (Num - 1) * KidSize);
    End;

  Procedure WriteNode;
    Begin
    BlockWrite(F, Nd, 1);
    IdxError := IoResult;
    End;

  Procedure NewNode(Items: Word);
    Begin
    FillChar(Nd, SizeOf(Nd), 0);
    Nd.NumItems := Items;
    End;

  Procedure PutNdL(Ofs: Word; V: LongInt);
    Begin
    PLong(@Nd.Data[Ofs + 1])^ := V;
    End;

  Begin
  KS := Idx^.IdxHdr.KeySize;
  KL := Idx^.IdxHdr.KeyLgth;
  KPN := Idx^.IdxHdr.KeysPerNode;
  If KPN > 504 Div KS Then
    KPN := 504 Div KS;
  If ((KL = 0) or (KPN < 2) or (KS < KL + 8) or (KS > 264)) Then
    Begin
    IdxError := 1040;
    Exit;
    End;
  Per := KPN + 1;                              {children per branch node}
  KidSize := 4 + KL;
  If Total < 1 Then
    NKids := 1
  Else
    NKids := (Total + KPN - 1) Div KPN;        {leaves}
  Sz := NKids * KidSize;
  GetMem(Kids, Sz);
  GetMem(NewKids, Sz);
  TmpName := Idx^.FName + '.$$$';
  mfAssign(F, TmpName);
  mfRewrite(F, 512);
  IdxError := IoResult;
  If IdxError = 0 Then
    Begin
    FillChar(Nd, SizeOf(Nd), 0);
    BlockWrite(F, Nd, 1);                      {header block, filled in at the end}
    IdxError := IoResult;
    End;
  NextBlock := 1;

  {leaves, sizes as even as possible so the last one is not short}
  Base := Total Div NKids;
  Extra := Total Mod NKids;
  k := 0;
  For i := 1 to NKids Do
    If IdxError = 0 Then
      Begin
      Cnt := Base;
      If i <= Extra Then
        Inc(Cnt);
      NewNode(Cnt);
      For e := 1 to Cnt Do
        Begin
        Inc(k);
        PutNdL((e - 1) * KS, 0);
        PutNdL((e - 1) * KS + 4, PLong(PtrUInt(EntryPtr(k)) + KL)^);
        Move(EntryPtr(k)^, Nd.Data[(e - 1) * KS + 9], KL);
        End;
      WriteNode;
      PLong(KidPtr(Kids, i))^ := NextBlock;
      FillChar(PByteArr(PtrUInt(KidPtr(Kids, i)) + 4)^, KL, 0);
      If Cnt > 0 Then
        Move(Nd.Data[(Cnt - 1) * KS + 9], PByteArr(PtrUInt(KidPtr(Kids, i)) + 4)^, KL);
      Inc(NextBlock);
      End;

  {branch levels until a single node is left}
  While ((IdxError = 0) and (NKids > 1)) Do
    Begin
    NNodes := (NKids + Per - 1) Div Per;
    Base := NKids Div NNodes;
    Extra := NKids Mod NNodes;
    k := 0;
    For i := 1 to NNodes Do
      If IdxError = 0 Then
        Begin
        Cnt := Base;
        If i <= Extra Then
          Inc(Cnt);
        NewNode(Cnt - 1);
        For e := 1 to Cnt Do
          Begin
          Inc(k);
          PutNdL((e - 1) * KS, PLong(KidPtr(Kids, k))^);
          If e < Cnt Then
            Move(PByteArr(PtrUInt(KidPtr(Kids, k)) + 4)^, Nd.Data[(e - 1) * KS + 9], KL);
          End;
        WriteNode;
        PLong(KidPtr(NewKids, i))^ := NextBlock;
        Move(PByteArr(PtrUInt(KidPtr(Kids, k)) + 4)^,
             PByteArr(PtrUInt(KidPtr(NewKids, i)) + 4)^, KL);
        Inc(NextBlock);
        End;
    {the new level becomes the list to join next time round}
    Move(NewKids^, Kids^, NNodes * KidSize);
    NKids := NNodes;
    End;

  If IdxError = 0 Then
    Begin
    Hdr := Idx^.IdxHdr;
    Hdr.Root := NextBlock - 1;
    Hdr.NextEmpty := NextBlock;
    Seek(F, 0);
    IdxError := IoResult;
    If IdxError = 0 Then
      Begin
      BlockWrite(F, Hdr, 1);
      IdxError := IoResult;
      End;
    End;
  Close(F);
  Ok := (IoResult = 0) and (IdxError = 0);
  FreeMem(Kids, Sz);
  FreeMem(NewKids, Sz);

  {swap the new file in}
  If Ok Then
    Begin
    Close(Idx^.IdxFile);
    IdxError := IoResult;
    Idx^.Opened := False;
    If IdxError = 0 Then
      Begin
      mfErase(Idx^.IdxFile);
      IdxError := IoResult;
      End;
    If IdxError = 0 Then
      Begin
      mfRename(F, Idx^.FName);
      IdxError := IoResult;
      End;
    If IdxError = 0 Then
      Begin
      mfAssign(Idx^.IdxFile, Idx^.FName);
      FileMode := fmReadWrite + fmDenyNone;
      mfReset(Idx^.IdxFile, 512);
      IdxError := IoResult;
      End;
    If IdxError = 0 Then
      Begin
      BlockRead(Idx^.IdxFile, Idx^.IdxHdr, 1);
      IdxError := IoResult;
      End;
    If IdxError = 0 Then
      Begin
      Idx^.Opened := True;
      For i := 1 to Idx^.BuffCount Do
        Idx^.NodeNum[i] := 0;                  {nothing cached is valid now}
      Idx^.CurrNum := 0;
      Idx^.Level := 1;
      Idx^.IdxPath[1].IdxCtr := 1;
      End;
    End
  Else
    Begin
    mfErase(F);                                  {leave the old file alone}
    i := IoResult;
    End;
  End;


Procedure NdxIdxObj.Compact;
  Var
    KS, KL: Word;
    Total, i: LongInt;
    Ents: Pointer;
    Sz: LongInt;
    Ctr: Word;
    Empty: Boolean;

  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210
  Else
    If Idx^.ReadOnly Then
      IdxError := 1090;
  If IdxError <> 0 Then
    Exit;
  KS := Idx^.IdxHdr.KeySize;
  KL := Idx^.IdxHdr.KeyLgth;
  GetNode(Idx^.IdxHdr.Root);
  If IdxError <> 0 Then
    Exit;
  Empty := ((Idx^.Node^.NumItems = 0) and (PLong(@Idx^.Node^.Data)^ = 0));
  {count the keys}
  Total := 0;
  If Not Empty Then
    Begin
    SeekFirst;
    While IdxError = 0 Do
      Begin
      Inc(Total);
      SeekNext;
      End;
    If IdxError = 9999 Then
      IdxError := 0;                           {ran off the end: normal}
    End;
  If IdxError <> 0 Then
    Exit;
  If (Total + 1) * (KL + 4) > 1024 * 1024 * 1024 Then
    Begin
    IdxError := 1120;                          {too big to hold in memory}
    Exit;
    End;
  Sz := (Total + 1) * (KL + 4);
  GetMem(Ents, Sz);
  {read them all, in order}
  If Total > 0 Then
    Begin
    SeekFirst;
    i := 0;
    While ((IdxError = 0) and (i < Total)) Do
      Begin
      Inc(i);
      Ctr := GetCurrCtr;
      Move(Idx^.Node^.Data[(Ctr - 1) * KS + 9],
           PByte(PtrUInt(Ents) + (i - 1) * (KL + 4))^, KL);
      PLong(PtrUInt(Ents) + (i - 1) * (KL + 4) + KL)^ := GetCurrRecord;
      SeekNext;
      End;
    If IdxError = 9999 Then
      IdxError := 0;
    End;
  If IdxError = 0 Then
    BuildFile(Ents, Nil, Total);
  FreeMem(Ents, Sz);
  End;


Procedure NdxIdxObj.ReindexCore(Var DB: DataBase; FldNum: Word; Upper: Boolean; Expr: String; UseExpr: Boolean);
  Var
    V: ExprVal;
    EE: Word;
    KL: Word;
    IsNum: Boolean;
    Total, i, r, Sz, W, Lo, Mid, Hi, A, B, K: LongInt;
    Ents: Pointer;
    Src, Dst, Tmp: Pointer;
    Ft: Char;
    S: String;
    Dbl: Double;
    Code: Integer;
    Y, M, D: LongInt;

  Function Less(X, Z: LongInt): Boolean;   {entry X sorts before entry Z}
    Var
      P1, P2: Pointer;
      V1, V2: Double;
      j: Word;

    Begin
    P1 := Pointer(PtrUInt(Ents) + (X - 1) * (KL + 4));
    P2 := Pointer(PtrUInt(Ents) + (Z - 1) * (KL + 4));
    If IsNum Then
      Begin
      Move(P1^, V1, SizeOf(Double));
      Move(P2^, V2, SizeOf(Double));
      If V1 <> V2 Then
        Less := V1 < V2
      Else
        Less := X < Z;
      End
    Else
      Begin
      j := 0;
      While ((j < KL) and (PByte(PtrUInt(P1) + j)^ = PByte(PtrUInt(P2) + j)^)) Do
        Inc(j);
      If j < KL Then
        Less := PByte(PtrUInt(P1) + j)^ < PByte(PtrUInt(P2) + j)^
      Else
        Less := X < Z;                        {equal keys stay in record order}
      End;
    End;

  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210
  Else
    If Idx^.ReadOnly Then
      IdxError := 1090
    Else
      If (Not UseExpr) and ((FldNum < 1) or (FldNum > DB.DB^.NumFields)) Then
        IdxError := 1020;
  If IdxError <> 0 Then
    Exit;
  KL := Idx^.IdxHdr.KeyLgth;
  IsNum := (Idx^.IdxHdr.DataType <> 0);
  If UseExpr Then
    Begin
    If IsNum Then
      Ft := 'N'
    Else
      Ft := 'C';
    End
  Else
    Ft := DB.DB^.DBFields[FldNum].FldType;
  If ((Ft = 'C') and IsNum) or ((Ft in ['N', 'D']) and ((Not IsNum) or (KL <> SizeOf(Double)))) or
     (Not (Ft in ['C', 'N', 'D'])) Then
    Begin
    IdxError := 1050;                          {field type does not match the index}
    Exit;
    End;
  Total := DB.NumberOfRecords;
  If (Total + 1) * (KL + 4) > 512 * 1024 * 1024 Then
    Begin
    IdxError := 1120;
    Exit;
    End;
  Sz := (Total + 1) * (KL + 4);
  GetMem(Ents, Sz);
  FillChar(Ents^, Sz, 0);
  For r := 1 to Total Do
    If IdxError = 0 Then
      Begin
      DB.DBError := 0;
      DB.GetRecord(r);
      If DB.DBError <> 0 Then
        IdxError := DB.DBError
      Else
        Begin
        If UseExpr Then
          Begin
          EE := EvalExpr(DB, Expr, V);
          If EE <> 0 Then
            IdxError := EE
          Else
            Begin
            If (V.Kind = 'C') <> (Ft = 'C') Then
              IdxError := 1050                   {the expression changes type}
            Else
              If V.Kind = 'N' Then
                S := '#'                         {marks a number: V.N is used}
              Else
                S := V.S;
            End;
          End
        Else
          S := DB.GetField(FldNum);
        If IdxError <> 0 Then
          Begin
          End
        Else
        If Ft = 'C' Then
          Begin
          If Upper Then
            For i := 1 to Length(S) Do
              S[i] := UpCase(S[i]);
          While Length(S) < KL Do
            S := S + ' ';
          Move(S[1], PByte(PtrUInt(Ents) + (r - 1) * (KL + 4))^, KL);
          End
        Else
          Begin
          Dbl := 0;
          If UseExpr and (V.Kind = 'N') Then
            Dbl := V.N
          Else
          If (Ft = 'N') and Not (UseExpr and (V.Kind = 'D')) Then
            Begin
            S := StripBoth(S, ' ');
            If S <> '' Then
              Begin
              Val(S, Dbl, Code);
              If Code <> 0 Then
                Dbl := 0;
              End;
            End
          Else
            Begin                              {YYYYMMDD}
            Y := 0; M := 0; D := 0;
            If Length(S) >= 8 Then
              Begin
              Val(Copy(S, 1, 4), Y, Code);
              If Code = 0 Then
                Val(Copy(S, 5, 2), M, Code);
              If Code = 0 Then
                Val(Copy(S, 7, 2), D, Code);
              If (Code = 0) and (M >= 1) and (M <= 12) and (D >= 1) Then
                Dbl := JulianDay(Y, M, D);
              End;
            End;
          Move(Dbl, PByte(PtrUInt(Ents) + (r - 1) * (KL + 4))^, SizeOf(Double));
          End;
        PLong(PtrUInt(Ents) + (r - 1) * (KL + 4) + KL)^ := r;
        End;
      End;
  If IdxError = 0 Then
    Begin
    {merge sort a list of entry numbers}
    GetMem(Src, Sz Div (KL + 4) * 4 + 8);
    GetMem(Dst, Sz Div (KL + 4) * 4 + 8);
    For i := 1 to Total Do
      PLong(PtrUInt(Src) + (i - 1) * 4)^ := i;
    W := 1;
    While W < Total Do
      Begin
      Lo := 1;
      While Lo <= Total Do
        Begin
        Mid := Lo + W;
        If Mid > Total + 1 Then
          Mid := Total + 1;
        Hi := Lo + 2 * W;
        If Hi > Total + 1 Then
          Hi := Total + 1;
        A := Lo;
        B := Mid;
        K := Lo;
        While K < Hi Do
          Begin
          If (A < Mid) and ((B >= Hi) or
             Not Less(PLong(PtrUInt(Src) + (B - 1) * 4)^, PLong(PtrUInt(Src) + (A - 1) * 4)^)) Then
            Begin
            PLong(PtrUInt(Dst) + (K - 1) * 4)^ := PLong(PtrUInt(Src) + (A - 1) * 4)^;
            Inc(A);
            End
          Else
            Begin
            PLong(PtrUInt(Dst) + (K - 1) * 4)^ := PLong(PtrUInt(Src) + (B - 1) * 4)^;
            Inc(B);
            End;
          Inc(K);
          End;
        Lo := Lo + 2 * W;
        End;
      Tmp := Src;
      Src := Dst;
      Dst := Tmp;
      W := W * 2;
      End;
    BuildFile(Ents, Src, Total);
    FreeMem(Src, Sz Div (KL + 4) * 4 + 8);
    FreeMem(Dst, Sz Div (KL + 4) * 4 + 8);
    End;
  FreeMem(Ents, Sz);
  End;


Procedure NdxIdxObj.Reindex(Var DB: DataBase);
  Var
    Expr: String;
    i, j: Word;
    Fld: String;
    Found: Word;
    Capitals: Boolean;

  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    Begin
    IdxError := 1210;
    Exit;
    End;
  {the key expression has to be just a field name}
  Expr := '';
  i := 1;
  While ((i <= 488) and (Idx^.IdxHdr.Expression[i] <> #0)) Do
    Begin
    Expr := Expr + UpCase(Idx^.IdxHdr.Expression[i]);
    Inc(i);
    End;
  Expr := StripBoth(Expr, ' ');
  Capitals := False;
  If ((Length(Expr) > 7) and (Copy(Expr, 1, 6) = 'UPPER(') and (Expr[Length(Expr)] = ')')) Then
    Begin
    Expr := StripBoth(Copy(Expr, 7, Length(Expr) - 7), ' ');
    Capitals := True;
    End;
  Found := 0;
  For j := 1 to DB.DB^.NumFields Do
    Begin
    Fld := '';
    i := 1;
    While ((i <= 11) and (DB.DB^.DBFields[j].Name[i] <> #0)) Do
      Begin
      Fld := Fld + UpCase(DB.DB^.DBFields[j].Name[i]);
      Inc(i);
      End;
    If ((Found = 0) and (Fld = Expr)) Then
      Found := j;
    End;
  If Found = 0 Then
    Begin
    Expr := '';                                {not a field: any expression MKExpr knows}
    i := 1;
    While ((i <= 488) and (Idx^.IdxHdr.Expression[i] <> #0)) Do
      Begin
      Expr := Expr + Idx^.IdxHdr.Expression[i];
      Inc(i);
      End;
    ReindexExpr(DB, Expr);
    End
  Else
    ReindexField(DB, Found, Capitals);
  End;


Procedure NdxIdxObj.ReindexField(Var DB: DataBase; FldNum: Word; Upper: Boolean);
  Begin
  ReindexCore(DB, FldNum, Upper, '', False);
  End;


Procedure NdxIdxObj.ReindexExpr(Var DB: DataBase; Expr: String);
  Begin
  ReindexCore(DB, 0, False, Expr, True);
  End;


Destructor NdxIdxObj.Done;
  Var
    i: Word;

  Begin
  IdxError := 0;
  If Idx^.Opened Then
    Begin
    Close(Idx^.IdxFile);
    IdxError := IoResult;
    End;
  For i := 1 to Idx^.BuffCount Do
    Begin
    Dispose(Idx^.NodeBuff[i]);
    End;
  Dispose(Idx);
  End;


{ ---- the calls every index object has ---- }

Function NdxIdxObj.GetFormat: IdxFormatType;
  Begin
  GetFormat := ifNdx;
  End;


Function NdxIdxObj.GetFileName: String;
  Begin
  GetFileName := Idx^.FName;
  End;


Function NdxIdxObj.IdxFileExists: Boolean;
  Begin
  IdxFileExists := mfFileExists(DataFileName(Idx^.IdxName, 'NDX', False));
  End;


Procedure NdxIdxObj.CloseIdx;
  Begin
  IdxError := 0;
  If Idx^.Opened Then
    Begin
    Close(Idx^.IdxFile);
    IdxError := IoResult;
    Idx^.Opened := False;
    End;
  End;


Function NdxIdxObj.IsOpen: Boolean;
  Begin
  IsOpen := Idx^.Opened;
  End;


{one index in the file: tag 1, whatever it is called}
Function NdxIdxObj.GetNumTags: Word;
  Begin
  If Idx^.Opened Then
    GetNumTags := 1
  Else
    GetNumTags := 0;
  End;


Function NdxIdxObj.GetTagName(N: Word): String;
  Begin
  GetTagName := '';
  End;


Function NdxIdxObj.FindTag(Nm: String): Word;
  Begin
  If Idx^.Opened Then
    FindTag := 1
  Else
    FindTag := 0;
  End;


Procedure NdxIdxObj.SelectTag(N: Word);
  Begin
  IdxError := 0;
  If Not Idx^.Opened Then
    IdxError := 1210
  Else
    If N <> 1 Then
      IdxError := 1140;
  End;


Function NdxIdxObj.GetCurrTag: Word;
  Begin
  If Idx^.Opened Then
    GetCurrTag := 1
  Else
    GetCurrTag := 0;
  End;


Function NdxIdxObj.GetKeyExpr: String;
  Var
    S: String;
    i: Word;

  Begin
  S := '';
  i := 1;
  While (i <= 488) and (Idx^.IdxHdr.Expression[i] <> #0) and (Length(S) < 255) Do
    Begin
    S := S + Idx^.IdxHdr.Expression[i];
    Inc(i);
    End;
  GetKeyExpr := S;
  End;


Function NdxIdxObj.GetKeyType: Char;
  Begin
  If Idx^.IdxHdr.DataType = 0 Then
    GetKeyType := 'C'
  Else
    GetKeyType := 'N';                         {numbers and dates both}
  End;


Function NdxIdxObj.GetKeyLength: Word;
  Begin
  GetKeyLength := Idx^.IdxHdr.KeyLgth;
  End;


{moves to the first key}
Function NdxIdxObj.GetTreeHeight: Word;
  Begin
  GetTreeHeight := 0;
  If Idx^.Opened Then
    Begin
    SeekFirst;
    If IdxError = 0 Then
      GetTreeHeight := Idx^.Level;
    End;
  End;


{ ---- making an index ---- }

Procedure NdxIdxObj.ClearTags;
  Begin
  Idx^.BTags := 0;
  Idx^.BExpr := '';
  Idx^.BKeyLen := 0;
  End;


Procedure NdxIdxObj.AddTag(Nm, KeyExpr, ForExpr: String; KeyLen: Word; Unique: Boolean);
  Begin
  IdxError := 0;
  If (ForExpr <> '') or Unique Then
    IdxError := 1190                           {NDX has no FOR condition here, no unique flag}
  Else
    If (Idx^.BTags >= 1) or (Length(KeyExpr) > 200) or (KeyLen > 240) Then
      IdxError := 1170
    Else
      Begin
      Idx^.BExpr := KeyExpr;
      Idx^.BKeyLen := KeyLen;
      Idx^.BTags := 1;
      End;
  End;


{Make the file from the table: the key type and length come from the expression's value for
 the first record (a character key of key length 0 is as long as that value).}
Procedure NdxIdxObj.Build(Var DB: DataBase);
  Var
    V: ExprVal;
    KL, DT: Word;
    E: Word;

  Begin
  IdxError := 0;
  TableFlagged := False;
  If Idx^.BTags < 1 Then
    Begin
    IdxError := 1173;
    Exit;
    End;
  KL := Idx^.BKeyLen;
  DT := 0;
  If DB.NumberOfRecords > 0 Then
    Begin
    DB.DBError := 0;
    DB.GetRecord(1);
    If DB.DBError <> 0 Then
      IdxError := DB.DBError
    Else
      Begin
      E := EvalExpr(DB, Idx^.BExpr, V);
      If E <> 0 Then
        IdxError := E
      Else
        Case V.Kind Of
          'C': If KL = 0 Then
                 KL := Length(V.S);
          'N', 'D': Begin
                    KL := 8;
                    DT := 1;
                    End;
          Else
            IdxError := 1190;                  {logical keys}
          End;
      End;
    End;
  If (IdxError = 0) and ((KL < 1) or (KL > 240)) Then
    IdxError := 1172;
  If IdxError <> 0 Then
    Exit;
  CloseIdx;
  IdxCreate(Idx^.BExpr, KL, DT);
  If IdxError = 0 Then
    ReindexExpr(DB, Idx^.BExpr);
  If IdxError = 0 Then
    WriteHeader;
  CloseIdx;
  End;


End.
