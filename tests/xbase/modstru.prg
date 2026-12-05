* MODIFY STRUCTURE driven by KEYBOARD (not Harbour: read by hand).  The editor clears the screen, so the
* results are collected and shown at the end.
PROCEDURE Main()
   LOCAL a, i, c := ""
   USE emp
   DELETE RECORD 2
   COPY TO work
   USE work
   * rename NAME, widen AGE to 5, insert a new field before DEPT
   KEYBOARD "FULLNAME" + Chr(13) + ;
            Chr(24) + Chr(24) + Chr(24) + Chr(4) + Chr(4) + "5" + Chr(13) + ;
            Chr(5) + Chr(5) + Chr(22) + "NOTE" + Chr(13) + Chr(23)
   MODIFY STRUCTURE
   a := DbStruct()
   FOR i := 1 TO Len(a)
      c += a[i][1] + " " + a[i][2] + Str(a[i][3], 4) + Str(a[i][4], 2) + Chr(10)
   NEXT
   c += Str(RecCount()) + " " + LTrim(Str(FCount())) + Chr(10)
   GO 1
   c += FullName + Str(Age) + "[" + Note + "]" + Chr(10)
   GO 2
   c += FullName + Str(Age) + " " + IIF(Deleted(), "deleted", "live") + Chr(10)
   c += IIF(File("work.bak"), "bak made", "no bak") + Chr(10)
   * an invalid name is refused, Esc leaves things as they were
   KEYBOARD "1BAD" + Chr(13) + Chr(23) + Chr(27)
   MODIFY STRUCTURE
   ? c
   ? FieldName(1), FCount()
RETURN
