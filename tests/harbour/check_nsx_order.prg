REQUEST DBFNSX
PROCEDURE Main( cTable, cIndex, cOut )
   LOCAL out := "", prev, v, bad := 0, cnt := 0, seekbad := 0, i
   rddSetDefault( "DBFNSX" )
   USE ( cTable )
   SET INDEX TO ( cIndex )
   prev := NIL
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
   out += OrdKey() + ": " + Str( cnt ) + " keys, out of order " + Str( bad ) + ", seek failures " + Str( seekbad ) + hb_eol()
   MemoWrit( cOut, out )
RETURN
