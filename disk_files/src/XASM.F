DECIMAL
0 VALUE XASM-BUF
0 VALUE XASM-ORG
0 VALUE XASM-PC
0 VALUE XASM-SIZE

: TARGET-PC ( -- addr )
    XASM-PC XASM-BUF - XASM-ORG +
;

: XASM-OFF ( -- offset )
    XASM-PC XASM-BUF -
;

: XASM-INIT ( buf org -- )
    TO XASM-ORG
    DUP
    TO XASM-BUF
    TO XASM-PC
    0 TO XASM-SIZE
;

: B, ( b -- ) XASM-PC C! 1 +TO XASM-PC ;
: W, ( w -- ) XASM-PC W! 2 +TO XASM-PC ;
: D, ( d -- ) XASM-PC L! 4 +TO XASM-PC ;
: Q, ( q -- ) XASM-PC ! 8 +TO XASM-PC ;
: D! ( d addr -- ) L! ;

: BYTES, ( addr len -- )
    DUP 0> IF
        DUP >R
        XASM-PC SWAP CMOVE
        R> +TO XASM-PC
    ELSE
        2DROP
    THEN
;

: CSTR, ( addr len -- ) BYTES, 0 B, ;

: LSTR, ( addr len -- ) DUP W, BYTES, ;

: ZERO, ( n -- )
    DUP 0> IF 0
        DO
            0 B,
        LOOP
    ELSE
        DROP
    THEN
;

: ALIGN0, ( n -- )
    BEGIN XASM-OFF OVER MOD 0<> WHILE 0 B, REPEAT DROP
;

: TARGET-ALIGN0, ( n -- )
    BEGIN TARGET-PC OVER MOD 0<> WHILE 0 B, REPEAT DROP
;

: ALIGN, ( n -- )
    BEGIN XASM-OFF OVER MOD 0<> WHILE 144 B, REPEAT DROP
;
