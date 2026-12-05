* TEXT ... ENDTEXT, FIND (dBase style) and EJECT.
PROCEDURE Main()
   USE emp
   INDEX ON name TO empn
   FIND Mjjg
   ? Found(), RecNo()
   FIND "Ithz 1"
   ? Found(), RecNo()
   FIND Nobody
   ? Found(), Eof()
   TEXT
Line one  with   spaces
  indented line
ENDTEXT
   ? "after"
   EJECT
RETURN
