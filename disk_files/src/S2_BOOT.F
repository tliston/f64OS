\ Stage 2 Bootloader (16-bit Real Mode -> 64-bit Long Mode)
\ Ported from stage2/{bootstage2,e280_mapping,a20,paging,pic,longmode}.nasm
\ Requires: LOADXASM.F, K_IDT.F, K_ISR.F, K_PMA.F

DECIMAL

1   CONSTANT PAGE_PRESENT     \ Bit 0
2   CONSTANT PAGE_WRITE       \ Bit 1
128 CONSTANT PAGE_PS          \ Bit 7 (2 MiB page)

1   CONSTANT ICW1_ICW4
16  CONSTANT ICW1_INIT
1   CONSTANT ICW4_8086

HEX
00209A0000000000 CONSTANT GDT_CODE64
0000920000000000 CONSTANT GDT_DATA64
534D4150 CONSTANT SMAP_SIG
80000000 CONSTANT CPUID_EXT0
80000001 CONSTANT CPUID_EXT1
20000000 CONSTANT LM_CAP_BIT
C0000080 CONSTANT MSR_EFER
80000001 CONSTANT CR0_PG_PE
DECIMAL

: EMIT-STAGE2-MAIN
    LBL: stage2_start
    LBL: stage2_message
    S" Entering Stage 2..." LSTR,
    LBL: longmode_supported_message
    S" Long mode is supported." LSTR,
    LBL: longmode_not_supported_message
    S" Long mode is not supported." LSTR,

    LBL: Stage2_entrypoint
    SI REF stage2_message MOVI16
    CALL16: Real_mode_println
    CALL16: Get_E820_map
    CALL16: Is_longmode_supported
    EAX EAX TEST32-16
    JZ16: .long_mode_not_supported
    SI REF longmode_supported_message MOVI16
    CALL16: Real_mode_println
    CALL16: Enable_A20
    CALL16: Prepare_paging
    CALL16: Remap_PIC
    CALL16: Enter_long_mode
    LBL: .long_mode_not_supported
    SI REF longmode_not_supported_message MOVI16
    CALL16: Real_mode_println
    LBL: .halt
    HLT
    JMP16: .halt
;

: EMIT-STAGE2-E820
    LBL: e820_mmap_entries  0 B,
    LBL: e820_mmap_buffer   2560 ZERO,       \ 128 * 20 bytes

    LBL: Get_E820_map
    PUSHA
    PUSH-ES
    EBX EBX XOR32-16
    DI REF e820_mmap_buffer MOVI16
    AX AX XOR16
    ES AX MOV-SR-R
    LBL: .next_entry
    EAX 59424 MOVI32-16       \ 0xE820
    EDX SMAP_SIG MOVI32-16
    ECX 20 MOVI32-16
    REF e820_mmap_entries EBX STD32-A
    21 INT                    \ INT 0x15
    JC16: .done
    EAX SMAP_SIG CMPI32-16
    JNE16: .done
    EBX EBX TEST32-16
    JE16: .done
    DI 20 ADDI16
    EBX 128 CMPI32-16
    JAE16: .done
    JMP16: .next_entry
    LBL: .done
    POP-ES
    POPA
    RET
;

: EMIT-STAGE2-A20
    LBL: a20_enabled_message  S" A20 is enabled." LSTR,
    LBL: a20_disabled_message S" A20 is disabled." LSTR,
    LBL: a20_trying_bios      S" Trying to enable A20 using BIOS..." LSTR,
    LBL: a20_trying_keyb
    S" Trying to enable A20 using Keyboard Controller..." LSTR,
    LBL: a20_trying_io92
    S" Trying to enable A20 using IO port 92..." LSTR,

    LBL: Enable_A20
    CALL16: Check_A20
    AX AX TEST16
    JNZ16: .end
    SI REF a20_trying_bios MOVI16
    CALL16: Real_mode_println
    CALL16: Enable_A20_using_BIOS
    CALL16: Check_A20
    AX AX TEST16
    JNZ16: .end
    SI REF a20_trying_keyb MOVI16
    CALL16: Real_mode_println
    CALL16: Enable_A20_using_Keyboard_Controller
    CALL16: Check_A20
    AX AX TEST16
    JNZ16: .end
    SI REF a20_trying_io92 MOVI16
    CALL16: Real_mode_println
    CALL16: Enable_A20_using_IO_port_92
    CALL16: Check_A20
    AX AX TEST16
    JNZ16: .end
    LBL: .halt
    HLT
    JMP16: .halt
    LBL: .end
    RET

    LBL: Check_A20
    CALL16: Real_mode_check_A20
    AX AX TEST16
    JNZ16: .a20_enabled
    SI REF a20_disabled_message MOVI16
    CALL16: Real_mode_println
    RET
    LBL: .a20_enabled
    SI REF a20_enabled_message MOVI16
    CALL16: Real_mode_println
    RET

    LBL: Real_mode_check_A20
    PUSHF  PUSH-DS  PUSH-ES  DI PUSH16  SI PUSH16
    CLI
    AX AX XOR16
    ES AX MOV-SR-R
    AX NOT16
    DS AX MOV-SR-R
    DI 1280 MOVI16            \ 0x0500
    SI 1296 MOVI16            \ 0x0510
    ES: DL LDB16-DI
    DX PUSH16
    DS: DL LDB16-SI
    DX PUSH16
    ES: 0 STBI16-DI
    DS: 255 STBI16-SI
    ES: 255 CMPBI16-DI
    AX 0 MOVI16
    JE16: .a20_disabled
    AX 1 MOVI16
    LBL: .a20_disabled
    DX POP16
    DS: DL STB16-SI
    DX POP16
    ES: DL STB16-DI
    SI POP16  DI POP16  POP-ES  POP-DS  POPF
    STI
    RET

    LBL: Enable_A20_using_BIOS
    AX 9219 MOVI16            \ 0x2403
    21 INT
    JB16: .failure
    0 CMPBI-AH
    JNZ16: .failure
    AX 9218 MOVI16            \ 0x2402
    21 INT
    JB16: .failure
    0 CMPBI-AH
    JNZ16: .failure
    AL 1 CMPBI
    JZ16: .success
    AX 9217 MOVI16            \ 0x2401
    21 INT
    JB16: .failure
    0 CMPBI-AH
    JNZ16: .failure
    LBL: .success
    AX 1 MOVI16
    RET
    LBL: .failure
    AX 0 MOVI16
    RET

    LBL: Enable_A20_using_Keyboard_Controller
    CLI
    CALL16: a20wait
    AL 173 MOVIB              \ 0xAD
    100 OUTB-IMM
    CALL16: a20wait
    AL 208 MOVIB              \ 0xD0
    100 OUTB-IMM
    CALL16: a20wait2
    96 INB-IMM
    EAX PUSH32-16
    CALL16: a20wait
    AL 209 MOVIB              \ 0xD1
    100 OUTB-IMM
    CALL16: a20wait
    EAX POP32-16
    AL 2 ORBI
    96 OUTB-IMM
    CALL16: a20wait
    AL 174 MOVIB              \ 0xAE
    100 OUTB-IMM
    CALL16: a20wait
    STI
    RET

    LBL: a20wait
    100 INB-IMM
    AL 2 TESTBI
    JNZ16: a20wait
    RET

    LBL: a20wait2
    100 INB-IMM
    AL 1 TESTBI
    JZ16: a20wait2
    RET

    LBL: Enable_A20_using_IO_port_92
    146 INB-IMM               \ 0x92
    AL 2 TESTBI
    JNZ16: .end
    AL 2 ORBI
    AL 254 ANDBI
    146 OUTB-IMM
    LBL: .end
    RET
;

: EMIT-STAGE2-PAGING-LM
    \ Global Descriptor Table (GDT) for 64-bit Long Mode
    LBL: GDT
    LBL: .Null  0 Q,
    LBL: .Code  GDT_CODE64 Q,
                GDT_DATA64 Q,
    4 ALIGN0,
    0 W,
    LBL: .Pointer
    TARGET-PC REF GDT - 1- W,
    REF GDT D,

    LBL: Prepare_paging
    EDI PAGING_DATA MOVI32-16
    DI PUSH16
    ECX 4096 MOVI32-16
    EAX EAX XOR32-16
    CLD
    REP STOSD16
    DI POP16
    \ PML4[0] -> PDPT at PAGING_DATA + 0x1000
    ES: EAX 4096 LEA32-DI
    EAX PAGE_PRESENT PAGE_WRITE OR ORI32-16
    ES: 0 EAX STD32-DI
    \ PDPT[0] -> PD at PAGING_DATA + 0x2000
    ES: EAX 8192 LEA32-DI
    EAX PAGE_PRESENT PAGE_WRITE OR ORI32-16
    ES: 4096 EAX STD32-DI
    \ Identity-map 512 x 2 MiB pages (1 GiB)
    DI 8192 LEA16-DI
    EBX EBX XOR32-16
    ECX 512 MOVI32-16
    LBL: .MapLoop
    EAX EBX MOV32-16
    EAX 21 SHLI32-16
    EAX PAGE_PRESENT PAGE_WRITE OR PAGE_PS OR ORI32-16
    ES: 0 EAX STD32-DI
    ES: 4 0 STDI32-DI
    DI 8 ADDI16
    EBX INC32-16
    LOOP: .MapLoop
    RET

    LBL: Remap_PIC
    AX PUSH16
    AL 255 MOVIB
    PIC1_DATA OUTB-IMM
    PIC2_DATA OUTB-IMM
    NOP  NOP
    AL ICW1_INIT ICW1_ICW4 OR MOVIB
    PIC1_COMMAND OUTB-IMM
    PIC2_COMMAND OUTB-IMM
    AL 32 MOVIB               \ IRQ0 -> INT 0x20
    PIC1_DATA OUTB-IMM
    AL 40 MOVIB               \ IRQ8 -> INT 0x28
    PIC2_DATA OUTB-IMM
    AL 4 MOVIB
    PIC1_DATA OUTB-IMM
    AL 2 MOVIB
    PIC2_DATA OUTB-IMM
    AL ICW4_8086 MOVIB
    PIC1_DATA OUTB-IMM
    PIC2_DATA OUTB-IMM
    AL 255 MOVIB
    PIC1_DATA OUTB-IMM
    PIC2_DATA OUTB-IMM
    AX POP16
    RET

    LBL: Is_longmode_supported
    EAX CPUID_EXT0 MOVI32-16
    CPUID
    EAX CPUID_EXT1 CMPI32-16
    JB16: .not_supported
    EAX CPUID_EXT1 MOVI32-16
    CPUID
    EDX LM_CAP_BIT TESTI32-16
    JZ16: .not_supported
    RET
    LBL: .not_supported
    EAX EAX XOR32-16
    RET

    LBL: Enter_long_mode
    EDI PAGING_DATA MOVI32-16
    EAX 160 MOVI32-16         \ PAE (bit 5) | PGE (bit 7)
    CR4 RAX MOV-CR-R
    EDX EDI MOV32-16
    CR3 RDX MOV-CR-R
    ECX MSR_EFER MOVI32-16
    RDMSR
    EAX 256 ORI32-16          \ LME (bit 8)
    WRMSR
    RBX CR0 MOV-R-CR
    EBX CR0_PG_PE ORI32-16    \ PG | PE
    CR0 RBX MOV-CR-R
    REF GDT.Pointer LGDT16
    CODE_SEG REF Kernel JMP-FAR
;

: EMIT-STAGE2
    EMIT-STAGE2-MAIN
    EMIT-STAGE2-E820
    EMIT-STAGE2-A20
    EMIT-STAGE2-PAGING-LM
    512 ALIGN0,
    LBL: stage2_end
;
