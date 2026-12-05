* GET / READ: every type, pictures, VALID, WHEN, RANGE, navigation keys.  The screen is printed at the end.
PROCEDURE Main()
   LOCAL cName := Space(12), nAge := 0, dDate := CToD(""), lOk := .F., nAmt := 12.5
   LOCAL cPhone := Space(14), cCode := "abc", nMax := 5, nSkip := 1
   CLS
   @ 0, 2 SAY "Name  :" GET cName
   @ 1, 2 SAY "Age   :" GET nAge PICTURE "999" RANGE 1, 120
   @ 2, 2 SAY "Date  :" GET dDate
   @ 3, 2 SAY "OK?   :" GET lOk
   @ 4, 2 SAY "Amount:" GET nAmt PICTURE "999.99"
   @ 5, 2 SAY "Phone :" GET cPhone PICTURE "@R (999) 999-9999"
   @ 6, 2 SAY "Code  :" GET cCode PICTURE "@!"
   @ 7, 2 SAY "Max   :" GET nMax VALID nMax <= 10
   @ 8, 2 SAY "Skip  :" GET nSkip WHEN .F.
   @ 10, 2 TO 12, 30
   @ 11, 4 SAY 1234.5 PICTURE "9,999.99"
   // Bob; age 200 is refused by RANGE, then 42; the date; Y; amount 7; phone; code; max 50 refused, then 9
   KEYBOARD "Bob" + Chr(13) + "200" + "42" + Chr(13) + "031524" + "Y" + "7" + Chr(13) + ;
            "5551234567" + "xy" + Chr(13) + "50" + Chr(13) + "9" + Chr(13)
   READ
   @ 14, 2 SAY "[" + AllTrim(cName) + "][" + AllTrim(Str(nAge)) + "][" + DToC(dDate) + "][" + IIF(lOk, "T", "F") + ;
               "][" + AllTrim(Str(nAmt, 6, 2)) + "][" + cPhone + "][" + cCode + "][" + AllTrim(Str(nMax)) + "]"
   @ 15, 2 SAY "LastKey " + AllTrim(Str(LastKey())) + " Updated " + IIF(Updated(), "yes", "no")
   // a second READ: Up arrow goes back a field, Esc leaves without saving the field being edited
   KEYBOARD Chr(24) + Chr(5) + "Zed" + Chr(27)
   @ 17, 2 SAY "Again :" GET cName
   @ 18, 2 SAY "Again2:" GET nAge
   READ
   @ 19, 2 SAY "[" + AllTrim(cName) + "][" + AllTrim(Str(nAge)) + "] key " + AllTrim(Str(LastKey()))
RETURN
