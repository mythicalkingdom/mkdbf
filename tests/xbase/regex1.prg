PROCEDURE Main()
   LOCAL a, i, j
   Sh("regex1", hb_regex("(\d+)-(\d+)", "tel 12-34 x"))
   Sh("regex2", hb_regex("z", "abc"))
   Sh("regex3", hb_regex("B(.)", "abcb", .F.))
   Sh("atx1", hb_regexAtX("b+", "abbbc"))
   Sh("atx2", hb_regexAtX("(b)(c)", "abbbc"))
   Sh("split", hb_regexSplit(",", "a,b,,c"))
   Sh("all", hb_regexAll("(\d)(x)?", "a1b22c3x"))
   Sh("all2", hb_regexAll("\d", "a1b22c", .F., .F., 2))
   ? hb_regexMatch("^a.c$", "abc"), hb_regexMatch("^a.c$", "abcd"), hb_regexMatch("a.c", "abcd"), hb_regexMatch("a.c", "abcd", .T.)
   ? hb_regexLike("a.c", "abcd"), hb_regexHas("b", "abc"), hb_regexHas("^b", "a" + Chr(10) + "b"), hb_regexHas("^b", "a" + Chr(10) + "b", .T., .T.)
   ? hb_regexMatch("A", "a"), hb_regexMatch("A", "a", .F.)
RETURN
PROCEDURE Sh(c, a)
   LOCAL i, s := ""
   IF ValType(a) == "A"
      FOR i := 1 TO Len(a)
         IF ValType(a[i]) == "A"
            s += "{" + ShA(a[i]) + "}"
         ELSE
            s += "[" + hb_ValToStr(a[i]) + "]"
         ENDIF
      NEXT
      ? c, Len(a), s
   ELSE
      ? c, ValType(a)
   ENDIF
RETURN
FUNCTION ShA(a)
   LOCAL i, s := ""
   FOR i := 1 TO Len(a)
      s += "[" + hb_ValToStr(a[i]) + "]"
   NEXT
RETURN s
