\ x86-64 Absolute Addressing ([abs disp32]) and Memory-Operand Encoders
\ Requires: XASM.F, XSYM.F, X64BASE.F

DECIMAL

0 VALUE M-OP
0 VALUE M-IMM

\ --- Absolute & Absolute-Indexed Addressing Helpers ------------------

\ Encode [abs disp32] with reg field: mod=00, rm=4, SIB=0x25, disp32
: MEM-ABS ( reg addr32 -- )
    SWAP 0 SWAP 4 MODRM 37 B, D,
;

\ Encode [abs disp32 + idx*scale] with reg field
: SIB-ABS ( reg idx scale addr32 -- )
    >R SCALE-BITS -ROT
    SWAP 0 SWAP 4 MODRM
    5 MODRM
    R> D,
;

\ --- Indirect Memory Jump (used by Forth NEXT: RAX 0 JMP-M) ----------

\ jmp qword [base + disp]
: JMP-M ( base disp -- )
    OVER RHI IF 65 B, THEN 255 B, 4 -ROT MEM-DISP
;

\ --- Absolute Loads & Stores -----------------------------------------

\ mov r64, [abs addr]
: LDQ-A ( dst addr -- )
    SWAP DUP 0 REX-WRB 139 B, SWAP MEM-ABS
;

\ mov [abs addr], r64
: STQ-A ( addr src -- )
    DUP 0 REX-WRB 137 B, SWAP MEM-ABS
;

\ movzx r64, byte [abs addr]
: LDB-A ( dst addr -- )
    SWAP DUP 0 REX-WRB 15 B, 182 B, SWAP MEM-ABS
;

\ mov r8, byte [abs addr] (preserves upper register bytes)
: LDB8-A ( dst addr -- )
    SWAP DUP 0 REX-B8 138 B, SWAP MEM-ABS
;

\ mov byte [abs addr], r8
: STB-A ( addr src -- )
    DUP 0 REX-B8 136 B, SWAP MEM-ABS
;

\ mov word [abs addr], r16
: STW-A ( addr src -- )
    102 B, DUP 0 REX-RB? 137 B, SWAP MEM-ABS
;

\ mov qword [abs addr], imm32 (fixed 12 bytes, Pass-1/Pass-2 safe)
: STQI-A ( addr imm32 -- )
    SWAP 72 B, 199 B, 0 SWAP MEM-ABS D,
;

\ mov byte [abs addr], imm8
: STBI-A ( addr imm8 -- )
    SWAP 198 B, 0 SWAP MEM-ABS B,
;

\ mov r64, [abs addr + idx*scale] (e.g. mov r15, [TS_ARRAY + rax*8])
: LDQ-AX ( dst addr idx scale -- )
    >R >R SWAP DUP R@ 0 REX-WRXB 139 B,
    SWAP R> R> ROT
    SIB-ABS
;

\ mov r8, [abs addr + idx*scale] (e.g. mov al, [ring_buffer + rbx])
: LDB8-AX ( dst addr idx scale -- )
    >R >R SWAP DUP R@ 0 REX-RXB8 138 B,
    SWAP R> R> ROT
    SIB-ABS
;

\ --- Memory Stack Operations -----------------------------------------

\ push/pop qword [base + disp]
: PUSH-M ( base disp -- )
    OVER RHI IF 65 B, THEN 255 B, 6 -ROT MEM-DISP
;

: POP-M ( base disp -- )
    OVER RHI IF 65 B, THEN 143 B, 0 -ROT MEM-DISP
;

\ push/pop qword [abs addr]
: PUSH-A ( addr -- ) 255 B, 6 SWAP MEM-ABS ;
: POP-A  ( addr -- ) 143 B, 0 SWAP MEM-ABS ;

\ --- Memory Unary Operations -----------------------------------------

: INC-M ( base disp -- ) OVER REX-WB 255 B, 0 -ROT MEM-DISP ;
: DEC-M ( base disp -- ) OVER REX-WB 255 B, 1 -ROT MEM-DISP ;
: NOT-M ( base disp -- ) OVER REX-WB 247 B, 2 -ROT MEM-DISP ;

: INC-A ( addr -- ) 72 B, 255 B, 0 SWAP MEM-ABS ;
: DEC-A ( addr -- ) 72 B, 255 B, 1 SWAP MEM-ABS ;

\ --- Memory ALU Operations -------------------------------------------

\ [base + disp] op= src (r64)
: ALU-MR ( base disp src op -- )
    >R ROT 2DUP REX-WRB R> 8 * 1 + B, ROT MEM-DISP
;

\ [abs addr] op= src (r64)
: ALU-AR ( addr src op -- )
    >R DUP 0 REX-WRB R> 8 * 1 + B, SWAP MEM-ABS
;

\ dst (r64) op= [base + disp]
: ALU-RM ( dst base disp op -- )
    >R >R 2DUP REX-WRB R> R> 8 * 3 + B, MEM-DISP
;

\ dst (r64) op= [abs addr]
: ALU-RA ( dst addr op -- )
    >R SWAP DUP 0 REX-WRB R> 8 * 3 + B, SWAP MEM-ABS
;

\ qword [base + disp] op= imm (sign-ext imm8 or imm32)
: ALU-MI ( base disp imm op -- )
    TO M-OP TO M-IMM
    OVER REX-WB
    M-IMM -128 128 WITHIN IF
        131 B, M-OP -ROT MEM-DISP M-IMM B,
    ELSE
        129 B, M-OP -ROT MEM-DISP M-IMM D,
    THEN
;

\ qword [abs addr] op= imm (sign-ext imm8 or imm32)
: ALU-AI ( addr imm op -- )
    TO M-OP TO M-IMM
    72 B,
    M-IMM -128 128 WITHIN IF
        131 B, M-OP SWAP MEM-ABS M-IMM B,
    ELSE
        129 B, M-OP SWAP MEM-ABS M-IMM D,
    THEN
;

: ADD-MR ( base disp src -- ) 0 ALU-MR ;
: OR-MR  ( base disp src -- ) 1 ALU-MR ;
: AND-MR ( base disp src -- ) 4 ALU-MR ;
: SUB-MR ( base disp src -- ) 5 ALU-MR ;
: XOR-MR ( base disp src -- ) 6 ALU-MR ;
: CMP-MR ( base disp src -- ) 7 ALU-MR ;

: CMP-AR ( addr src -- ) 7 ALU-AR ;

: ADD-RM ( dst base disp -- ) 0 ALU-RM ;
: SUB-RM ( dst base disp -- ) 5 ALU-RM ;
: CMP-RM ( dst base disp -- ) 7 ALU-RM ;

: SUB-RA ( dst addr -- ) 5 ALU-RA ;
: CMP-RA ( dst addr -- ) 7 ALU-RA ;

: ADD-MI ( base disp imm -- ) 0 ALU-MI ;
: OR-MI  ( base disp imm -- ) 1 ALU-MI ;
: AND-MI ( base disp imm -- ) 4 ALU-MI ;
: SUB-MI ( base disp imm -- ) 5 ALU-MI ;
: XOR-MI ( base disp imm -- ) 6 ALU-MI ;
: CMP-MI ( base disp imm -- ) 7 ALU-MI ;

: ADD-AI ( addr imm -- ) 0 ALU-AI ;
: OR-AI  ( addr imm -- ) 1 ALU-AI ;
: SUB-AI ( addr imm -- ) 5 ALU-AI ;
: CMP-AI ( addr imm -- ) 7 ALU-AI ;

\ --- Specialized Byte, Dword & Multiply Memory Ops -------------------

\ cmp dword [base + disp], imm
: CMPD-MI ( base disp imm -- )
    TO M-IMM
    OVER RHI IF 65 B, THEN
    M-IMM -128 128 WITHIN IF
        131 B, 7 -ROT MEM-DISP M-IMM B,
    ELSE
        129 B, 7 -ROT MEM-DISP M-IMM D,
    THEN
;

\ cmp byte [abs addr], imm8
: CMPB-AI ( addr imm8 -- )
    SWAP 128 B, 7 SWAP MEM-ABS B,
;

\ xor byte [base + disp], imm8
: XORB-MI ( base disp imm8 -- )
    >R OVER RHI IF 65 B, THEN 128 B, 6 -ROT MEM-DISP R> B,
;

\ or/and byte [base + idx*scale + disp], r8
: ORB-X ( base idx scale disp src8 -- )
    SIB-ST-SETUP SIB-REG SIB-IDX SIB-BASE REX-RXB8 8 B, EMIT-SIB
;

: ANDB-X ( base idx scale disp src8 -- )
    SIB-ST-SETUP SIB-REG SIB-IDX SIB-BASE REX-RXB8 32 B, EMIT-SIB
;

\ mov byte [base + idx*scale + disp], imm8
: STBI-X ( base idx scale disp imm8 -- )
    >R 0 SIB-ST-SETUP
    0 SIB-IDX SIB-BASE REX-RXB? 198 B, EMIT-SIB R> B,
;

\ imul r64, [base + disp]
: IMUL-RM ( dst base disp -- )
    >R 2DUP REX-WRB 15 B, 175 B, R> MEM-DISP
;
