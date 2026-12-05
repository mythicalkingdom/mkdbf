* UPDATE FROM ... ON, JOIN WITH, COPY STRUCTURE EXTENDED, CREATE ... FROM.
PROCEDURE Main()
   DBCREATE("deptj", { {"DEPT","C",3,0}, {"TITLE","C",12,0}, {"CNT","N",5,0}, {"TOT","N",12,2} })
   USE deptj NEW
   APPEND BLANK
   REPLACE dept WITH "ENG", title WITH "Engineering"
   APPEND BLANK
   REPLACE dept WITH "ADM", title WITH "Admin"
   APPEND BLANK
   REPLACE dept WITH "HR", title WITH "People"
   APPEND BLANK
   REPLACE dept WITH "ZZZ", title WITH "Nobody"
   INDEX ON dept TO deptj
   CLOSE DATABASES
   USE emp NEW
   USE deptj NEW
   SELECT emp
   JOIN WITH deptj TO jj FOR emp->dept = deptj->dept FIELDS name, salary
   USE jj NEW
   ? FCount(), Field(1), Field(2), RecCount()
   DumpRows(6, "name", "salary")
   CLOSE DATABASES
   USE emp NEW
   INDEX ON dept TO empd
   USE deptj NEW
   INDEX ON dept TO deptj
   UPDATE FROM emp ON dept REPLACE cnt WITH cnt + 1, tot WITH tot + emp->salary
   DumpRows(9, "dept", "cnt", "tot")
   UPDATE FROM emp ON dept REPLACE cnt WITH cnt + 1 RANDOM
   DumpRows(9, "dept", "cnt")
   SELECT emp
   COPY STRUCTURE EXTENDED TO stx
   USE stx NEW
   DumpRows(9, "field_name", "field_type", "field_len", "field_dec")
   CREATE newtab FROM stx
   ? Alias(), FCount(), Field(2), FieldType(3), RecCount(), Len(DbStruct())
RETURN

PROCEDURE DumpRows(nMax, a, b, c, d)
   LOCAL n := 0, cLine
   GO TOP
   DO WHILE !Eof() .AND. n < nMax
      cLine := RTrim(Str(RecNo())) + ":"
      cLine += " " + RTrim(Transform(&a, ""))
      IF b != NIL
         cLine += " " + RTrim(Transform(&b, ""))
      ENDIF
      IF c != NIL
         cLine += " " + RTrim(Transform(&c, ""))
      ENDIF
      IF d != NIL
         cLine += " " + RTrim(Transform(&d, ""))
      ENDIF
      ? cLine
      n++
      SKIP
   ENDDO
RETURN
