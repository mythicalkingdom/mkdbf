* SETKEY handlers run when a key comes in through INKEY and are not returned.
PROCEDURE Main()
   LOCAL k, n := 0, old
   old := SetKey(97, {|p, l, v| n++, QOut("a pressed", ValType(p), ValType(l), ValType(v))})
   ? ValType(old), ValType(SetKey(97))
   KEYBOARD "ab"
   k := Inkey()
   ? k, n
   KEYBOARD "aab"
   ? Inkey(), n
   SetKey(97, NIL)
   ? ValType(SetKey(97))
   KEYBOARD "a"
   ? Inkey(), n
RETURN
