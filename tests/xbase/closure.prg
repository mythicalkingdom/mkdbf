* Code blocks keep the variables of the procedure that made them.
PROCEDURE Main()
   LOCAL x := 5, b := {|| x * 2}, c1, c2, n := 100, a
   x := 7
   ? Eval(b)
   c1 := Counter(10)
   c2 := Counter(50)
   ? Eval(c1), Eval(c1), Eval(c2), Eval(c1)
   a := Adder(3)
   ? Eval(a, 4), Eval(a, 10)
   ? Eval(Counter(1)), n
   ? Eval(MakePair(2, 3))
   c1 := MakeSummer()
   AEval({1, 2, 3}, c1)
   ? Eval(c1, 10)
RETURN

FUNCTION Counter(n)
RETURN {|| ++n }

FUNCTION Adder(k)
RETURN {|v| v + k }

FUNCTION MakePair(a, b)
   LOCAL c := a * b
RETURN {|| a + b + c }

FUNCTION MakeSummer()
   LOCAL nTot := 0
RETURN {|e| nTot += e }
