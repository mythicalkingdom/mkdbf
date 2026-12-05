PROCEDURE Main()
   LOCAL i, r
   BEGIN SEQUENCE
      ? "a"
      Thrower(1)
      ? "not reached"
   RECOVER
      ? "recovered"
   END SEQUENCE
   BEGIN SEQUENCE
      ? "b"
      BREAK "boom"
      ? "no"
   RECOVER USING r
      ? "got", r
   END SEQUENCE
   BEGIN SEQUENCE
      ? "no break"
   RECOVER
      ? "never"
   END SEQUENCE
   FOR i := 1 TO 5
      BEGIN SEQUENCE
         IF i == 2
            BREAK
         ENDIF
         ? "iter", i
      RECOVER
         ? "recovered at", i
      END SEQUENCE
   NEXT
   BEGIN SEQUENCE
      BEGIN SEQUENCE
         BREAK 7
      RECOVER USING r
         ? "inner", r
         BREAK r + 1
      END SEQUENCE
      ? "no"
   RECOVER USING r
      ? "outer", r
   END SEQUENCE
   BEGIN SEQUENCE
      ? "no recover clause"
      BREAK
   END SEQUENCE
   ? "end"
RETURN

PROCEDURE Thrower(n)
   ? "throwing", n
   Deeper(n + 1)
RETURN

PROCEDURE Deeper(n)
   BREAK n
RETURN
