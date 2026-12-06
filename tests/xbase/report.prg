* REPORT FORM: .frm files made to the dBase III / Clipper layout.  The date line is masked.
PROCEDURE Main()
   USE emp
   ? "== rep1"
   REPORT FORM rep1 TO FILE r.txt NOCONSOLE
   Show()
   ? "== rep1 FOR age > 40 SUMMARY"
   REPORT FORM rep1 TO FILE r.txt NOCONSOLE FOR age > 40 SUMMARY
   Show()
   ? "== rep1 PLAIN NEXT 5 HEADING"
   REPORT FORM rep1 TO FILE r.txt NOCONSOLE PLAIN NEXT 5 HEADING "Heading text"
   Show()
   ? "== rep1 nothing"
   REPORT FORM rep1 TO FILE r.txt NOCONSOLE FOR age > 100
   Show()
   ? "== rep2 groups"
   REPORT FORM rep2 TO FILE r.txt NOCONSOLE
   Show()
   ? "== rep3"
   REPORT FORM rep3 TO FILE r.txt NOCONSOLE WHILE RecNo() < 12
   Show()
   ? "== rep4 no totals"
   REPORT FORM rep4 TO FILE r.txt NOCONSOLE
   Show()
   ? "== console"
   GO 3
   REPORT FORM rep3 NEXT 2 PLAIN
   ? "end"
RETURN

PROCEDURE Show()
   LOCAL c := MemoRead("r.txt")
   c := StrTran(c, DToC(Date()), "<date>")
   ?? c
RETURN
