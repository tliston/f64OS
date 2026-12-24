DECIMAL

: TEST-COMPILED
    LBL: SUB1
    8 ZERO,
    LBL: .DONE
    REF SUB1 . REF .DONE . CR
;
TEST-COMPILED

HEX
SYM-CLEAR
1000000 7C00 XASM-INIT
LBL: FOO
4 ZERO,
LBL: .LOOP
4 ZERO,
LBL: BAR
4 ZERO,
LBL: .LOOP
4 ZERO,
LBL: DROP                ( must NOT shadow Forth's DROP! )
SYM-DUMP
REF FOO.LOOP .           ( should print 7C04 )
REF BAR.LOOP .           ( should print 7C0C )
REF .LOOP .              ( current scope is DROP, not defined -> 0 )
123 456 DROP . CR        ( Forth's DROP still works -> prints 123 )
DECIMAL
