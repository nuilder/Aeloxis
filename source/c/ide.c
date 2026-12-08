/* aeloxis_ide.exe  (C, freestanding)
   IDE ทำหน้าที่: แก้ไขโค้ด .axis -> ตรวจโครงสร้าง (Check) -> ส่งให้ core (aeloxisc.exe เขียนด้วย fasm2) แปลเป็น asm
   -> fasmg ประกอบเป็น .bin / .exe / .elf   (IDE ไม่แปลภาษาเอง)
   ไอคอนเป็นทางเลือก: ถ้ามี <root>\icon\icon.ico จะใช้เป็นไอคอนหน้าต่าง ถ้าไม่มีก็ข้ามไป */
#include "winapi.h"
#include "logic.h"
#include "ide/axsema.h"
#include "ide/axhints.h"
#include "ide/axasm.h"
#include "ide/axcolor.h"

#define ID_NEW 1
#define ID_OPEN 2
#define ID_SAVE 3
#define ID_SAVEAS 4
#define ID_CHECK 5
#define ID_BUILD 6
#define ID_TARGET 7
#define ID_EDIT 8
#define ID_OUT 9
#define ID_LIST 10
#define ID_RUN 11
#define ID_THEME 12
#define ID_STATUS 13
#define ID_HELP 14
#define ID_PROJ 15
#define PROJ_W 210
#define LIST_W 230

#define MAXCH   1000000
#define W_(s)   ((const u16 *)L##s)

static HWND g_main, g_edit, g_out, g_combo, g_btn[8], g_list, g_status, g_help, g_proj;
static int g_sym_dirty = 1, g_err_cur = -1;
static int g_theme = 0, g_out_kind = 0, g_last_errs = 0;          /* theme: 0 สว่าง 1 มืด ; out_kind: 0 ปกติ 1 สำเร็จ 2 ผิดพลาด */
static HANDLE g_br_edit, g_br_out, g_br_list, g_br_win;
static char g_lab[300][200];
static int g_ov_lh = 0;           /* ความสูงบรรทัดของช่องโค้ด (วัดตอนวาดสี) */
static unsigned g_optcmd, g_optcl; static int g_optai; static char g_mainrel[200]; static int g_mainq;
static int g_mode = 0;           /* บริบทคำแนะนำ: 0 ปกติ 1 พิมพ์ in 2 หลัง in: 3 ในบล็อก asm64x */
static char g_ins[300][96];      /* ข้อความที่จะแทรกของแต่ละแถวใน list */
static int  g_nins, g_dirty_hint;
static HANDLE g_font, g_ui_font;
static char g_file[300];                 /* path ปัจจุบัน ("" = ยังไม่ตั้งชื่อ) */
static int  g_modified = 0, g_cp = 65001, g_loading = 0;
static char g_root[300];                 /* C:\Aeloxis */
static u16  g_w[MAXCH + 8];              /* ข้อความแบบ UTF-16 (CRLF) */
static u16  g_w2[MAXCH + 8];
static char g_b[3 * MAXCH + 16];         /* ข้อความเป็นไบต์ (LF) */
static char g_log[200000];

/* ---------------------------------------------------------------- helpers */
static int out_kind_of(const char *a) {      /* เดาชนิดข้อความ -> สี (แดง = พลาด, เขียว = สำเร็จ) */
    unsigned i;
    if (!a[0]) return 0;
    if (a[0] == 'C' && a[1] == 'h' && a[2] == 'e' && a[3] == 'c' && a[4] == 'k' && a[5] == ' ' && a[6] == 'p') return 1;
    if ((a[0] == 'B' && a[1] == 'u' && a[2] == 'i') || (a[0] == 'A' && a[1] == 's' && a[2] == 's') || (a[0] == 'R' && a[1] == 'a' && a[2] == 'n')) {
        for (i = 0; a[i]; i++) if (a[i] == 'c' && a[i+1] == 'r' && a[i+2] == 'a' && a[i+3] == 's' && a[i+4] == 'h') return 2;
        return 1;
    }
    for (i = 0; a[i] && i < 400; i++) {
        if ((a[i] == 'e' && a[i+1] == 'r' && a[i+2] == 'r' && a[i+3] == 'o' && a[i+4] == 'r') || (a[i] == 'f' && a[i+1] == 'a' && a[i+2] == 'i' && a[i+3] == 'l') ||
            (a[i] == 'C' && a[i+1] == 'o' && a[i+2] == 'u' && a[i+3] == 'l' && a[i+4] == 'd') || (a[i] == 'n' && a[i+1] == 'e' && a[i+2] == 'e' && a[i+3] == 'd' && a[i+4] == 's')) return 2;
    }
    return 0;
}
static void set_out(const char *a) {      /* แสดงข้อความ (ANSI/UTF-8 จาก tool) ในช่อง output */
    g_out_kind = out_kind_of(a);
    static u16 w[200000]; int n = MultiByteToWideChar(65001, 0, a, -1, w, 199990), i, o = 0;
    static u16 w2[400000];
    if (n <= 0) { w[0] = 0; n = 1; }
    for (i = 0; i < n - 1 && o < 399990; i++) { if (w[i] == '\n' && (i == 0 || w[i-1] != '\r')) w2[o++] = '\r'; w2[o++] = w[i]; }
    w2[o] = 0;
    SetWindowTextW(g_out, w2);
}

static void proj_refresh(void);
static char g_title_file[300];
static void update_title(void) {
    u16 t[400]; int o = 0, i; const char *n = g_file[0] ? g_file : "untitled";
    const u16 *p = W_("Aeloxis IDE - ");
    for (i = 0; p[i]; i++) t[o++] = p[i];
    for (i = 0; n[i] && o < 380; i++) t[o++] = (u8)n[i];     /* ชื่อไฟล์ ASCII/ANSI แบบง่าย */
    if (g_modified) t[o++] = '*';
    t[o] = 0;
    SetWindowTextW(g_main, t);
    { unsigned k; int same = 1; for (k = 0; g_file[k] || g_title_file[k]; k++) if (g_file[k] != g_title_file[k]) { same = 0; break; }
      if (!same) { g_title_file[0] = 0; ael_cat(g_title_file, sizeof g_title_file, g_file); g_sym_dirty = 1; } }
    if (g_proj && !g_loading && g_sym_dirty) proj_refresh();      /* เปิด/บันทึกไฟล์แล้ว รายการ [proj] ต้องเปลี่ยนตาม */
}

static int ask3(const char *a) {            /* ถามบันทึกไหม -> IDYES / IDNO / IDCANCEL */
    u16 w[300]; MultiByteToWideChar(65001, 0, a, -1, w, 300);
    return MessageBoxW(g_main, w, W_("Aeloxis IDE"), 3 | MB_ICONQUESTION);
}
static void say(const char *a, DWORD flags) {
    u16 w[600]; MultiByteToWideChar(65001, 0, a, -1, w, 600);
    MessageBoxW(g_main, w, W_("Aeloxis IDE"), flags);
}

/* ดึงซอร์สจาก editor เป็นไบต์ LF ใน g_b คืนความยาว */
static int get_source(void) {
    int n = GetWindowTextW(g_edit, g_w, MAXCH), i, o = 0, m;
    for (i = 0; i < n; i++) if (g_w[i] != '\r') g_w2[o++] = g_w[i];
    m = WideCharToMultiByte(g_cp, 0, g_w2, o, g_b, (int)sizeof g_b - 1, 0, 0);
    if (m < 0) m = 0;
    g_b[m] = 0;
    return m;
}

static void path_ext(char *dst, unsigned cap, const char *src, const char *ext) {   /* เปลี่ยนนามสกุล */
    unsigned i, dot = 0, n = ael_len(src);
    dst[0] = 0; ael_cat(dst, cap, src);
    for (i = 0; i < n; i++) { if (src[i] == '.') dot = i; if (src[i] == '\\') dot = 0; }
    if (dot) dst[dot] = 0;
    ael_cat(dst, cap, ext);
}

/* ---------------------------------------------------------------- file i/o */
static int do_write(const char *path) {
    int n = get_source(); HANDLE f; DWORD w;
    f = CreateFileA(path, GENERIC_WRITE, 0, 0, CREATE_ALWAYS, 0x80, 0);
    if (f == INVALID_HANDLE) return 0;
    if (n && (!WriteFile(f, g_b, (DWORD)n, &w, 0) || (int)w != n)) { CloseHandle(f); return 0; }
    CloseHandle(f);
    return 1;
}

static int load_file(const char *path) {
    HANDLE f = CreateFileA(path, GENERIC_READ, FILE_SHARE_READ, 0, OPEN_EXISTING, 0, 0);
    DWORD sz, rd = 0, got = 0; int n, i, o = 0, cp = 65001;
    if (f == INVALID_HANDLE) return 0;
    sz = GetFileSize(f, 0);
    if (sz == 0xFFFFFFFFu || sz > MAXCH) { CloseHandle(f); say("File is too large for the editor (max 1 MB).", MB_ICONERROR); return 0; }
    while (got < sz) { if (!ReadFile(f, g_b + got, sz - got, &rd, 0) || !rd) break; got += rd; }
    CloseHandle(f);
    n = (int)got; g_b[n] = 0;
    if (n >= 3 && (u8)g_b[0] == 0xEF && (u8)g_b[1] == 0xBB && (u8)g_b[2] == 0xBF) { for (i = 0; i + 3 <= n; i++) g_b[i] = g_b[i + 3]; n -= 3; }
    i = MultiByteToWideChar(65001, 8 /*MB_ERR_INVALID_CHARS*/, g_b, n, g_w2, MAXCH);
    if (i <= 0 && n > 0) { cp = 0; i = MultiByteToWideChar(0, 0, g_b, n, g_w2, MAXCH); }   /* ไม่ใช่ UTF-8 -> ใช้ code page ระบบ (และเซฟกลับแบบเดิม) */
    if (i < 0) i = 0;
    for (n = 0; n < i && o < MAXCH; n++) { if (g_w2[n] == '\n') g_w[o++] = '\r'; if (g_w2[n] != '\r') g_w[o++] = g_w2[n]; }
    g_w[o] = 0;
    g_cp = cp;
    g_loading = 1;
    SetWindowTextW(g_edit, g_w);
    g_loading = 0;
    g_modified = 0;
    return 1;
}

static int pick_file(int save, char *out, unsigned cap) {
    OPENFILENAMEA o; memset(&o, 0, sizeof o);
    out[0] = 0;
    o.size = sizeof o; o.owner = g_main;
    o.filter = "Aeloxis source (*.axis)\0*.axis\0All files\0*.*\0";
    o.file = out; o.nfile = cap; o.defext = "axis";
    o.flags = 0x800 | 0x8 | (save ? 2 : 0x1000);
    return save ? GetSaveFileNameA(&o) : GetOpenFileNameA(&o);
}

static int confirm_discard(void) {          /* คืน 1 = ไปต่อได้ */
    int r;
    if (!g_modified) return 1;
    r = ask3("Save changes to the current file?");
    if (r == 2) return 0;
    if (r == 6) {
        if (!g_file[0]) { if (!pick_file(1, g_file, sizeof g_file)) { g_file[0] = 0; return 0; } }
        if (!do_write(g_file)) { say("Could not save the file.", MB_ICONERROR); return 0; }
        g_modified = 0;
    }
    return 1;
}

static int cmd_save(int as) {
    char p[300];
    if (as || !g_file[0]) {
        if (!pick_file(1, p, sizeof p)) return 0;
        g_file[0] = 0; ael_cat(g_file, sizeof g_file, p);
    }
    if (!do_write(g_file)) { say("Could not save the file.", MB_ICONERROR); return 0; }
    g_modified = 0; update_title();
    return 1;
}

/* ---------------------------------------------------------------- check */
static void goto_line(int line) {
    long long idx = SendMessageW(g_edit, 0xBB /*EM_LINEINDEX*/, (u64)(line - 1), 0);
    if (idx < 0) return;
    SendMessageW(g_edit, 0xB1 /*EM_SETSEL*/, (u64)idx, idx);
    SendMessageW(g_edit, 0xB7 /*EM_SCROLLCARET*/, 0, 0);
    SetFocus(g_edit);
}

static void put_num(char *t, unsigned cap, int v) {
    char rev[12], num[12]; int r = 0; unsigned k = 0;
    if (!v) rev[r++] = '0';
    while (v) { rev[r++] = (char)('0' + v % 10); v /= 10; }
    while (r) num[k++] = rev[--r];
    num[k] = 0; ael_cat(t, cap, num);
}

/* ตรวจ (lexer+parser+ตัวแปร ใน C) -> คืน 1 = ไม่มี error (warning ไม่ขวาง) */
static void show_err(int idx, int total) {          /* แสดงข้อผิดพลาดทีละตำแหน่ง : บรรทัด + ตัวโค้ดบรรทัดนั้น + จำนวนที่เหลือ */
    static char t[2000]; int ln = ax_diag[idx].line, k, o; const char *p = g_b;
    t[0] = 0;
    ael_cat(t, sizeof t, ax_diag[idx].severity ? "warning line " : "error line ");
    put_num(t, sizeof t, ln); ael_cat(t, sizeof t, ": "); ael_cat(t, sizeof t, ax_diag[idx].msg); ael_cat(t, sizeof t, "\n");
    for (k = 1; k < ln && *p; k++) { while (*p && *p != '\n') p++; if (*p) p++; }
    o = (int)ael_len(t); ael_cat(t, sizeof t, "    ");
    o = (int)ael_len(t); while (*p && *p != '\n' && o < (int)sizeof t - 400) t[o++] = *p++; t[o] = 0;
    if (total > 1) { ael_cat(t, sizeof t, "\n\n(error "); put_num(t, sizeof t, g_err_cur + 1); ael_cat(t, sizeof t, " of "); put_num(t, sizeof t, total);
                     ael_cat(t, sizeof t, " - fix this one first, press F8 for the next)"); }
    set_out(t); goto_line(ln);
}
static int cmd_check(int quiet) {
    int n = get_source(), errs, i, e = 0;
    errs = ax_run(g_b, (unsigned)n, 100000000);
    if (errs) { for (i = 0; i < ax_ndiag; i++) if (ax_diag[i].severity == 0) { g_err_cur = e; e++; if (e == 1) { show_err(i, errs); } } g_err_cur = 0; return 0; }
    g_err_cur = -1;
    if (!quiet) { static char t[300]; t[0] = 0; for (i = 0; i < ax_ndiag; i++) { ael_cat(t, sizeof t, "warning line "); put_num(t, sizeof t, ax_diag[i].line); ael_cat(t, sizeof t, ": "); ael_cat(t, sizeof t, ax_diag[i].msg); ael_cat(t, sizeof t, "\n"); if (ael_len(t) > 200) break; }
                  if (!t[0]) ael_cat(t, sizeof t, "Check passed.\n"); set_out(t); }
    return 1;
}
static void next_error(void) {                       /* F8 : ข้อผิดพลาดถัดไป */
    int n = get_source(), errs, i, e = 0, want;
    errs = ax_run(g_b, (unsigned)n, 100000000);
    if (!errs) { set_out("No errors."); g_err_cur = -1; return; }
    want = (g_err_cur + 1) % errs; g_err_cur = want;
    for (i = 0; i < ax_ndiag; i++) if (ax_diag[i].severity == 0) { if (e == want) { show_err(i, errs); return; } e++; }
}

/* ---- รายการช่วย: ตัวแปรที่มองเห็นที่ caret, ฟังก์ชัน, คำสั่ง (กรองตามคำที่พิมพ์ค้าง) ---- */
static void list_add(const char *label, const char *ins) {
    static u16 w[200];
    if (g_nins >= 300) return;
    MultiByteToWideChar(65001, 0, label, -1, w, 199);
    g_ins[g_nins][0] = 0; ael_cat(g_ins[g_nins], 96, ins);
    {   /* แทรกทีละคำ: ตัดที่ ( ช่องว่าง บรรทัดใหม่ ; ที่เหลือ (อาร์กิวเมนต์ / โครงบล็อก) ผู้ใช้พิมพ์เอง ; "in:" เก็บไว้ครบ */
        char *d = g_ins[g_nins]; unsigned n = 0;
        if (g_mode < 5 && !(d[0] == 'i' && d[1] == 'n' && d[2] == ':' && d[3] == 0)) {
            while (d[n] && d[n] != '(' && d[n] != ' ' && d[n] != '\n' && d[n] != '\t') n++;
            if (n > 1 && d[n-1] == ':' && g_mode != 4) n--;
            if (n) d[n] = 0;
        }
    }
    g_lab[g_nins][0] = 0; ael_cat(g_lab[g_nins], 200, label);
    SendMessageW(g_list, 0x180 /*LB_ADDSTRING*/, 0, (long long)w);
    g_nins++;
}

/* ---- แพ็กเกจ inc (in:py / in:gpu ...) : อ่านจาก <root>\aeloxis\inc\NAME.bin ---- */
static int pk_read_win(const char *name, unsigned char *buf, unsigned cap) {
    char path[340]; HANDLE h; DWORD sz, hi = 0, got = 0;
    path[0] = 0; ael_cat(path, sizeof path, g_root); ael_cat(path, sizeof path, "\\aeloxis\\inc\\"); ael_cat(path, sizeof path, name); ael_cat(path, sizeof path, ".bin");
    h = CreateFileA(path, 0x80000000, 1, 0, 3, 0, 0);
    if (h == INVALID_HANDLE) return -1;
    sz = GetFileSize(h, &hi);
    if (sz == 0xFFFFFFFFu || hi || sz > cap) { CloseHandle(h); return -1; }
    if (!ReadFile(h, buf, sz, &got, 0)) got = 0;
    CloseHandle(h);
    return (int)got;
}
static void pk_list_win(void (*add)(const char *)) {
    char path[340], nm[40]; WIN32_FIND_DATAA fd; HANDLE h; unsigned n;
    path[0] = 0; ael_cat(path, sizeof path, g_root); ael_cat(path, sizeof path, "\\aeloxis\\inc\\*.bin");
    h = FindFirstFileA(path, &fd);
    if (h == INVALID_HANDLE) return;
    do {
        n = ael_len(fd.name);
        if (n > 4 && n < sizeof nm + 4) { unsigned i; for (i = 0; i + 4 < n; i++) nm[i] = ael_lower(fd.name[i]); nm[n - 4] = 0; add(nm); }
    } while (FindNextFileA(h, &fd));
    FindClose(h);
}
static const char *g_pkw;                                  /* คำที่พิมพ์ค้างหลัง in: (ใช้กรองรายชื่อแพ็กเกจ) */
static void pk_add_module(const char *name) {
    char lab[300]; int i, pk;
    for (i = 0; ax_in_modules[i].name; i++) if (ael_len(ax_in_modules[i].name) == ael_len(name) && ax_prefix_ci(name, ax_in_modules[i].name)) return;
    if (!ax_prefix_ci(g_pkw, name)) return;
    pk = ax_pk_find(name, ael_len(name));
    lab[0] = 0; ael_cat(lab, sizeof lab, "in    "); ael_cat(lab, sizeof lab, name); ael_cat(lab, sizeof lab, "  -  package: ");
    ael_cat(lab, sizeof lab, pk >= 0 && ax_pk[pk].desc[0] ? ax_pk[pk].desc : "(inc package)");
    list_add(lab, name);
}
static void tok_name(int tok, char *o, unsigned cap) {
    unsigned l = ax_tok[tok].len, k;
    if (l >= cap) l = cap - 1;
    for (k = 0; k < l; k++) o[k] = ax_src[ax_tok[tok].start + k];
    o[l] = 0;
}

static void set_text_a(HWND h, const char *a) {       /* ข้อความ ASCII/UTF-8 สั้น ๆ -> control */
    static u16 w[400]; int n = MultiByteToWideChar(65001, 0, a, -1, w, 399);
    if (n <= 0) w[0] = 0;
    SetWindowTextW(h, w);
}
static char g_first_err[200];
static void update_status(void) {
    char t[300]; int caret = 0, line, col; u32 a = 0, b = 0; long long li;
    SendMessageW(g_edit, 0xB0 /*EM_GETSEL*/, (u64)&a, (long long)&b);
    caret = (int)a;
    line = (int)SendMessageW(g_edit, 0xC9 /*EM_LINEFROMCHAR*/, (u64)caret, 0);
    li = SendMessageW(g_edit, 0xBB /*EM_LINEINDEX*/, (u64)line, 0);
    col = caret - (int)li + 1;
    t[0] = 0; ael_cat(t, sizeof t, " Ln "); put_num(t, sizeof t, line + 1); ael_cat(t, sizeof t, ", Col "); put_num(t, sizeof t, col);
    ael_cat(t, sizeof t, "   |   ");
    ael_cat(t, sizeof t, ax_uses_lib ? "library (.dll / .o / .obj)" : !ax_uses_os ? "OS-free (.bin .efi .sys .rom .img)" : ax_os_only == 2 ? "in:linux (.elf)" : ax_os_only == 3 ? "in:windows (.exe / Run)" : "in:os (.exe / .elf / Run)");
    ael_cat(t, sizeof t, "   |   ");
    if (g_last_errs) { put_num(t, sizeof t, g_last_errs); ael_cat(t, sizeof t, g_last_errs == 1 ? " error" : " errors"); } else ael_cat(t, sizeof t, "no errors");
    set_text_a(g_status, t);
}
#define C_RGB(r, g, b) ((u32)((r) | ((g) << 8) | ((b) << 16)))
static void apply_theme(void) {
    if (g_br_edit) DeleteObject(g_br_edit);
    if (g_br_out) DeleteObject(g_br_out);
    if (g_br_list) DeleteObject(g_br_list);
    if (g_br_win) DeleteObject(g_br_win);
    g_br_win = CreateSolidBrush(g_theme ? C_RGB(45, 45, 48) : C_RGB(234, 239, 255));
    if (g_theme) { g_br_edit = CreateSolidBrush(C_RGB(30, 30, 30)); g_br_out = CreateSolidBrush(C_RGB(37, 37, 38)); g_br_list = CreateSolidBrush(C_RGB(45, 45, 48)); }
    else         { g_br_edit = CreateSolidBrush(C_RGB(255, 255, 255)); g_br_out = CreateSolidBrush(C_RGB(241, 244, 255)); g_br_list = CreateSolidBrush(C_RGB(246, 248, 255)); }
    InvalidateRect(g_edit, 0, 1); InvalidateRect(g_out, 0, 1); InvalidateRect(g_list, 0, 1); InvalidateRect(g_main, 0, 1); InvalidateRect(g_status, 0, 1); InvalidateRect(g_help, 0, 1);
}
static int g_pop = 0, g_wlen = 0, g_force = 0, g_ed_top = 40;     /* popup แสดงอยู่?  ความยาวคำที่พิมพ์ค้าง (ตัวอักษร) */

static void hide_popup(void) { if (g_pop) { ShowWindow(g_list, 0); g_pop = 0; } }

static void show_help_for_sel(void) {
    int sel = (int)SendMessageW(g_list, 0x188 /*LB_GETCURSEL*/, 0, 0);
    if (sel >= 0 && sel < g_nins) { static char hl[220]; hl[0] = 0; ael_cat(hl, sizeof hl, " "); ael_cat(hl, sizeof hl, g_lab[sel]); set_text_a(g_help, hl); }
}

/* แสดง popup ที่ตำแหน่งคำที่กำลังพิมพ์ (ใต้บรรทัด ; ถ้าล้นจอให้ขึ้นเหนือบรรทัด) */
static void show_popup(int word_start) {
    RECT_ rc; long long pos; int x, y, ih, rows, W = 560, H, px, py, lh; POINT_ pt;
    if (g_nins <= 0) { hide_popup(); return; }
    pos = SendMessageW(g_edit, 0xD6 /*EM_POSFROMCHAR*/, (u64)word_start, 0);
    x = (short)(pos & 0xFFFF); y = (short)((pos >> 16) & 0xFFFF);
    ih = (int)SendMessageW(g_list, 0x1A1 /*LB_GETITEMHEIGHT*/, 0, 0); if (ih < 22) ih = 22;
    rows = g_nins < 8 ? g_nins : 8; H = rows * ih + 8;
    lh = g_ov_lh > 8 ? g_ov_lh : 22;                                   /* ความสูงบรรทัดจริงของช่องโค้ด */
    pt.x = x; pt.y = y;
    ClientToScreen(g_edit, &pt); ScreenToClient(g_main, &pt);          /* พิกัดช่องโค้ด -> พิกัดหน้าต่างหลัก (รวมขอบ/ตำแหน่งจริง) */
    GetClientRect(g_main, &rc);
    px = pt.x; py = pt.y + lh;                                         /* ใต้บรรทัดที่พิมพ์พอดี ตรงกับต้นคำ */
    if (px + W > rc.r) px = rc.r - W; if (px < 0) px = 0;
    if (py + H > rc.b - 30) py = pt.y - H;                             /* ไม่พอที่ข้างล่าง -> ขึ้นเหนือบรรทัด */
    if (py < g_ed_top) py = g_ed_top;
    MoveWindow(g_list, px, py, W, H, 1);
    SendMessageW(g_list, 0x186 /*LB_SETCURSEL*/, 0, 0);
    ShowWindow(g_list, 5);
    g_pop = 1;
}

/* คำแนะนำการใช้คำสั่ง: caret อยู่ในวงเล็บของคำสั่งอะไร -> บอกรูปแบบ + ตัวที่เท่าไร */
static int call_tip(const char *line, unsigned n, char *out, unsigned cap) {
    int depth = 0, args = 0; int i, e; char name[48]; unsigned nl = 0, k;
    for (i = (int)n - 1; i >= 0; i--) {
        char c = line[i];
        if (c == '"' || c == '\'') return 0;
        if (c == ')') depth++;
        else if (c == '(') { if (depth == 0) break; depth--; }
        else if (c == ',' && depth == 0) args++;
    }
    if (i < 0) return 0;
    e = i;
    while (i > 0 && ((line[i-1] >= 'a' && line[i-1] <= 'z') || (line[i-1] >= 'A' && line[i-1] <= 'Z') || (line[i-1] >= '0' && line[i-1] <= '9') || line[i-1] == '_')) i--;
    for (k = 0; i + (int)k < e && nl + 1 < sizeof name; k++) name[nl++] = line[i + k];
    name[nl] = 0;
    if (!nl) return 0;
    out[0] = 0;
    for (k = 0; ax_hints[k].name; k++) {
        unsigned L = ael_len(ax_hints[k].name);
        if (L == nl && ax_prefix_ci(name, ax_hints[k].name) && ax_hints[k].insert[L] == '(') {
            ael_cat(out, cap, " "); ael_cat(out, cap, ax_hints[k].insert); ael_cat(out, cap, "   -   "); ael_cat(out, cap, ax_hints[k].help);
            ael_cat(out, cap, "      [now at argument "); put_num(out, cap, args + 1); ael_cat(out, cap, "]");
            return 1;
        }
    }
    for (k = 0; (int)k < ax_npkc; k++) {                   /* คำสั่งจากแพ็กเกจ inc */
        if (ax_pkc[k].nargs < 0 || !ax_pk_active[ax_pkc[k].pk] || ael_len(ax_pkc[k].name) != nl || !ax_prefix_ci(name, ax_pkc[k].name)) continue;
        ael_cat(out, cap, " "); ael_cat(out, cap, ax_pkc[k].insert); ael_cat(out, cap, "   -   "); ael_cat(out, cap, ax_pkc[k].help);
        ael_cat(out, cap, "      [now at argument "); put_num(out, cap, args + 1); ael_cat(out, cap, "]");
        return 1;
    }
    for (k = 0; (int)k < ax_nfuncs; k++) {                 /* ฟังก์ชันของผู้ใช้: แสดงชื่อพารามิเตอร์ */
        int f = ax_funcs[k]; char fn[48]; int p, first = 1;
        tok_name(ax_node[f].tok, fn, sizeof fn);
        if (!ax_prefix_ci(name, fn) || ael_len(fn) != nl) continue;
        ael_cat(out, cap, " "); ael_cat(out, cap, fn); ael_cat(out, cap, "(");
        for (p = ax_node[f].list; p; p = ax_node[p].next) { char pn[48]; tok_name(ax_node[p].tok, pn, sizeof pn); if (!first) ael_cat(out, cap, ", "); first = 0; ael_cat(out, cap, pn); }
        ael_cat(out, cap, ")   -   your function      [now at argument "); put_num(out, cap, args + 1); ael_cat(out, cap, "]");
        return 1;
    }
    return 0;
}

static void file_dir(char *out, unsigned cap, const char *file);
static void refresh_hints(void) {
    int n, caret = 0, line, i, wstart; char word[48], lab[160], nm[48]; static char tip[300];
    u32 selA = 0, selB = 0; unsigned lb = 0, lc = 0;
    g_dirty_hint = 0;
    n = get_source();
    SendMessageW(g_edit, 0xB0 /*EM_GETSEL*/, (u64)&selA, (long long)&selB);
    caret = (int)selA;                                   /* ตำแหน่งใน UTF-16 (ใช้นับบรรทัด) */
    line = (int)SendMessageW(g_edit, 0xC9 /*EM_LINEFROMCHAR*/, (u64)caret, 0) + 1;
    g_last_errs = ax_run(g_b, (unsigned)n, line);
    g_first_err[0] = 0;
    if (g_last_errs) { int k; for (k = 0; k < ax_ndiag; k++) if (ax_diag[k].severity == 0) {
        ael_cat(g_first_err, sizeof g_first_err, " error line "); put_num(g_first_err, sizeof g_first_err, ax_diag[k].line); ael_cat(g_first_err, sizeof g_first_err, ": "); ael_cat(g_first_err, sizeof g_first_err, ax_diag[k].msg); break; } }
    else if (g_out_kind == 2) set_out("");                  /* แก้โค้ดจนผ่านแล้ว: ล้างข้อความ error เก่า */
    update_status();
    word[0] = 0; g_mode = 0;
    {   /* คำที่พิมพ์ค้าง: หาจากบรรทัดของ caret */
        long long li = SendMessageW(g_edit, 0xBB, (u64)(line - 1), 0), off = caret - li; int ln = 1;
        while (lb < (unsigned)n && ln < line) { if (g_b[lb] == '\n') ln++; lb++; }
        {   /* off = จำนวนตัวอักษร UTF-16 ในบรรทัด ; g_b เป็น UTF-8 -> เดินทีละอักขระ (ไทย = 1 หน่วย / 3 ไบต์) แล้วนับไบต์ */
            long long units = 0;
            while (units < off && lb + lc < (unsigned)n && g_b[lb + lc] != '\n') {
                u8 c = (u8)g_b[lb + lc]; unsigned L = c < 0x80 ? 1 : c < 0xE0 ? 2 : c < 0xF0 ? 3 : 4;
                if (lb + lc + L > (unsigned)n) L = (unsigned)n - lb - lc;
                lc += L; units += (L == 4) ? 2 : 1;           /* 4 ไบต์ = surrogate pair = 2 หน่วย */
            }
        }
        ax_word_before(g_b + lb, lc, word, sizeof word);
        {   /* บริบท: 3 = อยู่ในบล็อก asm64x ; 1 = พิมพ์ "in" อยู่ ; 2 = หลัง "in:" หรือ "in." (บอกชื่อโมดูลถัดไป) */
            unsigned q = 0, tl, z, o = 0;
            while (q < lc && (g_b[lb + q] == ' ' || g_b[lb + q] == '\t')) q++;
            tl = lc - q;
            if (ax_in_asm_block(g_b, lb + lc)) {
                unsigned e = lc;
                g_mode = 3;
                while (e > 0 && ((ael_lower(g_b[lb + e - 1]) >= 'a' && ael_lower(g_b[lb + e - 1]) <= 'z') || (g_b[lb + e - 1] >= '0' && g_b[lb + e - 1] <= '9') || g_b[lb + e - 1] == '_' || g_b[lb + e - 1] == '$' || g_b[lb + e - 1] == '@' || g_b[lb + e - 1] == '.')) e--;
                for (z = e; z < lc && o + 1 < sizeof word; z++) word[o++] = g_b[lb + z]; word[o] = 0;
            } else if (tl >= 2 && ael_lower(g_b[lb + q]) == 'i' && ael_lower(g_b[lb + q + 1]) == 'n') {
                if (tl == 2) { g_mode = 1; word[0] = 'i'; word[1] = 'n'; word[2] = 0; }
                else if (g_b[lb + q + 2] == ':' || g_b[lb + q + 2] == '.') {
                    int ok = 1;
                    for (z = q + 3; z < lc; z++) { char ch = ael_lower(g_b[lb + z]); if (ch < 'a' || ch > 'z') ok = 0; }
                    if (ok) { g_mode = 2; for (z = q + 3; z < lc && o + 1 < sizeof word; z++) word[o++] = g_b[lb + z]; word[o] = 0; }
                }
            }
        }
    }
    {   /* pub x = main:pre:folder:file('axis') : หลัง main: บอก pre / โฟลเดอร์ / ไฟล์ (g_mode 5) , ในวงเล็บ = นามสกุล (g_mode 6) */
        unsigned ws, z, o = 0; int inp = 0;
        if (g_mode == 0 && ax_main_ctx(g_b + lb, lc, g_mainrel, sizeof g_mainrel, &ws, &inp)) {
            g_mode = inp ? 6 : 5; word[0] = 0;
            for (z = ws; z < lc && o + 1 < sizeof word; z++) word[o++] = g_b[lb + z];
            word[o] = 0; g_mainq = (inp && ws > 0 && g_b[lb + ws - 1] == '\'');
        }
    }
    {   /* ในเครื่องหมาย ' ของคำสั่งที่มี opt -> บอกค่าที่ใช้ได้ (g_mode 4) */
        unsigned cs, cl, ws, z, o = 0; int ai = 0;
        if (g_mode == 0 && ax_opt_ctx(g_b + lb, lc, &cs, &cl, &ws, &ai) && ax_opt_count(g_b + lb + cs, cl) > 0) {
            g_mode = 4; word[0] = 0;
            for (z = ws; z < lc && o + 1 < sizeof word; z++) word[o++] = g_b[lb + z];
            word[o] = 0; g_optcmd = lb + cs; g_optcl = cl; g_optai = ai;
        }
    }
    g_wlen = (int)ael_len(word);
    wstart = caret - g_wlen;
    SendMessageW(g_list, 0x184 /*LB_RESETCONTENT*/, 0, 0);
    g_nins = 0;
    if (g_mode == 1) {
        list_add("cmd   in:  -  load a module: in:os  in:cpu  in:time ...", "in:");
    } else if (g_mode == 2) {
        for (i = 0; ax_in_modules[i].name; i++) {
            if (!ax_prefix_ci(word, ax_in_modules[i].name)) continue;
            lab[0] = 0; ael_cat(lab, sizeof lab, "in    "); ael_cat(lab, sizeof lab, ax_in_modules[i].name); ael_cat(lab, sizeof lab, "  -  "); ael_cat(lab, sizeof lab, ax_in_modules[i].help);
            list_add(lab, ax_in_modules[i].name);
        }
        g_pkw = word; if (ax_pk_list) ax_pk_list(pk_add_module);
    } else if (g_mode == 6) {
        if (ax_prefix_ci(word, "axis")) { list_add("ext   axis  -  an Aeloxis source file", g_mainq ? "axis')" : "'axis')"); }
    } else if (g_mode == 5) {
        if (ax_prefix_ci(word, "pre")) list_add("pre   pre  -  go back one folder (..)", "pre:");
        {   static char pat[400]; WIN32_FIND_DATAA fd; HANDLE h; int pass;
            file_dir(pat, sizeof pat, g_file); ael_cat(pat, sizeof pat, g_mainrel); ael_cat(pat, sizeof pat, "*");
            for (pass = 0; pass < 2; pass++) {
                h = FindFirstFileA(pat, &fd);
                if (h == INVALID_HANDLE) break;
                do {
                    int isdir = (fd.attr & 0x10) != 0; unsigned L = ael_len(fd.name); char ins[96], lb2[160];
                    if (isdir != (pass == 0) || L > 60 || fd.name[0] == '.') continue;
                    if (!isdir) { if (!(L > 5 && fd.name[L-5] == '.' && fd.name[L-4] == 'a' && fd.name[L-3] == 'x' && fd.name[L-2] == 'i' && fd.name[L-1] == 's')) continue; }
                    ins[0] = 0; ael_cat(ins, sizeof ins, fd.name); if (!isdir) ins[L-5] = 0;
                    if (!ax_prefix_ci(word, ins)) continue;
                    lb2[0] = 0; ael_cat(lb2, sizeof lb2, isdir ? "folder " : "file   "); ael_cat(lb2, sizeof lb2, ins); ael_cat(lb2, sizeof lb2, isdir ? "  -  open this folder next" : "  -  the file to build in");
                    ael_cat(ins, sizeof ins, isdir ? ":" : "('axis')");
                    list_add(lb2, ins);
                } while (FindNextFileA(h, &fd));
                FindClose(h);
            }
        }
    } else if (g_mode == 4) {
        {   int r = ax_opt_nth_range(g_b + g_optcmd, g_optcl, g_optai);
            if (r >= 0 && ax_prefix_ci(word, ax_opt[r].word)) {
                lab[0] = 0; ael_cat(lab, sizeof lab, "value "); ael_cat(lab, sizeof lab, ax_opt[r].word); ael_cat(lab, sizeof lab, "NUMBER  -  a whole number ");
                put_num(lab, sizeof lab, ax_opt[r].rmin); ael_cat(lab, sizeof lab, ".."); put_num(lab, sizeof lab, ax_opt[r].rmax);
                list_add(lab, ax_opt[r].word);
            }
        }
        for (i = 0; i < ax_nopt; i++) {
            if (ax_opt[i].range) continue;
            if (!ax_pk_active[ax_opt[i].pk] || !ax_prefix_ci(word, ax_opt[i].word)) continue;
            { unsigned k; int same = 1; for (k = 0; k < g_optcl; k++) if (ax_opt[i].cmd[k] != g_b[g_optcmd + k]) { same = 0; break; } if (!same || ax_opt[i].cmd[g_optcl]) continue; }
            lab[0] = 0; ael_cat(lab, sizeof lab, "value "); ael_cat(lab, sizeof lab, ax_opt[i].word);
            list_add(lab, ax_opt[i].word);
        }
    } else if (g_mode == 3) {
        if (g_wlen > 0 || g_force) {
            if (word[0] == '$') {
                for (i = 0; i < ax_nvars; i++) {
                    char dn[56]; tok_name(ax_vars[i].tok, nm, sizeof nm);
                    dn[0] = '$'; dn[1] = 0; ael_cat(dn, sizeof dn, nm);
                    if (!ax_prefix_ci(word, dn)) continue;
                    lab[0] = 0; ael_cat(lab, sizeof lab, "var   "); ael_cat(lab, sizeof lab, dn); ael_cat(lab, sizeof lab, "  -  your variable (use as [");  ael_cat(lab, sizeof lab, dn); ael_cat(lab, sizeof lab, "])");
                    list_add(lab, dn);
                }
            } else {
                for (i = 0; ax_asm_items[i].name; i++) {
                    char ins[40];
                    if (!ax_prefix_ci(word, ax_asm_items[i].name)) continue;
                    lab[0] = 0; ael_cat(lab, sizeof lab, "asm   "); ael_cat(lab, sizeof lab, ax_asm_items[i].help);
                    ins[0] = 0; ael_cat(ins, sizeof ins, ax_asm_items[i].name); ael_cat(ins, sizeof ins, " ");
                    list_add(lab, ins);
                }
                for (i = 0; ax_asm_regs[i]; i++) {
                    if (g_wlen < 2 || !ax_prefix_ci(word, ax_asm_regs[i])) continue;
                    lab[0] = 0; ael_cat(lab, sizeof lab, "reg   "); ael_cat(lab, sizeof lab, ax_asm_regs[i]);
                    list_add(lab, ax_asm_regs[i]);
                }
                for (i = 0; i < ax_nvars && g_wlen == 0; i++) { }
            }
        }
    } else if (g_wlen > 0 || g_force) {
        for (i = 0; i < ax_nvars; i++) {
            tok_name(ax_vars[i].tok, nm, sizeof nm);
            if (!ax_prefix_ci(word, nm)) continue;
            lab[0] = 0; ael_cat(lab, sizeof lab, "var   "); ael_cat(lab, sizeof lab, nm);
            if (ax_vars[i].flags & VF_CONST) ael_cat(lab, sizeof lab, "  (con - read only)");
            if (ax_vars[i].state == ST_NLDEL) ael_cat(lab, sizeof lab, "  (holds nldel)");
            list_add(lab, nm);
        }
        for (i = 0; i < ax_nfuncs; i++) {
            char ins[96]; int p, first = 1;
            tok_name(ax_node[ax_funcs[i]].tok, nm, sizeof nm);
            if (!ax_prefix_ci(word, nm)) continue;
            lab[0] = 0; ael_cat(lab, sizeof lab, "func  "); ael_cat(lab, sizeof lab, nm); ael_cat(lab, sizeof lab, "(");
            ins[0] = 0; ael_cat(ins, sizeof ins, nm); ael_cat(ins, sizeof ins, "(");
            for (p = ax_node[ax_funcs[i]].list; p; p = ax_node[p].next) { char pn[48]; tok_name(ax_node[p].tok, pn, sizeof pn); if (!first) { ael_cat(lab, sizeof lab, ", "); ael_cat(ins, sizeof ins, ", "); } first = 0; ael_cat(lab, sizeof lab, pn); ael_cat(ins, sizeof ins, pn); }
            ael_cat(lab, sizeof lab, ")"); ael_cat(ins, sizeof ins, ")");
            list_add(lab, ins);
        }
        for (i = 0; ax_hints[i].name; i++) {
            if (ax_hints[i].name[0] == 'i' && ax_hints[i].name[1] == 'n' && ax_hints[i].name[2] == ':') continue;      /* in:xxx ไปอยู่ในลำดับขั้นของ in แล้ว */
            if (!ax_prefix_ci(word, ax_hints[i].name)) continue;
            lab[0] = 0; ael_cat(lab, sizeof lab, "cmd   "); ael_cat(lab, sizeof lab, ax_hints[i].name); ael_cat(lab, sizeof lab, "  -  "); ael_cat(lab, sizeof lab, ax_hints[i].help);
            list_add(lab, ax_hints[i].insert);
        }
        for (i = 0; i < ax_npkc; i++) {
            if (ax_pkc[i].nargs < 0 || !ax_pk_active[ax_pkc[i].pk] || !ax_prefix_ci(word, ax_pkc[i].name)) continue;
            lab[0] = 0; ael_cat(lab, sizeof lab, "cmd   "); ael_cat(lab, sizeof lab, ax_pkc[i].insert); ael_cat(lab, sizeof lab, "  -  "); ael_cat(lab, sizeof lab, ax_pkc[i].help);
            list_add(lab, ax_pkc[i].insert);
        }
    }
    g_force = 0;
    /* ซ่อนถ้าไม่มีอะไรให้เลือก หรือ คำที่พิมพ์ครบตรงกับตัวเดียวพอดีแล้ว */
    if (g_nins == 1 && g_wlen > 0 && ax_prefix_ci(word, g_ins[0]) && ael_len(g_ins[0]) == (unsigned)g_wlen) g_nins = 0;
    if (g_nins > 0) { show_popup(wstart); show_help_for_sel(); }
    else {
        hide_popup();
        tip[0] = 0;
        if (g_first_err[0]) set_text_a(g_help, g_first_err);
        else if (call_tip(g_b + lb, lc, tip, sizeof tip)) set_text_a(g_help, tip);
        else set_text_a(g_help, " Tab = accept suggestion   Ctrl+Space = suggestions   F5 Build   F6 Run   F7 Run in console   F8 next error   Ctrl+S Save");
    }
}
static void insert_selected(void) {
    static u16 w[200], w2[400]; int sel = (int)SendMessageW(g_list, 0x188 /*LB_GETCURSEL*/, 0, 0), i, o = 0, m, ps = -1, pe = -1; u32 a = 0, b = 0;
    if (sel < 0 || sel >= g_nins) return;
    m = MultiByteToWideChar(65001, 0, g_ins[sel], -1, w, 199);
    for (i = 0; i < m - 1; i++) {
        if (ps < 0 && w[i] == '(' ) ps = o + 1;                                   /* ตัวแรกในวงเล็บ = ช่องกรอก */
        if (w[i] == '\n') w2[o++] = '\r'; w2[o++] = w[i];
    }
    w2[o] = 0;
    if (ps >= 0) { pe = ps; while (w2[pe] && w2[pe] != ',' && w2[pe] != ')') pe++; if (pe == ps) ps = pe = -1; }
    else if (w2[0] == 'p' && w2[1] == 'u' && w2[2] == 'b' && w2[3] == ' ' ) { ps = 4; pe = 4; while (w2[pe] && w2[pe] != ' ') pe++; }
    else if (w2[0] == 's' && w2[1] == 'c' && w2[2] == 'r' && w2[3] == ' ' ) { ps = 4; pe = 4; while (w2[pe] && w2[pe] != ' ') pe++; }
    SendMessageW(g_edit, 0xB0 /*EM_GETSEL*/, (u64)&a, (long long)&b);
    if (g_wlen > 0 && (int)a >= g_wlen) SendMessageW(g_edit, 0xB1 /*EM_SETSEL*/, (u64)((int)a - g_wlen), (long long)a);   /* แทนที่คำที่พิมพ์ค้าง */
    SendMessageW(g_edit, 0xC2 /*EM_REPLACESEL*/, 1, (long long)w2);
    if (ps >= 0) { int base = (int)((g_wlen > 0 && (int)a >= g_wlen) ? (int)a - g_wlen : (int)a); SendMessageW(g_edit, 0xB1, (u64)(base + ps), (long long)(base + pe)); }
    hide_popup();
    SetFocus(g_edit);
    if (o > 0 && w2[o - 1] == ':') { g_force = 1; refresh_hints(); }        /* หลัง "in:" บอกโมดูลถัดไปทันที */
}

/* ---------------------------------------------------------------- run tools */
static int run_tool(const char *exe, const char *args, const char *out_file, const char *log_file) {
    SECURITY_ATTRIBUTES sa; STARTUPINFOA si; PROCESS_INFORMATION pi; HANDLE hout, hlog, hin; DWORD code = 1;
    static char cmd[1200];
    sa.len = sizeof sa; sa.sd = 0; sa.inherit = 1;
    hlog = CreateFileA(log_file, GENERIC_WRITE, FILE_SHARE_READ, &sa, CREATE_ALWAYS, 0x80, 0);
    hout = out_file ? CreateFileA(out_file, GENERIC_WRITE, 0, &sa, CREATE_ALWAYS, 0x80, 0) : hlog;
    hin  = CreateFileA("NUL", GENERIC_READ, 3, &sa, OPEN_EXISTING, 0, 0);
    if (hlog == INVALID_HANDLE || hout == INVALID_HANDLE) return -1;
    memset(&si, 0, sizeof si); si.cb = sizeof si; si.flags = STARTF_USESTDHANDLES | STARTF_USESHOWWINDOW; si.show = 0;
    si.in = hin; si.out = hout; si.err = hlog;
    cmd[0] = 0; ael_cat(cmd, sizeof cmd, "\""); ael_cat(cmd, sizeof cmd, exe); ael_cat(cmd, sizeof cmd, "\" "); ael_cat(cmd, sizeof cmd, args);
    if (!CreateProcessA(exe, cmd, 0, 0, 1, CREATE_NO_WINDOW, 0, 0, &si, &pi)) {
        CloseHandle(hlog); if (out_file) CloseHandle(hout); if (hin != INVALID_HANDLE) CloseHandle(hin);
        return -2;
    }
    if (WaitForSingleObject(pi.hProcess, 60000) != 0) { code = 0xFFFF; TerminateProcess(pi.hProcess, 1); }
    else GetExitCodeProcess(pi.hProcess, &code);
    CloseHandle(pi.hThread); CloseHandle(pi.hProcess);
    CloseHandle(hlog); if (out_file) CloseHandle(hout); if (hin != INVALID_HANDLE) CloseHandle(hin);
    return (int)code;
}

static int read_log(const char *path) {
    HANDLE f = CreateFileA(path, GENERIC_READ, 3, 0, OPEN_EXISTING, 0, 0); DWORD n = 0;
    g_log[0] = 0;
    if (f == INVALID_HANDLE) return 0;
    ReadFile(f, g_log, sizeof g_log - 1, &n, 0); g_log[n] = 0; CloseHandle(f);
    return (int)n;
}

static char g_outf[320];
static int cmd_build(void) {
    static char core[320], fasmg[320], incdir[320], asmf[320], logf[320], args[900], msgb[1500];
    /* ลำดับในเมนู: 0 bin 1 exe 2 elf 3 asm 4 efi 5 dll 6 .o 7 .obj 8 sys 9 rom 10 img   ->  kind ที่ส่งให้ fasmg (TARGET) */
    static const char *const ext[17] = { ".bin", ".exe", ".elf", ".asm", ".efi", ".dll", ".o", ".obj", ".sys", ".rom", ".img", ".x86.elf", ".x86.exe", ".x86.bin", ".a64.elf", ".a64.bin", ".boot" };
    static const int kind[17] = { 0, 1, 2, -1, 3, 4, 5, 6, 7, 8, 9, 2, 1, 0, 2, 0, 10 };
    int target = (int)SendMessageW(g_combo, 0x147 /*CB_GETCURSEL*/, 0, 0), rc;
    int arch = 0, vt;                                           /* arch: 0 x86-64, 1 x86-32, 2 ARM64 ; vt = ชนิดไฟล์ที่เทียบเท่าในเมนู x86-64 */
    if (target < 0 || target > 16) target = 0;
    if (target == 16) vt = 10;                                  /* BIOS boot image: เหมือน .img ในเรื่องกฎ (ไม่มี OS) */
    else if (target >= 11) { arch = target <= 13 ? 1 : 2; vt = (target == 11 || target == 14) ? 2 : target == 12 ? 1 : 0; } else vt = target;

    if (!cmd_check(1)) return 0;                              /* IDE ตรวจโครงสร้างก่อน */
    if (arch && ax_uses_lib) { set_out("A library (.dll / .o) is only available for x86-64 for now.\nChoose an x86-64 target, or remove the in:py / in:lua / in:c / in:lib line."); return 0; }
    if (arch && ax_uses_cpu) { set_out("in:cpu commands are x86-64 only for now.\nChoose an x86-64 target, or remove the in:cpu line (and the commands that need it)."); return 0; }
    if (arch == 2 && vt == 1) { set_out("ARM64 can be built as a Linux .elf or a raw .bin for now (not a Windows .exe)."); return 0; }
    if (ax_uses_lib && !(vt == 3 || vt == 5 || vt == 6 || vt == 7)) {
        set_out("This program has an in:py / in:lua / in:c line, so it is a library for other languages.\nBuild it as a Windows .dll, a Linux .o (then: ld -shared -o name.so name.o) or a .obj, or choose 'Assembly only'.");
        return 0;
    }
    if (!ax_uses_lib && (vt == 5 || vt == 6 || vt == 7)) {
        set_out("A .dll / .o / .obj needs something to export.\nAdd the line   in:py   (or in:lua / in:c) at the top, then build again.");
        return 0;
    }
    if (ax_uses_os && (vt == 4 || vt == 8 || vt == 9 || vt == 10)) {
        set_out("An .efi / .sys / .rom / .img program runs without an OS.\nRemove the in:os (in:linux / in:windows / in:time) lines, or build a .exe / .elf instead.");
        return 0;
    }
    if (ax_uses_os && vt == 7) { set_out("A .obj cannot use in:os yet.\nBuild a .dll (Windows) or a .o (Linux) instead."); return 0; }
    if (vt == 5 && ax_os_only == 2) { set_out("This program says in:linux, so it cannot be a Windows .dll.\nBuild the Linux .o instead (or use in:os)."); return 0; }
    if (vt == 6 && ax_os_only == 3) { set_out("This program says in:windows, so it cannot be a Linux .o.\nBuild the Windows .dll instead (or use in:os)."); return 0; }
    if ((vt == 1 || vt == 2) && !ax_uses_os) {         /* ไม่มี in:os = โค้ดไม่พึ่ง OS -> สร้างเป็น .exe/.elf ไม่ได้ */
        set_out("This program has no 'in:os' line, so it must not depend on an OS.\nAdd the line   in:os   at the top to build a Windows .exe / Linux .elf,\nor choose 'Raw binary (.bin)' / 'Assembly only'.");
        return 0;
    }
    if (vt == 1 && ax_os_only == 2) { set_out("This program says in:linux, so it cannot be built as a Windows .exe.\nUse in:os (works on both) or build the Linux .elf."); return 0; }
    if (vt == 2 && ax_os_only == 3) { set_out("This program says in:windows, so it cannot be built as a Linux .elf.\nUse in:os (works on both) or build the Windows .exe."); return 0; }
    if (!g_file[0] || g_modified) { if (!cmd_save(0)) return 0; }
    else if (!do_write(g_file)) { say("Could not save the file.", MB_ICONERROR); return 0; }

    core[0] = 0; ael_cat(core, sizeof core, g_root); ael_cat(core, sizeof core, "\\aeloxis\\aeloxisc.exe");
    fasmg[0] = 0; ael_cat(fasmg, sizeof fasmg, g_root); ael_cat(fasmg, sizeof fasmg, "\\aeloxis\\fasmg.exe");
    incdir[0] = 0; ael_cat(incdir, sizeof incdir, g_root); ael_cat(incdir, sizeof incdir, "\\aeloxis\\include");
    if (GetFileAttributesA(core) == INVALID_ATTR || GetFileAttributesA(fasmg) == INVALID_ATTR) {
        say("The Aeloxis core (aeloxisc.exe) or fasmg.exe was not found next to the IDE.\nReinstall Aeloxis.", MB_ICONERROR);
        return 0;
    }
    GetTempPathA(sizeof logf, logf); ael_cat(logf, sizeof logf, "aeloxis-ide.log");
    path_ext(asmf, sizeof asmf, g_file, ".asm");
    path_ext(g_outf, sizeof g_outf, g_file, ext[target]);

    /* 1) ส่งซอร์สให้ core (fasm2) แปลเป็น assembly */
    args[0] = 0; ael_cat(args, sizeof args, (arch == 0 && target != 3) ? "-X \"" : "-S \""); ael_cat(args, sizeof args, g_file); ael_cat(args, sizeof args, "\"");
    rc = run_tool(core, args, asmf, logf);
    read_log(logf);
    if (rc != 0) {
        msgb[0] = 0; ael_cat(msgb, sizeof msgb, "Core could not translate the file:\n");
        ael_cat(msgb, sizeof msgb, rc < 0 ? "(could not start aeloxisc.exe)" : g_log);
        set_out(msgb);
        { /* error line N -> กระโดดไปบรรทัดนั้น */
            const char *p = g_log; int ln = 0;
            while (*p && !(p[0] == 'l' && p[1] == 'i' && p[2] == 'n' && p[3] == 'e' && p[4] == ' ')) p++;
            if (*p) { p += 5; while (*p >= '0' && *p <= '9') ln = ln * 10 + (*p++ - '0'); if (ln) goto_line(ln); }
        }
        return 0;
    }
    if (target == 3) { msgb[0] = 0; ael_cat(msgb, sizeof msgb, "Assembly written:\n"); ael_cat(msgb, sizeof msgb, asmf); set_out(msgb); return 1; }

    /* 2) fasmg ประกอบ assembly เป็นไฟล์ปลายทาง */
    SetEnvironmentVariableA("INCLUDE", incdir);
    args[0] = 0;
    ael_cat(args, sizeof args, "-i \"TARGET="); put_num(args, sizeof args, kind[target]);
    if (arch) { ael_cat(args, sizeof args, "\" -i \"ARCH="); put_num(args, sizeof args, arch); }
    ael_cat(args, sizeof args, "\" \""); ael_cat(args, sizeof args, asmf); ael_cat(args, sizeof args, "\" \""); ael_cat(args, sizeof args, g_outf); ael_cat(args, sizeof args, "\"");
    rc = run_tool(fasmg, args, 0, logf);
    read_log(logf);
    msgb[0] = 0;
    if (rc != 0) { ael_cat(msgb, sizeof msgb, "fasmg failed:\n"); ael_cat(msgb, sizeof msgb, rc < 0 ? "(could not start fasmg.exe)" : g_log); }
    else {
        ael_cat(msgb, sizeof msgb, "Built: "); ael_cat(msgb, sizeof msgb, g_outf);
        if (target == 6) ael_cat(msgb, sizeof msgb, "\n\nLinux library: run   ld -shared -o name.so name.o   then load name.so from Python (ctypes.CDLL) or Lua (ffi.load).");
        else if (target == 5) ael_cat(msgb, sizeof msgb, "\n\nLoad it from Python:  lib = ctypes.CDLL(r\"path\\name.dll\") ; call lib.axis_main() first, then your functions; pub variables: ctypes.c_int64.in_dll(lib, \"name\").");
        else if (target == 14) ael_cat(msgb, sizeof msgb, "\n\nARM64 Linux program: run it on an ARM64 Linux machine (e.g. Raspberry Pi) or with   qemu-aarch64 name.a64.elf");
        else if (target == 11) ael_cat(msgb, sizeof msgb, "\n\n32-bit Linux program (x86-32): numbers are 32-bit here.");
        else if (target == 12) ael_cat(msgb, sizeof msgb, "\n\n32-bit Windows program (x86-32 / PE32): numbers are 32-bit here.");
        else if (target == 16) ael_cat(msgb, sizeof msgb, "\n\nBIOS boot image (your own OS): try it with   qemu-system-x86_64 -drive format=raw,file=name.boot   or write it to a USB stick (Linux: dd, Windows: Rufus in DD mode) and boot a PC in legacy/CSM mode. Not tested on real hardware yet.");
        else if (target == 4) ael_cat(msgb, sizeof msgb, "\n\nUEFI application: copy to  EFI\\BOOT\\BOOTX64.EFI  on a FAT32 USB stick / disk image.");
    }
    set_out(msgb);
    return rc == 0;
}


/* Run: สร้างเป็น .exe (ต้องมี in:os) แล้วรันจริงแบบ "สด" : ไม่บล็อก IDE, ข้อความที่โปรแกรมพิมพ์โผล่ในช่อง output ทันที (timer 80 ms)
   กด Run ซ้ำระหว่างรัน = หยุดโปรแกรม ; F7 = รันในหน้าต่างคอนโซลจริง (โปรแกรมที่รับข้อมูล / in:io / in:ui) */
static HANDLE g_rproc, g_rpipe; static char g_racc[60000]; static int g_rn, g_rrun;
static DWORD g_rcode;
static void run_show(const char *tail) {
    static char m[62000]; m[0] = 0;
    ael_cat(m, sizeof m, g_racc);
    if (tail && tail[0]) ael_cat(m, sizeof m, tail);
    set_out(m);
    SendMessageW(g_out, 0xB1 /*EM_SETSEL*/, 0x7FFFFFFF, 0x7FFFFFFF); SendMessageW(g_out, 0xB7 /*EM_SCROLLCARET*/, 0, 0);
}
static int run_drain(void) {                                /* อ่านที่ค้างในท่อ -> g_racc ; คืน 1 ถ้ามีข้อมูลใหม่ */
    DWORD av = 0, n = 0; int got = 0;
    while (PeekNamedPipe(g_rpipe, 0, 0, 0, &av, 0) && av > 0 && g_rn < (int)sizeof g_racc - 2) {
        DWORD want = av; if ((int)want > (int)sizeof g_racc - 2 - g_rn) want = (DWORD)((int)sizeof g_racc - 2 - g_rn);
        if (!ReadFile(g_rpipe, g_racc + g_rn, want, &n, 0) || n == 0) break;
        g_rn += (int)n; g_racc[g_rn] = 0; got = 1;
    }
    return got;
}
static void run_finish(const char *why) {
    char num[16]; int v, d = 0, t; static char tail[200];
    KillTimer(g_main, 3);
    run_drain();
    for (t = 0; t < g_rn; t++) if (!g_racc[t]) g_racc[t] = '.';
    tail[0] = 0;
    if (why) { ael_cat(tail, sizeof tail, "\n["); ael_cat(tail, sizeof tail, why); ael_cat(tail, sizeof tail, "]"); }
    else { v = (int)g_rcode; if (v < 0) v = -v; do { num[d++] = (char)('0' + v % 10); v /= 10; } while (v && d < 12);
           ael_cat(tail, sizeof tail, "\n[finished, exit code "); if ((int)g_rcode < 0) ael_cat(tail, sizeof tail, "-");
           { int o = (int)ael_len(tail); for (t = d - 1; t >= 0; t--) tail[o++] = num[t]; tail[o] = 0; } ael_cat(tail, sizeof tail, "]"); }
    run_show(tail);
    if (g_rproc) { CloseHandle(g_rproc); g_rproc = 0; }
    if (g_rpipe) { CloseHandle(g_rpipe); g_rpipe = 0; }
    g_rrun = 0;
    SetWindowTextW(g_btn[6], W_("\x25b6 Run (F6)"));
}
static void run_poll(void) {
    if (!g_rrun) return;
    if (run_drain()) { int t; for (t = 0; t < g_rn; t++) if (!g_racc[t]) g_racc[t] = '.'; run_show("\n[running... press Run again to stop]"); }
    if (WaitForSingleObject(g_rproc, 0) == 0) { GetExitCodeProcess(g_rproc, &g_rcode); run_finish(0); }
}
static void cmd_run_console(void) {                         /* F7 : หน้าต่างคอนโซลจริง ใส่ข้อมูลได้ ค้างไว้ให้อ่านจนกดปุ่ม */
    STARTUPINFOA si; PROCESS_INFORMATION pi; static char cmd[1400]; int saved = (int)SendMessageW(g_combo, 0x147, 0, 0), k;
    if (!cmd_check(1)) return;
    if (!ax_uses_os) { set_out("Run needs the line   in:os   at the top."); return; }
    if (ax_os_only == 2) { set_out("This program says in:linux, so it cannot Run on Windows."); return; }
    SendMessageW(g_combo, 0x14E, 1, 0); k = cmd_build(); SendMessageW(g_combo, 0x14E, (u64)(saved < 0 ? 0 : saved), 0);
    if (!k) return;
    memset(&si, 0, sizeof si); si.cb = sizeof si;
    cmd[0] = 0; ael_cat(cmd, sizeof cmd, "cmd.exe /c \"\"\""); ael_cat(cmd, sizeof cmd, g_outf); ael_cat(cmd, sizeof cmd, "\"\" & echo. & echo [finished - press a key to close] & pause >nul\"");
    if (CreateProcessA(0, cmd, 0, 0, 0, 0x10 /*CREATE_NEW_CONSOLE*/, 0, 0, &si, &pi)) { CloseHandle(pi.hThread); CloseHandle(pi.hProcess); set_out("Started in a console window (type input there)."); }
    else set_out("Windows could not start the console window.");
}
static void cmd_run(void) {
    SECURITY_ATTRIBUTES sa; STARTUPINFOA si; PROCESS_INFORMATION pi; HANDLE rd = 0, wr = 0, hin; static char cmd[1400];
    int saved = (int)SendMessageW(g_combo, 0x147, 0, 0), k;
    if (g_rrun) { TerminateProcess(g_rproc, 1); run_finish("stopped"); return; }
    if (!cmd_check(1)) return;
    if (!ax_uses_os) {
        set_out("Run needs the line   in:os   at the top.\nWithout it the program is raw machine code that does not depend on any OS, so Windows cannot run it by itself.\nAdd   in:os   (then Run builds a .exe and starts it), or use Build -> Raw binary (.bin).");
        return;
    }
    if (ax_os_only == 2) { set_out("This program says in:linux, so it cannot Run on Windows.\nUse in:os (works on both) to Run it here."); return; }
    SendMessageW(g_combo, 0x14E, 1, 0);                       /* เลือก Windows program (.exe) */
    k = cmd_build();
    SendMessageW(g_combo, 0x14E, (u64)(saved < 0 ? 0 : saved), 0);
    if (!k) return;                                           /* cmd_build แสดงข้อผิดพลาดไว้แล้ว */
    sa.len = sizeof sa; sa.sd = 0; sa.inherit = 1;
    if (!CreatePipe(&rd, &wr, &sa, 65536)) { set_out("Could not create the output pipe."); return; }
    SetHandleInformation(rd, 1 /*HANDLE_FLAG_INHERIT*/, 0);
    hin = CreateFileA("NUL", GENERIC_READ, 3, &sa, OPEN_EXISTING, 0, 0);
    memset(&si, 0, sizeof si); si.cb = sizeof si; si.flags = STARTF_USESTDHANDLES | STARTF_USESHOWWINDOW; si.show = 0;
    si.in = hin; si.out = wr; si.err = wr;
    cmd[0] = 0; ael_cat(cmd, sizeof cmd, "\""); ael_cat(cmd, sizeof cmd, g_outf); ael_cat(cmd, sizeof cmd, "\"");
    if (!CreateProcessA(g_outf, cmd, 0, 0, 1, CREATE_NO_WINDOW, 0, 0, &si, &pi)) {
        CloseHandle(rd); CloseHandle(wr); if (hin != INVALID_HANDLE) CloseHandle(hin);
        set_out("Windows could not start the program (is antivirus blocking it?)"); return;
    }
    CloseHandle(wr); if (hin != INVALID_HANDLE) CloseHandle(hin); CloseHandle(pi.hThread);
    g_rproc = pi.hProcess; g_rpipe = rd; g_rn = 0; g_racc[0] = 0; g_rrun = 1;
    SetWindowTextW(g_btn[6], W_("\x25a0 Stop (F6)"));
    run_show("[running... press Run again to stop]");
    SetTimer(g_main, 3, 80, 0);
}


/* ---------------------------------------------------------------- สีข้อความ (วาดทับหลังที่ EDIT วาดเสร็จ) */
static WNDPROC_ g_edit_orig;
static u16 g_cw[MAXCH + 8];
static HANDLE g_ov_dc; static HWND g_ov_h; static int g_ov_first, g_ov_a, g_ov_b, g_ov_bottom, g_ov_right;
static const u32 g_pal[2][CL_N] = {
    { 0, C_RGB(0, 128, 0), C_RGB(163, 21, 21), C_RGB(9, 134, 88), C_RGB(0, 0, 230), C_RGB(38, 110, 160), C_RGB(175, 0, 219), C_RGB(121, 94, 38), C_RGB(0, 0, 230), C_RGB(0, 112, 193), C_RGB(0, 112, 193), C_RGB(121, 94, 38) },
    { 0, C_RGB(106, 153, 85), C_RGB(206, 145, 120), C_RGB(181, 206, 168), C_RGB(86, 156, 214), C_RGB(78, 201, 176), C_RGB(197, 134, 192), C_RGB(220, 220, 170), C_RGB(86, 156, 214), C_RGB(156, 220, 254), C_RGB(156, 220, 254), C_RGB(220, 220, 170) } };
static void ov_cb(int start, int len, int cls, int line0) {
    long long pos; int x, y;
    if (line0 < g_ov_first) return;
    if (g_ov_a != g_ov_b && start < g_ov_b && start + len > g_ov_a) return;           /* ส่วนที่เลือกอยู่ ไม่ลงสี */
    if (g_ov_a == g_ov_b && g_ov_a >= start && g_ov_a <= start + len) return;           /* caret อยู่ในคำนี้/ติดคำนี้ : ไม่วาดทับ (กัน caret เพี้ยน) ; ลงสีเมื่อ caret ออกไป */
    pos = SendMessageW(g_ov_h, 0xD6 /*EM_POSFROMCHAR*/, (u64)start, 0);
    x = (short)(pos & 0xFFFF); y = (short)((pos >> 16) & 0xFFFF);
    if (y < 0 || y + g_ov_lh > g_ov_bottom || x > g_ov_right) return;                   /* วาดเฉพาะบรรทัดที่เห็นครบในช่องโค้ด (ห้ามล้นออกนอกช่อง) */
    if (x + len * 2 < 0) return;
    SetTextColor(g_ov_dc, g_pal[g_theme ? 1 : 0][cls]);
    TextOutW(g_ov_dc, x, y, &g_cw[start], len);
}
static void edit_overlay(HWND h) {
    int n, lh = 20, vis; RECT_ rc; HANDLE old; u32 a = 0, b = 0; TEXTMETRIC_ tm;
    n = GetWindowTextW(h, g_cw, MAXCH);
    if (n <= 0) return;
    GetClientRect(h, &rc);
    g_ov_h = h; g_ov_dc = GetDC(h);
    if (!g_ov_dc) return;
    old = SelectObject(g_ov_dc, g_font);
    if (GetTextMetricsW(g_ov_dc, &tm) && tm.h > 4) lh = tm.h + tm.extlead;
    SendMessageW(h, 0xB0 /*EM_GETSEL*/, (u64)&a, (long long)&b);
    g_ov_a = (int)a; g_ov_b = (int)b;
    g_ov_first = (int)SendMessageW(h, 0xCE /*EM_GETFIRSTVISIBLELINE*/, 0, 0);
    g_ov_bottom = rc.b; g_ov_right = rc.r; g_ov_lh = lh;
    vis = rc.b / lh + 1;
    SetBkMode(g_ov_dc, 2 /*OPAQUE*/);
    SetBkColor(g_ov_dc, g_theme ? C_RGB(30, 30, 30) : C_RGB(255, 255, 255));
    ax_color_scan(g_cw, n, g_ov_first + vis, ov_cb);
    SelectObject(g_ov_dc, old);
    ReleaseDC(h, g_ov_dc);
}
static long long __stdcall edit_proc(HWND h, u32 m, u64 w, long long l) {
    long long r = CallWindowProcW(g_edit_orig, h, m, w, l);
    if (m == 0x0F /*WM_PAINT*/) edit_overlay(h);
    return r;
}


/* ---- in:file : load("path") อ่านไฟล์สัมพันธ์กับโฟลเดอร์ของไฟล์ที่เปิดอยู่ ---- */
static void file_dir(char *out, unsigned cap, const char *file) {            /* โฟลเดอร์ของไฟล์ (รวม \ ท้าย) หรือ "" */
    unsigned i, last = 0, n = ael_len(file);
    for (i = 0; i < n; i++) if (file[i] == '\\' || file[i] == '/') last = i + 1;
    out[0] = 0; if (last && last < cap) { for (i = 0; i < last; i++) out[i] = file[i]; out[last] = 0; }
}
static int ld_read_win(const char *rel, char *buf, unsigned cap) {
    char path[600]; HANDLE h; DWORD sz, got = 0, rd = 0; unsigned i;
    if (!g_file[0]) return -1;
    (void)i;
    path[0] = 0;
    if (!(rel[0] == '/' || rel[0] == '\\' || rel[1] == ':')) file_dir(path, sizeof path, g_file);      /* path เต็ม (C:/... , /... ) ใช้ตรง ๆ */
    ael_cat(path, sizeof path, rel);
    h = CreateFileA(path, GENERIC_READ, FILE_SHARE_READ, 0, OPEN_EXISTING, 0, 0);
    if (h == INVALID_HANDLE) return -1;
    sz = GetFileSize(h, 0);
    if (sz == 0xFFFFFFFFu || sz > cap) { CloseHandle(h); return -1; }
    while (got < sz) { if (!ReadFile(h, buf + got, sz - got, &rd, 0) || !rd) break; got += rd; }
    CloseHandle(h);
    return (int)got;
}

/* ---- [proj] : รายการตัวแปร / ฟังก์ชันในไฟล์ (ดับเบิลคลิก = ไปที่บรรทัดประกาศ) ---- */
static int g_symline[600]; static u8 g_symkind[600]; static char g_symname[600][64];     /* kind: 0 สัญลักษณ์ 1 ไฟล์ 2 โฟลเดอร์ 3 ขึ้นไปหนึ่งชั้น */
static char g_browse[300], g_browse_owner[300];
static int sym_word(const char *p, const char *w) { while (*w && *p == *w) { p++; w++; } return !*w && (*p == ' ' || *p == '\t'); }
static void proj_refresh(void) {
    int n = get_source(), line = 1, cnt = 0; const char *p = g_b; static u16 w[200]; static char lab[160];
    (void)n;
    SendMessageW(g_proj, 0x184 /*LB_RESETCONTENT*/, 0, 0);
    while (*p && cnt < 590) {
        const char *q = p; const char *kind = 0; int o = 0;
        while (*q == ' ' || *q == '\t') q++;
        if (sym_word(q, "function")) { kind = "function"; q += 8; }
        else if (sym_word(q, "pub")) { kind = "pub"; q += 3; }
        else if (sym_word(q, "scr")) { kind = "scr"; q += 3; }
        else if (sym_word(q, "con")) { kind = "con"; q += 3; }
        else if (sym_word(q, "ghost")) { kind = "ghost"; q += 5; }
        if (kind) {
            while (*q == ' ' || *q == '\t') q++;
            if (sym_word(q, "con")) { q += 3; while (*q == ' ' || *q == '\t') q++; }
            lab[0] = 0; ael_cat(lab, sizeof lab, kind[0] == 'f' ? "\xC6\x92 " : (kind[1] == 'u' ? "pub " : kind[0] == 's' ? "scr " : kind[0] == 'g' ? "ghost " : "con "));
            o = (int)ael_len(lab);
            while (*q && *q != '\n' && *q != '\r' && *q != '=' && *q != ':' && *q != '(' && *q != ' ' && *q != '\t' && o < 120) lab[o++] = *q++;
            if (kind[0] == 'f') { lab[o++] = '('; lab[o++] = ')'; }
            lab[o] = 0;
            if (o > 5) { MultiByteToWideChar(65001, 0, lab, -1, w, 199); SendMessageW(g_proj, 0x180, 0, (long long)w); g_symline[cnt] = line; g_symkind[cnt] = 0; cnt++; }
        }
        while (*p && *p != '\n') p++;
        if (*p) { p++; line++; }
    }
    {   /* ไฟล์ .axis และโฟลเดอร์ของไฟล์ที่เปิดอยู่ (ดับเบิลคลิก = เปิด / เข้าโฟลเดอร์) */
        unsigned k; int pass; static char pat[340]; WIN32_FIND_DATAA fd; HANDLE h; u16 ww[200];
        { int same = 1; for (k = 0; g_file[k] || g_browse_owner[k]; k++) if (g_file[k] != g_browse_owner[k]) { same = 0; break; }
          if (!same) { g_browse_owner[0] = 0; ael_cat(g_browse_owner, sizeof g_browse_owner, g_file); file_dir(g_browse, sizeof g_browse, g_file); } }
        if (g_browse[0] && cnt < 585) {
            lab[0] = 0; ael_cat(lab, sizeof lab, "-- files --");
            MultiByteToWideChar(65001, 0, lab, -1, ww, 199); SendMessageW(g_proj, 0x180, 0, (long long)ww); g_symline[cnt] = 0; g_symkind[cnt] = 0; cnt++;
            if (ael_len(g_browse) > 3) { MultiByteToWideChar(65001, 0, "[ .. ]", -1, ww, 199); SendMessageW(g_proj, 0x180, 0, (long long)ww); g_symline[cnt] = 0; g_symkind[cnt] = 3; g_symname[cnt][0] = 0; cnt++; }
            for (pass = 0; pass < 2; pass++) {
                pat[0] = 0; ael_cat(pat, sizeof pat, g_browse); ael_cat(pat, sizeof pat, "*");
                h = FindFirstFileA(pat, &fd);
                if (h != INVALID_HANDLE) {
                    do {
                        int isdir = (fd.attr & 0x10) != 0; unsigned L = ael_len(fd.name);
                        if (isdir != (pass == 0) || cnt >= 595 || L > 60 || fd.name[0] == '.') continue;
                        if (!isdir && !(L > 5 && fd.name[L-5] == '.' && fd.name[L-4] == 'a' && fd.name[L-3] == 'x' && fd.name[L-2] == 'i' && fd.name[L-1] == 's')) continue;
                        lab[0] = 0; ael_cat(lab, sizeof lab, isdir ? "[+] " : "    "); ael_cat(lab, sizeof lab, fd.name);
                        MultiByteToWideChar(65001, 0, lab, -1, ww, 199); SendMessageW(g_proj, 0x180, 0, (long long)ww);
                        g_symline[cnt] = 0; g_symkind[cnt] = (u8)(isdir ? 2 : 1); g_symname[cnt][0] = 0; ael_cat(g_symname[cnt], 64, fd.name); cnt++;
                    } while (FindNextFileA(h, &fd));
                    FindClose(h);
                }
            }
        }
    }
    g_sym_dirty = 0;
}
static void proj_activate(int sel) {
    char p[400]; unsigned L;
    if (sel < 0 || sel >= 600) return;
    if (g_symkind[sel] == 0) { if (g_symline[sel]) goto_line(g_symline[sel]); return; }
    if (g_symkind[sel] == 3) { L = ael_len(g_browse); if (L > 0) g_browse[--L] = 0; while (L > 0 && g_browse[L-1] != '\\' && g_browse[L-1] != '/') g_browse[--L] = 0; proj_refresh(); return; }
    if (g_symkind[sel] == 2) { ael_cat(g_browse, sizeof g_browse, g_symname[sel]); ael_cat(g_browse, sizeof g_browse, "\\"); proj_refresh(); return; }
    p[0] = 0; ael_cat(p, sizeof p, g_browse); ael_cat(p, sizeof p, g_symname[sel]);
    if (!confirm_discard()) return;
    if (!load_file(p)) { say("Could not open that file.", MB_ICONERROR); return; }
    g_file[0] = 0; ael_cat(g_file, sizeof g_file, p);
    g_browse_owner[0] = 0; ael_cat(g_browse_owner, sizeof g_browse_owner, g_file);      /* โฟลเดอร์ที่กำลังดูอยู่คงเดิม */
    update_title(); g_err_cur = -1; proj_refresh();
}

/* ---------------------------------------------------------------- window */
static void layout(int w, int h) {
    int i, x = 10, bw = 74, top = 8, bh = 30, outh = 150, sth = 24, ed_top = top + bh + 8;
    for (i = 0; i < 5; i++) { MoveWindow(g_btn[i], x, top, bw, bh, 1); x += bw + 4; }
    MoveWindow(g_combo, x, top, 300, 420, 1); x += 304;
    MoveWindow(g_btn[5], x, top, bw, bh, 1); x += bw + 4;
    MoveWindow(g_btn[6], x, top, bw + 24, bh, 1); x += bw + 28;
    MoveWindow(g_btn[7], x, top, bw, bh, 1);
    g_ed_top = ed_top;
    MoveWindow(g_proj, 0, ed_top, PROJ_W, h - ed_top - outh - sth, 1);
    MoveWindow(g_edit, PROJ_W, ed_top, w - PROJ_W, h - ed_top - outh - sth, 1);
    MoveWindow(g_out, 0, h - outh - sth, w, outh, 1);
    MoveWindow(g_status, 0, h - sth, 330, sth, 1);
    MoveWindow(g_help, 330, h - sth, w - 330, sth, 1);
}

static HWND mk(const u16 *cls, const u16 *text, DWORD style, DWORD ex, int id) {
    HWND h = CreateWindowExW(ex, cls, text, style | 0x40000000 | 0x10000000, 0, 0, 10, 10, g_main, (HANDLE)(u64)id, 0, 0);
    return h;
}

static long long __stdcall wndproc(HWND h, u32 m, u64 w, long long l) {
    int i;
    switch (m) {
    case 1: {   /* WM_CREATE */
        static const u16 *names[8] = { 0, 0, 0, 0, 0, 0, 0, 0 };
        names[0] = W_("New"); names[1] = W_("Open"); names[2] = W_("Save"); names[3] = W_("Save As"); names[4] = W_("Check"); names[5] = W_("Build"); names[6] = W_("\x25b6 Run (F6)"); names[7] = W_("Theme");
        g_main = h;
        g_ui_font = GetStockObject(17 /*DEFAULT_GUI_FONT*/);
        g_font = CreateFontW(-17, 0, 0, 0, 400, 0, 0, 0, 1, 0, 0, 5, 0x31, W_("Consolas"));
        g_ui_font = CreateFontW(-15, 0, 0, 0, 400, 0, 0, 0, 1, 0, 0, 5, 0x0, W_("Segoe UI"));
        for (i = 0; i < 8; i++) {
            int id = i < 5 ? ID_NEW + i : i == 5 ? ID_BUILD : i == 6 ? ID_RUN : ID_THEME;
            g_btn[i] = mk(W_("BUTTON"), names[i], 0, 0, id);
            SendMessageW(g_btn[i], 0x30, (u64)g_ui_font, 1);
        }
        g_combo = mk(W_("COMBOBOX"), W_(""), 3 /*CBS_DROPDOWNLIST*/ | 0x200000, 0, ID_TARGET);
        SendMessageW(g_combo, 0x30, (u64)g_ui_font, 1);
        SendMessageW(g_combo, 0x143, 0, (long long)W_("Raw binary (.bin)"));
        SendMessageW(g_combo, 0x143, 0, (long long)W_("Windows program (.exe)"));
        SendMessageW(g_combo, 0x143, 0, (long long)W_("Linux program (.elf)"));
        SendMessageW(g_combo, 0x143, 0, (long long)W_("Assembly only (.asm)"));
        SendMessageW(g_combo, 0x143, 0, (long long)W_("UEFI application (.efi)"));
        SendMessageW(g_combo, 0x143, 0, (long long)W_("Windows library (.dll)  in:py / lua / c"));
        SendMessageW(g_combo, 0x143, 0, (long long)W_("Linux library (.o -> .so)  in:py / lua / c"));
        SendMessageW(g_combo, 0x143, 0, (long long)W_("Windows object (.obj)  in:py / lua / c"));
        SendMessageW(g_combo, 0x143, 0, (long long)W_("Windows driver (.sys)"));
        SendMessageW(g_combo, 0x143, 0, (long long)W_("ROM image (.rom)"));
        SendMessageW(g_combo, 0x143, 0, (long long)W_("Disk image (.img)"));
        SendMessageW(g_combo, 0x143, 0, (long long)W_("Linux 32-bit program (x86-32 .elf)"));
        SendMessageW(g_combo, 0x143, 0, (long long)W_("Windows 32-bit program (x86-32 .exe)"));
        SendMessageW(g_combo, 0x143, 0, (long long)W_("Raw binary x86-32 (.bin)"));
        SendMessageW(g_combo, 0x143, 0, (long long)W_("Linux ARM64 program (.elf)"));
        SendMessageW(g_combo, 0x143, 0, (long long)W_("Raw binary ARM64 (.bin)"));
        SendMessageW(g_combo, 0x143, 0, (long long)W_("BIOS boot image - your own OS (.boot)"));
        SendMessageW(g_combo, 0x14E, 0, 0);
        g_edit = mk(W_("EDIT"), W_(""), 4 | 0x40 | 0x80 | 0x1000 | 0x200000 | 0x100000 | 0x800000, 0x200, ID_EDIT);
        SendMessageW(g_edit, 0xC5 /*EM_LIMITTEXT*/, MAXCH, 0);
        SendMessageW(g_edit, 0x30, (u64)g_font, 1);
        g_edit_orig = (WNDPROC_)(u64)SetWindowLongPtrW(g_edit, -4 /*GWLP_WNDPROC*/, (long long)(u64)edit_proc);     /* สีข้อความ */
        { static unsigned ts = 16; SendMessageW(g_edit, 0xCB /*EM_SETTABSTOPS*/, 1, (long long)&ts); }      /* tab กว้าง 4 ตัวอักษร (ค่าเดิมกว้าง 8) */
        SendMessageW(g_edit, 0xD3 /*EM_SETMARGINS*/, 3, (14 << 16) | 14);     /* ขอบซ้าย-ขวา 14px */
        g_proj = mk(W_("LISTBOX"), W_(""), 1 | 0x200000 | 0x100000 | 0x800000, 0, ID_PROJ);
        SendMessageW(g_proj, 0x30, (u64)g_ui_font, 1);
        SendMessageW(g_proj, 0x1A0, 0, 22);
        g_list = mk(W_("LISTBOX"), W_(""), 1 /*LBS_NOTIFY*/ | 0x200000 | 0x100000 | 0x800000, 0, ID_LIST);
        SendMessageW(g_list, 0x30, (u64)g_ui_font, 1);
        SendMessageW(g_list, 0x1A0 /*LB_SETITEMHEIGHT*/, 0, 22);                  /* แถวสูงพอสำหรับ Segoe UI 15px (ไม่ตัดตัวอักษร) */
        ShowWindow(g_list, 0);                                   /* popup: แสดงตอนมีคำแนะนำเท่านั้น */
        g_out = mk(W_("EDIT"), W_(""), 4 | 0x40 | 0x800 | 0x200000 | 0x800000, 0x200, ID_OUT);
        SendMessageW(g_out, 0x30, (u64)g_font, 1);
        g_status = mk(W_("STATIC"), W_(" Ready"), 0x200 /*SS_CENTERIMAGE*/, 0, ID_STATUS);
        g_help = mk(W_("STATIC"), W_(" Double-click a suggestion to insert it. F5 Build   F6 Run   F7 Run in console   F8 next error   Ctrl+S Save"), 0x200, 0, ID_HELP);
        SendMessageW(g_status, 0x30, (u64)g_ui_font, 1); SendMessageW(g_help, 0x30, (u64)g_ui_font, 1);
        apply_theme();
        SetTimer(h, 2, 400, 0);
        return 0;
    }
    case 0x133: case 0x138: case 0x134: {           /* WM_CTLCOLOREDIT / STATIC / LISTBOX : สีตามธีม + สีข้อความผลลัพธ์ */
        HWND c = (HWND)l; u32 bg, fg;
        if (c == g_edit)      { bg = g_theme ? C_RGB(30, 30, 30) : C_RGB(255, 255, 255); fg = g_theme ? C_RGB(220, 220, 220) : C_RGB(32, 32, 32); SetBkColor((HANDLE)w, bg); SetTextColor((HANDLE)w, fg); return (long long)g_br_edit; }
        if (c == g_out)       { bg = g_theme ? C_RGB(37, 37, 38) : C_RGB(241, 244, 255);
                                fg = g_out_kind == 2 ? (g_theme ? C_RGB(255, 120, 120) : C_RGB(190, 30, 30)) : g_out_kind == 1 ? (g_theme ? C_RGB(130, 220, 150) : C_RGB(20, 120, 40)) : (g_theme ? C_RGB(220, 220, 220) : C_RGB(32, 32, 32));
                                SetBkColor((HANDLE)w, bg); SetTextColor((HANDLE)w, fg); return (long long)g_br_out; }
        if (c == g_list)      { bg = g_theme ? C_RGB(45, 45, 48) : C_RGB(246, 248, 255); fg = g_theme ? C_RGB(220, 220, 220) : C_RGB(32, 32, 32); SetBkColor((HANDLE)w, bg); SetTextColor((HANDLE)w, fg); return (long long)g_br_list; }
        if (c == g_status || c == g_help) { SetBkColor((HANDLE)w, g_theme ? C_RGB(45, 45, 48) : C_RGB(234, 239, 255)); SetTextColor((HANDLE)w, g_theme ? C_RGB(190, 190, 195) : C_RGB(70, 75, 90)); return (long long)g_br_win; }
        break; }
    case 0x14: { RECT_ rc; GetClientRect(h, &rc); FillRect((HANDLE)w, &rc, g_br_win); return 1; }   /* WM_ERASEBKGND : พื้นหลังตามธีม */
    case 5: layout((int)(l & 0xFFFF), (int)((l >> 16) & 0xFFFF)); return 0;   /* WM_SIZE */
    case 0x111: {   /* WM_COMMAND */
        int id = (int)(w & 0xFFFF), note = (int)((w >> 16) & 0xFFFF);
        if (id == ID_EDIT && note == 0x300 /*EN_CHANGE*/) { if (!g_loading && !g_modified) { g_modified = 1; update_title(); } g_dirty_hint = 1; g_sym_dirty = 1; SetTimer(g_main, 1, 120, 0); return 0; }
        if (id == ID_PROJ && note == 2 /*LBN_DBLCLK*/) { proj_activate((int)SendMessageW(g_proj, 0x188, 0, 0)); return 0; }
        if (id == ID_LIST) {
            if (note == 2 /*LBN_DBLCLK*/) insert_selected();
            else if (note == 1 /*LBN_SELCHANGE*/) show_help_for_sel();
            return 0;
        }
        if (note != 0 && id != ID_EDIT) { if (id != ID_TARGET) return 0; }
        switch (id) {
        case ID_NEW:
            if (!confirm_discard()) return 0;
            g_loading = 1; SetWindowTextW(g_edit, W_("")); g_loading = 0;
            g_file[0] = 0; g_modified = 0; g_cp = 65001; set_out(""); update_title(); return 0;
        case ID_OPEN: {
            char p[300];
            if (!confirm_discard()) return 0;
            if (!pick_file(0, p, sizeof p)) return 0;
            if (load_file(p)) { g_file[0] = 0; ael_cat(g_file, sizeof g_file, p); set_out(""); update_title(); }
            return 0;
        }
        case ID_SAVE: cmd_save(0); return 0;
        case ID_SAVEAS: cmd_save(1); return 0;
        case ID_CHECK: cmd_check(0); return 0;
        case ID_BUILD: cmd_build(); return 0;
        case ID_RUN: cmd_run(); return 0;
        case ID_THEME: g_theme = !g_theme; apply_theme(); return 0;
        }
        return 0;
    }
    case 0x113:  /* WM_TIMER : อัปเดตรายการช่วยหลังหยุดพิมพ์ */
        if (w == 2) { update_status(); if (g_sym_dirty && !g_loading) proj_refresh(); return 0; }
        if (w == 3) { run_poll(); return 0; }
        KillTimer(h, 1); if (g_dirty_hint) refresh_hints(); return 0;
    case 0x10:   /* WM_CLOSE */
        if (!confirm_discard()) return 0;
        if (g_rrun) TerminateProcess(g_rproc, 1);
        DestroyWindow(h); return 0;
    case 2: PostQuitMessage(0); return 0;
    case 0x7: SetFocus(g_edit); return 0;   /* WM_SETFOCUS */
    }
    return DefWindowProcW(h, m, w, l);
}

/* ---------------------------------------------------------------- entry */
static void parse_cmdline(char *out, unsigned cap) {
    const char *c = GetCommandLineA();
    out[0] = 0;
    if (*c == '"') { c++; while (*c && *c != '"') c++; if (*c) c++; } else while (*c && *c != ' ') c++;
    while (*c == ' ') c++;
    if (*c == '"') { unsigned o = 0; c++; while (*c && *c != '"' && o + 1 < cap) out[o++] = *c++; out[o] = 0; }
    else { unsigned o = 0; while (*c && o + 1 < cap) out[o++] = *c++; out[o] = 0; }
}

void ide_main(void) {
    WNDCLASSEXW wc; MSG_ msg; char arg[300], self[300], icon[330]; unsigned i, last = 0, prev = 0;
    u16 wicon[330];

    GetModuleFileNameA(0, self, sizeof self);                /* <root>\aeloxiside\aeloxis_ide.exe */
    for (i = 0; self[i]; i++) if (self[i] == '\\') { prev = last; last = i; }
    memcpy(g_root, self, prev); g_root[prev] = 0;
    if (!g_root[0]) { g_root[0] = 0; ael_cat(g_root, sizeof g_root, "C:\\Aeloxis"); }
    ax_pk_read = pk_read_win; ax_pk_list = pk_list_win; ax_ld_read = ld_read_win;

    memset(&wc, 0, sizeof wc);
    wc.cb = sizeof wc; wc.proc = wndproc;
    wc.cursor = LoadCursorW(0, (const u16 *)(u64)32512);     /* IDC_ARROW */
    wc.brush = 0;                              /* COLOR_BTNFACE + 1 */
    wc.cls = W_("AeloxisIdeWindowClass");
    /* ไอคอน (ทางเลือก): <root>\icon\icon.ico  - ไม่มีไฟล์ก็ไม่เป็นไร */
    icon[0] = 0; ael_cat(icon, sizeof icon, g_root); ael_cat(icon, sizeof icon, "\\icon\\icon.ico");
    if (GetFileAttributesA(icon) != INVALID_ATTR) {
        MultiByteToWideChar(0, 0, icon, -1, wicon, 330);
        wc.icon = LoadImageW(0, wicon, 1 /*IMAGE_ICON*/, 0, 0, 0x10 | 0x40);
        wc.iconsm = wc.icon;
    } else {                                    /* ไม่มีไฟล์ = ใช้ไอคอนที่ฝังอยู่ในตัว exe */
        wc.icon = LoadImageW(GetModuleHandleA(0), (const u16 *)(u64)1, 1 /*IMAGE_ICON*/, 0, 0, 0x40);
        wc.iconsm = wc.icon;
    }
    RegisterClassExW(&wc);
    CreateWindowExW(0, wc.cls, W_("Aeloxis IDE"), 0x00CF0000 | 0x10000000, (int)0x80000000, (int)0x80000000, 1180, 780, 0, 0, 0, 0);
    if (!g_main) ExitProcess(1);
    ShowWindow(g_main, 5); UpdateWindow(g_main);

    parse_cmdline(arg, sizeof arg);
    if (arg[0] && load_file(arg)) { g_file[0] = 0; ael_cat(g_file, sizeof g_file, arg); }
    update_title();
    SetFocus(g_edit);
    refresh_hints();

    while (GetMessageW(&msg, 0, 0, 0) > 0) {
        if (msg.msg == 0x100 /*WM_KEYDOWN*/) {
            int ctrl = GetKeyState(0x11) < 0;
            if (msg.h == g_edit || msg.h == g_list) {
                if (g_pop && msg.w == 9 /*Tab*/)   { insert_selected(); continue; }
                if (g_pop && (msg.w == 0x28 || msg.w == 0x26)) {            /* ลูกศรขึ้น/ลง: เลือกในรายการ */
                    int cur = (int)SendMessageW(g_list, 0x188, 0, 0), cnt = (int)SendMessageW(g_list, 0x18B /*LB_GETCOUNT*/, 0, 0);
                    cur += msg.w == 0x28 ? 1 : -1; if (cur < 0) cur = 0; if (cur >= cnt) cur = cnt - 1;
                    SendMessageW(g_list, 0x186, (u64)cur, 0); show_help_for_sel(); continue;
                }
                if (g_pop && msg.w == 0x1B /*Esc*/) { hide_popup(); continue; }
                if (ctrl && msg.w == 0x20 /*Ctrl+Space*/) { g_force = 1; refresh_hints(); continue; }
                if (g_pop && (msg.w == 0x25 || msg.w == 0x27 || msg.w == 0x24 || msg.w == 0x23 || msg.w == 0x21 || msg.w == 0x22 || msg.w == 0x0D)) hide_popup();
            }
            if (msg.h == g_edit && !g_pop && msg.w == 0x0D && !ctrl) {      /* Enter : เยื้องตามบรรทัดบน (+1 tab หลัง { ) */
                static u16 ins[200]; int ls, caret, n2, o = 0, j, brace = 0; u32 a = 0, b = 0;
                SendMessageW(g_edit, 0xB0, (u64)&a, (long long)&b); caret = (int)a;
                n2 = GetWindowTextW(g_edit, g_cw, MAXCH); (void)n2;
                ls = caret; while (ls > 0 && g_cw[ls - 1] != '\n') ls--;
                ins[o++] = '\r'; ins[o++] = '\n';
                for (j = ls; j < caret && (g_cw[j] == ' ' || g_cw[j] == '\t') && o < 150; j++) ins[o++] = g_cw[j];
                for (j = caret - 1; j >= ls && (g_cw[j] == ' ' || g_cw[j] == '\t'); j--) { }
                if (j >= ls && g_cw[j] == '{') brace = 1;
                if (brace) ins[o++] = '\t';
                ins[o] = 0; SendMessageW(g_edit, 0xC2, 1, (long long)ins); continue;
            }
            if (msg.h == g_edit && msg.w == 0xDD /*]}*/ && GetKeyState(0x10) < 0) {   /* } บนบรรทัดที่มีแต่ช่องว่าง : ถอยเข้า 1 ระดับ */
                int ls, caret, j, ok = 1; u32 a = 0, b = 0;
                SendMessageW(g_edit, 0xB0, (u64)&a, (long long)&b); caret = (int)a;
                GetWindowTextW(g_edit, g_cw, MAXCH);
                ls = caret; while (ls > 0 && g_cw[ls - 1] != '\n') ls--;
                for (j = ls; j < caret; j++) if (g_cw[j] != ' ' && g_cw[j] != '\t') ok = 0;
                if (ok && caret > ls) {
                    int k = 1; if (g_cw[caret - 1] == ' ') { while (k < 4 && caret - k - 1 >= ls && g_cw[caret - k - 1] == ' ') k++; }
                    SendMessageW(g_edit, 0xB1, (u64)(caret - k), (long long)caret); SendMessageW(g_edit, 0xC2, 1, (long long)W_(""));
                }
            }
            if (msg.w == 0x77 /*F8*/) { next_error(); continue; }
            if (msg.w == 0x74 /*F5*/) { SendMessageW(g_main, 0x111, ID_BUILD, 0); continue; }
            if (msg.w == 0x75 /*F6*/) { SendMessageW(g_main, 0x111, ID_RUN, 0); continue; }
            if (msg.w == 0x76 /*F7*/) { cmd_run_console(); continue; }
            if (ctrl && msg.w == 'S') { SendMessageW(g_main, 0x111, ID_SAVE, 0); continue; }
            if (ctrl && msg.w == 'O') { SendMessageW(g_main, 0x111, ID_OPEN, 0); continue; }
            if (ctrl && msg.w == 'N') { SendMessageW(g_main, 0x111, ID_NEW, 0); continue; }
        }
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }
    ExitProcess((DWORD)msg.w);
}
