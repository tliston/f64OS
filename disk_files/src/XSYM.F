DECIMAL
HEX 1200000 DECIMAL CONSTANT SYM-BASE
2048 CONSTANT SYM-MAX
64   CONSTANT SYM-ESIZE
47   CONSTANT SYM-MAXLEN

0 VALUE SYM-CNT

48 ALLOT CONSTANT SYM-SCOPE
48 ALLOT CONSTANT SYM-QBUF
0 VALUE SYM-SCOPE-LEN
0 VALUE SYM-QLEN

0 VALUE SYM-M-ADDR
0 VALUE SYM-M-LEN
0 VALUE SYM-M-ENT
0 VALUE SYM-NEW

\ Used for our new, two-pass assembler...
1 VALUE XASM-PASS
0 VALUE XASM-ERRS


: SYM-CLEAR ( -- )
    0 TO SYM-CNT
    0 TO SYM-SCOPE-LEN
;

: SYM-SLOT ( idx -- entry )
    64 * SYM-BASE +
;

: SYM-ADDR@ ( entry -- addr )
    48 + @
;

: SYM-ADDR! ( addr entry -- )
    48 + !
;

: SYM-FLAGS@ ( entry -- flags )
    56 + @
;

: SYM-FLAGS! ( flags entry -- )
    56 + !
;

: SYM-SET-SCOPE ( addr len -- )
    SYM-MAXLEN MIN
    DUP TO SYM-SCOPE-LEN
    DUP 0> IF
        0 DO
            DUP I + C@ UPPER
            SYM-SCOPE I + C!
        LOOP
        DROP
    ELSE
        2DROP
    THEN
;

: SYM-QAPPEND ( addr len -- )
    DUP 0> IF
        0 DO
            SYM-QLEN SYM-MAXLEN < IF
                DUP I + C@ UPPER
                SYM-QBUF SYM-QLEN + C!
                1 +TO SYM-QLEN
            THEN
        LOOP
        DROP
    ELSE
        2DROP
    THEN
;

: SYM-QUALIFY ( addr len -- qaddr qlen )
    0 TO SYM-QLEN
    DUP 0> IF
        OVER C@ 46 = IF
            SYM-SCOPE-LEN 0> IF
                SYM-SCOPE SYM-QBUF SYM-SCOPE-LEN CMOVE
                SYM-SCOPE-LEN TO SYM-QLEN
            THEN
        THEN
    THEN
    SYM-QAPPEND
    SYM-QBUF SYM-QLEN
;

: SYM-MATCH? ( addr len entry -- flag )
    TO SYM-M-ENT
    TO SYM-M-LEN
    TO SYM-M-ADDR
    SYM-M-ENT C@ SYM-M-LEN <> IF
        FALSE EXIT
    THEN
    SYM-M-LEN 0= IF TRUE EXIT THEN
    TRUE
    SYM-M-LEN 0 DO
        SYM-M-ADDR I + C@
        SYM-M-ENT 1+ I + C@
        <> IF
            DROP FALSE LEAVE
        THEN
    LOOP
;

: SYM-FIND ( addr len -- entry | 0 )
    SYM-QUALIFY 2DROP
    SYM-CNT 0= IF 0 EXIT THEN
    0
    SYM-CNT 0 DO
        SYM-QBUF SYM-QLEN I SYM-SLOT SYM-MATCH? IF
            DROP I SYM-SLOT UNLOOP EXIT
        THEN
    LOOP
;

: SYM-ADD ( addr len -- entry )
    SYM-FIND ?DUP IF EXIT THEN
    SYM-CNT SYM-MAX >= IF
        ." XSYM error: symbol table full" CR
        0 EXIT
    THEN
    SYM-CNT SYM-SLOT TO SYM-NEW
    SYM-QLEN SYM-NEW C!
    SYM-QLEN 0> IF
        SYM-QBUF SYM-NEW 1+ SYM-QLEN CMOVE
    THEN
    0 SYM-NEW SYM-ADDR!
    0 SYM-NEW SYM-FLAGS!
    1 +TO SYM-CNT
    SYM-NEW
;

: _LBL: ( addr len -- )
    DUP 0> IF
        OVER C@ 46 <> IF
            2DUP SYM-SET-SCOPE
        THEN
    THEN
    ( entry )
    SYM-ADD ?DUP IF
        XASM-PASS 1 = IF
            DUP SYM-FLAGS@ 1 AND 0<> IF
                ." DUP LBL: " SYM-QBUF SYM-QLEN TELL CR
                1 +TO XASM-ERRS
                DROP EXIT
            THEN
            TARGET-PC OVER SYM-ADDR!
            DUP SYM-FLAGS@ 1 OR SWAP SYM-FLAGS!
        ELSE
            DUP SYM-ADDR@ TARGET-PC <> IF
                ." PHASE ERROR: " SYM-QBUF SYM-QLEN TELL
                BASE @ >R HEX
                ."  p1=0x" DUP SYM-ADDR@ U.
                ." p2=0x" TARGET-PC U. CR
                R> BASE !
                1 +TO XASM-ERRS
            THEN
            DUP SYM-FLAGS@ 2 OR SWAP SYM-FLAGS!
        THEN
    THEN
;

: _REF ( addr len -- addr )
    SYM-FIND ?DUP IF
        DUP SYM-FLAGS@ 1 AND 0<> IF
            SYM-ADDR@ EXIT
        THEN
        DROP
    THEN
    XASM-PASS 2 = IF
        ." UNDEF SYM: " SYM-QBUF SYM-QLEN TELL CR
        1 +TO XASM-ERRS
    THEN
    0
;

: COMPILE-WORD-STR ( -- )
    WORD
    ' LITSTRING ,
    DUP ,
    DUP 0> IF
        DUP 0 DO
            OVER I + C@ C,
        LOOP
    THEN
    2DROP
    ALIGN
;

: LBL: IMMEDIATE ( "name" -- )
    STATE @ IF
        COMPILE-WORD-STR
        ' _LBL: ,
    ELSE
        WORD _LBL:
    THEN
;

: REF IMMEDIATE ( "name" -- addr )
    STATE @ IF
        COMPILE-WORD-STR
        ' _REF ,
    ELSE
        WORD _REF
    THEN
;

: SYM-DUMP ( -- )
    BASE @ >R
    HEX
    SYM-CNT 0> IF
        SYM-CNT 0 DO
            I SYM-SLOT
            DUP 1+ OVER C@ TELL
            ."  = 0x"
            SYM-ADDR@ U. CR
        LOOP
    ELSE
        ." No symbols defined." CR
    THEN
    R> BASE !
;

\ Two-pass driver, phase-error checking and fixed-width branches

: XASM-BUILD ( xt buf org -- err-count )
    XASM-INIT
    SYM-CLEAR
    0 TO XASM-ERRS
    1 TO XASM-PASS
    0 TO SYM-SCOPE-LEN
    DUP EXECUTE
    XASM-BUF TO XASM-PC
    2 TO XASM-PASS
    0 TO SYM-SCOPE-LEN
    EXECUTE
    XASM-OFF TO XASM-SIZE
    XASM-ERRS
;

: REL32, ( target -- ) TARGET-PC 4 + - D, ;
: _JMP: ( addr len -- ) 233 B, _REF REL32, ;
: _CALL: ( addr len -- ) 232 B, _REF REL32, ;
: _JCC: ( addr len cc -- ) 15 B, 128 + B, _REF REL32, ;
: PUSHI32 ( imm32 -- ) 104 B, D, ;

: JMP: IMMEDIATE ( "name" -- )
    STATE @ IF COMPILE-WORD-STR ' _JMP: , ELSE WORD _JMP: THEN
;

: CALL: IMMEDIATE ( "name" -- )
    STATE @ IF COMPILE-WORD-STR ' _CALL: , ELSE WORD _CALL: THEN
;

: COMPILE-JCC ( cc -- )
    STATE @ IF
        COMPILE-WORD-STR
        ' LIT , ,
        ' _JCC: ,
    ELSE
        >R WORD R> _JCC:
    THEN
;

: JO:  IMMEDIATE 0  COMPILE-JCC ;
: JNO: IMMEDIATE 1  COMPILE-JCC ;
: JB:  IMMEDIATE 2  COMPILE-JCC ;
: JC:  IMMEDIATE 2  COMPILE-JCC ;
: JAE: IMMEDIATE 3  COMPILE-JCC ;
: JNC: IMMEDIATE 3  COMPILE-JCC ;
: JE:  IMMEDIATE 4  COMPILE-JCC ;
: JZ:  IMMEDIATE 4  COMPILE-JCC ;
: JNE: IMMEDIATE 5  COMPILE-JCC ;
: JNZ: IMMEDIATE 5  COMPILE-JCC ;
: JBE: IMMEDIATE 6  COMPILE-JCC ;
: JA:  IMMEDIATE 7  COMPILE-JCC ;
: JS:  IMMEDIATE 8  COMPILE-JCC ;
: JNS: IMMEDIATE 9  COMPILE-JCC ;
: JL:  IMMEDIATE 12 COMPILE-JCC ;
: JGE: IMMEDIATE 13 COMPILE-JCC ;
: JLE: IMMEDIATE 14 COMPILE-JCC ;
: JG:  IMMEDIATE 15 COMPILE-JCC ;

: XT-OF ( "name" -- xt )
    WORD FIND ?DUP 0= IF
        ." Word not found" CR 0 EXIT
    THEN
    >CFA
;
