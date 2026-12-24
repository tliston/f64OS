\ 100% Self-Hosted f64OS Builder & Flasher (Byte 0 / LBA 0 -> kernel_end)
\ Assembles Stage 1 (16-bit MBR) + Stage 2 (16-bit -> Long Mode) + 64-bit Kernel
\ + Forth VM + stripped F64 standard library in a single two-pass build!
\
\ Usage:
\   LOAD /src/LOADER.F
\   LOAD-FILE /src/BUILD.F
\   BUILD-OS        ( assembles + verifies into RAM at 0x1000000; read-only )
\   FLASH-OS        ( writes verified image to LBAs 0..N-1; then type REBOOT )

DECIMAL

LOAD-FILE /src/LOADXASM.F
LOAD-FILE /src/K_VGA.F
LOAD-FILE /src/K_IDT.F
LOAD-FILE /src/K_ISR.F
LOAD-FILE /src/K_PMA.F
LOAD-FILE /src/K_TASK.F
LOAD-FILE /src/K_MAIN.F
LOAD-FILE /src/K_F64A.F
LOAD-FILE /src/K_F64B.F
LOAD-FILE /src/K_F64C.F
LOAD-FILE /src/S1_BOOT.F
LOAD-FILE /src/S2_BOOT.F

HEX
1000000 CONSTANT OS-IMG-BUF    \ Staging buffer for full image (LBAs 0..255)
0007C00 CONSTANT OS-IMG-ORG    \ BIOS load address (0x7C00)
DECIMAL
256 CONSTANT OS-MAX-SECS       \ SUPER_LBA = 256 (never overwrite filesystem!)

0 VALUE OS-READY
0 VALUE OS-TOT-BYTES
0 VALUE OS-TOT-SECS

: EMIT-FULL-OS
    EMIT-STAGE1
    EMIT-STAGE2
    LBL: kernel_start
    EMIT-VGA
    EMIT-IDT
    EMIT-ISR
    EMIT-PMA
    EMIT-TASK
    EMIT-MAIN
    EMIT-F64A
    EMIT-F64B
    EMIT-F64C
    512 ALIGN0,
    LBL: kernel_end
;

\ Simple FNV-1a 64-bit hash over the assembled image (for Gen1 == Gen2 proof!)
HEX
CBF29CE484222325 CONSTANT FNV-OFF
00000100000001B3 CONSTANT FNV-PRIME
DECIMAL

: OS-HASH ( -- hash64 )
    FNV-OFF
    OS-TOT-BYTES 0 DO
        OS-IMG-BUF I + C@ XOR
        FNV-PRIME *
    LOOP
;

: VERIFY-OS ( -- ok? )
    OS-IMG-BUF 510 + W@ 43605 <> IF
        ." ERR: bad MBR signature at offset 510!" CR FALSE EXIT
    THEN
    REF stage2_start 32256 <> IF
        ." ERR: stage2_start != 0x7E00!" CR FALSE EXIT
    THEN
    REF Kernel 65536 >= IF
        ." ERR: Kernel entry >= 0x10000!" CR FALSE EXIT
    THEN
    XASM-SIZE DUP TO OS-TOT-BYTES
    511 + 512 / TO OS-TOT-SECS
    OS-TOT-SECS OS-MAX-SECS > IF
        ." ERR: OS exceeds 256 sectors (" OS-TOT-SECS . ." )!" CR FALSE EXIT
    THEN
    TRUE
;

: BUILD-OS ( -- )
    0 TO OS-READY
    ." Assembling complete f64OS (Stage1 + Stage2 + Kernel, 2 passes)..." CR
    S" EMIT-FULL-OS" FIND >CFA OS-IMG-BUF OS-IMG-ORG XASM-BUILD
    ?DUP IF
        ." BUILD FAILED with " . ." error(s)!" CR EXIT
    THEN
    VERIFY-OS NOT IF
        ." BUILD FAILED verification!" CR EXIT
    THEN
    1 TO OS-READY
    ." BUILD OK! (100% NASM-free)" CR
    ."   Total size:  " OS-TOT-BYTES . ." bytes ("
    OS-TOT-SECS . ." / 256 sectors)" CR
    ."   Symbols:     " SYM-CNT . CR
    BASE @ >R HEX
    ."   Stage1:      0x" REF stage1_start U. ." .. 0x" REF stage1_end U. CR
    ."   Stage2:      0x" REF stage2_start U. ." .. 0x" REF stage2_end U. CR
    ."   Kernel:      0x" REF Kernel U. CR
    ."   f64_start:   0x" REF f64_start U. CR
    ."   cur_dsp:     0x" REF cur_dsp U. CR
    ."   FNV-1a hash: 0x" OS-HASH U. CR
    R> BASE !
    ." Run FLASH-OS to write LBAs 0.." OS-TOT-SECS 1- . ." then REBOOT." CR
;

: FLASH-OS ( -- )
    OS-READY 0= IF
        ." No verified build in RAM! Run BUILD-OS first." CR EXIT
    THEN
    ." Flashing " OS-TOT-SECS . ." sectors to disk..." CR
    OS-TOT-SECS 0 DO
        I  OS-IMG-BUF I 512 * +  SECTOR!
    LOOP
    ." Done! Type REBOOT to boot your 100% self-hosted f64OS!" CR
;

." 100% self-hosted f64OS builder loaded. Run BUILD-OS to build." CR
