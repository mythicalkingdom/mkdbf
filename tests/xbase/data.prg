PROCEDURE Main()
   USE emp
   ? "recs", RecCount(), "fields", FCount(), "alias", Alias(), "recno", RecNo(), Eof(), Bof()
   ? Name, Dept, Salary, Age, Hired, Active
   ? Fieldname(1), Field(3), emp->age, FieldPos("AGE")
   GO BOTTOM
   ? RecNo(), Name, Eof()
   SKIP
   ? RecNo(), Eof(), Name + "|"
   GO TOP
   SKIP 3
   ? RecNo(), Name
   SKIP -2
   ? RecNo(), Name
   GO 10
   ? RecNo(), Name, Salary
   COUNT TO nc FOR Age > 40
   ? "count", nc
   SUM Salary TO ts FOR Dept = "ENG"
   ? "sum", ts
   SUM Salary, Age TO s1, s2
   ? "sum2", s1, s2
   AVERAGE Salary TO av FOR Active
   ? "avg", av
   LOCATE FOR Age = 30
   ? "locate", Found(), RecNo(), Name
   CONTINUE
   ? "cont", Found(), RecNo(), Name
   LOCATE FOR Age = 99
   ? "none", Found(), Eof()
   GO TOP
   DELETE FOR Dept = "HR"
   COUNT TO nd FOR Deleted()
   ? "deleted", nd
   SET DELETED ON
   COUNT TO nc
   ? "visible", nc
   GO TOP
   n := 0
   DO WHILE .NOT. Eof()
      n++
      SKIP
   ENDDO
   ? "walk", n
   SET DELETED OFF
   RECALL ALL
   COUNT TO nd FOR Deleted()
   ? "recalled", nd
   REPLACE Salary WITH Salary * 2 FOR Dept = "ADM"
   REPLACE ALL Age WITH Age + 1 FOR Active
   GO TOP
   ? Name, Salary, Age
   APPEND BLANK
   ? RecNo(), RecCount(), Name + "|", Age, Active, Hired
   REPLACE Name WITH "Zed", Dept WITH "ENG", Salary WITH 1234.5, Age WITH 77, Active WITH .T., Hired WITH CToD("12/31/1999")
   ? Name, Dept, Salary, Age, Active, Hired
   INDEX ON Name TO emp_n
   GO TOP
   ? "by name", Name, RecNo()
   SEEK "Aamj"
   ? "seek", Found(), RecNo(), Name
   SEEK "ZZZ"
   ? "seek none", Found(), Eof()
   GO TOP
   n := 0
   DO WHILE .NOT. Eof() .AND. n < 5
      ? RecNo(), Name
      SKIP
      n++
   ENDDO
   GO BOTTOM
   ? "last", RecNo(), Name
   SKIP -1
   ? "prev", RecNo(), Name
   INDEX ON Salary TO emp_s
   GO TOP
   ? "by salary", Salary, RecNo()
   GO BOTTOM
   ? "top salary", Salary, RecNo()
   SEEK 1234.5
   ? "seek num", Found(), RecNo()
   SET INDEX TO emp_n
   GO TOP
   ? "again", Name
   SET ORDER TO 0
   GO TOP
   ? "natural", RecNo(), Name
   CLOSE ALL
   USE emp SHARED
   SELECT 2
   USE emp SHARED ALIAS second
   ? "two areas", Select(), Alias(), RecCount()
   SELECT 1
   ? Select(), Alias(), second->name
   SELECT second
   GO 3
   SELECT emp
   ? emp->name, second->name, second->age
   CLOSE ALL
   ? Select(), Used()
RETURN
