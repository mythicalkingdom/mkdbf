* SWITCH (falls through, EXIT leaves it) and FOR EACH.
PROCEDURE Main()
   LOCAL i, x, n := 0
   FOR i := 1 TO 4
      SWITCH i
      CASE 1
         ? "one"
      CASE 2
         ? "two"
         EXIT
      CASE 3
         ? "three"
      OTHERWISE
         ? "other"
      ENDSWITCH
   NEXT
   SWITCH "b"
   CASE "a"
      ? "A"
   CASE "b"
      ? "B"
   ENDSWITCH
   SWITCH 99
   CASE 1
      ? "never"
   ENDSWITCH
   FOR EACH x IN {10, 20, 30}
      ? x
      IF x == 20
         LOOP
      ENDIF
      n += x
   NEXT
   ? n
   FOR EACH x IN "abc"
      ?? x
   NEXT
   ?
   FOR EACH x IN {1, 2, 3} DESCEND
      ?? x
   NEXT
   ?
   FOR EACH x IN {}
      ? "never"
   NEXT
   FOR EACH x IN {1, 2, 3, 4}
      IF x == 3
         EXIT
      ENDIF
      ?? x
   NEXT
   ? ""
   FOR EACH x IN {{1, 2}, {3, 4}}
      FOR i := 1 TO 2
         ?? x[i]
      NEXT
   NEXT
   ? ""
RETURN
