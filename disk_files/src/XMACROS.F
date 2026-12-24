DECIMAL
: NEXT,  
	REF CUR_DSP RSP STQ-A
	RAX RSI 0 LDQ
	RSI 8 ADDI
	RAX 0 JMP-M
;

: PUSHRSP, ( reg -- )
	RBP RBP -8 LEA
	RBP 0 ROT STQ
;

: POPRSP, ( reg -- )
	RBP 0 LDQ
	RBP RBP 8 LEA
;

: PUSHITR, ( reg -- )
	R15 R15 -8 LEA
	R15 0 ROT STQ
;

: POPITR, ( reg -- )
	R15 0 LDQ
	R15 R15 8 LEA
;

48 ALLOT CONSTANT XM-BUF
0 VALUE XM-LEN

: XM-PREF ( pref-a pref-n lbl-a lbl-n -- buf len )
    >R >R
    DUP TO XM-LEN
    XM-BUF SWAP CMOVE
    R> R>
    DUP >R
    XM-BUF XM-LEN + SWAP CMOVE
    R> +TO XM-LEN
    XM-BUF XM-LEN
;

\ --- Target Dictionary Header & Word-Defining Macros -----------------

HEX
80 CONSTANT TF_IMMED
20 CONSTANT TF_HIDDEN
1F CONSTANT TF_LENMASK
DECIMAL

0 VALUE TARGET-LINK

0 VALUE XM-FLAGS
0 VALUE XM-NAME-A
0 VALUE XM-NAME-N
0 VALUE XM-LBL-A
0 VALUE XM-LBL-N

\ Shared dictionary header emitter:
\   align 8 -> NAME_<lbl>: dq TARGET-LINK, db (len|flags), db name -> align 8
: XM-HDR ( flags name-a name-n lbl-a lbl-n -- )
    TO XM-LBL-N  TO XM-LBL-A
    TO XM-NAME-N TO XM-NAME-A
    TO XM-FLAGS
    8 ALIGN0,
    S" NAME_" XM-LBL-A XM-LBL-N XM-PREF _LBL:
    TARGET-PC >R
    TARGET-LINK Q,
    R> TO TARGET-LINK
    XM-NAME-N XM-FLAGS OR B,
    XM-NAME-A XM-NAME-N BYTES,
    8 ALIGN0,
;

\ Native Forth primitive (replaces NASM `defcode name, label, flags`).
\ Use inside compiled EMIT words (so S" compiles distinct LITSTRINGs):
\   0 S" DROP" S" DROP" _DEFCODE
\       RAX POP
\       NEXT,
\   TF_IMMED S" [" S" LBRAC" _DEFCODE
: _DEFCODE ( flags name-a name-n lbl-a lbl-n -- )
    XM-HDR
    XM-LBL-A XM-LBL-N _LBL:
    S" CODE_" XM-LBL-A XM-LBL-N XM-PREF _REF Q,
    8 ALIGN0,
    S" CODE_" XM-LBL-A XM-LBL-N XM-PREF _LBL:
;

: _DEFWORD ( flags name-a name-n lbl-a lbl-n -- )
    XM-HDR
    XM-LBL-A XM-LBL-N _LBL:
    REF DOCOL Q,
;

: _DEFVAR ( init flags name-a name-n lbl-a lbl-n -- )
    _DEFCODE
    S" VAR_" XM-LBL-A XM-LBL-N XM-PREF _REF PUSHI32
    NEXT,
    8 ALIGN0,
    S" VAR_" XM-LBL-A XM-LBL-N XM-PREF _LBL:
    Q,
;

: _DEFCONST ( val flags name-a name-n lbl-a lbl-n -- )
    _DEFCODE
    PUSHI32
    NEXT,
;

0 VALUE XM-CC

\ Comparison primitive (replaces NASM `defcmp name, label, cc`)
\ Usage: E= S" =" S" EQU" _DEFCMP
: _DEFCMP ( cc name-a name-n lbl-a lbl-n -- )
    TO XM-LBL-N  TO XM-LBL-A
    TO XM-NAME-N TO XM-NAME-A
    TO XM-CC
    0 XM-NAME-A XM-NAME-N XM-LBL-A XM-LBL-N _DEFCODE
    RAX POP
    RSP 0 RAX CMP-MR
    AL XM-CC SETCC
    RAX AL LDB-R
    RSP 0 RAX STQ
    NEXT,
;

\ Zero-test primitive (replaces NASM `deftest name, label, cc`)
\ Usage: Z= S" 0=" S" ZEQU" _DEFTEST
: _DEFTEST ( cc name-a name-n lbl-a lbl-n -- )
    TO XM-LBL-N  TO XM-LBL-A
    TO XM-NAME-N TO XM-NAME-A
    TO XM-CC
    0 XM-NAME-A XM-NAME-N XM-LBL-A XM-LBL-N _DEFCODE
    RSP 0 0 CMP-MI
    AL XM-CC SETCC
    RAX AL LDB-R
    RSP 0 RAX STQ
    NEXT,
;

\ 16-byte 64-bit IDT gate descriptor (replaces NASM `.idtentry`)
\ Usage: REF ISR_systimer 8 142 IDT-ENTRY,
: IDT-ENTRY, ( isr-addr sel attr -- )
    >R >R
    DUP 65535 AND W,
    R> W,
    0 B,
    R> B,
    DUP 16 RSHIFT 65535 AND W,
    32 RSHIFT D,
    0 D,
;

\ Struct field offset helper (replaces NASM `STRUC` / `ISTRUC`)
\ Usage: 0  2 FIELD TS.STATUS  8 FIELD TS.RIP  ...  CONSTANT TS.SIZE
: FIELD ( offset size "name" -- offset' )
    OVER CONSTANT +
;
