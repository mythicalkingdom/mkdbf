REQUEST DBFNTX, DBFCDX, DBFNSX
PROCEDURE Main()
   LOCAL i, r, n, t
   FOR EACH r IN { "DBFNTX", "DBFCDX", "DBFNSX" }
      t := "num_" + Lower( SubStr( r, 4 ) )
      ? r, t
      dbCreate( t, { {"N1","N",8,2}, {"I1","N",5,0}, {"D1","D",8,0}, {"C1","C",10,0} }, r )
      USE ( t ) VIA ( r )
      FOR i := 1 TO 400
         n := ( i * 7919 % 2003 ) - 1000 + ( i % 5 ) * 0.25
         dbAppend()
         FIELD->N1 := n
         FIELD->I1 := Int( n )
         FIELD->D1 := SToD( "20000101" ) + ( i * 37 % 4000 )
         FIELD->C1 := "k" + Str( i, 4 )
      NEXT
      INDEX ON FIELD->N1 TAG n1 TO ( t + iif( r == "DBFNTX", "_n1", "" ) )
      INDEX ON FIELD->I1 TAG i1 TO ( t + iif( r == "DBFNTX", "_i1", "" ) )
      INDEX ON FIELD->D1 TAG d1 TO ( t + iif( r == "DBFNTX", "_d1", "" ) )
      INDEX ON FIELD->C1 TAG c1 TO ( t + iif( r == "DBFNTX", "_c1", "" ) )
      INDEX ON Str(FIELD->N1,8,2) + FIELD->C1 TAG nc TO ( t + iif( r == "DBFNTX", "_nc", "" ) )
      USE
   NEXT
RETURN
