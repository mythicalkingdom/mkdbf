* MLCount, MemoLine: word wrapping.
PROCEDURE Main()
   LOCAL t := "The quick brown fox jumps over the lazy dog and keeps running far away", i, u
   ? MLCount(t, 20), MLCount(t, 10), MLCount(t, 79), MLCount("", 10), MLCount("a" + Chr(13) + Chr(10) + "b", 10)
   FOR i := 1 TO MLCount(t, 20)
      ? "[" + MemoLine(t, 20, i) + "]"
   NEXT
   ? "[" + MemoLine(t, 20, 9) + "]"
   u := "Supercalifragilisticexpialidocious word"
   FOR i := 1 TO MLCount(u, 12)
      ? "[" + MemoLine(u, 12, i) + "]"
   NEXT
   ? MLCount(t, 20, 4, .F.), "[" + MemoLine(t, 20, 2, 4, .F.) + "]"
   u := "line one" + Chr(13) + Chr(10) + Chr(13) + Chr(10) + "after blank" + Chr(9) + "tab"
   FOR i := 1 TO MLCount(u, 30)
      ? "[" + StrTran(MemoLine(u, 30, i), Chr(13), "~") + "]"
   NEXT
RETURN
