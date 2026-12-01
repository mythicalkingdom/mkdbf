// read_memo table rdd mode out.txt
//   mode "h": the Harbour tables whose memos MKDBF rewrote (record i: 3 * L(i) / 2 + 1 bytes, rule i + 20)
//   mode "a": tmemo_a made by MKDBF (record 3 empty, record 7 600 bytes, the others as made)
// The bytes of memo n are chr(65 + ((k - 1 + n * 5) % 26)).
REQUEST DBFNTX, DBFCDX, DBFNSX
PROCEDURE Main( cTable, cRdd, cMode, cOut )
   LOCAL aLens := { 0, 5, 100, 511, 512, 513, 2000, 70000, 63, 64, 65 }
   LOCAL out := "", i, n, want, got, k, bad, nbad := 0, len
   rddSetDefault( cRdd )
   USE ( cTable )
   FOR i := 1 TO Len( aLens )
      dbGoto( i )
      got := FIELD->TXT
      IF cMode == "h"
         len := 3 * aLens[ i ] / 2 + 1
         len := Int( len )
         n := i + 20
      ELSE
         len := aLens[ i ]
         n := i
         IF i == 3
            len := 0
         ELSEIF i == 7
            len := 600
         ENDIF
      ENDIF
      want := ""
      FOR k := 1 TO len
         want += Chr( 65 + ( ( k - 1 + n * 5 ) % 26 ) )
      NEXT
      bad := ( Len( got ) != Len( want ) ) .OR. ( ! ( got == want ) )
      IF bad
         nbad++
         out += "record " + Str( i ) + ": Harbour read " + Str( Len( got ) ) + " bytes, expected " + Str( Len( want ) ) + hb_eol()
      ENDIF
   NEXT
   out += cTable + ": " + Str( Len( aLens ) ) + " memos, " + Str( nbad ) + " wrong" + hb_eol()
   USE
   MemoWrit( cOut, out )
RETURN
