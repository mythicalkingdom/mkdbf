REQUEST DBFCDX
PROCEDURE Main()
   LOCAL t, i, bad, got, ref, out := ""
   rddSetDefault( "DBFCDX" )
   FOR EACH t IN { "N1", "I1", "D1", "C1", "NC" }
      USE num_cdx
      SET ORDER TO TAG ( t )
      got := {}
      dbGoTop()
      DO WHILE ! Eof()
         AAdd( got, RecNo() ); dbSkip()
      ENDDO
      bad := 0
      FOR i := 1 TO Len( got ) STEP 5
         dbGoto( got[i] )
         v := &( OrdKey() )
         dbSeek( v )
         IF ! ( Found() .AND. RecNo() == got[i] .OR. Found() )
            bad++
         ENDIF
      NEXT
      out += t + " " + Str( Len( got ) ) + " records, first rec " + Str( got[1] ) + " last " + Str( ATail( got ) ) + " seek failures " + Str( bad ) + " key " + OrdKey() + hb_eol()
      USE
   NEXT
   MemoWrit( "result.txt", out )
RETURN
