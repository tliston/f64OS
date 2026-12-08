#!/usr/bin/env python3
"""
Copy Commodore 64 ROMs into disk_files/c64/roms/ (from ../vice-3.10/data/C64/
if available, otherwise from the official VICE repository) and generate a small
demo.d64 disk image with a BASIC + SID melody + border/color demo for testing.
"""
import os
import shutil
import struct
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VICE_C64 = os.path.join(ROOT, "vice-3.10", "data", "C64")
OUT_DIR = os.path.join(ROOT, "disk_files", "c64")
ROM_DIR = os.path.join(OUT_DIR, "roms")

ROMS = [
    ("basic.rom",   "basic-901226-01.bin",   8192),
    ("kernal.rom",  "kernal-901227-03.bin",  8192),
    ("chargen.rom", "chargen-901225-01.bin", 4096),
]

VICE_URL = "https://raw.githubusercontent.com/VICE-Team/svn-mirror/main/vice/data/C64/"


def install_roms():
    os.makedirs(ROM_DIR, exist_ok=True)
    for dst_name, src_name, expected_sz in ROMS:
        dst = os.path.join(ROM_DIR, dst_name)
        if os.path.exists(dst) and os.path.getsize(dst) == expected_sz:
            print(f"  OK {dst_name} ({expected_sz} bytes)")
            continue
        local_src = os.path.join(VICE_C64, src_name)
        if os.path.exists(local_src) and os.path.getsize(local_src) == expected_sz:
            shutil.copyfile(local_src, dst)
            print(f"  COPIED {src_name} -> {dst_name} ({expected_sz} bytes)")
        else:
            url = VICE_URL + src_name
            print(f"  FETCHING {url} -> {dst_name} ...")
            urllib.request.urlretrieve(url, dst)
            assert os.path.getsize(dst) == expected_sz, f"unexpected size for {dst_name}"


# ---- Minimal C64 BASIC V2 tokenizer + .d64 generator for demo.d64 ---------

TOKENS = [
    ("PRINT", 0x99), ("POKE", 0x97), ("FOR", 0x81), ("NEXT", 0x82),
    ("TO", 0xA4), ("STEP", 0xA9), ("READ", 0x87), ("DATA", 0x83),
    ("RESTORE", 0x8C), ("GOTO", 0x89), ("GOSUB", 0x8D), ("RETURN", 0x8E),
    ("IF", 0x8B), ("THEN", 0xA7), ("REM", 0x8F), ("END", 0x80),
    ("CHR$", 0xC7), ("AND", 0xAF), ("OR", 0xB0), ("INT", 0xB5),
    ("+", 0xAA), ("-", 0xAB), ("*", 0xAC), ("/", 0xAD), ("=", 0xB2),
    ("<", 0xB3), (">", 0xB1),
]


def tokenize_line(text: str) -> bytes:
    out = bytearray()
    i = 0
    in_quote = False
    in_rem = False
    while i < len(text):
        ch = text[i]
        if ch == '"':
            in_quote = not in_quote
            out.append(ord(ch))
            i += 1
            continue
        if in_quote or in_rem:
            out.append(ord(ch))
            i += 1
            continue
        matched = False
        for kw, tok in TOKENS:
            if text.startswith(kw, i):
                out.append(tok)
                if kw == "REM":
                    in_rem = True
                i += len(kw)
                matched = True
                break
        if not matched:
            out.append(ord(ch))
            i += 1
    return bytes(out)


def build_prg(lines) -> bytes:
    addr = 0x0801
    body = bytearray()
    for lnum, text in lines:
        tok = tokenize_line(text)
        next_addr = addr + 2 + 2 + len(tok) + 1
        body += struct.pack("<HH", next_addr, lnum) + tok + b"\x00"
        addr = next_addr
    body += b"\x00\x00"
    return struct.pack("<H", 0x0801) + bytes(body)


def sectors_per_track(t: int) -> int:
    if t <= 17:
        return 21
    if t <= 24:
        return 19
    if t <= 30:
        return 18
    return 17


def ts_offset(t: int, s: int) -> int:
    lba = sum(sectors_per_track(x) for x in range(1, t)) + s
    return lba * 256


def make_demo_d64():
    # A cheerful C64 BASIC + SID 6581 arpeggio & color demo!
    demo_lines = [
        (10, 'PRINT CHR$(147)'),
        (20, 'POKE 53280,6:POKE 53281,6'),
        (30, 'PRINT "   *** F64OS COMMODORE 64 EMULATOR ***"'),
        (40, 'PRINT'),
        (50, 'PRINT "  6510 CPU + VIC-II + SID 6581 + 1541"'),
        (60, 'PRINT "  LOADED FROM VIRTUAL .D64 DISK!"'),
        (70, 'PRINT'),
        (80, 'PRINT "  PLAYING SID MELODY... (RUN/STOP=END)"'),
        (100, 'S=54272:FOR I=0 TO 24:POKE S+I,0:NEXT'),
        (110, 'POKE S+24,15'),
        (120, 'POKE S+5,18:POKE S+6,200'),
        (130, 'POKE S+12,24:POKE S+13,180'),
        (140, 'READ N,H,L'),
        (150, 'IF N=0 THEN RESTORE:GOTO 140'),
        (160, 'POKE 53280,N AND 15'),
        (170, 'POKE S+1,H:POKE S+0,L:POKE S+4,33'),
        (180, 'POKE S+8,H/2:POKE S+7,L:POKE S+11,17'),
        (190, 'FOR D=1 TO 140:NEXT'),
        (200, 'POKE S+4,32:POKE S+11,16'),
        (210, 'FOR D=1 TO 30:NEXT'),
        (220, 'GOTO 140'),
        # Classic C-major / A-minor SID arpeggio (PAL SID freq hi/lo)
        (300, 'DATA 1,17,37, 2,21,154, 3,25,177, 4,34,75'),
        (310, 'DATA 5,25,177, 6,21,154, 7,17,37, 8,14,107'),
        (320, 'DATA 9,19,63, 10,22,227, 11,28,214, 12,38,126'),
        (330, 'DATA 13,28,214, 14,22,227, 15,19,63, 1,17,37'),
        (340, 'DATA 0,0,0'),
    ]
    prg = build_prg(demo_lines)

    img = bytearray(174848)

    # Track 18, Sector 0: BAM
    bam_off = ts_offset(18, 0)
    img[bam_off + 0] = 18  # first dir track
    img[bam_off + 1] = 1   # first dir sector
    img[bam_off + 2] = 0x41  # DOS version 'A'
    for t in range(1, 36):
        spt = sectors_per_track(t)
        ent = bam_off + 4 * t
        mask = (1 << spt) - 1
        img[ent + 0] = spt
        img[ent + 1] = mask & 0xFF
        img[ent + 2] = (mask >> 8) & 0xFF
        img[ent + 3] = (mask >> 16) & 0xFF

    def mark_used(t, s):
        ent = bam_off + 4 * t
        bit = 1 << (s & 7)
        if img[ent + 1 + (s >> 3)] & bit:
            img[ent + 1 + (s >> 3)] &= ~bit
            img[ent + 0] -= 1

    # Mark BAM (18,0) and dir (18,1) used
    mark_used(18, 0)
    mark_used(18, 1)

    # Disk name & ID
    dname = b"F64OS C64 DEMO  "
    img[bam_off + 0x90 : bam_off + 0xA0] = dname
    img[bam_off + 0xA0 : bam_off + 0xA2] = b"\xA0\xA0"
    img[bam_off + 0xA2 : bam_off + 0xA7] = b"64\xA02A"
    img[bam_off + 0xA7 : bam_off + 0xAB] = b"\xA0\xA0\xA0\xA0"

    # Write PRG starting at Track 17, Sector 0
    chunks = [prg[i : i + 254] for i in range(0, len(prg), 254)]
    first_t, first_s = 17, 0
    for idx, ch in enumerate(chunks):
        t, s = 17, idx
        mark_used(t, s)
        off = ts_offset(t, s)
        if idx + 1 < len(chunks):
            img[off + 0] = 17
            img[off + 1] = idx + 1
        else:
            img[off + 0] = 0
            img[off + 1] = len(ch) + 1
        img[off + 2 : off + 2 + len(ch)] = ch

    # Track 18, Sector 1: Directory entry 0 = "SID DEMO" (PRG)
    dir_off = ts_offset(18, 1)
    img[dir_off + 0] = 0
    img[dir_off + 1] = 0xFF
    img[dir_off + 2] = 0x82  # closed PRG
    img[dir_off + 3] = first_t
    img[dir_off + 4] = first_s
    fname = b"SID DEMO" + b"\xA0" * 8
    img[dir_off + 5 : dir_off + 21] = fname
    img[dir_off + 30] = len(chunks) & 0xFF
    img[dir_off + 31] = (len(chunks) >> 8) & 0xFF

    out_path = os.path.join(OUT_DIR, "demo.d64")
    with open(out_path, "wb") as f:
        f.write(img)
    print(f"  CREATED {out_path} ({len(img)} bytes, {len(chunks)} blocks for SID DEMO)")


if __name__ == "__main__":
    install_roms()
    make_demo_d64()
