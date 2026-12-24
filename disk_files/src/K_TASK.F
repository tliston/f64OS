\ 64-bit Preemptive Multitasking & Task State (ported from kernel/tasking.nasm)
\ Requires: LOADXASM.F

DECIMAL

\ Task State struct layout (matches NASM STRUC TS exactly)
0
    2 FIELD TS.status
    8 FIELD TS.rip
    8 FIELD TS.rax
    8 FIELD TS.rbx
    8 FIELD TS.rcx
    8 FIELD TS.rdx
    8 FIELD TS.rbp
    8 FIELD TS.rsi
    8 FIELD TS.rdi
    8 FIELD TS.rsp
    8 FIELD TS.r8
    8 FIELD TS.r9
    8 FIELD TS.r10
    8 FIELD TS.r11
    8 FIELD TS.r12
    8 FIELD TS.r13
    8 FIELD TS.r14
    8 FIELD TS.r15
    2 FIELD TS.cs
    2 FIELD TS.ds
    2 FIELD TS.es
    2 FIELD TS.fs
    2 FIELD TS.gs
    2 FIELD TS.ss
    8 FIELD TS.cr3
    8 FIELD TS.rflags
CONSTANT TS.SIZE

: EMIT-TASK-DATA
    8 ALIGN0,
    LBL: num_tasks        0 Q,
    LBL: active_task_slot 0 Q,
    LBL: stack_allocation 0 Q,
    LBL: code_segment     0 Q,
    LBL: return_address   0 Q,
    LBL: stack_segment    0 Q,
    LBL: stack_pointer    0 Q,
    LBL: rflags           0 Q,

    LBL: TS0  TS.SIZE ZERO,
    LBL: TS1  TS.SIZE ZERO,
    LBL: TS2  TS.SIZE ZERO,

    8 ALIGN0,
    LBL: TS_ARRAY
    REF TS0 Q,
    REF TS1 Q,
    REF TS2 Q,
;

: EMIT-TASK-SAVE-LOAD
    LBL: Save_task_state
    R15 PUSH
    R15 PUSH
    RAX PUSH
    RAX REF active_task_slot LDQ-A
    R15 REF TS_ARRAY RAX 8 LDQ-AX
    RAX REF code_segment LDQ-A
    R15 TS.cs RAX STQ
    RAX REF return_address LDQ-A
    R15 TS.rip RAX STQ
    RAX REF stack_segment LDQ-A
    R15 TS.ss RAX STQ
    RAX REF stack_pointer LDQ-A
    R15 TS.rsp RAX STQ
    RAX REF rflags LDQ-A
    R15 TS.rflags RAX STQ
    RAX POP
    R15 TS.rax RAX STQ
    R15 TS.rbx RBX STQ
    R15 TS.rcx RCX STQ
    R15 TS.rdx RDX STQ
    R15 TS.rbp RBP STQ
    R15 TS.rsi RSI STQ
    R15 TS.rdi RDI STQ
    R15 TS.r8  R8  STQ
    R15 TS.r9  R9  STQ
    R15 TS.r10 R10 STQ
    R15 TS.r11 R11 STQ
    R15 TS.r12 R12 STQ
    R15 TS.r13 R13 STQ
    R15 TS.r14 R14 STQ
    R15 TS.r15 POP-M
    R15 POP
    RET

    LBL: Load_task_state
    RAX REF active_task_slot LDQ-A
    R15 REF TS_ARRAY RAX 8 LDQ-AX
    RAX R15 TS.rip LDQ
    REF return_address RAX STQ-A
    RAX R15 TS.cs LDQ
    REF code_segment RAX STQ-A
    RAX R15 TS.ss LDQ
    REF stack_segment RAX STQ-A
    RAX R15 TS.rsp LDQ
    REF stack_pointer RAX STQ-A
    RAX R15 TS.rflags LDQ
    REF rflags RAX STQ-A
    RAX R15 TS.rax LDQ
    RBX R15 TS.rbx LDQ
    RCX R15 TS.rcx LDQ
    RDX R15 TS.rdx LDQ
    RBP R15 TS.rbp LDQ
    RSI R15 TS.rsi LDQ
    RDI R15 TS.rdi LDQ
    R8  R15 TS.r8  LDQ
    R9  R15 TS.r9  LDQ
    R10 R15 TS.r10 LDQ
    R11 R15 TS.r11 LDQ
    R12 R15 TS.r12 LDQ
    R13 R15 TS.r13 LDQ
    R14 R15 TS.r14 LDQ
    R15 TS.r15 PUSH-M
    R15 POP
    RET
;

: EMIT-TASK-CTRL
    LBL: Create_task
    RAX PUSH  R15 PUSH
    PUSHFQ
    RAX RSP 0 LDQ
    RAX 512 ORI               \ Ensure IF (bit 9) is set
    REF rflags RAX STQ-A
    RSP 8 ADDI
    REF code_segment CS ST-SR-A
    REF stack_segment SS ST-SR-A
    RAX REF num_tasks LDQ-A
    REF active_task_slot RAX STQ-A
    CALL: Save_task_state
    R15 REF TS_ARRAY RAX 8 LDQ-AX
    R15 TS.rip RSI STQ
    RAX REF stack_allocation LDQ-A
    R15 TS.rsp RAX STQ
    REF stack_allocation 4096 SUB-AI
    REF num_tasks INC-A
    R15 POP  RAX POP
    RET

    LBL: Yield_task
    CLI
    REF return_address POP-A
    REF code_segment CS ST-SR-A
    PUSHFQ
    REF rflags POP-A
    REF rflags 512 OR-AI
    REF stack_pointer RSP STQ-A
    REF stack_segment SS ST-SR-A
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
    IRETQ
;

: EMIT-TASK
    EMIT-TASK-DATA
    EMIT-TASK-SAVE-LOAD
    EMIT-TASK-CTRL
;
