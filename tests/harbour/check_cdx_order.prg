REQUEST DBFCDX
PROCEDURE Main( cTable, cOut )
   LOCAL out := "", n, prev, v, bad, order, cnt, i, seekbad
   rddSetDefault( "DBFCDX" )
   USE ( cTable )
   FOR order := 1 TO OrdCount()
      dbSetOrder( order )
      cnt := 0; bad := 0; prev := NIL; seekbad := 0
      dbGoTop()
      DO WHILE ! Eof()
         v := &( OrdKey() )
         cnt++
         IF prev != NIL .AND. v < prev
            bad++
         ENDIF
         prev := v
         IF cnt % 7 == 0
            i := RecNo()
            dbSeek( v )
            IF ! Found()
               seekbad++
            ENDIF
            dbGoto( i )
         ENDIF
         dbSkip()
      ENDDO
      out += OrdName() + ": " + Str( cnt ) + " keys, out of order " + Str( bad ) + ", seek failures " + Str( seekbad ) + hb_eol()
   NEXT
   MemoWrit( cOut, out )
RETURN
