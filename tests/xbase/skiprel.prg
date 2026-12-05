* SET SKIP: the parent steps through the matching records of the child (one to many).
PROCEDURE Main()
   LOCAL i
   DBCREATE("depts", { {"DEPT","C",3,0}, {"TITLE","C",12,0} })
   USE depts NEW
   APPEND BLANK
   REPLACE dept WITH "ENG", title WITH "Engineering"
   APPEND BLANK
   REPLACE dept WITH "ADM", title WITH "Admin"
   APPEND BLANK
   REPLACE dept WITH "HR", title WITH "People"
   INDEX ON dept TO depts
   CLOSE DATABASES
   USE emp NEW
   INDEX ON dept TO empd
   USE depts NEW
   SET RELATION TO dept INTO emp
   SET SKIP TO emp
   GO TOP
   FOR i := 1 TO 40
      IF Eof()
         EXIT
      ENDIF
      ? depts->dept, depts->title, emp->name, emp->dept
      SKIP
   NEXT
   ? Eof(), i
RETURN
