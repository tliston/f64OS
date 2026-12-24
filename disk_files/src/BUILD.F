\ Self-hosted 64-bit f64OS Kernel Builder & Flasher (Step 3)
\ Reuses existing Stage 1 + Stage 2 (LBAs 0..7) and assembles the entire
\ 64-bit kernel + embedded f64.f in Forth starting at 0x8C00 (LBA 8).
\
\ Usage:
\   LOAD /src/LOADER.F
\   LOAD-FILE /src/BUILD.F
\   BUILD-OS  ( assembles + verifies into RAM at 0x1000000; read-only )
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

HEX
1000000 CONSTANT OS-IMG-BUF    \ Staging buffer for full image (LBAs 0..255)
1001000 CONSTANT OS-KRN-BUF    \ Kernel starts at +4096 (LBA 8)
0008C00 CONSTANT OS-KRN-ORG    \ Target load address of kernel_start
DECIMAL
256 CONSTANT OS-MAX-SECS       \ SUPER_LBA = 256 (never overwrite filesystem!)

0 VALUE OS-READY
0 VALUE OS-TOT-BYTES
0 VALUE OS-TOT-SECS

\ Seed a fixed external symbol (Stage 1/2 addresses used by K_PMA in Step 3)
: SYM-SEED ( addr name-a name-n -- )
    SYM-ADD ?DUP IF
        SWAP OVER SYM-ADDR!
        3 SWAP SYM-FLAGS!
    ELSE
        DROP
    THEN
;

: EMIT-STAGE12-SEEDS
    XASM-PASS 1 = IF
        31834 S" Stage1_entrypoint" SYM-SEED   \ 0x7C5A
        32375 S" e820_mmap_entries" SYM-SEED   \ 0x7E77
        32376 S" e820_mmap_buffer"  SYM-SEED   \ 0x7E78
    THEN
;

: EMIT-ALL-KERNEL
    EMIT-STAGE12-SEEDS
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

: COPY-STAGE12 ( -- )
    8 0 DO
        I  OS-IMG-BUF I 512 * +  SECTOR@
    LOOP
;

: PATCH-AND-VERIFY ( -- ok? )
    \ 1. Check MBR boot signature 0xAA55 at offset 510
    OS-IMG-BUF 510 + W@ 43605 <> IF
        ." ERR: bad MBR signature at offset 510!" CR FALSE EXIT
    THEN
    \ 2. Check Stage 1 sector count opcode (mov cx, imm16 = 0xB9 at offset 0x76)
    OS-IMG-BUF 118 + C@ 185 <> IF
        ." ERR: Stage1 mov cx opcode not found at 0x76!" CR FALSE EXIT
    THEN
    \ 3. Check Stage 2 far jump (EA .. .. 08 00 at offset 0xF80)
    OS-IMG-BUF 3968 + C@ 234 <> OS-IMG-BUF 3971 + C@ 8 <> OR IF
        ." ERR: Stage2 far jump not found at 0xF80!" CR FALSE EXIT
    THEN
    \ 4. Check Kernel address fits in 16-bit far jump offset (< 0x10000)
    REF Kernel 65536 >= IF
        ." ERR: Kernel entry >= 0x10000!" CR FALSE EXIT
    THEN
    \ 5. Check total size fits below SUPER_LBA (256 sectors = 131072 bytes)
    4096 XASM-SIZE + DUP TO OS-TOT-BYTES
    511 + 512 / TO OS-TOT-SECS
    OS-TOT-SECS OS-MAX-SECS > IF
        ." ERR: OS exceeds 256 sectors (" OS-TOT-SECS . ." )!" CR FALSE EXIT
    THEN
    \ 6. Patch Stage 1 sector count and Stage 2 Kernel entry offset
    OS-TOT-SECS 1- OS-IMG-BUF 119 + W!
    REF Kernel     OS-IMG-BUF 3969 + W!
    TRUE
;

: BUILD-OS ( -- )
    0 TO OS-READY
    ." Copying Stage 1+2 (LBAs 0..7)..." CR
    COPY-STAGE12
    ." Assembling 64-bit kernel (2 passes)..." CR
    S" EMIT-ALL-KERNEL" FIND >CFA OS-KRN-BUF OS-KRN-ORG XASM-BUILD
    ?DUP IF
        ." BUILD FAILED with " . ." error(s)!" CR EXIT
    THEN
    PATCH-AND-VERIFY NOT IF
        ." BUILD FAILED verification!" CR EXIT
    THEN
    1 TO OS-READY
    ." BUILD OK!" CR
    ."   Total size:  " OS-TOT-BYTES . ." bytes ("
    OS-TOT-SECS . ." / 256 sectors)" CR
    ."   Symbols:     " SYM-CNT . CR
    BASE @ >R HEX
    ."   Kernel:      0x" REF Kernel U. CR
    ."   f64_start:   0x" REF f64_start U. CR
    ."   cur_dsp:     0x" REF cur_dsp U. CR
    ."   f64_boot:    0x" REF f64_bootstrap_start U.
    ." .. 0x" REF f64_bootstrap_end U. CR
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
    ." Done! Type REBOOT to boot your self-assembled f64OS kernel." CR
;

." Self-hosted kernel builder loaded. Run BUILD-OS to build." CR
