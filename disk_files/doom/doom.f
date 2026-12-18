( DOOM loader for f64OS                                                  )
( Usage:  CD doom   INCLUDE doom.f   DOOM                               )
( Needs:  doom.bin, an IWAD file in this directory, and QEMU -m 128M    )
(                                                                       )
( Memory map while DOOM runs:                                           )
(   1000000 - 1BFFFFF  doom.bin code, data, and BSS                     )
(   1C00000 - 1FFFFFF  DOOM stack, 4 MiB, grows down from 2000000       )
(   2000000 - ...      IWAD file                                        )
(   after IWAD - 6FFFFFF  heap for malloc                               )
(   F00000 - F03FFF    Sound Blaster DMA buffer, below 16 MiB           )

HERE @ LATEST @
CONSTANT DOOM-ORIG-LATEST
CONSTANT DOOM-ORIG-HERE

HEX
1000000 CONSTANT DOOM-BASE
1C00000 CONSTANT DOOM-LIMIT
2000000 CONSTANT DOOM-STACK
2000000 CONSTANT WAD-BASE
7000000 CONSTANT HEAP-END
F00000 CONSTANT DMA-BASE
DECIMAL

( Boot block for doom.bin: 11 cells. See doom/f64/include/f64.h )
11 CELLS ALLOT CONSTANT DOOM-BOOT
: BOOT! ( value index -- ) CELLS DOOM-BOOT + ! ;

0 VALUE LD-LBA
0 VALUE LD-ADDR

( Read the file of directory entry de to addr. Shows one dot per 1 MiB. )
: LOAD-DE ( de addr -- size )
    TO LD-ADDR
    DUP DE-LBA TO LD-LBA
    DE-SIZE DUP 511 + 512 /
    DUP 0> IF
        0 DO
            LD-LBA I +  LD-ADDR I 512 * +  SECTOR@
            I 2047 AND 0= IF '.' EMIT THEN
        LOOP
    ELSE
        DROP
    THEN
;

0 VALUE WAD-DE
0 VALUE WAD-NAME
0 VALUE WAD-LEN
0 VALUE WAD-SIZE

( Use the IWAD addr len if it is in this directory and no IWAD is found yet )
: TRY-WAD ( addr len -- )
    WAD-DE IF 2DROP EXIT THEN
    2DUP FIND-ENTRY ?DUP IF
        TO WAD-DE TO WAD-LEN TO WAD-NAME
    ELSE
        2DROP
    THEN
;

: FIND-WAD ( -- )
    0 TO WAD-DE
    S" doom1.wad" TRY-WAD
    S" doom.wad" TRY-WAD
    S" doomu.wad" TRY-WAD
    S" doom2.wad" TRY-WAD
    S" plutonia.wad" TRY-WAD
    S" tnt.wad" TRY-WAD
    S" freedoom1.wad" TRY-WAD
    S" freedoom2.wad" TRY-WAD
    S" freedm.wad" TRY-WAD
;

: DOOM-UNLOAD ( -- )
    DOOM-ORIG-LATEST LATEST !
    DOOM-ORIG-HERE   HERE !
    ." DOOM unloaded (" UNUSED . ." cells free)" CR
;

64 ALLOT CONSTANT WAD-BUF
0 VALUE WAD-DIR

( Resolve path to a WAD entry; stores basename in WAD-BUF and dir in WAD-DIR )
: DOOM-FIND-WAD ( addr len -- de | 0 )
    ENTER-PATH-DIR NOT IF 2DROP 0 EXIT THEN
    DUP 0= IF 2DROP ORIG-CWD TO CWD-LBA 0 EXIT THEN
    DUP 63 > IF DROP 63 THEN
    2DUP WAD-BUF SWAP CMOVE
    WAD-BUF OVER TO WAD-LEN TO WAD-NAME
    CWD-LBA TO WAD-DIR
    FIND-ENTRY
    ORIG-CWD TO CWD-LBA
;

( Shared launcher once WAD-DE, WAD-NAME, WAD-LEN, and WAD-DIR are set )
: DOOM-START ( -- )
    WAD-DE 0= IF
        ." IWAD not found." CR EXIT
    THEN
    WAD-DE DE-DIR? IF
        ." Is a directory." CR EXIT
    THEN
    S" doom.bin" FIND-ENTRY ?DUP 0= IF
        S" /doom/doom.bin" ENTER-PATH-DIR IF
            FIND-ENTRY ORIG-CWD TO CWD-LBA
        ELSE
            2DROP 0
        THEN
    THEN
    ?DUP 0= IF
        ." doom.bin not found. Build it with: make -C doom" CR
        EXIT
    THEN
    ." Loading doom.bin " DOOM-BASE LOAD-DE DROP CR
    ." Loading " WAD-NAME WAD-LEN TELL SPACE
    WAD-DE WAD-BASE LOAD-DE TO WAD-SIZE CR

    1                  0 BOOT!
    KSERVICES          1 BOOT!
    WAD-BASE           2 BOOT!
    WAD-SIZE           3 BOOT!
    WAD-NAME           4 BOOT!
    WAD-LEN            5 BOOT!
    WAD-BASE WAD-SIZE + 1048575 + 1048575 INVERT AND
                       6 BOOT!
    HEAP-END           7 BOOT!
    DOOM-LIMIT         8 BOOT!
    DMA-BASE           9 BOOT!
    WAD-DIR           10 BOOT!     ( savegames and config go in WAD directory )

    DOOM-BOOT DOOM-BASE DOOM-STACK CALL-NATIVE
    ?DUP IF
        ." DOOM error: " DUP STRLEN TELL CR
    THEN
;

: DOOM ( -- )
    CWD-LBA TO WAD-DIR
    FIND-WAD
    WAD-DE 0= IF
        ." No IWAD found. Put doom1.wad or freedoom1.wad in this directory." CR
        EXIT
    THEN
    DOOM-START
;

: DOOM-LOAD ( "path" -- )
    WORD DOOM-FIND-WAD TO WAD-DE
    DOOM-START
;

." DOOM loader ready. Type DOOM or DOOM-LOAD <wadfile> to play." CR
