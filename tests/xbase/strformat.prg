PROCEDURE Main()
   ? hb_StrFormat("%d items", 5), hb_StrFormat("%s-%s", "a", "b"), hb_StrFormat("%5d|%-5d|%05d", 42, 42, 42)
   ? hb_StrFormat("%.2f", 3.14159), hb_StrFormat("%8.3f", 2.5), hb_StrFormat("%x %X %o", 255, 255, 8), hb_StrFormat("100%%")
   ? hb_StrFormat("%c", 65), hb_StrFormat("%10s|%-10s|", "r", "l"), hb_StrFormat("%2$s %1$s", "w", "h")
   ? hb_StrFormat("%s", 12), hb_StrFormat("%s", .T.), hb_StrFormat("%s", NIL), hb_StrFormat("%d", 3.7), hb_StrFormat("%i", -3)
   ? hb_StrFormat("%+d % d %+.1f", 5, 5, 2.25), hb_StrFormat("%d", -7), hb_StrFormat("%06.2f", -1.5), hb_StrFormat("%.3s", "abcdef")
   ? hb_StrFormat("%f", 1.5), hb_StrFormat("%5s|", "toolongvalue"), hb_StrFormat("no args")
RETURN
