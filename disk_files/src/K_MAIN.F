\ 64-bit Kernel entrypoint, Kernel_services table, and status bar Task1
\ Ported from kernel/kernel.nasm
\ Requires: LOADXASM.F, K_VGA.F, K_IDT.F, K_ISR.F, K_PMA.F, K_TASK.F

DECIMAL

16 CONSTANT DATA_SEG
HEX
0F200F200F200F20 CONSTANT VGA_BLANK_QWORD
200000 CONSTANT F64_DATA_START
A00000 CONSTANT F64_DATA_END
DECIMAL

: EMIT-MAIN-DATA
    8 ALIGN0,
    LBL: Kernel_services
    2 Q,
    REF systimer_ticks Q,
    REF scan_ring Q,
    REF scan_ring_write_pos Q,
    REF ring_buffer_write_pos Q,
    REF ring_buffer_read_pos Q,
    REF mouse_ring Q,
    REF mouse_ring_write_pos Q,

    LBL: topline_message
    80 W,
    S" Stack:    Cells:             f64 Bare-Metal OS v1.0" BYTES,
    S"     Ticks:                   " BYTES,
;

: EMIT-MAIN-CODE
    LBL: Kernel
    REF IDTR LIDT-A

    AL 248 MOVIB              \ 0xF8: unmask IRQ0, IRQ1, IRQ2
    PIC1_DATA OUTB-IMM
    AL 239 MOVIB              \ 0xEF: unmask IRQ12 (PS/2 mouse)
    PIC2_DATA OUTB-IMM

    AX DATA_SEG MOVIW
    DS AX MOV-SR-R
    ES AX MOV-SR-R
    FS AX MOV-SR-R
    GS AX MOV-SR-R
    SS AX MOV-SR-R

    \ Enable SSE (CR0: clear EM bit 2, set MP bit 1; CR4: OSFXSR | OSXMMEXCPT)
    RAX CR0 MOV-R-CR
    RAX -5 ANDI
    RAX 2 ORI
    CR0 RAX MOV-CR-R
    RAX CR4 MOV-R-CR
    RAX 1536 ORI              \ (1 << 9) | (1 << 10)
    CR4 RAX MOV-CR-R
    FNINIT

    CALL: PMA_init
    REF stack_allocation 28672 STQI-A   \ 0x7000

    RAX VGA_BLANK_QWORD MOVI64
    CALL: vga_CLS

    RSI REF Task0 MOVI-SYM
    CALL: Create_task
    RSI REF Task1 MOVI-SYM
    CALL: Create_task

    REF active_task_slot 0 STQI-A
    RSP REF TS0 TS.rsp + LDQ-A

    \ Set PIT channel 0 to 1,000 Hz (divisor 1193 = 0x04A9)
    AL 54 MOVIB               \ 0x36
    67 OUTB-IMM               \ 0x43
    AL 169 MOVIB              \ 0xA9
    64 OUTB-IMM               \ 0x40
    AL 4 MOVIB                \ 0x04
    64 OUTB-IMM               \ 0x40
    STI

    LBL: Task0
    JMP: f64_start

    LBL: Task1
    VGA_COLOR_RED 4 LSHIFT VGA_COLOR_LIGHT_BROWN OR MOVI-AH
    R8 1 MOVI
    R9 1 MOVI
    RSI REF topline_message MOVI-SYM
    CALL: vga_print

    LBL: .loop
    VGA_COLOR_RED 4 LSHIFT VGA_COLOR_LIGHT_BROWN OR MOVI-AH
    R8 63 MOVI
    R9 1 MOVI
    R10 REF systimer_ticks LDQ-A
    CALL: vga_print_hex

    \ Print Forth Data Stack depth
    R10 REF var_S0 LDQ-A
    R10 REF cur_dsp SUB-RA
    R10 3 SHRI
    VGA_COLOR_RED 4 LSHIFT VGA_COLOR_LIGHT_BROWN OR MOVI-AH
    R8 8 MOVI
    R9 1 MOVI
    CALL: vga_print_int

    \ Print free dictionary cells
    R10 F64_DATA_END MOVI
    R10 REF var_HERE SUB-RA
    R10 3 SHRI
    VGA_COLOR_RED 4 LSHIFT VGA_COLOR_LIGHT_BROWN OR MOVI-AH
    R8 18 MOVI
    R9 1 MOVI
    CALL: vga_print_int

    CALL: Yield_task
    JMP: .loop
;

: EMIT-MAIN
    EMIT-MAIN-DATA
    EMIT-MAIN-CODE
;
