: RM ( "filename" -- )
    WORD ENTER-PATH-DIR NOT IF 2DROP EXIT THEN
    DUP 0= IF 2DROP ORIG-CWD TO CWD-LBA ." File not found" CR EXIT THEN
    FIND-ENTRY
    ?DUP 0= IF
        ORIG-CWD TO CWD-LBA
        ." File not found" CR EXIT
    THEN
    DUP DE-DIR? IF
        DROP ORIG-CWD TO CWD-LBA
        ." Is a directory" CR EXIT
    THEN
    32 ZERO-MEM
    SAVE-DIR
    ORIG-CWD TO CWD-LBA
;

0 VALUE CHK-LBA

: DIR-EMPTY? ( lba -- flag )
    TO CHK-LBA
    0
    4 0 DO
        CHK-LBA I + SEC-BUF SECTOR@
        16 0 DO
            SEC-BUF I 32 * + C@ 0<> IF
                1+
            THEN
        LOOP
    LOOP
    1 <=
;

: RMDIR ( "dirname" -- )
    WORD ENTER-PATH-DIR NOT IF 2DROP EXIT THEN
    DUP 0= IF 2DROP ORIG-CWD TO CWD-LBA ." Directory not found" CR EXIT THEN
    FIND-ENTRY
    ?DUP 0= IF
        ORIG-CWD TO CWD-LBA
        ." Directory not found" CR EXIT
    THEN
    DUP DE-DIR? NOT IF
        DROP ORIG-CWD TO CWD-LBA
        ." Not a directory" CR EXIT
    THEN
    DUP 1+ C@ 46 = IF ( second char is '.' -> '..' )
        DROP ORIG-CWD TO CWD-LBA
        ." Cannot remove .." CR EXIT
    THEN
    DUP DE-LBA DIR-EMPTY? NOT IF
        DROP ORIG-CWD TO CWD-LBA
        ." Directory not empty" CR EXIT
    THEN
    32 ZERO-MEM
    SAVE-DIR
    ORIG-CWD TO CWD-LBA
;

: ALLOC-SECTORS ( n -- start-lba )
    SUPER-LBA SEC-BUF SECTOR@
    SEC-BUF @                      ( stack: n start-lba )
    SWAP SEC-BUF +!                ( advance superblock high-lba by n )
    SUPER-LBA SEC-BUF SECTOR!      ( persist new high-lba to disk )
;

\ Find first empty 32-byte entry in DIR-BUF; assumes LOAD-DIR was called
: FREE-ENTRY ( -- de | 0 )
    0
    64 0 DO
        DIR-BUF I 32 * +
        DUP C@ 0= IF
            UNLOOP NIP EXIT
        THEN
        DROP
    LOOP
;

\ Zero a 32-byte entry and copy up to 16 chars of addr/len into its name
\ field
: DE-SET-NAME ( addr len de -- )
    DUP 32 ZERO-MEM
    SWAP 16 OVER < IF DROP 16 THEN     ( clamp len to max 16 )
    0 DO                               ( stack: addr de )
        OVER I + C@
        OVER I + C!
    LOOP
    2DROP
;

16 ALLOT CONSTANT MK-NAME-BUF
0 VALUE MK-LEN
0 VALUE MK-LBA
0 VALUE MK-DE

: MKDIR ( "dirname" -- )
    WORD ENTER-PATH-DIR NOT IF 2DROP EXIT THEN
    DUP 0= IF 2DROP ORIG-CWD TO CWD-LBA ." Invalid name" CR EXIT THEN
    DUP 16 > IF DROP 16 THEN
    TO MK-LEN
    MK-NAME-BUF MK-LEN CMOVE           ( Save name into MK-NAME-BUF )

    MK-NAME-BUF MK-LEN FIND-ENTRY ?DUP IF
        DROP ." Already exists" CR ORIG-CWD TO CWD-LBA EXIT
    THEN

    4 ALLOC-SECTORS TO MK-LBA          ( Allocate 4 sectors; reloads DIR-BUF )

    FREE-ENTRY ?DUP 0= IF
        ." Directory full" CR ORIG-CWD TO CWD-LBA EXIT
    THEN
    TO MK-DE

\ Initialize sectors 1..3 of the new directory to all zeros
    SEC-BUF 512 ZERO-MEM
    4 1 DO
        MK-LBA I + SEC-BUF SECTOR!
    LOOP

\ Initialize sector 0 of the new directory with '..' pointing to CWD-LBA
    46 128 OR SEC-BUF C!               ( '.' | 0x80 )
    46 SEC-BUF 1+ C!                   ( '.' )
    CWD-LBA SEC-BUF 16 + !             ( Start LBA = parent CWD-LBA )
    2048 SEC-BUF 24 + !                ( Size = 2048 )
    MK-LBA SEC-BUF SECTOR!

\ Add new directory entry to current directory and save
    MK-NAME-BUF MK-LEN MK-DE DE-SET-NAME
    MK-DE C@ 128 OR MK-DE C!           ( Set 0x80 directory flag )
    MK-LBA MK-DE 16 + !
    2048 MK-DE 24 + !
    SAVE-DIR
    ORIG-CWD TO CWD-LBA
;

0 VALUE WF-ADDR
0 VALUE WF-SIZE
0 VALUE WF-SECTORS
0 VALUE WF-LBA
0 VALUE WF-DE

: WRITE-FILE ( addr len "filename" -- )
    TO WF-SIZE
    TO WF-ADDR
    WORD ENTER-PATH-DIR NOT IF 2DROP EXIT THEN
    DUP 0= IF 2DROP ORIG-CWD TO CWD-LBA ." Invalid name" CR EXIT THEN
    DUP 16 > IF DROP 16 THEN
    TO MK-LEN
    MK-NAME-BUF MK-LEN CMOVE

\ If file already exists, remove its old directory entry first
    MK-NAME-BUF MK-LEN FIND-ENTRY ?DUP IF
        DUP DE-DIR? IF
            DROP ." Is a directory" CR ORIG-CWD TO CWD-LBA EXIT
        THEN
        32 ZERO-MEM
        SAVE-DIR
    THEN

    WF-SIZE 511 + 512 /
    DUP 0= IF DROP 1 THEN              ( Allocate at least 1 sector )
    DUP TO WF-SECTORS
    ALLOC-SECTORS TO WF-LBA

    FREE-ENTRY ?DUP 0= IF
        ." Directory full" CR ORIG-CWD TO CWD-LBA EXIT
    THEN
    TO WF-DE

\ Write file data sector by sector
    WF-SECTORS 0 DO
        SEC-BUF 512 ZERO-MEM
        WF-SIZE I 512 * -              ( Remaining bytes to write )
        DUP 512 > IF DROP 512 THEN     ( Clamp to 512 bytes for this sector )
        DUP 0> IF
            WF-ADDR I 512 * +
            SEC-BUF
            ROT                        ( stack: src dst count )
            CMOVE
        ELSE
            DROP
        THEN
        WF-LBA I + SEC-BUF SECTOR!
    LOOP

\ Populate directory entry and save
    MK-NAME-BUF MK-LEN WF-DE DE-SET-NAME
    WF-LBA WF-DE 16 + !
    WF-SIZE WF-DE 24 + !
    SAVE-DIR
    ORIG-CWD TO CWD-LBA
;

0 VALUE CP-SRC-LBA
0 VALUE CP-SIZE
0 VALUE CP-SECS
0 VALUE CP-DST-LBA
0 VALUE CP-DE

: CP ( "src" "dest" -- )
    HAS-ARG? IF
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
        DUP DE-LBA TO CP-SRC-LBA
        DE-SIZE TO CP-SIZE
        HAS-ARG? IF
            WORD ENTER-PATH-DIR NOT IF 2DROP EXIT THEN
            DUP 0= IF 2DROP ORIG-CWD to CWD-LBA ." Invalid name" CR EXIT THEN
            DUP 16 > IF DROP 16 THEN
            TO MK-LEN
            MK-NAME-BUF MK-LEN CMOVE
            MK-NAME-BUF MK-LEN FIND-ENTRY ?DUP IF
                DUP DE-DIR? IF
                    DROP ." Is a directory" CR ORIG-CWD TO CWD-LBA EXIT
                THEN
                32 ZERO-MEM
                SAVE-DIR
            THEN
            CP-SIZE 511 + 512 / DUP 0= IF
                DROP 1
            THEN
            DUP TO CP-SECS
            ALLOC-SECTORS TO CP-DST-LBA
            FREE-ENTRY ?DUP 0= IF
                ." Directory full" CR ORIG-CWD TO CWD-LBA EXIT
            THEN
            TO CP-DE
            CP-SECS 0 DO
                CP-SRC-LBA I + SEC-BUF SECTOR@
                CP-DST-LBA I + SEC-BUF SECTOR!
            LOOP
            MK-NAME-BUF MK-LEN CP-DE DE-SET-NAME
            CP-DST-LBA CP-DE 16 + !
            CP-SIZE CP-DE 24 + !
            SAVE-DIR
            ORIG-CWD TO CWD-LBA
        ELSE
            ." Usage: CP <src> <dst>" CR EXIT
        THEN
    ELSE
        ." Usage: CP <src> <dst>" CR EXIT
    THEN
;

0 VALUE MV-SRC-DIR
0 VALUE MV-DST-DIR
0 VALUE MV-SRC-OFF
0 VALUE MV-LBA
0 VALUE MV-SIZE
0 VALUE MV-ISDIR
0 VALUE MV-DE

: MV-WRITE-DE ( de -- )
    TO MV-DE
    MK-NAME-BUF MK-LEN MV-DE DE-SET-NAME
    MV-ISDIR IF MV-DE C@ 128 OR MV-DE C! THEN
    MV-LBA MV-DE 16 + !
    MV-SIZE MV-DE 24 + !
    SAVE-DIR
;

: MV ( "src" "dst" -- )
    HAS-ARG? NOT IF ." Usage: MV <src> <dst>" CR EXIT THEN
    WORD ENTER-PATH-DIR NOT IF 2DROP EXIT THEN
    DUP 0= IF 2DROP ORIG-CWD TO CWD-LBA ." File not found" CR EXIT THEN
    CWD-LBA TO MV-SRC-DIR
    FIND-ENTRY
    ORIG-CWD TO CWD-LBA
    ?DUP 0= IF ." File not found" CR EXIT THEN
    DUP DE-DIR? TO MV-ISDIR
    MV-ISDIR IF
        DUP C@ 127 AND 46 = OVER 1+ C@ 46 = AND OVER 2 + C@ 0= AND IF
            DROP ." Cannot move .." CR EXIT
        THEN
    THEN
    DUP DE-LBA TO MV-LBA
    DUP DE-SIZE TO MV-SIZE
    DIR-BUF - TO MV-SRC-OFF

    HAS-ARG? NOT IF ." Usage: MV <src> <dst>" CR EXIT THEN
    WORD ENTER-PATH-DIR NOT IF 2DROP EXIT THEN
    DUP 0= IF 2DROP ORIG-CWD TO CWD-LBA ." Invalid name" CR EXIT THEN
    DUP 16 > IF DROP 16 THEN
    TO MK-LEN
    MK-NAME-BUF MK-LEN CMOVE
    CWD-LBA TO MV-DST-DIR

    MV-ISDIR MV-DST-DIR MV-LBA = AND IF
        ." Cannot move dir into itself" CR ORIG-CWD TO CWD-LBA EXIT
    THEN

    MK-NAME-BUF MK-LEN FIND-ENTRY ?DUP IF
        DUP DIR-BUF - MV-SRC-OFF =  MV-DST-DIR MV-SRC-DIR = AND IF
            DROP ORIG-CWD TO CWD-LBA EXIT
        THEN
        DUP DE-DIR? IF
            DROP ." Is a directory" CR ORIG-CWD TO CWD-LBA EXIT
        THEN
        MV-ISDIR IF
            DROP ." Already exists" CR ORIG-CWD TO CWD-LBA EXIT
        THEN
        32 ZERO-MEM
        SAVE-DIR
    THEN

    MV-SRC-DIR MV-DST-DIR = IF
        DIR-BUF MV-SRC-OFF + MV-WRITE-DE
        ORIG-CWD TO CWD-LBA EXIT
    THEN

    FREE-ENTRY ?DUP 0= IF
        ." Directory full" CR ORIG-CWD TO CWD-LBA EXIT
    THEN
    MV-WRITE-DE

    MV-ISDIR IF
        MV-LBA SEC-BUF SECTOR@
        MV-DST-DIR SEC-BUF 16 + !
        MV-LBA SEC-BUF SECTOR!
    THEN

    MV-SRC-DIR TO CWD-LBA
    LOAD-DIR
    DIR-BUF MV-SRC-OFF + 32 ZERO-MEM
    SAVE-DIR
    ORIG-CWD TO CWD-LBA
;

: DE-PRINT-NAME ( de -- )
    16 0 DO
        DUP I + C@
        I 0= IF 127 AND THEN
        ?DUP IF EMIT THEN
    LOOP
    DROP
;

: PRINT-LBA-NAME ( child-lba -- )
    64 0 DO
        DIR-BUF I 32 * +
        DUP C@ 0<> IF
            2DUP DE-LBA = IF
                DE-PRINT-NAME
                DROP UNLOOP EXIT
            THEN
        THEN
        DROP
    LOOP
    DROP
;

: _PWD ( lba -- )
    DUP ROOT-LBA = IF DROP EXIT THEN
    DUP TO CWD-LBA
    S" .." FIND-ENTRY
    ?DUP 0= IF DROP EXIT THEN
    DE-LBA
    DUP RECURSE
    TO CWD-LBA
    LOAD-DIR
    47 EMIT
    PRINT-LBA-NAME
;

: PWD ( -- )
    CWD-LBA ROOT-LBA = IF
        47 EMIT CR EXIT
    THEN
    CWD-LBA TO ORIG-CWD
    CWD-LBA _PWD CR
    ORIG-CWD TO CWD-LBA
;

: PROMPT ( -- )
    ." f64OS: "
    CWD-LBA ROOT-LBA = IF
        47 EMIT
    ELSE
        CWD-LBA TO ORIG-CWD
        CWD-LBA _PWD
        ORIG-CWD TO CWD-LBA
    THEN
    ." > "
;

: SKIP-BUF-WS ( -- )
    BEGIN
        CURRKEY @ BUFFTOP @ < IF
            CURRKEY @ C@ 92 = IF
                BEGIN
                    1 CURRKEY +!
                    CURRKEY @ BUFFTOP @ < IF
                        CURRKEY @ C@ 10 <>
                    ELSE
                        FALSE
                    THEN
                WHILE
                REPEAT
                TRUE
            ELSE
                CURRKEY @ C@ 32 <=
            THEN
        ELSE
            FALSE
        THEN
    WHILE
        1 CURRKEY +!
    REPEAT
;

: REFILL-LINE ( -- )
    BEGIN
        SKIP-BUF-WS
        CURRKEY @ BUFFTOP @ >=
    WHILE
        PROMPT
        KEY DROP
        -1 CURRKEY +!
    REPEAT
;

: REPL-STEP ( -- )
    REFILL-LINE
    INTERPRET
;

0 VALUE TSC-PER-US
0 VALUE TSC-T0

: CALIBRATE-TSC ( -- )
    GET-TICKS BEGIN DUP GET-TICKS = WHILE REPEAT DROP   \ align to a 1 ms edge
    GET-TICKS 100 +                                     \ 100 ms = 100,000 us
    RDTSC TO TSC-T0
    BEGIN DUP GET-TICKS > WHILE REPEAT DROP
    RDTSC TSC-T0 - 100000 / TO TSC-PER-US
    TSC-PER-US U. ." cycles/us (" TSC-PER-US U. ." MHz)" CR
;

0 VALUE TIME-XT

: TIME ( ... "word" -- ... )
    WORD FIND DUP 0= IF
        DROP ." Word not found" CR EXIT
    THEN
    >CFA TO TIME-XT
    RDTSC >R
    TIME-XT EXECUTE
    RDTSC R> -
    ." Elapsed: " DUP U. ." cycles"
    TSC-PER-US ?DUP IF
        / ."  (" DUP U. ." us / " 1000 / U. ." ms)"
    ELSE
        DROP
    THEN
    CR
;

\ --- WELCOME MESSAGE ---
: WELCOME
    S" TEST-MODE" FIND NOT IF
        ." f64 version " VERSION . CR
        ." Calibrating TSC: " CALIBRATE-TSC
        UNUSED . ." cells remaining" CR
        ." Use BYE to exit" CR
        ['] REPL-STEP S" QUIT" FIND >DFA 16 + !
    THEN
;

WELCOME
HIDE WELCOME
