PROCEDURE Main()
   Names()
   Strings()
   Edge()
RETURN

PROCEDURE Names()
   LOCAL cLoc := "x", nLoc := 7
   PRIVATE cName := "nVal", nVal := 5, cExpr := "nVal * 2 + 1", cB := "Val"
   PRIVATE nVal2 := 9, cFn := "Upper", cAlias := "emp", cFld := "name"
   ? "== names and expressions"
   ? &cName
   ? &cExpr
   ? &("nVal + 10")
   ? &("n" + cB)
   ? &cFn("abc")
   ? &(cFn)("abc")
   ? &cName. + 1
   ? &cName.2
   ? &cName.2 + 1
   &cName := 42
   ? nVal
   &("nVal") := 43
   ? nVal
   &cName += 1
   ? nVal
   n&cB := 77
   ? nVal
   ? Type("&cName"), Type("nVal"), Type("cLoc"), Type("nLoc")
   ? ValType(&cExpr)
   bBlk := {|| &cExpr}
   ? Eval(bBlk)
   ? "== fields"
   USE emp
   ? &cFld
   ? &cAlias->&cFld
   ? emp->&cFld
   ? FIELD->&cFld
   cF2 := "emp->name"
   ? &cF2
   ? &cF2.
   ? &("emp->age") + 1
   cK := "AGE > 50"
   COUNT FOR &cK TO nC
   ? nC
   cK2 := "ag"
   COUNT FOR &cK2.e > 50 TO nC
   ? nC
   USE
RETURN

PROCEDURE Strings()
   PRIVATE cB := "Val", nn := 3, cN := "nn"
   ? "== text in strings"
   ? "R&D"
   ? "x&cB"
   ? "x&cB.y"
   ? "x&cB. y"
   ? "A & B"
   ? "&cB"
   ? "&cB.&cB."
   ? "&cN"
   ? "two&&"
   ? "&nope."
   ? 'q&cB.'
   a := "&cB." + "z"
   ? a
   ? &("'&cB.'")
   x := "&cB"
   ? x
RETURN

PROCEDURE Edge()
   LOCAL cLoc := "nVal", nL := 1
   PRIVATE nVal := 6, aArr := {10, 20, 30}
   ErrorBlock({|e| Break(e)})
   ? "== edges"
   ? &cLoc
   ? &("aArr[2]")
   ? &("Len(aArr)")
   ? &("{1, 2}")[2]
   BEGIN SEQUENCE
      ? &("nL")
   RECOVER USING oErr
      ? "error:", oErr:description, oErr:operation
   END SEQUENCE
   BEGIN SEQUENCE
      ? &("nVal +")
   RECOVER USING oErr
      ? "error:", oErr:description
   END SEQUENCE
   BEGIN SEQUENCE
      cNum := 5
      ? &cNum
   RECOVER USING oErr
      ? "error:", oErr:description
   END SEQUENCE
RETURN
