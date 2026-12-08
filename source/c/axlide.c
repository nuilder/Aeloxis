/* axlib_ide.exe  (C, freestanding) - "Aeloxislibc Studio"
   IDE เล็ก ๆ สำหรับเขียนไลบรารี .axl : แก้ไข -> Check (axlib -t) -> Translate (ดูข้อความ fasm ที่แปลได้) -> Build (.bin) -> Install (ลง aeloxis\inc)
   ดัดแปลงจาก ide.c (ช่องโค้ด / output / ธีม / เปิด-เซฟ / รันเครื่องมือ) แต่ไม่มีส่วนตรวจภาษา Aeloxis : ตัวแปลคือ axlib.exe
   หน้าตาตั้งใจให้ต่างจาก Aeloxis IDE : แถบเครื่องมือสีน้ำเงินเข้ม, ธีมมืดเป็นค่าเริ่มต้น, ไอคอนวงกลม */
#include "winapi.h"
#include "logic.h"

#define ID_NEW 1
#define ID_OPEN 2
#define ID_SAVE 3
#define ID_SAVEAS 4
#define ID_CHECK 5
#define ID_TRANS 6
#define ID_BUILD 7
#define ID_INST 8
#define ID_THEME 9
#define ID_EDIT 20
#define ID_OUT 21
#define ID_STATUS 22
#define NBTN 9
#define BAR_H 48
#define MAXCH   1000000
#define W_(s)   ((const u16 *)L##s)
#define C_RGB(r, g, b) ((u32)((r) | ((g) << 8) | ((b) << 16)))

static HWND g_main, g_edit, g_out, g_btn[NBTN], g_status;
static HANDLE g_font, g_ui_font, g_br_win, g_br_bar, g_br_edit, g_br_out;
static WNDPROC_ g_edit_orig;
static int g_theme = 0, g_out_kind = 0, g_modified = 0, g_cp = 65001, g_loading = 0, g_last_errs = 0;
static char g_file[300], g_root[300];
static u16  g_w[MAXCH + 8], g_w2[MAXCH + 8], g_cw[MAXCH + 8];
static char g_b[3 * MAXCH + 16];
static char g_log[300000];

static void set_out(const char *a, int kind) {
    static u16 w[300000], w2[600000]; int n = MultiByteToWideChar(65001, 0, a, -1, w, 299990), i, o = 0;
    g_out_kind = kind;
    if (n <= 0) { w[0] = 0; n = 1; }
    for (i = 0; i < n - 1 && o < 599990; i++) { if (w[i] == '\n' && (i == 0 || w[i-1] != '\r')) w2[o++] = '\r'; w2[o++] = w[i]; }
    w2[o] = 0;
    SetWindowTextW(g_out, w2);
    InvalidateRect(g_out, 0, 1);
}
static void put_num(char *t, unsigned cap, int v) {
    char rev[12], num[12]; int r = 0; unsigned k = 0;
    if (!v) rev[r++] = '0';
    while (v) { rev[r++] = (char)('0' + v % 10); v /= 10; }
    while (r) num[k++] = rev[--r];
    num[k] = 0; ael_cat(t, cap, num);
}
static void update_title(void) {
    u16 t[400]; int o = 0, i; const char *n = g_file[0] ? g_file : "untitled.axl";
    const u16 *p = W_("Aeloxislibc Studio - ");
    for (i = 0; p[i]; i++) t[o++] = p[i];
    for (i = 0; n[i] && o < 380; i++) t[o++] = (u8)n[i];
    if (g_modified) t[o++] = '*';
    t[o] = 0;
    SetWindowTextW(g_main, t);
}
static int ask3(const char *a) {
    u16 w[300]; MultiByteToWideChar(65001, 0, a, -1, w, 300);
    return MessageBoxW(g_main, w, W_("Aeloxislibc Studio"), 3 | MB_ICONQUESTION);
}
static void say(const char *a, DWORD flags) {
    u16 w[600]; MultiByteToWideChar(65001, 0, a, -1, w, 600);
    MessageBoxW(g_main, w, W_("Aeloxislibc Studio"), flags);
}

/* ---------------------------------------------------------------- file i/o */
static int get_source(void) {
    int n = GetWindowTextW(g_edit, g_w, MAXCH), i, o = 0, m;
    for (i = 0; i < n; i++) if (g_w[i] != '\r') g_w2[o++] = g_w[i];
    m = WideCharToMultiByte(g_cp, 0, g_w2, o, g_b, (int)sizeof g_b - 1, 0, 0);
    if (m < 0) m = 0;
    g_b[m] = 0;
    return m;
}
static void path_ext(char *dst, unsigned cap, const char *src, const char *ext) {
    unsigned i, dot = 0, n = ael_len(src);
    dst[0] = 0; ael_cat(dst, cap, src);
    for (i = 0; i < n; i++) { if (src[i] == '.') dot = i; if (src[i] == '\\') dot = 0; }
    if (dot) dst[dot] = 0;
    ael_cat(dst, cap, ext);
}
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
    i = MultiByteToWideChar(65001, 8, g_b, n, g_w2, MAXCH);
    if (i <= 0 && n > 0) { cp = 0; i = MultiByteToWideChar(0, 0, g_b, n, g_w2, MAXCH); }
    if (i < 0) i = 0;
    for (n = 0; n < i && o < MAXCH; n++) { if (g_w2[n] == '\n') g_w[o++] = '\r'; if (g_w2[n] != '\r') g_w[o++] = g_w2[n]; }
    g_w[o] = 0;
    g_cp = cp; g_loading = 1; SetWindowTextW(g_edit, g_w); g_loading = 0; g_modified = 0;
    return 1;
}
static int pick_file(int save, char *out, unsigned cap) {
    OPENFILENAMEA o; memset(&o, 0, sizeof o);
    out[0] = 0;
    o.size = sizeof o; o.owner = g_main;
    o.filter = "Aeloxislibc library (*.axl)\0*.axl\0All files\0*.*\0";
    o.file = out; o.nfile = cap; o.defext = "axl";
    o.flags = 0x800 | 0x8 | (save ? 2 : 0x1000);
    return save ? GetSaveFileNameA(&o) : GetOpenFileNameA(&o);
}
static int cmd_save(int as) {
    char p[300];
    if (as || !g_file[0]) { if (!pick_file(1, p, sizeof p)) return 0; g_file[0] = 0; ael_cat(g_file, sizeof g_file, p); }
    if (!do_write(g_file)) { say("Could not save the file.", MB_ICONERROR); return 0; }
    g_modified = 0; update_title();
    return 1;
}
static int confirm_discard(void) {
    int r;
    if (!g_modified) return 1;
    r = ask3("Save changes to the current file?");
    if (r == 2) return 0;
    if (r == 6 && !cmd_save(0)) return 0;
    return 1;
}
static void goto_line(int line) {
    long long idx = SendMessageW(g_edit, 0xBB, (u64)(line - 1), 0);
    if (idx < 0) return;
    SendMessageW(g_edit, 0xB1, (u64)idx, idx);
    SendMessageW(g_edit, 0xB7, 0, 0);
    SetFocus(g_edit);
}

/* ---------------------------------------------------------------- run axlib */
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
static int read_file_txt(const char *path) {
    HANDLE f = CreateFileA(path, GENERIC_READ, 3, 0, OPEN_EXISTING, 0, 0); DWORD n = 0;
    g_log[0] = 0;
    if (f == INVALID_HANDLE) return 0;
    ReadFile(f, g_log, sizeof g_log - 1, &n, 0); g_log[n] = 0; CloseHandle(f);
    return (int)n;
}
static void err_jump(const char *s) {                /* "file.axl:LINE: message" -> ไปบรรทัดนั้น */
    int ln = 0;
    while (*s) {
        if (s[0] == ':' && s[1] >= '0' && s[1] <= '9') {
            const char *p = s + 1; ln = 0;
            while (*p >= '0' && *p <= '9') ln = ln * 10 + (*p++ - '0');
            if (*p == ':' && ln) { goto_line(ln); return; }
        }
        s++;
    }
}
/* mode: 0 check, 1 translate (แสดงข้อความ fasm), 2 build ข้างไฟล์, 3 install ลง aeloxis\inc */
static int cmd_axlib(int mode) {
    static char exe[320], args[900], tmpd[300], outf[320], logf[320], bin[320], name[200], m[2000];
    int rc, i, last = 0;
    if (!g_file[0] || g_modified) { if (!cmd_save(0)) return 0; }
    else if (!do_write(g_file)) { say("Could not save the file.", MB_ICONERROR); return 0; }
    exe[0] = 0; ael_cat(exe, sizeof exe, g_root); ael_cat(exe, sizeof exe, "\\aeloxis\\axlib.exe");
    if (GetFileAttributesA(exe) == INVALID_ATTR) {
        set_out("axlib.exe was not found.\n\nThe Aeloxislibc kit is optional in the Aeloxis setup. Run the setup again and tick\n\"Aeloxislibc kit\" to install it.", 2);
        return 0;
    }
    GetTempPathA(sizeof tmpd, tmpd);
    outf[0] = 0; ael_cat(outf, sizeof outf, tmpd); ael_cat(outf, sizeof outf, "axlib-ide.txt");
    logf[0] = 0; ael_cat(logf, sizeof logf, tmpd); ael_cat(logf, sizeof logf, "axlib-ide.log");
    args[0] = 0;
    if (mode <= 1) { ael_cat(args, sizeof args, "-t \""); ael_cat(args, sizeof args, g_file); ael_cat(args, sizeof args, "\""); }
    else {
        for (i = 0; g_file[i]; i++) if (g_file[i] == '\\') last = i + 1;
        name[0] = 0; ael_cat(name, sizeof name, g_file + last); path_ext(name, sizeof name, name, ".bin");
        if (mode == 2) path_ext(bin, sizeof bin, g_file, ".bin");
        else {
            bin[0] = 0; ael_cat(bin, sizeof bin, g_root); ael_cat(bin, sizeof bin, "\\aeloxis\\inc");
            if (GetFileAttributesA(bin) == INVALID_ATTR) { set_out("The folder aeloxis\\inc was not found. Reinstall Aeloxis.", 2); return 0; }
            ael_cat(bin, sizeof bin, "\\"); ael_cat(bin, sizeof bin, name);
        }
        ael_cat(args, sizeof args, "\""); ael_cat(args, sizeof args, g_file); ael_cat(args, sizeof args, "\" -o \""); ael_cat(args, sizeof args, bin); ael_cat(args, sizeof args, "\"");
    }
    rc = run_tool(exe, args, mode <= 1 ? outf : 0, logf);
    if (rc != 0) {
        read_file_txt(logf);
        m[0] = 0; ael_cat(m, sizeof m, rc < 0 ? "(could not start axlib.exe)" : g_log);
        set_out(m, 2); g_last_errs = 1;
        if (rc > 0) err_jump(g_log);
        return 0;
    }
    g_last_errs = 0;
    if (mode <= 1) {
        read_file_txt(outf);
        if (mode == 1) set_out(g_log, 0);
        else { int ln = 0; for (i = 0; g_log[i]; i++) if (g_log[i] == '\n') ln++;
               m[0] = 0; ael_cat(m, sizeof m, "Check passed: the library translates cleanly ("); put_num(m, sizeof m, ln); ael_cat(m, sizeof m, " lines of fasm).\nTranslate (F7) shows them; Build (F5) makes the .bin."); set_out(m, 1); }
        return 1;
    }
    m[0] = 0; ael_cat(m, sizeof m, "Built (translated -> encrypted): "); ael_cat(m, sizeof m, bin);
    if (mode == 2) ael_cat(m, sizeof m, "\n\nUse it: copy the .bin to  C:\\Aeloxis\\aeloxis\\inc  (or press Install), then write  in:name  in an Aeloxis program.");
    else ael_cat(m, sizeof m, "\n\nInstalled. Write  in:name  at the top of an Aeloxis program to use it.");
    set_out(m, 1);
    return 1;
}

/* ---------------------------------------------------------------- สีข้อความ (วาดทับช่องโค้ด) */
static const u32 g_pal[2][6] = {
    { C_RGB(0, 90, 190), C_RGB(110, 120, 150), C_RGB(170, 110, 0), C_RGB(0, 120, 170), C_RGB(100, 60, 170), C_RGB(150, 50, 50) },
    { C_RGB(100, 200, 255), C_RGB(120, 135, 170), C_RGB(255, 214, 64), C_RGB(150, 225, 255), C_RGB(190, 160, 255), C_RGB(255, 150, 130) } };
static int tok_is(const u16 *p, int len, const char *w) { int i; for (i = 0; w[i]; i++) if (i >= len || p[i] != (u16)(u8)w[i]) return 0; return i == len; }
static int tok_class(const u16 *p, int len) {
    static const char *const kw[] = { "fn", "end", "while", "if", "else", "break", "continue", "return", 0 };
    static const char *const ty[] = { "int", "f64", "reg", "cpu", "time", "mem", "os", "none", 0 };
    static const char *const bi[] = { "bits", "sqrt", "u8", "u16", "u32", "i32", 0 };
    int i;
    for (i = 0; kw[i]; i++) if (tok_is(p, len, kw[i])) return 0;
    for (i = 0; ty[i]; i++) if (tok_is(p, len, ty[i])) return 3;
    for (i = 0; bi[i]; i++) if (tok_is(p, len, bi[i])) return 4;
    if (tok_is(p, len, "asm")) return 5;
    return -1;
}
static HWND g_ov_h; static HANDLE g_ov_dc; static int g_ov_bottom, g_ov_right, g_ov_first, g_ov_a, g_ov_b;
static void ov_draw(int start, int len, int cls) {
    long long pos; int x, y;
    if (g_ov_a != g_ov_b && start < g_ov_b && start + len > g_ov_a) return;
    if (g_ov_a == g_ov_b && g_ov_a >= start && g_ov_a <= start + len) return;
    pos = SendMessageW(g_ov_h, 0xD6, (u64)start, 0);
    x = (short)(pos & 0xFFFF); y = (short)((pos >> 16) & 0xFFFF);
    if (y < 0 || y + 20 > g_ov_bottom || x > g_ov_right || x + len * 2 < 0) return;
    SetTextColor(g_ov_dc, g_pal[g_theme][cls]);
    TextOutW(g_ov_dc, x, y, &g_cw[start], len);
}
static void edit_overlay(HWND h) {
    int n, i = 0, line = 0, lim; RECT_ rc; HANDLE old; u32 a = 0, b = 0;
    n = GetWindowTextW(h, g_cw, MAXCH);
    if (n <= 0) return;
    GetClientRect(h, &rc);
    g_ov_h = h; g_ov_dc = GetDC(h);
    if (!g_ov_dc) return;
    old = SelectObject(g_ov_dc, g_font);
    SendMessageW(h, 0xB0, (u64)&a, (long long)&b);
    g_ov_a = (int)a; g_ov_b = (int)b;
    g_ov_first = (int)SendMessageW(h, 0xCE, 0, 0);
    g_ov_bottom = rc.b; g_ov_right = rc.r;
    lim = g_ov_first + rc.b / 17 + 2;
    SetBkMode(g_ov_dc, 2);
    SetBkColor(g_ov_dc, g_theme ? C_RGB(8, 14, 34) : C_RGB(255, 255, 255));
    while (i < n && line < lim) {
        int ls = i, le = i, s2;
        while (le < n && g_cw[le] != '\n') le++;
        if (line >= g_ov_first) {
            s2 = ls; while (s2 < le && (g_cw[s2] == ' ' || g_cw[s2] == '\t')) s2++;
            if (s2 < le && g_cw[s2] == '#') ov_draw(s2, le - s2 - (g_cw[le - 1] == '\r' ? 1 : 0), 1);
            else {
                int k = s2;
                while (k < le) {
                    u16 c = g_cw[k];
                    if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_') {
                        int e = k, cl; while (e < le && ((g_cw[e] >= 'a' && g_cw[e] <= 'z') || (g_cw[e] >= 'A' && g_cw[e] <= 'Z') || (g_cw[e] >= '0' && g_cw[e] <= '9') || g_cw[e] == '_')) e++;
                        cl = tok_class(&g_cw[k], e - k);
                        if (cl == 5) { int tail = le - k - (g_cw[le - 1] == '\r' ? 1 : 0); ov_draw(k, tail, 5); break; }   /* asm ... ทั้งบรรทัด */
                        if (cl >= 0) ov_draw(k, e - k, cl);
                        k = e;
                    } else if (c >= '0' && c <= '9') {
                        int e = k; while (e < le && ((g_cw[e] >= '0' && g_cw[e] <= '9') || (g_cw[e] >= 'a' && g_cw[e] <= 'f') || (g_cw[e] >= 'A' && g_cw[e] <= 'F') || g_cw[e] == 'x' || g_cw[e] == '.')) e++;
                        ov_draw(k, e - k, 2); k = e;
                    } else k++;
                }
            }
        }
        i = le + 1; line++;
    }
    SelectObject(g_ov_dc, old);
    ReleaseDC(h, g_ov_dc);
}
static long long __stdcall edit_proc(HWND h, u32 m, u64 w, long long l) {
    long long r = CallWindowProcW(g_edit_orig, h, m, w, l);
    if (m == 0x0F) edit_overlay(h);
    return r;
}

/* ---------------------------------------------------------------- หน้าต่าง */
static void apply_theme(void) {
    if (g_br_edit) DeleteObject(g_br_edit);
    if (g_br_out) DeleteObject(g_br_out);
    if (g_br_win) DeleteObject(g_br_win);
    if (g_br_bar) DeleteObject(g_br_bar);
    g_br_win = CreateSolidBrush(g_theme ? C_RGB(12, 20, 48) : C_RGB(232, 238, 252));
    g_br_bar = CreateSolidBrush(g_theme ? C_RGB(18, 40, 120) : C_RGB(92, 150, 248));
    g_br_edit = CreateSolidBrush(g_theme ? C_RGB(8, 14, 34) : C_RGB(255, 255, 255));
    g_br_out = CreateSolidBrush(g_theme ? C_RGB(14, 28, 64) : C_RGB(238, 242, 252));
    InvalidateRect(g_edit, 0, 1); InvalidateRect(g_out, 0, 1); InvalidateRect(g_main, 0, 1); InvalidateRect(g_status, 0, 1);
}
static void update_status(void) {
    char t[200]; int caret, line, col; u32 a = 0, b = 0; long long li;
    SendMessageW(g_edit, 0xB0, (u64)&a, (long long)&b);
    caret = (int)a;
    line = (int)SendMessageW(g_edit, 0xC9, (u64)caret, 0);
    li = SendMessageW(g_edit, 0xBB, (u64)line, 0);
    col = caret - (int)li + 1;
    t[0] = 0; ael_cat(t, sizeof t, "  Ln "); put_num(t, sizeof t, line + 1); ael_cat(t, sizeof t, ", Col "); put_num(t, sizeof t, col);
    ael_cat(t, sizeof t, "   |   Aeloxislibc  (.axl -> fasm -> encrypted .bin)   |   F5 Build   F6 Install   F7 Translate   F9 Check   Ctrl+S Save");
    { static u16 w[260]; MultiByteToWideChar(65001, 0, t, -1, w, 259); SetWindowTextW(g_status, w); }
}
static void layout(int w, int h) {
    int i, x = 10, bw = 84, top = 8, bh = 32, outh = 170, sth = 24;
    for (i = 0; i < NBTN; i++) { MoveWindow(g_btn[i], x, top, i == 6 ? bw + 10 : bw, bh, 1); x += (i == 6 ? bw + 10 : bw) + (i == 3 || i == 4 ? 18 : 4); }
    MoveWindow(g_edit, 0, BAR_H, w, h - BAR_H - outh - sth, 1);
    MoveWindow(g_out, 0, h - outh - sth, w, outh, 1);
    MoveWindow(g_status, 0, h - sth, w, sth, 1);
}
static HWND mk(const u16 *cls, const u16 *text, DWORD style, DWORD ex, int id) {
    return CreateWindowExW(ex, cls, text, style | 0x40000000 | 0x10000000, 0, 0, 10, 10, g_main, (HANDLE)(u64)id, 0, 0);
}
static long long __stdcall wndproc(HWND h, u32 m, u64 w, long long l) {
    int i;
    switch (m) {
    case 1: {
        static const u16 *names[NBTN];
        names[0] = W_("New"); names[1] = W_("Open"); names[2] = W_("Save"); names[3] = W_("Save As"); names[4] = W_("Check"); names[5] = W_("Translate"); names[6] = W_("\x25b6 Build"); names[7] = W_("Install"); names[8] = W_("Theme");
        g_main = h;
        g_font = CreateFontW(-17, 0, 0, 0, 400, 0, 0, 0, 1, 0, 0, 5, 0x31, W_("Consolas"));
        g_ui_font = CreateFontW(-15, 0, 0, 0, 400, 0, 0, 0, 1, 0, 0, 5, 0, W_("Segoe UI"));
        for (i = 0; i < NBTN; i++) { g_btn[i] = mk(W_("BUTTON"), names[i], 0, 0, i + 1); SendMessageW(g_btn[i], 0x30, (u64)g_ui_font, 1); }
        g_edit = mk(W_("EDIT"), W_(""), 4 | 0x40 | 0x80 | 0x1000 | 0x200000 | 0x100000 | 0x800000, 0x200, ID_EDIT);
        SendMessageW(g_edit, 0xC5, MAXCH, 0);
        SendMessageW(g_edit, 0x30, (u64)g_font, 1);
        g_edit_orig = (WNDPROC_)(u64)SetWindowLongPtrW(g_edit, -4, (long long)(u64)edit_proc);
        { static unsigned ts = 12; SendMessageW(g_edit, 0xCB, 1, (long long)&ts); }
        SendMessageW(g_edit, 0xD3, 3, (14 << 16) | 14);
        g_out = mk(W_("EDIT"), W_(""), 4 | 0x40 | 0x800 | 0x200000 | 0x800000, 0x200, ID_OUT);
        SendMessageW(g_out, 0x30, (u64)g_font, 1);
        g_status = mk(W_("STATIC"), W_(""), 0x200, 0, ID_STATUS);
        SendMessageW(g_status, 0x30, (u64)g_ui_font, 1);
        apply_theme();
        SetTimer(h, 2, 400, 0);
        return 0;
    }
    case 0x133: case 0x138: {
        HWND c = (HWND)l; u32 bg, fg;
        if (c == g_edit) { bg = g_theme ? C_RGB(8, 14, 34) : C_RGB(255, 255, 255); fg = g_theme ? C_RGB(222, 232, 250) : C_RGB(24, 32, 60); SetBkColor((HANDLE)w, bg); SetTextColor((HANDLE)w, fg); return (long long)g_br_edit; }
        if (c == g_out) { bg = g_theme ? C_RGB(14, 28, 64) : C_RGB(238, 242, 252);
                          fg = g_out_kind == 2 ? (g_theme ? C_RGB(255, 125, 120) : C_RGB(190, 30, 30)) : g_out_kind == 1 ? (g_theme ? C_RGB(120, 225, 160) : C_RGB(15, 120, 60)) : (g_theme ? C_RGB(210, 224, 248) : C_RGB(24, 32, 60));
                          SetBkColor((HANDLE)w, bg); SetTextColor((HANDLE)w, fg); return (long long)g_br_out; }
        if (c == g_status) { SetBkColor((HANDLE)w, g_theme ? C_RGB(12, 20, 48) : C_RGB(232, 238, 252)); SetTextColor((HANDLE)w, g_theme ? C_RGB(150, 180, 230) : C_RGB(50, 70, 130)); return (long long)g_br_win; }
        break; }
    case 0x14: { RECT_ rc, bar; GetClientRect(h, &rc); FillRect((HANDLE)w, &rc, g_br_win); bar = rc; bar.b = BAR_H; FillRect((HANDLE)w, &bar, g_br_bar); return 1; }
    case 5: layout((int)(l & 0xFFFF), (int)((l >> 16) & 0xFFFF)); return 0;
    case 0x111: {
        int id = (int)(w & 0xFFFF), note = (int)((w >> 16) & 0xFFFF);
        if (id == ID_EDIT && note == 0x300) { if (!g_loading && !g_modified) { g_modified = 1; update_title(); } return 0; }
        if (note != 0) return 0;
        switch (id) {
        case ID_NEW:
            if (!confirm_discard()) return 0;
            g_loading = 1; SetWindowTextW(g_edit, W_("")); g_loading = 0;
            g_file[0] = 0; g_modified = 0; g_cp = 65001; set_out("", 0); update_title(); return 0;
        case ID_OPEN: {
            char p[300];
            if (!confirm_discard()) return 0;
            if (!pick_file(0, p, sizeof p)) return 0;
            if (load_file(p)) { g_file[0] = 0; ael_cat(g_file, sizeof g_file, p); set_out("", 0); update_title(); }
            return 0;
        }
        case ID_SAVE: cmd_save(0); return 0;
        case ID_SAVEAS: cmd_save(1); return 0;
        case ID_CHECK: cmd_axlib(0); return 0;
        case ID_TRANS: cmd_axlib(1); return 0;
        case ID_BUILD: cmd_axlib(2); return 0;
        case ID_INST: cmd_axlib(3); return 0;
        case ID_THEME: g_theme = !g_theme; apply_theme(); return 0;
        }
        return 0;
    }
    case 0x113: if (w == 2) update_status(); return 0;
    case 0x10: if (!confirm_discard()) return 0; DestroyWindow(h); return 0;
    case 2: PostQuitMessage(0); return 0;
    case 0x7: SetFocus(g_edit); return 0;
    }
    return DefWindowProcW(h, m, w, l);
}
static void parse_cmdline(char *out, unsigned cap) {
    const char *c = GetCommandLineA(); unsigned o = 0;
    out[0] = 0;
    if (*c == '"') { c++; while (*c && *c != '"') c++; if (*c) c++; } else while (*c && *c != ' ') c++;
    while (*c == ' ') c++;
    if (*c == '"') c++;
    while (*c && *c != '"' && o + 1 < cap) out[o++] = *c++;
    out[o] = 0;
}
void axlide_main(void) {
    WNDCLASSEXW wc; MSG_ msg; char arg[300], self[300]; unsigned i, last = 0, prev = 0;
    GetModuleFileNameA(0, self, sizeof self);             /* <root>\aeloxis\axlib_ide.exe */
    for (i = 0; self[i]; i++) if (self[i] == '\\') { prev = last; last = i; }
    memcpy(g_root, self, prev); g_root[prev] = 0;
    if (!g_root[0]) ael_cat(g_root, sizeof g_root, "C:\\Aeloxis");
    memset(&wc, 0, sizeof wc);
    wc.cb = sizeof wc; wc.proc = wndproc; wc.cursor = LoadCursorW(0, (const u16 *)(u64)32512);
    wc.cls = W_("AeloxislibcStudioClass");
    wc.icon = LoadImageW(GetModuleHandleA(0), (const u16 *)(u64)1, 1, 0, 0, 0x40); wc.iconsm = wc.icon;
    RegisterClassExW(&wc);
    CreateWindowExW(0, wc.cls, W_("Aeloxislibc Studio"), 0x00CF0000 | 0x10000000, (int)0x80000000, (int)0x80000000, 1100, 740, 0, 0, 0, 0);
    if (!g_main) ExitProcess(1);
    ShowWindow(g_main, 5); UpdateWindow(g_main);
    parse_cmdline(arg, sizeof arg);
    if (arg[0] && load_file(arg)) { g_file[0] = 0; ael_cat(g_file, sizeof g_file, arg); }
    update_title(); update_status();
    SetFocus(g_edit);
    while (GetMessageW(&msg, 0, 0, 0) > 0) {
        if (msg.msg == 0x100) {
            int ctrl = GetKeyState(0x11) < 0;
            if (msg.h == g_edit && msg.w == 0x0D && !ctrl) {            /* Enter : เยื้องตามบรรทัดบน (+2 หลัง fn / while / if / else) */
                static u16 ins[200]; int ls, caret, o = 0, j, ts, more = 0; u32 a = 0, b = 0;
                SendMessageW(g_edit, 0xB0, (u64)&a, (long long)&b); caret = (int)a;
                GetWindowTextW(g_edit, g_cw, MAXCH);
                ls = caret; while (ls > 0 && g_cw[ls - 1] != '\n') ls--;
                ins[o++] = '\r'; ins[o++] = '\n';
                for (j = ls; j < caret && (g_cw[j] == ' ' || g_cw[j] == '\t') && o < 150; j++) ins[o++] = g_cw[j];
                ts = j;
                if (tok_is(&g_cw[ts], 2, "fn") || (caret - ts >= 5 && tok_is(&g_cw[ts], 5, "while")) || (caret - ts >= 2 && tok_is(&g_cw[ts], 2, "if")) || (caret - ts >= 4 && tok_is(&g_cw[ts], 4, "else"))) more = 1;
                if (more) { ins[o++] = ' '; ins[o++] = ' '; }
                ins[o] = 0; SendMessageW(g_edit, 0xC2, 1, (long long)ins); continue;
            }
            if (msg.w == 0x74) { SendMessageW(g_main, 0x111, ID_BUILD, 0); continue; }
            if (msg.w == 0x75) { SendMessageW(g_main, 0x111, ID_INST, 0); continue; }
            if (msg.w == 0x76) { SendMessageW(g_main, 0x111, ID_TRANS, 0); continue; }
            if (msg.w == 0x78) { SendMessageW(g_main, 0x111, ID_CHECK, 0); continue; }
            if (ctrl && msg.w == 'S') { SendMessageW(g_main, 0x111, ID_SAVE, 0); continue; }
            if (ctrl && msg.w == 'O') { SendMessageW(g_main, 0x111, ID_OPEN, 0); continue; }
            if (ctrl && msg.w == 'N') { SendMessageW(g_main, 0x111, ID_NEW, 0); continue; }
        }
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }
    ExitProcess((DWORD)msg.w);
}
