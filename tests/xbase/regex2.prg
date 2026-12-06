PROCEDURE Main()
   ? ValType(hb_regexAtX("z", "abc")), ValType(hb_regexAll("z", "abc")), ValType(hb_regexSplit("z", "abc")), Len(hb_regexSplit("z", "abc"))
   Sh("g", hb_regex("(a)|(b)", "b"))
   Sh("g2", hb_regex("(a)?b", "b"))
   Sh("all3", hb_regexAll("(a)?b", "bab"))
   Sh("empty", hb_regexSplit("x", ""))
   Sh("sp2", hb_regexSplit(",", "a,b,c,d", .T., .F., 2))
   Sh("icase", hb_regex("ABC", "xabcx", .F.))
   Sh("lazy", hb_regex("a.*?b", "aXbXb"))
   Sh("class", hb_regex("[[:alpha:]]+", "12ab3"))
   Sh("bs", hb_regex("\w+\s\w+", "hello big world"))
RETURN
PROCEDURE Sh(c, a)
   LOCAL i, s := ""
   IF ValType(a) == "A"
      FOR i := 1 TO Len(a)
         IF ValType(a[i]) == "A"
            s += "{"
            AEval(a[i], {|x| s += "[" + hb_ValToStr(x) + "]"})
            s += "}"
         ELSE
            s += "[" + hb_ValToStr(a[i]) + "]"
         ENDIF
      NEXT
      ? c, Len(a), s
   ELSE
      ? c, ValType(a)
   ENDIF
RETURN
