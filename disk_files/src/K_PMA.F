\ 64-bit Physical Memory Allocator (ported from kernel/pma.nasm)
\ Requires: LOADXASM.F

DECIMAL

12   CONSTANT FRAME_FACTOR
4096 CONSTANT FRAME_SIZE
4096 CONSTANT PAGING_DATA     \ 0x1000

: EMIT-PMA-DATA
    8 ALIGN0,
    LBL: PMA_bitmap_address    1048576 Q,    \ 0x100000 (1 MiB)
    LBL: PMA_max_frames        0 Q,
    LBL: PMA_bitmap_size_bytes 0 Q,
    LBL: PMA_highest_address   0 Q,
;

: EMIT-PMA-INIT
    LBL: PMA_init
    RAX PUSH  RBX PUSH  RCX PUSH  RSI PUSH  RDI PUSH  R14 PUSH

    \ Phase 1: Determine highest usable RAM address and bitmap size
    R14 R14 XOR.
    RCX REF e820_mmap_entries LDB-A
    RSI REF e820_mmap_buffer MOVI-SYM
    LBL: .find_max_loop
    RAX RSI 0 LDQ
    RBX RSI 8 LDQ
    RSI 16 1 CMPD-MI
    JNE: .next_entry
    RAX RBX ADD
    RAX R14 CMP
    JLE: .next_entry
    R14 RAX MOV
    LBL: .next_entry
    RSI 20 ADDI
    LOOP: .find_max_loop

    RAX R14 MOV
    RAX 1 SUBI
    REF PMA_highest_address RAX STQ-A
    RAX 1048576 CMPI
    JG: .ram_gt_1mb
    REF PMA_bitmap_address 131072 STQI-A     \ 0x20000
    LBL: .ram_gt_1mb
    RAX FRAME_FACTOR SHRI
    RAX INC
    REF PMA_max_frames RAX STQ-A
    RAX 7 ADDI
    RAX 3 SHRI
    REF PMA_bitmap_size_bytes RAX STQ-A

    \ Phase 2: Mark all frames USED (1)
    RDI REF PMA_bitmap_address LDQ-A
    RCX REF PMA_bitmap_size_bytes LDQ-A
    RCX 3 SHRI
    RAX -1 MOVI
    REP STOSQ

    \ Phase 3: Mark E820 usable RAM (Type 1) as FREE (0)
    RCX REF e820_mmap_entries LDB-A
    RSI REF e820_mmap_buffer MOVI-SYM
    R10 0 MOVI
    LBL: .mark_free_loop
    RSI 16 1 CMPD-MI
    JNE: .next_entry_mark
    RDI RSI 0 LDQ
    RDX RSI 8 LDQ
    CALL: PMA_mark_range
    LBL: .next_entry_mark
    RSI 20 ADDI
    LOOP: .mark_free_loop

    \ Phase 4: Mark reserved regions as USED (1)
    R10 1 MOVI
    RDI 0 MOVI
    RDX REF Stage1_entrypoint MOVI-SYM
    CALL: PMA_mark_range

    RDI REF kernel_start MOVI-SYM
    RDX REF kernel_end MOVI-SYM
    RDX RDI SUB
    CALL: PMA_mark_range

    RDI PAGING_DATA MOVI
    RDX 16384 MOVI
    CALL: PMA_mark_range

    RDI REF PMA_bitmap_address LDQ-A
    RDX REF PMA_bitmap_size_bytes LDQ-A
    CALL: PMA_mark_range

    R14 POP  RDI POP  RSI POP  RCX POP  RBX POP  RAX POP
    RET
;

: EMIT-PMA-MARK
    LBL: PMA_mark_range
    RAX PUSH  RBX PUSH  RCX PUSH  RDX PUSH  RSI PUSH  RDI PUSH
    RDX RDX TEST
    JZ: .done
    RSI RDI MOV
    RSI FRAME_FACTOR SHRI
    RBX RDI RDX 1 -1 LEA-X
    RBX FRAME_FACTOR SHRI
    RAX RSI MOV
    LBL: .slow_mark_bits
    CALL: PMA_mark_frame
    RAX INC
    RAX RBX CMP
    JA: .done
    RAX 7 TESTI
    JZ: .fast_mark_bytes
    JMP: .slow_mark_bits
    LBL: .fast_mark_bytes
    RCX RBX MOV
    RCX RAX SUB
    RCX INC
    RCX 3 SHRI
    RCX RCX TEST
    JZ: .trail_bits
    CALL: PMA_fast_mark_using_bytes
    RCX 3 SHLI
    RAX RCX ADD
    LBL: .trail_bits
    JMP: .slow_mark_bits
    LBL: .done
    RDI POP  RSI POP  RDX POP  RCX POP  RBX POP  RAX POP
    RET

    LBL: PMA_fast_mark_using_bytes
    RAX PUSH  RCX PUSH  RDI PUSH
    RDI REF PMA_bitmap_address LDQ-A
    RAX 3 SHRI
    RDI RAX ADD
    RAX RAX XOR.
    R10 R10 TEST
    JZ: .set_free
    AL 255 MOVIB
    LBL: .set_free
    REP STOSB
    RDI POP  RCX POP  RAX POP
    RET

    LBL: PMA_mark_frame
    RAX PUSH  RCX PUSH  RDX PUSH
    RCX RAX MOV
    RAX 3 SHRI
    CL 7 ANDBI
    DL 1 MOVIB
    DL SHLB-CL
    RCX REF PMA_bitmap_address LDQ-A
    R10 R10 TEST
    JZ: .unset
    RCX RAX 1 0 DL ORB-X
    JMP: .done
    LBL: .unset
    DL NOTB
    RCX RAX 1 0 DL ANDB-X
    LBL: .done
    RDX POP  RCX POP  RAX POP
    RET
;

: EMIT-PMA-ALLOC
    LBL: PMA_alloc_frame
    RBX PUSH  RCX PUSH  RDX PUSH  RSI PUSH  RDI PUSH  R10 PUSH
    RCX REF PMA_bitmap_size_bytes LDQ-A
    RSI REF PMA_bitmap_address LDQ-A
    RBX RBX XOR.
    LBL: .search_byte_loop
    RBX RCX CMP
    JAE: .fail_alloc
    AL RSI RBX 1 0 LDB8-X
    AL 255 CMPBI
    JE: .next_byte
    RAX AL LDB-R
    RAX NOT.
    RAX RAX BSF
    RDI RBX MOV
    RDI 3 SHLI
    RDI RAX ADD
    RAX RDI MOV
    R10 1 MOVI
    CALL: PMA_mark_frame
    RAX RDI MOV
    RAX FRAME_FACTOR SHLI
    JMP: .done_alloc
    LBL: .next_byte
    RBX INC
    JMP: .search_byte_loop
    LBL: .fail_alloc
    RAX RAX XOR.
    LBL: .done_alloc
    R10 POP  RDI POP  RSI POP  RDX POP  RCX POP  RBX POP
    RET

    LBL: PMA_free_frame
    RDI RDI TEST
    JZ: .done
    RAX PUSH  R10 PUSH
    R10 0 MOVI
    RAX RDI MOV
    RAX FRAME_FACTOR SHRI
    CALL: PMA_mark_frame
    R10 POP  RAX POP
    LBL: .done
    RET
;

: EMIT-PMA
    EMIT-PMA-DATA
    EMIT-PMA-INIT
    EMIT-PMA-MARK
    EMIT-PMA-ALLOC
;
