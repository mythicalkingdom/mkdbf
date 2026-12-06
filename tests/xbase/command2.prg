#command DISPLAYALL [<f1>] [FOR <c>] => ShowD(<"f1">, <"c">)
#command PUTAT <r>, <c> SAY <x> [COLOR <clr>] => Put(<r>, <c>, <x>, <clr>)
#command COUNTUP <v> := <a> TO <b> => Cnt(<a>, <b>)
#xtranslate SQR(<x>) => ((<x>) * (<x>))
#xtranslate .NOT. <x> => !<x>
#xtranslate ADDALL(<a,...>) => AddUp(<a>)
#command SETUP [<on: ON, OFF>] => ? <.on.>, <"on">
#command ASSIGN <v> TO <list,...> => ? <"v">, <"list">
#command MAKEARR [<x,...>] => ? Len({<x>})
#command PRNT <a> [, <b>] [, <c>] => ? <a>[, <b>][, <c>]
#command LOAD <(f)> => ? <(f)>, <"f">
#command SHIFT <x> => ? <x>
#translate OLDNAME => NewName

PROCEDURE Main()
   LOCAL i := 3, nm := "fn"
   DISPLAYALL
   DISPLAYALL FOR i > 2
   DISPLA x FOR a + b == 1
   PUTAT 1, 2 SAY "hi"
   PUTAT 1, 2 SAY "hi" COLOR "W/N"
   COUNTUP q := 1 TO 5
   ? SQR(i + 1), SQR(SQR(2))
   ? ADDALL(1, 2, 3)
   SETUP
   SETUP ON
   SETUP OFF
   ASSIGN a TO 1, "two", 3.5
   MAKEARR
   MAKEARR 1, 2, 3
   PRNT 1
   PRNT 1, 2
   PRNT 1, 2, 3
   LOAD myfile.dbf
   LOAD "x.dbf"
   LOAD (nm)
   SHIFT i * (2 + 3)
   SHIFT {1, 2}[2]
   SHIFT "a;b"
   ? OLDNAME()
RETURN

FUNCTION NewName()
RETURN "new"
PROCEDURE ShowD(a, b)
   ? "Disp", a, b
RETURN
PROCEDURE Put(a, b, c, d)
   ? "Put", a, b, c, d
RETURN
PROCEDURE Cnt(a, b)
   ? "Cnt", a, b
RETURN
FUNCTION AddUp(a, b, c)
RETURN a + b + c
