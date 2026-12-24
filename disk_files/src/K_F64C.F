\ 64-bit f64 Forth VM - Part C (ported from kernel/f64_baremetal.nasm L1528-1793)
\ CHAR, EXECUTE, Port I/O, ATA SECTOR@/SECTOR!, CALL-NATIVE, RDTSC, GET-BRK,
\ page-aligned cur_dsp + stacks, and EMBED-FORTH bootstrap
\ Requires: LOADXASM.F, K_VGA.F, K_ISR.F, K_MAIN.F, K_F64A.F, K_F64B.F

DECIMAL

: EMIT-F64-PORTS-ATA
    0 S" CHAR" S" CHAR" _DEFCODE
        CALL: _WORD
        RAX RAX XOR.
        AL RDI 0 LDB8
        RAX PUSH
        NEXT,

    0 S" EXECUTE" S" EXECUTE" _DEFCODE
        RAX POP
        RAX 0 JMP-M

    0 S" OUTB" S" OUTB" _DEFCODE
        RDX POP
        RAX POP
        OUTB-DX
        NEXT,

    0 S" OUTW" S" OUTW" _DEFCODE
        RDX POP
        RAX POP
        OUTW-DX
        NEXT,

    0 S" INB" S" INB" _DEFCODE
        RDX POP
        RAX RAX XOR.
        INB-DX
        RAX PUSH
        NEXT,

    0 S" INW" S" INW" _DEFCODE
        RDX POP
        RAX RAX XOR.
        INW-DX
        RAX PUSH
        NEXT,

    0 S" OUTL" S" OUTL" _DEFCODE
        RDX POP
        RAX POP
        OUTD-DX
        NEXT,

    0 S" INL" S" INL" _DEFCODE
        RDX POP
        RAX RAX XOR.
        IND-DX
        RAX PUSH
        NEXT,

    \ Shared 28-bit LBA ATA PIO setup (LBA in RAX)
    LBL: shared_ata_setup
    RDX PUSH  RAX PUSH  RAX PUSH
    DX 503 MOVIW              \ 0x1F7
    LBL: .wait
    INB-DX
    AL 128 TESTBI
    JNZ: .wait
    RAX POP
    RAX 24 SHRI
    AL 15 ANDBI
    AL 224 ORBI               \ 0xE0
    DX 502 MOVIW              \ 0x1F6
    OUTB-DX
    AL 1 MOVIB
    DX 498 MOVIW              \ 0x1F2
    OUTB-DX
    RAX POP
    DX 499 MOVIW              \ 0x1F3
    OUTB-DX
    DX 500 MOVIW              \ 0x1F4
    RAX 8 SHRI
    OUTB-DX
    DX 501 MOVIW              \ 0x1F5
    RAX 8 SHRI
    OUTB-DX
    RDX POP
    RET

    0 S" SECTOR@" S" SECTOR_FETCH" _DEFCODE
        RDI POP
        RAX POP
        CALL: shared_ata_setup
        AL 32 MOVIB           \ 0x20 READ SECTORS
        DX 503 MOVIW          \ 0x1F7
        OUTB-DX
        LBL: .wait
        INB-DX
        AL 128 TESTBI
        JNZ: .wait
        AL 8 TESTBI
        JE: .wait
        DX 496 MOVIW          \ 0x1F0
        RCX 256 MOVI
        REP INSW
        NEXT,

    0 S" SECTOR!" S" SECTOR_STORE" _DEFCODE
        RBX POP
        RAX POP
        RDX PUSH  RSI PUSH
        RSI RBX MOV
        CALL: shared_ata_setup
        DX 503 MOVIW          \ 0x1F7
        AL 48 MOVIB           \ 0x30 WRITE SECTORS
        OUTB-DX
        LBL: .wait
        INB-DX
        AL 128 TESTBI
        JNZ: .wait
        AL 8 TESTBI
        JE: .wait
        DX 496 MOVIW          \ 0x1F0
        RCX 256 MOVI
        REP OUTSW
        DX 503 MOVIW          \ 0x1F7
        AL 231 MOVIB          \ 0xE7 CACHE FLUSH
        OUTB-DX
        LBL: .wait2
        INB-DX
        AL 128 TESTBI
        JNZ: .wait2
        RSI POP  RDX POP
        NEXT,
;

: EMIT-F64-SYS-NATIVE
    REF currkey_var 0 S" CURRKEY" S" CURRKEY" _DEFCONST
    REF bufftop_var 0 S" BUFFTOP" S" BUFFTOP" _DEFCONST

    0 S" KEY-RAW" S" KEY_RAW" _DEFCODE
        RAX RAX XOR.
        CALL: kbd_get_char
        RAX PUSH
        NEXT,

    0 S" AT-XY" S" AT_XY" _DEFCODE
        RAX POP
        REF con_y AL STB-A
        RAX POP
        REF con_x AL STB-A
        CALL: vga_update_cursor
        NEXT,

    REF Kernel_services 0 S" KSERVICES" S" KSERVICES" _DEFCONST

    0 S" CALL-NATIVE" S" CALL_NATIVE" _DEFCODE
        RAX POP               \ stack-top
        RBX POP               \ entry
        RCX POP               \ arg
        REF native_saved_rsp RSP STQ-A
        REF native_saved_rsi RSI STQ-A
        REF native_saved_rbp RBP STQ-A
        REF native_saved_r15 R15 STQ-A
        RAX -16 ANDI
        RSP RAX MOV
        RDI RCX MOV
        RSP 32 SUBI
        RBX CALL-R
        CLD
        RSP REF native_saved_rsp LDQ-A
        RSI REF native_saved_rsi LDQ-A
        RBP REF native_saved_rbp LDQ-A
        R15 REF native_saved_r15 LDQ-A
        RAX PUSH
        NEXT,

    8 ALIGN0,
    LBL: native_saved_rsp 0 Q,
    LBL: native_saved_rsi 0 Q,
    LBL: native_saved_rbp 0 Q,
    LBL: native_saved_r15 0 Q,

    REF emit_cap_var 0 S" EMIT-CAP" S" EMIT_CAP" _DEFCONST
    REF emit_len_var 0 S" EMIT-LEN" S" EMIT_LEN" _DEFCONST

    0 S" GET-TICKS" S" GET_TICKS" _DEFCODE
        RAX REF systimer_ticks LDQ-A
        RAX PUSH
        NEXT,

    0 S" RDTSC" S" RDTSC" _DEFCODE
        RDTSC
        RDX 32 SHLI
        RAX RDX OR.
        RAX PUSH
        NEXT,

    \ MUST BE LAST BUILT-IN WORD (LATEST is initialized to NAME_GET_BRK)
    F64_DATA_END 0 S" GET-BRK" S" GET_BRK" _DEFCONST
;

: EMIT-F64-TAIL
    LBL: set_up_data_segment
    REF var_HERE F64_DATA_START STQI-A
    RET

    \ Align cur_dsp and stacks onto their own physical 4 KiB page for QEMU TCG speed
    4096 TARGET-ALIGN0,
    LBL: cur_dsp  0 Q,

    8 ALIGN0,
    LBL: return_stack
    RETURN_STACK_SIZE ZERO,
    LBL: return_stack_top

    8 ALIGN0,
    LBL: iterator_stack
    ITERATOR_STACK_SIZE ZERO,
    LBL: iterator_stack_top

    8 ALIGN0,
    LBL: buffer
    BUFFER_SIZE ZERO,

    LBL: f64_bootstrap_start
    EMBED-FORTH /src/F64/F64_CORE.F
    EMBED-FORTH /src/F64/F64_DEFS.F
    EMBED-FORTH /src/F64/F64_FS1.F
    EMBED-FORTH /src/F64/F64_FS2.F
    LBL: f64_bootstrap_end
;

: EMIT-F64C
    EMIT-F64-PORTS-ATA
    EMIT-F64-SYS-NATIVE
    EMIT-F64-TAIL
;
