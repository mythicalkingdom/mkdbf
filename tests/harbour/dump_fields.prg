// dump_fields table out.txt
// every record as one line: the number, then the fields (memo and _NullFlags left out) as text,
// separated by |.  N, I, Y as numbers, D as YYYY-MM-DD, T as YYYY-MM-DD HH:MM:SS.mmm, L as T or F.
// This is what DataBase.GetFieldText gives for the same fields (tests/testdbf.pas compares them).
REQUEST DBFCDX
PROCEDURE Main( cTable, cOut )
   LOCAL out := "", n, i, v, s, a, t
   rddSetDefault( "DBFCDX" )
   USE ( cTable )
   a := dbStruct()
   FOR n := 1 TO LastRec()
      dbGoto( n )
      s := LTrim( Str( n ) )
      FOR i := 1 TO Len( a )
         IF a[ i ][ 2 ] $ "M0GP"
            LOOP
         ENDIF
         v := FieldGet( i )
         DO CASE
         CASE a[ i ][ 2 ] $ "CVQ"
            s += "|" + RTrim( v )
         CASE a[ i ][ 2 ] == "I"
            s += "|" + AllTrim( Str( v, 14, 0 ) )
         CASE a[ i ][ 2 ] == "N" .OR. a[ i ][ 2 ] == "F"
            s += "|" + AllTrim( Str( v, a[ i ][ 3 ] + 2, a[ i ][ 4 ] ) )
         CASE a[ i ][ 2 ] == "Y"
            s += "|" + AllTrim( Str( v, 22, 4 ) )
         CASE a[ i ][ 2 ] == "B" .OR. a[ i ][ 2 ] == "O"
            s += "|" + AllTrim( Str( v, 22, 10 ) )
         CASE a[ i ][ 2 ] == "D"
            s += "|" + iif( Empty( v ), "", SubStr( DToS( v ), 1, 4 ) + "-" + SubStr( DToS( v ), 5, 2 ) + "-" + SubStr( DToS( v ), 7, 2 ) )
         CASE a[ i ][ 2 ] == "T" .OR. a[ i ][ 2 ] == "@"
            t := hb_TToS( v )
            s += "|" + iif( Empty( v ), "", SubStr( t, 1, 4 ) + "-" + SubStr( t, 5, 2 ) + "-" + SubStr( t, 7, 2 ) + " " + SubStr( t, 9, 2 ) + ":" + SubStr( t, 11, 2 ) + ":" + SubStr( t, 13, 2 ) + "." + SubStr( t, 15, 3 ) )
         CASE a[ i ][ 2 ] == "L"
            s += "|" + iif( v, "T", "F" )
         OTHERWISE
            s += "|?"
         ENDCASE
      NEXT
      out += s + hb_eol()
   NEXT
   USE
   MemoWrit( cOut, out )
RETURN
