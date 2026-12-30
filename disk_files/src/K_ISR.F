\ 64-bit Interrupt Service Routines, COM1 serial & PS/2 kbd/mouse
\ Ported from kernel/isr.nasm
\ Requires: LOADXASM.F, K_VGA.F, K_TASK.F

DECIMAL

32  CONSTANT PIC1_COMMAND     \ 0x20
33  CONSTANT PIC1_DATA        \ 0x21
160 CONSTANT PIC2_COMMAND     \ 0xA0
161 CONSTANT PIC2_DATA        \ 0xA1
32  CONSTANT PIC_EOI          \ 0x20

78  CONSTANT FAULT_ATTR       \ (VGA_COLOR_RED << 4) | VGA_COLOR_LIGHT_BROWN

: EMIT-ISR-DATA
    8 ALIGN0,
    LBL: systimer_ticks    0 Q,
    LBL: tasktimer_ticks   0 Q,
    LBL: keyboard_scancode 0 Q,
    LBL: error_code_low    0 W,
    LBL: error_code_high   0 W,
    LBL: shift_state       0 B,
    LBL: ctrl_state        0 B,
    LBL: use_arrows        0 B,

    LBL: int_message              S" Interrupt raised!"          LSTR,
    LBL: division_by_zero_message S" Division by zero!"          LSTR,
    LBL: invalid_opcode_message   S" Invalid Opcode!"            LSTR,
    LBL: gpf_message              S" General Protection Fault!"  LSTR,
    LBL: pf_message               S" Page Fault!"                LSTR,
    LBL: alignment_check_message  S" Alignment Check Exception!" LSTR,
    LBL: fault_rip_message        S"  RIP "                      LSTR,
    LBL: fault_extra_message      S"  EXTRA "                    LSTR,

    \ PS/2 Set 1 Scancode-to-ASCII Tables (128 bytes each)
    LBL: kbd_map_unshifted
    0 B, 27 B,
    S" 1234567890-=" BYTES,
    8 B, 9 B,
    S" qwertyuiop[]" BYTES,
    10 B, 0 B,
    S" asdfghjkl;'" BYTES,
    96 B, 0 B, 92 B,
    S" zxcvbnm,./" BYTES,
    0 B, 42 B, 0 B, 32 B,
    13 ZERO,
    19 B, 128 B, 132 B, 0 B, 130 B, 0 B, 131 B, 0 B, 0 B, 129 B, 133 B,
    46 ZERO,

    LBL: kbd_map_shifted
    0 B, 27 B,
    S" !@#$%^&*()_+" BYTES,
    8 B, 9 B,
    S" QWERTYUIOP{}" BYTES,
    10 B, 0 B,
    S" ASDFGHJKL:" BYTES, 34 B,
    126 B, 0 B, 124 B,
    S" ZXCVBNM<>?" BYTES,
    0 B, 42 B, 0 B, 32 B,
    70 ZERO,

    \ Raw scancode, PS/2 mouse, and ASCII keyboard ring buffers
    LBL: scan_ring_write_pos  0 B,
    LBL: scan_ring            256 ZERO,

    LBL: mouse_ring_write_pos 0 B,
    LBL: mouse_ring           256 ZERO,

    LBL: ring_buffer_write_pos 0 B,
    LBL: ring_buffer_read_pos  0 B,
    LBL: ring_buffer           256 ZERO,
;

: EMIT-ISR-FAULTS
    LBL: ISR_dummy
    RAX PUSH  R8 PUSH  R9 PUSH  RSI PUSH
    FAULT_ATTR MOVI-AH
    R8 1 MOVI
    R9 1 MOVI
    RSI REF int_message MOVI-SYM
    CALL: vga_print
    RSI POP  R9 POP  R8 POP  RAX POP
    LBL: .halt
    HLT
    JMP: .halt
    IRETQ

    LBL: ISR_Division_by_Zero
    RSI REF division_by_zero_message MOVI-SYM
    R10 RSP 0 LDQ
    R11 R11 XOR.
    JMP: Fault_report

    LBL: ISR_Invalid_Opcode
    RSI REF invalid_opcode_message MOVI-SYM
    R10 RSP 0 LDQ
    R11 R11 XOR.
    JMP: Fault_report

    LBL: ISR_GPF
    RSI REF gpf_message MOVI-SYM
    R10 RSP 8 LDQ
    R11 RSP 0 LDQ
    JMP: Fault_report

    LBL: ISR_Page_Fault
    RSI REF pf_message MOVI-SYM
    R10 RSP 8 LDQ
    R11 CR2 MOV-R-CR
    JMP: Fault_report

    LBL: ISR_Alignment_Check
    RSI REF alignment_check_message MOVI-SYM
    R10 RSP 8 LDQ
    R11 RSP 0 LDQ
    JMP: Fault_report

    LBL: Fault_report
    FAULT_ATTR MOVI-AH
    R8 1 MOVI  R9 2 MOVI
    CALL: vga_print
    CALL: serial_print
    RSI REF fault_rip_message MOVI-SYM
    CALL: serial_print
    CALL: serial_print_hex
    FAULT_ATTR MOVI-AH
    R8 1 MOVI  R9 3 MOVI
    RSI REF fault_rip_message MOVI-SYM
    CALL: vga_print
    FAULT_ATTR MOVI-AH
    R8 6 MOVI  R9 3 MOVI
    CALL: vga_print_hex
    R10 R11 MOV
    RSI REF fault_extra_message MOVI-SYM
    CALL: serial_print
    CALL: serial_print_hex
    FAULT_ATTR MOVI-AH
    R8 24 MOVI  R9 3 MOVI
    RSI REF fault_extra_message MOVI-SYM
    CALL: vga_print
    FAULT_ATTR MOVI-AH
    R8 31 MOVI  R9 3 MOVI
    CALL: vga_print_hex
    AL 10 MOVIB
    CALL: serial_putc
    LBL: .halt
    HLT
    JMP: .halt
;

: EMIT-ISR-SERIAL
    LBL: serial_putc
    RDX PUSH  RAX PUSH
    DX 1021 MOVIW             \ 0x3FD COM1 LSR
    LBL: .wait
    INB-DX
    AL 32 TESTBI
    JZ: .wait
    RAX POP
    DX 1016 MOVIW             \ 0x3F8 COM1 THR
    OUTB-DX
    RDX POP
    RET

    LBL: serial_print
    RAX PUSH  RCX PUSH  RSI PUSH
    RCX RSI 0 LDW
    RSI 2 ADDI
    LBL: .loop
    RCX RCX TEST
    JZ: .done
    LODSB
    CALL: serial_putc
    RCX DEC
    JMP: .loop
    LBL: .done
    RSI POP  RCX POP  RAX POP
    RET

    LBL: serial_print_hex
    RAX PUSH  RCX PUSH  R10 PUSH
    RCX 16 MOVI
    LBL: .loop
    R10 4 ROLI
    AL R10B MOVB
    AL 15 ANDBI
    AL 48 ADDBI
    AL 57 CMPBI
    JBE: .out
    AL 7 ADDBI
    LBL: .out
    CALL: serial_putc
    RCX DEC
    JNZ: .loop
    R10 POP  RCX POP  RAX POP
    RET
;

: EMIT-ISR-TIMER
    LBL: ISR_systimer
    REF systimer_ticks INC-A
    REF tasktimer_ticks INC-A
    REF tasktimer_ticks 100 CMP-AI
    JLE: .no_switch
    REF num_tasks 0 CMP-AI
    JE: .no_switch
    REF tasktimer_ticks 0 STQI-A
    REF return_address POP-A
    REF code_segment POP-A
    REF rflags POP-A
    REF stack_pointer POP-A
    REF stack_segment POP-A
    CALL: Save_task_state
    REF active_task_slot INC-A
    RAX REF num_tasks LDQ-A
    REF active_task_slot RAX CMP-AR
    JNZ: .load
    REF active_task_slot 0 STQI-A
    LBL: .load
    CALL: Load_task_state
    REF stack_segment PUSH-A
    REF stack_pointer PUSH-A
    REF rflags PUSH-A
    REF code_segment PUSH-A
    REF return_address PUSH-A
    LBL: .no_switch
    RAX PUSH
    AL PIC_EOI MOVIB
    PIC1_COMMAND OUTB-IMM
    RAX POP
    IRETQ
;

: EMIT-ISR-HID
    LBL: ISR_keyboard
    RAX PUSH  RBX PUSH  RCX PUSH
    RAX RAX XOR.
    100 INB-IMM               \ 0x64 8042 status
    MOV-AH-AL
    96 INB-IMM                \ 0x60 data byte
    32 TESTI-AH               \ bit 5: from PS/2 mouse?
    JNZ: .aux
    XOR-AH-AH
    RBX REF scan_ring_write_pos LDB-A
    RCX REF scan_ring MOVI-SYM
    RBX RCX 1 0 AL STB-X
    BL. INCB
    REF scan_ring_write_pos BL. STB-A
    AL 29 CMPBI               \ 0x1D CTRL press
    JE: .ctrl
    AL 157 CMPBI              \ 0x9D CTRL release
    JE: .unctrl
    AL 42 CMPBI               \ 0x2A LShift press
    JE: .shift
    AL 54 CMPBI               \ 0x36 RShift press
    JE: .shift
    AL 170 CMPBI              \ 0xAA LShift release
    JE: .unshift
    AL 182 CMPBI              \ 0xB6 RShift release
    JE: .unshift
    AL 128 TESTBI             \ ignore other key releases
    JNZ: .done
    REF shift_state 1 CMPB-AI
    JE: .lookup_shifted
    RBX REF kbd_map_unshifted MOVI-SYM
    JMP: .do_lookup
    LBL: .lookup_shifted
    RBX REF kbd_map_shifted MOVI-SYM
    LBL: .do_lookup
    AL RBX RAX 1 0 LDB8-X
    AL AL TESTB
    JZ: .done
    \ we have a key value now, but we need to decide if it is a CTRL character or not
    REF ctrl_state 1 CMPB-AI
    JNE: .write_to_buffer
    AL 97 CMPBI              \ 'a'
    JB: .done
    AL 122 CMPBI             \ 'z'
    JA: .done
    AL 31 ANDBI
    LBL: .write_to_buffer
    \ write the ascii value into our ring buffer
    RBX RBX XOR.
    BL. REF ring_buffer_write_pos LDB8-A
    RCX REF ring_buffer MOVI-SYM
    RBX RCX 1 0 AL STB-X
    BL. INCB
    REF ring_buffer_write_pos BL. STB-A
    LBL: .done
    AL PIC_EOI MOVIB
    PIC1_COMMAND OUTB-IMM
    RCX POP  RBX POP  RAX POP
    IRETQ
    LBL: .aux
    CALL: Store_mouse_byte
    JMP: .done
    LBL: .shift
    REF shift_state 1 STBI-A
    JMP: .done
    LBL: .unshift
    REF shift_state 0 STBI-A
    JMP: .done
    LBL: .ctrl
    REF ctrl_state 1 STBI-A
    JMP: .done
    LBL: .unctrl
    REF ctrl_state 0 STBI-A
    JMP: .done

    LBL: Store_mouse_byte
    RBX REF mouse_ring_write_pos LDB-A
    RCX REF mouse_ring MOVI-SYM
    RCX RBX 1 0 AL STB-X
    BL. INCB
    REF mouse_ring_write_pos BL. STB-A
    RET

    LBL: ISR_mouse
    RAX PUSH  RBX PUSH  RCX PUSH
    100 INB-IMM               \ 0x64
    AL 1 TESTBI
    JZ: .done
    MOV-AH-AL
    96 INB-IMM                \ 0x60
    32 TESTI-AH
    JZ: .keyboard
    CALL: Store_mouse_byte
    JMP: .done
    LBL: .keyboard
    RBX REF scan_ring_write_pos LDB-A
    RCX REF scan_ring MOVI-SYM
    RCX RBX 1 0 AL STB-X
    BL. INCB
    REF scan_ring_write_pos BL. STB-A
    LBL: .done
    AL PIC_EOI MOVIB
    PIC2_COMMAND OUTB-IMM
    PIC1_COMMAND OUTB-IMM
    RCX POP  RBX POP  RAX POP
    IRETQ

    LBL: kbd_get_char
    RBX PUSH
    LBL: .loop1
    RBX RBX XOR.
    AL REF ring_buffer_write_pos LDB8-A
    BL. REF ring_buffer_read_pos LDB8-A
    AL BL. CMPB
    JE: .empty
    AL REF ring_buffer RBX 1 LDB8-AX
    BL. INCB
    REF ring_buffer_read_pos BL. STB-A
    RBX POP
    RET
    LBL: .empty
    HLT
    JMP: .loop1
;

: EMIT-ISR
    EMIT-ISR-DATA
    EMIT-ISR-FAULTS
    EMIT-ISR-SERIAL
    EMIT-ISR-TIMER
    EMIT-ISR-HID
;
