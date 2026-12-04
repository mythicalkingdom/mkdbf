xBase interpreter tests (run by ./build.sh test and ./build.sh win).

  expr.prg   expressions and functions        flow.prg   IF / DO WHILE / FOR / DO CASE / procedures / macros
  data.prg   tables: USE, GO, SKIP, LOCATE, COUNT, SUM, REPLACE, DELETE, INDEX ON, SEEK, work areas
  *.out      the expected output.  These three were made by Harbour 3.0.0 (hbmk2 -gtcgi) from the same .prg and
             are identical to what xb prints.  emp.dbf is made by make_emp.prg (Harbour).

To check a new script against Harbour:  hbmk2 -static -gtcgi file.prg ; ./file > file.out ; xb file.prg | diff - file.out
Programs that write to the table must be run in a scratch folder (the runner copies emp.dbf there).
