\ 64-bit f64 Forth VM - Part A (ported from kernel/f64_baremetal.nasm L1-524)
\ DOCOL, f64_start, stack/math/cmp/bitwise/memory/vars/consts/return+iter stacks
\ Requires: LOADXASM.F, K_MAIN.F

DECIMAL

1    CONSTANT F64_VERSION
8192 CONSTANT RETURN_STACK_SIZE
8192 CONSTANT ITERATOR_STACK_SIZE
4096 CONSTANT BUFFER_SIZE

: EMIT-F64-START
    0 TO TARGET-LINK

    LBL: DOCOL
    RSI PUSHRSP,
    RAX 8 ADDI
    RSI RAX MOV
    NEXT,

    LBL: f64_start
    CLD
    REF var_S0 RSP STQ-A
    RBP REF return_stack_top MOVI-SYM
    R15 REF iterator_stack_top MOVI-SYM
    CALL: set_up_data_segment
    RSI REF cold_start MOVI-SYM
    NEXT,

    LBL: exit_with_grace_and_beauty
    CALL: _FLUSH_EMIT
    LBL: .halt
    HLT
    JMP: .halt

    8 ALIGN0,
    LBL: cold_start
    REF QUIT Q,
;

: EMIT-F64-STACK-MATH
    0 S" DROP" S" DROP" _DEFCODE
        RAX POP
        NEXT,

    0 S" SWAP" S" SWAP" _DEFCODE
        RAX RSP 0 LDQ
        RBX RSP 8 LDQ
        RSP 0 RBX STQ
        RSP 8 RAX STQ
        NEXT,

    0 S" DUP" S" DUP" _DEFCODE
        RAX RSP 0 LDQ
        RAX PUSH
        NEXT,

    0 S" OVER" S" OVER" _DEFCODE
        RAX RSP 8 LDQ
        RAX PUSH
        NEXT,

    0 S" ROT" S" ROT" _DEFCODE
        RAX RSP 0 LDQ
        RBX RSP 8 LDQ
        RCX RSP 16 LDQ
        RSP 16 RBX STQ
        RSP 8  RAX STQ
        RSP 0  RCX STQ
        NEXT,

    0 S" -ROT" S" NROT" _DEFCODE
        RAX RSP 0 LDQ
        RBX RSP 8 LDQ
        RCX RSP 16 LDQ
        RSP 16 RAX STQ
        RSP 8  RCX STQ
        RSP 0  RBX STQ
        NEXT,

    0 S" 2DROP" S" TWODROP" _DEFCODE
        RSP 16 ADDI
        NEXT,

    0 S" 2DUP" S" TWODUP" _DEFCODE
        RAX RSP 0 LDQ
        RBX RSP 8 LDQ
        RBX PUSH
        RAX PUSH
        NEXT,

    0 S" 2SWAP" S" TWOSWAP" _DEFCODE
        RAX RSP 0 LDQ
        RBX RSP 8 LDQ
        RCX RSP 16 LDQ
        RDX RSP 24 LDQ
        RSP 0  RCX STQ
        RSP 8  RDX STQ
        RSP 16 RAX STQ
        RSP 24 RBX STQ
        NEXT,

    0 S" ?DUP" S" QDUP" _DEFCODE
        RAX RSP 0 LDQ
        RAX RAX TEST
        JZ: .next
        RAX PUSH
        LBL: .next
        NEXT,

    0 S" 1+" S" INCR" _DEFCODE
        RSP 0 INC-M
        NEXT,

    0 S" 1-" S" DECR" _DEFCODE
        RSP 0 DEC-M
        NEXT,

    0 S" 8+" S" INCR8" _DEFCODE
        RSP 0 8 ADD-MI
        NEXT,

    0 S" 8-" S" DECR8" _DEFCODE
        RSP 0 8 SUB-MI
        NEXT,

    0 S" +" S" ADD" _DEFCODE
        RAX POP
        RSP 0 RAX ADD-MR
        NEXT,

    0 S" -" S" SUB" _DEFCODE
        RAX POP
        RSP 0 RAX SUB-MR
        NEXT,

    0 S" *" S" MUL" _DEFCODE
        RAX POP
        RAX RSP 0 IMUL-RM
        RSP 0 RAX STQ
        NEXT,

    0 S" /MOD" S" DIVMOD" _DEFCODE
        RBX POP
        RAX POP
        CQO
        RBX IDIV
        RDX PUSH
        RAX PUSH
        NEXT,
;

: EMIT-F64-CMP-MEM
    E=  S" ="   S" EQU"   _DEFCMP
    NE= S" <>"  S" NEQ"   _DEFCMP
    L=  S" <"   S" LT"    _DEFCMP
    G=  S" >"   S" GT"    _DEFCMP
    LE= S" <="  S" LE"    _DEFCMP
    GE= S" >="  S" GE"    _DEFCMP

    Z=  S" 0="  S" ZEQU"  _DEFTEST
    NZ= S" 0<>" S" ZNEQU" _DEFTEST
    L=  S" 0<"  S" ZLT"   _DEFTEST
    G=  S" 0>"  S" ZGT"   _DEFTEST
    LE= S" 0<=" S" ZLE"   _DEFTEST
    GE= S" 0>=" S" ZGE"   _DEFTEST

    0 S" AND" S" AND" _DEFCODE
        RAX POP
        RSP 0 RAX AND-MR
        NEXT,

    0 S" OR" S" OR" _DEFCODE
        RAX POP
        RSP 0 RAX OR-MR
        NEXT,

    0 S" XOR" S" XOR" _DEFCODE
        RAX POP
        RSP 0 RAX XOR-MR
        NEXT,

    0 S" INVERT" S" INVERT" _DEFCODE
        RSP 0 NOT-M
        NEXT,

    0 S" EXIT" S" EXIT" _DEFCODE
        RSI POPRSP,
        NEXT,

    0 S" LIT" S" LIT" _DEFCODE
        LODSQ
        RAX PUSH
        NEXT,

    0 S" !" S" STORE" _DEFCODE
        RBX POP
        RAX POP
        RBX 0 RAX STQ
        NEXT,

    0 S" @" S" FETCH" _DEFCODE
        RBX POP
        RAX RBX 0 LDQ
        RAX PUSH
        NEXT,

    0 S" +!" S" ADDSTORE" _DEFCODE
        RBX POP
        RAX POP
        RBX 0 RAX ADD-MR
        NEXT,

    0 S" -!" S" SUBSTORE" _DEFCODE
        RBX POP
        RAX POP
        RBX 0 RAX SUB-MR
        NEXT,

    0 S" C!" S" STOREBYTE" _DEFCODE
        RBX POP
        RAX POP
        RBX 0 AL STB
        NEXT,

    0 S" C@" S" FETCHBYTE" _DEFCODE
        RBX POP
        RAX RAX XOR.
        AL RBX 0 LDB8
        RAX PUSH
        NEXT,

    0 S" W!" S" STOREWORD" _DEFCODE
        RBX POP
        RAX POP
        RBX 0 AX STW
        NEXT,

    0 S" W@" S" FETCHWORD" _DEFCODE
        RBX POP
        RAX RAX XOR.
        AX RBX 0 LDW-M
        RAX PUSH
        NEXT,

    0 S" L!" S" STORELONG" _DEFCODE
        RBX POP
        RAX POP
        RBX 0 EAX STDW
        NEXT,

    0 S" L@" S" FETCHLONG" _DEFCODE
        RBX POP
        EAX RBX 0 LDD
        RAX PUSH
        NEXT,

    0 S" C@C!" S" CCOPY" _DEFCODE
        RBX RSP 8 LDQ
        AL RBX 0 LDB8
        RDI POP
        STOSB
        RDI PUSH
        RSP 8 INC-M
        NEXT,

    0 S" CMOVE" S" CMOVE" _DEFCODE
        RDX RSI MOV
        RCX POP
        RDI POP
        RSI POP
        REP MOVSB
        RSI RDX MOV
        NEXT,
;

: EMIT-F64-VARS-STACKS
    0                0 S" STATE"  S" STATE"  _DEFVAR
    0                0 S" HERE"   S" HERE"   _DEFVAR
    REF NAME_GET_BRK 0 S" LATEST" S" LATEST" _DEFVAR
    0                0 S" S0"     S" S0"     _DEFVAR
    10               0 S" BASE"   S" BASE"   _DEFVAR

    F64_VERSION          0 S" VERSION"   S" VERSION"     _DEFCONST
    REF return_stack_top 0 S" R0"        S" R0"          _DEFCONST
    REF DOCOL            0 S" DOCOL"     S" __DOCOL"     _DEFCONST
    TF_IMMED             0 S" F_IMMED"   S" __F_IMMED"   _DEFCONST
    TF_HIDDEN            0 S" F_HIDDEN"  S" __F_HIDDEN"  _DEFCONST
    TF_LENMASK           0 S" F_LENMASK" S" __F_LENMASK" _DEFCONST

    0 S" >R" S" TOR" _DEFCODE
        RAX POP
        RAX PUSHRSP,
        NEXT,

    0 S" R>" S" FROMR" _DEFCODE
        RAX POPRSP,
        RAX PUSH
        NEXT,

    0 S" R@" S" RFETCH" _DEFCODE
        RAX RBP 0 LDQ
        RAX PUSH
        NEXT,

    0 S" RSP@" S" RSPFETCH" _DEFCODE
        RBP PUSH
        NEXT,

    0 S" RSP!" S" RSPSTORE" _DEFCODE
        RBP POP
        NEXT,

    0 S" RDROP" S" RDROP" _DEFCODE
        RBP 8 ADDI
        NEXT,

    0 S" >ITR" S" TOITR" _DEFCODE
        RAX POP
        RAX PUSHITR,
        NEXT,

    0 S" ITR>" S" FROMITR" _DEFCODE
        RAX POPITR,
        RAX PUSH
        NEXT,

    0 S" ITR@" S" ITRFETCH" _DEFCODE
        RAX R15 0 LDQ
        RAX PUSH
        NEXT,

    0 S" ITRSP@" S" ITRSPFETCH" _DEFCODE
        R15 PUSH
        NEXT,

    0 S" ITRRSP!" S" ITRSPSTORE" _DEFCODE
        R15 POP
        NEXT,

    0 S" ITRDROP" S" ITRDROP" _DEFCODE
        R15 8 ADDI
        NEXT,

    0 S" DSP@" S" DSPFETCH" _DEFCODE
        RAX RSP MOV
        RAX PUSH
        NEXT,

    0 S" DSP!" S" DSPSTORE" _DEFCODE
        RSP POP
        NEXT,
;

: EMIT-F64A
    EMIT-F64-START
    EMIT-F64-STACK-MATH
    EMIT-F64-CMP-MEM
    EMIT-F64-VARS-STACKS
;
