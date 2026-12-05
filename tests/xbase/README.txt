xBase interpreter tests (run by ./build.sh test, ./build.sh win and build.bat test).

  expr       expressions and functions         flow      IF / DO WHILE / FOR / DO CASE / procedures / macros
  data       USE, GO, SKIP, LOCATE, COUNT, SUM, REPLACE, DELETE, INDEX ON, SEEK, work areas
  scope      ALL / NEXT / REST / RECORD / WHILE / FOR, SET FILTER, SET DELETED, PACK, ZAP
  transform  TRANSFORM and its pictures        array     arrays, code blocks, @ parameters
  release    RELEASE and its effect on PRIVATE variables   sequence  BEGIN SEQUENCE / BREAK / RECOVER USING
  copyto     COPY TO (table, SDF, DELIMITED), COPY STRUCTURE, APPEND FROM, SORT, TOTAL
  onerror    ON ERROR DO - NOT from Harbour (it has no ON ERROR); the expected output was checked by hand
  relation   SET RELATION and alias->(expr)    static    STATIC variables    preproc   #define / #ifdef / #include (inc_defs.ch)
  memfile    SAVE / RESTORE / MEMOREAD / MEMOWRIT    updjoin   UPDATE, JOIN, COPY STRUCTURE EXTENDED, CREATE FROM
  lexical    LOCAL scope    doref   DO ... WITH by reference    objset   obj:member :=
  library    Db*/Ord*/file/time functions    memoline   MLCount, MemoLine    setkey, alert   (NOT Harbour: read by hand)
  switch     SWITCH, FOR EACH    textfind   TEXT, FIND, EJECT
  report     REPORT FORM (rep1..rep4.frm made by hand to the .FRM layout)
  label      LABEL FORM (lab1, lab2 .lbl)
  createform CREATE REPORT / CREATE LABEL (files checked by Harbour reading them)
  modstru    MODIFY STRUCTURE by KEYBOARD (NOT Harbour: read by hand)
  errobj     ErrorBlock, Break, error objects    closure    blocks keeping the variables of the procedure that made them    skiprel   SET SKIP (NOT Harbour: it has no SET SKIP; read by hand)
  screen_get / screen_menu / screen_browse   the screen layer (@ SAY / GET, READ, MENU TO, ACHOICE, BROWSE, EDIT) with keys
             fed by KEYBOARD; without a terminal the screen is a grid in memory and is printed when the program ends
             (or at SCREENDUMP).  NOT from Harbour: the expected output was read through by hand.

  *.out      the expected output.  Except onerror, skiprel, setkey, alert, modstru and the screen_* ones, these were made by Harbour 3.0.0 (hbmk2 -gtcgi) from the same
             .prg and are identical to what xb prints.  emp.dbf is made by make_emp.prg (under Harbour).

To check a new script against Harbour:  hbmk2 -static -gtcgi file.prg ; ./file > file.out ; xb file.prg | diff - file.out
Programs that write to the table must be run in a scratch folder (the runners copy emp.dbf there afresh for each).
