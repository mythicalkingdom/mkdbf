* ErrorBlock, BREAK() and the error object given to RECOVER USING.
PROCEDURE Main()
   LOCAL oErr, x, b
   b := ErrorBlock({|e| Break(e)})
   ? ValType(b)
   BEGIN SEQUENCE
      x := 1 / 0
   RECOVER USING oErr
      ? "caught", oErr:description, oErr:operation, oErr:genCode, oErr:subCode, ValType(oErr)
   END SEQUENCE
   BEGIN SEQUENCE
      x := undefinedvar + 1
   RECOVER USING oErr
      ? oErr:description, oErr:operation, oErr:severity
   END SEQUENCE
   BEGIN SEQUENCE
      USE nofile
   RECOVER USING oErr
      ? oErr:description, oErr:filename, oErr:osCode, oErr:canDefault
   END SEQUENCE
   BEGIN SEQUENCE
      Break("plain")
   RECOVER USING oErr
      ? oErr
   END SEQUENCE
   BEGIN SEQUENCE
      Inner()
      ? "not reached"
   RECOVER USING oErr
      ? "from inner:", oErr:description, oErr:operation
   END SEQUENCE
   ErrorBlock({|e| Break("replaced")})
   BEGIN SEQUENCE
      x := 5 / 0
   RECOVER USING oErr
      ? oErr
   END SEQUENCE
RETURN

PROCEDURE Inner()
   LOCAL n := 0
   n := 10 / n
RETURN
