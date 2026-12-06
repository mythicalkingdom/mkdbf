#command SAY <x> => ? <x>
#xcommand WRITELN <a,...> => ? <a>
#command SHOW <n> [TO <f>] [<ap: ADDITIVE>] => ShowIt(<n>, <"f">, <.ap.>)
#xcommand GREET <(who)> => ? "hi", <(who)>
#xcommand DEFV <v> := <x> => PRIVATE <v> := <x>
#xtranslate DBL(<x>) => ((<x>) * 2)
#translate TWICE <x> => (<x> + <x>)
#command DOIT <*rest*> => ? "doit:", <"rest">
#command LISTV <a,...> => Lst({<a>})
#command BLK <e> => RunIt({|| <e>})
#command MULTI <a> [, <b>] => ? <a> [, <b>]
#xcommand ON <w: ALPHA, BETA> DO <p> => ? <"w">, <p>
#xcommand NAMES <a,...> => ShowNames(<"a">)
#xcommand SECT <a> [<b>] [WITH <c>] => ? <"a">, <"b">, <"c">
#define LIMIT 10
#xcommand LIM => ? LIMIT
#command SEP1 => ? "a"; ? "b"
#xcommand LONG <a> ;
      <b> => ? <a> + <b>

PROCEDURE Main()
   LOCAL cName := "carl", name1 := 7, x := 41, foo := "F", bar := "B"
   SAY "hello"
   WRITELN 1, 2+3, "x"
   SHOW 5
   SHOW 5 TO file1 ADDITIVE
   GREET "bob"
   GREET (cName)
   GREET name1
   DEFV nn := 4 + 1
   ? nn
   ? DBL(3 + 1), DBL(DBL(2))
   ? TWICE 4
   DOIT a b c  d
   LISTV 1, "a", {1}
   BLK x + 1
   MULTI 1, 2
   MULTI 1
   ON ALPHA DO foo
   ON BETA DO bar
   NAMES alpha, beta, gamma
   SECT one
   SECT one two
   SECT one two WITH three
   SECT one WITH three
   LIM
   SEP1
   LONG 3 4
   say "lower"
   ? "SAY inside string stays"
RETURN

PROCEDURE ShowIt(a, b, c)
   ? "ShowIt", a, "[" + ValType(b) + "]", c
RETURN

PROCEDURE Lst(a)
   ? "Lst", Len(a)
RETURN

PROCEDURE RunIt(b)
   ? "RunIt", Eval(b)
RETURN

PROCEDURE ShowNames(a, b, c)
   ? "ShowNames", a, b, c
RETURN
