// memo files in three Harbour formats: memo_ntx (.DBT), memo_cdx (.FPT), memo_nsx (.SMT)
// record n has a memo of the length LENS[n]; its bytes are chr(65 + ((k - 1 + n * 5) % 26)), k = 1, 2, ...
REQUEST DBFNTX, DBFCDX, DBFNSX
PROCEDURE Main()
   LOCAL aLens := { 0, 5, 100, 511, 512, 513, 2000, 70000, 63, 64, 65 }
   LOCAL r, t, n, k, s
   FOR EACH r IN { "DBFNTX", "DBFCDX", "DBFNSX" }
      t := "memo_" + Lower( SubStr( r, 4 ) )
      dbCreate( t, { { "ID", "N", 4, 0 }, { "TXT", "M", 10, 0 }, { "NAME", "C", 10, 0 } }, r )
      USE ( t ) VIA ( r )
      FOR n := 1 TO Len( aLens )
         dbAppend()
         FIELD->ID := n
         FIELD->NAME := "rec" + Str( n, 2 )
         s := ""
         FOR k := 1 TO aLens[ n ]
            s += Chr( 65 + ( ( k - 1 + n * 5 ) % 26 ) )
         NEXT
         IF aLens[ n ] > 0
            FIELD->TXT := s
         ENDIF
      NEXT
      USE
   NEXT
RETURN
