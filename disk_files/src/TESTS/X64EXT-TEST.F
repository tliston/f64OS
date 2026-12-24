\ Steps 1.6 + 1.7 verification test: 8-bit, AH, 16-bit, system, CR, sreg, string
\ Load /src/LOADER.F and /src/LOADXASM.F before running this test.

DECIMAL

: TEST-X64EXT
    LBL: EXT_START

    \ High-byte AH ops (no REX!)
    15 MOVI-AH
    MOV-AH-AL
    MOV-AL-AH
    XOR-AH-AH
    32 TESTI-AH
    REF VAR_B LD-AH-A
    REF VAR_B ST-AH-A
    RSI RDX 1 0 LD-AH-X

    \ 8-bit reg & memory ops
    AL R10B MOVB
    AL 32 MOVIB
    RAX AL LDB-R
    AL RDX 8 LDB8
    AL RBX RAX 1 0 LDB8-X
    R10B 48 ADDBI
    AL 15 ANDBI
    AL 224 ORBI
    AL 32 SUBBI
    AL 8 CMPBI
    BL. DL CMPB
    AL AL TESTB
    AL 128 TESTBI
    BL. RDI 0 CMPB-RM
    BL. INCB
    DL NOTB
    DL SHLB-CL

    \ 16-bit reg & memory ops
    DX 503 MOVIW              \ 0x1F7
    AX RBX 0 LDW-M
    RDI R8 1 0 AX STW-X
    AX DX ADDW
    DX INCW
    AX AX 80 IMULWI
    AX PUSHW
    DX POPW

    \ Step 1.7: System, CR, sreg, BSF, string & LOOP
    REF VAR_IDTR LIDT-A
    RAX CR0 MOV-R-CR
    R11 CR2 MOV-R-CR
    CR0 RAX MOV-CR-R
    CR4 RAX MOV-CR-R
    DS AX MOV-SR-R
    SS AX MOV-SR-R
    REF VAR_CS CS ST-SR-A
    FNINIT
    RAX RAX BSF
    REPE CMPSB
    REP INSW
    REP OUTSW

    LBL: .L1
    NOP
    LOOP: .L1
    RET

    8 ALIGN0,
    LBL: VAR_B    0 B,
    8 ALIGN0,
    LBL: VAR_IDTR 0 Q,
    LBL: VAR_CS   0 Q,
;

HEX
S" TEST-X64EXT" FIND >CFA 1000000 7C00 XASM-BUILD
." Errors: " . CR
." Size: 0x" XASM-SIZE U. CR
SYM-DUMP
1000000 XASM-SIZE DUMP
DECIMAL
