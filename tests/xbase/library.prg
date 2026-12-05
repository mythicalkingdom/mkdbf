* Db* / Ord* functions, low level files, times, SOUNDEX, DESCEND, BIN2x ...
PROCEDURE Main()
   LOCAL h, buf, n, aN := Array(6), aT := Array(6), aL := Array(6), aD := Array(6), x, aDir
   ? Soundex("Robert"), Soundex("Rupert"), Soundex("Ashcraft"), Soundex("Tymczak"), Soundex("Pfister"), Soundex("a"), Soundex("")
   ? Secs("10:30:15"), TString(3725), TString(90000), AmPm("13:05:09"), AmPm("00:10:00"), AmPm("12:00:00"), ElapTime("10:00:00", "11:30:30")
   ? Descend(5), Descend("ab") == Chr(158) + Chr(157), Descend(.T.)
   ? Bin2I(I2Bin(-2)), Bin2W(I2Bin(65535)), Bin2L(L2Bin(-70000)), Len(I2Bin(1)), Len(L2Bin(1))
   ? HardCR("a" + Chr(141) + Chr(10) + "b") == "a" + Chr(13) + Chr(10) + "b"
   // low level files
   h := FCreate("lib.tmp")
   ? FWrite(h, "hello world"), FWrite(h, "abcdef", 3)
   ? FClose(h), FError()
   h := FOpen("lib.tmp", 0)
   buf := Space(5)
   ? FRead(h, @buf, 5), buf
   ? FSeek(h, 0, 2), FSeek(h, -3, 2), FSeek(h, 2)
   buf := Space(20)
   ? FRead(h, @buf, 20), "[" + Left(buf, 12) + "]"
   FClose(h)
   ? FOpen("nothere.tmp"), FError()
   ? hb_FileExists("lib.tmp"), hb_DirExists("."), hb_FileExists("nothere")
   aDir := Directory("lib.tm*")
   ? Len(aDir), aDir[1][1], aDir[1][2]
   n := ADir("lib.tm*", aN, aT)
   ? n
   FErase("lib.tmp")
   // the Db family
   DbUseArea(.T., , "emp", "emp", .F.)
   ? Alias(), Used(), RecCount()
   ? AFields(aN, aT, aL, aD), aN[1], aT[2], aL[3], aD[3]
   DbCreateIndex("emp_n", "name")
   DbSeek("Mjjg 6")
   ? Found(), RecNo(), OrdCount(), OrdKey(1), IndexOrd()
   DbSeek("zzz")
   ? Found(), Eof()
   OrdCreate("emp_t", "bydept", "dept")
   ? OrdCount(), OrdName(2), OrdKey(2), OrdSetFocus("bydept"), IndexOrd(), OrdSetFocus(1), IndexOrd()
   DbSetOrder(2)
   DbGoTop()
   ? dept, OrdKeyCount()
   DbSetOrder(0)
   DbSetFilter({|| dept == "HR"}, 'dept == "HR"')
   DbGoTop()
   ? DbFilter(), RecNo()
   n := 0
   DbEval({|| n++})
   ? n
   DbClearFilter()
   ? DbFilter() == ""
   x := 0
   DbEval({|| x += Age}, {|| dept == "ADM"})
   ? x
   DbGoto(5)
   DbDelete()
   ? Deleted()
   DbRecall()
   ? Deleted()
   DbAppend()
   ? RecCount(), RLock(), NetErr()
   DbDelete()
   PACK
   ? RecCount()
   DbCloseArea()
   ? Used()
RETURN
