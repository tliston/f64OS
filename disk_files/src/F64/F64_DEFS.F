\ --- CONSTANTS AND VARIABLES ---

: CONSTANT
    WORD        ( get the name (the name follows CONSTANT) )
    CREATE      ( make the dictionary entry )
    DOCOL ,     ( append DOCOL (the codeword field of this word) )
    ' LIT ,     ( append the codeword LIT )
    ,       ( append the value on the top of the stack )
    ' EXIT ,    ( append the codeword EXIT )
;

: ALLOT     ( n -- addr )
    HERE @ SWAP ( here n )
    HERE +!
;

: CELLS ( n -- n ) 8 * ;

: VARIABLE
    1 CELLS ALLOT
    WORD CREATE ( make the dictionary entry (the name follows VARIABLE) )
    DOCOL ,     ( append DOCOL (the codeword field of this word) )
    ' LIT ,     ( append the codeword LIT )
    ,       ( append the pointer to the new memory )
    ' EXIT ,    ( append the codeword EXIT )
;

\ --- VALUES ---

\ --- code compiled              - - - - --+ ---

\ --- - - - - --+ ---

: VALUE     ( n -- )
    WORD CREATE ( make the dictionary entry (the name follows VALUE) )
    DOCOL ,     ( append DOCOL )
    ' LIT ,     ( append the codeword LIT )
    ,       ( append the initial value )
    ' EXIT ,    ( append the codeword EXIT )
;

: TO IMMEDIATE  ( n -- )
    WORD        ( get the name of the value )
    FIND        ( look it up in the dictionary )
    >DFA        ( get a pointer to the first data field (the 'LIT') )
    8+      ( increment to point at the value )
    STATE @ IF  ( compiling? )
        ' LIT ,     ( compile LIT )
        ,       ( compile the address of the value )
        ' ! ,       ( compile ! )
    ELSE        ( immediate mode )
        !       ( update it straightaway )
    THEN
;

\ x +TO VAL adds x to VAL
: +TO IMMEDIATE
    WORD        ( get the name of the value )
    FIND        ( look it up in the dictionary )
    >DFA        ( get a pointer to the first data field (the 'LIT') )
    8+      ( increment to point at the value )
    STATE @ IF  ( compiling? )
        ' LIT ,     ( compile LIT )
        ,       ( compile the address of the value )
        ' +! ,      ( compile +! )
    ELSE        ( immediate mode )
        +!      ( update it straightaway )
    THEN
;

\ --- PRINTING THE DICTIONARY ---
: ID.
    8+      ( skip over the link pointer )
    DUP C@      ( get the flags/length byte )
    F_LENMASK AND   ( mask out the flags - just want the length )

    BEGIN
        DUP 0>      ( length > 0? )
    WHILE
        SWAP 1+     ( addr len -- len addr+1 )
        DUP C@      ( len addr -- len addr char | get the next character)
        EMIT        ( len addr char -- len addr | and print it)
        SWAP 1-     ( len addr -- addr len-1    | subtract one from length )
    REPEAT
    2DROP       ( len addr -- )
;

: ?HIDDEN
    8+      ( skip over the link pointer )
    C@      ( get the flags/length byte )
    F_HIDDEN AND    ( mask the F_HIDDEN flag and return it (as a truth value) )
;
: ?IMMEDIATE
    8+      ( skip over the link pointer )
    C@      ( get the flags/length byte )
    F_IMMED AND ( mask the F_IMMED flag and return it (as a truth value) )
;

: WORDS
    LATEST @    ( start at LATEST dictionary entry )
    BEGIN
        ?DUP        ( while link pointer is not null )
    WHILE
        DUP ?HIDDEN NOT IF  ( ignore hidden words )
            DUP ID.     ( but if not hidden, print the word )
            SPACE
        THEN
        @       ( dereference the link pointer - go to previous word )
    REPEAT
    CR
;

\ --- FORGET ---
: FORGET
    WORD FIND   ( find the word, gets the dictionary entry address )
    DUP @ LATEST !  ( set LATEST to point to the previous word )
    HERE !      ( and store HERE with the dictionary address )
;

\ --- DUMP ---
: DUMP ( addr len -- )
    BASE @ -ROT
    HEX

    BEGIN
        ?DUP           ( while len > 0 )
    WHILE
        OVER 8 ZU.R    ( print the address )
        SPACE
\ print up to 16 words on this line
        2DUP           ( addr len addr len )
        1- 15 AND 1+   ( addr len addr linelen )
        BEGIN
            ?DUP       ( while linelen > 0 )
        WHILE
            SWAP       ( addr len linelen addr )
            DUP C@     ( addr len linelen addr byte )
            2 ZU.R SPACE ( print the byte )
            1+ SWAP 1- ( addr len linelen addr -- addr len addr+1 linelen-1 )
        REPEAT
        DROP           ( addr len )

\ print the ASCII equivalents
        2DUP 1- 15 AND 1+ ( addr len addr linelen )
        BEGIN
            ?DUP
        WHILE
            SWAP       ( addr len linelen addr )
            DUP C@     ( addr len linelen addr byte )
            DUP 32 128 WITHIN IF ( 32 <= c < 128? )
                EMIT
            ELSE
                DROP '.' EMIT
            THEN
            1+ SWAP 1-
        REPEAT
        DROP
        CR
        DUP 1- 15 AND 1+
        TUCK
        -
        >R + R>
    REPEAT
    DROP
    BASE !
;

\ --- CASE ---
: CASE IMMEDIATE
    0       ( push 0 to mark the bottom of the stack )
;

: OF IMMEDIATE
    ' OVER ,    ( compile OVER )
    ' = ,       ( compile = )
    [COMPILE] IF    ( compile IF )
    ' DROP ,    ( compile DROP )
;

: ENDOF IMMEDIATE
    [COMPILE] ELSE  ( ENDOF is the same as ELSE )
;

: ENDCASE IMMEDIATE
    ' DROP ,    ( compile DROP )
\ keep compiling THEN until we get to our zero marker
    BEGIN
        ?DUP
    WHILE
        [COMPILE] THEN
    REPEAT
;

\ --- DECOMPILER ---
: CFA>
    LATEST @    ( start at LATEST dictionary entry )
    BEGIN
        ?DUP        ( while link pointer is not null )
    WHILE
        2DUP SWAP   ( cfa curr curr cfa )
        < IF        ( current dictionary entry < cfa? )
            NIP     ( leave curr dictionary entry on the stack )
            EXIT
        THEN
        @       ( follow link pointer back )
    REPEAT
    DROP        ( restore stack )
    0       ( sorry, nothing found )
;

: SEE
    WORD FIND   ( find the dictionary entry to decompile )
\ Now we search again, looking for the next word in the dictionary.  This
\ gives us
\ the length of the word that we will be decompiling.  (Well, mostly it
\ does).
    HERE @      ( address of the end of the last compiled word )
    LATEST @    ( word last curr )
    BEGIN
        2 PICK      ( word last curr word )
        OVER        ( word last curr word curr )
        <>      ( word last curr word<>curr? )
    WHILE           ( word last curr )
        NIP     ( word curr )
        DUP @       ( word curr prev (which becomes: word last curr) )
    REPEAT

    DROP        ( at this point, the stack is: start-of-word end-of-word )
    SWAP        ( end-of-word start-of-word )
\ begin the definition with : NAME [IMMEDIATE]
    ':' EMIT SPACE DUP ID. SPACE
    DUP ?IMMEDIATE IF ." IMMEDIATE " THEN
    >DFA

\ now we start decompiling until we hit the end of the word
    BEGIN       ( end start )
        2DUP >
    WHILE
        DUP @       ( end start codeword )

        CASE
        ' LIT OF        ( is it LIT ? )
            8 + DUP @       ( get next word which is the integer constant )
            .           ( and print it )
        ENDOF
        ' LITSTRING OF      ( is it LITSTRING ? )
            [ CHAR S ] LITERAL EMIT '"' EMIT SPACE ( print S"<space> )
            8 + DUP @       ( get the length word )
            SWAP 8 + SWAP       ( end start+4 length )
            2DUP TELL       ( print the string )
            '"' EMIT SPACE      ( finish the string with a final quote )
            + ALIGNED       ( end start+4+len, aligned )
            8 -         ( because we're about to add 4 below )
        ENDOF
        ' 0BRANCH OF        ( is it 0BRANCH ? )
            ." 0BRANCH ( "
            8 + DUP @       ( print the offset )
            .
            ." ) "
        ENDOF
        ' BRANCH OF     ( is it BRANCH ? )
            ." BRANCH ( "
            8 + DUP @       ( print the offset )
            .
            ." ) "
        ENDOF
        ' ' OF          ( is it ' (TICK) ? )
            [ CHAR ' ] LITERAL EMIT SPACE
            8 + DUP @       ( get the next codeword )
            CFA>            ( and force it to be printed as a dictionary entry )
            ID. SPACE
        ENDOF
        ' EXIT OF       ( is it EXIT? )
\ We expect the last word to be EXIT, and if it is then we don't print it
\ because EXIT is normally implied by ;.  EXIT can also appear in the middle
\ of words, and then it needs to be printed.
            2DUP            ( end start end start )
            8 +         ( end start end start+4 )
            <> IF           ( end start | we're not at the end )
                ." EXIT "
            THEN
        ENDOF
\ default case:
            DUP
            CFA>            ( look up the codeword to get the dictionary entry )
            ID. SPACE       ( and print it )
        ENDCASE

        8 +     ( end start+4 )
    REPEAT
    ';' EMIT CR
    2DROP       ( restore stack )
;

\ --- EXECUTION TOKENS ---

: :NONAME
    0 0 CREATE
    HERE @
    DOCOL ,     ( compile DOCOL (the codeword) )
    ]       ( go into compile mode )
;

: ['] IMMEDIATE
    ' LIT ,
;

\ --- EXCEPTIONS ---
: EXCEPTION-MARKER
    RDROP           ( drop the original parameter stack pointer )
    RDROP           ( drop the saved ITRSP )
    0           ( there was no exception, this is the normal return path )
;

: CATCH     ( xt -- exn? )
    ITRSP@ >R
    DSP@ 8+ >R
    ' EXCEPTION-MARKER 8+
    >R          ( ... on to the return stack so it acts like a return address )
    EXECUTE         ( execute the nested function )
;

: THROW     ( n -- )
    ?DUP IF         ( only act if the exception code <> 0 )
        RSP@            ( get return stack pointer )
        BEGIN
            DUP R0 8- <     ( RSP < R0 )
        WHILE
            DUP @           ( get the return stack entry )
            ' EXCEPTION-MARKER 8+ = IF
                8+          ( skip the EXCEPTION-MARKER on the return stack )
                RSP!            ( restore the return stack pointer )

\ Restore the parameter stack.
                DUP DUP DUP
\ doesn't coincide with the part of the stack being restored
                R>          ( get the saved parameter stack pointer | n dsp )
                8-          ( reserve space on the stack to store n )
                SWAP OVER       ( dsp n dsp )
                !           ( write n on the stack )
                DSP!
                R> ITRRSP!  ( restore the iterator stack ) 
                EXIT
            THEN
            8+
        REPEAT

\ No matching catch - print a message and restart the INTERPRETer.
        DROP

        CASE
        0 1- OF ( ABORT )
            ." ABORTED" CR
        ENDOF
\ default case
            ." UNCAUGHT THROW "
            DUP . CR
        ENDCASE
        QUIT
    THEN
;

: ABORT     ( -- )
    0 1- THROW
;

\ Print a stack trace by walking up the return stack.
: PRINT-STACK-TRACE
    RSP@                ( start at caller of this function )
    BEGIN
        DUP R0 8- <     ( RSP < R0 )
    WHILE
        DUP @           ( get the return stack entry )
        CASE
        ' EXCEPTION-MARKER 8+ OF    ( is it the exception stack frame? )
            ." CATCH ( DSP="
            8+ DUP @ U.     ( print saved stack pointer )
            ." ) "
        ENDOF
\ default case
            DUP
            CFA>            ( look up the codeword to get the dictionary entry )
            ?DUP IF         ( and print it )
                2DUP            ( dea addr dea )
                ID.         ( print word from dictionary entry )
                [ CHAR + ] LITERAL EMIT
                SWAP >DFA 8+ - .    ( print offset )
            THEN
        ENDCASE
        8+          ( move up the stack )
    REPEAT
    DROP
    CR
;

\ --- C STRINGS ---
: Z" IMMEDIATE
    STATE @ IF  ( compiling? )
        ' LITSTRING ,   ( compile LITSTRING )
        HERE @      ( save the address of the length word on the stack )
        0 ,     ( dummy length - we don't know what it is yet )
        BEGIN
            KEY         ( get next character of the string )
            DUP '"' <>
        WHILE
            HERE @ C!   ( store the character in the compiled image )
            1 HERE +!   ( increment HERE pointer by 1 byte )
        REPEAT
        0 HERE @ C! ( add the ASCII NUL byte )
        1 HERE +!
        DROP        ( drop the double quote character at the end )
        DUP     ( get the saved address of the length word )
        HERE @ SWAP -   ( calculate the length )
        8-
        SWAP !      ( and back-fill the length location )
        ALIGN
        ' DROP ,    ( compile DROP (to drop the length) )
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
        0 SWAP C!   ( store final ASCII NUL )
        HERE @      ( push the start address )
    THEN
;

: STRLEN    ( str -- len )
    DUP     ( save start address )
    BEGIN
        DUP C@ 0<>  ( zero byte found? )
    WHILE
        1+
    REPEAT

    SWAP -      ( calculate the length )
;

: CSTRING   ( addr len -- c-addr )
    SWAP OVER   ( len saddr len )
    HERE @ SWAP ( len saddr daddr len )
    CMOVE       ( len )

    HERE @ +    ( daddr+len )
    0 SWAP C!   ( store terminating NUL char )

    HERE @      ( push start address )
;

: MIN ( a b -- min ) 2DUP > IF SWAP THEN DROP ;
: MAX ( a b -- max ) 2DUP < IF SWAP THEN DROP ;
: PAGE ( -- ) CLS ;

: UNUSED ( -- n ) GET-BRK HERE @ - 8 / ;

HEX
: BYE 2000 604 OUTW ;
: REBOOT FE 64 OUTB ;
DECIMAL
