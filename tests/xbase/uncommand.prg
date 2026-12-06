#command HELLO <x> => ? "hello", <x>
#xtranslate TWICE(<x>) => ((<x>) * 2)
PROCEDURE Main()
   HELLO "a"
   ? TWICE(4)
#uncommand HELLO <x>
#xuntranslate TWICE(<x>)
   BEGIN SEQUENCE
      ErrorBlock({|e| Break(e)})
      ? TWICE(4)
   RECOVER USING e
      ? "gone", e:description
   END SEQUENCE
RETURN
