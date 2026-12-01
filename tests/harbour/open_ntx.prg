REQUEST DBFNTX
PROCEDURE Main()
   LOCAL a, i, hdr, bad, n, v, out := ""
   rddSetDefault( "DBFNTX" )
   FOR EACH a IN { { "c1", "FIELD->C1" }, { "n1", "FIELD->N1" }, { "i1", "FIELD->I1" }, { "d1", "FIELD->D1" }, { "nc", "Str(FIELD->N1,8,2)+FIELD->C1" } }
      // reference order made by Harbour itself
      USE num_ntx
      INDEX ON &( a[2] ) TO ( "ref_" + a[1] )
      ref := {}
      DO WHILE ! Eof()
         AAdd( ref, RecNo() ); dbSkip()
      ENDDO
      USE
      USE num_ntx
      SET INDEX TO ( "w_" + a[1] )
      got := {}
      dbGoTop()
      DO WHILE ! Eof()
         AAdd( got, RecNo() ); dbSkip()
      ENDDO
      // seeks through our index
      bad := 0
      FOR i := 1 TO Len( got ) STEP 7
         dbGoto( got[i] )
         v := &( a[2] )
         dbSeek( v )
         IF Found() .AND. &( a[2] ) == v
         ELSE
            bad++
         ENDIF
      NEXT
      out += a[1] + " ours:" + Str(Len(got)) + " same as Harbour: " + iif( same( got, ref ), "YES", "NO" ) + " seek failures: " + Str(bad) + hb_eol()
      ? a[1], "ours:", Len( got ), "same order as Harbour's:", iif( same( got, ref ), "YES", "NO" ), "seek failures:", bad
      USE
   NEXT
   MemoWrit( "result.txt", out )
RETURN

FUNCTION same( x, y )
   LOCAL i
   IF Len( x ) != Len( y )
      RETURN .F.
   ENDIF
   FOR i := 1 TO Len( x )
      IF x[i] != y[i]
         RETURN .F.
      ENDIF
   NEXT
RETURN .T.
