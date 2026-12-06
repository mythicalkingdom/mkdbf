#include "set.ch"
PROCEDURE Main()
   LOCAL i, v
   FOR i := 1 TO 47
      v := Set(i)
      ? i, ValType(v), IIF(ValType(v) == "L", IIF(v, ".T.", ".F."), IIF(ValType(v) == "C", '"' + v + '"', hb_ValToStr(v)))
   NEXT
   ? Set(_SET_EXACT, .T.), Set(_SET_EXACT), Set(_SET_DECIMALS, 4), Set(_SET_DECIMALS), 1/3
   ? Set(_SET_DATEFORMAT, "yyyy-mm-dd"), Set(_SET_DATEFORMAT), Date() > CToD("2000-01-01")
   ? Set(_SET_DATEFORMAT, "dd/mm/yy"), Set(_SET_FIXED), Set(_SET_EPOCH), Set(_SET_DELETED)
   ? Set(_SET_CANCEL, .F.), Set(_SET_CANCEL), Set(_SET_PATH, "a;b"), Set(_SET_PATH)
   ? Set(_SET_BELL, .T.), Set(_SET_BELL), Set(9999), Set(_SET_TYPEAHEAD, 100), Set(_SET_TYPEAHEAD)
   ? Set(_SET_EXACT, "x"), Set(_SET_EXACT)
RETURN
