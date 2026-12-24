\ 64-bit f64 Forth VM - Part B (ported from kernel/f64_baremetal.nasm L525-1527)
\ KEY, EMIT, WORD, NUMBER, FIND, >CFA, CREATE, :, ;, branches, DO/LOOP, QUIT, INTERPRET
\ Requires: LOADXASM.F, K_VGA.F, K_ISR.F, K_MAIN.F, K_F64A.F

DECIMAL

: EMIT-F64-IO-WORDS
    0 S" KEY" S" KEY" _DEFCODE
        CALL: _KEY
        RAX PUSH
        NEXT,

    LBL: _KEY
    RBX REF currkey_var LDQ-A
    RBX REF bufftop_var CMP-RA
    JGE: .full
    RAX RAX XOR.
    AL RBX 0 LDB8
    RBX INC
    REF currkey_var RBX STQ-A
    RET
    LBL: .full
    RSI PUSH  RDI PUSH  RAX PUSH
    RDI REF buffer MOVI-SYM
    LBL: .more_input
    CALL: kbd_get_char
    AL 8 CMPBI
    JNE: .store_char
    RDI REF buffer CMPI32
    JE: .more_input
    RDI DEC
    CALL: vga_print_chr
    JMP: .more_input
    LBL: .store_char
    AL 128 TESTBI
    JNZ: .more_input
    AL 10 CMPBI
    JE: .skip
    AL 32 CMPBI
    JL: .more_input
    LBL: .skip
    15 MOVI-AH
    CALL: vga_print_chr
    RDI 0 AL STB
    RDI INC
    AL 10 CMPBI
    JNE: .more_input
    REF currkey_var REF buffer STQI-A
    REF bufftop_var RDI STQ-A
    RAX POP  RDI POP  RSI POP
    JMP: _KEY

    8 ALIGN0,
    LBL: currkey_var  REF f64_bootstrap_start Q,
    LBL: bufftop_var  REF f64_bootstrap_end   Q,

    0 S" EMIT" S" EMIT" _DEFCODE
        RAX POP
        CALL: _EMIT
        NEXT,
    LBL: _EMIT
    15 MOVI-AH
    CALL: vga_print_chr
    RET

    LBL: _FLUSH_EMIT
    RET

    0 S" FLUSH" S" FLUSH" _DEFCODE
        CALL: _FLUSH_EMIT
        NEXT,

    0 S" CLS" S" CLS" _DEFCODE
        RAX VGA_BLANK_QWORD MOVI64
        CALL: vga_CLS
        NEXT,

    0 S" WORD" S" WORD" _DEFCODE
        CALL: _WORD
        RDI PUSH
        RCX PUSH
        NEXT,

    LBL: _WORD
    LBL: .ws
    CALL: _KEY
    AL 92 CMPBI               \ '\'
    JE: .comment
    AL 32 CMPBI               \ ' '
    JBE: .ws
    RDI REF word_buffer MOVI-SYM
    LBL: .word
    AL 97 CMPBI               \ 'a'
    JB: .skip_convert
    AL 122 CMPBI              \ 'z'
    JA: .skip_convert
    AL 32 SUBBI
    LBL: .skip_convert
    STOSB
    CALL: _KEY
    AL 32 CMPBI
    JA: .word
    RDI REF word_buffer SUBI32
    RCX RDI MOV
    RDI REF word_buffer MOVI-SYM
    RET
    LBL: .comment
    CALL: _KEY
    AL 10 CMPBI
    JNE: .comment
    JMP: .ws

    LBL: word_buffer  128 ZERO,
;

: EMIT-F64-NUM-FIND
    0 S" NUMBER" S" NUMBER" _DEFCODE
        RCX POP
        RDI POP
        CALL: _NUMBER
        RAX PUSH
        RCX PUSH
        NEXT,

    LBL: _NUMBER
    RAX RAX XOR.
    RBX RBX XOR.
    R8 R8 XOR.
    RCX RCX TEST
    JZ: .ret
    RDX REF var_BASE LDQ-A
    BL. RDI 0 LDB8
    RDI INC
    BL. 45 CMPBI              \ '-'
    JNZ: .convert
    R8 INC
    RCX DEC
    JNZ: .loop
    RCX 1 MOVI
    RET
    LBL: .loop
    RAX RDX IMUL
    BL. RDI 0 LDB8
    RDI INC
    LBL: .convert
    BL. 48 SUBBI              \ '0'
    JB: .finish
    BL. 10 CMPBI
    JB: .numeric
    BL. 17 SUBBI              \ 'A' - '0'
    JB: .finish
    BL. 10 ADDBI
    LBL: .numeric
    BL. DL CMPB
    JGE: .finish
    RAX RBX ADD
    RCX DEC
    JNZ: .loop
    LBL: .finish
    R8 R8 TEST
    JZ: .ret
    RAX NEG
    LBL: .ret
    RET

    0 S" FIND" S" FIND" _DEFCODE
        RCX POP
        RDI POP
        CALL: _FIND
        RAX PUSH
        NEXT,

    LBL: _FIND
    RSI PUSH
    RDX REF var_LATEST LDQ-A
    LBL: .loop
    RDX RDX TEST
    JE: .notfound
    RAX RAX XOR.
    AL RDX 8 LDB8
    AL TF_HIDDEN TF_LENMASK OR ANDBI
    AL CL CMPB
    JNE: .next
    BL. RDX 9 LDB8
    BL. RDI 0 CMPB-RM
    JNE: .next
    RCX PUSH  RDI PUSH
    RSI RDX 9 LEA
    REPE CMPSB
    RDI POP  RCX POP
    JNE: .next
    RSI POP
    RAX RDX MOV
    RET
    LBL: .next
    RDX RDX 0 LDQ
    JMP: .loop
    LBL: .notfound
    RSI POP
    RAX RAX XOR.
    RET

    0 S" >CFA" S" TCFA" _DEFCODE
        RDI POP
        CALL: _TCFA
        RDI PUSH
        NEXT,

    LBL: _TCFA
    RAX RAX XOR.
    RDI 8 ADDI
    AL RDI 0 LDB8
    RDI INC
    AL TF_LENMASK ANDBI
    RDI RAX ADD
    RDI 7 ADDI
    RDI -8 ANDI
    RET

    0 S" >DFA" S" TDFA" _DEFWORD
        REF TCFA  Q,
        REF INCR8 Q,
        REF EXIT  Q,
;

: EMIT-F64-COMPILE
    0 S" CREATE" S" CREATE" _DEFCODE
        RCX POP
        RBX POP
        RDI REF var_HERE LDQ-A
        RAX REF var_LATEST LDQ-A
        STOSQ
        AL CL MOVB
        STOSB
        RSI PUSH
        RSI RBX MOV
        REP MOVSB
        RSI POP
        RDI 7 ADDI
        RDI -8 ANDI
        RAX REF var_HERE LDQ-A
        REF var_LATEST RAX STQ-A
        REF var_HERE RDI STQ-A
        NEXT,

    0 S" ," S" COMMA" _DEFCODE
        RAX POP
        CALL: _COMMA
        NEXT,

    LBL: _COMMA
    RDI REF var_HERE LDQ-A
    STOSQ
    REF var_HERE RDI STQ-A
    RET

    TF_IMMED S" [" S" LBRAC" _DEFCODE
        RAX RAX XOR.
        REF var_STATE RAX STQ-A
        NEXT,

    0 S" ]" S" RBRAC" _DEFCODE
        REF var_STATE 1 STQI-A
        NEXT,

    0 S" :" S" COLON" _DEFWORD
        REF WORD   Q,
        REF CREATE Q,
        REF LIT    Q,
        REF DOCOL  Q,
        REF COMMA  Q,
        REF LATEST Q,
        REF FETCH  Q,
        REF HIDDEN Q,
        REF RBRAC  Q,
        REF EXIT   Q,

    TF_IMMED S" ;" S" SEMICOLON" _DEFWORD
        REF LIT    Q,
        REF EXIT   Q,
        REF COMMA  Q,
        REF LATEST Q,
        REF FETCH  Q,
        REF HIDDEN Q,
        REF LBRAC  Q,
        REF EXIT   Q,

    TF_IMMED S" IMMEDIATE" S" IMMEDATE" _DEFCODE
        RDI REF var_LATEST LDQ-A
        RDI 8 ADDI
        RDI 0 TF_IMMED XORB-MI
        NEXT,

    0 S" HIDDEN" S" HIDDEN" _DEFCODE
        RDI POP
        RDI 8 ADDI
        RDI 0 TF_HIDDEN XORB-MI
        NEXT,

    0 S" HIDE" S" HIDE" _DEFWORD
        REF WORD   Q,
        REF FIND   Q,
        REF HIDDEN Q,
        REF EXIT   Q,

    0 S" '" S" TICK" _DEFCODE
        LODSQ
        RAX PUSH
        NEXT,
;

: EMIT-F64-FLOW-INTERP
    0 S" BRANCH" S" BRANCH" _DEFCODE
        RSI RSI 0 ADD-RM
        NEXT,

    0 S" 0BRANCH" S" ZBRANCH" _DEFCODE
        RAX POP
        RAX RAX TEST
        JZ: CODE_BRANCH
        RSI 8 ADDI
        NEXT,

    0 S" (DO)" S" XDO" _DEFCODE
        RBX POP
        RAX POP
        RAX PUSHITR,
        RBX PUSHITR,
        NEXT,

    0 S" (LOOP)" S" XLOOP" _DEFCODE
        R15 0 INC-M
        RBX R15 0 LDQ
        RCX R15 8 LDQ
        RBX RCX CMP
        JGE: .loop_finish
        LBL: .loop_continue
        RSI RSI 0 ADD-RM
        NEXT,
        LBL: .loop_finish
        R15 16 ADDI
        RSI 8 ADDI
        NEXT,

    0 S" (+LOOP)" S" XPLUSLOOP" _DEFCODE
        RAX POP
        RBX R15 0 LDQ
        RAX RBX ADD
        R15 0 RAX STQ
        RCX R15 8 LDQ
        RBX RCX SUB
        RAX RCX SUB
        RAX RBX XOR.
        JS: .loop_finish
        LBL: .loop_continue
        RSI RSI 0 ADD-RM
        NEXT,
        LBL: .loop_finish
        R15 16 ADDI
        RSI 8 ADDI
        NEXT,

    0 S" I" S" I" _DEFCODE
        RAX R15 0 LDQ
        RAX PUSH
        NEXT,

    0 S" J" S" J" _DEFCODE
        RAX R15 16 LDQ
        RAX PUSH
        NEXT,

    0 S" UNLOOP" S" UNLOOP" _DEFCODE
        R15 R15 16 LEA
        NEXT,

    0 S" LEAVE" S" LEAVE" _DEFCODE
        RAX R15 0 LDQ
        R15 8 RAX STQ
        NEXT,

    0 S" LITSTRING" S" LITSTRING" _DEFCODE
        LODSQ
        RSI PUSH
        RAX PUSH
        RSI RAX ADD
        RSI 7 ADDI
        RSI -8 ANDI
        NEXT,

    0 S" TELL" S" TELL" _DEFCODE
        RDX POP
        RAX POP
        RSI PUSH
        CALL: vga_print_string
        RSI POP
        NEXT,

    0 S" QUIT" S" QUIT" _DEFWORD
        REF R0        Q,
        REF RSPSTORE  Q,
        REF INTERPRET Q,
        REF BRANCH    Q,
        -16           Q,

    0 S" INTERPRET" S" INTERPRET" _DEFCODE
        CALL: _WORD
        RAX RAX XOR.
        REF interpret_is_lit RAX STQ-A
        CALL: _FIND
        RAX RAX TEST
        JZ: .number
        RDI RAX MOV
        AL RDI 8 LDB8
        AX PUSHW
        CALL: _TCFA
        AX POPW
        AL TF_IMMED ANDBI
        RAX RDI MOV
        JNZ: .exec
        JMP: .main
        LBL: .number
        REF interpret_is_lit INC-A
        CALL: _NUMBER
        RCX RCX TEST
        JNZ: .numerror
        RBX RAX MOV
        RAX REF LIT MOVI-SYM
        LBL: .main
        RDX REF var_STATE LDQ-A
        RDX RDX TEST
        JZ: .exec
        CALL: _COMMA
        RCX REF interpret_is_lit LDQ-A
        RCX RCX TEST
        JZ: .next
        RAX RBX MOV
        CALL: _COMMA
        LBL: .next
        NEXT,
        LBL: .exec
        RCX REF interpret_is_lit LDQ-A
        RCX RCX TEST
        JNZ: .litexec
        RCX REF EXIT MOVI-SYM
        RAX RCX CMP
        JE: .exiterr
        RAX 0 JMP-M
        LBL: .exiterr
        RAX PUSH  RDX PUSH
        RAX REF exitmsg MOVI-SYM
        RDX REF exitmsg_end REF exitmsg - MOVI32
        CALL: vga_print_string
        RDX POP  RAX POP
        NEXT,
        LBL: .litexec
        RBX PUSH
        NEXT,
        LBL: .numerror
        RSI PUSH  RAX PUSH  RDX PUSH
        RAX REF errmsg MOVI-SYM
        RDX REF errmsg_end REF errmsg - MOVI32
        CALL: vga_print_string
        RAX REF currkey_var LDQ-A
        RDX RAX MOV
        RDX REF buffer SUBI32
        RDX 40 CMPI
        JLE: .le
        RDX 40 MOVI
        LBL: .le
        RAX RDX SUB
        CALL: vga_print_string
        RAX REF errmsgnl MOVI-SYM
        RDX 1 MOVI
        CALL: vga_print_string
        RDX POP  RAX POP  RSI POP
        NEXT,

    LBL: errmsg      S" PARSE ERROR: " BYTES,
    LBL: errmsg_end
    LBL: errmsgnl    10 B,
    LBL: exitmsg
    S" EXIT works only inside a definition. " BYTES,
    S" Type BYE to stop f64OS." BYTES, 10 B,
    LBL: exitmsg_end

    8 ALIGN0,
    LBL: interpret_is_lit 0 Q,
    8 ALIGN0,
    LBL: read_from_fd     0 Q,
;

: EMIT-F64B
    EMIT-F64-IO-WORDS
    EMIT-F64-NUM-FIND
    EMIT-F64-COMPILE
    EMIT-F64-FLOW-INTERP
;
