\ Stage 1 Bootloader (16-bit Real Mode MBR, ORG 0x7C00)
\ Ported from stage1/bootstage1.nasm, stage1/disk.nasm, stage1/print.nasm
\ Requires: LOADXASM.F

DECIMAL

32 CONSTANT READ_SECTORS

: EMIT-STAGE1
    LBL: stage1_start
    \ Standard x86 MBR prologue: jmp short Stage1_entrypoint; nop + 87-byte BPB
    88 JMP-SHORT              \ EB 58 -> 0x7C02 + 0x58 = 0x7C5A
    NOP                       \ 90
    87 ZERO,                  \ reserved BPB space (offsets 0x03..0x59)

    LBL: Stage1_entrypoint
    0 REF .setup_segments JMP-FAR
    LBL: .setup_segments
    AX AX XOR16
    SS AX MOV-SR-R
    DS AX MOV-SR-R
    ES AX MOV-SR-R
    FS AX MOV-SR-R
    GS AX MOV-SR-R
    SP REF Stage1_entrypoint MOVI16
    CLD

    \ Load Stage 2 + 64-bit Kernel from disk into RAM at stage2_start (0x7E00)
    REF disk DL STB16-A
    AX REF stage2_start REF stage1_start - 512 / MOVI16
    CX REF kernel_end REF stage2_start - 512 / MOVI16
    DX REF stage2_start MOVI16
    DX 4 SHRI16
    BX BX XOR16
    CALL16: Real_mode_read_disk

    SI REF stage1_message MOVI16
    CALL16: Real_mode_println

    JMP16: Stage2_entrypoint

    LBL: .halt
    HLT
    JMP16: .halt

    \ --- Disk data & INT 13h LBA reader (from stage1/disk.nasm) ---
    LBL: disk                128 B,
    LBL: disk_error_message  S" Disk error!" LSTR,

    LBL: DAP
    16 B,                     \ size of packet (16 bytes)
    0 B,                      \ always 0
    LBL: .num_sectors  READ_SECTORS W,
    LBL: .buf_offset   0 W,
    LBL: .buf_segment  0 W,
    LBL: .LBA_lower    0 D,
    LBL: .LBA_upper    0 D,

    LBL: Real_mode_read_disk
    LBL: .start
    CX READ_SECTORS CMPI16
    JBE16: .good_size
    PUSHA
    CX READ_SECTORS MOVI16
    CALL16: Real_mode_read_disk
    POPA
    EAX READ_SECTORS ADDI32-16
    DX READ_SECTORS 32 * ADDI16
    CX READ_SECTORS SUBI16
    JMP16: .start

    LBL: .good_size
    REF DAP.LBA_lower AX STW16-A
    REF DAP.num_sectors CX STW16-A
    REF DAP.buf_segment DX STW16-A
    REF DAP.buf_offset BX STW16-A
    DL REF disk LDB16-A
    SI REF DAP MOVI16
    66 MOVI-AH                \ 0x42 Extended Read
    19 INT                    \ INT 0x13
    JC16: .print_error
    RET
    LBL: .print_error
    SI REF disk_error_message MOVI16
    CALL16: Real_mode_println
    LBL: .halt
    HLT
    JMP16: .halt

    \ --- Real-Mode BIOS Teletype Print (from stage1/print.nasm) ---
    LBL: newline         2 W, 13 B, 10 B,
    LBL: stage1_message  S" Stage 1 finished." LSTR,

    LBL: Real_mode_print
    AX PUSH16  CX PUSH16  SI PUSH16
    CX LDW16-SI
    SI 2 ADDI16
    LBL: .string_loop
    LODSB
    14 MOVI-AH                \ 0x0E BIOS teletype
    16 INT                    \ INT 0x10
    LOOP: .string_loop
    SI POP16  CX POP16  AX POP16
    RET

    LBL: Real_mode_println
    SI PUSH16
    CALL16: Real_mode_print
    SI REF newline MOVI16
    CALL16: Real_mode_print
    SI POP16
    RET

    \ Pad MBR to byte 510 and emit 0xAA55 boot signature
    XASM-OFF 510 > IF
        XASM-PASS 2 = IF
            ." ERR: Stage 1 exceeds 510 bytes (" XASM-OFF . ." )!" CR
            1 +TO XASM-ERRS
        THEN
    ELSE
        510 XASM-OFF - ZERO,
    THEN
    43605 W,                  \ 0xAA55
    LBL: stage1_end
;
