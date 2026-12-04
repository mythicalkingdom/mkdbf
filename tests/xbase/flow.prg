PROCEDURE Main()
   PRIVATE total, i, s
   total := 0
   FOR i := 1 TO 10
      IF i % 2 = 0
         LOOP
      ENDIF
      total += i
      IF i > 7
         EXIT
      ENDIF
   NEXT
   ? "total", total, i
   FOR i := 10 TO 1 STEP -3
      ?? i
   NEXT
   ?
   i := 0
   DO WHILE i < 5
      i++
      IF i = 2
         LOOP
      ELSEIF i = 4
         EXIT
      ELSE
         ? "while", i
      ENDIF
   ENDDO
   x := 3
   DO CASE
   CASE x = 1
      ? "one"
   CASE x = 3
      ? "three"
   CASE x = 3
      ? "three again"
   OTHERWISE
      ? "other"
   ENDCASE
   DO CASE
   CASE x = 9
      ? "nine"
   OTHERWISE
      ? "otherwise"
   ENDCASE
   ? Fact(5), Fact(10)
   ? Fib(15)
   a := "hello"
   Show(a, 2, NIL)
   ? "after", a
   v := Priv()
   ? "v", v, Type("localx")
   xy := "val"
   m := "x" + "y"
   ? &m. + "z"
   cmd := "2*21"
   ? &cmd
   s := ""
   FOR i := 1 TO 3
      s := s + Str(i, 1) + ","
   NEXT
   ? s
   ? Inner(7)
   STORE 5 TO p1, p2
   ? p1 + p2
   n := 0
   DO WHILE .T.
      n++
      IF n >= 3
         EXIT
      ENDIF
   ENDDO
   ? n
   FOR i := 1 TO 3
      FOR j := 1 TO 3
         IF j = 2
            LOOP
         ENDIF
         ?? i * 10 + j
      NEXT
   NEXT
   ?
   ? IIf(n > 2, "big", "small"), IIf(n > 5, "big", "small")
RETURN

FUNCTION Fact(n)
   IF n <= 1
      RETURN 1
   ENDIF
RETURN n * Fact(n - 1)

FUNCTION Fib(n)
   IF n < 2
      RETURN n
   ENDIF
RETURN Fib(n - 1) + Fib(n - 2)

PROCEDURE Show(a, b, c)
   ? "show", a, b, ValType(c), PCount()
   a := "changed"
RETURN

FUNCTION Priv()
   PRIVATE localx
   localx := 42
RETURN Inner(1) + localx

FUNCTION Inner(k)
RETURN k * 2
