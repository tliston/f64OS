/*
 * c64_main.c - Bare-metal Commodore 64 emulator for f64OS (CALL-NATIVE).
 *
 * Powered by Andre Weissflog's floooh/chips (m6502, m6526, m6569, m6581,
 * c1530, c64) plus a virtual Commodore 1541 IEC device 8 (.d64) via C64
 * KERNAL V3 serial bus traps.
 *
 * Video:    VGA Mode 13h (320x200, 256 colors) with the 16-color Pepto C64
 *           palette. F9 toggles 1:1 crisp 320x200 active area vs scaled
 *           384x264 view with borders.
 * Sound:    Sound Blaster 16 (22050 Hz, 8-bit unsigned stereo auto-init DMA
 *           at boot->dma_buf below 16 MiB). F10 toggles mute.
 * Input:    Raw Set-1 PS/2 scancodes from f64OS KSERVICES->scan_ring.
 * Disk/PRG: Supports .d64 (Device 8: LOAD "$",8 / LOAD "*",8,1 / SAVE),
 *           .prg (quickload + RUN), and .tap (C1530 datasette).
 */
#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdalign.h>
#include <string.h>

/* Freestanding string primitives (exported for compiler-generated struct copies) */
__attribute__((optimize("no-tree-loop-distribute-patterns")))
void *memcpy(void *dst, const void *src, size_t n) {
    uint8_t *d = (uint8_t *)dst;
    const uint8_t *s = (const uint8_t *)src;
    while (n--) *d++ = *s++;
    return dst;
}

__attribute__((optimize("no-tree-loop-distribute-patterns")))
void *memmove(void *dst, const void *src, size_t n) {
    uint8_t *d = (uint8_t *)dst;
    const uint8_t *s = (const uint8_t *)src;
    if (d < s) {
        while (n--) *d++ = *s++;
    } else if (d > s) {
        d += n;
        s += n;
        while (n--) *--d = *--s;
    }
    return dst;
}

__attribute__((optimize("no-tree-loop-distribute-patterns")))
void *memset(void *dst, int c, size_t n) {
    uint8_t *d = (uint8_t *)dst;
    uint8_t v = (uint8_t)c;
    while (n--) *d++ = v;
    return dst;
}

size_t strlen(const char *s) {
    size_t n = 0;
    while (s[n]) n++;
    return n;
}

#define CHIPS_ASSERT(c) ((void)0)
#define assert(c) ((void)0)
#define CHIPS_IMPL
#include "chips/chips_common.h"
#include "chips/m6502.h"
#include "chips/m6526.h"
#include "chips/m6569.h"
#include "chips/m6581.h"
#include "chips/m6522.h"
#include "chips/kbd.h"
#include "chips/mem.h"
#include "chips/clk.h"
#include "systems/c1530.h"
#include "systems/c1541.h"
#include "systems/c64.h"

#include "c64_d64.h"

/* ---- f64OS kernel interface -------------------------------------------- */

struct f64_ksvc {
    uint64_t          version;
    volatile uint64_t *ticks;
    volatile uint8_t  *scan_ring;
    volatile uint8_t  *scan_wpos;
    volatile uint8_t  *kbd_wpos;
    volatile uint8_t  *kbd_rpos;
    volatile uint8_t  *mouse_ring;
    volatile uint8_t  *mouse_wpos;
};

#define C64_FLAG_QUIET   (1ULL << 0)
#define C64_FLAG_AUTORUN (1ULL << 1)
#define C64_FLAG_BORDERS (1ULL << 2)

struct f64_c64_boot {
    uint64_t         version;        /* 1 */
    struct f64_ksvc *ksvc;
    uint8_t         *rom_basic;      /* 8192 bytes */
    uint64_t         rom_basic_sz;
    uint8_t         *rom_kernal;     /* 8192 bytes */
    uint64_t         rom_kernal_sz;
    uint8_t         *rom_char;       /* 4096 bytes */
    uint64_t         rom_char_sz;
    uint8_t         *file_data;      /* optional .d64 / .prg / .tap */
    uint64_t         file_size;
    const char      *file_name;
    uint64_t         file_name_len;
    uint8_t         *dma_buf;        /* 64 KiB aligned, below 16 MiB */
    uint64_t         flags;
    uint8_t         *work_mem;       /* >= 512 KiB for c64_t + d64_drive_t */
};

extern uint8_t __bss_start[];
extern uint8_t __bss_end[];

static inline void outb(uint16_t port, uint8_t v) {
    __asm__ volatile("outb %0, %1" : : "a"(v), "Nd"(port));
}

static inline uint8_t inb(uint16_t port) {
    uint8_t v;
    __asm__ volatile("inb %1, %0" : "=a"(v) : "Nd"(port));
    return v;
}

static inline void f64_hlt(void) {
    __asm__ volatile("hlt");
}

/* ---- VGA Mode 13h (320x200x256) ---------------------------------------- */

#define VGA_AC_INDEX     0x3C0
#define VGA_AC_READ      0x3C1
#define VGA_MISC_WRITE   0x3C2
#define VGA_SEQ_INDEX    0x3C4
#define VGA_SEQ_DATA     0x3C5
#define VGA_DAC_RINDEX   0x3C7
#define VGA_DAC_WINDEX   0x3C8
#define VGA_DAC_DATA     0x3C9
#define VGA_MISC_READ    0x3CC
#define VGA_GC_INDEX     0x3CE
#define VGA_GC_DATA      0x3CF
#define VGA_CRTC_INDEX   0x3D4
#define VGA_CRTC_DATA    0x3D5
#define VGA_INSTAT_READ  0x3DA

#define VGA_GRAPHICS ((volatile uint8_t *)0xA0000)
#define VGA_TEXT     ((volatile uint8_t *)0xB8000)
#define TEXT_BYTES   (80 * 25 * 2)
#define FONT_BYTES   (256 * 32)

struct vga_regs {
    uint8_t misc;
    uint8_t seq[5];
    uint8_t crtc[25];
    uint8_t gc[9];
    uint8_t ac[21];
};

static const struct vga_regs mode13h = {
    0x63,
    { 0x03, 0x01, 0x0F, 0x00, 0x0E },
    { 0x5F, 0x4F, 0x50, 0x82, 0x54, 0x80, 0xBF, 0x1F, 0x00, 0x41, 0x00, 0x00,
      0x00, 0x00, 0x00, 0x00, 0x9C, 0x0E, 0x8F, 0x28, 0x40, 0x96, 0xB9, 0xA3,
      0xFF },
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x40, 0x05, 0x0F, 0xFF },
    { 0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0A, 0x0B,
      0x0C, 0x0D, 0x0E, 0x0F, 0x41, 0x00, 0x0F, 0x00, 0x00 }
};

static struct vga_regs saved_regs;
static uint8_t saved_text[TEXT_BYTES];
static uint8_t saved_font[FONT_BYTES];
static uint8_t saved_dac[768];

static uint8_t seq_read(int i)  { outb(VGA_SEQ_INDEX, i);  return inb(VGA_SEQ_DATA); }
static uint8_t gc_read(int i)   { outb(VGA_GC_INDEX, i);   return inb(VGA_GC_DATA); }
static uint8_t crtc_read(int i) { outb(VGA_CRTC_INDEX, i); return inb(VGA_CRTC_DATA); }
static void seq_write(int i, uint8_t v)  { outb(VGA_SEQ_INDEX, i);  outb(VGA_SEQ_DATA, v); }
static void gc_write(int i, uint8_t v)   { outb(VGA_GC_INDEX, i);   outb(VGA_GC_DATA, v); }
static void crtc_write(int i, uint8_t v) { outb(VGA_CRTC_INDEX, i); outb(VGA_CRTC_DATA, v); }

static void vga_read_regs(struct vga_regs *r) {
    r->misc = inb(VGA_MISC_READ);
    for (int i = 0; i < 5; i++)  r->seq[i] = seq_read(i);
    for (int i = 0; i < 25; i++) r->crtc[i] = crtc_read(i);
    for (int i = 0; i < 9; i++)  r->gc[i] = gc_read(i);
    for (int i = 0; i < 21; i++) {
        (void)inb(VGA_INSTAT_READ);
        outb(VGA_AC_INDEX, i);
        r->ac[i] = inb(VGA_AC_READ);
    }
    (void)inb(VGA_INSTAT_READ);
    outb(VGA_AC_INDEX, 0x20);
}

static void vga_write_regs(const struct vga_regs *r) {
    outb(VGA_MISC_WRITE, r->misc);
    for (int i = 0; i < 5; i++) seq_write(i, r->seq[i]);
    crtc_write(0x03, crtc_read(0x03) | 0x80);
    crtc_write(0x11, crtc_read(0x11) & ~0x80);
    for (int i = 0; i < 25; i++) {
        uint8_t v = r->crtc[i];
        if (i == 0x03) v |= 0x80;
        if (i == 0x11) v &= ~0x80;
        crtc_write(i, v);
    }
    for (int i = 0; i < 9; i++) gc_write(i, r->gc[i]);
    for (int i = 0; i < 21; i++) {
        (void)inb(VGA_INSTAT_READ);
        outb(VGA_AC_INDEX, i);
        outb(VGA_AC_INDEX, r->ac[i]);
    }
    (void)inb(VGA_INSTAT_READ);
    outb(VGA_AC_INDEX, 0x20);
}

static void vga_plane2_access(void) {
    seq_write(2, 0x04);
    seq_write(4, 0x07);
    gc_write(4, 0x02);
    gc_write(5, 0x00);
    gc_write(6, 0x04);
}

static void vga_plane_restore(const struct vga_regs *r) {
    seq_write(2, r->seq[2]);
    seq_write(4, r->seq[4]);
    gc_write(4, r->gc[4]);
    gc_write(5, r->gc[5]);
    gc_write(6, r->gc[6]);
}

static void vga_enter_mode13h(void) {
    vga_read_regs(&saved_regs);
    for (int i = 0; i < TEXT_BYTES; i++) saved_text[i] = VGA_TEXT[i];
    outb(VGA_DAC_RINDEX, 0);
    for (int i = 0; i < 768; i++) saved_dac[i] = inb(VGA_DAC_DATA);
    vga_plane2_access();
    for (int i = 0; i < FONT_BYTES; i++) saved_font[i] = VGA_GRAPHICS[i];
    vga_plane_restore(&saved_regs);

    vga_write_regs(&mode13h);
    for (int i = 0; i < 320 * 200; i++) VGA_GRAPHICS[i] = 0;

    /* Load the 16-color Pepto C64 palette into VGA DAC slots 0..15 */
    chips_range_t pal = m6569_palette();
    const uint32_t *rgba = (const uint32_t *)pal.ptr;
    outb(VGA_DAC_WINDEX, 0);
    for (int i = 0; i < 16; i++) {
        uint32_t c = rgba[i];
        outb(VGA_DAC_DATA, (uint8_t)((c & 0xFF) >> 2));          /* R */
        outb(VGA_DAC_DATA, (uint8_t)(((c >> 8) & 0xFF) >> 2));   /* G */
        outb(VGA_DAC_DATA, (uint8_t)(((c >> 16) & 0xFF) >> 2));  /* B */
    }
}

static void vga_restore_text(void) {
    vga_write_regs(&saved_regs);
    vga_plane2_access();
    for (int i = 0; i < FONT_BYTES; i++) VGA_GRAPHICS[i] = saved_font[i];
    vga_plane_restore(&saved_regs);
    outb(VGA_DAC_WINDEX, 0);
    for (int i = 0; i < 768; i++) outb(VGA_DAC_DATA, saved_dac[i]);
    for (int i = 0; i < TEXT_BYTES; i++) VGA_TEXT[i] = saved_text[i];
}

/* ---- PIT 1000 Hz timer ------------------------------------------------- */
//
//static void pit_set_hz(unsigned hz) {
//    unsigned div = hz ? (1193182u / hz) : 0;
//    outb(0x43, 0x36);
//    outb(0x40, (uint8_t)(div & 0xFF));
//    outb(0x40, (uint8_t)((div >> 8) & 0xFF));
//}

/* ---- Sound Blaster 16 (22050 Hz, 8-bit unsigned stereo auto-init DMA) -- */

#define SB_BASE      0x220
#define SB_RESET     (SB_BASE + 0x6)
#define SB_READ      (SB_BASE + 0xA)
#define SB_WRITE     (SB_BASE + 0xC)
#define SB_STATUS    (SB_BASE + 0xE)
#define SB_IRQ       5
#define SB_VECTOR    (0x20 + SB_IRQ)
#define OUT_RATE     22050
#define RING_SIZE    16384
#define RING_HALF    (RING_SIZE / 2)

uint64_t c64_sb16_buf;

__asm__(
    ".text\n"
    ".globl c64_sb16_isr\n"
    "c64_sb16_isr:\n"
    "    push %rax\n"
    "    push %rcx\n"
    "    push %rdx\n"
    "    push %rdi\n"
    "    mov  $0x22E, %dx\n"
    "    in   %dx, %al\n"
    "    xor  %eax, %eax\n"
    "    out  %al, $0x0C\n"
    "    in   $0x02, %al\n"
    "    mov  %al, %cl\n"
    "    in   $0x02, %al\n"
    "    mov  %al, %ch\n"
    "    movzwl %cx, %ecx\n"
    "    xor  %edi, %edi\n"
    "    cmp  $8192, %ecx\n"
    "    jae  1f\n"
    "    mov  $8192, %edi\n"
    "1:\n"
    "    add  c64_sb16_buf(%rip), %rdi\n"
    "    mov  $8192, %ecx\n"
    "    mov  $0x80, %al\n"
    "    cld\n"
    "    rep stosb\n"
    "    mov  $0x20, %al\n"
    "    out  %al, $0x20\n"
    "    pop  %rdi\n"
    "    pop  %rdx\n"
    "    pop  %rcx\n"
    "    pop  %rax\n"
    "    iretq\n");

void c64_sb16_isr(void);

struct idt_entry {
    uint16_t off_lo;
    uint16_t selector;
    uint8_t  ist;
    uint8_t  type;
    uint16_t off_mid;
    uint32_t off_hi;
    uint32_t zero;
} __attribute__((packed));

static int              sb_ok;
static int              sb_muted;
static uint8_t         *sb_ring;
static uint32_t         sb_wr;
static struct idt_entry sb_saved_idt;
static uint8_t          sb_saved_pic;
static int              sb_irq_installed;

static int dsp_write(uint8_t v) {
    for (int i = 0; i < 100000; i++) {
        if (!(inb(SB_WRITE) & 0x80)) {
            outb(SB_WRITE, v);
            return 1;
        }
    }
    return 0;
}

static int dsp_read(void) {
    for (int i = 0; i < 100000; i++) {
        if (inb(SB_STATUS) & 0x80) return inb(SB_READ);
    }
    return -1;
}

static int dsp_reset(void) {
    outb(SB_RESET, 1);
    for (int i = 0; i < 10; i++) outb(0x80, 0);
    outb(SB_RESET, 0);
    for (int i = 0; i < 1000; i++) {
        if (dsp_read() == 0xAA) return 1;
    }
    return 0;
}

static uint32_t dma_pos(void) {
    uint64_t flags;
    uint8_t lo, hi;
    __asm__ volatile("pushfq; pop %0; cli" : "=r"(flags));
    outb(0x0C, 0);
    lo = inb(0x02);
    hi = inb(0x02);
    if (flags & 0x200) __asm__ volatile("sti");
    return (uint32_t)((hi << 8) | lo) & (RING_SIZE - 1);
}

static void idt_set(int vec, const struct idt_entry *e, struct idt_entry *old) {
    struct { uint16_t limit; uint64_t base; } __attribute__((packed)) idtr;
    uint64_t flags;
    __asm__ volatile("sidt %0" : "=m"(idtr));
    struct idt_entry *idt = (struct idt_entry *)idtr.base;
    __asm__ volatile("pushfq; pop %0; cli" : "=r"(flags));
    if (old) *old = idt[vec];
    idt[vec] = *e;
    if (flags & 0x200) __asm__ volatile("sti");
}

static void sb_init(uint8_t *dma_buf) {
    sb_ok = 0;
    sb_irq_installed = 0;
    if (!dma_buf || ((uintptr_t)dma_buf & 0xFFFF) ||
        (uintptr_t)dma_buf + RING_SIZE > 0x1000000) {
        return;
    }
    if (!dsp_reset()) return;
    dsp_write(0xE1);
    int major = dsp_read();
    (void)dsp_read();
    if (major < 4) return;

    sb_ring = dma_buf;
    c64_sb16_buf = (uint64_t)(uintptr_t)sb_ring;
    memset(sb_ring, 0x80, RING_SIZE);
    sb_wr = 1024;

    /* Install IRQ 5 ISR */
    struct idt_entry e;
    uint64_t addr = (uint64_t)(uintptr_t)c64_sb16_isr;
    uint16_t cs;
    __asm__ volatile("mov %%cs, %0" : "=r"(cs));
    e.off_lo = (uint16_t)(addr & 0xFFFF);
    e.selector = cs;
    e.ist = 0;
    e.type = 0x8E;
    e.off_mid = (uint16_t)((addr >> 16) & 0xFFFF);
    e.off_hi = (uint32_t)(addr >> 32);
    e.zero = 0;
    idt_set(SB_VECTOR, &e, &sb_saved_idt);
    sb_saved_pic = inb(0x21);
    outb(0x21, sb_saved_pic & ~(1 << SB_IRQ));
    sb_irq_installed = 1;

    /* Program ISA DMA channel 1 */
    uint32_t phys = (uint32_t)(uintptr_t)sb_ring;
    outb(0x0A, 0x05);
    outb(0x0C, 0x00);
    outb(0x0B, 0x59);
    outb(0x02, (uint8_t)(phys & 0xFF));
    outb(0x02, (uint8_t)((phys >> 8) & 0xFF));
    outb(0x83, (uint8_t)((phys >> 16) & 0xFF));
    outb(0x03, (uint8_t)((RING_SIZE - 1) & 0xFF));
    outb(0x03, (uint8_t)(((RING_SIZE - 1) >> 8) & 0xFF));
    outb(0x0A, 0x01);

    /* Start SB16 8-bit unsigned stereo auto-init playback */
    dsp_write(0x41);
    dsp_write((uint8_t)(OUT_RATE >> 8));
    dsp_write((uint8_t)(OUT_RATE & 0xFF));
    dsp_write(0xD1);
    dsp_write(0xC6);
    dsp_write(0x20);
    dsp_write((uint8_t)((RING_HALF - 1) & 0xFF));
    dsp_write((uint8_t)((RING_HALF - 1) >> 8));
    sb_ok = 1;
}

static void sb_shutdown(void) {
    if (!sb_ok) return;
    dsp_write(0xDA);
    dsp_write(0xD3);
    outb(0x0A, 0x05);
    if (sb_irq_installed) {
        outb(0x21, inb(0x21) | (1 << SB_IRQ));
        idt_set(SB_VECTOR, &sb_saved_idt, NULL);
        outb(0x21, sb_saved_pic);
        sb_irq_installed = 0;
    }
    dsp_reset();
    sb_ok = 0;
}

static void c64_audio_cb(const float *samples, int num_samples, void *user_data) {
    (void)user_data;
    if (!sb_ok || sb_muted) return;

    uint32_t play = dma_pos() & ~1u;
    uint32_t lag = (sb_wr - play) & (RING_SIZE - 1);
    if (lag > RING_HALF || lag < 128) {
        sb_wr = (play + 1024) & (RING_SIZE - 1) & ~1u;
        lag = (sb_wr - play) & (RING_SIZE - 1);
    }
    /* Avoid overflowing ahead of DMA during warp mode */
    if (lag > 4608) return;

    for (int i = 0; i < num_samples; i++) {
        float s = samples[i];
        int v = (int)(s * 127.0f) + 128;
        if (v < 0) v = 0;
        else if (v > 255) v = 255;
        sb_ring[sb_wr]     = (uint8_t)v;
        sb_ring[sb_wr + 1] = (uint8_t)v;
        sb_wr = (sb_wr + 2) & (RING_SIZE - 1);
    }
}

/* ---- Video blit (VGA Mode 13h) ----------------------------------------- */

/*
 * m6569.h framebuffer layout:
 *   stride = M6569_FRAMEBUFFER_WIDTH (504)
 *   visible area written starting at (0, 0), size 392x272
 *   active 320x200 area sits at X=32..351, Y=36..235 inside sys->fb
 */
static void blit_1to1(const c64_t *sys) {
    const uint8_t *src = sys->fb + 36 * M6569_FRAMEBUFFER_WIDTH + 32;
    volatile uint64_t *dst = (volatile uint64_t *)VGA_GRAPHICS;
    for (int y = 0; y < 200; y++) {
        const uint64_t *s64 = (const uint64_t *)src;
        for (int q = 0; q < 40; q++) {
            dst[q] = s64[q];
        }
        src += M6569_FRAMEBUFFER_WIDTH;
        dst += 40;
    }
}

/* Scaled 384x272 (active 320x200 + balanced C64 borders) -> 320x200 */
static void blit_borders(const c64_t *sys) {
    volatile uint8_t *dst = VGA_GRAPHICS;
    for (int y = 0; y < 200; y++) {
        int sy = (y * 272) / 200;
        const uint8_t *row = sys->fb + sy * M6569_FRAMEBUFFER_WIDTH;
        for (int x = 0; x < 320; x++) {
            int sx = (x * 384) / 320;
            dst[x] = row[sx];
        }
        dst += 320;
    }
}

/* ---- Keyboard & Joystick (Set-1 PS/2 scancodes) ------------------------ */

#define C64_KEY_SHIFT_CBM 0xFD

/* Unshifted and shifted ASCII maps for Set-1 scancodes.
 * Note: in chips c64.h, uppercase 'A'..'Z' = unshifted C64 keys,
 *       lowercase 'a'..'z' = shifted C64 keys! */
static const uint8_t map_unshifted[128] = {
    [0x01] = C64_KEY_STOP,
    [0x02] = '1', [0x03] = '2', [0x04] = '3', [0x05] = '4', [0x06] = '5',
    [0x07] = '6', [0x08] = '7', [0x09] = '8', [0x0A] = '9', [0x0B] = '0',
    [0x0C] = '-', [0x0D] = '=', [0x0E] = C64_KEY_DEL,
    [0x0F] = C64_KEY_CBM,
    [0x10] = 'Q', [0x11] = 'W', [0x12] = 'E', [0x13] = 'R', [0x14] = 'T',
    [0x15] = 'Y', [0x16] = 'U', [0x17] = 'I', [0x18] = 'O', [0x19] = 'P',
    [0x1A] = '@', [0x1B] = '*', [0x1C] = C64_KEY_RETURN,
    [0x1D] = C64_KEY_CTRL,
    [0x1E] = 'A', [0x1F] = 'S', [0x20] = 'D', [0x21] = 'F', [0x22] = 'G',
    [0x23] = 'H', [0x24] = 'J', [0x25] = 'K', [0x26] = 'L',
    [0x27] = ';', [0x28] = ':', [0x29] = C64_KEY_LEFT,
    [0x2B] = '~', /* British pound */
    [0x2C] = 'Z', [0x2D] = 'X', [0x2E] = 'C', [0x2F] = 'V', [0x30] = 'B',
    [0x31] = 'N', [0x32] = 'M', [0x33] = ',', [0x34] = '.', [0x35] = '/',
    [0x38] = C64_KEY_CBM,
    [0x39] = C64_KEY_SPACE,
    [0x3B] = C64_KEY_F1, [0x3C] = C64_KEY_F3,
    [0x3D] = C64_KEY_F5, [0x3E] = C64_KEY_F7,
};

static const uint8_t map_shifted[128] = {
    [0x01] = C64_KEY_RUN,
    [0x02] = '!', [0x03] = '@', [0x04] = '#', [0x05] = '$', [0x06] = '%',
    [0x07] = '^', [0x08] = '&', [0x09] = '*', [0x0A] = '(', [0x0B] = ')',
    [0x0C] = '-', [0x0D] = '+', [0x0E] = C64_KEY_INST,
    [0x0F] = C64_KEY_SHIFT_CBM,
    [0x10] = 'q', [0x11] = 'w', [0x12] = 'e', [0x13] = 'r', [0x14] = 't',
    [0x15] = 'y', [0x16] = 'u', [0x17] = 'i', [0x18] = 'o', [0x19] = 'p',
    [0x1A] = '[', [0x1B] = ']', [0x1C] = C64_KEY_RETURN,
    [0x1D] = C64_KEY_CTRL,
    [0x1E] = 'a', [0x1F] = 's', [0x20] = 'd', [0x21] = 'f', [0x22] = 'g',
    [0x23] = 'h', [0x24] = 'j', [0x25] = 'k', [0x26] = 'l',
    [0x27] = ':', [0x28] = '"', [0x29] = C64_KEY_LEFT,
    [0x2B] = '~',
    [0x2C] = 'z', [0x2D] = 'x', [0x2E] = 'c', [0x2F] = 'v', [0x30] = 'b',
    [0x31] = 'n', [0x32] = 'm', [0x33] = '<', [0x34] = '>', [0x35] = '?',
    [0x38] = C64_KEY_SHIFT_CBM,
    [0x39] = C64_KEY_SPACE,
    [0x3B] = C64_KEY_F2, [0x3C] = C64_KEY_F4,
    [0x3D] = C64_KEY_F6, [0x3E] = C64_KEY_F8,
};

/* Fix US-keyboard quote (unshifted '\'' vs shifted '"') */
static uint8_t translate_key(uint8_t sc, bool shift) {
    if (sc == 0x28) return shift ? '"' : '\'';
    if (sc >= 128) return 0;
    return shift ? map_shifted[sc] : map_unshifted[sc];
}

/* Type a string into the C64 BASIC keyboard buffer ($0277, count in $00C6).
 * Up to 10 chars at a time; longer strings are fed across frames via a small queue. */
static char type_queue[64];
static int  type_head, type_tail;

static void type_enqueue(const char *s) {
    while (*s) {
        int next = (type_tail + 1) % (int)sizeof(type_queue);
        if (next == type_head) break;
        type_queue[type_tail] = *s++;
        type_tail = next;
    }
}

static void type_pump(c64_t *sys) {
    if (type_head == type_tail) return;
    uint8_t count = sys->ram[0xC6];
    while (type_head != type_tail && count < 10) {
        sys->ram[0x0277 + count] = (uint8_t)type_queue[type_head];
        type_head = (type_head + 1) % (int)sizeof(type_queue);
        count++;
    }
    sys->ram[0xC6] = count;
}

/* Check if C64 BASIC has printed "READY." in default screen RAM ($0400..$07E7) */
static bool c64_is_ready(const c64_t *sys) {
    /* Screen codes for "READY." are 18, 5, 1, 4, 25, 46 */
    static const uint8_t ready[6] = { 18, 5, 1, 4, 25, 46 };
    for (int i = 0; i < 1000 - 6; i++) {
        if (sys->ram[0x0400 + i] == ready[0] &&
            sys->ram[0x0400 + i + 1] == ready[1] &&
            sys->ram[0x0400 + i + 2] == ready[2] &&
            sys->ram[0x0400 + i + 3] == ready[3] &&
            sys->ram[0x0400 + i + 4] == ready[4] &&
            sys->ram[0x0400 + i + 5] == ready[5]) {
            return true;
        }
    }
    return false;
}

/* ---- C64 execution step with KERNAL IEC traps -------------------------- */

static void c64_exec_frame(c64_t *sys, d64_drive_t *drv, uint32_t micro_seconds) {
    uint32_t num_ticks = clk_us_to_ticks(C64_FREQUENCY, micro_seconds);
    uint64_t pins = sys->pins;
    for (uint32_t t = 0; t < num_ticks; t++) {
        pins = _c64_tick(sys, pins);
        if ((pins & M6502_SYNC) && drv->mounted) {
            d64_try_kernal_trap(drv, sys, &pins);
        } else if (pins & M6502_SYNC) {
            /* Even with no disk, trap IEC so LOAD "$",8 returns DEVICE NOT PRESENT
               immediately instead of timing out slowly */
            d64_try_kernal_trap(drv, sys, &pins);
        }
    }
    sys->pins = pins;
    kbd_update(&sys->kbd, micro_seconds);
}

/* ---- File type detection ----------------------------------------------- */

typedef enum {
    FILE_NONE = 0,
    FILE_D64,
    FILE_PRG,
    FILE_TAP,
} c64_filetype_t;

static char to_lower(char c) {
    return (c >= 'A' && c <= 'Z') ? (char)(c + 32) : c;
}

static bool has_ext(const char *name, uint64_t len, const char *ext) {
    if (!name || len < 4) return false;
    return name[len - 4] == '.' &&
           to_lower(name[len - 3]) == ext[0] &&
           to_lower(name[len - 2]) == ext[1] &&
           to_lower(name[len - 1]) == ext[2];
}

static c64_filetype_t detect_filetype(const struct f64_c64_boot *boot) {
    if (!boot->file_data || boot->file_size == 0) return FILE_NONE;
    if (has_ext(boot->file_name, boot->file_name_len, "d64")) return FILE_D64;
    if (has_ext(boot->file_name, boot->file_name_len, "prg")) return FILE_PRG;
    if (has_ext(boot->file_name, boot->file_name_len, "tap")) return FILE_TAP;
    if (boot->file_size >= 12 &&
        boot->file_data[0] == 'C' && boot->file_data[1] == '6' &&
        boot->file_data[2] == '4' && boot->file_data[3] == '-') {
        return FILE_TAP;
    }
    if (boot->file_size >= D64_SIZE_35) return FILE_D64;
    return FILE_PRG;
}

/* ---- Main entry point -------------------------------------------------- */

static void c64_fix_keymap(c64_t *sys) {
    /* Fix '$' (c64.h accidentally overwrote Shift+4 with Shift+Pound) and add '^' and Shift+C= */
    kbd_register_key(&sys->kbd, '$', 3, 1, 1);
    kbd_register_key(&sys->kbd, '^', 6, 6, 0);
    kbd_register_key(&sys->kbd, C64_KEY_SHIFT_CBM, 5, 7, 1);
}

__attribute__((section(".entry")))
const char *f64_main(struct f64_c64_boot *boot) {
    /* Zero BSS */
    for (uint8_t *p = __bss_start; p < __bss_end; p++) *p = 0;

    if (!boot || boot->version != 1 || !boot->ksvc || !boot->work_mem) {
        return "invalid c64 boot block";
    }
    if (!boot->rom_basic || boot->rom_basic_sz != 0x2000 ||
        !boot->rom_kernal || boot->rom_kernal_sz != 0x2000 ||
        !boot->rom_char || boot->rom_char_sz != 0x1000) {
        return "missing or invalid C64 ROMs (need basic 8K, kernal 8K, chargen 4K)";
    }

    /* Place c64_t (64-byte aligned) and d64_drive_t in boot->work_mem */
    uintptr_t wm = ((uintptr_t)boot->work_mem + 63u) & ~(uintptr_t)63u;
    c64_t *sys = (c64_t *)wm;
    d64_drive_t *drv = (d64_drive_t *)((wm + sizeof(c64_t) + 63u) & ~(uintptr_t)63u);

    c64_filetype_t ftype = detect_filetype(boot);
    if (ftype == FILE_D64) {
        d64_init(drv, boot->file_data, (uint32_t)boot->file_size);
    } else {
        d64_init(drv, NULL, 0);
    }

    c64_desc_t desc;
    memset(&desc, 0, sizeof(desc));
    desc.c1530_enabled = (ftype == FILE_TAP);
    desc.c1541_enabled = false;
    desc.joystick_type = C64_JOYSTICKTYPE_NONE;
    desc.audio.callback.func = c64_audio_cb;
    desc.audio.num_samples = 128;
    desc.audio.sample_rate = OUT_RATE;
    desc.audio.volume = 1.0f;
    desc.roms.chars  = (chips_range_t){ boot->rom_char,   boot->rom_char_sz };
    desc.roms.basic  = (chips_range_t){ boot->rom_basic,  boot->rom_basic_sz };
    desc.roms.kernal = (chips_range_t){ boot->rom_kernal, boot->rom_kernal_sz };

    c64_init(sys, &desc);
    c64_fix_keymap(sys);

    if (ftype == FILE_TAP) {
        c64_insert_tape(sys, (chips_range_t){ boot->file_data, boot->file_size });
    }

    /* Start video, 1000 Hz PIT, and Sound Blaster 16 */
    vga_enter_mode13h();
//    pit_set_hz(1000);
    sb_muted = 0;
    if (!(boot->flags & C64_FLAG_QUIET)) {
        sb_init(boot->dma_buf);
    }

    struct f64_ksvc *k = boot->ksvc;
    uint8_t scan_rpos = *k->scan_wpos;
    int scan_e0 = 0, scan_e1 = 0;
    bool lshift = false, rshift = false;
    uint8_t active_key[256];
    memset(active_key, 0, sizeof(active_key));

    /* Joystick modes:
     *   0 = Numpad -> Joy2, Arrows -> Cursor keys (default)
     *   1 = Arrows & Numpad -> Joy2 (Right Ctrl / Right Alt / Numpad 0 = Fire)
     *   2 = Arrows & Numpad -> Joy1
     */
    int joy_mode = 0;
    uint8_t joy_bits = 0;
    bool show_borders = (boot->flags & C64_FLAG_BORDERS) != 0;
    bool warp_mode = false;
    bool quit = false;

    /* Pending auto-load once BASIC reaches READY. */
    bool pending_autoload = (ftype == FILE_PRG) || (ftype == FILE_TAP) ||
                            (ftype == FILE_D64 && (boot->flags & C64_FLAG_AUTORUN));
    int ready_delay = 0;
    type_head = type_tail = 0;

    uint64_t next_frame_ms = *k->ticks;
    uint32_t frame_count = 0;

    while (!quit) {
        /* 1. Drain raw PS/2 scancode ring */
        while (scan_rpos != *k->scan_wpos) {
            uint8_t sc = k->scan_ring[scan_rpos++];
            if (scan_e1) { scan_e1--; continue; }
            if (sc == 0xE0) { scan_e0 = 1; continue; }
            if (sc == 0xE1) { scan_e1 = 2; continue; }

            bool pressed = !(sc & 0x80);
            uint8_t code = sc & 0x7F;
            int e0 = scan_e0;
            scan_e0 = 0;

            if (!e0 && code == 0x2A) { lshift = pressed; continue; }
            if (!e0 && code == 0x36) { rshift = pressed; continue; }
            bool shift = lshift || rshift;

            /* Emulator hotkeys (on key press) */
            if (!e0 && pressed) {
                if (code == 0x58) { /* F12: Quit */
                    quit = true;
                    break;
                }
                if (code == 0x3F) { /* F5: Reset */
                    c64_reset(sys);
                    type_head = type_tail = 0;
                    continue;
                }
                if (code == 0x40) { /* F6: Directory */
                    if (drv->mounted) {
                        type_enqueue("LOAD \"$\",8\rLIST\r");
                    }
                    continue;
                }
                if (code == 0x41) { /* F7: Load & Run first PRG on D64 */
                    if (drv->mounted) {
                        type_enqueue("LOAD \"*\",8,1\rRUN\r");
                    }
                    continue;
                }
                if (code == 0x42) { /* F8: Cycle joystick mode */
                    joy_mode = (joy_mode + 1) % 3;
                    joy_bits = 0;
                    c64_joystick(sys, 0, 0);
                    continue;
                }
                if (code == 0x43) { /* F9: Toggle 1:1 vs borders */
                    show_borders = !show_borders;
                    continue;
                }
                if (code == 0x44) { /* F10: Mute / unmute SID */
                    sb_muted = !sb_muted;
                    if (sb_muted && sb_ok) memset(sb_ring, 0x80, RING_SIZE);
                    continue;
                }
                if (code == 0x57) { /* F11: Toggle Warp mode */
                    warp_mode = !warp_mode;
                    next_frame_ms = *k->ticks;
                    continue;
                }
            }

            /* Numpad joystick (always active on Port 2, or Port 1 in joy_mode 2) */
            if (!e0) {
                uint8_t jbit = 0;
                if (code == 0x48) jbit = C64_JOYSTICK_UP;        /* KP 8 */
                else if (code == 0x50) jbit = C64_JOYSTICK_DOWN; /* KP 2 */
                else if (code == 0x4B) jbit = C64_JOYSTICK_LEFT; /* KP 4 */
                else if (code == 0x4D) jbit = C64_JOYSTICK_RIGHT;/* KP 6 */
                else if (code == 0x52) jbit = C64_JOYSTICK_BTN;  /* KP 0 */
                if (jbit) {
                    if (pressed) joy_bits |= jbit;
                    else         joy_bits &= (uint8_t)~jbit;
                    if (joy_mode == 2) c64_joystick(sys, joy_bits, 0);
                    else               c64_joystick(sys, 0, joy_bits);
                    continue;
                }
            }

            /* Extended E0 keys (arrows, Home, PgUp=RESTORE, Right Ctrl/Alt = Fire) */
            if (e0) {
                if (code == 0x1D || code == 0x38) { /* Right Ctrl / Right Alt = Fire */
                    if (pressed) joy_bits |= C64_JOYSTICK_BTN;
                    else         joy_bits &= (uint8_t)~C64_JOYSTICK_BTN;
                    if (joy_mode == 2) c64_joystick(sys, joy_bits, 0);
                    else               c64_joystick(sys, 0, joy_bits);
                    continue;
                }
                if (joy_mode != 0) {
                    uint8_t jbit = 0;
                    if (code == 0x48) jbit = C64_JOYSTICK_UP;
                    else if (code == 0x50) jbit = C64_JOYSTICK_DOWN;
                    else if (code == 0x4B) jbit = C64_JOYSTICK_LEFT;
                    else if (code == 0x4D) jbit = C64_JOYSTICK_RIGHT;
                    if (jbit) {
                        if (pressed) joy_bits |= jbit;
                        else         joy_bits &= (uint8_t)~jbit;
                        if (joy_mode == 2) c64_joystick(sys, joy_bits, 0);
                        else               c64_joystick(sys, 0, joy_bits);
                        continue;
                    }
                }
                int slot = 128 + code;
                if (pressed) {
                    uint8_t ck = 0;
                    if (code == 0x48) ck = C64_KEY_CSRUP;
                    else if (code == 0x50) ck = C64_KEY_CSRDOWN;
                    else if (code == 0x4B) ck = C64_KEY_CSRLEFT;
                    else if (code == 0x4D) ck = C64_KEY_CSRRIGHT;
                    else if (code == 0x47) ck = shift ? C64_KEY_CLR : C64_KEY_HOME;
                    else if (code == 0x49) ck = C64_KEY_RESTORE; /* PageUp */
                    else if (code == 0x53) ck = C64_KEY_DEL;     /* Delete */
                    else if (code == 0x52) ck = C64_KEY_INST;    /* Insert */
                    else if (code == 0x1C) ck = C64_KEY_RETURN;  /* KP Enter */
                    else if (code == 0x35) ck = '/';             /* KP / */
                    if (ck) {
                        if (active_key[slot] && active_key[slot] != ck) {
                            c64_key_up(sys, active_key[slot]);
                        }
                        active_key[slot] = ck;
                        c64_key_down(sys, ck);
                    }
                } else {
                    if (active_key[slot]) {
                        c64_key_up(sys, active_key[slot]);
                        active_key[slot] = 0;
                    }
                }
                continue;
            }

            /* Regular keyboard keys */
            if (pressed) {
                uint8_t ck = translate_key(code, shift);
                if (ck) {
                    if (active_key[code] && active_key[code] != ck) {
                        c64_key_up(sys, active_key[code]);
                    }
                    active_key[code] = ck;
                    c64_key_down(sys, ck);
                }
            } else {
                if (active_key[code]) {
                    c64_key_up(sys, active_key[code]);
                    active_key[code] = 0;
                }
            }
        }
        if (quit) break;

        /* 2. Auto-load PRG / TAP / D64-RUN once BASIC finishes booting */
        if (pending_autoload && frame_count > 60) {
            if (c64_is_ready(sys)) {
                ready_delay++;
                if (ready_delay >= 5) {
                    pending_autoload = false;
                    if (ftype == FILE_PRG) {
                        c64_quickload(sys, (chips_range_t){ boot->file_data, boot->file_size });
                        c64_basic_run(sys);
                    } else if (ftype == FILE_TAP) {
                        c64_basic_load(sys);
                        c64_tape_play(sys);
                    } else if (ftype == FILE_D64) {
                        type_enqueue("LOAD \"*\",8,1\rRUN\r");
                    }
                }
            }
        }

        /* 3. Feed queued auto-typed characters into C64 keyboard buffer */
        type_pump(sys);

        /* 4. Step C64 for one 50 Hz PAL frame (20,000 us) */
        c64_exec_frame(sys, drv, 20000);
        frame_count++;

        /* 5. Blit frame to VGA Mode 13h */
        if (show_borders) blit_borders(sys);
        else              blit_1to1(sys);

        /* 6. Pace to real-time 50 Hz (20 ms/frame) unless in warp mode */
        if (!warp_mode) {
            next_frame_ms += 20;
            uint64_t now = *k->ticks;
            if (now > next_frame_ms + 100) {
                next_frame_ms = now;
            }
            while (*k->ticks < next_frame_ms) {
                f64_hlt();
            }
        }
    }

    /* Clean shutdown and restore f64OS state */
    sb_shutdown();
//    pit_set_hz(0); /* restore BIOS 18.2 Hz */
    vga_restore_text();
    /* Drain Forth ASCII keyboard ring so keys typed in C64 don't spill into Forth */
    *k->kbd_rpos = *k->kbd_wpos;

    return NULL;
}
