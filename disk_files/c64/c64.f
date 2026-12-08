( Commodore 64 emulator loader for f64OS - c64.f                            )
( Powered by floooh/chips + virtual 1541 IEC .d64 drive: /c64/c64.bin       )
(                                                                           )
( Usage:                                                                    )
(   INCLUDE /c64/c64.f                                                      )
(   C64                  boot into C64 BASIC READY.                         )
(   C64 <path>           mount .d64 on Device 8, or auto-run .prg / .tap    )
(   C64-RUN <path>       mount .d64 and auto-type LOAD "*",8,1 + RUN        )
(   C64-QUIET            toggle Sound Blaster 16 audio off for next run     )
(   C64-BORDERS          toggle C64 border view on/off for next run         )
(   C64-UNLOAD           unload this loader and free dictionary space       )
(                                                                           )
( Hotkeys inside emulator:                                                  )
(   F1..F4       C64 F1/F3/F5/F7 [Shift+F1..F4 = F2/F4/F6/F8]               )
(   F5           Reset C64                                                  )
(   F6           Type LOAD "$",8 + LIST [if .d64 mounted]                   )
(   F7           Type LOAD "*",8,1 + RUN [if .d64 mounted]                  )
(   F8           Cycle Joystick: Numpad=Joy2 / Arrows=Joy2 / Arrows=Joy1    )
(   F9           Toggle 1:1 320x200 crisp view vs scaled C64 border view    )
(   F10          Mute / unmute SID audio                                    )
(   F11          Toggle Warp [turbo] mode                                   )
(   F12          Quit cleanly back to f64OS                                 )
(   Esc          RUN/STOP  |  Tab / Left Alt = C=  |  PgUp = RESTORE [NMI]  )
(   Joystick:    Numpad 8/2/4/6 + Numpad 0 / Right Ctrl / Right Alt = Fire  )
(                                                                           )
( Memory map while C64 runs [requires QEMU -m 128M]:                        )
(   0F00000 - 0F03FFF  Sound Blaster 16 DMA ring                            )
(   1000000 - 13FFFFF  c64.bin code, data, BSS                              )
(   1400000 - 1BFFFFF  emulator work RAM [c64_t + virtual 1541 state]       )
(   1C00000 - 1FFFFFF  native stack [4 MiB]                                 )
(   2000000 - 3FFFFFF  loaded .d64 / .prg / .tap image                      )
(   4000000 - 4001FFF  basic.rom   [8 KiB]                                  )
(   4002000 - 4003FFF  kernal.rom  [8 KiB]                                  )
(   4004000 - 4004FFF  chargen.rom [4 KiB]                                  )

DECIMAL

HERE @ LATEST @
CONSTANT C64-ORIG-LATEST
CONSTANT C64-ORIG-HERE

HEX
1000000 CONSTANT C64-BASE
1400000 CONSTANT C64-WORK
2000000 CONSTANT C64-STACK
2000000 CONSTANT C64-FILE
2000000 CONSTANT C64-FILE-CAP
4000000 CONSTANT C64-BASIC
4002000 CONSTANT C64-KERNAL
4004000 CONSTANT C64-CHAR
0F00000 CONSTANT C64-DMA
DECIMAL

( Boot block for c64.bin: 15 cells. See c64/c64_main.c struct f64_c64_boot )
15 CELLS ALLOT CONSTANT C64-BOOT
: C64B! ( value index -- ) CELLS C64-BOOT + ! ;

0 VALUE C64-LD-LBA
0 VALUE C64-LD-ADDR
0 VALUE C64-FLAGS
0 VALUE C64-OPT-FLAGS
0 VALUE C64-FSIZE
0 VALUE C64-BAS-SZ
0 VALUE C64-KRN-SZ
0 VALUE C64-CHR-SZ
128 ALLOT CONSTANT C64-NAME
0 VALUE C64-NLEN

: C64-LOAD-DE ( de addr -- size )
    TO C64-LD-ADDR
    DUP DE-LBA TO C64-LD-LBA
    DE-SIZE DUP 511 + 512 /
    DUP 0> IF
        0 DO
            C64-LD-LBA I +  C64-LD-ADDR I 512 * +  SECTOR@
            I 2047 AND 0= IF 46 EMIT THEN
        LOOP
    ELSE
        DROP
    THEN
;

: C64-FIND-PATH ( addr len -- de | 0 )
    ENTER-PATH-DIR NOT IF 2DROP 0 EXIT THEN
    DUP 0= IF 2DROP ORIG-CWD TO CWD-LBA 0 EXIT THEN
    FIND-ENTRY
    ORIG-CWD TO CWD-LBA
;

: C64-ROM ( addr len dest -- size )
    >R C64-FIND-PATH ?DUP 0= IF R> DROP 0 EXIT THEN
    DUP DE-DIR? IF DROP R> DROP 0 EXIT THEN
    R> C64-LOAD-DE
;

: C64-START ( -- )
    S" /c64/c64.bin" C64-FIND-PATH ?DUP 0= IF
        ." /c64/c64.bin not found. Build with: make -C c64" CR EXIT
    THEN
    ." Loading c64.bin " C64-BASE C64-LOAD-DE DROP CR

    S" /c64/roms/basic.rom"   C64-BASIC  C64-ROM TO C64-BAS-SZ
    S" /c64/roms/kernal.rom"  C64-KERNAL C64-ROM TO C64-KRN-SZ
    S" /c64/roms/chargen.rom" C64-CHAR   C64-ROM TO C64-CHR-SZ
    C64-BAS-SZ 8192 <> C64-KRN-SZ 8192 <> OR C64-CHR-SZ 4096 <> OR IF
        ." Missing C64 ROMs in /c64/roms/ (basic.rom, kernal.rom, chargen.rom)." CR
        ." Run: python3 c64/setup_roms.py  and rebuild os.bin." CR EXIT
    THEN

    0 TO C64-FSIZE
    C64-NLEN 0> IF
        C64-NAME C64-NLEN C64-FIND-PATH ?DUP 0= IF
            ." File not found: " C64-NAME C64-NLEN TELL CR EXIT
        THEN
        DUP DE-DIR? IF DROP ." Is a directory" CR EXIT THEN
        DUP DE-SIZE C64-FILE-CAP > IF DROP ." File is too large" CR EXIT THEN
        ." Loading " C64-NAME C64-NLEN TELL SPACE
        C64-FILE C64-LOAD-DE TO C64-FSIZE CR
    THEN

    1                           0 C64B!
    KSERVICES                   1 C64B!
    C64-BASIC                   2 C64B!
    C64-BAS-SZ                  3 C64B!
    C64-KERNAL                  4 C64B!
    C64-KRN-SZ                  5 C64B!
    C64-CHAR                    6 C64B!
    C64-CHR-SZ                  7 C64B!
    C64-FILE                    8 C64B!
    C64-FSIZE                   9 C64B!
    C64-NAME                   10 C64B!
    C64-NLEN                   11 C64B!
    C64-DMA                    12 C64B!
    C64-FLAGS C64-OPT-FLAGS OR 13 C64B!
    C64-WORK                   14 C64B!

    C64-BOOT C64-BASE C64-STACK CALL-NATIVE
    CLS
    ?DUP IF
        ." C64 error: " DUP STRLEN TELL CR
    ELSE
        ." Exited Commodore 64 emulator." CR
    THEN
;

: C64-QUIET ( -- )
    C64-OPT-FLAGS 1 XOR TO C64-OPT-FLAGS
    C64-OPT-FLAGS 1 AND IF ." C64 sound: OFF" ELSE ." C64 sound: ON" THEN CR
;

: C64-BORDERS ( -- )
    C64-OPT-FLAGS 4 XOR TO C64-OPT-FLAGS
    C64-OPT-FLAGS 4 AND IF ." C64 default view: BORDERS" ELSE ." C64 default view: 1:1" THEN CR
;

: C64 ( [path] -- )
    0 TO C64-FLAGS
    HAS-ARG? IF
        WORD DUP 127 > IF DROP 127 THEN
        DUP TO C64-NLEN
        C64-NAME SWAP CMOVE
    ELSE
        0 TO C64-NLEN
    THEN
    C64-START
;

: C64-RUN ( "path" -- )
    2 TO C64-FLAGS
    WORD DUP 127 > IF DROP 127 THEN
    DUP TO C64-NLEN
    C64-NAME SWAP CMOVE
    C64-START
;

: C64-UNLOAD ( -- )
    C64-ORIG-LATEST LATEST !
    C64-ORIG-HERE   HERE !
    ." C64 unloaded (" UNUSED . ." cells free)" CR
;

." C64 emulator ready. Type C64, C64 <file.d64|.prg|.tap>, or C64-RUN <file.d64>." CR
