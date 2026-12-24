\ 64-bit Interrupt Descriptor Table (ported from kernel/idt.nasm)
\ Requires: LOADXASM.F

DECIMAL

8   CONSTANT CODE_SEG
142 CONSTANT IDT_INTR         \ 0x8E: 64-bit Interrupt Gate (clears IF)
143 CONSTANT IDT_TRAP         \ 0x8F: 64-bit Trap Gate

: IDT-DUMMIES ( count -- )
    0 DO
        REF ISR_dummy CODE_SEG IDT_TRAP IDT-ENTRY,
    LOOP
;

: EMIT-IDT
    8 ALIGN0,
    LBL: IDT_START
    \ Exceptions 0..31
    REF ISR_Division_by_Zero CODE_SEG IDT_TRAP IDT-ENTRY,   \ 0:  #DE
    5 IDT-DUMMIES                                           \ 1..5
    REF ISR_Invalid_Opcode   CODE_SEG IDT_TRAP IDT-ENTRY,   \ 6:  #UD
    6 IDT-DUMMIES                                           \ 7..12
    REF ISR_GPF              CODE_SEG IDT_TRAP IDT-ENTRY,   \ 13: #GP
    REF ISR_Page_Fault       CODE_SEG IDT_TRAP IDT-ENTRY,   \ 14: #PF
    2 IDT-DUMMIES                                           \ 15..16
    REF ISR_Alignment_Check  CODE_SEG IDT_TRAP IDT-ENTRY,   \ 17: #AC
    14 IDT-DUMMIES                                          \ 18..31

    \ Hardware IRQs 0..15 (remapped to INT 32..47)
    REF ISR_systimer         CODE_SEG IDT_INTR IDT-ENTRY,   \ 32: IRQ0 PIT
    REF ISR_keyboard         CODE_SEG IDT_INTR IDT-ENTRY,   \ 33: IRQ1 KBD
    10 IDT-DUMMIES                                          \ 34..43
    REF ISR_mouse            CODE_SEG IDT_INTR IDT-ENTRY,   \ 44: IRQ12 Mouse
    3 IDT-DUMMIES                                           \ 45..47
    LBL: IDT_END

    4 ALIGN0,
    LBL: IDTR
    LBL: .Length
    REF IDT_END REF IDT_START - 1- W,
    LBL: .Base
    REF IDT_START Q,
;
