PROCEDURE Main()
   LOCAL a := { {"NAME","C",12,0}, {"DEPT","C",3,0}, {"SALARY","N",9,2}, {"AGE","N",3,0}, {"HIRED","D",8,0}, {"ACTIVE","L",1,0} }
   LOCAL seed := 7, i, n
   dbCreate("emp", a)
   USE emp
   FOR i := 1 TO 40
      seed := (seed * 1103515245 + 12345) % 2147483648
      dbAppend()
      FIELD->NAME := Chr(65 + seed % 26) + Chr(97 + (seed / 7) % 26) + Chr(97 + (seed / 31) % 26) + Chr(97 + (seed / 101) % 26) + Str(i, 2)
      FIELD->DEPT := { "ADM", "ENG", "OPS", "HR " }[ 1 + Int(seed / 65536) % 4 ]
      FIELD->SALARY := 1000 + (seed / 13) % 9000 + (seed % 100) / 100
      FIELD->AGE := 20 + seed % 40
      FIELD->HIRED := CToD("01/01/2000") + (seed / 17) % 6000
      FIELD->ACTIVE := (Int(seed / 4096) % 3) != 0
   NEXT
   CLOSE ALL
RETURN
