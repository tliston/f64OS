# f64OS
A 64-bit, bootable, preemptively multitasking kernel that loads and runs my 64-bit Forth implementation on a VGA console.
<center>
<kbd>
<img src="https://github.com/tliston/f64OS/blob/main/images/f64OS.png" border=3 bordercolor="white">
<br>Computing up to the 90th Fibonacci number.
</kbd>
</center>

## Overview
* The OS boots to a Forth REPL, extended to provide OS-type functionality. Forth is implemented with a minimal set of bootstrapping words in x64 assembly. The remainder of the language is written in Forth itself.
* Runs under QEMU.
* Preemptively multitasking (w/Yield_task to allow for smoother operation...).
* Status bar (implemented as a second task) shows stack depth and clock ticks.
* Provides a minimal filesystem with directories and subdirectories.
  * LS / CD / MKDIR/ RM / RMDIR / CREATE-FILE / PWD / INCLUDE / CP / MV.
* NEW: Supports full paths for filesystem tools.
* Has a minimal screen-based text editor, written in Forth (edit.f), with the ability to drop back to the Forth interpreter to test code.
* The text editor now keeps track of indentation level (TAB) and saves the current file with the HOME key.
* You can edit any of the files and easily rebuild the os.bin filesystem.
* You can edit the editor (edit.f) inside itself and redeploy immediately to see your changes.
* Runs DOOM as a native 64-bit binary, loaded from the filesystem by Forth. See [doom/README.md](doom/README.md).
* Includes an Atari 800/XL/XE emulator in x86-64 assembly (no C), loaded by Forth (`atari.f`). It runs cartridges, XEX, ATR, and CAS files. It uses the Atari ROMs if you supply them. If you do not supply them, it uses the free AltirraOS and Altirra BASIC ROMs from the repository. Two free games, Scorch and KRET - The Mole, are also in the repository. See [atari/README.md](atari/README.md).
* Includes a Forth-based 64-bit x86-64 assembler (`asm.f`), loadable via `INCLUDE`, capable of assembling inline native words or standalone flat binaries executed via `CALL-NATIVE`. See [ASM_F.md](ASM_F.md) for more information. Also see below for new developments for assembly language.
* Includes f64 BASIC V2, a Commodore 64 BASIC V2 interpreter written in Forth, with a C64 screen in VGA mode 13h. It runs the Thatcher program (`thatcher_c64.txt`). See [BASIC.md](BASIC.md).
* While a Forth-based Commodore BASIC V2 interpreter is cool, why not emulate an entire C64? Yep, using CALL-NATIVE we have an emulated C64 running in f64OS! See [C64.md](C64.md).
* Includes a Forth-based Z-Machine interpreter (v1-v5, v7-v8) for Interactive Fiction (IF) games (ex., Zork).
* f64OS now has a minimal TCP/IP stack. See [NET_F.md](NET_F.md) for additional detail.
* remote.f leverages the TCP/IP stack to provide TELNETD / NET-RECV / NET-SEND / HTTP-FETCH. See [REMOTE_F.md](REMOTE_F.md) for more information.
* NEW: The ultimate upgrade. f64OS now self-hosts. I've made a separate, targeted assembler, a loader, and a build/flash tool that lets you edit, rebuild, and flash a new version of the OS to disk from within the f64 REPL. (LOAD src/loader.f, LOAD-FILE src/build.f, BUILD-OS, FLASH-OS, REBOOT). The full (pre-XMAS-MODE) NASM kernel code has been ported to the f64OS assembler syntax in the /src directory. There is a 16-bit assembler that also builds Stage 1 and Stage 2. Every single byte of the OS is generated from inside f64OS itself!
  * Byte 0 (EB 58 90) through kernel_end: 16-bit Real Mode MBR + Stage 2 (E820, A20, 1 GiB paging, GDT, PIC, Long Mode transition) + 64-bit kernel (VGA, IDT, ISRs, PMA, preemptive tasking) + full 64-bit Forth VM + comment-stripped 4-file Forth standard library—100% assembled by f64OS inside f64OS.
  * Every single source file in /src/ (bootloader, kernel, VM, Forth library, cross-assembler, macros, comment stripper, builder) fits inside edit.f's 512-line / 80-column bounds—so you can literally boot os.bin directly in QEMU (./run_it.sh ), edit any part of the OS inside edit.f, run BUILD-OS FLASH-OS, and REBOOT straight into your new OS. Once you have generated an initial os.bin file, you don't need anything else to tinker with the OS itself.
* NEW: The editor (edit.f) now supports files up to 2048 lines! I've also added OS-level support for CTRL keys and upgraded edit.f so it now supports visually marking blocks (CTRL-b) and line/block CUT (CTRL-x), COPY (CTRL-c), and PASTE (CTRL-v)! All the work on edit.f was dogfooded within f64OS using edit.f to edit itself. (And let me tell you... cut/copy/paste really help!)
* NEW: Added FIND (CTRL-f) and GOTO LINE (CTRL-g) to edit.f (Again, written entirely in f64OS using edit.f to edit itself... Dogfooding at its finest!)
