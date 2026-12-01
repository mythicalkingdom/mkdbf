REQUEST DBFNSX
PROCEDURE Main( cTable, cOut )
   LOCAL t, out := "", i, v, bad
   rddSetDefault( "DBFNSX" )
   USE ( cTable )
   FOR t := 1 TO OrdCount()
      dbSetOrder( t )
      out += OrdName() + ":"
      dbGoTop()
      DO WHILE ! Eof()
         out += Str( RecNo(), 5 ); dbSkip()
      ENDDO
      bad := 0
      dbGoTop()
      DO WHILE ! Eof()
         v := &( OrdKey() )
         i := RecNo()
         dbSeek( v )
         IF ! Found() .OR. ( OrdKeyVal() != v )
            bad++
         ENDIF
         dbGoto( i )
         dbSkip( 17 )
      ENDDO
      out += hb_eol() + "seek failures " + Str( bad ) + hb_eol()
   NEXT
   MemoWrit( cOut, out )
RETURN
