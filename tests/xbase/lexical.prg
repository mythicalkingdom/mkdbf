* LOCAL is seen only by the procedure that declares it (and by its code blocks), PRIVATE by the whole call chain.
MEMVAR pv
PROCEDURE Main()
   LOCAL x := "main local", tot := 0
   PRIVATE pv := "private"
   Show()
   ? Type("x"), Type("pv")
   Each({1, 2, 3}, {|e| tot += e})
   ? tot
   ? Fact(5)
   ? Depth(3)
   x := Mk()
   ? Eval(x), Eval(x)
RETURN

PROCEDURE Show()
   LOCAL x := "show local"
   ? x, Type("tot"), pv
   Deeper()
RETURN

PROCEDURE Deeper()
   ? Type("x"), pv
RETURN

PROCEDURE Each(a, b)
   LOCAL i
   FOR i := 1 TO Len(a)
      Eval(b, a[i])
   NEXT
   ? Type("tot")
RETURN

FUNCTION Fact(n)
   LOCAL r := 1
   IF n > 1
      r := n * Fact(n - 1)
   ENDIF
RETURN r

FUNCTION Depth(n)
   LOCAL tag := "d" + Str(n, 1)
   IF n > 0
      Depth(n - 1)
   ENDIF
   ? tag
RETURN n

FUNCTION Mk()
   LOCAL n := 0
RETURN {|| ++n}
