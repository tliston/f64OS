SRCDIR	:= $(shell pwd)
S_EXT	:= nasm
S_EXT2  := f
SOURCES_NASM := $(shell find $(SRCDIR) -name "*.$(S_EXT)")
SOURCES_FS := $(shell find $(SRCDIR) -name "*.$(S_EXT2)")
.PHONY: clean doom llm linux atari c64
all: doom llm linux atari c64 os.bin

# DOOM is optional: if doom.bin does not build, os.bin is still made.
doom:
	-$(MAKE) -C doom

# Bare-metal LLM is optional: if llm.bin does not build, os.bin is still made.
llm:
	-$(MAKE) -C llm

# Bare-metal RISC-V Linux emulator is optional: if linux.bin does not build, os.bin is still made.
linux:
	-$(MAKE) -C linux

# Atari 800 emulator (NASM only) is optional: if atari.bin does not build, os.bin is still made.
atari:
	-$(MAKE) -C atari

# Commodore 64 emulator (floooh/chips) is optional: if c64.bin does not build, os.bin is still made.
c64:
	-$(MAKE) -C c64

os.bin: $(SOURCES_ASM) $(SOURCES_NASM) $(SOURCES_FS) $(wildcard disk_files/doom/doom.bin) $(wildcard disk_files/llm/llm.bin) $(wildcard disk_files/linux/linux.bin) $(wildcard disk_files/atari/atari.bin) $(wildcard disk_files/c64/c64.bin) Makefile
	./bootfile_extract.py
	./strip_forth_comments.py > kernel/f64_stripped.f
	nasm -fbin os.nasm -o os.bin
	./bootfile_extend.py

clean:
	rm -f *.bin
	-$(MAKE) -C doom clean
	-$(MAKE) -C llm clean
	-$(MAKE) -C linux clean
	-$(MAKE) -C atari clean
	-$(MAKE) -C c64 clean
