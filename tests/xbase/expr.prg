PROCEDURE Main()
   x := 5
   ? "[" + Str(x) + "]"
   ? 5, 12.5, 10/3, 2*3.5, 100000, 1234567890123, -7, 0.1+0.2
   ? Str(10/3), Str(5.5), Str(10000000000), Str(-3), Val("12.50"), Str(3.14159, 8, 3)
   ? 7 % 3, -7 % 3, 2^10, 2**3, 7/2
   ? "a" - "b ", "ab " + "cd", "abc" = "ab", "abc" == "ab", "ab" = "abc", "abc" $ "xxabcxx"
   ? .T., .F., .T. .AND. .F., !.T., Date() > CToD("01/01/2000")
   ? CToD("12/25/2020"), DToS(CToD("12/25/2020")), CToD("12/25/2020") + 7, CToD("12/25/2020") - CToD("12/01/2020")
   ? Empty(0), Empty(""), Empty(" "), Empty(CToD("")), Empty(.F.), Empty(NIL)
   ? Type("x"), Type("y"), ValType(x), ValType("a"), ValType(.T.), ValType(Date()), ValType(NIL)
   ? Len("abc"), SubStr("abcdef", 2, 3), Left("abc", 2), Right("abc", 2), At("c", "abcabc"), Upper("ab"), PadR("ab", 5) + "|", PadL("ab", 5), PadC("ab", 6) + "|"
   ? Replicate("-", 5), Space(3) + "|", Chr(65), Asc("A"), Round(3.14159, 2), Int(3.9), Abs(-2), Max(1, 2), Min(1, 2), Sqrt(16), Mod(7, 3)
   ? Trim("ab  ") + "|", LTrim("  ab") + "|", AllTrim("  ab  ") + "|", StrTran("abcabc", "b", "X"), Stuff("abcdef", 2, 2, "XY")
   ? 3 > 2, "a" < "b", 1 = 1.0, 5 <> 4, 5 # 4, 5 != 5
   ? Str(0.5), Str(-0.5, 5, 1), Str(100, 3), Str(1000, 3), Val("abc"), Val("  12abc")
   ? Day(CToD("12/25/2020")), Month(CToD("12/25/2020")), Year(CToD("12/25/2020")), CMonth(CToD("12/25/2020")), CDoW(CToD("12/25/2020")), DoW(CToD("12/25/2020"))
   ? Date() - Date(), IIf(.T., "y", "n"), Int(-3.9), Round(2.5, 0), Round(-2.5, 0), Round(1234.5678, -2)
   ? 1/3, 2/3*3, 0.000001, 123456789.123
