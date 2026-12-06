PROCEDURE Main()
   LOCAL a, i
   ? hb_At("b", "abcabc"), hb_At("b", "abcabc", 3), hb_At("z", "abc"), hb_At("b", "abcabc", 1, 1), hb_RAt("b", "abcabc"), hb_RAt("b", "abcabc", 1, 4)
   a := hb_ATokens("a b  c")
   ? Len(a), a[1], a[2], "[" + a[3] + "]"
   a := hb_ATokens("x,y,,z", ",")
   ? Len(a), a[3] == ""
   ? hb_TokenCount("a b c"), hb_TokenGet("a b c", 2), hb_TokenGet("a,b,c", 3, ",")
   ? hb_ValToStr(5), hb_ValToStr("x"), hb_ValToStr(.T.), hb_ValToStr(NIL), hb_ValToStr(3.5)
   ? hb_BitAnd(12, 10), hb_BitOr(12, 10), hb_BitXor(12, 10), hb_BitShift(1, 4), hb_BitShift(256, -2), hb_BitNot(0)
   ? hb_BitTest(5, 0), hb_BitTest(5, 1), hb_BitSet(0, 3), hb_BitReset(15, 0)
   ? hb_StrToHex("AB"), hb_HexToStr("4142"), hb_NumToHex(255), hb_NumToHex(255, 4), hb_HexToNum("ff")
   ? hb_MD5("abc"), hb_SHA1("abc"), hb_CRC32("abc")
   ? hb_Base64Encode("Hello"), hb_Base64Decode("SGVsbG8=")
   ? hb_WildMatch("a*c", "abbc"), hb_WildMatch("a?c", "abbc"), hb_WildMatch("A*", "abc"), hb_WildMatchI("A*", "abc")
   ? hb_AsciiUpper("abc1")
   ? hb_UTF8Len("héllo"), hb_UTF8SubStr("héllo", 2, 3), hb_UTF8Chr(233) == "é", hb_UTF8Asc("é")
   ? hb_GetEnv("NO_SUCH_VAR_XYZ", "dflt"), Len(hb_Eol()) > 0, hb_ps() == hb_OsPathSeparator()
   ? ValType(hb_MilliSeconds()), hb_RandomInt(10) < 10
RETURN
