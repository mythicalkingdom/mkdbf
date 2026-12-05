* ALERT in a box (not Harbour: its console is not a screen here).
PROCEDURE Main()
   LOCAL n
   @ 0, 0 SAY "Before"
   KEYBOARD Chr(4) + Chr(13)
   n := Alert("Delete this record?;Are you sure?", {"Yes", "No", "Cancel"})
   @ 1, 0 SAY "Chose " + Str(n, 1)
   KEYBOARD "c"
   n := Alert("Quit now", {"Yes", "No", "Cancel"})
   @ 2, 0 SAY "Chose " + Str(n, 1)
   KEYBOARD Chr(27)
   n := Alert("Plain message")
   @ 3, 0 SAY "Chose " + Str(n, 1)
   KEYBOARD Chr(13)
   n := Alert("Plain message")
   @ 4, 0 SAY "Chose " + Str(n, 1)
RETURN
