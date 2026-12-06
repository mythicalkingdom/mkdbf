PROCEDURE Main()
   LOCAL h := {"one" => 1, "two" => 2}, k, v, e := {=>}, h2, a
   ? ValType(h), Len(h), Len(e), ValType(e), Empty(e), Empty(h)
   ? h["one"], h["two"]
   h["three"] := 3
   h["one"] := 11
   h["two"] += 5
   ? Len(h), h["one"], h["two"], h["three"]
   ? hb_HHasKey(h, "one"), hb_HHasKey(h, "zzz"), hb_HPos(h, "two"), hb_HPos(h, "nope")
   ? hb_HGetDef(h, "x", 99), hb_HGetDef(h, "one", 99)
   FOR EACH v IN h
      ? v:__enumIndex(), v:__enumKey(), v
   NEXT
   a := hb_HKeys(h)
   ? Len(a), a[1], a[3]
   a := hb_HValues(h)
   ? a[1], a[2], a[3]
   ? hb_HKeyAt(h, 2), hb_HValueAt(h, 2)
   hb_HSet(h, "four", 4)
   hb_HDel(h, "one")
   ? Len(h), hb_HGet(h, "four"), hb_HHasKey(h, "one")
   h2 := hb_HClone(h)
   h2["new"] := 1
   ? Len(h), Len(h2)
   h2 := h
   h2["alias"] := 1
   ? Len(h), h == h2
   hb_HMerge(e, h)
   ? Len(e)
   h := hb_Hash("a", 1, "b", 2)
   ? Len(h), h["b"]
   h := {1 => "x", 2 => "y", 5.5 => "f"}
   ? h[1], h[2], h[5.5]
   h := {"A" => 1}
   ? hb_HHasKey(h, "a")
   hb_HSetCaseMatch(h, .F.)
   ? hb_HHasKey(h, "a"), h["a"]
   h := {"k" => {"inner" => 5}}
   ? h["k"]["inner"]
   h["k"]["inner"] := 6
   ? h["k"]["inner"]
   hb_HEval({"a" => 1, "b" => 2}, {|k, v, i| QOut(k, v, i)})
   BEGIN SEQUENCE
      ErrorBlock({|e| Break(e)})
      ? h["missing"]
   RECOVER USING oe
      ? "err", oe:description, oe:operation, oe:genCode, oe:subCode
   END SEQUENCE
   ? hb_IsHash(h), hb_IsHash({}), hb_IsString("a"), hb_IsString(1), hb_IsNull(""), hb_IsNull({}), hb_IsNull("a")
RETURN
