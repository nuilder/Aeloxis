/* aeloxis-ide - Aeloxis IDE for Linux (terminal, one ELF, no libraries besides libc)
 *
 *   - written in C; the compiler core is the assembly core (aeloxis_core.o) linked straight in: no aeloxisc process for the translate step
 *   - the same checker / colouring / hint code as the Windows IDE (c/ide/ headers)
 *   - fasmg (next to the IDE) assembles the result:  elf exe bin efi .o dll, x86-64 / x86-32 / ARM64
 *
 *   build: sh c/linux/build.sh        run: aeloxis-ide [file.axis]        keys: F1 inside the IDE
 */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <termios.h>
#include <signal.h>
#include <poll.h>
#include <fcntl.h>
#include <errno.h>
#include <limits.h>
#include <time.h>
#include <dirent.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#include <sys/stat.h>
#include "../../include/aeloxis_core.h"
#include "../ide/axsema.h"
#include "../ide/axhints.h"
#include "../ide/axasm.h"
#include "../ide/axcolor.h"

/* ------------------------------------------------------------------ text buffer (one flat UTF-8 array) */
static char *B; static size_t N, CAP;                    /* text ; B[N] is always 0 */
static size_t CUR, ANCH; static int HASSEL, WANT;        /* caret, selection anchor, wanted display column */
static int MODIFIED; static char FNAME[PATH_MAX];
static size_t *LS; static int NL, LSDIRTY = 1;            /* line starts */
static unsigned char *CLS; static size_t CLSCAP; static int CLSDIRTY = 1;

static void ensure(size_t need) {
    if (need + 1 > CAP) { CAP = (need + 1) * 2 + 4096; B = realloc(B, CAP); if (!B) { fputs("out of memory\n", stderr); _exit(1); } }
    B[N] = 0;
}
static void touch(void) { LSDIRTY = 1; CLSDIRTY = 1; MODIFIED = 1; }

static void build_ls(void) {
    size_t i; int k = 1;
    if (!LSDIRTY) return;
    for (i = 0; i < N; i++) if (B[i] == '\n') k++;
    LS = realloc(LS, sizeof(size_t) * (size_t)(k + 1)); NL = 0; LS[NL++] = 0;
    for (i = 0; i < N; i++) if (B[i] == '\n') LS[NL++] = i + 1;
    LSDIRTY = 0;
}
static int line_of(size_t off) {                           /* 0-based line of byte offset */
    int lo = 0, hi; build_ls(); hi = NL - 1;
    while (lo < hi) { int m = (lo + hi + 1) / 2; if (LS[m] <= off) lo = m; else hi = m - 1; }
    return lo;
}
static size_t line_end(int l) { build_ls(); return (l + 1 < NL) ? LS[l + 1] - 1 : N; }   /* offset of the '\n' (or N) */

/* UTF-8 */
static int u8dec(const char *p, size_t avail, unsigned *cp) {
    unsigned char c = (unsigned char)p[0];
    if (c < 0x80) { *cp = c; return 1; }
    if (c >= 0xC2 && c < 0xE0 && avail >= 2 && (p[1] & 0xC0) == 0x80) { *cp = ((c & 0x1Fu) << 6) | (p[1] & 0x3Fu); return 2; }
    if (c >= 0xE0 && c < 0xF0 && avail >= 3 && (p[1] & 0xC0) == 0x80 && (p[2] & 0xC0) == 0x80) { *cp = ((c & 0x0Fu) << 12) | ((p[1] & 0x3Fu) << 6) | (p[2] & 0x3Fu); return 3; }
    if (c >= 0xF0 && c < 0xF5 && avail >= 4 && (p[1] & 0xC0) == 0x80 && (p[2] & 0xC0) == 0x80 && (p[3] & 0xC0) == 0x80) { *cp = ((c & 7u) << 18) | ((p[1] & 0x3Fu) << 12) | ((p[2] & 0x3Fu) << 6) | (p[3] & 0x3Fu); return 4; }
    *cp = 0xFFFD; return 1;
}
static int u8enc(unsigned cp, char *o) {
    if (cp < 0x80) { o[0] = (char)cp; return 1; }
    if (cp < 0x800) { o[0] = (char)(0xC0 | (cp >> 6)); o[1] = (char)(0x80 | (cp & 63)); return 2; }
    if (cp < 0x10000) { o[0] = (char)(0xE0 | (cp >> 12)); o[1] = (char)(0x80 | ((cp >> 6) & 63)); o[2] = (char)(0x80 | (cp & 63)); return 3; }
    o[0] = (char)(0xF0 | (cp >> 18)); o[1] = (char)(0x80 | ((cp >> 12) & 63)); o[2] = (char)(0x80 | ((cp >> 6) & 63)); o[3] = (char)(0x80 | (cp & 63)); return 4;
}
static int cpwidth(unsigned c) {
    if (c == 0x0E31 || (c >= 0x0E34 && c <= 0x0E3A) || (c >= 0x0E47 && c <= 0x0E4E)) return 0;   /* Thai combining marks */
    if (c >= 0x0300 && c <= 0x036F) return 0;
    if (c == 0x200B || c == 0x200D || (c >= 0xFE00 && c <= 0xFE0F)) return 0;
    if ((c >= 0x1100 && c <= 0x115F) || (c >= 0x2E80 && c <= 0xA4CF) || (c >= 0xAC00 && c <= 0xD7A3) || (c >= 0xF900 && c <= 0xFAFF) ||
        (c >= 0xFE30 && c <= 0xFE6F) || (c >= 0xFF00 && c <= 0xFF60) || (c >= 0xFFE0 && c <= 0xFFE6) || (c >= 0x1F300 && c <= 0x1FAFF) || (c >= 0x20000 && c <= 0x3FFFD)) return 2;
    return 1;
}
static size_t u8next(size_t o) { unsigned cp; if (o >= N) return N; return o + (size_t)u8dec(B + o, N - o, &cp); }
static size_t u8prev(size_t o) { if (o == 0) return 0; o--; while (o > 0 && ((unsigned char)B[o] & 0xC0) == 0x80) o--; return o; }

/* display column of offset `off` inside its line (tab = to next multiple of 4) */
static int dispcol(int l, size_t off) {
    size_t i; int col = 0; build_ls();
    for (i = LS[l]; i < off && i < N;) {
        unsigned cp; int n = u8dec(B + i, N - i, &cp);
        if (cp == '\t') col = (col / 4 + 1) * 4; else col += cpwidth(cp);
        i += (size_t)n;
    }
    return col;
}
static size_t off_at_col(int l, int want) {                  /* offset in line l whose column is as close as possible to `want` (not past it) */
    size_t i = LS[l], e = line_end(l); int col = 0;
    while (i < e) {
        unsigned cp; int n = u8dec(B + i, N - i, &cp), w = (cp == '\t') ? ((col / 4 + 1) * 4 - col) : cpwidth(cp);
        if (col + w > want) break;
        col += w; i += (size_t)n;
        if (col == want) { while (i < e && (n = u8dec(B + i, N - i, &cp)) && cpwidth(cp) == 0) i += (size_t)n; break; }
    }
    return i;
}

/* ------------------------------------------------------------------ undo / redo (snapshots: files are small) */
typedef struct { char *d; size_t n, cur; } Snap;
static Snap UND[200], RED[200]; static int NU, NR; static int LASTKIND; static size_t LASTEND;
static void snap_free(Snap *s) { free(s->d); s->d = 0; }
static void snap_take(Snap *s) { s->d = malloc(N + 1); memcpy(s->d, B, N); s->n = N; s->cur = CUR; }
static void undo_save(int kind) {
    if (kind == 1 && LASTKIND == 1 && CUR == LASTEND && NU > 0) return;       /* typing: one undo step per run of characters */
    if (NU == 200) { snap_free(&UND[0]); memmove(UND, UND + 1, sizeof(Snap) * 199); NU--; }
    snap_take(&UND[NU++]);
    while (NR) snap_free(&RED[--NR]);
    LASTKIND = kind;
}
static void restore(Snap *s) { ensure(s->n); memcpy(B, s->d, s->n); N = s->n; B[N] = 0; CUR = s->cur > N ? N : s->cur; HASSEL = 0; touch(); LASTKIND = 0; }
static void do_undo(void) { if (!NU) return; snap_take(&RED[NR++]); NU--; restore(&UND[NU]); snap_free(&UND[NU]); }
static void do_redo(void) { if (!NR) return; snap_take(&UND[NU++]); NR--; restore(&RED[NR]); snap_free(&RED[NR]); }

/* ------------------------------------------------------------------ edits */
static void replace_range(size_t a, size_t b, const char *s, size_t sl) {
    ensure(N - (b - a) + sl);
    memmove(B + a + sl, B + b, N - b + 1);
    if (sl) memcpy(B + a, s, sl);
    N = N - (b - a) + sl; B[N] = 0; touch();
}
static void sel_range(size_t *a, size_t *b) { if (ANCH < CUR) { *a = ANCH; *b = CUR; } else { *a = CUR; *b = ANCH; } }
static int delete_sel(void) {
    size_t a, b; if (!HASSEL) return 0; sel_range(&a, &b); HASSEL = 0;
    if (a == b) return 0;
    replace_range(a, b, "", 0); CUR = a; return 1;
}
static void insert_text(const char *s, size_t l, int kind) {
    if (HASSEL) { size_t a, b; sel_range(&a, &b); if (b > a) { undo_save(2); delete_sel(); kind = 2; } else HASSEL = 0; }
    undo_save(kind);
    replace_range(CUR, CUR, s, l); CUR += l; LASTEND = CUR; WANT = -1;
}
static int line_indent(int l) { size_t i = LS[l]; int k = 0; while (i < N && B[i] == ' ') { i++; k++; } return k; }

static void edit_enter(void) {
    int l, ind; size_t i, e; char tmp[512]; size_t t = 0; int open, close;
    if (HASSEL) { undo_save(2); delete_sel(); } else undo_save(2);
    l = line_of(CUR); ind = line_indent(l);
    if ((size_t)ind > CUR - LS[l]) ind = (int)(CUR - LS[l]);
    i = CUR; while (i > LS[l] && B[i - 1] == ' ') i--;
    open = (i > LS[l] && B[i - 1] == '{');
    e = CUR; while (e < N && B[e] == ' ') e++;
    close = (e < N && B[e] == '}');
    tmp[t++] = '\n'; { int k, n2 = ind + (open ? 4 : 0); if (n2 > 400) n2 = 400; for (k = 0; k < n2; k++) tmp[t++] = ' '; }
    if (open && close) { int k; size_t keep = t; tmp[t++] = '\n'; for (k = 0; k < ind; k++) tmp[t++] = ' '; replace_range(CUR, e, tmp, t); CUR += keep; }
    else { replace_range(CUR, CUR, tmp, t); CUR += t; }
    LASTKIND = 0; WANT = -1; HASSEL = 0;
}
static void edit_backspace(void) {
    if (HASSEL) { undo_save(2); delete_sel(); WANT = -1; return; }
    if (CUR == 0) return;
    undo_save(2);
    { int l = line_of(CUR); size_t p = u8prev(CUR);
      size_t s = CUR; if (B[CUR - 1] == ' ' && CUR - LS[l] >= 4) { size_t k = LS[l]; int allsp = 1; for (; k < CUR; k++) if (B[k] != ' ') { allsp = 0; break; } if (allsp && (CUR - LS[l]) % 4 == 0) p = CUR - 4; }
      (void)s; replace_range(p, CUR, "", 0); CUR = p; }
    WANT = -1;
}
static void edit_delete(void) {
    if (HASSEL) { undo_save(2); delete_sel(); WANT = -1; return; }
    if (CUR >= N) return;
    undo_save(2); replace_range(CUR, u8next(CUR), "", 0); WANT = -1;
}

/* ------------------------------------------------------------------ terminal */
static struct termios TIO0; static int RAW, WIN_W = 80, WIN_H = 24; static volatile sig_atomic_t RESIZED;
static void term_write(const char *s, size_t n) { while (n) { ssize_t w = write(1, s, n); if (w < 0) { if (errno == EINTR) continue; return; } s += w; n -= (size_t)w; } }
static void term_puts(const char *s) { term_write(s, strlen(s)); }
static void term_enter(void) {
    struct termios t; if (!RAW) tcgetattr(0, &TIO0);
    t = TIO0; t.c_iflag &= ~(unsigned)(BRKINT | ICRNL | INPCK | ISTRIP | IXON); t.c_oflag &= ~(unsigned)OPOST; t.c_lflag &= ~(unsigned)(ECHO | ICANON | IEXTEN | ISIG);
    t.c_cc[VMIN] = 0; t.c_cc[VTIME] = 0; tcsetattr(0, TCSAFLUSH, &t); RAW = 1;
    term_puts("\x1b[?1049h\x1b[?2004h\x1b[2J");
}
static void term_leave(void) {
    if (!RAW) return;
    term_puts("\x1b[0m\x1b[?2004l\x1b[?25h\x1b[?1049l"); tcsetattr(0, TCSAFLUSH, &TIO0); RAW = 0;
}
static void on_winch(int s) { (void)s; RESIZED = 1; }
static void on_term(int s) { term_leave(); _exit(128 + s); }
static void get_size(void) { struct winsize w; if (ioctl(1, TIOCGWINSZ, &w) == 0 && w.ws_col > 20 && w.ws_row > 8) { WIN_W = w.ws_col; WIN_H = w.ws_row; } }

/* keys */
enum { K_NONE = 0, K_BS = 127, K_UP = 0x200000, K_DOWN, K_LEFT, K_RIGHT, K_HOME, K_END, K_PGUP, K_PGDN, K_DEL, K_INS, K_STAB, K_PASTE,
       K_F1, K_F2, K_F3, K_F4, K_F5, K_F6, K_F7, K_F8, K_F9, K_F10, K_ESC, K_CTRL_LEFT, K_CTRL_RIGHT, K_CTRL_HOME, K_CTRL_END,
       K_SH = 0x1000000 };                               /* K_SH: shift held (arrows, home, end, pgup, pgdn) */
static char *PASTEBUF; static size_t PASTELEN;
static int rd1(int timeout_ms) {                         /* one byte or -1 */
    struct pollfd p = { 0, POLLIN, 0 }; unsigned char c;
    if (poll(&p, 1, timeout_ms) <= 0) return -1;
    return read(0, &c, 1) == 1 ? c : -1;
}
static int read_key(int timeout_ms) {
    int c = rd1(timeout_ms), mod = 0, num[4] = { 0, 0, 0, 0 }, np = 0, f;
    if (c < 0) return K_NONE;
    if (c == 27) {
        c = rd1(25); if (c < 0) return K_ESC;
        if (c == 'O') { c = rd1(25); switch (c) { case 'P': return K_F1; case 'Q': return K_F2; case 'R': return K_F3; case 'S': return K_F4; case 'A': return K_UP; case 'B': return K_DOWN; case 'C': return K_RIGHT; case 'D': return K_LEFT; case 'H': return K_HOME; case 'F': return K_END; } return K_NONE; }
        if (c != '[') return K_NONE;
        for (;;) {
            c = rd1(25); if (c < 0) return K_NONE;
            if (c >= '0' && c <= '9') { num[np < 3 ? np : 3] = num[np < 3 ? np : 3] * 10 + (c - '0'); continue; }
            if (c == ';') { if (np < 3) np++; continue; }
            if (c == '<' || c == '?') continue;
            break;
        }
        if (np >= 1) mod = num[1] - 1; if (mod < 0) mod = 0;
        f = (mod & 1) ? K_SH : 0;
        switch (c) {
            case 'A': return K_UP | f; case 'B': return K_DOWN | f;
            case 'C': return (mod & 4) ? K_CTRL_RIGHT : (K_RIGHT | f); case 'D': return (mod & 4) ? K_CTRL_LEFT : (K_LEFT | f);
            case 'H': return (mod & 4) ? K_CTRL_HOME : (K_HOME | f); case 'F': return (mod & 4) ? K_CTRL_END : (K_END | f);
            case 'Z': return K_STAB;
            case '~':
                switch (num[0]) {
                    case 1: case 7: return K_HOME | f; case 4: case 8: return K_END | f; case 2: return K_INS; case 3: return K_DEL;
                    case 5: return K_PGUP | f; case 6: return K_PGDN | f;
                    case 11: return K_F1; case 12: return K_F2; case 13: return K_F3; case 14: return K_F4; case 15: return K_F5; case 17: return K_F6;
                    case 18: return K_F7; case 19: return K_F8; case 20: return K_F9; case 21: return K_F10;
                    case 200: {                                 /* bracketed paste */
                        size_t cap = 4096; int st = 0; PASTELEN = 0; free(PASTEBUF); PASTEBUF = malloc(cap);
                        for (;;) {
                            int b = rd1(500); if (b < 0) break;
                            if (PASTELEN + 8 >= cap) { cap *= 2; PASTEBUF = realloc(PASTEBUF, cap); }
                            PASTEBUF[PASTELEN++] = (char)b;
                            if (PASTELEN >= 6 && !memcmp(PASTEBUF + PASTELEN - 6, "\x1b[201~", 6)) { PASTELEN -= 6; st = 1; break; }
                        }
                        (void)st; return K_PASTE;
                    }
                }
                return K_NONE;
        }
        return K_NONE;
    }
    if (c >= 0xC0) {                                         /* UTF-8 */
        char b[4]; int need = c >= 0xF0 ? 3 : c >= 0xE0 ? 2 : 1, i; unsigned cp;
        b[0] = (char)c; for (i = 0; i < need; i++) { int d = rd1(30); if (d < 0) return K_NONE; b[1 + i] = (char)d; }
        u8dec(b, (size_t)need + 1, &cp); return (int)cp;
    }
    if (c == 127) return K_BS;
    return c;
}

/* ------------------------------------------------------------------ messages, output panel */
static char *OUT; static size_t OUTN, OUTCAP; static int OUTSCROLL, OUTBIG;
static char MSG[300]; static time_t MSGT;
static void out_clear(void) { OUTN = 0; if (OUT) OUT[0] = 0; OUTSCROLL = 0; }
static void out_add(const char *s, size_t n) {
    if (OUTN + n + 1 > OUTCAP) { OUTCAP = (OUTN + n + 1) * 2 + 4096; OUT = realloc(OUT, OUTCAP); }
    if (OUTN > (1u << 20)) { size_t cut = OUTN / 2; memmove(OUT, OUT + cut, OUTN - cut); OUTN -= cut; }
    memcpy(OUT + OUTN, s, n); OUTN += n; OUT[OUTN] = 0;
}
static void out_str(const char *s) { out_add(s, strlen(s)); }
static void out_fmt(const char *f, ...) __attribute__((format(printf, 1, 2)));
#include <stdarg.h>
static void out_fmt(const char *f, ...) { char t[2048]; va_list a; va_start(a, f); vsnprintf(t, sizeof t, f, a); va_end(a); out_str(t); }
static void msg(const char *f, ...) __attribute__((format(printf, 1, 2)));
static void msg(const char *f, ...) { va_list a; va_start(a, f); vsnprintf(MSG, sizeof MSG, f, a); va_end(a); MSGT = time(0); }

/* ------------------------------------------------------------------ project / tool locations */
static char ROOT[PATH_MAX], FASMG[PATH_MAX], INCLUDE_DIR[PATH_MAX], INC_DIR[PATH_MAX], AXISC[PATH_MAX];
static int exists(const char *p) { return access(p, R_OK) == 0; }
static int find_root(const char *argv0) {
    char exe[PATH_MAX], cand[6][PATH_MAX]; ssize_t n; int i, k = 0; const char *e = getenv("AXROOT");
    n = readlink("/proc/self/exe", exe, sizeof exe - 1); if (n <= 0) { strncpy(exe, argv0, sizeof exe - 1); n = (ssize_t)strlen(exe); } exe[n] = 0;
    { char *s = strrchr(exe, '/'); if (s) *s = 0; else strcpy(exe, "."); }
    if (e && *e) snprintf(cand[k++], PATH_MAX, "%s", e);
    snprintf(cand[k++], PATH_MAX, "%s", exe); snprintf(cand[k++], PATH_MAX, "%s/..", exe); snprintf(cand[k++], PATH_MAX, "%s/../..", exe);
    snprintf(cand[k++], PATH_MAX, "."); snprintf(cand[k++], PATH_MAX, "..");
    for (i = 0; i < k; i++) {
        char f1[PATH_MAX + 32], f2[PATH_MAX + 32], f3[PATH_MAX + 32]; const char *fg = 0;
        snprintf(f1, sizeof f1, "%s/linux/fasmg", cand[i]); snprintf(f2, sizeof f2, "%s/tc/fasmg.x64", cand[i]); snprintf(f3, sizeof f3, "%s/fasmg", cand[i]);
        if (exists(f1)) fg = f1; else if (exists(f2)) fg = f2; else if (exists(f3)) fg = f3;
        if (!fg) continue;
        { char a[PATH_MAX + 32], b2[PATH_MAX + 32]; snprintf(a, sizeof a, "%s/include/fasm2.inc", cand[i]); snprintf(b2, sizeof b2, "%s/tc/include/fasm2.inc", cand[i]);
          if (exists(a)) snprintf(INCLUDE_DIR, sizeof INCLUDE_DIR, "%s/include", cand[i]);
          else if (exists(b2)) snprintf(INCLUDE_DIR, sizeof INCLUDE_DIR, "%s/tc/include", cand[i]);
          else continue; }                       /* a folder that has a fasmg but no fasm2 headers (e.g. linux/ itself) is not the root */
        snprintf(FASMG, sizeof FASMG, "%s", fg);
        snprintf(INC_DIR, sizeof INC_DIR, "%s/inc", cand[i]);
        { char a[PATH_MAX + 32], b2[PATH_MAX + 32]; snprintf(a, sizeof a, "%s/linux/aeloxisc", cand[i]); snprintf(b2, sizeof b2, "%s/aeloxisc", cand[i]); snprintf(AXISC, sizeof AXISC, "%s", exists(a) ? a : b2); }
        snprintf(ROOT, sizeof ROOT, "%s", cand[i]); return 1;
    }
    return 0;
}
static char *slurp(const char *p, size_t *n) {
    FILE *f = fopen(p, "rb"); char *s; long z; if (!f) return 0;
    fseek(f, 0, SEEK_END); z = ftell(f); fseek(f, 0, SEEK_SET); if (z < 0) { fclose(f); return 0; }
    s = malloc((size_t)z + 1); if (z && fread(s, 1, (size_t)z, f) != (size_t)z) { fclose(f); free(s); return 0; } fclose(f); s[z] = 0; *n = (size_t)z; return s;
}
static int pk_read_file(const char *name, unsigned char *b, unsigned cap) {
    char p[PATH_MAX + 64]; FILE *f; size_t n; snprintf(p, sizeof p, "%s/%s.bin", INC_DIR, name);
    f = fopen(p, "rb"); if (!f) return -1; n = fread(b, 1, cap, f); fclose(f); return (int)n;
}
static char LD_DIR[PATH_MAX];
static int ld_read_file(const char *rel, char *b, unsigned cap) {
    char p[PATH_MAX * 2]; FILE *f; size_t n; snprintf(p, sizeof p, "%s%s", rel[0] == '/' ? "" : LD_DIR, rel);
    f = fopen(p, "rb"); if (!f) return -1; n = fread(b, 1, cap, f); fclose(f); return (int)n;
}
static void set_ld_dir(void) { char *s; snprintf(LD_DIR, sizeof LD_DIR, "%s", FNAME); s = strrchr(LD_DIR, '/'); if (s) s[1] = 0; else LD_DIR[0] = 0; }

/* ------------------------------------------------------------------ checker (diagnostics shown in the gutter) */
typedef struct { int line, sev; char msg[120]; } Diag;
static Diag DG[256]; static int NDG, CHKDIRTY = 1, NERR;
static char SYM[512][48]; static int NSYM;
static void recheck(void) {
    int i; CHKDIRTY = 0; NDG = 0; NERR = 0; NSYM = 0;
    if (N > 2000000) return;
    ax_pk_read = pk_read_file; ax_ld_read = ld_read_file; set_ld_dir();
    ax_run(B, (unsigned)N, 100000000);
    for (i = 0; i < ax_ndiag && NDG < 256; i++) { DG[NDG].line = ax_diag[i].line; DG[NDG].sev = ax_diag[i].severity; snprintf(DG[NDG].msg, sizeof DG[NDG].msg, "%s", ax_diag[i].msg); if (!ax_diag[i].severity) NERR++; NDG++; }
    for (i = 0; i < ax_nsym && NSYM < 512; i++) {
        unsigned l = ax_tok[ax_sym[i].tok].len, k; int dup = 0, j;
        if (l == 0 || l > 40) continue;
        memcpy(SYM[NSYM], ax_src + ax_tok[ax_sym[i].tok].start, l); SYM[NSYM][l] = 0;
        for (k = 0; k < l; k++) if (SYM[NSYM][k] == ' ') { dup = 1; break; }
        for (j = 0; j < NSYM && !dup; j++) if (!strcmp(SYM[j], SYM[NSYM])) dup = 1;
        if (!dup) NSYM++;
    }
}
static const Diag *diag_on(int line1) { int i; for (i = 0; i < NDG; i++) if (DG[i].line == line1 && !DG[i].sev) return &DG[i]; for (i = 0; i < NDG; i++) if (DG[i].line == line1) return &DG[i]; return 0; }

/* colours */
static const char *const COL[CL_N] = { "", "\x1b[38;5;108m", "\x1b[38;5;180m", "\x1b[38;5;141m", "\x1b[38;5;204m", "\x1b[38;5;81m", "\x1b[38;5;114m",
                                       "\x1b[38;5;215m", "\x1b[38;5;209m", "\x1b[38;5;150m", "\x1b[38;5;252m", "\x1b[38;5;221m" };
static void color_cb(int start, int len, int cls, int line0) { int i; (void)line0; for (i = 0; i < len; i++) if ((size_t)(start + i) < N) CLS[start + i] = (unsigned char)cls; }
static void recolor(void) {
    static u16 *W; static size_t WC; size_t i;
    if (!CLSDIRTY) return; CLSDIRTY = 0;
    if (N + 1 > CLSCAP) { CLSCAP = (N + 1) * 2; CLS = realloc(CLS, CLSCAP); W = realloc(W, CLSCAP * sizeof(u16)); WC = CLSCAP; }
    memset(CLS, 0, N + 1);
    if (N > 1000000) return;
    for (i = 0; i < N; i++) W[i] = (unsigned char)B[i];
    ax_color_scan(W, (int)N, 1 << 30, color_cb); (void)WC;
}

/* ------------------------------------------------------------------ targets */
static const struct { const char *name, *ext; int kind; } TG[] = { { "Linux .elf", ".elf", 2 }, { "Windows .exe", ".exe", 1 }, { "raw .bin", ".bin", 0 }, { "asm only", ".asm", -1 },
                                                                   { "UEFI .efi", ".efi", 3 }, { "Linux lib .o", ".o", 5 }, { "Windows .dll", ".dll", 4 } };
#define NTG ((int)(sizeof TG / sizeof TG[0]))
static const char *const ARCHN[3] = { "x86-64", "x86-32", "ARM64" };
static int TARGET, ARCH_;
static char OUTFILE[PATH_MAX + 32];

/* ------------------------------------------------------------------ running tools */
typedef struct { int code; int killed; } RunRes;
static void draw(void);
static void io_poll_keys_during_run(int infd, int *killed, char *linebuf, size_t *ll);
static RunRes run_proc(char *const argv[], const char *include_env, int live, char **capture) {
    int pf[2], inpf[2]; pid_t pid; RunRes r = { -1, 0 }; char buf[4096]; size_t capn = 0, capcap = 0; char *cap = 0; char linebuf[512]; size_t ll = 0; int closed_in = 0;
    if (pipe(pf) < 0 || pipe(inpf) < 0) return r;
    pid = fork();
    if (pid == 0) {
        setpgid(0, 0); dup2(pf[1], 1); dup2(pf[1], 2); dup2(inpf[0], 0); close(pf[0]); close(pf[1]); close(inpf[0]); close(inpf[1]);
        if (include_env) setenv("INCLUDE", include_env, 1);
        execv(argv[0], argv); _exit(127);
    }
    close(pf[1]); close(inpf[0]);
    if (pid < 0) { close(pf[0]); close(inpf[1]); return r; }
    fcntl(pf[0], F_SETFL, O_NONBLOCK);
    for (;;) {
        struct pollfd p[2]; int st; ssize_t n; pid_t w;
        p[0].fd = pf[0]; p[0].events = POLLIN; p[1].fd = 0; p[1].events = POLLIN;
        poll(p, live ? 2 : 1, 80);
        while ((n = read(pf[0], buf, sizeof buf)) > 0) {
            if (live) out_add(buf, (size_t)n);
            else { if (capn + (size_t)n + 1 > capcap) { capcap = (capn + (size_t)n + 1) * 2; cap = realloc(cap, capcap); } memcpy(cap + capn, buf, (size_t)n); capn += (size_t)n; cap[capn] = 0; }
        }
        if (live) {
            if (p[1].revents & POLLIN) {
                int k = read_key(0);
                if (k == 3) { r.killed = 1; kill(-pid, SIGKILL); }
                else if (k == 4 && !closed_in) { close(inpf[1]); closed_in = 1; }
                else if (k == '\r' || k == '\n') { if (!closed_in) { linebuf[ll++] = '\n'; if (write(inpf[1], linebuf, ll) < 0) { } } out_add("\n", 1); ll = 0; }
                else if (k == K_BS) { if (ll) { ll--; if (OUTN) OUTN--; OUT[OUTN] = 0; } }
                else if (k >= 32 && k < K_UP && ll < sizeof linebuf - 6) { char e[4]; int el = u8enc((unsigned)k, e); memcpy(linebuf + ll, e, (size_t)el); ll += (size_t)el; out_add(e, (size_t)el); }
            }
            if (RESIZED) { RESIZED = 0; get_size(); term_puts("\x1b[2J"); }
            draw();
        }
        w = waitpid(pid, &st, WNOHANG);
        if (w == pid) {
            while ((n = read(pf[0], buf, sizeof buf)) > 0) {
                if (live) out_add(buf, (size_t)n);
                else { if (capn + (size_t)n + 1 > capcap) { capcap = (capn + (size_t)n + 1) * 2; cap = realloc(cap, capcap); } memcpy(cap + capn, buf, (size_t)n); capn += (size_t)n; cap[capn] = 0; }
            }
            r.code = WIFEXITED(st) ? WEXITSTATUS(st) : 128 + WTERMSIG(st);
            break;
        }
    }
    close(pf[0]); if (!closed_in) close(inpf[1]);
    if (capture) { if (!cap) { cap = malloc(1); cap[0] = 0; } *capture = cap; } else free(cap);
    (void)io_poll_keys_during_run;
    return r;
}
static void io_poll_keys_during_run(int infd, int *killed, char *linebuf, size_t *ll) { (void)infd; (void)killed; (void)linebuf; (void)ll; }

/* ------------------------------------------------------------------ core (assembly) : translate Aeloxis -> fasm2 text */
static char *ASM; static size_t ASMN;
static int core_translate(const char *src, size_t n, char *err, size_t errcap) {
    static unsigned char *outb, *pk; static size_t outcap = (size_t)1 << 26, pkn, pkcap; AeloxisBlock b; int st, round;
    if (!outb) outb = malloc(outcap);
    pkn = 0;
    memset(&b, 0, sizeof b); b.src = src; b.src_len = n; b.out = outb; b.out_cap = outcap; b.err = err; b.err_cap = errcap; b.mode = 1;
    st = AELOXIS_COMPILE(&b);
    for (round = 0; st == 3 && round < 40; round++) {
        char nm[64], p[PATH_MAX + 64]; size_t zn; char *z; snprintf(nm, sizeof nm, "%.40s", err + 9); nm[strcspn(nm, "\n")] = 0;
        snprintf(p, sizeof p, "%s/%s.bin", INC_DIR, nm); z = slurp(p, &zn);
        if (!z) { snprintf(err, errcap, "package '%s' not found (looked in %s)", nm, INC_DIR); return 1; }
        if (pkn + 8 + zn > pkcap) { pkcap = (pkn + 8 + zn) * 2; pk = realloc(pk, pkcap); }
        { unsigned long long l = zn; memcpy(pk + pkn, &l, 8); } memcpy(pk + pkn + 8, z, zn); pkn += 8 + zn; free(z);
        b.inc = pk; b.inc_len = pkn; b.err_len = 0; st = AELOXIS_COMPILE(&b);
    }
    if (st == 0) { free(ASM); ASM = malloc(b.out_len + 1); memcpy(ASM, outb, b.out_len); ASM[b.out_len] = 0; ASMN = b.out_len; }
    return st;
}

static int save_file(const char *path) {
    FILE *f = fopen(path, "wb"); if (!f) return 0;
    if (N && fwrite(B, 1, N, f) != N) { fclose(f); return 0; }
    fclose(f); return 1;
}
static void goto_line(int l1);
static int prompt(const char *label, char *out, size_t cap, const char *init);
static int do_save(int as) {
    if (as || !FNAME[0]) {
        char p[PATH_MAX]; snprintf(p, sizeof p, "%s", FNAME[0] ? FNAME : "untitled.axis");
        if (!prompt("Save as: ", p, sizeof p, p) || !p[0]) { msg("save cancelled"); return 0; }
        snprintf(FNAME, sizeof FNAME, "%s", p);
    }
    if (!save_file(FNAME)) { msg("could not write %s: %s", FNAME, strerror(errno)); return 0; }
    MODIFIED = 0; msg("saved %s (%zu bytes)", FNAME, N); return 1;
}
static void path_with_ext(char *dst, size_t cap, const char *src, const char *ext) {
    char *dot, *slash; snprintf(dst, cap, "%s", src); dot = strrchr(dst, '.'); slash = strrchr(dst, '/');
    if (dot && (!slash || dot > slash)) *dot = 0;
    strncat(dst, ext, cap - strlen(dst) - 1);
}
static int error_line_in(const char *s) { const char *p = strstr(s, "line "); if (!p) return 0; return atoi(p + 5); }

/* Build. returns 1 on success ; OUTFILE = the file produced */
static int do_build(void) {
    char err[4096], tmpasm[PATH_MAX], kindarg[32], archarg[32]; int vt, arch = ARCH_, target = TARGET, kind = TG[target].kind, st;
    out_clear(); recheck();
    if (NERR) { int i; for (i = 0; i < NDG; i++) if (!DG[i].sev) { out_fmt("line %d: %s\n", DG[i].line, DG[i].msg); break; } out_fmt("(%d error%s - fix them, then build again; F8 jumps to the next one)\n", NERR, NERR == 1 ? "" : "s"); { int i2; for (i2 = 0; i2 < NDG; i2++) if (!DG[i2].sev) { goto_line(DG[i2].line); break; } } return 0; }
    vt = kind;
    if (arch && ax_uses_lib) { out_str("A library (.o / .dll) is only available for x86-64 for now.\nChoose an x86-64 target (F4), or remove the in:py / in:lua / in:c / in:lib line.\n"); return 0; }
    if (arch && ax_uses_cpu) { out_str("in:cpu commands are x86-64 only for now.\nChoose x86-64 (F4), or remove the in:cpu line.\n"); return 0; }
    if (arch == 2 && vt == 1) { out_str("ARM64 can be built as a Linux .elf or a raw .bin for now (not a Windows .exe).\n"); return 0; }
    if (ax_uses_lib && !(vt == 4 || vt == 5 || vt == 6 || kind < 0)) { out_str("This program has an in:py / in:lua / in:c line, so it is a library for other languages.\nBuild it as a Linux .o / Windows .dll (F2), or 'asm only'.\n"); return 0; }
    if (!ax_uses_lib && (vt == 4 || vt == 5 || vt == 6)) { out_str("A .o / .dll needs something to export.\nAdd the line  in:py  (or in:lua / in:c) at the top, then build again.\n"); return 0; }
    if (ax_uses_os && (vt == 3)) { out_str("An .efi program runs without an OS.\nRemove the in:os lines, or build a .elf / .exe instead.\n"); return 0; }
    if ((vt == 1 || vt == 2) && !ax_uses_os) { out_str("This program has no 'in:os' line, so it must not depend on an OS.\nAdd the line  in:os  at the top to build a Linux .elf / Windows .exe,\nor choose 'raw .bin' / 'asm only' (F2).\n"); return 0; }
    if (vt == 1 && ax_os_only == 2) { out_str("This program says in:linux, so it cannot be built as a Windows .exe.\n"); return 0; }
    if (vt == 2 && ax_os_only == 3) { out_str("This program says in:windows, so it cannot be built as a Linux .elf.\n"); return 0; }
    if (!FNAME[0] || MODIFIED) { if (!do_save(0)) return 0; }

    msg("translating..."); draw();
    err[0] = 0;
    if (strstr(B, "load(") && exists(AXISC)) {                    /* load("file") pulls other files in: the aeloxisc front end reads them */
        char *argv[4] = { AXISC, "-S", FNAME, 0 }, *cap = 0; RunRes r = run_proc(argv, 0, 0, &cap);
        if (r.code != 0) { out_fmt("Core could not translate the file:\n%s", cap ? cap : ""); { int l = cap ? error_line_in(cap) : 0; if (l) goto_line(l); } free(cap); return 0; }
        free(ASM); ASM = cap; ASMN = strlen(cap);
    } else {
        st = core_translate(B, N, err, sizeof err);
        if (st != 0) { out_fmt("Core could not translate the file:\n%s\n", err); { int l = error_line_in(err); if (l) goto_line(l); } return 0; }
    }
    path_with_ext(OUTFILE, sizeof OUTFILE, FNAME, "");
    { char ext[40]; snprintf(ext, sizeof ext, "%s%s", arch == 1 ? ".x86" : arch == 2 ? ".a64" : "", TG[target].ext); path_with_ext(OUTFILE, sizeof OUTFILE, FNAME, ext); }
    if (kind < 0) {
        { FILE *f = fopen(OUTFILE, "wb"); if (f) { fwrite(ASM, 1, ASMN, f); fclose(f); } }
        out_fmt("Assembly written:\n%s\n", OUTFILE); return 1; }
    snprintf(tmpasm, sizeof tmpasm, "/tmp/aeloxis-ide-%d.asm", (int)getpid());
    { FILE *f = fopen(tmpasm, "wb"); if (!f) { out_str("cannot write the temporary assembly file in /tmp\n"); return 0; } fwrite(ASM, 1, ASMN, f); fclose(f); }
    snprintf(kindarg, sizeof kindarg, "TARGET=%d", kind); snprintf(archarg, sizeof archarg, "ARCH=%d", arch);
    msg("assembling..."); draw();
    { char *argv[10]; int k = 0; char *cap = 0; RunRes r; unlink(OUTFILE);
      argv[k++] = FASMG; argv[k++] = "-i"; argv[k++] = kindarg; if (arch) { argv[k++] = "-i"; argv[k++] = archarg; } argv[k++] = tmpasm; argv[k++] = OUTFILE; argv[k] = 0;
      r = run_proc(argv, INCLUDE_DIR, 0, &cap); unlink(tmpasm);
      if (r.code != 0 || !exists(OUTFILE)) { out_fmt("fasmg failed:\n%s\n", cap ? cap : "(could not start fasmg)"); if (arch) out_str("\nNote: x86-32 and ARM64 do not have every command yet (floats, in:math, in:cpu ... are x86-64 only). Try F4 to go back to x86-64.\n"); free(cap); return 0; }
      free(cap); }
    if (kind == 2) chmod(OUTFILE, 0755);
    { struct stat s; long long sz = stat(OUTFILE, &s) == 0 ? (long long)s.st_size : 0; out_fmt("Built: %s (%lld bytes)\n", OUTFILE, sz); }
    if (target == 5) out_str("\nLinux library: run   ld -shared -o name.so name.o   then load name.so from Python (ctypes.CDLL) or Lua (ffi.load).\n");
    if (target == 3) out_str("\nUEFI application: copy to  EFI/BOOT/BOOTX64.EFI  on a FAT32 USB stick / disk image.\n");
    if (arch == 2 && kind == 2) out_str("\nARM64 Linux program: run it on an ARM64 machine, or with  qemu-aarch64 file.a64.elf\n");
    if (arch == 1) out_str("\n32-bit program (x86-32): numbers are 32-bit here.\n");
    return 1;
}
static int can_run_here(void) { return TG[TARGET].kind == 2 && ARCH_ == 0; }
static void do_run_captured(void) {
    if (!do_build()) { msg("build failed - see the output"); return; }
    if (!can_run_here()) { msg("built (this target cannot run on this machine)"); return; }
    out_str("\n--- run ---\n");
    { char *argv[2] = { OUTFILE, 0 }; struct timespec a, b; RunRes r; clock_gettime(CLOCK_MONOTONIC, &a);
      r = run_proc(argv, 0, 1, 0); clock_gettime(CLOCK_MONOTONIC, &b);
      out_fmt("\n--- %s with exit code %d in %.3f s ---\n", r.killed ? "stopped" : "finished", r.code, (double)(b.tv_sec - a.tv_sec) + (double)(b.tv_nsec - a.tv_nsec) / 1e9); }
    msg("done");
}
static void do_run_terminal(void) {                              /* F7 : the program owns the terminal (input, in:io, in:ui ...) */
    pid_t pid; int st; char c;
    if (!do_build()) { msg("build failed - see the output"); return; }
    if (!can_run_here()) { msg("built (this target cannot run on this machine)"); return; }
    term_leave(); term_puts("\x1b[2J\x1b[H");
    pid = fork(); if (pid == 0) { execl(OUTFILE, OUTFILE, (char *)0); _exit(127); }
    waitpid(pid, &st, 0);
    printf("\n[exit code %d - press Enter to return to the IDE]\n", WIFEXITED(st) ? WEXITSTATUS(st) : 128 + WTERMSIG(st)); fflush(stdout);
    while (read(0, &c, 1) == 1 && c != '\n') { }
    term_enter(); get_size(); msg("back from the program");
}

/* ------------------------------------------------------------------ view */
static int TOP, LEFT; static int POP_ON, POP_N, POP_SEL; static char POP_NAME[10][64], POP_INS[10][200], POP_HELP[10][240]; static size_t POP_WS;
static int HELP_ON;
static void ensure_visible(int code_rows, int gw, int W) {
    int l = line_of(CUR), c = dispcol(l, CUR), cols = W - gw;
    if (l < TOP) TOP = l; if (l >= TOP + code_rows) TOP = l - code_rows + 1; if (TOP < 0) TOP = 0;
    if (c < LEFT) LEFT = c; if (c >= LEFT + cols - 1) LEFT = c - cols + 2; if (LEFT < 0) LEFT = 0;
}
typedef struct { char *p; size_t n, cap; } SB;
static void sb_add(SB *s, const char *t, size_t n) { if (s->n + n + 1 > s->cap) { s->cap = (s->n + n + 1) * 2 + 8192; s->p = realloc(s->p, s->cap); } memcpy(s->p + s->n, t, n); s->n += n; }
static void sb_s(SB *s, const char *t) { sb_add(s, t, strlen(t)); }
static void sb_f(SB *s, const char *f, ...) __attribute__((format(printf, 2, 3)));
static void sb_f(SB *s, const char *f, ...) { char t[1024]; va_list a; va_start(a, f); vsnprintf(t, sizeof t, f, a); va_end(a); sb_s(s, t); }
static void pad_to(SB *s, int have, int want) { while (have < want) { sb_s(s, " "); have++; } }

/* append at most `cols` display columns of text s (n bytes) to sb ; returns the columns used */
static int sb_clip(SB *s, const char *t, size_t n, int cols) {
    size_t i = 0; int used = 0;
    while (i < n) {
        unsigned cp; int l = u8dec(t + i, n - i, &cp), w = (cp == '\t') ? 1 : cpwidth(cp);
        if (cp < 32 && cp != '\t') { i += (size_t)l; continue; }
        if (used + w > cols) break;
        if (cp == '\t') sb_s(s, " "); else sb_add(s, t + i, (size_t)l);
        used += w; i += (size_t)l;
    }
    return used;
}
static void draw(void) {
    static SB fb; int W = WIN_W, H = WIN_H, outh, code_rows, gw, r, l, curl, curc, scrow, sccol; char num[32]; size_t a = 0, b = 0;
    int outlines;
    fb.n = 0; build_ls(); recolor();
    outh = OUTBIG ? H / 2 : (H >= 30 ? H / 4 + 1 : 6); if (outh > H - 6) outh = H - 6; if (outh < 3) outh = 3;
    code_rows = H - 2 - outh; if (code_rows < 2) code_rows = 2;
    { int d = 1, t = NL; while (t >= 10) { d++; t /= 10; } gw = (d < 3 ? 3 : d) + 2; }
    ensure_visible(code_rows, gw, W);
    if (HASSEL) sel_range(&a, &b);
    sb_s(&fb, "\x1b[?25l\x1b[H");
    /* title */
    { char t[600]; int used; snprintf(t, sizeof t, " Aeloxis IDE   %s%s", FNAME[0] ? FNAME : "(new file)", MODIFIED ? " *" : "");
      sb_s(&fb, "\x1b[48;5;24m\x1b[38;5;255m\x1b[1m"); used = sb_clip(&fb, t, strlen(t), W); pad_to(&fb, used, W); sb_s(&fb, "\x1b[0m\r\n"); }
    curl = line_of(CUR); curc = dispcol(curl, CUR);
    for (r = 0; r < code_rows; r++) {
        l = TOP + r;
        if (l >= NL) { sb_s(&fb, "\x1b[38;5;240m"); { int k; for (k = 0; k < gw - 2; k++) sb_s(&fb, " "); } sb_s(&fb, "~\x1b[0m\x1b[K\r\n"); continue; }
        { const Diag *dg = diag_on(l + 1);
          snprintf(num, sizeof num, "%*d", gw - 2, l + 1);
          if (dg) sb_s(&fb, dg->sev ? "\x1b[48;5;94m\x1b[38;5;255m" : "\x1b[48;5;124m\x1b[38;5;255m");
          else sb_s(&fb, l == curl ? "\x1b[38;5;252m\x1b[48;5;238m" : "\x1b[38;5;244m");
          sb_s(&fb, num); sb_s(&fb, dg ? (dg->sev ? " !" : " \xE2\x9C\x97") : "  "); sb_s(&fb, "\x1b[0m"); }
        { size_t i = LS[l], e = line_end(l); int col = 0, cur_cls = -1, insel = 0, shown = 0;
          while (i < e) {
              unsigned cp; int n = u8dec(B + i, N - i, &cp), w = (cp == '\t') ? ((col / 4 + 1) * 4 - col) : cpwidth(cp);
              int vis = (col >= LEFT) && (col + w - LEFT <= W - gw);
              if (col + w - LEFT > W - gw && col >= LEFT) break;
              if (vis) {
                  int cl = CLS[i], want_sel = (HASSEL && i >= a && i < b);
                  if (cl != cur_cls || want_sel != insel) { sb_s(&fb, "\x1b[0m"); if (want_sel) sb_s(&fb, "\x1b[48;5;60m"); sb_s(&fb, cl > 0 && cl < CL_N ? COL[cl] : "\x1b[38;5;252m"); cur_cls = cl; insel = want_sel; }
                  if (cp == '\t') { int k; for (k = 0; k < w; k++) sb_s(&fb, " "); } else if (cp < 32) sb_s(&fb, " "); else sb_add(&fb, B + i, (size_t)n);
                  shown += w;
              } else if (w == 0 && col >= LEFT && shown) sb_add(&fb, B + i, (size_t)n);
              col += w; i += (size_t)n;
          }
          if (HASSEL && e >= a && e < b && l + 1 < NL) { sb_s(&fb, "\x1b[48;5;60m \x1b[0m"); }
          sb_s(&fb, "\x1b[0m\x1b[K\r\n"); }
    }
    /* output panel */
    { char t[200]; int used; snprintf(t, sizeof t, " Output %s", OUTBIG ? "(F9: smaller)" : "(F9: bigger)");
      sb_s(&fb, "\x1b[48;5;238m\x1b[38;5;250m"); used = sb_clip(&fb, t, strlen(t), W); pad_to(&fb, used, W); sb_s(&fb, "\x1b[0m\r\n"); }
    outlines = outh - 1;
    { size_t nlines = 0, i; size_t *os; int first, k;
      for (i = 0; i < OUTN; i++) if (OUT[i] == '\n') nlines++;
      if (OUTN && OUT[OUTN - 1] != '\n') nlines++;
      os = malloc(sizeof(size_t) * (nlines + 2)); { size_t c = 0; os[c++] = 0; for (i = 0; i < OUTN; i++) if (OUT[i] == '\n' && c <= nlines) os[c++] = i + 1; }
      first = (int)nlines - outlines - OUTSCROLL; if (first < 0) first = 0;
      for (k = 0; k < outlines; k++) {
          int ln = first + k;
          if ((size_t)ln < nlines) { size_t s0 = os[ln], e0 = ((size_t)ln + 1 < nlines + 1 && (size_t)ln + 1 <= nlines) ? os[ln + 1] : OUTN; if (e0 > s0 && OUT[e0 - 1] == '\n') e0--;
              sb_s(&fb, "\x1b[38;5;250m"); sb_clip(&fb, OUT + s0, e0 - s0, W); }
          sb_s(&fb, "\x1b[0m\x1b[K\r\n");
      }
      free(os); }
    /* status line */
    { char t[600], rt[120]; int used, rl; const Diag *dg = diag_on(curl + 1); time_t now = time(0);
      snprintf(rt, sizeof rt, " Ln %d Col %d | %s %s | %d err ", curl + 1, curc + 1, TG[TARGET].name, ARCHN[ARCH_], NERR); rl = (int)strlen(rt);
      if (MSG[0] && now - MSGT < 6) snprintf(t, sizeof t, " %s", MSG);
      else if (dg) snprintf(t, sizeof t, " line %d: %s", dg->line, dg->msg);
      else snprintf(t, sizeof t, " %d lines    F1 = all keys   F5 = run", NL);
      sb_s(&fb, (MSG[0] && now - MSGT < 6) ? "\x1b[48;5;28m\x1b[38;5;255m" : (dg ? "\x1b[48;5;88m\x1b[38;5;255m" : "\x1b[48;5;24m\x1b[38;5;255m"));
      used = sb_clip(&fb, t, strlen(t), W - rl); pad_to(&fb, used, W - rl); sb_s(&fb, rt); sb_s(&fb, "\x1b[0m"); }
    scrow = 2 + (curl - TOP); sccol = gw + (curc - LEFT) + 1;
    /* completion popup */
    if (POP_ON && POP_N > 0) {
        int k, pw = 30, row0 = scrow + 1; for (k = 0; k < POP_N; k++) { int w2 = (int)strlen(POP_NAME[k]) + 2; if (w2 > pw) pw = w2; } if (pw > 50) pw = 50;
        if (row0 + POP_N + 1 > code_rows + 1) row0 = scrow - POP_N;
        if (row0 < 2) row0 = 2;
        for (k = 0; k < POP_N; k++) {
            int used; sb_f(&fb, "\x1b[%d;%dH", row0 + k, sccol > W - pw ? (W - pw > 1 ? W - pw : 1) : sccol);
            sb_s(&fb, k == POP_SEL ? "\x1b[48;5;31m\x1b[38;5;255m" : "\x1b[48;5;236m\x1b[38;5;252m"); sb_s(&fb, " "); used = 1 + sb_clip(&fb, POP_NAME[k], strlen(POP_NAME[k]), pw - 1); pad_to(&fb, used, pw); sb_s(&fb, "\x1b[0m");
        }
        if (POP_HELP[POP_SEL][0]) { char t[300]; int used; snprintf(t, sizeof t, " %s: %s", POP_NAME[POP_SEL], POP_HELP[POP_SEL]); sb_f(&fb, "\x1b[%d;1H\x1b[48;5;24m\x1b[38;5;255m", H); used = sb_clip(&fb, t, strlen(t), W); pad_to(&fb, used, W); sb_s(&fb, "\x1b[0m"); }
    }
    if (HELP_ON) {
        static const char *const HL[] = {
            "  Aeloxis IDE for Linux - keys", "",
            "  F5  build + run (output below; Ctrl-C stops, typed text goes to the program)",
            "  F6  build only          F7  build + run in the real terminal (input, in:io ...)",
            "  F8  next error          F2  target (elf exe bin asm efi .o dll)     F4  CPU (x86-64 / x86-32 / ARM64)",
            "  F9  bigger / smaller output panel                 PgUp/PgDn in output: Alt-Up / Alt-Down not needed: Ctrl-Home/End = top/bottom of file",
            "  Ctrl-S save   Ctrl-W save as   Ctrl-O open   Ctrl-N new   Ctrl-Q quit",
            "  Ctrl-Z undo   Ctrl-Y redo   Ctrl-A select all   Ctrl-C copy   Ctrl-X cut   Ctrl-V paste   Shift+arrows select",
            "  Ctrl-F find   F3 find next   Ctrl-G go to line   Ctrl-K delete line   Ctrl-D duplicate line   Ctrl-/ comment line",
            "  Tab  complete a name (commands, in: modules, your variables) - or indent    Shift-Tab  unindent",
            "  { Enter } keeps the indentation and adds one level.   Esc closes menus.", "",
            "  This IDE runs in a terminal; the compiler core is assembly (aeloxis_core.o), the IDE is C.", "  Press any key to close." };
        int k, rows = (int)(sizeof HL / sizeof HL[0]), pw = W > 100 ? 100 : W - 2, r0 = (H - rows) / 2 > 1 ? (H - rows) / 2 : 1;
        for (k = 0; k < rows; k++) { int used; sb_f(&fb, "\x1b[%d;%dH\x1b[48;5;236m\x1b[38;5;255m", r0 + k, (W - pw) / 2 + 1); used = sb_clip(&fb, HL[k], strlen(HL[k]), pw); pad_to(&fb, used, pw); sb_s(&fb, "\x1b[0m"); }
    }
    sb_f(&fb, "\x1b[%d;%dH\x1b[?25h", scrow < 1 ? 1 : scrow, sccol < 1 ? 1 : sccol);
    term_write(fb.p, fb.n);
}

/* ------------------------------------------------------------------ prompts */
static int prompt(const char *label, char *out, size_t cap, const char *init) {
    char t[PATH_MAX + 64]; size_t n; int k;
    snprintf(t, sizeof t, "%s", init ? init : ""); n = strlen(t);
    for (;;) {
        char line[PATH_MAX + 200]; SB s = { 0, 0, 0 }; int used;
        draw();
        snprintf(line, sizeof line, " %s%s", label, t);
        sb_f(&s, "\x1b[%d;1H\x1b[48;5;17m\x1b[38;5;255m", WIN_H); used = sb_clip(&s, line, strlen(line), WIN_W - 1); pad_to(&s, used, WIN_W); sb_s(&s, "\x1b[0m");
        sb_f(&s, "\x1b[%d;%dH", WIN_H, 2 + (int)strlen(label) + (used > (int)strlen(label) + 1 ? used - (int)strlen(label) - 1 : 0)); term_write(s.p, s.n); free(s.p);
        k = read_key(200);
        if (k == K_NONE) { if (RESIZED) { RESIZED = 0; get_size(); term_puts("\x1b[2J"); } continue; }
        if (k == '\r' || k == '\n') { snprintf(out, cap, "%s", t); return 1; }
        if (k == K_ESC || k == 3) return 0;
        if (k == K_BS || k == 8) { while (n && ((unsigned char)t[n - 1] & 0xC0) == 0x80) n--; if (n) n--; t[n] = 0; }
        else if (k == 21) { n = 0; t[0] = 0; }
        else if (k == K_PASTE) { size_t m = PASTELEN; while (m && (PASTEBUF[m - 1] == '\n' || PASTEBUF[m - 1] == '\r')) m--; if (n + m < sizeof t - 1) { memcpy(t + n, PASTEBUF, m); n += m; t[n] = 0; } }
        else if (k >= 32 && k < K_UP && n + 5 < sizeof t) { n += (size_t)u8enc((unsigned)k, t + n); t[n] = 0; }
    }
}
static int ask_ynq(const char *q) {                          /* 1 yes, 0 no, -1 cancel */
    for (;;) {
        SB s = { 0, 0, 0 }; int used, k; char line[300]; draw();
        snprintf(line, sizeof line, " %s (y = yes, n = no, Esc = cancel)", q);
        sb_f(&s, "\x1b[%d;1H\x1b[48;5;130m\x1b[38;5;255m", WIN_H); used = sb_clip(&s, line, strlen(line), WIN_W); pad_to(&s, used, WIN_W); sb_s(&s, "\x1b[0m"); term_write(s.p, s.n); free(s.p);
        k = read_key(200);
        if (k == 'y' || k == 'Y') return 1; if (k == 'n' || k == 'N') return 0; if (k == K_ESC || k == 3) return -1;
        if (RESIZED) { RESIZED = 0; get_size(); term_puts("\x1b[2J"); }
    }
}
static int confirm_discard(void) {
    if (!MODIFIED) return 1;
    { int a = ask_ynq("Save the changes first?"); if (a < 0) return 0; if (a == 1 && !do_save(0)) return 0; }
    return 1;
}

/* ------------------------------------------------------------------ commands */
static void set_cur(size_t o, int extend) {
    if (extend) { if (!HASSEL) { ANCH = CUR; HASSEL = 1; } } else HASSEL = 0;
    CUR = o > N ? N : o;
}
static void goto_line(int l1) { int l; build_ls(); l = l1 - 1; if (l < 0) l = 0; if (l >= NL) l = NL - 1; CUR = LS[l]; HASSEL = 0; WANT = -1; }
static void load_into_buffer(const char *p) {
    size_t n = 0; char *s = slurp(p, &n);
    if (!s) { N = 0; ensure(0); B[0] = 0; msg("new file %s", p); } else { ensure(n); memcpy(B, s, n); N = n; B[N] = 0; free(s); msg("opened %s (%zu bytes)", p, n); }
    snprintf(FNAME, sizeof FNAME, "%s", p); CUR = 0; HASSEL = 0; LSDIRTY = CLSDIRTY = CHKDIRTY = 1; MODIFIED = 0; TOP = LEFT = 0; WANT = -1;
    while (NU) snap_free(&UND[--NU]); while (NR) snap_free(&RED[--NR]); LASTKIND = 0;
}
static char QUERY[200];
static void find_next(void) {
    size_t i, qn = strlen(QUERY); int sens = 0, wrapped = 0; size_t start;
    if (!qn) return;
    { size_t k; for (k = 0; k < qn; k++) if (QUERY[k] >= 'A' && QUERY[k] <= 'Z') sens = 1; }
    start = HASSEL ? (CUR > ANCH ? CUR : ANCH) : CUR;
    for (i = start;; i++) {
        size_t k;
        if (i + qn > N) { if (wrapped) break; wrapped = 1; i = (size_t)-1; continue; }
        if (wrapped && i >= start) break;
        for (k = 0; k < qn; k++) { char a = B[i + k], b2 = QUERY[k]; if (!sens) { if (a >= 'A' && a <= 'Z') a += 32; if (b2 >= 'A' && b2 <= 'Z') b2 += 32; } if (a != b2) break; }
        if (k == qn) { ANCH = i; CUR = i + qn; HASSEL = 1; WANT = -1; if (wrapped) msg("search wrapped around"); return; }
    }
    msg("not found: %s", QUERY);
}
static void toggle_comment(void) {
    size_t a = CUR, b = CUR; int l1, l2, l, all = 1;
    if (HASSEL) sel_range(&a, &b);
    l1 = line_of(a); l2 = line_of(b > a && B[b - 1] == '\n' ? b - 1 : b);
    for (l = l1; l <= l2; l++) { size_t i = LS[l]; while (i < N && B[i] == ' ') i++; if (!(i < N && B[i] == '#') && i < line_end(l)) all = 0; }
    undo_save(2);
    for (l = l2; l >= l1; l--) {
        size_t i = LS[l]; while (i < N && B[i] == ' ') i++;
        if (all) { if (i < N && B[i] == '#') { size_t e = i + 1; if (e < N && B[e] == ' ') e++; replace_range(i, e, "", 0); if (CUR > i) CUR -= (CUR - i < e - i) ? CUR - i : e - i; } }
        else if (i < line_end(l) || l1 == l2) { replace_range(i, i, "# ", 2); if (CUR >= i) CUR += 2; }
        build_ls();
    }
    HASSEL = 0; LASTKIND = 0;
}
static void do_complete(void) {
    char w[64]; unsigned wl = ax_word_before(B, (unsigned)CUR, w, sizeof w); int k; size_t ws = CUR - wl; int in_ctx = (ws >= 3 && !memcmp(B + ws - 3, "in:", 3));
    POP_N = 0; POP_SEL = 0; POP_WS = ws;
    if (in_ctx) {
        for (k = 0; ax_in_modules[k].name && POP_N < 10; k++) if (ax_prefix_ci(w, ax_in_modules[k].name)) { snprintf(POP_NAME[POP_N], 64, "%s", ax_in_modules[k].name); snprintf(POP_INS[POP_N], 200, "%s", ax_in_modules[k].name); snprintf(POP_HELP[POP_N], 240, "%s", ax_in_modules[k].help); POP_N++; }
        { DIR *d = opendir(INC_DIR); struct dirent *e;
          if (d) { while ((e = readdir(d)) && POP_N < 10) { size_t ln = strlen(e->d_name); char nm[64]; if (ln < 5 || strcmp(e->d_name + ln - 4, ".bin") || ln - 4 >= 63) continue; memcpy(nm, e->d_name, ln - 4); nm[ln - 4] = 0; if (nm[0] == '_' || !ax_prefix_ci(w, nm)) continue; { int j, dup = 0; for (j = 0; j < POP_N; j++) if (!strcmp(POP_NAME[j], nm)) dup = 1; if (dup) continue; } snprintf(POP_NAME[POP_N], 64, "%s", nm); snprintf(POP_INS[POP_N], 200, "%s", nm); snprintf(POP_HELP[POP_N], 240, "package (inc/%s.bin)", nm); POP_N++; } closedir(d); } }
    } else if (wl > 0) {
        for (k = 0; ax_hints[k].name && POP_N < 10; k++) if (ax_prefix_ci(w, ax_hints[k].name) && strcmp(w, ax_hints[k].name)) { snprintf(POP_NAME[POP_N], 64, "%s", ax_hints[k].name); snprintf(POP_INS[POP_N], 200, "%s", ax_hints[k].insert); snprintf(POP_HELP[POP_N], 240, "%s", ax_hints[k].help); POP_N++; }
        for (k = 0; k < NSYM && POP_N < 10; k++) if (ax_prefix_ci(w, SYM[k]) && strcmp(w, SYM[k])) { int j, dup = 0; for (j = 0; j < POP_N; j++) if (!strcmp(POP_NAME[j], SYM[k])) dup = 1; if (dup) continue; snprintf(POP_NAME[POP_N], 64, "%s", SYM[k]); snprintf(POP_INS[POP_N], 200, "%s", SYM[k]); snprintf(POP_HELP[POP_N], 240, "your variable / function"); POP_N++; }
    }
    POP_ON = POP_N > 0;
    if (POP_ON && POP_N == 1) { /* single match: leave the popup so Enter / Tab accepts */ }
}
static void accept_complete(void) {
    char tmp[600]; size_t t = 0, i; int l, ind, caret = -1; const char *s = POP_INS[POP_SEL];
    l = line_of(CUR); ind = line_indent(l);
    for (i = 0; s[i] && t < 560; i++) {
        if (s[i] == '(' && caret < 0) caret = (int)t + 1;
        tmp[t++] = s[i];
        if (s[i] == '\n') { int k; for (k = 0; k < ind && t < 580; k++) tmp[t++] = ' '; }
    }
    undo_save(2); replace_range(POP_WS, CUR, tmp, t); CUR = POP_WS + (caret >= 0 ? (size_t)caret : t); HASSEL = 0; POP_ON = 0; LASTKIND = 0; WANT = -1;
    if (t > 0 && tmp[t - 1] == ':' && !strncmp(tmp, "in:", 3)) do_complete();           /* after "in:" show the modules */
}
char *CLIPTXT; size_t CLIPLEN;
static void copy_sel(int cut) {
    static char *CLIP; static size_t CL; size_t a, b;
    if (!HASSEL) return; sel_range(&a, &b); if (a == b) return;
    free(CLIP); CL = b - a; CLIP = malloc(CL + 1); memcpy(CLIP, B + a, CL); CLIP[CL] = 0;
    { /* system clipboard through the terminal (OSC 52) */
        static const char tb[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"; SB s = { 0, 0, 0 }; size_t i;
        sb_s(&s, "\x1b]52;c;");
        for (i = 0; i < CL; i += 3) { unsigned v = (unsigned char)CLIP[i] << 16 | (i + 1 < CL ? (unsigned char)CLIP[i + 1] << 8 : 0) | (i + 2 < CL ? (unsigned char)CLIP[i + 2] : 0); char o[4] = { tb[(v >> 18) & 63], tb[(v >> 12) & 63], i + 1 < CL ? tb[(v >> 6) & 63] : '=', i + 2 < CL ? tb[v & 63] : '=' }; sb_add(&s, o, 4); }
        sb_s(&s, "\x07"); if (CL < 100000) term_write(s.p, s.n); free(s.p); }
    if (cut) { undo_save(2); delete_sel(); }
    msg(cut ? "cut %zu bytes" : "copied %zu bytes", CL);
    /* keep the clipboard text for Ctrl-V */
    free(CLIPTXT); CLIPTXT = CLIP; CLIPLEN = CL; CLIP = 0;
}

static void move_vert(int dl, int ext) {
    int l = line_of(CUR), nl; build_ls();
    if (WANT < 0) WANT = dispcol(l, CUR);
    nl = l + dl; if (nl < 0) { set_cur(0, ext); WANT = -1; return; } if (nl >= NL) { set_cur(N, ext); WANT = -1; return; }
    set_cur(off_at_col(nl, WANT), ext);
}
static void next_error(void) {
    int cl = line_of(CUR) + 1, i, best = -1;
    if (CHKDIRTY) recheck();
    for (i = 0; i < NDG; i++) if (!DG[i].sev && DG[i].line > cl && (best < 0 || DG[i].line < DG[best].line)) best = i;
    if (best < 0) for (i = 0; i < NDG; i++) if (!DG[i].sev && (best < 0 || DG[i].line < DG[best].line)) best = i;
    if (best < 0) { msg("no errors"); return; }
    goto_line(DG[best].line); msg("error %d: line %d: %s", best + 1, DG[best].line, DG[best].msg);
}
static void edit_key(int k) {
    int ext = (k & K_SH) != 0, base = k & ~K_SH, l;
    if (k >= K_UP && !ext) { if (base == K_UP || base == K_DOWN || base == K_PGUP || base == K_PGDN) { } }
    switch (base) {
        case K_LEFT: if (HASSEL && !ext) { size_t a, b; sel_range(&a, &b); set_cur(a, 0); } else set_cur(u8prev(CUR), ext); WANT = -1; break;
        case K_RIGHT: if (HASSEL && !ext) { size_t a, b; sel_range(&a, &b); set_cur(b, 0); } else set_cur(u8next(CUR), ext); WANT = -1; break;
        case K_UP: move_vert(-1, ext); break; case K_DOWN: move_vert(1, ext); break;
        case K_PGUP: move_vert(-(WIN_H - 8), ext); break; case K_PGDN: move_vert(WIN_H - 8, ext); break;
        case K_HOME: { size_t s0; l = line_of(CUR); s0 = LS[l]; { size_t f = s0; while (f < N && B[f] == ' ') f++; if (CUR != f && f < line_end(l)) s0 = f; } set_cur(s0, ext); WANT = -1; break; }
        case K_END: l = line_of(CUR); set_cur(line_end(l), ext); WANT = -1; break;
        case K_CTRL_HOME: set_cur(0, ext); WANT = -1; break; case K_CTRL_END: set_cur(N, ext); WANT = -1; break;
        case K_CTRL_LEFT: { size_t o = CUR; while (o > 0 && (B[o - 1] == ' ' || B[o - 1] == '\n')) o--; while (o > 0 && B[o - 1] != ' ' && B[o - 1] != '\n') o--; set_cur(o, ext); WANT = -1; break; }
        case K_CTRL_RIGHT: { size_t o = CUR; while (o < N && (B[o] == ' ' || B[o] == '\n')) o++; while (o < N && B[o] != ' ' && B[o] != '\n') o++; set_cur(o, ext); WANT = -1; break; }
        case K_DEL: edit_delete(); break;
        case K_BS: case 8: edit_backspace(); break;
        case '\r': case '\n': edit_enter(); break;
        case K_STAB: { l = line_of(CUR); { size_t s0 = LS[l]; int k2 = 0; while (k2 < 4 && s0 + (size_t)k2 < N && B[s0 + (size_t)k2] == ' ') k2++; if (k2) { undo_save(2); replace_range(s0, s0 + (size_t)k2, "", 0); CUR = CUR >= s0 + (size_t)k2 ? CUR - (size_t)k2 : s0; } } break; }
        case 9: {
            char w[64]; unsigned wl = ax_word_before(B, (unsigned)CUR, w, sizeof w); l = line_of(CUR);
            if (HASSEL) { size_t a, b; int l1, l2, q; sel_range(&a, &b); l1 = line_of(a); l2 = line_of(b); undo_save(2); for (q = l2; q >= l1; q--) { replace_range(LS[q], LS[q], "    ", 4); build_ls(); if (CUR >= LS[q]) CUR += 4; if (ANCH >= LS[q]) ANCH += 4; } break; }
            if (wl > 0 || (CUR >= 3 && !memcmp(B + CUR - 3, "in:", 3))) { do_complete(); if (POP_ON) break; }
            { int c = dispcol(l, CUR), n = 4 - (c % 4); insert_text("    ", (size_t)n, 2); }
            break; }
        case 1: ANCH = 0; CUR = N; HASSEL = 1; break;
        case 3: copy_sel(0); break; case 24: copy_sel(1); break;
        case 22: if (CLIPTXT && CLIPLEN) insert_text(CLIPTXT, CLIPLEN, 2); break;
        case K_PASTE: if (PASTELEN) { size_t i, j = 0; char *t = malloc(PASTELEN + 1); for (i = 0; i < PASTELEN; i++) if (PASTEBUF[i] != '\r') t[j++] = PASTEBUF[i]; insert_text(t, j, 2); free(t); } break;
        case 26: do_undo(); break; case 25: do_redo(); break;
        case 11: { l = line_of(CUR); undo_save(2); { size_t s0 = LS[l], e0 = line_end(l) + (l + 1 < NL ? 1 : 0); if (l + 1 >= NL && s0 > 0) s0--; replace_range(s0, e0, "", 0); CUR = s0 > N ? N : s0; if (CUR < N && l > 0 && s0 > 0 && B[s0 - 1] != '\n') CUR = s0; } HASSEL = 0; WANT = -1; break; }
        case 4: { l = line_of(CUR); { size_t s0 = LS[l], e0 = line_end(l); size_t n = e0 - s0; char *t = malloc(n + 2); t[0] = '\n'; memcpy(t + 1, B + s0, n); undo_save(2); replace_range(e0, e0, t, n + 1); CUR += n + 1; free(t); } HASSEL = 0; break; }
        case 31: toggle_comment(); break;
        case 6: { char q[200]; if (prompt("Find: ", q, sizeof q, HASSEL ? "" : QUERY)) { if (q[0]) snprintf(QUERY, sizeof QUERY, "%s", q); find_next(); } break; }
        case K_F3: find_next(); break;
        case 7: { char q[40]; if (prompt("Go to line: ", q, sizeof q, "") && q[0]) goto_line(atoi(q)); break; }
        default:
            if (base >= 32 && base < K_UP) {
                char e[4]; int el = u8enc((unsigned)base, e);
                if (base == '}') { l = line_of(CUR); { size_t s0 = LS[l]; int all = CUR - s0 >= 4; size_t q; for (q = s0; q < CUR; q++) if (B[q] != ' ') all = 0; if (all && !HASSEL) { undo_save(2); replace_range(CUR - 4, CUR, "", 0); CUR -= 4; } } }
                insert_text(e, (size_t)el, 1);
            }
    }
}

int main(int argc, char **argv) {
    int k;
    setvbuf(stdout, 0, _IONBF, 0);
    if (!find_root(argv[0])) { fputs("aeloxis-ide: cannot find fasmg (looked next to the IDE, in ./linux, ./tc). Set AXROOT=<folder of the Aeloxis package>.\n", stderr); return 1; }
    ensure(0); B[0] = 0;
    ax_pk_read = pk_read_file; ax_ld_read = ld_read_file;
    if (argc > 1) load_into_buffer(argv[1]);
    else { const char *t = "in:os\n\nprint(\"Hello from Aeloxis\")\n"; ensure(strlen(t)); memcpy(B, t, strlen(t)); N = strlen(t); B[N] = 0; MODIFIED = 0; CUR = N; msg("new file - Ctrl-S saves, F5 runs, F1 help"); }
    get_size(); signal(SIGWINCH, on_winch); signal(SIGTERM, on_term); signal(SIGHUP, on_term); signal(SIGPIPE, SIG_IGN);
    if (!isatty(0) || !isatty(1)) { fputs("aeloxis-ide needs a terminal\n", stderr); return 1; }
    term_enter(); atexit(term_leave);
    out_str("Aeloxis IDE - the compiler core is assembly (aeloxis_core.o), fasmg assembles.\nF5 = build and run, F6 = build, F7 = run in the terminal, F1 = all keys.\n");
    for (;;) {
        k = read_key(120);
        if (RESIZED) { RESIZED = 0; get_size(); term_puts("\x1b[2J"); }
        if (k == K_NONE) { if (CHKDIRTY) recheck(); draw(); continue; }
        if (HELP_ON) { HELP_ON = 0; draw(); continue; }
        if (POP_ON) {
            if (k == K_UP) { POP_SEL = (POP_SEL + POP_N - 1) % POP_N; draw(); continue; }
            if (k == K_DOWN || k == 9) { POP_SEL = (POP_SEL + 1) % POP_N; if (k == 9 && POP_N == 1) accept_complete(); draw(); continue; }
            if (k == '\r' || k == '\n') { accept_complete(); CHKDIRTY = 1; draw(); continue; }
            POP_ON = 0; if (k == K_ESC) { draw(); continue; }
        }
        switch (k) {
            case 17: if (confirm_discard()) goto done; break;
            case 19: do_save(0); break;
            case 23: do_save(1); break;
            case 15: { char p[PATH_MAX]; if (confirm_discard() && prompt("Open file: ", p, sizeof p, "") && p[0]) load_into_buffer(p); break; }
            case 14: if (confirm_discard()) { N = 0; B[0] = 0; FNAME[0] = 0; CUR = 0; HASSEL = 0; MODIFIED = 0; LSDIRTY = CLSDIRTY = CHKDIRTY = 1; TOP = LEFT = 0; msg("new file"); } break;
            case K_F1: HELP_ON = 1; break;
            case K_F2: TARGET = (TARGET + 1) % NTG; msg("target: %s", TG[TARGET].name); break;
            case K_F4: ARCH_ = (ARCH_ + 1) % 3; msg("CPU: %s", ARCHN[ARCH_]); break;
            case K_F5: do_run_captured(); CHKDIRTY = 1; break;
            case K_F6: if (do_build()) msg("built %s", OUTFILE); else msg("build failed - see the output"); break;
            case K_F7: do_run_terminal(); break;
            case K_F8: next_error(); break;
            case K_F9: OUTBIG = !OUTBIG; break;
            case K_ESC: HASSEL = 0; break;
            default: { size_t before = N; unsigned long long sum0 = N ^ CUR; edit_key(k); (void)before; (void)sum0; if (MODIFIED) CHKDIRTY = 1; }
        }
        draw();
    }
done:
    term_leave();
    return 0;
}
