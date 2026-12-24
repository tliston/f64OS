\ Step 2 bit-for-bit verification test for EMBED-FORTH
\ Compares EMBED-FORTH output on F64_RAW.F (71 KiB kernel/f64.f) byte-for-byte
\ against F64_REF.F (14,132-byte kernel/f64_stripped.f from Python).

DECIMAL
HEX 1040000 DECIMAL CONSTANT REF-BUF

0 VALUE REF-LBA
0 VALUE REF-SIZE
0 VALUE REF-SECS
0 VALUE DIFF-CNT

: LOAD-REF ( addr len -- size )
    ENTER-PATH-DIR NOT IF 2DROP 0 EXIT THEN
    FIND-ENTRY ORIG-CWD TO CWD-LBA
    ?DUP 0= IF ." REF file not found" CR 0 EXIT THEN
    DUP DE-LBA TO REF-LBA
    DE-SIZE TO REF-SIZE
    REF-SIZE 511 + 512 / TO REF-SECS
    REF-SECS 0 DO
        REF-LBA I +
        REF-BUF I 512 * +
        SECTOR@
    LOOP
    REF-SIZE
;

: TEST-EMBED-PASS
    LBL: f64_bootstrap_start
    EMBED-FORTH /src/TESTS/F64_RAW.F
    LBL: f64_bootstrap_end
;

: RUN-XEMBED-TEST
    ." Running 2-pass EMBED-FORTH on F64_RAW.F..." CR
    S" TEST-EMBED-PASS" FIND >CFA 16777216 31744 XASM-BUILD
    ." Build errors: " . CR
    ." Stripped size: " XASM-SIZE . ." bytes" CR

    S" /src/TESTS/F64_REF.F" LOAD-REF
    ." Reference size: " DUP . ." bytes" CR

    DUP XASM-SIZE <> IF
        ." FAIL: size mismatch!" CR
        DROP EXIT
    THEN

    0 TO DIFF-CNT
    0 DO
        16777216 I + C@
        REF-BUF  I + C@
        <> IF
            DIFF-CNT 10 < IF
                ." Diff at offset " I .
                ." got=" 16777216 I + C@ .
                ." ref=" REF-BUF I + C@ . CR
            THEN
            1 +TO DIFF-CNT
        THEN
    LOOP

    DIFF-CNT 0= IF
        ." EXACT BIT-FOR-BIT MATCH across all " XASM-SIZE . ." bytes!" CR
    ELSE
        ." FAIL: " DIFF-CNT . ." byte(s) differed." CR
    THEN
;

RUN-XEMBED-TEST
