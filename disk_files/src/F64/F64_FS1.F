\ Filesystem stuff
\ Buffers
256 CONSTANT SUPER-LBA
257 CONSTANT ROOT-LBA                  ( Root directory start LBA )
ROOT-LBA VALUE CWD-LBA                 ( Current directory LBA )
2048 ALLOT CONSTANT DIR-BUF            ( 4-sector / 64-entry directory buffer )
512  ALLOT CONSTANT SEC-BUF            ( 1-sector scratch buffer for file I/O )

: LOAD-DIR ( -- )
    4 0 DO
        CWD-LBA I +
        DIR-BUF I 512 * +
        SECTOR@
    LOOP
;

\ 32-byte Directory Entry helpers: given entry address 'de'
: DE-DIR? ( de -- flag ) C@ 128 AND 0<> ;
: DE-LBA  ( de -- lba  ) 16 + @ ;
: DE-SIZE ( de -- size ) 24 + @ ;

: DE-NAME. ( de -- )
    16 0 DO
        DUP I + C@
        I 0= IF 127 AND THEN           ( Strip 0x80 dir bit from 1st char )
        ?DUP IF EMIT ELSE SPACE THEN   ( Print char, or space if 0-padded )
    LOOP
    DROP
;

\ Uppercase a string - useful for comparisons...
: UPPER ( c -- C )
    DUP 97 123 WITHIN IF
        32 -
    THEN
;

0 VALUE FS-ADDR
0 VALUE FS-LEN
0 VALUE FS-DE

\ Count non-null characters in a 16-byte directory entry name
: DE-LEN ( de -- len )
    0
    16 0 DO
        OVER I + C@ 0<> IF 1+ THEN
    LOOP
    NIP
;

\ Compare FS-ADDR / FS-LEN against directory entry 'de' case-insensitively
: DE-MATCH? ( de -- flag )
    TO FS-DE
    FS-DE DE-LEN FS-LEN <> IF
        FALSE EXIT
    THEN
    TRUE
    FS-LEN 0 DO
        FS-DE I + C@
        I 0= IF 127 AND THEN       ( Strip 0x80 dir bit on first char )
        UPPER
        FS-ADDR I + C@ UPPER
        <> IF
            DROP FALSE LEAVE
        THEN
    LOOP
;

\ Find entry matching addr/len in current directory; returns de or 0
: FIND-ENTRY ( addr len -- de | 0 )
    TO FS-LEN
    TO FS-ADDR
    LOAD-DIR
    0                              ( default return value: 0 = not found )
    64 0 DO
        DIR-BUF I 32 * +
        DUP C@ 0<> IF
            DUP DE-MATCH? IF
                UNLOOP NIP EXIT
            THEN
        THEN
        DROP
    LOOP
;

0 VALUE ORIG-CWD
0 VALUE PATH-ADDR
0 VALUE PATH-LEN

: FIND-SLASH ( addr len -- idx | -1 )
    DUP 0<= IF 2DROP -1 EXIT THEN
    0 DO
        DUP I + C@ 47 = IF
            DROP I UNLOOP EXIT
        THEN
    LOOP
    DROP -1
;

: ENTER-PATH-DIR ( addr len -- leaf-addr leaf-len flag )
    CWD-LBA TO ORIG-CWD
    TO PATH-LEN
    TO PATH-ADDR

    \ Check for leading '/' (root directory)
    PATH-LEN 0> IF
        PATH-ADDR C@ 47 = IF
            ROOT-LBA TO CWD-LBA
            1 +TO PATH-ADDR
            -1 +TO PATH-LEN
        THEN
    THEN

    \ Walk each 'dir/' segment
    BEGIN
        PATH-ADDR PATH-LEN FIND-SLASH
        DUP 0>=
    WHILE
        DUP 0> IF
            PATH-ADDR OVER FIND-ENTRY
            DUP 0= IF
                2DROP
                ORIG-CWD TO CWD-LBA
                ." Path not found." CR
                0 0 FALSE EXIT
            THEN
            DUP DE-DIR? NOT IF
                2DROP
                ORIG-CWD TO CWD-LBA
                ." Path not found." CR
                0 0 FALSE EXIT
            THEN
            DE-LBA TO CWD-LBA
        THEN
        1+
        DUP +TO PATH-ADDR
        NEGATE +TO PATH-LEN
    REPEAT
    DROP
    PATH-ADDR PATH-LEN TRUE
;

: HAS-ARG? ( -- flag )
    BEGIN
        CURRKEY @ BUFFTOP @ < IF
            CURRKEY @ C@ DUP 32 = SWAP 9 = OR
        ELSE
            FALSE
        THEN
    WHILE
        1 CURRKEY +!
    REPEAT
    CURRKEY @ BUFFTOP @ < IF
        CURRKEY @ C@ 10 <>
    ELSE
        FALSE
    THEN
;

: LS ( ["dirname"] -- )
    CWD-LBA TO ORIG-CWD
    HAS-ARG? IF
        WORD ENTER-PATH-DIR NOT IF 2DROP EXIT THEN
        DUP 0> IF
            FIND-ENTRY
            ?DUP 0= IF
                ORIG-CWD TO CWD-LBA
                ." Not found" CR EXIT
            THEN
            DUP DE-DIR? NOT IF
                DROP ORIG-CWD TO CWD-LBA
                ." Not a directory" CR EXIT
            THEN
            DE-LBA TO CWD-LBA
        ELSE
            2DROP
        THEN
    THEN
    LOAD-DIR
    64 0 DO
        DIR-BUF I 32 * +
            DUP C@ DUP 0<> SWAP 46 <> AND IF
            DUP DE-NAME. SPACE
            DUP DE-DIR? IF
                ." <DIR>"
            ELSE
                DUP DE-SIZE . ." bytes"
            THEN
            CR
        THEN
        DROP
    LOOP
    ORIG-CWD TO CWD-LBA
;

: LS-A ( ["dirname"] -- )
    CWD-LBA TO ORIG-CWD
    HAS-ARG? IF
        WORD ENTER-PATH-DIR NOT IF 2DROP EXIT THEN
        DUP 0> IF
            FIND-ENTRY
            ?DUP 0= IF
                ORIG-CWD TO CWD-LBA
                ." Not found" CR EXIT
            THEN
            DUP DE-DIR? NOT IF
                DROP ORIG-CWD TO CWD-LBA
                ." Not a directory" CR EXIT
            THEN
            DE-LBA TO CWD-LBA
        ELSE
            2DROP
        THEN
    THEN
    LOAD-DIR
    64 0 DO
        DIR-BUF I 32 * +
        DUP C@ 0<> IF                  ( Non-empty slot? )
            DUP DE-NAME. SPACE
            DUP DE-DIR? IF
                ." <DIR>"
            ELSE
                DUP DE-SIZE . ." bytes"
            THEN
            CR
        THEN
        DROP
    LOOP
    ORIG-CWD TO CWD-LBA
;

: CD ( "dirname" -- )
    HAS-ARG? NOT IF ROOT-LBA TO CWD-LBA EXIT THEN
    WORD ENTER-PATH-DIR NOT IF 2DROP EXIT THEN
    DUP 0= IF 2DROP EXIT THEN
    FIND-ENTRY
    ?DUP 0= IF
        ORIG-CWD TO CWD-LBA
        ." Not found" CR EXIT
    THEN
    DUP DE-DIR? NOT IF
        DROP ORIG-CWD TO CWD-LBA
        ." Not a directory" CR EXIT
    THEN
    DE-LBA TO CWD-LBA
;

0 VALUE CAT-LBA
0 VALUE CAT-SIZE

: CAT ( "filename" -- )
    WORD ENTER-PATH-DIR NOT IF 2DROP EXIT THEN
    DUP 0= IF 2DROP ORIG-CWD TO CWD-LBA ." File not found" CR EXIT THEN
    FIND-ENTRY
    ORIG-CWD TO CWD-LBA
    ?DUP 0= IF
        ." File not found" CR EXIT
    THEN
    DUP DE-DIR? IF
        DROP ." Is a directory" CR EXIT
    THEN
    DUP DE-LBA TO CAT-LBA
    DE-SIZE TO CAT-SIZE
    CAT-SIZE 0> IF
        CAT-SIZE 0 DO
            I 512 /MOD             ( stack: offset_in_sector sector_index )
            OVER 0= IF             ( At start of a new 512-byte sector? )
                CAT-LBA + SEC-BUF SECTOR@
            ELSE
                DROP
            THEN
            SEC-BUF + C@ EMIT
        LOOP
    THEN
    CR
;

32768 ALLOT CONSTANT INC-BUF
0 VALUE INC-LBA
0 VALUE INC-SIZE
0 VALUE INC-SECTORS

: INCLUDE ( "filename" -- )
    WORD ENTER-PATH-DIR NOT IF 2DROP EXIT THEN
    DUP 0= IF 2DROP ORIG-CWD TO CWD-LBA ." File not found" CR EXIT THEN
    FIND-ENTRY
    ORIG-CWD TO CWD-LBA
    ?DUP 0= IF
        ." File not found" CR EXIT
    THEN
    DUP DE-DIR? IF
        DROP ." Is a directory" CR EXIT
    THEN
    DUP DE-LBA TO INC-LBA
    DE-SIZE TO INC-SIZE
    INC-SIZE 32768 > IF ." File too large" CR EXIT THEN
    INC-SIZE 0= IF EXIT THEN
    INC-SIZE 511 + 512 / TO INC-SECTORS
    INC-SECTORS 0 DO
        INC-LBA I +
        INC-BUF I 512 * +
        SECTOR@
    LOOP
    INC-BUF CURRKEY !
    INC-BUF INC-SIZE + BUFFTOP !
;

\ An alias for INCLUDE, because I keep making that mistake...
: LOAD ( "filename" -- )
    INCLUDE
;

: SAVE-DIR ( -- )
    4 0 DO
        CWD-LBA I +
        DIR-BUF I 512 * +
        SECTOR!
    LOOP
;

: ZERO-MEM ( addr len -- )
    0 DO
        0 OVER I + C!
    LOOP
    DROP
;
