PROCEDURE Main()
   LOCAL o := Error():New()
   o:description := "mine"
   ? ValType(o), o:description
RETURN
