* DO ... WITH passes plain variables by reference; (x) and @ as in calls.
PROCEDURE Main()
   LOCAL x := 1, y := 1, z := 1, a := {1}
   DO Chg WITH x, (y), a
   ? x, y, a[1]
   Chg(@z, 1, a)
   ? z
   Chg(z, 1, a)
   ? z
   PRIVATE p := "a"
   DO Priv
   ? p, Type("q")
   ? Lexi()
RETURN
PROCEDURE Chg(n, m, arr)
   n := n + 10
   arr[1] := 99
RETURN
PROCEDURE Priv
   p := "b"
   PRIVATE q := 1
RETURN
FUNCTION Lexi()
   LOCAL v := "outer"
   Inner()
RETURN v
PROCEDURE Inner()
   LOCAL v := "inner"
   MEMVAR w
RETURN
