\ 64-bit VGA text console driver (ported from kernel/vga.nasm)
\ Requires: LOADXASM.F

DECIMAL

753664 CONSTANT VRAM          \ 0xB8000
80     CONSTANT VGA_WIDTH
25     CONSTANT VGA_HEIGHT

0  CONSTANT VGA_COLOR_BLACK
1  CONSTANT VGA_COLOR_BLUE
2  CONSTANT VGA_COLOR_GREEN
3  CONSTANT VGA_COLOR_CYAN
4  CONSTANT VGA_COLOR_RED
5  CONSTANT VGA_COLOR_MAGENTA
6  CONSTANT VGA_COLOR_BROWN
7  CONSTANT VGA_COLOR_LIGHT_GREY
8  CONSTANT VGA_COLOR_DARK_GREY
9  CONSTANT VGA_COLOR_LIGHT_BLUE
10 CONSTANT VGA_COLOR_LIGHT_GREEN
11 CONSTANT VGA_COLOR_LIGHT_CYAN
12 CONSTANT VGA_COLOR_LIGHT_RED
13 CONSTANT VGA_COLOR_LIGHT_MAGENTA
14 CONSTANT VGA_COLOR_LIGHT_BROWN
15 CONSTANT VGA_COLOR_WHITE

HEX 199999999999999A DECIMAL CONSTANT VGA_DIV10_MAGIC

: EMIT-VGA-DATA
    LBL: con_x        0 B,
    LBL: con_y        0 B,
    LBL: blank_h      0 B,
    LBL: blank_l      0 B,
    8 ALIGN0,
    LBL: blanking     0 Q,
    LBL: emit_cap_var 0 Q,
    LBL: emit_len_var 0 Q,
;

: EMIT-VGA-CLS
    LBL: vga_CLS
    RAX PUSH  RCX PUSH  RDI PUSH  RDX PUSH
    REF blanking RAX STQ-A
    REF blank_h ST-AH-A
    REF blank_l AL STB-A
    RDI VRAM VGA_WIDTH 2 * + MOVI
    RCX 480 MOVI
    REP STOSQ
    REF con_x 0 STBI-A
    REF con_y 1 STBI-A
    \ Full-block hardware cursor via CRTC ports 0x3D4 / 0x3D5
    DX PUSHW
    DX 980 MOVIW        \ 0x3D4
    AL 10 MOVIB
    OUTB-DX
    DX INCW
    AL 0 MOVIB
    OUTB-DX
    DX 980 MOVIW
    AL 11 MOVIB
    OUTB-DX
    DX INCW
    AL 15 MOVIB
    OUTB-DX
    DX POPW
    CALL: vga_update_cursor
    RDX POP  RDI POP  RCX POP  RAX POP
    RET
;

: EMIT-VGA-CHR
    LBL: vga_print_chr
    RAX PUSH  RDX PUSH  RDI PUSH  R8 PUSH  R9 PUSH
    R8 REF emit_cap_var LDQ-A
    R8 R8 TEST
    JZ: .no_cap
    RDI REF emit_len_var LDQ-A
    RDI 32766 CMPI
    JAE: .no_cap
    AL 10 CMPBI
    JNE: .cap_store
    R8 RDI 1 0 13 STBI-X
    RDI INC
    LBL: .cap_store
    R8 RDI 1 0 AL STB-X
    RDI INC
    REF emit_len_var RDI STQ-A
    LBL: .no_cap
    R8 REF con_x LDB-A
    R9 REF con_y LDB-A
    RDI VRAM MOVI
    RDI RDI R8 2 0 LEA-X
    RAX PUSH
    RAX VGA_WIDTH 2 * MOVI
    R9 MUL1
    RDI RAX ADD
    RAX POP
    AL 10 CMPBI
    JE: .lf
    AL 8 CMPBI
    JE: .bs
    RDI 0 AX STW
    R8 INC
    R8 VGA_WIDTH CMPI
    JL: .done
    R8 R8 XOR.
    LBL: .y_bump
    R9 INC
    R9 VGA_HEIGHT CMPI
    JL: .done
    CALL: vga_scroll
    R9 VGA_HEIGHT 1- MOVI
    LBL: .done
    REF con_x R8B STB-A
    REF con_y R9B STB-A
    CALL: vga_update_cursor
    R9 POP  R8 POP  RDI POP  RDX POP  RAX POP
    RET
    LBL: .lf
    R8 0 MOVI
    JMP: .y_bump
    LBL: .bs
    R8 0 CMPI
    JNE: .bs_same_line
    R9 1 CMPI
    JE: .done
    R9 DEC
    R8 VGA_WIDTH 1- MOVI
    JMP: .bs_erase
    LBL: .bs_same_line
    R8 DEC
    LBL: .bs_erase
    AL REF blank_l LDB8-A
    REF blank_h LD-AH-A
    RDI -2 AX STW
    JMP: .done
;

: EMIT-VGA-UTILS
    LBL: vga_print_string
    RDX PUSH  RAX PUSH  RCX PUSH
    RCX RAX MOV
    LBL: .loop
    RDX RDX TEST
    JE: .done
    AL RCX 0 LDB8
    15 MOVI-AH
    CALL: vga_print_chr
    RCX INC
    RDX DEC
    JMP: .loop
    LBL: .done
    RCX POP  RAX POP  RDX POP
    RET

    LBL: vga_scroll
    RCX PUSH  RSI PUSH  RDI PUSH  RAX PUSH
    CLD
    RCX VGA_HEIGHT 2 - VGA_WIDTH 2 * * MOVI
    RSI VRAM VGA_WIDTH 4 * + MOVI
    RDI VRAM VGA_WIDTH 2 * + MOVI
    REP MOVSB
    RDI VRAM VGA_WIDTH 2 * 24 * + MOVI
    RAX REF blanking LDQ-A
    RCX 20 MOVI
    REP STOSQ
    RAX POP  RDI POP  RSI POP  RCX POP
    RET

    LBL: vga_update_cursor
    AX PUSHW  DX PUSHW
    RAX REF con_y LDB-A
    AX AX VGA_WIDTH IMULWI
    RDX REF con_x LDB-A
    AX DX ADDW
    AX PUSHW
    DX 980 MOVIW
    AL 15 MOVIB
    OUTB-DX
    DX INCW
    AX POPW
    AX PUSHW
    OUTB-DX
    DX 980 MOVIW
    AL 14 MOVIB
    OUTB-DX
    DX INCW
    AX POPW
    MOV-AL-AH
    OUTB-DX
    DX POPW  AX POPW
    RET
;

: EMIT-VGA-PRINT
    LBL: vga_print
    RAX PUSH  RCX PUSH  RDX PUSH  RSI PUSH  RDI PUSH  R8 PUSH  R9 PUSH
    R8 DEC
    R8 R8 ADD
    R9 DEC
    RDI VRAM MOVI
    RAX PUSH
    RAX VGA_WIDTH 2 * MOVI
    R9 MUL1
    R8 RAX ADD
    RAX POP
    RCX RSI 0 LDW
    RSI 2 ADDI
    LBL: .string_loop
    LODSB
    RDI R8 1 0 AX STW-X
    RDI 2 ADDI
    LOOP: .string_loop
    R9 POP  R8 POP  RDI POP  RSI POP  RDX POP  RCX POP  RAX POP
    RET

    LBL: vga_print_hex
    RCX PUSH  RSI PUSH  R10 PUSH
    RSP 24 SUBI
    RSI RSP MOV
    RSI PUSH
    RSI 0 18 STWI
    RSI 2 30768 STWI        \ "0x" little-endian (0x7830)
    RSI 19 ADDI
    RCX 16 MOVI
    LBL: .digit
    R10 PUSH
    R10 15 ANDI
    R10B 48 ADDBI
    R10B 57 CMPBI
    JBE: .nohex
    R10B 7 ADDBI
    LBL: .nohex
    RSI 0 R10B STB
    RSI DEC
    R10 POP
    R10 4 SHRI
    LOOP: .digit
    RSI POP
    CALL: vga_print
    RSP 24 ADDI
    R10 POP  RSI POP  RCX POP
    RET

    LBL: vga_print_int
    RAX PUSH  RBX PUSH  RCX PUSH  RDX PUSH  RSI PUSH  R10 PUSH  R11 PUSH
    RSP 24 SUBI
    RSI RSP MOV
    RSI 20 ADDI
    RCX RCX XOR.
    RAX PUSH
    LBL: .digit_loop
    RAX R10 MOV
    R11 VGA_DIV10_MAGIC MOVI64
    R11 MUL1
    RBX RDX MOV
    RDX RBX RBX 4 0 LEA-X
    RDX 1 SHLI
    R10 RDX SUB
    R10 48 ADDI
    RSI 0 R10B STB
    RSI DEC
    RCX INC
    R10 RBX MOV
    RBX RBX TEST
    JNZ: .digit_loop
    RSI DEC
    RSI 0 CX STW
    RAX POP
    CALL: vga_print
    RSP 24 ADDI
    R11 POP  R10 POP  RSI POP  RDX POP  RCX POP  RBX POP  RAX POP
    RET
;

: EMIT-VGA
    EMIT-VGA-DATA
    EMIT-VGA-CLS
    EMIT-VGA-CHR
    EMIT-VGA-UTILS
    EMIT-VGA-PRINT
;
