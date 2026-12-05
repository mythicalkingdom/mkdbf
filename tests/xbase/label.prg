* LABEL FORM: .lbl files made to the dBase III / Clipper layout.
PROCEDURE Main()
   USE emp
   ? "== lab1"
   LABEL FORM lab1 TO FILE l.txt NOCONSOLE NEXT 5
   ?? MemoRead("l.txt")
   ? "== lab2 (three across, 7 labels)"
   LABEL FORM lab2 TO FILE l.txt NOCONSOLE NEXT 7
   ?? MemoRead("l.txt")
   ? "== console, FOR"
   LABEL FORM lab1 FOR age > 50
   ? "end"
RETURN
