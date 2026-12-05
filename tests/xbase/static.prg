* STATIC variables: file level and inside a procedure; they keep their value between calls.
STATIC nFile := 10
STATIC cName := "file"

PROCEDURE Main()
   LOCAL i
   ? nFile, cName
   FOR i := 1 TO 3
      Counter()
   NEXT
   Bump()
   Bump()
   ? nFile
   ? Total(5), Total(7), Total(1)
   Other()
RETURN

STATIC PROCEDURE Counter()
   STATIC n := 0, a := {}
   n++
   AAdd(a, n)
   ? "counter", n, Len(a)
RETURN

STATIC PROCEDURE Bump()
   nFile += 5
RETURN

FUNCTION Total(x)
   STATIC t := 100
   t += x
RETURN t

PROCEDURE Other()
   STATIC n := "other"
   ? n, cName
   n := "changed"
   Again()
RETURN

PROCEDURE Again()
   STATIC n := 99
   ? n
   Other2()
RETURN

PROCEDURE Other2()
   ? "n is", Type("n")
RETURN
