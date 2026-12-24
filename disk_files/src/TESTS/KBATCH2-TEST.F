\ Compile-check for Batches 1 + 2: VGA, IDT, ISR, PMA, TASK, MAIN
\ Load /src/LOADER.F and /src/LOADXASM.F first.

LOAD-FILE /src/K_VGA.F
LOAD-FILE /src/K_IDT.F
LOAD-FILE /src/K_ISR.F
LOAD-FILE /src/K_PMA.F
LOAD-FILE /src/K_TASK.F
LOAD-FILE /src/K_MAIN.F

DECIMAL

: TEST-KBATCH2
    LBL: kernel_start
    EMIT-VGA
    EMIT-IDT
    EMIT-ISR
    EMIT-PMA
    EMIT-TASK
    EMIT-MAIN
    LBL: kernel_end

    \ Stub remaining Stage1/2 and K_F64 labels for this standalone check
    LBL: Stage1_entrypoint
    LBL: e820_mmap_entries
    LBL: e820_mmap_buffer
    LBL: f64_start
    LBL: cur_dsp
    LBL: var_S0
    LBL: var_HERE
;

HEX
S" TEST-KBATCH2" FIND >CFA 1001000 8C00 XASM-BUILD
." Batch 1+2 errors: " . CR
." Batch 1+2 size:   0x" XASM-SIZE U. ." (" DECIMAL XASM-SIZE . ." bytes)" CR
." Total symbols:    " SYM-CNT . CR
