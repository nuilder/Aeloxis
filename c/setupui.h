/* setupui.h - หน้าต่างติดตั้ง (wizard) ของ aeloxis-setup : ยินดีต้อนรับ+ตัวเลือก -> กำลังติดตั้ง (แถบความคืบหน้า) -> เสร็จ
   ตรรกะการติดตั้งอยู่ใน setup.c ทั้งหมด (ทำงานเป็นธุรกรรม ย้อนกลับได้) ; ไฟล์นี้เป็นแค่หน้าตา :
       ui_welcome()        แสดงหน้าแรก รอผู้ใช้กด Install (กด Cancel = จบโปรแกรมโดยไม่เปลี่ยนอะไร)
       ui_want_shortcut()  / ui_want_assoc()   ตัวเลือกที่ผู้ใช้ติ๊กไว้
       ui_progress(%,ข้อความ)   ระหว่างติดตั้ง
       ui_done()           หน้าสุดท้าย (+ เปิด IDE ถ้าผู้ใช้เลือก)
   ตอนทดสอบบน Linux (AEL_NATIVE_TEST) ใช้กล่องข้อความแบบเดิม เพื่อให้ชุดทดสอบเดิมยังตรวจได้ครบ */
#ifndef AEL_SETUPUI_H
#define AEL_SETUPUI_H

static const char UI_INFO0[] =
    "Install location:   C:\\Aeloxis      (an existing install is replaced)\r\n\r\n"
    "Installs:  the core engine (aeloxisc), the assembler (fasmg), the IDE,\r\n"
    "           docs, examples and the inc\\ packages (py lua c lib hdd ssd gpu hw).\r\n\r\n"
    "Also changes:  system Path + AELOXIS_HOME, and the Apps list entry.\r\n"
    "Uninstall removes all of it.  If anything fails, setup rolls everything back.";

#ifdef AEL_NATIVE_TEST
static int ui_welcome(void) {
    return ask("This will install Aeloxis to C:\\Aeloxis\n"
               "(Aeloxis core engine, FASM2 assembler, IDE)\n\n"
               "It will also change:\n"
               "  - system Path (adds C:\\Aeloxis\\aeloxis and ...\\aeloxiside) and AELOXIS_HOME\n"
               "  - the .axis file type (HKLM\\Software\\Classes)\n"
               "  - the Apps list entry (so you can uninstall it)\n\n"
               "If C:\\Aeloxis (or an old C:\\Pasm install) exists it is DELETED and replaced -\n"
               "Aeloxis is never installed twice. Path is edited entry by entry\n"
               "(your original is saved as AeloxisPathBackup).\n\nContinue?");
}
static int ui_want_shortcut(void) { return ask("Create a desktop shortcut for the Aeloxis IDE?"); }
static int ui_want_assoc(void) { return 1; }
static int ui_want_kit(void) { return ask("Also install the Aeloxislibc kit (axlib.exe)?\n\nIt compiles your own libraries (.axl -> fasm -> encrypted .bin),\nlike a JDK for Aeloxis. Choose No if you only want to write programs."); }
static void ui_progress(int pct, const char *text) { (void)pct; (void)text; }
static void ui_done(void) {
    msg("Aeloxis is installed in C:\\Aeloxis\n\n"
        "  aeloxis\\aeloxisc.exe     core engine (fasm2)  .axis -> assembly\n"
        "  aeloxis\\fasmg.exe        assembler            assembly -> .bin/.exe/.elf\n"
        "  aeloxiside\\aeloxis_ide.exe   the IDE (checks your code, sends it to the core)\n"
        "  aeloxis\\build.bat <file.axis> [bin|exe|elf]   command-line build\n"
        "  aeloxis\\inc\\  packages, encrypted .bin (in:py in:lua in:c in:hdd in:ssd in:gpu in:hw ...)\n"
        "  aeloxis\\axlib.exe       Aeloxislibc kit (only if you chose it): .axl -> fasm -> encrypted .bin\n"
        "  examples\\  docs\\\n\n"
        "Optional icon: put a file named icon.ico in C:\\Aeloxis\\icon\\\n\n"
        "Open a new terminal (or log off/on) for the Path change to take effect.\n"
        "Log: %TEMP%\\aeloxis-setup.log", MB_ICONINFO);
}
#else

#include "logo_wordmark.h"
#define WZ_W 600
#define WZ_H 440
#define WZ_HEAD 74
#define WZ_FOOT 66
static HWND wz, wz_info, wz_stat, wz_chk1, wz_chk2, wz_chk3, wz_chk4, wz_ok, wz_cancel;
static HANDLE wz_font, wz_font_big, wz_br_white, wz_br_head, wz_br_foot, wz_br_bar, wz_br_bg;
static int wz_page, wz_pct, wz_click;
static int wz_opt_shortcut = 1, wz_opt_assoc = 1, wz_opt_kit = 1;

static void wz_text(HWND h, const char *s) {
    static u16 w[1400];
    MultiByteToWideChar(65001, 0, s, -1, w, 1399);
    SetWindowTextW(h, w);
}
static void wz_paint(HWND h) {
    PAINTSTRUCT_ ps; HANDLE dc = BeginPaint(h, &ps); RECT_ c, r;
    GetClientRect(h, &c);
    r.l = 0; r.t = 0; r.r = c.r; r.b = WZ_HEAD; FillRect(dc, &r, wz_br_head);
    r.t = c.b - WZ_FOOT; r.b = c.b; FillRect(dc, &r, wz_br_foot);
    SetBkMode(dc, 1);
    { BITMAPINFOHEADER_ bi; memset(&bi, 0, sizeof bi); bi.size = sizeof bi; bi.w = LOGO_W; bi.h = LOGO_H; bi.planes = 1; bi.bpp = 32;
      SetDIBitsToDevice(dc, 36, 8, LOGO_W, LOGO_H, 0, 0, 0, LOGO_H, logo_px, &bi, 0); }
    SelectObject(dc, wz_font); SetTextColor(dc, 0xE6D2B4);
    TextOutW(dc, 38, 48, L"Setup  -  assembler-like language, Lua / Python-easy syntax", 58);
    if (wz_page == 1) {                                          /* แถบความคืบหน้า */
        int bx = 40, by = 214, bw = c.r - 80, bh = 20, fill = bw * wz_pct / 100;
        r.l = bx; r.t = by; r.r = bx + bw; r.b = by + bh; FillRect(dc, &r, wz_br_bg);
        r.r = bx + fill; if (fill > 0) FillRect(dc, &r, wz_br_bar);
    }
    EndPaint(h, &ps);
}
static long long __stdcall wz_proc(HWND h, u32 m, u64 w, long long l) {
    switch (m) {
    case 0x14: { RECT_ rc; GetClientRect(h, &rc); FillRect((HANDLE)w, &rc, wz_br_white); return 1; }   /* WM_ERASEBKGND */
    case 0x0F: wz_paint(h); return 0;                                                                  /* WM_PAINT */
    case 0x138: SetBkColor((HANDLE)w, 0xFFFFFF); SetTextColor((HANDLE)w, 0x303030); return (long long)wz_br_white;   /* WM_CTLCOLORSTATIC */
    case 0x111: { u32 id = (u32)(w & 0xFFFF); if (id == 1 || id == 2) wz_click = (int)id; return 0; }   /* WM_COMMAND */
    case 0x10: if (wz_page == 1) return 0; wz_click = 2; return 0;                                     /* WM_CLOSE: ไม่ให้ปิดกลางการติดตั้ง */
    }
    return DefWindowProcW(h, m, w, l);
}
static HWND wz_mk(const u16 *cls, const u16 *txt, u32 style, int x, int y, int w, int h, int id) {
    HWND c = CreateWindowExW(0, cls, txt, 0x40000000 | 0x10000000 | style, x, y, w, h, wz, (HANDLE)(u64)id, GetModuleHandleA(0), 0);
    if (c) SendMessageW(c, 0x30, (u64)wz_font, 1);
    return c;
}
static void wz_pump(void) {
    MSG_ m;
    while (PeekMessageW(&m, 0, 0, 0, 1)) { TranslateMessage(&m); DispatchMessageW(&m); }
}
static void wz_wait(void) {                                      /* รอจนผู้ใช้กดปุ่ม */
    MSG_ m;
    wz_click = 0;
    while (!wz_click && GetMessageW(&m, 0, 0, 0)) { TranslateMessage(&m); DispatchMessageW(&m); }
}
static void wz_create(void) {
    WNDCLASSEXW wc; RECT_ c; int sw, sh, ow = WZ_W + 16, oh = WZ_H + 39;
    wz_br_white = CreateSolidBrush(0xFFFFFF); wz_br_head = CreateSolidBrush(0x442A1F); wz_br_foot = CreateSolidBrush(0xF0F0F0);
    wz_br_bar = CreateSolidBrush(0xD77800); wz_br_bg = CreateSolidBrush(0xE3E3E3);
    wz_font = CreateFontW(-15, 0, 0, 0, 400, 0, 0, 0, 1, 0, 0, 5, 0, L"Segoe UI");
    wz_font_big = CreateFontW(-28, 0, 0, 0, 700, 0, 0, 0, 1, 0, 0, 5, 0, L"Segoe UI");
    memset(&wc, 0, sizeof wc);
    wc.cb = sizeof wc; wc.proc = wz_proc; wc.inst = GetModuleHandleA(0); wc.cursor = LoadCursorW(0, (const u16 *)32512);
    wc.icon = LoadImageW(GetModuleHandleA(0), (const u16 *)(u64)1, 1 /*IMAGE_ICON*/, 0, 0, 0x40); wc.iconsm = wc.icon;   /* ไอคอนที่ฝังใน exe */
    wc.brush = wz_br_white; wc.cls = L"AeloxisSetupWindow";
    RegisterClassExW(&wc);
    sw = GetSystemMetrics(0); sh = GetSystemMetrics(1);
    wz = CreateWindowExW(0, L"AeloxisSetupWindow", L"Aeloxis Setup", 0xCA0000, (sw - ow) / 2, (sh - oh) / 2 - 20, ow, oh, 0, 0, wc.inst, 0);
    if (!wz) return;
    GetClientRect(wz, &c);
    wz_info = wz_mk(L"STATIC", L"", 0, 40, WZ_HEAD + 20, c.r - 80, 190, 0);
    wz_stat = wz_mk(L"STATIC", L"", 0, 40, 170, c.r - 80, 36, 0);
    wz_chk1 = wz_mk(L"BUTTON", L"Create a desktop shortcut for the Aeloxis IDE", 3 | 0x10000, 40, WZ_HEAD + 214, c.r - 80, 24, 0);
    wz_chk2 = wz_mk(L"BUTTON", L"Open .axis files with the Aeloxis IDE (file association)", 3 | 0x10000, 40, WZ_HEAD + 242, c.r - 80, 24, 0);
    wz_chk4 = wz_mk(L"BUTTON", L"Install the Aeloxislibc kit (axlib: build your own encrypted libraries, like a JDK)", 3 | 0x10000, 40, WZ_HEAD + 270, c.r - 80, 24, 0);
    wz_chk3 = wz_mk(L"BUTTON", L"Open the Aeloxis IDE now", 3 | 0x10000, 40, WZ_HEAD + 214, c.r - 80, 24, 0);
    wz_ok = wz_mk(L"BUTTON", L"Install", 1 | 0x10000, c.r - 224, c.b - WZ_FOOT + 18, 100, 30, 1);
    wz_cancel = wz_mk(L"BUTTON", L"Cancel", 0x10000, c.r - 116, c.b - WZ_FOOT + 18, 100, 30, 2);
    SendMessageW(wz_chk1, 0xF1, 1, 0); SendMessageW(wz_chk2, 0xF1, 1, 0); SendMessageW(wz_chk3, 0xF1, 1, 0); SendMessageW(wz_chk4, 0xF1, 1, 0);
    ShowWindow(wz_stat, 0); ShowWindow(wz_chk3, 0);
    ShowWindow(wz, 5); UpdateWindow(wz);
}
static int ui_welcome(void) {
    wz_create();
    if (!wz) return 1;                                           /* สร้างหน้าต่างไม่ได้ -> ติดตั้งต่อด้วยค่าเริ่มต้น (ไม่ถามซ้ำแบบเดิม) */
    wz_text(wz_info, UI_INFO0);
    wz_page = 0; InvalidateRect(wz, 0, 1);
    wz_wait();
    if (wz_click == 2) ExitProcess(0);                           /* Cancel : ยังไม่ได้เปลี่ยนอะไรเลย */
    wz_opt_shortcut = SendMessageW(wz_chk1, 0xF0, 0, 0) == 1;
    wz_opt_assoc = SendMessageW(wz_chk2, 0xF0, 0, 0) == 1;
    wz_opt_kit = SendMessageW(wz_chk4, 0xF0, 0, 0) == 1;
    wz_page = 1; wz_pct = 0;
    ShowWindow(wz_info, 0); ShowWindow(wz_chk1, 0); ShowWindow(wz_chk2, 0); ShowWindow(wz_chk4, 0); ShowWindow(wz_cancel, 0);
    EnableWindow(wz_ok, 0);
    ShowWindow(wz_stat, 5);
    wz_text(wz_stat, "Starting...");
    InvalidateRect(wz, 0, 1); UpdateWindow(wz);
    return 1;
}
static int ui_want_shortcut(void) { return wz ? wz_opt_shortcut : 1; }
static int ui_want_assoc(void) { return wz ? wz_opt_assoc : 1; }
static int ui_want_kit(void) { return wz ? wz_opt_kit : 1; }
static void ui_progress(int pct, const char *text) {
    if (!wz) return;
    wz_pct = pct < 0 ? 0 : pct > 100 ? 100 : pct;
    wz_text(wz_stat, text);
    InvalidateRect(wz, 0, 0); UpdateWindow(wz);
    wz_pump();
}
static void ui_done(void) {
    STARTUPINFOA si; PROCESS_INFORMATION pi; char cmd[400];
    if (!wz) {
        msg("Aeloxis is installed in C:\\Aeloxis\n\nOpen a new terminal (or log off/on) for the Path change to take effect.\nLog: %TEMP%\\aeloxis-setup.log", MB_ICONINFO);
        return;
    }
    wz_page = 2;
    ShowWindow(wz_stat, 0); ShowWindow(wz_info, 5); ShowWindow(wz_chk3, 5);
    wz_text(wz_info,
        "Aeloxis is installed.\r\n\r\n"
        "  IDE:           C:\\Aeloxis\\aeloxiside\\aeloxis_ide.exe\r\n"
        "  Command line:  aeloxisc, fasmg, build.bat   (open a NEW terminal so the Path change applies)\r\n"
        "  Packages:      C:\\Aeloxis\\aeloxis\\inc\\   (in:py in:lua in:c in:hdd in:ssd in:gpu in:hw ...)\r\n"
        "  Docs:          C:\\Aeloxis\\docs\\LANGUAGE.txt      Examples: C:\\Aeloxis\\examples\\\r\n\r\n"
        "Optional icon: put a file named icon.ico in C:\\Aeloxis\\icon\\\r\n"
        "Log: %TEMP%\\aeloxis-setup.log");
    wz_text(wz_ok, "Finish"); EnableWindow(wz_ok, 1);
    InvalidateRect(wz, 0, 1); UpdateWindow(wz);
    wz_wait();
    if (SendMessageW(wz_chk3, 0xF0, 0, 0) == 1) {
        memset(&si, 0, sizeof si); si.cb = sizeof si;
        cmd[0] = 0; ael_cat(cmd, sizeof cmd, "\""); ael_cat(cmd, sizeof cmd, IDE_EXE); ael_cat(cmd, sizeof cmd, "\"");
        if (CreateProcessA(0, cmd, 0, 0, 0, 0, 0, ROOT, &si, &pi)) { CloseHandle(pi.hThread); CloseHandle(pi.hProcess); }
    }
    DestroyWindow(wz);
}
#endif
#endif
