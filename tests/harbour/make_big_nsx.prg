REQUEST DBFNSX
PROCEDURE Main()
   LOCAL i, j, k, seed := 4711, n := 6000, s
   rddSetDefault( "DBFNSX" )
   dbCreate( "bigsx", { {"A1","C",30,0}, {"B1","C",12,0}, {"N1","N",9,3} }, "DBFNSX" )
   USE bigsx
   FOR i := 1 TO n
      seed := ( seed * 1103515245 + 12345 ) % 2147483648
      k := 1 + Int( seed / 256 ) % 40
      s := ""
      FOR j := 1 TO k
         seed := ( seed * 1103515245 + 12345 ) % 2147483648
         IF Int( seed / 256 ) % 7 == 0
            s += Replicate( Chr( 65 + Int( seed / 4096 ) % 3 ), 1 + Int( seed / 65536 ) % 9 )
         ELSEIF Int( seed / 256 ) % 11 == 0 .AND. j < k .AND. ! ( Chr( 255 ) $ Right( s, 3 ) )   // Harbour 3.0 writes wrong RLE for close FF bytes
            s += Chr( 255 )
         ELSE
            s += Chr( 65 + Int( seed / 4096 ) % 6 )
         ENDIF
      NEXT
      s := RTrim( PadR( s, 30 ) )
      IF Right( s, 1 ) == Chr( 255 )
         s := Left( s, Len( s ) - 1 ) + "Z"   // Harbour 3.0 loses an FF byte that ends the key text
      ENDIF
      dbAppend()
      FIELD->A1 := PadR( s, 30 )
      FIELD->B1 := "ROW" + Str( i % 50, 3 )
      FIELD->N1 := ( Int( seed / 256 ) % 20001 - 10000 ) / 8
   NEXT
   INDEX ON FIELD->A1 TAG a1 TO bigsx
   INDEX ON FIELD->B1 TAG b1 TO bigsx
   INDEX ON FIELD->N1 TAG n1 TO bigsx
   INDEX ON FIELD->B1 + FIELD->A1 TAG ba TO bigsx
   USE
RETURN
