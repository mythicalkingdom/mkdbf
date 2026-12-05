* SET RELATION: record number and indexed relations, chained, with EOF on no match.
PROCEDURE Main()
   LOCAL i
   DBCREATE("dept", { {"CODE","C",3,0}, {"TITLE","C",12,0}, {"BOSS","C",3,0} })
   DBCREATE("boss", { {"ID","C",3,0}, {"NAME","C",10,0} })
   USE dept NEW
   APPEND BLANK
   REPLACE code WITH "ENG", title WITH "Engineering", boss WITH "B2"
   APPEND BLANK
   REPLACE code WITH "ADM", title WITH "Admin", boss WITH "B1"
   APPEND BLANK
   REPLACE code WITH "HR", title WITH "People", boss WITH "B9"
   INDEX ON code TO dept
   USE boss NEW
   APPEND BLANK
   REPLACE id WITH "B1", name WITH "Alice"
   APPEND BLANK
   REPLACE id WITH "B2", name WITH "Bruno"
   INDEX ON id TO boss
   SELECT dept
   SET RELATION TO boss INTO boss
   SELECT 0
   USE emp ALIAS emp
   SET RELATION TO dept INTO dept
   GO TOP
   FOR i := 1 TO 8
      ? RecNo(), emp->name, dept->title, dept->boss, boss->name, Found(), dept->(Eof()), boss->(Eof())
      SKIP
   NEXT
   SELECT dept
   GO TOP
   ? code, boss->name
   GO 3
   ? code, boss->name, boss->(Eof())
   SET RELATION TO
   SELECT emp
   GO 5
   ? dept->title, dept->code
   SELECT boss
   USE
   USE boss ALIAS b2
   SELECT emp
   SET RELATION TO RecNo() INTO b2
   GO 1
   ? emp->name, b2->id
   GO 2
   ? emp->name, b2->id
   GO 3
   ? emp->name, b2->id, b2->(Eof())
RETURN
