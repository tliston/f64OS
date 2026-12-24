\ Step 1.5 verification test: core + [abs] + memory-operand instructions
\ Load /src/LOADER.F and /src/LOADXASM.F before running this test.

DECIMAL

: TEST-X64MEM
    LBL: CODE_START
    \ NEXT macro sequence: mov [cur_dsp], rsp; mov rax, [rsi]; add rsi, 8; jmp [rax]
    REF VAR_DSP RSP STQ-A
    RAX RSI 0 LDQ
    RSI 8 ADDI
    RAX 0 JMP-M

    \ Absolute loads/stores/indexed
    R10 REF VAR_DSP LDQ-A
    RBX REF VAR_BYTE LDB-A
    AL  REF VAR_BYTE LDB8-A
    REF VAR_BYTE R8B STB-A
    753716 AX STW-A          \ 0xB8034
    REF VAR_DSP 28672 STQI-A \ 0x7000
    REF VAR_BYTE 1 STBI-A
    R15 REF VAR_TBL RAX 8 LDQ-AX
    AL  REF VAR_RING RBX 1 LDB8-AX

    \ Memory stack & unary ops
    R15 144 PUSH-M
    R15 144 POP-M
    REF VAR_DSP PUSH-A
    REF VAR_DSP POP-A
    RSP 0 INC-M
    RSP 0 DEC-M
    RSP 0 NOT-M
    REF VAR_DSP INC-A

    \ Memory ALU & multiply ops
    RSP 0 RAX ADD-MR
    REF VAR_DSP RAX CMP-AR
    RSI RSI 0 ADD-RM
    R10 REF VAR_DSP SUB-RA
    RSP 0 8 ADD-MI
    REF VAR_DSP 4096 SUB-AI
    RSI 16 1 CMPD-MI
    REF VAR_BYTE 1 CMPB-AI
    RDI 0 128 XORB-MI        \ 0x80
    RCX RAX 1 0 DL ORB-X
    RCX RAX 1 0 DL ANDB-X
    R8 RDI 1 0 13 STBI-X
    RAX RSP 0 IMUL-RM

    \ Fixed-width symbol immediate ALU & RIP-relative LEA
    RDI REF VAR_RING CMPI32
    RSI LEA-LBL: VAR_TBL
    RET

    8 ALIGN0,
    LBL: VAR_DSP   0 Q,
    LBL: VAR_BYTE  0 B,
    8 ALIGN0,
    LBL: VAR_TBL   0 Q,
    LBL: VAR_RING  0 Q,
;

HEX
S" TEST-X64MEM" FIND >CFA 1000000 7C00 XASM-BUILD
." Errors: " . CR
." Size: 0x" XASM-SIZE U. CR
SYM-DUMP
1000000 XASM-SIZE DUMP
DECIMAL
