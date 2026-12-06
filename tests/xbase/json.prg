PROCEDURE Main()
   LOCAL x, n, h
   ? hb_jsonEncode(NIL), hb_jsonEncode(.T.), hb_jsonEncode(.F.), hb_jsonEncode(5), hb_jsonEncode(-3.25), hb_jsonEncode(1.50), hb_jsonEncode(10/3)
   ? hb_jsonEncode("a"), hb_jsonEncode('q"b\c'), hb_jsonEncode("tab" + Chr(9) + "nl" + Chr(10)), hb_jsonEncode("é")
   ? hb_jsonEncode({}), hb_jsonEncode({1, "a", .T., NIL, {2}}), hb_jsonEncode({=>})
   h := {"b" => 1, "a" => {"x" => {1, 2}}, "s" => "t"}
   ? hb_jsonEncode(h)
   ? hb_jsonEncode(h, .T.)
   ? hb_jsonEncode({1, {2, 3}}, .T.)
   ? hb_jsonEncode(Date()) == hb_jsonEncode(Date()), hb_jsonEncode(0d20240315)
   ? hb_jsonEncode({1 => "a", 2 => "b"})
   n := hb_jsonDecode('{"a": [1, 2.5, "x", true, false, null], "b": {"c": "d"}}', @x)
   ? n, ValType(x), Len(x), ValType(x["a"]), Len(x["a"]), x["a"][1], x["a"][2], x["a"][3], x["a"][4], x["a"][5], x["a"][6], x["b"]["c"]
   n := hb_jsonDecode('[1, "a\"b\né"]', @x)
   ? n, Len(x), x[2], Len(x[2])
   n := hb_jsonDecode('  42  ', @x)
   ? n, x
   n := hb_jsonDecode('"str"', @x)
   ? n, x
   n := hb_jsonDecode('[1,2] trailing', @x)
   ? n, Len(x)
   n := hb_jsonDecode('{}', @x)
   ? n, ValType(x), Len(x)
RETURN
