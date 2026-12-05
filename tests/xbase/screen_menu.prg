* @ PROMPT / MENU TO, ACHOICE, colours, boxes, SAVESCREEN / RESTSCREEN, SCROLL.
PROCEDURE Main()
   LOCAL nChoice := 1, aItems := { "Apples", "Bananas", "Cherries", "Dates", "Elderberry", "Figs" }, n, cSave
   CLS
   SET MESSAGE TO 22
   @ 2, 5 PROMPT "View records" MESSAGE "Look at the records"
   @ 3, 5 PROMPT "Print" MESSAGE "Print a report"
   @ 4, 5 PROMPT "Search" MESSAGE "Find something"
   @ 5, 5 PROMPT "Quit" MESSAGE "Leave the program"
   KEYBOARD Chr(24) + Chr(24) + Chr(13)
   MENU TO nChoice
   @ 7, 5 SAY "Chose " + Str(nChoice, 1)
   @ 2, 5 PROMPT "View records"
   @ 3, 5 PROMPT "Print"
   @ 4, 5 PROMPT "Search"
   @ 5, 5 PROMPT "Quit"
   KEYBOARD "s"                              && first letter picks
   MENU TO nChoice
   @ 8, 5 SAY "Letter chose " + Str(nChoice, 1)
   @ 2, 5 PROMPT "View records"
   @ 3, 5 PROMPT "Print"
   KEYBOARD Chr(27)
   MENU TO nChoice
   @ 9, 5 SAY "Esc gave " + Str(nChoice, 1)
   // ACHOICE in a box: down three, PgDn, Up, Enter
   @ 10, 30 TO 15, 45
   KEYBOARD Chr(24) + Chr(24) + Chr(24) + Chr(5) + Chr(13)
   n := AChoice(11, 31, 14, 44, aItems)
   @ 17, 5 SAY "ACHOICE gave " + Str(n, 1) + " " + aItems[n]
   KEYBOARD "E"
   n := AChoice(11, 31, 14, 44, aItems)
   @ 18, 5 SAY "ACHOICE letter gave " + Str(n, 1)
   // colour, save and restore
   cSave := SaveScreen(17, 0, 18, 79)
   SetColor("W+/B")
   @ 17, 0 CLEAR TO 18, 79
   @ 17, 5 SAY "hidden"
   RestScreen(17, 0, 18, 79, cSave)
   @ 20, 5 SAY SetColor() + " " + Str(Row(), 2) + "," + Str(Col(), 2) + " " + Str(MaxRow(), 2) + "," + Str(MaxCol(), 2)
RETURN
