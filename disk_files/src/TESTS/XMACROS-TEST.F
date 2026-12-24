\ Step 1.8 end-to-end validation test:
\   Part A: XMACROS (NEXT, PUSHRSP/POPRSP, _DEFCODE/_DEFWORD/_DEFVAR/_DEFCONST/
\           _DEFCMP/_DEFTEST, IDT-ENTRY,, FIELD) + linked-list & IDT assertions
\   Part B: Live CPU execution of newly encoded instructions via CALL-NATIVE
\ Load /src/LOADER.F and /src/LOADXASM.F before running this test.

DECIMAL

0
    2 FIELD T.STAT
    8 FIELD T.RIP
    8 FIELD T.RAX
CONSTANT T.SIZE

: TEST-XMACROS
    0 TO TARGET-LINK

    LBL: DOCOL
    RSI PUSHRSP,
    RAX 8 ADDI
    RSI RAX MOV
    NEXT,

    0 S" DROP" S" DROP" _DEFCODE
        RAX POP
        NEXT,

    TF_IMMED S" [" S" LBRAC" _DEFCODE
        RAX RAX XOR.
        REF VAR_STATE RAX STQ-A
        NEXT,

    0 S" QUIT" S" QUIT" _DEFWORD
        REF DROP Q,

    0 0 S" STATE" S" STATE" _DEFVAR
    1 0 S" VERSION" S" VERSION" _DEFCONST
    E= S" =" S" EQU" _DEFCMP
    Z= S" 0=" S" ZEQU" _DEFTEST

    8 ALIGN0,
    LBL: TEST_IDT
    REF DOCOL 8 142 IDT-ENTRY,

    8 ALIGN0,
    LBL: TEST_TS
    T.SIZE ZERO,

    8 ALIGN0,
    LBL: CUR_DSP
    0 Q,
;

: T>H ( target-addr -- host-addr ) XASM-ORG - XASM-BUF + ;

0 VALUE CHK-FAILS

: ASSERT= ( actual expected addr len -- )
    2SWAP 2DUP = IF
        2DROP 2DROP
    ELSE
        ." FAIL " 2SWAP TELL ." : got " SWAP . ." expected " . CR
        1 +TO CHK-FAILS
    THEN
;

: COUNT-DICT ( -- n )
    0 TARGET-LINK
    BEGIN DUP 0<> WHILE
        SWAP 1+ SWAP
        T>H @
    REPEAT
    DROP
;

: TEST-EXEC
    LBL: FN_ENTRY
    RAX RDI BSF                \ rdi = 40 (0b101000) -> 3
    REF EX_TMP RAX STQ-A       \ [EX_TMP] = 3
    REF EX_TMP INC-A           \ [EX_TMP] = 4
    REF EX_TMP PUSH-A          \ push 4
    RAX POP                    \ rax = 4
    RCX 10 MOVI                \ loop 10x -> rax = 14
    LBL: .ADDLOOP
    RAX INC
    LOOP: .ADDLOOP
    RAX PUSH                   \ save 14
    100 MOVI-AH                \ ah = 100
    MOV-AL-AH                  \ al = 100
    RDX AL LDB-R               \ rdx = 100
    RAX POP                    \ rax = 14
    RAX RDX ADD                \ rax = 114
    RET
    8 ALIGN0,
    LBL: EX_TMP 0 Q,
;

4096 ALLOT 4096 + CONSTANT TEST-NAT-STK

: RUN-XMACROS-TESTS
    0 TO CHK-FAILS

    \ --- Part A: Cross-assemble macros at 0x1000000 (ORG 0x7C00) ---
    S" TEST-XMACROS" FIND >CFA 16777216 31744 XASM-BUILD
    0 S" PartA errors" ASSERT=

    T.SIZE 18 S" FIELD T.SIZE" ASSERT=
    COUNT-DICT 7 S" Dict word count" ASSERT=
    REF DROP T>H @ REF CODE_DROP S" DROP CFA->CODE" ASSERT=
    REF QUIT T>H @ REF DOCOL S" QUIT CFA->DOCOL" ASSERT=
    REF NAME_LBRAC T>H 8 + C@ 129 S" LBRAC TF_IMMED|1" ASSERT=
    REF TEST_IDT T>H W@ REF DOCOL 65535 AND S" IDT off_lo" ASSERT=
    REF TEST_IDT T>H 2 + W@ 8 S" IDT selector" ASSERT=
    REF TEST_IDT T>H 5 + C@ 142 S" IDT attr 0x8E" ASSERT=

    \ --- Part B: Assemble at 0x1008000 (ORG 0x1008000) and CALL-NATIVE ---
    S" TEST-EXEC" FIND >CFA 16809984 16809984 XASM-BUILD
    0 S" PartB errors" ASSERT=

    40 16809984 TEST-NAT-STK CALL-NATIVE
    114 S" CALL-NATIVE result" ASSERT=

    CHK-FAILS 0= IF
        ." ALL STEP 1.8 TESTS PASSED!" CR
    ELSE
        CHK-FAILS . ." test(s) FAILED." CR
    THEN
;

RUN-XMACROS-TESTS
