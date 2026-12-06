PROCEDURE Main()
   Enum1()
   Enum2()
   Enum3()
   ErrObj()
   GenCodes()
RETURN

PROCEDURE Enum1()
   LOCAL a := {10, 20, 30}, c, s := "abc", h
   FOR EACH c IN a
      ? c, c:__enumIndex(), c:__enumValue(), ValType(c:__enumBase())
   NEXT
   FOR EACH c IN s DESCEND
      ? c, c:__enumIndex(), c:__enumBase()
   NEXT
   FOR EACH c IN a
      c := c * 2
   NEXT
   ? a[1], a[2], a[3]
   oErr := ErrorNew()
   ? ValType(oErr), oErr:ClassName()
   oErr:description := "mine"
   oErr:genCode := 5
   ? oErr:description, oErr:genCode, oErr:severity, oErr:canDefault, oErr:canRetry, oErr:canSubstitute
   ErrorBlock({|e| Break(e)})
   BEGIN SEQUENCE
      Eval(ErrorBlock(), oErr)
   RECOVER USING e2
      ? "recovered", e2:description
   END SEQUENCE
   ? Eval({|x| x + 1}, 4)
   ? Eval({|x, y| x + y}, 4, 5)
RETURN

PROCEDURE Enum2()
   LOCAL a := {1, 2, 3}, b := {"x", "y", "z"}, x, y, s := "abc", c, n := {{1, 2}, {3, 4}}, r, q
   FOR EACH x, y IN a, b
      ? x, y, x:__enumIndex(), y:__enumIndex()
   NEXT
   FOR EACH c IN s
      c := Upper(c)
   NEXT
   ? s
   FOR EACH r IN n
      FOR EACH q IN r
         ? r:__enumIndex(), q:__enumIndex(), q
      NEXT
   NEXT
   FOR EACH x IN a
      IF x == 2
         EXIT
      ENDIF
   NEXT
   ? x
   FOR EACH x IN a
      IF x == 2
         LOOP
      ENDIF
      x := x + 100
   NEXT
   ? a[1], a[2], a[3]
   FOR EACH x IN {}
      ? "never"
   NEXT
   ? Sub(a)
RETURN

FUNCTION Sub(arr)
   LOCAL e, t := 0
   FOR EACH e IN arr
      t += e
   NEXT
RETURN t

PROCEDURE Enum3()
   LOCAL a := {1, 2, 3}, b := {"x", "y"}, x, y, z := 5
   FOR EACH x IN a
   NEXT
   ? x
   FOR EACH x, y IN a, b
      ? x, y
   NEXT
   ? x, y
   FOR EACH x IN a
      x:__enumIndex()
      ? z
   NEXT
   FOR EACH z IN a DESCEND
      ? z
   NEXT
   ? z
RETURN

PROCEDURE ErrObj()
   LOCAL o := ErrorNew()
   ? ValType(o), o:ClassName()
   ? ValType(o:args), ValType(o:cargo), "[" + o:description + "]", "[" + o:filename + "]", o:genCode, "[" + o:operation + "]"
   ? o:osCode, o:severity, o:subCode, "[" + o:subSystem + "]", o:tries, o:canDefault, o:canRetry, o:canSubstitute
   o:description := "mine"
   ? o:description
   o:operation := "op"
   o:cargo := {1}
   ? o:operation, Len(o:cargo)
   o:genCode := 5
   ? o:description
   o:subSystem := "XB"
   o:subCode := 77
   o:severity := 2
   o:canDefault := .T.
   ? o:subSystem, o:subCode, o:severity, o:canDefault
RETURN

PROCEDURE GenCodes()
   LOCAL o := ErrorNew(), i
   FOR i := 0 TO 45
      o:genCode := i
      ? i, "[" + o:description + "]"
   NEXT
RETURN
