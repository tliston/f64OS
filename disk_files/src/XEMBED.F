\ In-Forth comment stripper and bootstrap embedder (replaces strip_forth_comments.py)
\ Streams a Forth source file from disk into XASM-PC via B,/BYTES,, stripping
\ '\' line comments and nestable '( ... )' comments while preserving string
\ literals (." ...", S" ...", Z" ...) and quoted words (: ( , CHAR ( , etc.).
\ Requires: XASM.F, XSYM.F

DECIMAL
HEX 1300000 DECIMAL CONSTANT EMB-RAW-BUF   \ 19 MiB staging buffer (256 KiB)
262144 CONSTANT EMB-RAW-MAX

0 VALUE EMB-LBA
0 VALUE EMB-SIZE
0 VALUE EMB-SECS
0 VALUE EMB-POS
0 VALUE EMB-END
0 VALUE EMB-LEND
0 VALUE EMB-NEXT
0 VALUE EMB-PDEPTH
0 VALUE EMB-QUOTED
0 VALUE EMB-LOUT

128 ALLOT CONSTANT EMB-TOK
0 VALUE EMB-TLEN

0 VALUE EMB-CA
0 VALUE EMB-CL

: EMB-TOK=? ( addr len -- flag )
    TO EMB-CL TO EMB-CA
    EMB-TLEN EMB-CL <> IF FALSE EXIT THEN
    EMB-CL 0= IF TRUE EXIT THEN
    TRUE
    EMB-CL 0 DO
        EMB-TOK I + C@ UPPER
        EMB-CA I + C@ UPPER
        <> IF DROP FALSE LEAVE THEN
    LOOP
;

: EMB-QUOTE-PREV? ( -- flag )
    S" :"         EMB-TOK=? IF TRUE EXIT THEN
    S" CHAR"      EMB-TOK=? IF TRUE EXIT THEN
    S" '"         EMB-TOK=? IF TRUE EXIT THEN
    S" [']"       EMB-TOK=? IF TRUE EXIT THEN
    S" [COMPILE]" EMB-TOK=? IF TRUE EXIT THEN
    S" POSTPONE"  EMB-TOK=?
;

\ True if EMB-TOK is ." or S" or Z" (case-insensitive)
: EMB-STR-OP? ( -- flag )
    EMB-TLEN 2 <> IF FALSE EXIT THEN
    EMB-TOK 1+ C@ 34 <> IF FALSE EXIT THEN
    EMB-TOK C@ UPPER
    DUP 46 = SWAP
    DUP 83 = SWAP
    90 =
    OR OR
;

\ Scan from EMB-POS to end of line; strip trailing CR; set EMB-LEND & EMB-NEXT
: EMB-FIND-LINE ( -- )
    EMB-POS
    BEGIN
        DUP EMB-END < IF
            DUP C@ 10 <>
        ELSE
            FALSE
        THEN
    WHILE
        1+
    REPEAT
    DUP TO EMB-LEND
    DUP EMB-END < IF 1+ THEN
    TO EMB-NEXT
    BEGIN
        EMB-LEND EMB-POS > IF
            EMB-LEND 1- C@ 13 =
        ELSE
            FALSE
        THEN
    WHILE
        -1 +TO EMB-LEND
    REPEAT
;

: EMB-SKIP-WS ( -- )
    BEGIN
        EMB-POS EMB-LEND < IF
            EMB-POS C@ DUP 32 = SWAP 9 = OR
        ELSE
            FALSE
        THEN
    WHILE
        1 +TO EMB-POS
    REPEAT
;

: EMB-READ-TOK ( -- )
    0 TO EMB-TLEN
    BEGIN
        EMB-POS EMB-LEND < IF
            EMB-POS C@ DUP 32 <> SWAP 9 <> AND
        ELSE
            FALSE
        THEN
    WHILE
        EMB-TLEN 127 < IF
            EMB-POS C@ EMB-TOK EMB-TLEN + C!
            1 +TO EMB-TLEN
        THEN
        1 +TO EMB-POS
    REPEAT
;

: EMB-FIND-QUOTE ( start -- pos | -1 )
    BEGIN
        DUP EMB-LEND < IF
            DUP C@ 34 <>
        ELSE
            FALSE
        THEN
    WHILE
        1+
    REPEAT
    DUP EMB-LEND < IF EXIT THEN
    DROP -1
;

: EMB-COPY-STR ( -- )
    EMB-POS EMB-LEND < IF
        EMB-POS C@ 32 = IF
            EMB-POS 1+ EMB-FIND-QUOTE
            DUP -1 <> IF
                32 B,
                EMB-POS 1+ SWAP OVER - 1+
                DUP >R BYTES,
                R> 1+ +TO EMB-POS
            ELSE
                DROP
            THEN
        THEN
    THEN
;

: EMB-LINE ( -- )
    0 TO EMB-QUOTED
    0 TO EMB-LOUT
    BEGIN
        EMB-POS EMB-LEND <
    WHILE
        EMB-PDEPTH 0> IF
            EMB-POS C@
            DUP 40 = IF 1 +TO EMB-PDEPTH THEN
            41 = IF -1 +TO EMB-PDEPTH THEN
            1 +TO EMB-POS
        ELSE
            EMB-SKIP-WS
            EMB-POS EMB-LEND < IF
                EMB-READ-TOK
                EMB-TLEN 1 = EMB-TOK C@ 92 = AND EMB-QUOTED 0= AND IF
                    EMB-LEND TO EMB-POS
                ELSE
                    EMB-TLEN 1 = EMB-TOK C@ 40 = AND EMB-QUOTED 0= AND IF
                        1 TO EMB-PDEPTH
                    ELSE
                        EMB-LOUT 0<> IF 32 B, THEN
                        1 TO EMB-LOUT
                        EMB-TOK EMB-TLEN BYTES,
                        EMB-STR-OP? EMB-QUOTED 0= AND IF
                            EMB-COPY-STR
                            FALSE TO EMB-QUOTED
                        ELSE
                            EMB-QUOTE-PREV? TO EMB-QUOTED
                        THEN
                    THEN
                THEN
            THEN
        THEN
    REPEAT
    EMB-LOUT 0<> IF 10 B, THEN
;

: EMB-LOAD-RAW ( addr len -- size )
    ENTER-PATH-DIR NOT IF 2DROP 1 +TO XASM-ERRS 0 EXIT THEN
    DUP 0= IF
        2DROP ORIG-CWD TO CWD-LBA
        ." EMBED: file not found" CR 1 +TO XASM-ERRS 0 EXIT
    THEN
    FIND-ENTRY
    ORIG-CWD TO CWD-LBA
    ?DUP 0= IF ." EMBED: file not found" CR 1 +TO XASM-ERRS 0 EXIT THEN
    DUP DE-DIR? IF DROP ." EMBED: is a directory" CR 1 +TO XASM-ERRS 0 EXIT THEN
    DUP DE-LBA TO EMB-LBA
    DE-SIZE TO EMB-SIZE
    EMB-SIZE EMB-RAW-MAX > IF ." EMBED: file too large" CR 1 +TO XASM-ERRS 0 EXIT THEN
    EMB-SIZE 0= IF 0 EXIT THEN
    EMB-SIZE 511 + 512 / TO EMB-SECS
    EMB-SECS 0 DO
        EMB-LBA I +
        EMB-RAW-BUF I 512 * +
        SECTOR@
    LOOP
    EMB-SIZE
;

: _EMBED-FORTH ( addr len -- )
    EMB-LOAD-RAW ?DUP 0= IF EXIT THEN
    EMB-RAW-BUF TO EMB-POS
    EMB-RAW-BUF + TO EMB-END
    0 TO EMB-PDEPTH
    BEGIN
        EMB-POS EMB-END <
    WHILE
        EMB-FIND-LINE
        EMB-LINE
        EMB-NEXT TO EMB-POS
    REPEAT
;

: EMBED-FORTH IMMEDIATE ( "path" -- )
    STATE @ IF
        COMPILE-WORD-STR
        ' _EMBED-FORTH ,
    ELSE
        WORD _EMBED-FORTH
    THEN
;
