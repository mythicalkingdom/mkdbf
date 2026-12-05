* #define, #undef, #ifdef, #ifndef, #else, #endif, #include.
#include "inc_defs.ch"
#define SQUARE(x) ((x) * (x))
#define ADD(a, b) ((a) + (b))
#define DEBUG
#define NAME_OF "NAME in " + GREETING

PROCEDURE Main()
   LOCAL i, s := 0
   FOR i := 1 TO LIMIT
      s += SQUARE(i)
   NEXT
   ? s, ADD(2, SQUARE(3)), GREETING, "LIMIT stays in a string", NAME_OF
#ifdef DEBUG
   ? "debug on"
#else
   ? "debug off"
#endif
#ifndef RELEASE
   ? "not release"
#endif
#undef DEBUG
#ifdef DEBUG
   ? "still debug"
#else
   ? "debug gone"
#endif
   ? ADD(SQUARE(2), ADD(1, 1))
RETURN
