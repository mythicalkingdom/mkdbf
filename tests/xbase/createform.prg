* CREATE REPORT / CREATE LABEL (not in Harbour: its output is checked by running Harbour's REPORT FORM and
* LABEL FORM on the files made here).  The date line is masked.
PROCEDURE Main()
   CREATE REPORT cr1 FROM emp HEADING "Staff list" TOTAL salary
   USE emp
   CREATE LABEL cl1
   ? Len(MemoRead("cr1.frm")), Len(MemoRead("cl1.lbl"))
   REPORT FORM cr1 TO FILE r.txt NOCONSOLE NEXT 12
   Show()
   GO TOP
   LABEL FORM cl1 TO FILE r.txt NOCONSOLE NEXT 3
   Show()
RETURN

PROCEDURE Show()
   ?? StrTran(MemoRead("r.txt"), DToC(Date()), "<date>")
RETURN
