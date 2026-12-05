* BROWSE and EDIT with scripted keys.  SCREENDUMP prints the screen at that moment; what the table holds
* afterwards is collected and printed on a cleared screen at the end.
PROCEDURE Main()
   LOCAL cRes := ""
   USE emp
   // two Down (record 3), Right to the department, ZZZ fills it and moves on, Down (record 4), Enter edits the
   // salary, Del marks the record, Esc leaves
   KEYBOARD Chr(24) + Chr(24) + Chr(4) + "ZZZ" + Chr(24) + Chr(13) + "1234.5" + Chr(13) + Chr(7) + Chr(27)
   BROWSE FIELDS Name, Dept, Salary, Age
   SCREENDUMP
   GO 3
   cRes += "3: " + Dept + " " + IIF(Deleted(), "deleted", "kept") + ";"
   GO 4
   cRes += " 4: " + AllTrim(Str(Salary, 8, 2)) + " " + IIF(Deleted(), "deleted", "kept") + ";"
   // NOAPPEND and NODELETE: Ins and Del do nothing; typing starts an edit that Esc throws away
   KEYBOARD Chr(22) + Chr(7) + "Newcomer" + Chr(27) + Chr(27)
   BROWSE NOAPPEND NODELETE
   GO 1
   cRes += " recs " + AllTrim(Str(RecCount())) + " " + Name + IIF(Deleted(), " deleted;", ";")
   // Ins adds a record, a name is typed
   KEYBOARD Chr(22) + "Newcomer" + Chr(13) + Chr(27)
   BROWSE
   GO BOTTOM
   cRes += " recs " + AllTrim(Str(RecCount())) + " " + AllTrim(Name) + ";"
   // EDIT record 7: name, three Enters to the age, 55, Enter, PgDn to record 8, three Enters, 66, Enter, Esc
   GO 7
   KEYBOARD "Edited" + Chr(13) + Chr(13) + Chr(13) + "55" + Chr(13) + Chr(3) + Chr(13) + Chr(13) + Chr(13) + "66" + Chr(13)
   KEYBOARD Chr(27)
   EDIT
   SCREENDUMP
   GO 7
   cRes += " 7: " + AllTrim(Name) + " " + AllTrim(Str(Age))
   GO 8
   cRes += " 8: " + AllTrim(Str(Age)) + ";"
   // SET DELETED ON hides the deleted record 4
   SET DELETED ON
   GO 3
   KEYBOARD Chr(24) + Chr(27)
   BROWSE FIELDS Name, Hired, Active
   cRes += " after record 3 comes " + AllTrim(Str(RecNo()))
   CLS
   ? cRes
RETURN
