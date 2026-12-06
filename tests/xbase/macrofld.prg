PROCEDURE Main()
   LOCAL cFld := "name", cAl := "tmpmf", o
   USE emp
   COPY TO tmpmf
   USE tmpmf
   tmpmf->&cFld := "ZZZ"
   ? tmpmf->name
   &cAl->&cFld := "YYY"
   ? name
   FIELD->&cFld := "XXX"
   ? name
   &cAl->name := "WWW"
   ? name
   tmpmf->name := "plain"
   ? name
   USE
   FErase("tmpmf.dbf")
RETURN
