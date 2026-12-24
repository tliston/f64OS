\ 16-bit Real Mode x86 Encoder Add-on (for Stage 1 + Stage 2 Bootloader)
\ Reuses XASM.F, XSYM.F, and mode-independent ops from X64BASE.F/X64EXT.F.
\ Requires: XASM.F, XSYM.F, X64BASE.F, X64EXT.F

DECIMAL

\ --- 16-bit Fixed-Width Branches, Calls & Far Jump -------------------

: REL16, ( target -- ) TARGET-PC 2 + - W, ;

: _JMP16:  ( addr len -- )    233 B, _REF REL16, ;
: _CALL16: ( addr len -- )    232 B, _REF REL16, ;
: _JCC16:  ( addr len cc -- ) 15 B, 128 + B, _REF REL16, ;

: JMP16: IMMEDIATE ( "name" -- )
    STATE @ IF COMPILE-WORD-STR ' _JMP16: , ELSE WORD _JMP16: THEN
;

: CALL16: IMMEDIATE ( "name" -- )
    STATE @ IF COMPILE-WORD-STR ' _CALL16: , ELSE WORD _CALL16: THEN
;

: COMPILE-JCC16 ( cc -- )
    STATE @ IF
        COMPILE-WORD-STR
        ' LIT , ,
        ' _JCC16: ,
    ELSE
        >R WORD R> _JCC16:
    THEN
;

: JB16:  IMMEDIATE 2  COMPILE-JCC16 ;
: JC16:  IMMEDIATE 2  COMPILE-JCC16 ;
: JAE16: IMMEDIATE 3  COMPILE-JCC16 ;
: JNC16: IMMEDIATE 3  COMPILE-JCC16 ;
: JE16:  IMMEDIATE 4  COMPILE-JCC16 ;
: JZ16:  IMMEDIATE 4  COMPILE-JCC16 ;
: JNE16: IMMEDIATE 5  COMPILE-JCC16 ;
: JNZ16: IMMEDIATE 5  COMPILE-JCC16 ;
: JBE16: IMMEDIATE 6  COMPILE-JCC16 ;

\ jmp seg16:off16 (EA off16 seg16) and jmp short rel8 (EB rel8)
: JMP-FAR   ( seg16 off16 -- ) 234 B, W, W, ;
: JMP-SHORT ( rel8 -- )        235 B, B, ;

\ --- Segment Override Prefixes & 16-bit ModR/M Helpers ---------------

: ES: ( -- ) 38 B, ;          \ 0x26
: DS: ( -- ) 62 B, ;          \ 0x3E

: MEM16-ABS ( reg addr16 -- ) SWAP 0 SWAP 6 MODRM W, ;
: MEM16-SI  ( reg -- )        0 SWAP 4 MODRM ;

: MEM16-DI ( reg disp -- )
    DUP 0= IF
        DROP 0 SWAP 5 MODRM
    ELSE DUP -128 128 WITHIN IF
        >R 1 SWAP 5 MODRM R> B,
    ELSE
        >R 2 SWAP 5 MODRM R> W,
    THEN THEN
;

\ --- 16-bit Register, Stack, ALU & Shift Ops (no 0x66 prefix) --------

: MOVI16  ( dst16 imm16 -- ) SWAP RLOW 184 + B, W, ;
: PUSH16  ( reg16 -- )       RLOW 80 + B, ;
: POP16   ( reg16 -- )       RLOW 88 + B, ;
: PUSH-DS ( -- )             30 B, ;
: POP-DS  ( -- )             31 B, ;
: PUSH-ES ( -- )             6 B, ;
: POP-ES  ( -- )             7 B, ;
: PUSHA   ( -- )             96 B, ;
: POPA    ( -- )             97 B, ;
: PUSHF   ( -- )             156 B, ;
: POPF    ( -- )             157 B, ;

: XOR16  ( dst16 src16 -- ) SWAP 49 B, MODRM-RR ;
: TEST16 ( r1 r2 -- )       SWAP 133 B, MODRM-RR ;
: NOT16  ( reg16 -- )       247 B, 2 SWAP MODRM-RR ;

: ALU16-RI ( dst16 imm16 op -- )
    >R SWAP
    OVER -128 128 WITHIN IF
        131 B, R> SWAP MODRM-RR B,
    ELSE
        129 B, R> SWAP MODRM-RR W,
    THEN
;

: ADDI16 ( dst16 imm16 -- ) 0 ALU16-RI ;
: SUBI16 ( dst16 imm16 -- ) 5 ALU16-RI ;
: CMPI16 ( dst16 imm16 -- ) 7 ALU16-RI ;

: SHRI16   ( reg16 imm8 -- ) SWAP 193 B, 5 SWAP MODRM-RR B, ;
: CMPBI-AH ( imm8 -- )       128 B, 252 B, B, ;

\ --- 32-bit Ops in 16-bit Mode (0x66 operand-size prefix) ------------

: MOVI32-16  ( dst32 imm32 -- ) 102 B, SWAP RLOW 184 + B, D, ;
: MOV32-16   ( dst32 src32 -- ) 102 B, SWAP 137 B, MODRM-RR ;
: PUSH32-16  ( reg32 -- )       102 B, RLOW 80 + B, ;
: POP32-16   ( reg32 -- )       102 B, RLOW 88 + B, ;
: XOR32-16   ( dst32 src32 -- ) 102 B, SWAP 49 B, MODRM-RR ;
: TEST32-16  ( r1 r2 -- )       102 B, SWAP 133 B, MODRM-RR ;
: TESTI32-16 ( reg32 imm32 -- ) 102 B, SWAP 247 B, 0 SWAP MODRM-RR D, ;
: INC32-16   ( reg32 -- )       102 B, RLOW 64 + B, ;

: ALU32-16-RI ( dst32 imm32 op -- )
    102 B, >R SWAP
    OVER -128 128 WITHIN IF
        131 B, R> SWAP MODRM-RR B,
    ELSE
        129 B, R> SWAP MODRM-RR D,
    THEN
;

: ADDI32-16 ( dst32 imm32 -- ) 0 ALU32-16-RI ;
: ORI32-16  ( dst32 imm32 -- ) 1 ALU32-16-RI ;
: CMPI32-16 ( dst32 imm32 -- ) 7 ALU32-16-RI ;

: SHLI32-16 ( reg32 imm8 -- ) 102 B, SWAP 193 B, 4 SWAP MODRM-RR B, ;
: STOSD16   ( -- )            102 B, 171 B, ;
: RDMSR     ( -- )            15 B, 50 B, ;
: WRMSR     ( -- )            15 B, 48 B, ;

\ --- 16-bit Memory Ops ([abs16], [si], [di+disp]) --------------------

: LGDT16     ( addr16 -- )         15 B, 1 B, 2 SWAP MEM16-ABS ;
: LDW16-SI   ( dst16 -- )          139 B, MEM16-SI ;
: LDB16-A    ( dst8 addr16 -- )    138 B, MEM16-ABS ;
: STB16-A    ( addr16 src8 -- )    136 B, SWAP MEM16-ABS ;
: STW16-A    ( addr16 src16 -- )   137 B, SWAP MEM16-ABS ;
: STD32-A    ( addr16 src32 -- )   102 B, 137 B, SWAP MEM16-ABS ;
: LDB16-SI   ( dst8 -- )           138 B, MEM16-SI ;
: LDB16-DI   ( dst8 -- )           138 B, 0 MEM16-DI ;
: STB16-SI   ( src8 -- )           136 B, MEM16-SI ;
: STB16-DI   ( src8 -- )           136 B, 0 MEM16-DI ;
: STBI16-SI  ( imm8 -- )           198 B, 0 MEM16-SI B, ;
: STBI16-DI  ( imm8 -- )           198 B, 0 0 MEM16-DI B, ;
: CMPBI16-DI ( imm8 -- )           128 B, 7 0 MEM16-DI B, ;
: LEA16-DI   ( dst16 disp -- )     141 B, MEM16-DI ;
: LEA32-DI   ( dst32 disp -- )     102 B, 141 B, MEM16-DI ;
: STD32-DI   ( disp src32 -- )     102 B, 137 B, SWAP MEM16-DI ;
: STDI32-DI  ( disp imm32 -- )     102 B, 199 B, SWAP 0 SWAP MEM16-DI D, ;
