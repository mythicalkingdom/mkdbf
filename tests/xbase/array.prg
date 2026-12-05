PROCEDURE Main()
   LOCAL a := { 3, 1, 2 }, b, c, i, s, bl, x, y, d, m[2,3], n
   ? Len(a), a[1], a[3], ValType(a), Empty(a), Empty({})
   AAdd(a, 10)
   ? Len(a), ATail(a)
   a[2] := 99
   a[1] += 5
   a[3]++
   ? a[1], a[2], a[3], a[4]
   b := a
   b[1] := -1
   ? a[1]
   c := AClone(a)
   c[1] := 777
   ? a[1], c[1]
   ASort(c)
   FOR i := 1 TO Len(c)
      ?? c[i], ""
   NEXT
   ?
   ASort(c, , , {|x, y| x > y })
   FOR i := 1 TO Len(c)
      ?? c[i], ""
   NEXT
   ?
   b := { {"a", 1}, {"b", 2}, {"c", 3} }
   ? b[2][1], b[2, 2], Len(b), Len(b[3])
   b[3][2] := 30
   b[1, 2] := 10
   ? b[1][2], b[3, 2]
   ? AScan(b, {|x| x[1] == "b" }), AScan({5, 6, 7}, 6), AScan({"x", "y"}, "z")
   s := 0
   AEval({1, 2, 3, 4}, {|x| s += x })
   ? s
   AEval({"p", "q"}, {|x, n| QOut(n, x) })
   c := Array(3)
   ? Len(c), c[1] == NIL, ValType(c[2])
   c := Array(2, 3)
   ? Len(c), Len(c[1]), c[2][3] == NIL
   ASize(a, 2)
   ? Len(a)
   ASize(a, 5)
   ? Len(a), a[5] == NIL
   AIns(a, 1)
   ? a[1] == NIL, a[2]
   ADel(a, 1)
   ? a[1], Len(a)
   AFill(a, 0)
   ? a[1], a[5]
   bl := {|x, y| x * y + 1 }
   ? ValType(bl), Eval(bl, 3, 4), Eval({|| "hi" })
   x := 5
   Incr(@x)
   ? x
   Swap(@x, @y)
   ? x, y
   Fill(a)
   ? a[1], a[2]
   d := Make()
   ? Len(d), d[2]

   m[1, 1] := 4
   ? Len(m), Len(m[1]), m[1][1]
   n := { "z", "x", "y" }
   ASort(n)
   ? n[1], n[2], n[3]
   ? Len({1, 2, 3}), {1, 2, 3}[2]
RETURN

PROCEDURE Incr(n)
   n++
RETURN

PROCEDURE Swap(p, q)
   LOCAL t := p
   p := 100
   q := t
RETURN

PROCEDURE Fill(arr)
   arr[1] := "filled"
   arr := {}
   AAdd(arr, 1)
RETURN

FUNCTION Make()
RETURN { 1, 2, 3 }
