PROCEDURE Main()
   LOCAL t := t"2024-03-15 13:45:30.25", h := {t => 1}
   ? t, ValType(t), t"2024-03-15", t"2024-03-15 08:05"
   ? h[t"2024-03-15 13:45:30.25"], t == t"2024-03-15 13:45:30.250", t > 0d20240315, 0d20240315 < t, t == 0d20240315, t"2024-03-15" == 0d20240315
   ? hb_DateTime(2024, 13, 40), hb_DateTime(2024, 2, 30), hb_DateTime(2024), hb_DateTime(2024, 1, 1, 25, 61, 61, 1500)
   ? hb_ValToExp(hb_DateTime(2024, 3, 15)), hb_ValToExp(hb_DateTime(2024, 3, 15, 8, 5)), hb_ValToExp(hb_DateTime(2024, 3, 15, 8, 5, 7))
   ? hb_TToC(t, "dd/mm/yyyy", "hh:mm"), hb_TToC(t, "yy.mm.dd", ""), hb_TToC(t, "", "hh:mm:ss")
   ? hb_CToT("03/15/24"), hb_CToT("03/15/24 08:05"), hb_CToT(""), hb_CToT("13:45:30")
   ? Empty(t"0000-00-00"), hb_TToS(t"0000-00-00 01:02:03")
   ? hb_TToN(hb_NToT(2460385.75)), hb_TToD(hb_NToT(2460385.75))
   ? t - t"2024-03-15 13:45:30.00", t + 1/3
   ? hb_Hour(t), hb_Minute(t), hb_Sec(t), hb_Sec(hb_DateTime(2024,1,1,1,1,1))
   ? AScan({t, t + 1}, t + 1), ASort({t + 1, t})[1] == t
RETURN
