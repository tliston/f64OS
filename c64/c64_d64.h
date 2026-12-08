/*
 * c64_d64.h - Virtual Commodore 1541 IEC device (unit 8) backed by an
 *             in-memory .d64 disk image for floooh/chips c64.h.
 *
 * Intercepts the five C64 KERNAL V3 (901227-03) IEC serial bus entry points:
 *   $ED24  SerialListen   (LISTEN / TALK / UNLSN / UNTLK)
 *   $ED37  SerialSaListen (SECOND / TKSA / OPEN / CLOSE)
 *   $ED41  SerialSendByte (CIOUT)
 *   $EE14  SerialReceive  (ACPTR)
 *   $EEA9  SerialReady    (IEC bus ready poll)
 *
 * Supports:
 *   - LOAD "$",8  and  LOAD "$0:PATTERN",8  (authentic BASIC directory)
 *   - LOAD "NAME",8 / LOAD "*",8,1 / wildcard * and ?
 *   - SAVE "NAME",8 and SAVE "@0:NAME",8 (in-memory .d64 write + BAM/dir update)
 *   - OPEN / GET# / INPUT# / PRINT# / CLOSE for PRG, SEQ, USR, and "#" buffers
 *   - Channel 15 error/command channel: I (init), S: (scratch), R: (rename),
 *     U1 / B-R (block read), B-P (buffer pointer)
 */
#ifndef F64_C64_D64_H
#define F64_C64_D64_H

#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>
#include <string.h>

#define D64_SIZE_35        174848u
#define D64_SIZE_35_ERR    175531u
#define D64_SIZE_40        196608u
#define D64_SIZE_40_ERR    197376u

#define D64_MAX_CHANNELS   16
#define D64_DIRBUF_SIZE    8192

/* IEC status flags stored in C64 zero-page $90 (ST) */
#define IEC_ST_OK          0x00
#define IEC_ST_WRITE_TO    0x01
#define IEC_ST_READ_TO     0x02
#define IEC_ST_EOI         0x40
#define IEC_ST_NOT_PRESENT 0x80

typedef enum {
    D64_CH_CLOSED = 0,
    D64_CH_READ_FILE,
    D64_CH_WRITE_FILE,
    D64_CH_READ_DIR,
    D64_CH_DIRECT_BUF,
} d64_ch_mode_t;

typedef struct {
    d64_ch_mode_t mode;
    bool          opening;
    char          name_buf[64];
    int           name_len;

    /* Read-file chain state */
    uint8_t       cur_t, cur_s;
    uint8_t       next_t, next_s;
    int           pos;
    int           end_pos;      /* exclusive index into 256-byte sector (2..256) */
    bool          eof_sent;

    /* Write-file state */
    uint8_t       first_t, first_s;
    uint8_t       wr_t, wr_s;
    uint8_t       wr_buf[256];
    int           wr_pos;       /* next write index into wr_buf (2..256) */
    uint16_t      wr_blocks;
    uint8_t       wr_ftype;     /* 1=SEQ, 2=PRG, 3=USR */
    char          wr_name[17];
    bool          wr_replace;

    /* Direct buffer ("#") state for U1 / B-R / B-P */
    uint8_t       dir_sec[256];
    int           dir_sec_pos;
} d64_channel_t;

typedef struct {
    uint8_t      *data;
    uint32_t      size;
    int           max_tracks;
    bool          mounted;
    bool          dirty;

    /* Active IEC bus state */
    int           active_dev;   /* 0 = none, 8 = our drive */
    uint8_t       trap_dev;     /* raw LISTEN/TALK byte */
    uint8_t       trap_sa;      /* raw secondary byte (0x60/0xE0/0xF0 | ch) */

    d64_channel_t ch[D64_MAX_CHANNELS];

    /* Directory stream buffer (shared for LOAD "$",8) */
    uint8_t       dirbuf[D64_DIRBUF_SIZE];
    int           dirbuf_len;
    int           dirbuf_pos;

    /* Command / error channel 15 */
    char          cmd_buf[80];
    int           cmd_len;
    char          err_buf[64];
    int           err_len;
    int           err_pos;

    /* Last accessed PRG file for LOAD "*",8,1 behavior */
    uint8_t       last_t, last_s;
} d64_drive_t;

/* ---- D64 geometry helpers ---------------------------------------------- */

static int d64_sectors_per_track(int track) {
    if (track < 1 || track > 40) return 0;
    if (track <= 17) return 21;
    if (track <= 24) return 19;
    if (track <= 30) return 18;
    return 17;
}

static uint8_t *d64_sector_ptr(d64_drive_t *d, int track, int sector) {
    if (!d->mounted || !d->data) return NULL;
    if (track < 1 || track > d->max_tracks) return NULL;
    int spt = d64_sectors_per_track(track);
    if (sector < 0 || sector >= spt) return NULL;
    uint32_t lba = 0;
    for (int t = 1; t < track; t++) {
        lba += (uint32_t)d64_sectors_per_track(t);
    }
    lba += (uint32_t)sector;
    uint32_t off = lba * 256u;
    if (off + 256u > d->size) return NULL;
    return d->data + off;
}

/* ---- Error channel helpers --------------------------------------------- */

static void d64_append_u8_dec(char *buf, int *len, int max_len, int val) {
    if (val < 0) val = 0;
    if (val > 99) val = 99;
    if (*len + 2 < max_len) {
        buf[(*len)++] = (char)('0' + (val / 10));
        buf[(*len)++] = (char)('0' + (val % 10));
    }
}

static void d64_set_error(d64_drive_t *d, int code, const char *msg, int t, int s) {
    int n = 0;
    d64_append_u8_dec(d->err_buf, &n, sizeof(d->err_buf), code);
    if (n < (int)sizeof(d->err_buf) - 1) d->err_buf[n++] = ',';
    while (*msg && n < (int)sizeof(d->err_buf) - 10) {
        d->err_buf[n++] = *msg++;
    }
    if (n < (int)sizeof(d->err_buf) - 1) d->err_buf[n++] = ',';
    d64_append_u8_dec(d->err_buf, &n, sizeof(d->err_buf), t);
    if (n < (int)sizeof(d->err_buf) - 1) d->err_buf[n++] = ',';
    d64_append_u8_dec(d->err_buf, &n, sizeof(d->err_buf), s);
    if (n < (int)sizeof(d->err_buf) - 1) d->err_buf[n++] = '\r';
    d->err_len = n;
    d->err_pos = 0;
}

/* ---- BAM allocation helpers -------------------------------------------- */

static bool d64_bam_is_free(d64_drive_t *d, int track, int sector) {
    if (track < 1 || track > 35) return false;
    uint8_t *bam = d64_sector_ptr(d, 18, 0);
    if (!bam) return false;
    uint8_t *ent = bam + 4 * track;
    return (ent[1 + (sector >> 3)] & (1u << (sector & 7))) != 0;
}

static void d64_bam_set(d64_drive_t *d, int track, int sector, bool make_free) {
    if (track < 1 || track > 35) return;
    uint8_t *bam = d64_sector_ptr(d, 18, 0);
    if (!bam) return;
    uint8_t *ent = bam + 4 * track;
    uint8_t mask = (uint8_t)(1u << (sector & 7));
    bool was_free = (ent[1 + (sector >> 3)] & mask) != 0;
    if (make_free && !was_free) {
        ent[1 + (sector >> 3)] |= mask;
        ent[0]++;
    } else if (!make_free && was_free) {
        ent[1 + (sector >> 3)] &= (uint8_t)~mask;
        if (ent[0] > 0) ent[0]--;
    }
}

static bool d64_alloc_sector(d64_drive_t *d, int pref_track, int *out_t, int *out_s) {
    /* Search outwards from track 18 (or from pref_track if on track 18 for dir) */
    if (pref_track == 18) {
        int spt = d64_sectors_per_track(18);
        for (int s = 1; s < spt; s++) {
            if (d64_bam_is_free(d, 18, s)) {
                d64_bam_set(d, 18, s, false);
                *out_t = 18;
                *out_s = s;
                return true;
            }
        }
        return false;
    }
    for (int dist = 1; dist <= 17; dist++) {
        int tries[2] = { 18 - dist, 18 + dist };
        for (int k = 0; k < 2; k++) {
            int t = tries[k];
            if (t < 1 || t > 35 || t == 18) continue;
            int spt = d64_sectors_per_track(t);
            for (int s = 0; s < spt; s++) {
                if (d64_bam_is_free(d, t, s)) {
                    d64_bam_set(d, t, s, false);
                    *out_t = t;
                    *out_s = s;
                    return true;
                }
            }
        }
    }
    return false;
}

static void d64_free_chain(d64_drive_t *d, int t, int s) {
    int guard = 0;
    while (t != 0 && guard++ < 700) {
        uint8_t *sec = d64_sector_ptr(d, t, s);
        if (!sec) break;
        d64_bam_set(d, t, s, true);
        int nt = sec[0];
        int ns = sec[1];
        t = nt;
        s = ns;
    }
}

/* ---- Filename matching & directory helpers ----------------------------- */

static bool d64_name_match(const uint8_t *entry_name, const char *pat, int pat_len) {
    int elen = 16;
    while (elen > 0 && entry_name[elen - 1] == 0xA0) elen--;
    for (int i = 0; i < pat_len; i++) {
        uint8_t p = (uint8_t)pat[i];
        if (p == '*') return true;
        if (i >= elen) return false;
        if (p != '?' && p != entry_name[i]) return false;
    }
    return pat_len == elen;
}

static uint8_t *d64_find_entry(d64_drive_t *d, const char *pat, int pat_len,
                               int want_type, bool any_type_fallback) {
    int t = 18, s = 1, guard = 0;
    uint8_t *fallback = NULL;
    while (t != 0 && guard++ < 24) {
        uint8_t *sec = d64_sector_ptr(d, t, s);
        if (!sec) break;
        for (int i = 0; i < 8; i++) {
            uint8_t *e = sec + i * 32;
            uint8_t ftype = e[2];
            if ((ftype & 0x07) == 0) continue; /* DEL */
            if (!(ftype & 0x80)) continue;     /* unclosed/splat */
            if (d64_name_match(e + 5, pat, pat_len)) {
                if (want_type < 0 || (ftype & 0x07) == (uint8_t)want_type) {
                    return e;
                }
                if (any_type_fallback && !fallback) {
                    fallback = e;
                }
            }
        }
        t = sec[0];
        s = sec[1];
    }
    return fallback;
}

/* Build authentic 1541 BASIC directory stream for LOAD "$",8 */
static void d64_build_directory(d64_drive_t *d, const char *filter, int filter_len) {
    uint8_t *p = d->dirbuf;
    uint8_t *end = d->dirbuf + D64_DIRBUF_SIZE - 64;

    /* Load address $0401 */
    *p++ = 0x01;
    *p++ = 0x04;

    uint8_t *bam = d64_sector_ptr(d, 18, 0);

    /* Header line: 0 "DISKNAME        " ID 2A */
    *p++ = 0x01; *p++ = 0x01; /* dummy next-line pointer */
    *p++ = 0x00; *p++ = 0x00; /* line number 0 (drive 0) */
    *p++ = 0x12;              /* RVS ON */
    *p++ = '"';
    for (int i = 0; i < 16; i++) {
        uint8_t c = bam ? bam[0x90 + i] : ' ';
        *p++ = (c == 0xA0 || c == 0x00) ? ' ' : c;
    }
    *p++ = '"';
    *p++ = ' ';
    for (int i = 0; i < 5; i++) {
        uint8_t c = bam ? bam[0xA2 + i] : ' ';
        *p++ = (c == 0xA0 || c == 0x00) ? ' ' : c;
    }
    *p++ = 0x00;

    static const char *const type_names[8] = {
        "DEL", "SEQ", "PRG", "USR", "REL", "???", "???", "???"
    };

    int t = 18, s = 1, guard = 0;
    while (t != 0 && guard++ < 24 && p < end) {
        uint8_t *sec = d64_sector_ptr(d, t, s);
        if (!sec) break;
        for (int i = 0; i < 8 && p < end; i++) {
            uint8_t *e = sec + i * 32;
            uint8_t ftype = e[2];
            if (ftype == 0x00) continue;
            if (filter_len > 0 && !d64_name_match(e + 5, filter, filter_len)) {
                continue;
            }
            uint16_t blocks = (uint16_t)e[30] | ((uint16_t)e[31] << 8);
            *p++ = 0x01; *p++ = 0x01;
            *p++ = (uint8_t)(blocks & 0xFF);
            *p++ = (uint8_t)(blocks >> 8);

            int pad = (blocks < 10) ? 3 : (blocks < 100) ? 2 : (blocks < 1000) ? 1 : 0;
            while (pad-- > 0) *p++ = ' ';

            *p++ = '"';
            int nlen = 16;
            while (nlen > 0 && e[5 + nlen - 1] == 0xA0) nlen--;
            for (int k = 0; k < nlen; k++) {
                uint8_t c = e[5 + k];
                *p++ = (c == 0xA0) ? ' ' : c;
            }
            *p++ = '"';
            for (int k = nlen; k < 16; k++) *p++ = ' ';

            *p++ = (ftype & 0x80) ? ' ' : '*';
            const char *tn = type_names[ftype & 0x07];
            *p++ = (uint8_t)tn[0];
            *p++ = (uint8_t)tn[1];
            *p++ = (uint8_t)tn[2];
            *p++ = (ftype & 0x40) ? '<' : ' ';
            *p++ = 0x00;
        }
        t = sec[0];
        s = sec[1];
    }

    /* Footer: free blocks from BAM */
    uint16_t free_blks = 0;
    if (bam) {
        for (int tr = 1; tr <= 35; tr++) {
            if (tr == 18) continue;
            free_blks += bam[4 * tr];
        }
    }
    *p++ = 0x01; *p++ = 0x01;
    *p++ = (uint8_t)(free_blks & 0xFF);
    *p++ = (uint8_t)(free_blks >> 8);
    const char *footer = "BLOCKS FREE.             ";
    while (*footer) *p++ = (uint8_t)*footer++;
    *p++ = 0x00;

    /* End of BASIC program */
    *p++ = 0x00;
    *p++ = 0x00;

    d->dirbuf_len = (int)(p - d->dirbuf);
    d->dirbuf_pos = 0;
}

/* ---- Channel open / close / read / write ------------------------------- */

static void d64_open_read_chain(d64_drive_t *d, d64_channel_t *c, uint8_t t, uint8_t s) {
    uint8_t *sec = d64_sector_ptr(d, t, s);
    if (!sec) {
        c->mode = D64_CH_CLOSED;
        d64_set_error(d, 66, "ILLEGAL TRACK OR SECTOR", t, s);
        return;
    }
    c->mode = D64_CH_READ_FILE;
    c->cur_t = t;
    c->cur_s = s;
    c->next_t = sec[0];
    c->next_s = sec[1];
    c->pos = 2;
    c->end_pos = (c->next_t != 0) ? 256 : ((c->next_s >= 2) ? (c->next_s + 1) : 2);
    c->eof_sent = false;
}

static bool d64_scratch_pattern(d64_drive_t *d, const char *pat, int pat_len) {
    int t = 18, s = 1, guard = 0, count = 0;
    while (t != 0 && guard++ < 24) {
        uint8_t *sec = d64_sector_ptr(d, t, s);
        if (!sec) break;
        for (int i = 0; i < 8; i++) {
            uint8_t *e = sec + i * 32;
            uint8_t ftype = e[2];
            if ((ftype & 0x07) == 0) continue;
            if (d64_name_match(e + 5, pat, pat_len)) {
                d64_free_chain(d, e[3], e[4]);
                e[2] = 0x00;
                d->dirty = true;
                count++;
            }
        }
        t = sec[0];
        s = sec[1];
    }
    d64_set_error(d, 1, "FILES SCRATCHED", count, 0);
    return count > 0;
}

static void d64_finish_write(d64_drive_t *d, d64_channel_t *c) {
    if (c->mode != D64_CH_WRITE_FILE) return;
    /* Flush final sector */
    uint8_t *sec = d64_sector_ptr(d, c->wr_t, c->wr_s);
    if (sec) {
        c->wr_buf[0] = 0;
        c->wr_buf[1] = (uint8_t)((c->wr_pos > 2) ? (c->wr_pos - 1) : 1);
        memcpy(sec, c->wr_buf, 256);
    }

    /* If replace (@), scratch old entries with exact name */
    int nlen = (int)strlen(c->wr_name);
    if (c->wr_replace) {
        d64_scratch_pattern(d, c->wr_name, nlen);
    }

    /* Find free directory slot on track 18 */
    int t = 18, s = 1, guard = 0;
    uint8_t *slot = NULL;
    uint8_t *last_dir = NULL;
    while (t != 0 && guard++ < 24) {
        uint8_t *dsec = d64_sector_ptr(d, t, s);
        if (!dsec) break;
        last_dir = dsec;
        for (int i = 0; i < 8; i++) {
            uint8_t *e = dsec + i * 32;
            if (e[2] == 0x00) {
                slot = e;
                break;
            }
        }
        if (slot) break;
        t = dsec[0];
        s = dsec[1];
    }
    if (!slot && last_dir) {
        int nt, ns;
        if (d64_alloc_sector(d, 18, &nt, &ns)) {
            uint8_t *nsec = d64_sector_ptr(d, nt, ns);
            if (nsec) {
                memset(nsec, 0, 256);
                nsec[0] = 0;
                nsec[1] = 0xFF;
                last_dir[0] = (uint8_t)nt;
                last_dir[1] = (uint8_t)ns;
                slot = nsec;
            }
        }
    }
    if (slot) {
        memset(slot + 2, 0, 30);
        slot[2] = (uint8_t)(0x80 | (c->wr_ftype & 0x07));
        slot[3] = c->first_t;
        slot[4] = c->first_s;
        for (int i = 0; i < 16; i++) {
            slot[5 + i] = (i < nlen) ? (uint8_t)c->wr_name[i] : 0xA0;
        }
        slot[30] = (uint8_t)(c->wr_blocks & 0xFF);
        slot[31] = (uint8_t)(c->wr_blocks >> 8);
        d->dirty = true;
        d64_set_error(d, 0, " OK", 0, 0);
    } else {
        d64_set_error(d, 72, "DISK FULL", 0, 0);
    }
    c->mode = D64_CH_CLOSED;
}

static int d64_parse_int(const char **pp) {
    const char *p = *pp;
    while (*p == ' ' || *p == ',' || *p == ':') p++;
    int v = 0;
    while (*p >= '0' && *p <= '9') {
        v = v * 10 + (*p - '0');
        p++;
    }
    *pp = p;
    return v;
}

static void d64_exec_command(d64_drive_t *d) {
    while (d->cmd_len > 0 && (d->cmd_buf[d->cmd_len - 1] == '\r' ||
                              d->cmd_buf[d->cmd_len - 1] == '\n')) {
        d->cmd_len--;
    }
    d->cmd_buf[d->cmd_len] = '\0';
    if (d->cmd_len == 0) return;

    char c0 = d->cmd_buf[0];
    if (c0 == 'I' || c0 == 'i') {
        d64_set_error(d, 0, " OK", 0, 0);
    } else if ((c0 == 'S' || c0 == 's') && d->cmd_len >= 2) {
        const char *p = d->cmd_buf + 1;
        while (*p && *p != ':') p++;
        if (*p == ':') p++;
        if (p[0] == '0' && p[1] == ':') p += 2;
        d64_scratch_pattern(d, p, (int)strlen(p));
    } else if ((c0 == 'R' || c0 == 'r') && d->cmd_len >= 3) {
        /* R:NEW=OLD */
        const char *p = d->cmd_buf + 1;
        while (*p && *p != ':') p++;
        if (*p == ':') p++;
        if (p[0] == '0' && p[1] == ':') p += 2;
        const char *eq = p;
        while (*eq && *eq != '=') eq++;
        if (*eq == '=') {
            int new_len = (int)(eq - p);
            const char *old_name = eq + 1;
            if (old_name[0] == '0' && old_name[1] == ':') old_name += 2;
            uint8_t *e = d64_find_entry(d, old_name, (int)strlen(old_name), -1, true);
            if (e) {
                for (int i = 0; i < 16; i++) {
                    e[5 + i] = (i < new_len) ? (uint8_t)p[i] : 0xA0;
                }
                d->dirty = true;
                d64_set_error(d, 0, " OK", 0, 0);
            } else {
                d64_set_error(d, 62, "FILE NOT FOUND", 0, 0);
            }
        }
    } else if (((c0 == 'U' || c0 == 'u') && d->cmd_buf[1] == '1') ||
               ((c0 == 'B' || c0 == 'b') && d->cmd_buf[1] == '-' &&
                (d->cmd_buf[2] == 'R' || d->cmd_buf[2] == 'r'))) {
        /* U1 ch drv track sector  /  B-R ch drv track sector */
        const char *p = d->cmd_buf + ((c0 == 'U' || c0 == 'u') ? 2 : 3);
        if (*p == ':') p++;
        int ch = d64_parse_int(&p);
        (void)d64_parse_int(&p); /* drive */
        int tr = d64_parse_int(&p);
        int sc = d64_parse_int(&p);
        uint8_t *sec = d64_sector_ptr(d, tr, sc);
        if (ch >= 2 && ch < 15 && sec) {
            memcpy(d->ch[ch].dir_sec, sec, 256);
            d->ch[ch].dir_sec_pos = 0;
            d->ch[ch].mode = D64_CH_DIRECT_BUF;
            d64_set_error(d, 0, " OK", 0, 0);
        } else {
            d64_set_error(d, 66, "ILLEGAL TRACK OR SECTOR", tr, sc);
        }
    } else if ((c0 == 'B' || c0 == 'b') && d->cmd_buf[1] == '-' &&
               (d->cmd_buf[2] == 'P' || d->cmd_buf[2] == 'p')) {
        const char *p = d->cmd_buf + 3;
        if (*p == ':') p++;
        int ch = d64_parse_int(&p);
        int bp = d64_parse_int(&p);
        if (ch >= 2 && ch < 15) {
            d->ch[ch].dir_sec_pos = bp & 0xFF;
            d64_set_error(d, 0, " OK", 0, 0);
        }
    } else {
        d64_set_error(d, 0, " OK", 0, 0);
    }
    d->cmd_len = 0;
}

static void d64_open_channel(d64_drive_t *d, int ch_idx) {
    d64_channel_t *c = &d->ch[ch_idx];
    c->opening = false;
    c->name_buf[c->name_len] = '\0';

    if (ch_idx == 15) {
        if (c->name_len > 0) {
            int n = c->name_len < (int)sizeof(d->cmd_buf) - 1
                        ? c->name_len : (int)sizeof(d->cmd_buf) - 1;
            memcpy(d->cmd_buf, c->name_buf, (size_t)n);
            d->cmd_len = n;
            d64_exec_command(d);
        }
        return;
    }

    if (!d->mounted) {
        c->mode = D64_CH_CLOSED;
        d64_set_error(d, 74, "DRIVE NOT READY", 0, 0);
        return;
    }

    const char *p = c->name_buf;
    int len = c->name_len;

    /* Directory request: "$" or "$0:..." or "$:..." */
    if (len > 0 && p[0] == '$') {
        const char *flt = p + 1;
        int flen = len - 1;
        if (flen >= 2 && (flt[0] == '0' || flt[0] == '1') && flt[1] == ':') {
            flt += 2; flen -= 2;
        } else if (flen >= 1 && flt[0] == ':') {
            flt += 1; flen -= 1;
        } else if (flen == 1 && (flt[0] == '0' || flt[0] == '1')) {
            flt += 1; flen -= 1;
        }
        d64_build_directory(d, flt, flen);
        c->mode = D64_CH_READ_DIR;
        d64_set_error(d, 0, " OK", 0, 0);
        return;
    }

    /* Direct buffer channel: "#" */
    if (len > 0 && p[0] == '#') {
        memset(c->dir_sec, 0, 256);
        c->dir_sec_pos = 0;
        c->mode = D64_CH_DIRECT_BUF;
        d64_set_error(d, 0, " OK", 0, 0);
        return;
    }

    /* Parse optional '@' replace and '0:' drive prefix */
    bool replace = false;
    if (len > 0 && p[0] == '@') {
        replace = true;
        p++; len--;
    }
    if (len >= 2 && (p[0] == '0' || p[0] == '1') && p[1] == ':') {
        p += 2; len -= 2;
    } else if (len >= 1 && p[0] == ':') {
        p += 1; len -= 1;
    }

    /* Split filename from optional ,TYPE,MODE suffixes */
    int name_len = 0;
    while (name_len < len && p[name_len] != ',') name_len++;

    bool write_mode = (ch_idx == 1);
    int ftype = (ch_idx == 0 || ch_idx == 1) ? 2 : -1; /* 2=PRG default for LOAD/SAVE */
    int rest = name_len;
    while (rest < len) {
        if (p[rest] == ',') rest++;
        if (rest >= len) break;
        char opt = p[rest];
        if (opt == 'P' || opt == 'p') ftype = 2;
        else if (opt == 'S' || opt == 's') ftype = 1;
        else if (opt == 'U' || opt == 'u') ftype = 3;
        else if (opt == 'R' || opt == 'r') write_mode = false;
        else if (opt == 'W' || opt == 'w') write_mode = true;
        while (rest < len && p[rest] != ',') rest++;
    }

    if (write_mode) {
        int cp = name_len > 16 ? 16 : name_len;
        memcpy(c->wr_name, p, (size_t)cp);
        c->wr_name[cp] = '\0';
        if (!replace && d64_find_entry(d, c->wr_name, cp, -1, true) != NULL) {
            c->mode = D64_CH_CLOSED;
            d64_set_error(d, 63, "FILE EXISTS", 0, 0);
            return;
        }
        int ft, fs;
        if (!d64_alloc_sector(d, 17, &ft, &fs)) {
            c->mode = D64_CH_CLOSED;
            d64_set_error(d, 72, "DISK FULL", 0, 0);
            return;
        }
        c->mode = D64_CH_WRITE_FILE;
        c->first_t = (uint8_t)ft;
        c->first_s = (uint8_t)fs;
        c->wr_t = (uint8_t)ft;
        c->wr_s = (uint8_t)fs;
        memset(c->wr_buf, 0, 256);
        c->wr_pos = 2;
        c->wr_blocks = 1;
        c->wr_ftype = (uint8_t)((ftype > 0) ? ftype : 2);
        c->wr_replace = replace;
        d64_set_error(d, 0, " OK", 0, 0);
        return;
    }

    /* Read mode */
    if (name_len == 0 || (name_len == 1 && p[0] == '*')) {
        /* LOAD "*",8,1 -> first closed PRG (or any file) on disk */
        uint8_t *e = d64_find_entry(d, "*", 1, 2, true);
        if (!e) {
            c->mode = D64_CH_CLOSED;
            d64_set_error(d, 62, "FILE NOT FOUND", 0, 0);
            return;
        }
        d->last_t = e[3];
        d->last_s = e[4];
        d64_open_read_chain(d, c, e[3], e[4]);
        d64_set_error(d, 0, " OK", 0, 0);
        return;
    }

    uint8_t *e = d64_find_entry(d, p, name_len, ftype, true);
    if (!e) {
        c->mode = D64_CH_CLOSED;
        d64_set_error(d, 62, "FILE NOT FOUND", 0, 0);
        return;
    }
    d->last_t = e[3];
    d->last_s = e[4];
    d64_open_read_chain(d, c, e[3], e[4]);
    d64_set_error(d, 0, " OK", 0, 0);
}

static uint8_t d64_read_byte(d64_drive_t *d, int ch_idx, uint8_t *out_st) {
    *out_st = IEC_ST_OK;

    if (ch_idx == 15) {
        if (d->err_pos >= d->err_len) {
            d64_set_error(d, 0, " OK", 0, 0);
        }
        uint8_t b = (uint8_t)d->err_buf[d->err_pos++];
        if (d->err_pos >= d->err_len) {
            *out_st = IEC_ST_EOI;
        }
        return b;
    }

    d64_channel_t *c = &d->ch[ch_idx];
    if (c->mode == D64_CH_READ_DIR) {
        if (d->dirbuf_pos >= d->dirbuf_len) {
            *out_st = IEC_ST_EOI | IEC_ST_READ_TO;
            return 0xC7;
        }
        uint8_t b = d->dirbuf[d->dirbuf_pos++];
        if (d->dirbuf_pos >= d->dirbuf_len) {
            *out_st = IEC_ST_EOI;
        }
        return b;
    }

    if (c->mode == D64_CH_DIRECT_BUF) {
        uint8_t b = c->dir_sec[c->dir_sec_pos & 0xFF];
        c->dir_sec_pos = (c->dir_sec_pos + 1) & 0xFF;
        if (c->dir_sec_pos == 0) *out_st = IEC_ST_EOI;
        return b;
    }

    if (c->mode != D64_CH_READ_FILE || c->eof_sent) {
        *out_st = IEC_ST_EOI | IEC_ST_READ_TO;
        return 0xC7;
    }

    uint8_t *sec = d64_sector_ptr(d, c->cur_t, c->cur_s);
    if (!sec || c->pos >= c->end_pos) {
        c->eof_sent = true;
        *out_st = IEC_ST_EOI | IEC_ST_READ_TO;
        return 0xC7;
    }

    uint8_t b = sec[c->pos++];
    if (c->pos >= c->end_pos) {
        if (c->next_t == 0) {
            c->eof_sent = true;
            *out_st = IEC_ST_EOI;
        } else {
            uint8_t *nsec = d64_sector_ptr(d, c->next_t, c->next_s);
            if (!nsec) {
                c->eof_sent = true;
                *out_st = IEC_ST_EOI;
            } else {
                c->cur_t = c->next_t;
                c->cur_s = c->next_s;
                c->next_t = nsec[0];
                c->next_s = nsec[1];
                c->pos = 2;
                c->end_pos = (c->next_t != 0) ? 256
                           : ((c->next_s >= 2) ? (c->next_s + 1) : 2);
                if (c->pos >= c->end_pos && c->next_t == 0) {
                    c->eof_sent = true;
                    *out_st = IEC_ST_EOI;
                }
            }
        }
    }
    return b;
}

static void d64_write_byte(d64_drive_t *d, int ch_idx, uint8_t b, uint8_t *out_st) {
    *out_st = IEC_ST_OK;
    d64_channel_t *c = &d->ch[ch_idx];

    if (c->opening) {
        if (c->name_len < (int)sizeof(c->name_buf) - 1) {
            c->name_buf[c->name_len++] = (char)b;
        }
        return;
    }

    if (ch_idx == 15) {
        if (d->cmd_len < (int)sizeof(d->cmd_buf) - 1) {
            d->cmd_buf[d->cmd_len++] = (char)b;
        }
        return;
    }

    if (c->mode == D64_CH_DIRECT_BUF) {
        c->dir_sec[c->dir_sec_pos & 0xFF] = b;
        c->dir_sec_pos = (c->dir_sec_pos + 1) & 0xFF;
        return;
    }

    if (c->mode != D64_CH_WRITE_FILE) {
        *out_st = IEC_ST_WRITE_TO;
        return;
    }

    if (c->wr_pos >= 256) {
        int nt, ns;
        if (!d64_alloc_sector(d, c->wr_t, &nt, &ns)) {
            d64_set_error(d, 72, "DISK FULL", 0, 0);
            *out_st = IEC_ST_WRITE_TO;
            return;
        }
        c->wr_buf[0] = (uint8_t)nt;
        c->wr_buf[1] = (uint8_t)ns;
        uint8_t *sec = d64_sector_ptr(d, c->wr_t, c->wr_s);
        if (sec) memcpy(sec, c->wr_buf, 256);
        c->wr_t = (uint8_t)nt;
        c->wr_s = (uint8_t)ns;
        memset(c->wr_buf, 0, 256);
        c->wr_pos = 2;
        c->wr_blocks++;
    }
    c->wr_buf[c->wr_pos++] = b;
}

/* ---- Public API & KERNAL V3 Trap Handler ------------------------------- */

static void d64_init(d64_drive_t *d, uint8_t *img, uint32_t size) {
    memset(d, 0, sizeof(*d));
    if (img && size >= D64_SIZE_35) {
        d->data = img;
        d->size = size;
        d->max_tracks = (size >= D64_SIZE_40) ? 40 : 35;
        d->mounted = true;
        d64_set_error(d, 73, "CBM DOS V2.6 1541", 0, 0);
    } else {
        d->mounted = false;
        d64_set_error(d, 74, "DRIVE NOT READY", 0, 0);
    }
}

/*
 * Check and handle C64 KERNAL V3 IEC serial traps on M6502_SYNC cycles.
 * Returns true if the trap fired and redirected PC to $EDAB (CLI; RTS).
 */
static inline bool d64_try_kernal_trap(d64_drive_t *d, c64_t *sys, uint64_t *pins_ptr) {
    uint64_t pins = *pins_ptr;
    if ((pins & (M6502_SYNC | M6502_RDY)) != M6502_SYNC) return false;
    if (!(sys->cpu_port & C64_CPUPORT_HIRAM)) return false;

    uint16_t pc = M6502_GET_ADDR(pins);
    if (pc < 0xED24 || pc > 0xEEA9) return false;
    if (pc != 0xED24 && pc != 0xED37 && pc != 0xED41 &&
        pc != 0xEE14 && pc != 0xEEA9) {
        return false;
    }

    if (pc == 0xED24 || pc == 0xED37) {
        /* SerialListen / SerialSaListen: command byte is in $95 (BSOUR) */
        uint8_t cmd = sys->ram[0x95];
        if ((cmd & 0xF0) == 0x20 || (cmd & 0xF0) == 0x40) {
            if (cmd != 0x3F && cmd != 0x5F) {
                d->active_dev = cmd & 0x1F;
                d->trap_dev = cmd;
                d->trap_sa = 0;
            }
        }

        if (cmd == 0x3F) { /* UNLSN */
            if (d->active_dev == 8) {
                int sa = d->trap_sa & 0x0F;
                if (d->ch[sa].opening) {
                    d64_open_channel(d, sa);
                } else if (sa == 15 && d->cmd_len > 0) {
                    d64_exec_command(d);
                }
            }
            d->active_dev = 0;
        } else if (cmd == 0x5F) { /* UNTLK */
            d->active_dev = 0;
        } else if ((cmd & 0xF0) == 0xF0) { /* OPEN */
            d->trap_sa = cmd;
            if (d->active_dev == 8) {
                int sa = cmd & 0x0F;
                d->ch[sa].opening = true;
                d->ch[sa].name_len = 0;
            }
        } else if ((cmd & 0xF0) == 0xE0) { /* CLOSE */
            d->trap_sa = cmd;
            if (d->active_dev == 8) {
                int sa = cmd & 0x0F;
                if (d->ch[sa].mode == D64_CH_WRITE_FILE) {
                    d64_finish_write(d, &d->ch[sa]);
                } else {
                    d->ch[sa].mode = D64_CH_CLOSED;
                }
                d->ch[sa].opening = false;
            }
        } else if ((cmd & 0xF0) == 0x60) { /* SECOND / TKSA */
            d->trap_sa = cmd;
        }

        /* Only device 8 (when mounted) is present */
        if (d->active_dev != 0 && (d->active_dev != 8 || !d->mounted)) {
            sys->ram[0x90] |= IEC_ST_NOT_PRESENT;
        }
        sys->cpu.P &= (uint8_t)~(M6502_CF | M6502_IF);
    } else if (pc == 0xED41) {
        /* SerialSendByte (CIOUT): byte is in $95 (BSOUR) */
        if (d->active_dev != 8 || !d->mounted) {
            sys->ram[0x90] |= IEC_ST_NOT_PRESENT;
        } else {
            uint8_t st = IEC_ST_OK;
            int sa = d->trap_sa & 0x0F;
            d64_write_byte(d, sa, sys->ram[0x95], &st);
            sys->ram[0x90] |= st;
        }
        sys->cpu.P &= (uint8_t)~(M6502_CF | M6502_IF);
    } else if (pc == 0xEE14) {
        /* SerialReceiveByte (ACPTR): returns byte in A and $A4 */
        uint8_t data = 0xC7;
        uint8_t st = IEC_ST_NOT_PRESENT;
        if (d->active_dev == 8 && d->mounted) {
            int sa = d->trap_sa & 0x0F;
            data = d64_read_byte(d, sa, &st);
        }
        sys->ram[0xA4] = data;
        sys->ram[0x90] |= st;
        sys->cpu.A = data;
        sys->cpu.P &= (uint8_t)~(M6502_NF | M6502_ZF | M6502_CF | M6502_IF);
        if (data == 0) sys->cpu.P |= M6502_ZF;
        if (data & 0x80) sys->cpu.P |= M6502_NF;
    } else if (pc == 0xEEA9) {
        /* SerialReady */
        sys->cpu.A = 1;
        sys->cpu.P &= (uint8_t)~(M6502_NF | M6502_ZF | M6502_IF);
    }

    /* Redirect directly to $EDAB (CLI; RTS in C64 KERNAL V3) */
    sys->cpu.PC = 0xEDAB;
    M6502_SET_ADDR(pins, 0xEDAB);
    M6502_SET_DATA(pins, 0x58); /* CLI */
    *pins_ptr = pins;
    return true;
}

#endif /* F64_C64_D64_H */
