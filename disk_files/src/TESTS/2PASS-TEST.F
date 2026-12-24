DECIMAL

: TEST-2PASS
    LBL: START
    JMP: DONE            \ 5 bytes: E9 0D 00 00 00  (jumps over 13 bytes)
    LBL: MIDDLE
    REF END Q,           \ 8 bytes: forward pointer to END (0x7C13)
    REF END REF START - D, \ 4 bytes: total size = 19 (0x13)
    144 B,               \ 1 byte: NOP
    LBL: DONE
    CALL: MIDDLE         \ 5 bytes: E8 EC FF FF FF  (backward call to 7C05)
    195 B,               \ 1 byte: RET
    LBL: END
;

HEX
XT-OF TEST-2PASS 1000000 7C00 XASM-BUILD . CR
SYM-DUMP
1000000 XASM-SIZE DUMP
DECIMAL
