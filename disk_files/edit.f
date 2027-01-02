( f64OS Full-Screen Text Editor - edit.f )
DECIMAL

HERE @ LATEST @
CONSTANT ED-ORIG-LATEST
CONSTANT ED-ORIG-HERE

2048  CONSTANT ED-LINES
80    CONSTANT ED-COLS
ED-LINES ED-COLS * CONSTANT ED-MAX

ED-MAX ALLOT CONSTANT ED-BUF
ED-MAX ED-LINES + ALLOT CONSTANT ED-PACK-BUF
16     ALLOT CONSTANT ED-FNAME

\ Clipboard stuff...
256 CONSTANT ED-CLIP-MAX
ED-CLIP-MAX ED-COLS * ALLOT CONSTANT ED-CLIP
0 VALUE ED-CLIP-N

ROOT-LBA VALUE ED-DIR-LBA
0 VALUE ED-FLEN
0 VALUE ED-CX
0 VALUE ED-CY
0 VALUE ED-TOP
0 VALUE ED-DIRTY
0 VALUE ED-MSG-A
0 VALUE ED-MSG-N
0 VALUE ED-CLIP-CHAIN
0 VALUE ED-MARK-ON
0 VALUE ED-MARK-Y
0 VALUE ED-ATTR

: BLANK-MEM ( addr len -- )
    DUP 0> IF 0 DO 32 OVER I + C! LOOP THEN DROP
;

: ED-MSG ( addr len -- ) TO ED-MSG-N TO ED-MSG-A ;
: ED-LINE ( y -- addr ) ED-COLS * ED-BUF + ;
: ED-CLIP-LINE ( y -- addr ) ED-COLS * ED-CLIP + ;
: ED-ADDR ( x y -- addr ) ED-LINE + ;

: ED-CLEAR ( -- )
    ED-BUF ED-MAX BLANK-MEM
    0 TO ED-CX  0 TO ED-CY  0 TO ED-TOP  0 TO ED-DIRTY
    S" " ED-MSG
    0 TO ED-MARK-ON
    0 TO ED-CLIP-CHAIN
;

: ED-SEL-RANGE ( -- y1 y2 )
    ED-MARK-Y ED-CY 2DUP > IF SWAP THEN
;

: ED-IN-SEL? ( y -- flag )
    ED-SEL-RANGE 1+ WITHIN
;

( Length of line y excluding trailing spaces )
: ED-LLEN ( y -- len )
    ED-LINE ED-COLS
    BEGIN
        DUP 0> IF 2DUP 1- + C@ 32 = ELSE FALSE THEN
    WHILE
        1-
    REPEAT
    NIP
;

( Inverse-video status bar helpers on Row 24: 0xB8000 + 24*160 = 757504 )
0 VALUE SB-X

: SB-EMIT ( c -- )
    SB-X 80 < IF
        757504 SB-X 2 * + C!
        112 757505 SB-X 2 * + C!
        SB-X 1+ TO SB-X
    ELSE
        DROP
    THEN
;

: SB-TYPE ( addr len -- )
    DUP 0> IF 0 DO DUP I + C@ SB-EMIT LOOP THEN DROP
;

: SB-NUM ( u -- )
    10 /MOD ?DUP IF RECURSE THEN 48 + SB-EMIT
;

: ED-DRAW-STATUS ( -- )
    ED-MARK-ON 0> IF
        S" [Mark]" ED-MSG
    THEN
    0 TO SB-X
    S"  f64Edit: " SB-TYPE
    ED-FLEN 0> IF ED-FNAME ED-FLEN SB-TYPE ELSE S" [No Name]" SB-TYPE THEN
    ED-DIRTY IF S"  * " SB-TYPE ELSE S"    " SB-TYPE THEN
    S" L:" SB-TYPE ED-CY 1+ SB-NUM
    S"  C:" SB-TYPE ED-CX 1+ SB-NUM
    ED-MSG-N 0> IF S"   " SB-TYPE ED-MSG-A ED-MSG-N SB-TYPE THEN
    BEGIN SB-X 57 < WHILE 32 SB-EMIT REPEAT
    S" HOME:Save  ESC:Forth " SB-TYPE
    BEGIN SB-X 80 < WHILE 32 SB-EMIT REPEAT
;

( Render 23 viewport rows to VGA Rows 1..23: 0xB8000 + 160 = 753824 )
: ED-DRAW ( -- )
    23 0 DO
        15 TO ED-ATTR
        ED-MARK-ON 0<> IF
            ED-TOP I + ED-IN-SEL? IF
                112 TO ED-ATTR
            THEN
        THEN
        ED-TOP I + ED-LINE
        753824 I 160 * +
        80 0 DO
            OVER I + C@  OVER I 2 * + C!
            ED-ATTR OVER I 2 * + 1+ C!
        LOOP
        2DROP
    LOOP
    ED-DRAW-STATUS
    ED-CX ED-CY ED-TOP - 1+ AT-XY
;

: ED-CLAMP-SCROLL ( -- )
    ED-CY ED-TOP < IF ED-CY TO ED-TOP THEN
    ED-CY ED-TOP 22 + > IF ED-CY 22 - TO ED-TOP THEN
;

( Shift lines y+1..ED-LINES-1 up into y..ED-LINES-2 )
: ED-SHIFT-UP ( y -- )
    DUP ED-LINES 1- < IF
        ED-LINES 1- SWAP DO
            I 1+ ED-LINE I ED-LINE ED-COLS CMOVE
        LOOP
    ELSE
        DROP
    THEN
    ED-LINES 1- ED-LINE ED-COLS BLANK-MEM
;

( Shift lines y+1..ED-LINES-2 down to y+2..ED-LINES-1 )
: ED-SHIFT-DOWN ( y -- )
    ED-LINES 2 - SWAP -
    DUP 0> IF
        0 DO
            ED-LINES 2 - I - ED-LINE
            ED-LINES 1- I - ED-LINE
            ED-COLS CMOVE
        LOOP
    ELSE
        DROP
    THEN
;

( Shift y..ED-LINES-2 down to y+1..ED-LINES-1 )
: ED-OPEN-LINE ( y -- )
    DUP ED-LINES 1- SWAP -
    DUP 0> IF
        0 DO
            ED-LINES 2 - I - ED-LINE
            ED-LINES 1- I - ED-LINE
            ED-COLS CMOVE
        LOOP
    ELSE
        DROP
    THEN
    ED-LINE ED-COLS BLANK-MEM
;

: ED-COPY-LINE ( -- )
    ED-CLIP-CHAIN 0= IF
        0 TO ED-CLIP-N
    THEN
    ED-CLIP-N ED-CLIP-MAX < IF
        1 TO ED-CLIP-CHAIN
        ED-CY ED-LINE ED-CLIP-N ED-CLIP-LINE ED-COLS CMOVE
        ED-CLIP-N 1+ TO ED-CLIP-N
        S" [Copied]" ED-MSG
    THEN
;

0 VALUE ED-SEL-N

: ED-COPY ( -- )
    ED-MARK-ON 0= IF
        ED-COPY-LINE
    ELSE
        ED-SEL-RANGE
        SWAP - 1+ ED-CLIP-MAX MIN TO ED-SEL-N
        ED-SEL-N 0 DO
            ED-SEL-RANGE DROP I + ED-LINE I ED-CLIP-LINE ED-COLS CMOVE
        LOOP
        ED-SEL-N TO ED-CLIP-N
        S" [Copied]" ED-MSG
        0 TO ED-CLIP-CHAIN
        0 TO ED-MARK-ON
    THEN
;

: ED-CUT-LINE ( -- )
    ED-COPY-LINE
    ED-CY ED-SHIFT-UP
    1 TO ED-DIRTY
    S" [Cut]" ED-MSG
;

: ED-CUT ( -- )
    ED-MARK-ON 0= IF
        ED-CUT-LINE
    ELSE
        ED-COPY
        ED-CLIP-N 0 DO ED-SEL-RANGE DROP ED-SHIFT-UP LOOP
        ED-SEL-RANGE DROP TO ED-CY
        ED-CLAMP-SCROLL
        1 TO ED-DIRTY
        S" [Cut]" ED-MSG
    THEN
;

: ED-PASTE ( -- )
    ED-CLIP-N 0= IF
        S" [Clip empty]" ED-MSG EXIT
    THEN
    ED-CLIP-N 0 DO
        ED-CY I + ED-LINES < IF
            ED-CY I + ED-OPEN-LINE
            I ED-CLIP-LINE ED-CY I + ED-LINE ED-COLS CMOVE
        THEN
    LOOP
    1 TO ED-DIRTY
    ED-CLAMP-SCROLL
    S" [Pasted]" ED-MSG
;

0 VALUE ED-FIND-N
40 ALLOT CONSTANT ED-FIND-BUF
0 VALUE ED-PR-N
40 ALLOT CONSTANT ED-PR-BUF

: ED-PROMPT ( prompt-a primpt-n -- len )
    0 TO ED-PR-N
    BEGIN
    2DUP
    0 TO SB-X
    SB-TYPE
    ED-PR-N 0> IF
        ED-PR-BUF ED-PR-N SB-TYPE
    THEN
    SB-X
    BEGIN SB-X 80 < WHILE 32 SB-EMIT REPEAT
    24 AT-XY
    KEY-RAW
    DUP 27 = IF
        DROP
        2DROP -1 EXIT
    ELSE DUP 10 = OVER 13 = OR IF
        DROP
        2DROP ED-PR-N EXIT
    ELSE DUP 8 = OVER 127 = OR IF
        DROP
        ED-PR-N 0> IF
            ED-PR-N 1- TO ED-PR-N
        THEN
    ELSE DUP 32 127 WITHIN IF
        ED-PR-N 40 < IF
            ED-PR-BUF ED-PR-N + C!
            ED-PR-N 1+ TO ED-PR-N
        ELSE
            DROP
        THEN
    ELSE
        DROP
    THEN THEN THEN THEN
    AGAIN
;

: ED-MATCH-AT? ( x y -- flag )
    ED-FIND-N 0= IF
        2DROP FALSE EXIT
    THEN
    OVER ED-FIND-N + ED-COLS > IF
        2DROP
        FALSE EXIT
    THEN
    ED-ADDR
    ED-FIND-N 0 DO
        DUP I + C@ UPPER ED-FIND-BUF I + C@ UPPER <> IF
            DROP FALSE UNLOOP EXIT
        THEN
    LOOP
    DROP TRUE
;

0 VALUE ED-FIND-MATCH-LINE

: ED-FIND-IN-LINE ( start-x y -- match-x | -1 )
    DUP TO ED-FIND-MATCH-LINE    ( start-x y )
    ED-LLEN ED-FIND-N -          ( start-x max-x )
    BEGIN
        2DUP <=                  ( x max-x flag )
    WHILE
        OVER ED-FIND-MATCH-LINE  ( x max-x x y )
        ED-MATCH-AT? IF          ( x max-x )
            DROP EXIT            ( x )
        ELSE
            SWAP 1+ SWAP         ( x+1 max-x )
        THEN
    REPEAT
    2DROP -1                     ( -1 )
;

: ED-FIND-NEXT ( -- )
    ED-FIND-N 0= IF
        S" [No search]" ED-MSG EXIT
    THEN
    ED-CX 1+ ED-CY ED-FIND-IN-LINE
    DUP 0>= IF
        TO ED-CX ED-CLAMP-SCROLL S" [Found]" ED-MSG EXIT
    THEN
    DROP
    ED-CY 1+
    BEGIN
        DUP ED-LINES < WHILE
        0 OVER ED-FIND-IN-LINE
        DUP 0>= IF
            TO ED-CX TO ED-CY ED-CLAMP-SCROLL S" [Found]" ED-MSG EXIT
        THEN
        DROP 1+
    REPEAT
    DROP
    0
    BEGIN
        DUP ED-CY <= WHILE
        0 OVER ED-FIND-IN-LINE
        DUP 0>= IF
            TO ED-CX TO ED-CY ED-CLAMP-SCROLL S" [Wrapped]" ED-MSG EXIT
        THEN
        DROP 1+
    REPEAT
    DROP
    S" [Not Found]" ED-MSG
;

: ED-INS-CH ( c -- )
    79 ED-CX > IF
        79 ED-CX - 0 DO
            78 I - ED-CY ED-ADDR C@
            79 I - ED-CY ED-ADDR C!
        LOOP
    THEN
    ED-CX ED-CY ED-ADDR C!
    1 TO ED-DIRTY
    ED-CX 79 < IF ED-CX 1+ TO ED-CX THEN
;

: ED-FIND ( -- )
    S" Find:" ED-PROMPT
    DUP 0< IF DROP EXIT THEN
    DUP 0> IF
        DUP TO ED-FIND-N
        ED-PR-BUF ED-FIND-BUF ROT CMOVE
    ELSE
        DROP
    THEN
    ED-FIND-NEXT
;

: ED-GOTO-LINE ( -- )
    S" Goto line: " ED-PROMPT
    DUP 1 < IF DROP EXIT THEN
    0 SWAP
    0 DO
        ED-PR-BUF I + C@
        DUP 48 58 WITHIN IF
            48 - SWAP 10 * +
        ELSE
            DROP
        THEN
    LOOP
    DUP 1 < IF DROP 1 THEN
    DUP ED-LINES > IF DROP ED-LINES THEN
    1- TO ED-CY
    0 TO ED-CX
    ED-CLAMP-SCROLL
;

0 VALUE BS-PLEN

: _ED-BACKSPACE ( -- )
    ED-CX 0> IF
        ED-CX 1- TO ED-CX
        79 ED-CX > IF
            79 ED-CX - 0 DO
                ED-CX I + 1+ ED-CY ED-ADDR C@
                ED-CX I + ED-CY ED-ADDR C!
            LOOP
        THEN
        32 79 ED-CY ED-ADDR C!
        1 TO ED-DIRTY
    ELSE
        ED-CY 0> IF
            ED-CY 1- ED-LLEN TO BS-PLEN
            ED-COLS BS-PLEN - 0> IF
                ED-CY ED-LINE
                BS-PLEN ED-CY 1- ED-ADDR
                ED-COLS BS-PLEN - CMOVE
            THEN
            ED-CY ED-SHIFT-UP
            ED-CY 1- TO ED-CY
            BS-PLEN 79 > IF 79 ELSE BS-PLEN THEN TO ED-CX
            ED-CLAMP-SCROLL
            1 TO ED-DIRTY
        THEN
    THEN
;

0 VALUE EN-IND

: ED-INDENT ( -- n )
    0
    BEGIN
        DUP ED-CX < IF
            DUP ED-CY ED-ADDR C@ 32 =
        ELSE
            FALSE
        THEN
    WHILE
        1+
    REPEAT
;

: ED-ENTER ( -- )
    ED-CY ED-LINES 1- < IF
        ED-INDENT TO EN-IND
        ED-CY ED-SHIFT-DOWN
        ED-CY 1+ ED-LINE ED-COLS BLANK-MEM
        ED-COLS ED-CX - 0> IF
            ED-CX ED-CY ED-ADDR
            EN-IND ED-CY 1+ ED-ADDR
            ED-COLS ED-CX - ED-COLS EN-IND - MIN CMOVE
            ED-CX ED-CY ED-ADDR  ED-COLS ED-CX - BLANK-MEM
        THEN
        EN-IND TO ED-CX
        ED-CY 1+ TO ED-CY
        ED-CLAMP-SCROLL
        1 TO ED-DIRTY
    THEN
;

: ED-BACKSPACE ( -- )
    ED-CX 0>  ED-INDENT ED-CX = AND IF
        ED-CX 1- 4 MOD 1+ 0 DO _ED-BACKSPACE LOOP
    ELSE
        _ED-BACKSPACE
    THEN
;

( Load file ED-FNAME / ED-FLEN from ForthFS into ED-BUF )
0 VALUE LD-LBA
0 VALUE LD-SIZE
0 VALUE LD-X
0 VALUE LD-Y

: ED-LOAD ( -- )
    ED-CLEAR
    ED-FLEN 0= IF EXIT THEN
    CWD-LBA TO ORIG-CWD
    ED-DIR-LBA TO CWD-LBA
    ED-FNAME ED-FLEN FIND-ENTRY
    ORIG-CWD TO CWD-LBA
    ?DUP 0= IF S" [New File]" ED-MSG EXIT THEN
    DUP DE-DIR? IF DROP S" [Is a Dir]" ED-MSG EXIT THEN
    DUP DE-LBA TO LD-LBA
    DE-SIZE TO LD-SIZE
    0 TO LD-X  0 TO LD-Y
    LD-SIZE 0> IF
        LD-SIZE 0 DO
            I 512 /MOD
            OVER 0= IF LD-LBA + SEC-BUF SECTOR@ ELSE DROP THEN
            SEC-BUF + C@
            DUP 10 = IF
                DROP  0 TO LD-X
                LD-Y ED-LINES 1- < IF LD-Y 1+ TO LD-Y THEN
            ELSE DUP 13 = IF
                DROP
            ELSE
                LD-X ED-COLS < IF
                    LD-X LD-Y ED-ADDR C!
                    LD-X 1+ TO LD-X
                ELSE
                    DROP
                THEN
            THEN THEN
        LOOP
    THEN
    S" [Loaded]" ED-MSG
;

( Pack ED-BUF into ED-PACK-BUF and write to ForthFS )
0 VALUE SV-LAST
0 VALUE SV-LEN
0 VALUE SV-LL
0 VALUE SV-SECS
0 VALUE SV-LBA
0 VALUE SV-DE

: ED-SAVE ( -- )
    ED-FLEN 0= IF S" [No Filename!]" ED-MSG EXIT THEN
    0 TO SV-LAST
    ED-LINES 0 DO I ED-LLEN 0> IF I 1+ TO SV-LAST THEN LOOP
    0 TO SV-LEN
    SV-LAST 0> IF
        SV-LAST 0 DO
            I ED-LLEN TO SV-LL
            SV-LL 0> IF
                I ED-LINE ED-PACK-BUF SV-LEN + SV-LL CMOVE
                SV-LEN SV-LL + TO SV-LEN
            THEN
            10 ED-PACK-BUF SV-LEN + C!
            SV-LEN 1+ TO SV-LEN
        LOOP
    THEN
    CWD-LBA TO ORIG-CWD
    ED-DIR-LBA TO CWD-LBA
    ED-FNAME ED-FLEN FIND-ENTRY ?DUP IF
        DUP DE-DIR? IF
            DROP S" [Err: Is Dir]"
            ED-MSG ORIG-CWD TO CWD-LBA EXIT
        THEN
        32 ZERO-MEM  SAVE-DIR
    THEN
    SV-LEN 511 + 512 /  DUP 0= IF DROP 1 THEN
    DUP TO SV-SECS  ALLOC-SECTORS TO SV-LBA
    FREE-ENTRY ?DUP 0= IF S" [Dir Full!]" ED-MSG ORIG-CWD TO CWD-LBA EXIT THEN
    TO SV-DE
    SV-SECS 0 DO
        SEC-BUF 512 ZERO-MEM
        SV-LEN I 512 * -  DUP 512 > IF DROP 512 THEN
        DUP 0> IF
            ED-PACK-BUF I 512 * +  SEC-BUF  ROT  CMOVE
        ELSE
            DROP
        THEN
        SV-LBA I + SEC-BUF SECTOR!
    LOOP
    ED-FNAME ED-FLEN SV-DE DE-SET-NAME
    SV-LBA SV-DE 16 + !
    SV-LEN SV-DE 24 + !
    SAVE-DIR
    ORIG-CWD TO CWD-LBA
    0 TO ED-DIRTY
    S" [Saved]" ED-MSG
;

: SAVE ( -- ) ED-SAVE ." Saved " ED-FNAME ED-FLEN TELL CR ;

: EDIT-UNLOAD ( -- )
    ED-ORIG-LATEST LATEST !
    ED-ORIG-HERE   HERE !
    ." f64Edit unloaded (" UNUSED . ." cells free)" CR
;

( Main Full-Screen Editor Loop )
: FE ( -- )
    BEGIN
        ED-DRAW
        KEY-RAW
        S" " ED-MSG
        DUP 27 = IF
            DROP
            ED-MARK-ON 0= IF
                CLS
                ." Exited. FE:resume SAVE:save EDIT-UNLOAD:unload" CR
                EXIT
            ELSE
                0 TO ED-MARK-ON
                0 TO ED-CLIP-CHAIN
            THEN
        ELSE DUP 3 = IF          \ CTRL-C
            DROP ED-COPY
        ELSE DUP 24 = IF         \ CTRL-X
            DROP ED-CUT
        ELSE DUP 2 = IF          \ CTRL-B
            DROP
            ED-MARK-ON 0> IF
                0 TO ED-MARK-ON
                0 TO ED-CLIP-CHAIN
            ELSE
                1 TO ED-MARK-ON
            THEN
            ED-CY TO ED-MARK-Y
        ELSE
            0 TO ED-CLIP-CHAIN
            DUP 22 = IF         \ CTRL-V
                DROP ED-PASTE
            ELSE DUP 6 = IF     \ CTRL-F
                DROP ED-FIND
            ELSE DUP 14 = IF    \ CTRL-G
                DROP ED-FIND-NEXT
            ELSE DUP 7 = IF
                DROP ED-GOTO-LINE
            ELSE DUP 9 = IF
                DROP 4 0 DO 32 ED-INS-CH LOOP
            ELSE DUP 19 = IF
                DROP ED-SAVE
            ELSE DUP 128 = IF
                DROP ED-CY 0> IF
                    ED-CY 1- TO ED-CY ED-CLAMP-SCROLL
                THEN
            ELSE DUP 129 = IF
                DROP ED-CY ED-LINES 1- < IF
                    ED-CY 1+ TO ED-CY ED-CLAMP-SCROLL
                THEN
            ELSE DUP 130 = IF
                DROP
                ED-CX 0> IF
                    ED-CX 1- TO ED-CX
                ELSE ED-CY 0> IF
                    ED-CY 1- TO ED-CY
                    ED-CY ED-LLEN DUP 79 > IF
                        DROP 79
                    THEN
                    TO ED-CX
                    ED-CLAMP-SCROLL
                THEN THEN
            ELSE DUP 131 = IF
                DROP
                ED-CX 79 < IF
                    ED-CX 1+ TO ED-CX
                ELSE ED-CY ED-LINES 1- < IF
                    0 TO ED-CX  ED-CY 1+ TO ED-CY  ED-CLAMP-SCROLL
                THEN THEN
            ELSE DUP 132 = IF
                DROP ED-CY 22 > IF
                    ED-CY 22 - TO ED-CY ELSE 0 TO ED-CY
                THEN
                ED-CLAMP-SCROLL
            ELSE DUP 133 = IF
                DROP ED-CY 22 + DUP ED-LINES 1- > IF
                    DROP ED-LINES 1-
                THEN
                TO ED-CY ED-CLAMP-SCROLL
            ELSE DUP 8 = OVER 127 = OR IF
                DROP ED-BACKSPACE
            ELSE DUP 10 = OVER 13 = OR IF
                DROP ED-ENTER
            ELSE DUP 32 127 WITHIN IF
                ED-INS-CH
            ELSE
                DROP
            THEN THEN THEN THEN THEN
            THEN THEN THEN THEN THEN
            THEN THEN THEN THEN THEN
            THEN THEN THEN THEN
        AGAIN
;

: EDIT ( "filename" -- )
    WORD ENTER-PATH-DIR NOT IF 2DROP EXIT THEN
    DUP 0= IF 2DROP ORIG-CWD TO CWD-LBA ." Invalid filename" CR EXIT THEN
    CWD-LBA TO ED-DIR-LBA
    ORIG-CWD TO CWD-LBA
    DUP 16 > IF DROP 16 THEN
    TO ED-FLEN
    ED-FNAME ED-FLEN CMOVE
    ED-LOAD
    FE
;

." Editor loaded. Type EDIT <file> or EDIT-UNLOAD to restore." CR
