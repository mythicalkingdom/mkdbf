// make_vfp table : a Visual FoxPro table with one field of each kind, made by Harbour 3.0.0,
// for comparing the header and field descriptors with what DataBase.DBCreateFor(dbFoxPro) writes
// (tests/testdbf.pas, TestCreateVFP).  Three records.  No V field and no value in the Y field:
// Harbour 3.0.0 hangs making the one and storing the other.
#include "dbinfo.ch"
REQUEST DBFCDX
PROCEDURE Main( cTable )
   LOCAL a := { ;
      { "ID",     "+",   4, 0 }, ;
      { "NAME",   "C:N", 20, 0 }, ;
      { "CODE",   "C",   5, 0 }, ;
      { "QTY",    "N",   8, 2 }, ;
      { "BORN",   "D",   8, 0 }, ;
      { "ACTIVE", "L",   1, 0 }, ;
      { "NOTES",  "M",   4, 0 }, ;
      { "CNT",    "I:N", 4, 0 }, ;
      { "PRICE",  "Y",   8, 4 }, ;
      { "STAMP",  "T:N", 8, 0 }, ;
      { "RATIO",  "B",   8, 2 } }
   rddSetDefault( "DBFCDX" )
   rddInfo( RDDI_TABLETYPE, DB_DBF_VFP )
   dbCreate( cTable, a )
   USE ( cTable )
   dbAppend()
   FIELD->NAME := "first"
   FIELD->CODE := "A1"
   FIELD->QTY := 12.5
   FIELD->BORN := 0d20240229
   FIELD->ACTIVE := .T.
   FIELD->CNT := 7
   FIELD->STAMP := hb_SToT( "20240229235958123" )
   FIELD->RATIO := 3.25
   dbAppend()
   FIELD->QTY := -0.5
   dbAppend()
   FIELD->NAME := "third, null count"
   FIELD->CNT := 0
   USE
RETURN
