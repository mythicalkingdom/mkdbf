PROCEDURE Main()
   LOCAL oErr
   ErrorBlock({|e| Break(e)})
   BEGIN SEQUENCE
      Break(NIL)
      x := 1 / 0
   RECOVER USING oErr
      ? ValType(oErr)
   END SEQUENCE
   BEGIN SEQUENCE
      x := 1 / 0
   RECOVER USING oErr
      oErr:description := "changed"
      oErr:tries++
      oErr:tries += 5
      ? oErr:description, oErr:tries
   END SEQUENCE
RETURN
