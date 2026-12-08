# Build the f64OS Commodore 64 emulator (c64.bin, powered by floooh/chips).
#
# Output: ../disk_files/c64/c64.bin, loaded by c64.f at 0x1000000.

CC      ?= gcc
LD      ?= ld
OBJCOPY ?= objcopy

ifeq ($(origin CC),default)
  CC := gcc
endif

MACHINE := $(shell $(CC) -dumpmachine)
GCCINC  := $(shell $(CC) -print-file-name=include)
CYGPATH := $(wildcard $(dir $(shell which $(CC) 2>/dev/null))cygpath*)
ifneq (,$(CYGPATH))
  GCCINC := $(shell "$(firstword $(CYGPATH))" -m "$(GCCINC)")
endif

CFLAGS := -O3 -std=gnu11 -ffreestanding -nostdinc -Iinc -I. -isystem $(GCCINC) \
          -mno-red-zone -fno-pic -fno-pie -fno-stack-protector \
          -ffunction-sections -fdata-sections \
          -fno-asynchronous-unwind-tables -fno-unwind-tables \
          -Wall -Wextra -Wno-unused-parameter -Wno-sign-compare \
          -Wno-unused-variable -Wno-unused-function

ifneq (,$(findstring msys,$(MACHINE))$(findstring cygwin,$(MACHINE))$(findstring mingw,$(MACHINE)))
  CFLAGS   += -mno-stack-arg-probe -U__CYGWIN__ -U__MSYS__ -U_WIN32 -U__MINGW32__ -U__MINGW64__
  LDSCRIPT := link-pe.ld
  LDFLAGS  := -m i386pep --image-base=0 --gc-sections
else
  LDSCRIPT := link-elf.ld
  LDFLAGS  := -m elf_x86_64 -z noexecstack --no-relax --gc-sections
endif

OBJDIR := build
OUT    := ../disk_files/c64/c64.bin

HEADERS := c64_d64.h \
           chips/chips_common.h chips/m6502.h chips/m6526.h chips/m6569.h \
           chips/m6581.h chips/m6522.h chips/kbd.h chips/mem.h chips/clk.h \
           systems/c1530.h systems/c1541.h systems/c64.h

.PHONY: all clean
all: $(OUT)

$(OUT): $(OBJDIR)/c64.exe | ../disk_files/c64
	$(OBJCOPY) -O binary $< $@
	@echo "c64.bin: $$(wc -c < $@) bytes"

$(OBJDIR)/c64.exe: $(OBJDIR)/c64_main.o $(LDSCRIPT)
	$(LD) $(LDFLAGS) -T $(LDSCRIPT) -nostdlib -o $@ $(OBJDIR)/c64_main.o -Map=$(OBJDIR)/c64.map

$(OBJDIR)/c64_main.o: c64_main.c $(HEADERS) Makefile | $(OBJDIR)
	@echo "  CC $<"
	@$(CC) $(CFLAGS) -c $< -o $@

$(OBJDIR):
	mkdir -p $(OBJDIR)

../disk_files/c64:
	mkdir -p ../disk_files/c64

clean:
	rm -rf $(OBJDIR) $(OUT)
