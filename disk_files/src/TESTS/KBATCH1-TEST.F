\ Compile-check for Batch 1 kernel modules: K_VGA, K_IDT, K_TASK, K_PMA
\ Load /src/LOADER.F and /src/LOADXASM.F first.

LOAD-FILE /src/K_VGA.F
LOAD-FILE /src/K_IDT.F
LOAD-FILE /src/K_TASK.F
LOAD-FILE /src/K_PMA.F

DECIMAL

: TEST-KBATCH1
    LBL: kernel_start
    EMIT-VGA
    EMIT-IDT
    EMIT-PMA
    EMIT-TASK
    LBL: kernel_end

    \ Stub external labels from Stage1/2 and K_ISR for this standalone check
    LBL: Stage1_entrypoint
    LBL: e820_mmap_entries
    LBL: e820_mmap_buffer
    LBL: ISR_dummy
    LBL: ISR_Division_by_Zero
    LBL: ISR_Invalid_Opcode
    LBL: ISR_GPF
    LBL: ISR_Page_Fault
    LBL: ISR_Alignment_Check
    LBL: ISR_systimer
    LBL: ISR_keyboard
    LBL: ISR_mouse
;

HEX
S" TEST-KBATCH1" FIND >CFA 1001000 8C00 XASM-BUILD
." Batch 1 errors: " . CR
." Batch 1 size:   0x" XASM-SIZE U. ." (" DECIMAL XASM-SIZE . ." bytes)" CR
." Total symbols:  " SYM-CNT . CR
