\ Extended x86-64 Encoders: 8-bit, AH, 16-bit, System, Control, Segment & String
\ Requires: XASM.F, XSYM.F, X64BASE.F, X64MEM.F

DECIMAL

\ --- 8-bit Register REX Helpers --------------------------------------

\ Emit REX (no W) if either 8-bit register >= 4 (SPL..DIL or R8B..R15B)
: REX-B8RR ( reg rm -- )
    OVER 4 >= OVER 4 >= OR IF
        RHI SWAP RHI 4 * OR 64 OR B,
    ELSE
        2DROP
    THEN
;

\ Emit REX (no W) for single 8-bit register operand if reg >= 4
: REX-B8R ( rm -- )
    DUP 4 >= IF RHI 64 OR B, ELSE DROP THEN
;

\ --- High-Byte AH Instructions (NO REX prefix!) ----------------------

: MOVI-AH   ( imm8 -- ) 180 B, B, ;
: MOV-AH-AL ( -- )      136 B, 196 B, ;
: MOV-AL-AH ( -- )      136 B, 224 B, ;
: XOR-AH-AH ( -- )      48 B, 228 B, ;
: TESTI-AH  ( imm8 -- ) 246 B, 196 B, B, ;
: LD-AH-A   ( addr -- ) 138 B, 4 SWAP MEM-ABS ;
: ST-AH-A   ( addr -- ) 136 B, 4 SWAP MEM-ABS ;

\ mov ah, [base + idx*scale + disp] (base and idx must be 0..7)
: LD-AH-X ( base idx scale disp -- )
    >R >R >R 4 SWAP R> R> R> SIB-SETUP 138 B, EMIT-SIB
;

\ --- 8-bit Register & Memory Instructions ----------------------------

: MOVB  ( dst8 src8 -- ) SWAP 2DUP REX-B8RR 136 B, MODRM-RR ;
: MOVIB ( dst8 imm8 -- ) SWAP DUP REX-B8R RLOW 176 + B, B, ;
: LDB-R ( dst64 src8 -- ) 2DUP REX-WRB 15 B, 182 B, MODRM-RR ;

\ Non-zero-extending byte loads (preserve upper bytes of register)
: LDB8 ( dst8 base disp -- )
    >R 2DUP REX-B8 138 B, R> MEM-DISP
;

: LDB8-X ( dst8 base idx scale disp -- )
    SIB-SETUP SIB-REG SIB-IDX SIB-BASE REX-RXB8 138 B, EMIT-SIB
;

: ALU8-RI ( dst8 imm8 op -- )
    >R SWAP DUP REX-B8R 128 B, R> SWAP MODRM-RR B,
;

: ADDBI ( dst8 imm8 -- ) 0 ALU8-RI ;
: ORBI  ( dst8 imm8 -- ) 1 ALU8-RI ;
: ANDBI ( dst8 imm8 -- ) 4 ALU8-RI ;
: SUBBI ( dst8 imm8 -- ) 5 ALU8-RI ;
: XORBI ( dst8 imm8 -- ) 6 ALU8-RI ;
: CMPBI ( dst8 imm8 -- ) 7 ALU8-RI ;

: CMPB   ( r1 r2 -- )     SWAP 2DUP REX-B8RR 56 B, MODRM-RR ;
: TESTB  ( r1 r2 -- )     SWAP 2DUP REX-B8RR 132 B, MODRM-RR ;
: TESTBI ( reg8 imm8 -- ) SWAP DUP REX-B8R 246 B, 0 SWAP MODRM-RR B, ;

: CMPB-RM ( reg8 base disp -- )
    >R 2DUP REX-B8 58 B, R> MEM-DISP
;

: INCB    ( reg8 -- ) DUP REX-B8R 254 B, 0 SWAP MODRM-RR ;
: DECB    ( reg8 -- ) DUP REX-B8R 254 B, 1 SWAP MODRM-RR ;
: NOTB    ( reg8 -- ) DUP REX-B8R 246 B, 2 SWAP MODRM-RR ;
: SHLB-CL ( reg8 -- ) DUP REX-B8R 210 B, 4 SWAP MODRM-RR ;

\ --- 16-bit Register & Memory Instructions (0x66 prefix) -------------

: MOVIW ( dst16 imm16 -- )
    102 B, SWAP DUP RHI IF 65 B, THEN RLOW 184 + B, W,
;

: LDW-M ( dst16 base disp -- )
    102 B, >R 2DUP REX-RB? 139 B, R> MEM-DISP
;

: STW-X ( base idx scale disp src16 -- )
    102 B, SIB-ST-SETUP SIB-REG SIB-IDX SIB-BASE REX-RXB? 137 B, EMIT-SIB
;

: ADDW ( dst16 src16 -- )
    102 B, SWAP 2DUP REX-RB? 1 B, MODRM-RR
;

: INCW ( reg16 -- )
    102 B, DUP RHI IF 65 B, THEN 255 B, 0 SWAP MODRM-RR
;

: IMULWI ( dst16 src16 imm -- )
    102 B, >R 2DUP REX-RB?
    R@ -128 128 WITHIN IF
        107 B, MODRM-RR R> B,
    ELSE
        105 B, MODRM-RR R> W,
    THEN
;

: PUSHW ( reg16 -- ) 102 B, PUSH ;
: POPW  ( reg16 -- ) 102 B, POP ;

\ --- Step 1.7: System, Control, Segment, Bit-Scan & String Ops -------

0 CONSTANT ES   1 CONSTANT CS   2 CONSTANT SS
3 CONSTANT DS   4 CONSTANT FS   5 CONSTANT GS

0 CONSTANT CR0  2 CONSTANT CR2  3 CONSTANT CR3  4 CONSTANT CR4

\ lidt [abs addr]
: LIDT-A ( addr -- ) 15 B, 1 B, 3 SWAP MEM-ABS ;

\ mov r64, crN  /  mov crN, r64
: MOV-R-CR ( dst64 cr -- )
    SWAP DUP RHI IF 65 B, THEN 15 B, 32 B, MODRM-RR
;

: MOV-CR-R ( cr src64 -- )
    DUP RHI IF 65 B, THEN 15 B, 34 B, MODRM-RR
;

\ mov sreg, r16  /  mov [abs addr], sreg
: MOV-SR-R ( sreg src16 -- )
    DUP RHI IF 65 B, THEN 142 B, MODRM-RR
;

: ST-SR-A ( addr sreg -- )
    140 B, SWAP MEM-ABS
;

: FNINIT ( -- ) 219 B, 227 B, ;
: BSF ( dst64 src64 -- ) 2DUP REX-WRB 15 B, 188 B, MODRM-RR ;

: REPE  ( -- ) 243 B, ;
: CMPSB ( -- ) 166 B, ;
: INSW  ( -- ) 102 B, 109 B, ;
: OUTSW ( -- ) 102 B, 111 B, ;

\ loop rel8 (checks [-128..127] range in Pass 2)
: _LOOP: ( addr len -- )
    226 B, _REF TARGET-PC 1+ -
    XASM-PASS 2 = IF
        DUP -128 128 WITHIN NOT IF
            ." LOOP range error: " SYM-QBUF SYM-QLEN TELL CR
            1 +TO XASM-ERRS
        THEN
    THEN
    B,
;

: LOOP: IMMEDIATE ( "name" -- )
    STATE @ IF COMPILE-WORD-STR ' _LOOP: , ELSE WORD _LOOP: THEN
;
