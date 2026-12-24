\ --- START OF FORTH CODE ---

: / /MOD SWAP DROP ;
: MOD /MOD DROP ;

: '\n' 10 ;
: BL 32 ; \ BL (blank) is standard FORTH word for space.

: CR '\n' EMIT ;
: SPACE BL EMIT ;

: NEGATE 0 SWAP - ;

: TRUE 1 ;
: FALSE 0 ;
: NOT 0= ;

: LITERAL IMMEDIATE
        ' LIT ,      \ compile LIT
        ,            \ compile the literal itself (from the stack)
;

: ':'
        [
        CHAR :
        ]
        LITERAL
;

: ';' [ CHAR ; ] LITERAL ;
: '(' [ CHAR ( ] LITERAL ;
: ')' [ CHAR ) ] LITERAL ;
: '"' [ CHAR " ] LITERAL ;
: 'A' [ CHAR A ] LITERAL ;
: '0' [ CHAR 0 ] LITERAL ;
: '-' [ CHAR - ] LITERAL ;
: '.' [ CHAR . ] LITERAL ;

: [COMPILE] IMMEDIATE
        WORD        \ get the next word
        FIND        \ find it in the dictionary
        >CFA        \ get its codeword
        ,           \ and compile that
;

: RECURSE IMMEDIATE
        LATEST @        \ LATEST points to the word being compiled at the moment
        >CFA            \ get the codeword
        ,               \ compile it
;

\ --- CONTROL STRUCTURES ---

: IF IMMEDIATE
        ' 0BRANCH ,     \ compile 0BRANCH
        HERE @          \ save location of the offset on the stack
        0 ,             \ compile a dummy offset
;
: THEN IMMEDIATE
        DUP
        HERE @ SWAP -
        SWAP !          \ store the offset in the back-filled location
;

: ELSE IMMEDIATE
        ' BRANCH ,      \ definite branch to just over the false-part
        HERE @          \ save location of the offset on the stack
        0 ,             \ compile a dummy offset
        SWAP            \ now back-fill the original (IF) offset
        DUP             \ same as for THEN word above
        HERE @ SWAP -
        SWAP !
;

: UNLESS IMMEDIATE
        ' NOT ,         \ compile NOT (to reverse the test)
        [COMPILE] IF    \ continue by calling the normal IF
;

: BEGIN IMMEDIATE
        HERE @          \ save location on the stack
;

: UNTIL IMMEDIATE
        ' 0BRANCH ,     \ compile 0BRANCH
        HERE @ -
        ,               \ compile the offset here
;

: AGAIN IMMEDIATE
        ' BRANCH ,      \ compile BRANCH
        HERE @ -        \ calculate the offset back
        ,               \ compile the offset here
;

: WHILE IMMEDIATE
        ' 0BRANCH ,     \ compile 0BRANCH
        HERE @          \ save location of the offset2 on the stack
        0 ,             \ compile a dummy offset2
;

: REPEAT IMMEDIATE
        ' BRANCH ,      \ compile BRANCH
        SWAP            \ get the original offset (from BEGIN)
        HERE @ - ,      \ and compile it after BRANCH
        DUP
        HERE @ SWAP -   \ calculate the offset2
        SWAP !          \ and back-fill it in the original location
;

: DO IMMEDIATE
        ' (DO) ,        \ Compile the runtime primitive
        HERE @          \ Push current address (target for jump)
;

: LOOP IMMEDIATE
        ' (LOOP) ,      \ Compile runtime primitive
        HERE @ -        \ Calculate Offset: Target (from stack) - Current HERE
        ,               \ Compile the 64-bit offset
;

: +LOOP IMMEDIATE
        ' (+LOOP) ,     \ Compile runtime primitive
        HERE @ -        \ Calculate offset
        ,               \ Compile the 64-bit offset
;

\ --- COMMENTS ---
: ( IMMEDIATE
    1               \ allowed nested parens by keeping track of depth
    BEGIN
        KEY             \ read next character
            DUP '(' = IF    \ open paren?
                DROP            \ drop the open paren
                1+              \ depth increases
            ELSE
                ')' = IF        \ close paren?
                    1-              \ depth decreases
                THEN
            THEN
        DUP 0= UNTIL
        DROP            \ drop the depth counter
;

\ Now we can nest ( ... ) as much as we want

: NIP ( x y -- y ) SWAP DROP ;
: TUCK ( x y -- y x y ) SWAP OVER ;
: PICK ( x_u ... x_1 x_0 u -- x_u ... x_1 x_0 x_u )
    1+
    8 * ( multiply by the word size )
    DSP@ +
    @
;

: SPACES ( n -- )
    BEGIN
        DUP 0>
    WHILE
        SPACE
        1-
    REPEAT
    DROP
;

: ZEROES ( n -- )
    BEGIN
        DUP 0>
    WHILE
        '0' EMIT
        1-
    REPEAT
    DROP
;

: DECIMAL ( -- ) 10 BASE ! ;
: HEX ( -- ) 16 BASE ! ;

\ --- PRINTING NUMBERS ---

\ This is the underlying recursive definition of U.

: U.        ( u -- )
    BASE @ /MOD ( width rem quot )
    ?DUP IF         ( if quotient <> 0 then )
        RECURSE     ( print the quotient )
    THEN

\ print the remainder
    DUP 10 < IF
        '0'     ( decimal digits 0..9 )
    ELSE
        10 -        ( hex and beyond digits A..Z )
        'A'
    THEN
    +
    EMIT
;

: .S        ( -- )
    DSP@        ( get current stack pointer )
    BEGIN
        DUP S0 @ <
    WHILE
        DUP @ U.    ( print the stack element )
        SPACE
        8+      ( move up )
    REPEAT
    DROP
;

\ This word returns the width (in characters) of an unsigned number in the
\ current base
: UWIDTH    ( u -- width )
    BASE @ /    ( rem quot )
    ?DUP IF     ( if quotient <> 0 then )
        RECURSE 1+  ( return 1+recursive call )
    ELSE
        1       ( return 1 )
    THEN
;

: U.R       ( u width -- )
    SWAP        ( width u )
    DUP     ( width u u )
    UWIDTH      ( width u uwidth )
    ROT     ( u uwidth width )
    SWAP -      ( u width-uwidth )
    SPACES
\ ... and then call the underlying implementation of U.
    U.
;

: ZU.R ( u width -- )
    SWAP
    DUP
    UWIDTH
    ROT
    SWAP -
\ Same as above - ZEROS won't print a negative number of zeros...
    ZEROES
    U.
;

: .R ( n width -- )
    SWAP ( width n )
    DUP 0< IF
        NEGATE ( width u )
        1      ( save flag to remember that it was negative | width u 1 )
        SWAP   ( width 1 u )
        ROT    ( 1 u width )
        1-     ( 1 u width-1 )
    ELSE
        0      ( width u 0 )
        SWAP   ( width 0 u )
        ROT    ( 0 u width )
    THEN
    SWAP   ( flag width u )
    DUP    ( flag width u u )
    UWIDTH ( flag width u uwidth )
    ROT    ( flag u uwidth width )
    SWAP - ( flag u width-uwidth )

    SPACES ( flag u )
    SWAP   ( u flag )

    IF
        '-' EMIT
    THEN
    U.
;

\ Finally we can define word . in terms of .R, with a trailing space.
: . 0 .R SPACE ;

\ The real U., note the trailing space.
: U. U. SPACE ;

\ ? fetches the integer at an address and prints it.
: ? ( addr -- ) @ . ;

\ c a b WITHIN returns true if a <= c and c < b
\ or define without ifs: OVER - >R - R>  U<
: WITHIN ( c a b - f )
    -ROT ( b c a )
    OVER ( b c a c )
    <= IF
        > IF ( b c )
            TRUE
        ELSE
            FALSE
        THEN
    ELSE
        2DROP
        FALSE
    THEN
;

\ DEPTH returns the depth of the stack.
: DEPTH ( -- n )
    S0 @ DSP@ -
    8-
;

\ Clear out the stack... handy when you don't know what the status of the
\ stack might be...
: CLEARSTACK ( ? -- )
    BEGIN
        DEPTH 0>
    WHILE
        DROP
    REPEAT
;

\ ALIGNED takes an address and rounds it up (aligns it) to the next 8 byte
\ boundary.
: ALIGNED ( addr -- addr )
    7 + 7 INVERT AND
;

\ ALIGN aligns the HERE pointer, so the next word appended will be aligned
\ properly.
: ALIGN HERE @ ALIGNED HERE ! ;

\ --- STRINGS ---
\ C, appends a byte to the current compiled word.
: C,
    HERE @ C!
    1 HERE +!
;

: S" IMMEDIATE      ( -- addr len )
    STATE @ IF  ( compiling? )
        ' LITSTRING ,   ( compile LITSTRING )
        HERE @      ( save the address of the length word on the stack )
        0 ,     ( dummy length - we don't know what it is yet )
        BEGIN
            KEY         ( get next character of the string )
            DUP '"' <>
        WHILE
            C,      ( copy character )
        REPEAT
        DROP        ( drop the double quote character at the end )
        DUP     ( get the saved address of the length word )
        HERE @ SWAP -   ( calculate the length )
        8-
        SWAP !      ( and back-fill the length location )
        ALIGN
    ELSE        ( immediate mode )
        HERE @      ( get the start address of the temporary space )
        BEGIN
            KEY
            DUP '"' <>
        WHILE
            OVER C!     ( save next character )
            1+      ( increment address )
        REPEAT
        DROP        ( drop the final " character )
        HERE @ -    ( calculate the length )
        HERE @      ( push the start address )
        SWAP        ( addr len )
    THEN
;

: ." IMMEDIATE      ( -- )
    STATE @ IF  ( compiling? )
        [COMPILE] S"    ( read the string, and compile LITSTRING, etc. )
        ' TELL ,    ( compile the final TELL )
    ELSE
        BEGIN
            KEY
            DUP '"' = IF
                DROP    ( drop the double quote character )
                EXIT    ( return from this function )
            THEN
            EMIT
        AGAIN
    THEN
;

: STR= ( a1 n1 a2 n2 -- flag )
    ROT OVER <> IF 2DROP DROP FALSE EXIT THEN
    DUP 0= IF 2DROP DROP TRUE EXIT THEN
    0 DO
        OVER I + C@  OVER I + C@  <> IF
            2DROP FALSE UNLOOP EXIT
        THEN
    LOOP
    2DROP TRUE
;
