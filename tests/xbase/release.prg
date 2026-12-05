PROCEDURE Main()
   PRIVATE aa := 1, ab := 2, bb := 3, cc := 4
   PUBLIC pz := "p"
   ? Type("aa"), Type("bb"), Type("pz")
   RELEASE aa
   ? Type("aa"), Type("ab")
   RELEASE ALL LIKE b*
   ? Type("ab"), Type("bb"), Type("cc")
   Sub()
   ? Type("cc")
   RELEASE ALL EXCEPT c*
   ? Type("cc"), Type("pz")
   RELEASE ALL
   ? Type("cc"), Type("pz")
RETURN

PROCEDURE Sub()
   PRIVATE cc := 40
   ? cc
   RELEASE cc
   ? Type("cc")
RETURN
