PROCEDURE Main()
   USE emp
   SET FILTER TO Dept = "ENG"
   GO TOP
   ? "filter", RecNo(), Name, Dept
   n := 0
   DO WHILE .NOT. Eof()
      n++
      SKIP
   ENDDO
   ? "walk", n, RecNo(), Eof()
   GO BOTTOM
   ? "bottom", RecNo(), Dept
   SKIP -1
   ? "back", RecNo()
   COUNT TO k
   ? "count", k
   SET FILTER TO Age > 30 .AND. Active
   COUNT TO k
   ? "count2", k
   SET FILTER TO
   COUNT TO k
   ? "nofilter", k
   GO 5
   COUNT NEXT 10 TO k FOR Active
   ? "next10", k, RecNo()
   GO 5
   COUNT REST TO k
   ? "rest", k
   GO 5
   SUM Salary TO s NEXT 3
   ? "sum next 3", s
   GO 5
   SUM Age TO s WHILE Age > 25
   ? "sum while", s, RecNo()
   GO 1
   LOCATE FOR Dept = "OPS" .AND. Age > 30
   ? "locate", Found(), RecNo(), Name
   LOCATE FOR Name = "Zzz"
   ? "locate none", Found(), Eof(), RecNo()
   GO 3
   REPLACE Age WITH 99 NEXT 2
   GO 3
   ? Age
   SKIP
   ? Age
   SKIP
   ? Age
   REPLACE Age WITH 11 RECORD 10
   GO 10
   ? Age
   DELETE NEXT 3
   GO 10
   ? Deleted()
   SKIP
   ? Deleted()
   SKIP
   ? Deleted()
   SKIP
   ? Deleted()
   SET DELETED ON
   GO 9
   SKIP
   ? "skip over deleted", RecNo()
   COUNT TO k
   ? "undeleted", k
   GO TOP
   DELETE ALL
   COUNT TO k
   ? "all deleted, visible", k
   SET DELETED OFF
   PACK
   ? "after pack", RecCount()
   ? "pack empty", Eof(), RecNo()
   USE emp
   COUNT TO k
   ? "reopened", k
   ZAP
   ? "zapped", RecCount(), Eof(), Bof(), RecNo()
   APPEND BLANK
   REPLACE Name WITH "One"
   ? RecCount(), RecNo(), Name
   CLOSE ALL
RETURN
