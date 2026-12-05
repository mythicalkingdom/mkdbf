PROCEDURE Main()
   USE emp
   COPY TO c_sdf NEXT 3 SDF
   COPY TO c_del NEXT 3 DELIMITED
   COPY TO c_del2 NEXT 3 DELIMITED WITH "'"
   COPY TO c_del3 NEXT 3 DELIMITED WITH BLANK
   COPY TO c_del4 NEXT 3 DELIMITED WITH TAB
   GO TOP
   COPY TO c_fld FIELDS Name, Age NEXT 3
   COPY TO c_for FOR Age > 40 .AND. Dept = "ENG"
   COPY STRUCTURE TO c_str
   COPY STRUCTURE TO c_str2 FIELDS Name, Salary
   DELETE RECORD 2
   COPY TO c_all
   SET DELETED ON
   COPY TO c_nodel
   SET DELETED OFF
   USE c_for
   ? RecCount(), FCount()
   GO TOP
   DO WHILE .NOT. Eof()
      ? RecNo(), Name, Dept, Salary, Age, Hired, Active
      SKIP
   ENDDO
   USE c_fld
   ? RecCount(), FCount(), FieldName(2), Name, Age
   USE c_str2
   ? RecCount(), FCount(), FieldName(2)
   USE c_all
   ? RecCount(), Deleted()
   GO 2
   ? Deleted(), Name
   USE c_nodel
   ? RecCount()
   // append back
   USE c_str
   APPEND FROM c_for
   ? RecCount(), Name, Salary
   APPEND FROM emp FOR Age > 55
   ? RecCount()
   GO BOTTOM
   ? Name, Age
   APPEND FROM c_sdf SDF
   ? RecCount()
   GO BOTTOM
   ? Name, Dept, Salary, Age, Hired, Active
   APPEND FROM c_del DELIMITED
   ? RecCount()
   GO BOTTOM
   ? Name, Dept, Salary, Age, Hired, Active
   APPEND FROM c_del3 DELIMITED WITH BLANK
   GO BOTTOM
   ? RecCount(), Name, Dept, Salary
   APPEND FROM c_del4 DELIMITED WITH TAB
   GO BOTTOM
   ? RecCount(), Name, Dept, Salary
   // sort
   USE emp
   SORT TO s_age ON Age /D, Name FOR Active
   USE s_age
   ? RecCount()
   GO TOP
   DO WHILE .NOT. Eof() .AND. RecNo() <= 6
      ? RecNo(), Age, Name
      SKIP
   ENDDO
   USE emp
   SORT TO s_dept ON Dept, Salary /D
   USE s_dept
   GO TOP
   DO WHILE .NOT. Eof() .AND. RecNo() <= 8
      ? RecNo(), Dept, Salary, Name
      SKIP
   ENDDO
   // total
   USE s_dept
   TOTAL ON Dept TO t_dept FIELDS Salary, Age
   USE t_dept
   ? RecCount()
   GO TOP
   DO WHILE .NOT. Eof()
      ? RecNo(), Dept, Salary, Age
      SKIP
   ENDDO
   USE s_dept
   TOTAL ON Dept TO t_none
   USE t_none
   ? RecCount(), Salary
RETURN
