PROCEDURE Main()
   LOCAL a := {1, 2, 3, 2, "x"}, b, v, c
   ? IsColor(), IsPrinter(), SetCancel(), SetCancel(.F.), SetCancel()
   ? hb_AScan(a, 2), hb_AScan(a, 2, 3), hb_AScan(a, {|x| x == 3}), hb_AScan(a, "x"), hb_AScan(a, 9), hb_RAScan(a, 2), hb_AScan(a, 2, 1, 2)
   ? hb_AScan({"abc", "ab"}, "ab"), hb_AScan({"abc", "ab"}, "ab", , , .T.)
   b := {1, 2, 3}
   hb_AIns(b, 2, 99)
   ? Len(b), b[1], b[2], b[3]
   hb_AIns(b, 2, 77, .T.)
   ? Len(b), b[2], b[3], b[4]
   hb_ADel(b, 1)
   ? Len(b), b[1], b[3]
   hb_ADel(b, 1, .T.)
   ? Len(b), b[1]
   ? hb_ValToExp(5), hb_ValToExp("a"), hb_ValToExp({1, "b", .T., NIL}), hb_ValToExp(0d20240101), hb_ValToExp({"k" => 1})
   ? hb_DirExists("."), hb_DirExists("nodir_zz"), hb_FileExists("emp.dbf"), hb_FileExists("nofile_zz")
   ? MemoTran("a" + Chr(141) + Chr(10) + "b" + Chr(13) + Chr(10) + "c"), MemoTran("x" + Chr(13) + Chr(10) + "y", "|", "~")
   ? MLPos("aaa bbb ccc ddd", 7, 2), MLPos("aaa bbb ccc ddd", 7, 1)
   USE emp
   COPY TO tmpm1
   USE tmpm1
   c := FieldBlock("name")
   ? ValType(c), Eval(c)
   Eval(c, "Zed")
   ? name
   PRIVATE pv := 5
   v := MemvarBlock("pv")
   ? Eval(v)
   Eval(v, 9)
   ? pv
   USE
   FErase("tmpm1.dbf")
RETURN
