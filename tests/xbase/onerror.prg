PROCEDURE Main()
   ON ERROR DO Handler WITH Error(), Message(), Program(), LineNo()
   ? "start"
   x := 1 / 0
   ? "after zero divide"
   ? nosuch + 1
   y := Left(5)
   ? "done"
   ON ERROR
   RETURN
PROCEDURE Handler(c, m, p, l)
   ? "handled:", c, m, p, l
RETURN
