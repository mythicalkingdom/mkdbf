* SAVE TO / RESTORE FROM (.mem files), MEMOREAD, MEMOWRIT.
MEMVAR a, n, d, l, p1, e, q2
PROCEDURE Main()
   PUBLIC a := "abc", n := 12.5, d := CToD("01/02/2020"), l := .T., e := ""
   PRIVATE p1 := "pv", q2 := 42
   ? MemoWrit("m.txt", "hello" + Chr(13) + Chr(10) + "x"), Len(MemoRead("m.txt")), FErase("m.txt")
   ? MemoRead("nothere.txt") == ""
   SAVE TO sv ALL
   SAVE TO sv2 ALL LIKE p*
   SAVE TO sv3 ALL EXCEPT p*
   RELEASE ALL
   RESTORE FROM sv2
   ? p1, Type("a")
   RESTORE FROM sv ADDITIVE
   ? a, n, d, l, p1, q2
   RELEASE ALL
   RESTORE FROM sv3
   ? a, n, d, l, Type("p1"), Type("q2"), "[" + e + "]"
   n := n * 2
   ? n, Str(n, 8, 2)
RETURN
