PROCEDURE Main()
   LOCAL t := hb_DateTime(2024, 3, 15, 13, 45, 30, 250), u, d := 0d20240315
   ? ValType(t), t
   ? hb_TToS(t), hb_TToC(t), hb_TToC(t, "yyyy-mm-dd", "hh:mm:ss"), hb_TToC(t, , "hh:mm:ss.fff")
   ? hb_Hour(t), hb_Minute(t), hb_Sec(t), Year(t), Month(t), Day(t), DToS(t), DToC(t), CDoW(t), DoW(t)
   ? hb_TToN(t), hb_NToT(0.5), hb_DToT(d), hb_DToT(d, 6, 30, 0), hb_TToD(t)
   ? hb_SToT("20240315134530"), hb_SToT("20240315"), hb_SToT("202403151345301"), hb_CToT("03/15/24 13:45:30"), hb_CToT("2024-03-15 13:45")
   ? t + 1, t - 1, t + 0.5, t - hb_DateTime(2024, 3, 14, 13, 45, 30, 250), d + 1
   ? t > hb_DateTime(2024, 3, 15), t == t, t = t, t < t, Empty(hb_DateTime(0, 0, 0)), Empty(t), hb_DateTime(0, 0, 0)
   ? ValType(hb_DateTime()), hb_TToS(hb_DateTime(2024, 3, 15))
   ? hb_ValToStr(t), hb_ValToExp(t), hb_jsonEncode(t), Str(Year(t)), Transform(t, ""), Len(hb_TToS(t))
   ? Type("t"), hb_IsDateTime(t), hb_IsDateTime(d), hb_IsDate(t), hb_IsDate(d), ValType(d)
RETURN
