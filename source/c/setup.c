/* aeloxis-setup.exe  (C, freestanding, ไม่พึ่ง CRT)
   ติดตั้ง/ถอนการติดตั้ง Aeloxis ที่ C:\Aeloxis
   - ต้องรันแบบ Administrator (manifest requireAdministrator -> UAC)
   - ติดตั้งซ้ำ = ลบของเก่าทิ้งทั้งหมดก่อน (ไม่สร้างไฟล์ใหม่ข้าง ๆ ของเก่า) ถ้าลบไม่หมด = หยุด ไม่แตะอะไรเพิ่ม
   - ตั้งค่าแต่ละอย่างครั้งเดียว: Path ถูกอ่านเป็น entry ๆ ตัดของเราออกก่อนค่อยเติม (ไม่ซ้ำ)
   - ไม่แตะตัวแปร INCLUDE ของระบบ; Path เขียนกลับด้วยชนิดเดิม (REG_EXPAND_SZ ไม่ถูกแปลงเป็น REG_SZ)
   - payload.zip อยู่ข้าง exe (STORED) */
#include "winapi.h"

#define ROOT        "C:\\Aeloxis"
#define IDE_EXE     ROOT "\\aeloxiside\\aeloxis_ide.exe"
#define ICON_FILE   ROOT "\\icon\\icon.ico"
#define UNINST_EXE  ROOT "\\uninstall.exe"
#define VERSION     "1.0.2"
#define TITLE       "aeloxis-setup"

#define ENV_HKLM    "SYSTEM\\CurrentControlSet\\Control\\Session Manager\\Environment"
#define ENV_HKCU    "Environment"
#define K_UNINST    "SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\Aeloxis"
#define K_UNINST_OLD "SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\pasm"
#define PROGID      "AeloxisSource"
#define PROGID_L    "AeloxislibcSource"                  /* .axl : ไลบรารี Aeloxislibc (ไอคอนของตัวเอง) */
#define LIBIDE_EXE  ROOT "\\aeloxis\\axlib_ide.exe"

static const char *const DROP[] = { ROOT, "C:\\Pasm" };
#define NDROP 2

static HANDLE g_log = 0;
static char g_buf[1100], g_self[300], g_dir[300], g_tmp[300];
static u8 *g_zip = 0; static u32 g_zip_size = 0;

/* ------------------------------------------------------------------ log / ui */
static void log_raw(const char *s) {
    DWORD w;
    if (g_log && g_log != INVALID_HANDLE) WriteFile(g_log, s, ael_len(s), &w, 0);
}
static void log_line(const char *s) { log_raw(s); log_raw("\r\n"); }
static void log_kv(const char *a, const char *b) { log_raw(a); log_raw(b); log_raw("\r\n"); }
static void msg(const char *text, DWORD flags) { MessageBoxA(0, text, TITLE, flags); }
static int ask(const char *text) { return MessageBoxA(0, text, TITLE, MB_YESNO | MB_ICONQUESTION) == IDYES; }
#include "setupui.h"
static char g_lock1[300];                   /* ไฟล์แรกที่ติดล็อก (ไว้บอกผู้ใช้) */
static int g_txn = 0;                       /* 1 = กำลังติดตั้ง: die() ต้องย้อนทุกอย่างกลับก่อน */
static int g_rb_bad = 0;                    /* ย้อนกลับแล้วยังเหลือบางอย่างที่คืนไม่ได้ */
static char g_dmsg[700];
static void rollback_all(void);
static void die(const char *text) {
    int undo = g_txn;
    log_line(text);
    if (g_txn) { g_txn = 0; rollback_all(); }
    g_dmsg[0] = 0; ael_cat(g_dmsg, sizeof g_dmsg, text);
    if (undo) ael_cat(g_dmsg, sizeof g_dmsg, g_rb_bad
        ? "\n\nSetup tried to undo its changes but some could not be restored - see %TEMP%\\aeloxis-setup.log"
        : "\n\nSetup was ROLLED BACK: every change was undone (a previous install was restored). Nothing is half-installed.");
    msg(g_dmsg, MB_ICONERROR); ExitProcess(1);
}

/* ------------------------------------------------------------------ files */
static int exists(const char *p) { return GetFileAttributesA(p) != INVALID_ATTR; }

static void ensure_dirs(char *p) {            /* mkdir -p : สร้างทุกระดับจนถึง '\' ตัวสุดท้าย */
    unsigned i;
    for (i = 3; p[i]; i++)
        if (p[i] == '\\') { p[i] = 0; CreateDirectoryA(p, 0); p[i] = '\\'; }
}

static int join(char *out, unsigned cap, const char *a, const char *b) {
    out[0] = 0;
    if (ael_cat(out, cap, a) || ael_cat(out, cap, "\\") || ael_cat(out, cap, b)) return -1;
    return 0;
}

/* ลบทั้งต้นไม้ - ไม่เดินตาม junction/symlink (ลบแค่ตัวลิงก์เอง) คืนจำนวนที่ลบไม่ได้ */
static int delete_tree(const char *dir, int depth) {
    WIN32_FIND_DATAA fd; HANDLE h; char pat[600], child[600]; int fails = 0;
    if (depth > 40) return 1;
    if (join(pat, sizeof pat, dir, "*")) return 1;
    h = FindFirstFileA(pat, &fd);
    if (h != INVALID_HANDLE) {
        do {
            if ((fd.name[0] == '.' && !fd.name[1]) || (fd.name[0] == '.' && fd.name[1] == '.' && !fd.name[2])) continue;
            if (join(child, sizeof child, dir, fd.name)) { fails++; continue; }
            if (fd.attr & ATTR_REPARSE) {
                if (fd.attr & ATTR_DIR) { if (!RemoveDirectoryA(child)) fails++; }
                else { SetFileAttributesA(child, 0x80); if (!DeleteFileA(child)) fails++; }
            } else if (fd.attr & ATTR_DIR) {
                fails += delete_tree(child, depth + 1);
                if (!RemoveDirectoryA(child)) fails++;
            } else {
                SetFileAttributesA(child, 0x80);
                if (!DeleteFileA(child)) fails++;
            }
        } while (FindNextFileA(h, &fd));
        FindClose(h);
    }
    return fails;
}

/* ตรวจก่อนลบจริง: ทุกไฟล์ต้องเปิดแบบ "ขอลบ" ได้ (ไม่ถูกโปรแกรมอื่น/exe ที่กำลังรันล็อก) คืนจำนวนไฟล์ที่ติดล็อก */
static int preflight_tree(const char *dir, int depth, const char *skip) {
    WIN32_FIND_DATAA fd; HANDLE h; char pat[600], child[600]; int locked = 0;
    if (depth > 40) return 1;
    if (join(pat, sizeof pat, dir, "*")) return 1;
    h = FindFirstFileA(pat, &fd);
    if (h == INVALID_HANDLE) return 0;
    do {
        if ((fd.name[0] == '.' && !fd.name[1]) || (fd.name[0] == '.' && fd.name[1] == '.' && !fd.name[2])) continue;
        if (join(child, sizeof child, dir, fd.name)) { locked++; continue; }
        if (fd.attr & ATTR_REPARSE) continue;
        if (fd.attr & ATTR_DIR) locked += preflight_tree(child, depth + 1, skip);
        else if (!(fd.attr & ATTR_RO) && !(skip && ael_eq_ci(child, skip))) {
            HANDLE f = CreateFileA(child, 0x00010000 /*DELETE*/, 0, 0, OPEN_EXISTING, 0, 0);
            if (f == INVALID_HANDLE && ael_eq_ci(child, UNINST_EXE)) {   /* uninstall.exe ค้าง: ลองย้ายหนี / ลบทิ้ง */
                DeleteFileA(child);
                if (!exists(child) || MoveFileA(child, "C:\\Aeloxis.stale-uninstall.exe")) { DeleteFileA("C:\\Aeloxis.stale-uninstall.exe"); log_kv("stale uninstall.exe removed: ", child); continue; }
            }
            if (f == INVALID_HANDLE) { log_kv("LOCKED: ", child); if (!g_lock1[0]) { g_lock1[0] = 0; ael_cat(g_lock1, sizeof g_lock1, child); } locked++; }
            else CloseHandle(f);
        }
    } while (FindNextFileA(h, &fd));
    FindClose(h);
    return locked;
}

/* ------------------------------------------------------------------ registry */
static int reg_set(HKEY root, const char *key, const char *name, DWORD type, const void *data, DWORD len) {
    HKEY k; DWORD disp; int rc;
    if (RegCreateKeyExA(root, key, 0, 0, 0, KEY_SET_VALUE, 0, &k, &disp)) return -1;
    rc = (int)RegSetValueExA(k, name, 0, type, (const u8 *)data, len);
    RegCloseKey(k);
    return rc ? -1 : 0;
}
static int reg_set_sz(HKEY root, const char *key, const char *name, const char *s) {
    return reg_set(root, key, name, REG_SZ_, s, ael_len(s) + 1);
}
/* อ่านค่า (default)/ชื่อ เป็นข้อความ คืน 1 = มีค่า */
static int reg_get_sz(HKEY root, const char *key, const char *name, char *out, DWORD cap) {
    HKEY k; DWORD type = 0, n = cap - 1; int ok = 0;
    if (RegOpenKeyExA(root, key, 0, KEY_QUERY_VALUE, &k)) return 0;
    if (!RegQueryValueExA(k, name, 0, &type, (u8 *)out, &n) && (type == REG_SZ_ || type == REG_EXPAND_SZ_)) { out[n] = 0; ok = 1; }
    RegCloseKey(k);
    return ok;
}
static void reg_del(HKEY root, const char *key) { RegDeleteKeyA(root, key); }

static void broadcast_env(void) {
    u64 r;
    SendMessageTimeoutA((HWND)(u64)0xFFFF, WM_SETTINGCHANGE, 0, (long long)"Environment", 2 /*ABORTIFHUNG*/, 5000, &r);
}

/* ---- environment ----
   install=1 : HKLM (ระบบ) เติม Path + AELOXIS_HOME ; HKCU = เก็บกวาดของเก่าอย่างเดียว
   install=0 : ถอนของเราออกจากทั้งสอง hive
   INCLUDE: ลบเฉพาะค่าที่ตัวติดตั้งรุ่นก่อนเคยตั้งไว้เอง (ตรงกับ path ของเรา/pasm เท่านั้น) */
static char g_pathold[33000], g_pathnew[33000];

static int env_update(HKEY root, const char *subkey, int install, int is_system) {
    HKEY k; DWORD type = 0, cb; LONG_ rc; int n; int errs = 0;
    if (RegOpenKeyExA(root, subkey, 0, KEY_QUERY_VALUE | KEY_SET_VALUE, &k)) { log_kv("env: cannot open ", subkey); return (install && is_system) ? 1 : 0; }

    cb = 1000;
    if (!RegQueryValueExA(k, "INCLUDE", 0, &type, (u8 *)g_pathold, &cb) && cb < 1000) {
        g_pathold[cb] = 0;
        if (ael_eq_ci(g_pathold, ROOT "\\aeloxis\\include") || ael_eq_ci(g_pathold, "C:\\Pasm\\pasm\\include"))
            RegDeleteValueA(k, "INCLUDE");
    }

    if (install && is_system) { if (RegSetValueExA(k, "AELOXIS_HOME", 0, REG_SZ_, (const u8 *)ROOT, sizeof ROOT)) { log_line("env: write AELOXIS_HOME failed"); errs++; } }
    else RegDeleteValueA(k, "AELOXIS_HOME");

    cb = sizeof g_pathold - 2;
    rc = RegQueryValueExA(k, "Path", 0, &type, (u8 *)g_pathold, &cb);
    if (rc == 0 && (type == REG_SZ_ || type == REG_EXPAND_SZ_)) {
        g_pathold[cb] = 0;
        n = ael_path_rebuild(g_pathold, g_pathnew, sizeof g_pathnew, DROP, NDROP,
                             (install && is_system) ? ROOT "\\aeloxis;" ROOT "\\aeloxiside" : 0);
        if (n < 0) { log_line("env: Path too long - left untouched"); if (install && is_system) errs++; }
        else if (!ael_eq_ci(g_pathold, g_pathnew) || (install && is_system)) {
            if (install && is_system) {                     /* สำรอง Path เดิมไว้ครั้งแรกครั้งเดียว */
                DWORD t2, c2 = 4;
                char probe[4];
                if (RegQueryValueExA(k, "AeloxisPathBackup", 0, &t2, (u8 *)probe, &c2) == 0 || c2 > 4) { }
                else RegSetValueExA(k, "AeloxisPathBackup", 0, type, (const u8 *)g_pathold, cb + 1);
            }
            if (RegSetValueExA(k, "Path", 0, type, (const u8 *)g_pathnew, (DWORD)n + 1)) { log_line("env: write Path failed"); errs++; }
            else log_kv("env: Path updated in ", subkey);
        }
    } else if (rc == 2 && install && is_system) {
        n = ael_path_rebuild("", g_pathnew, sizeof g_pathnew, DROP, NDROP, ROOT "\\aeloxis;" ROOT "\\aeloxiside");
        if (n > 0 && RegSetValueExA(k, "Path", 0, REG_EXPAND_SZ_, (const u8 *)g_pathnew, (DWORD)n + 1)) errs++;
    } else if (rc != 2) { log_line("env: Path unreadable/unusual type - left untouched"); if (install && is_system) errs++; }

    if (!install && is_system) RegDeleteValueA(k, "AeloxisPathBackup");
    RegCloseKey(k);
    return errs;
}

/* ---- file association .axis ---- */
static void assoc_remove_root(HKEY r, int also_ext) {
    char cur[128];
    reg_del(r, "Software\\Classes\\" PROGID "\\shell\\open\\command");
    reg_del(r, "Software\\Classes\\" PROGID "\\shell\\open");
    reg_del(r, "Software\\Classes\\" PROGID "\\shell");
    reg_del(r, "Software\\Classes\\" PROGID "\\DefaultIcon");
    reg_del(r, "Software\\Classes\\" PROGID);
    reg_del(r, "Software\\Classes\\" PROGID_L "\\shell\\open\\command");
    reg_del(r, "Software\\Classes\\" PROGID_L "\\shell\\open");
    reg_del(r, "Software\\Classes\\" PROGID_L "\\shell");
    reg_del(r, "Software\\Classes\\" PROGID_L "\\DefaultIcon");
    reg_del(r, "Software\\Classes\\" PROGID_L);
    if (also_ext) {
        if (reg_get_sz(r, "Software\\Classes\\.axl", 0, cur, sizeof cur) && ael_eq_ci(cur, PROGID_L))
            reg_del(r, "Software\\Classes\\.axl");
        /* ลบนามสกุลเฉพาะที่ชี้มาที่ของเรา (ไม่ทับของโปรแกรมอื่น) */
        if (reg_get_sz(r, "Software\\Classes\\.axis", 0, cur, sizeof cur) && ael_eq_ci(cur, PROGID))
            reg_del(r, "Software\\Classes\\.axis");
        if (reg_get_sz(r, "Software\\Classes\\.aeloxis", 0, cur, sizeof cur) && ael_eq_ci(cur, PROGID))
            reg_del(r, "Software\\Classes\\.aeloxis");
        if (reg_get_sz(r, "Software\\Classes\\.pasm", 0, cur, sizeof cur) && ael_eq_ci(cur, "PasmSource"))
            reg_del(r, "Software\\Classes\\.pasm");
    }
    reg_del(r, "Software\\Classes\\PasmSource\\shell\\open\\command");
    reg_del(r, "Software\\Classes\\PasmSource\\shell\\open");
    reg_del(r, "Software\\Classes\\PasmSource\\shell");
    reg_del(r, "Software\\Classes\\PasmSource");
}

static int assoc_install(void) {
    char cur[128]; HKEY R = HKEY_LOCAL_MACHINE_;
    if (reg_get_sz(R, "Software\\Classes\\.axis", 0, cur, sizeof cur) && cur[0] && !ael_eq_ci(cur, PROGID)) {
        log_kv(".axis already belongs to: ", cur);
        return 0;                                       /* ไม่แย่งนามสกุลของโปรแกรมอื่น */
    }
    if (reg_set_sz(R, "Software\\Classes\\.axis", 0, PROGID)) return -1;
    reg_set_sz(R, "Software\\Classes\\.axis", "Content Type", "text/plain");
    reg_set_sz(R, "Software\\Classes\\.axis", "PerceivedType", "text");
    reg_set_sz(R, "Software\\Classes\\" PROGID, 0, "Aeloxis Source File");
    reg_set_sz(R, "Software\\Classes\\" PROGID "\\DefaultIcon", 0, ICON_FILE);
    if (reg_set_sz(R, "Software\\Classes\\" PROGID "\\shell\\open\\command", 0, "\"" IDE_EXE "\" \"%1\"")) return -1;
    SHChangeNotify(0x08000000, 0, 0, 0);
    return 1;
}
static int assoc_install_axl(void) {                    /* .axl -> Aeloxislibc Studio (ไอคอนวงกลมเขียว) ; ไม่แย่งของโปรแกรมอื่น */
    char cur[128]; HKEY R = HKEY_LOCAL_MACHINE_;
    if (reg_get_sz(R, "Software\\Classes\\.axl", 0, cur, sizeof cur) && cur[0] && !ael_eq_ci(cur, PROGID_L)) { log_kv(".axl already belongs to: ", cur); return 0; }
    if (reg_set_sz(R, "Software\\Classes\\.axl", 0, PROGID_L)) return -1;
    reg_set_sz(R, "Software\\Classes\\" PROGID_L, 0, "Aeloxislibc Library Source");
    reg_set_sz(R, "Software\\Classes\\" PROGID_L "\\DefaultIcon", 0, LIBIDE_EXE ",0");
    if (reg_set_sz(R, "Software\\Classes\\" PROGID_L "\\shell\\open\\command", 0, "\"" LIBIDE_EXE "\" \"%1\"")) return -1;
    SHChangeNotify(0x08000000, 0, 0, 0);
    return 1;
}

static int app_register(void) {
    HKEY R = HKEY_LOCAL_MACHINE_; DWORD one = 1; int e = 0;
    e += reg_set_sz(R, K_UNINST, "DisplayName", "Aeloxis") != 0;
    e += reg_set_sz(R, K_UNINST, "DisplayVersion", VERSION) != 0;
    e += reg_set_sz(R, K_UNINST, "Publisher", "Aeloxis") != 0;
    e += reg_set_sz(R, K_UNINST, "InstallLocation", ROOT) != 0;
    e += reg_set_sz(R, K_UNINST, "UninstallString", "\"" UNINST_EXE "\" /uninstall") != 0;
    e += reg_set_sz(R, K_UNINST, "DisplayIcon", ICON_FILE) != 0;
    e += reg_set(R, K_UNINST, "NoModify", REG_DWORD_, &one, 4) != 0;
    e += reg_set(R, K_UNINST, "NoRepair", REG_DWORD_, &one, 4) != 0;
    return e;
}

/* ---- shortcut (COM IShellLinkA) ---- */
static const GUID_ CLSID_ShellLink = {0x00021401, 0, 0, {0xC0,0,0,0,0,0,0,0x46}};
static const GUID_ IID_IShellLinkA = {0x000214EE, 0, 0, {0xC0,0,0,0,0,0,0,0x46}};
static const GUID_ IID_IPersistFile = {0x0000010B, 0, 0, {0xC0,0,0,0,0,0,0,0x46}};

static int make_shortcut(const char *lnk) {
    void **sl = 0, **pf = 0; int ok = 0; u16 wpath[300];
    if (CoCreateInstance(&CLSID_ShellLink, 0, 1, &IID_IShellLinkA, (void **)&sl) || !sl) return 0;
    {   /* vtable: 0 QI,1 AddRef,2 Release,3 GetPath,4 GetIDList,5 SetIDList,6 GetDescription,7 SetDescription,
           8 GetWorkingDirectory,9 SetWorkingDirectory,10 GetArguments,11 SetArguments,12 GetHotkey,13 SetHotkey,
           14 GetShowCmd,15 SetShowCmd,16 GetIconLocation,17 SetIconLocation,18 SetRelativePath,19 Resolve,20 SetPath */
        void **vt = *(void ***)sl;
        ((LONG_ (__stdcall *)(void *, const char *))vt[20])(sl, IDE_EXE);
        ((LONG_ (__stdcall *)(void *, const char *))vt[9])(sl, ROOT);
        ((LONG_ (__stdcall *)(void *, const char *))vt[7])(sl, "Aeloxis IDE");
        ((LONG_ (__stdcall *)(void *, const char *, int))vt[17])(sl, ICON_FILE, 0);
        if (!((LONG_ (__stdcall *)(void *, const GUID_ *, void **))vt[0])(sl, &IID_IPersistFile, (void **)&pf) && pf) {
            void **pv = *(void ***)pf;      /* IPersistFile: Save = 6 */
            MultiByteToWideChar(0, 0, lnk, -1, wpath, 300);
            ok = ((LONG_ (__stdcall *)(void *, const u16 *, int))pv[6])(pf, wpath, 1) == 0;
            ((u32 (__stdcall *)(void *))pv[2])(pf);
        }
        ((u32 (__stdcall *)(void *))vt[2])(sl);
    }
    return ok;
}

static void shortcut_paths_remove(const char *name) {
    char d[300], p[400];
    int csidl[2] = { CSIDL_COMMON_DESKTOP, 0x10 };
    int i;
    for (i = 0; i < 2; i++)
        if (SHGetFolderPathA(0, csidl[i], 0, 0, d) == 0) {
            if (join(p, sizeof p, d, name) == 0) DeleteFileA(p);
        }
}

/* ------------------------------------------------------------------ IDE ที่เปิดค้าง */
static void close_one(const char *cls) {
    int i;
    for (i = 0; i < 20; i++) {
        HWND w = FindWindowA(cls, 0);
        if (!w) return;
        PostMessageA(w, WM_CLOSE, 0, 0);
        Sleep(500);
    }
}
static void close_running_ide(void) {
    close_one("AeloxisIdeWindowClass");
    close_one("AeloxislibcStudioClass");
}

/* ------------------------------------------------------------------ load zip */
static int load_zip(void) {
    HANDLE f; DWORD sz, rd = 0, got = 0;
    if (join(g_buf, sizeof g_buf, g_dir, "payload.zip")) return 0;
    f = CreateFileA(g_buf, GENERIC_READ, FILE_SHARE_READ, 0, OPEN_EXISTING, 0, 0);
    if (f == INVALID_HANDLE) return 0;
    sz = GetFileSize(f, 0);
    if (sz == 0xFFFFFFFFu || sz < 30) { CloseHandle(f); return 0; }
    g_zip = (u8 *)VirtualAlloc(0, sz, MEM_COMMIT_RESERVE, PAGE_RW);
    if (!g_zip) { CloseHandle(f); return 0; }
    while (got < sz) {
        if (!ReadFile(f, g_zip + got, sz - got, &rd, 0) || rd == 0) { CloseHandle(f); return 0; }
        got += rd;
    }
    CloseHandle(f);
    g_zip_size = sz;
    return 1;
}

/* ---- สอง core ในแพ็กเกจเดียว : Windows (aeloxis\\aeloxisc.exe + fasmg.exe) และ Linux (aeloxis\\linux\\aeloxisc + fasmg)
   setup นี้เป็นโปรแกรม Windows -> ติดตั้ง core ของ Windows เท่านั้น แล้ว "ทิ้ง" core ของ Linux (ไม่เขียนลงดิสก์เลย)
   ยกเว้นรันบน Wine (โฮสต์จริงคือ Linux) : เก็บไว้ทั้งสอง */
#define LINUX_DIR "aeloxis\\linux\\"
static int g_keep_linux = 0;
static int g_keep_axlib = 1;                 /* ชุดเครื่องมือ axlib (axlib.exe / axlib ELF) : ผู้ใช้เลือกได้ ; ไม่เลือก = ไม่เขียนลงดิสก์เลย */
static int host_is_wine(void) {
    HANDLE nt = GetModuleHandleA("ntdll.dll");
    return nt && GetProcAddress(nt, "wine_get_version") != 0;
}
static int is_axlib_bin(const char *name) {               /* aeloxis\\axlib.exe  และ  aeloxis\\linux\\axlib */
    static const char *const L[] = { "aeloxis\\axlib.exe", "aeloxis\\linux\\axlib", "aeloxis\\axlib_ide.exe" };
    int i;
    for (i = 0; i < 3; i++) { const char *p = L[i], *q = name; while (*p) { char c = *q++; if (c >= 'A' && c <= 'Z') c += 32; if (c == '/') c = '\\'; if (c != *p++) break; } if (!*p && !*q) return 1; }
    return 0;
}
static int is_linux_core(const char *name) {
    const char *p = LINUX_DIR;
    while (*p) { char c = *name++; if (c >= 'A' && c <= 'Z') c += 32; if (c == '/') c = '\\'; if (c != *p++) return 0; }
    return 1;
}

/* ตรวจ zip ทั้งไฟล์ก่อนแตะระบบ: คืนจำนวน entry ที่เป็นไฟล์ (<=0 = เสีย) และเช็คว่ามีไฟล์หลักครบ */
static int validate_zip(void) {
    u32 off = 0; ael_zip_entry e; int r, files = 0, have_core = 0, have_fasmg = 0, have_ide = 0, have_lcore = 0, have_lfasmg = 0;
    while ((r = ael_zip_next(g_zip, g_zip_size, &off, &e)) == 1) {
        if (!e.is_dir) files++;
        if (ael_eq_ci(e.name, "aeloxis\\aeloxisc.exe")) have_core = 1;
        if (ael_eq_ci(e.name, "aeloxis\\fasmg.exe")) have_fasmg = 1;
        if (ael_eq_ci(e.name, "aeloxiside\\aeloxis_ide.exe")) have_ide = 1;
        if (ael_eq_ci(e.name, LINUX_DIR "aeloxisc")) have_lcore = 1;
        if (ael_eq_ci(e.name, LINUX_DIR "fasmg")) have_lfasmg = 1;
    }
    if (r < 0 || !have_core || !have_fasmg || !have_ide || !have_lcore || !have_lfasmg) return -1;
    return files;
}

static int extract_zip(void) {
    u32 off = 0; ael_zip_entry e; int r, fails = 0;
    static char path[600];
    while ((r = ael_zip_next(g_zip, g_zip_size, &off, &e)) == 1) {
        HANDLE f; DWORD w;
        if (!g_keep_axlib && is_axlib_bin(e.name)) { log_kv("KIT: axlib not installed (not chosen): ", e.name); continue; }
        if (!g_keep_linux && is_linux_core(e.name)) { log_kv("CORE: Linux core not installed (Windows host): ", e.name); continue; }
        if (join(path, sizeof path, ROOT, e.name)) { fails++; continue; }
        ensure_dirs(path);
        if (e.is_dir) continue;
        f = CreateFileA(path, GENERIC_WRITE, 0, 0, CREATE_ALWAYS, 0x80, 0);
        if (f == INVALID_HANDLE) { log_kv("FILE: FAILED ", e.name); fails++; continue; }
        if (e.size && (!WriteFile(f, e.data, e.size, &w, 0) || w != e.size)) { log_kv("FILE: write failed ", e.name); fails++; }
        else log_kv("FILE: ", e.name);
        CloseHandle(f);
    }
    return r < 0 ? fails + 1 : fails;
}

/* ------------------------------------------------------------------ transaction (ย้อนกลับได้)
   ก่อนแตะอะไร: จดสภาพ registry ทุกค่าที่เราจะเขียน/ลบ, ย้าย (ไม่ลบ) ติดตั้งเก่าไปเป็น *.setup-bak,
   ย้ายทางลัดเก่าเป็น *.aeloxis-bak ; ถ้าขั้นไหนพัง -> rollback_all() คืนทุกอย่างเหมือนเดิม
   สำเร็จครบแล้วค่อย commit (ลบ backup).  ถ้าไฟดับ/โปรเซสถูกฆ่ากลางทาง: เหลือ marker + backup
   รอบถัดไป recover_interrupted() คืนของเก่าให้ก่อนเริ่มใหม่ */
#define BAK_ROOT   "C:\\Aeloxis.setup-bak"
#define BAK_PASM   "C:\\Pasm.setup-bak"
#define MARKER     ROOT "\\.setup-incomplete"
#define SNAP_MAX   160
#define SNAP_POOL  140000

typedef struct { HKEY root; const char *key; const char *name; int is_key; int existed; DWORD type, len; u32 off; } Snap;
static Snap g_snap[SNAP_MAX]; static int g_nsnap = 0;
static u8 g_snapdata[SNAP_POOL]; static u32 g_snapused = 0;
static int g_snap_full = 0;
static int g_root_new = 0;                         /* เราสร้าง ROOT ใหม่เอง (rollback จึงลบได้) */
static int g_have_old = 0, g_have_pasm = 0;       /* ย้ายไป backup แล้วหรือยัง */
static int g_lnk_made = 0;                         /* ทางลัดที่เราสร้าง */
static char g_lnk_new[400];
static const char *const LNK_OLD[2] = { "Aeloxis IDE.lnk", "pasm IDE.lnk" };

static void snap_key(HKEY root, const char *key) {
    HKEY k; Snap *e;
    if (g_nsnap >= SNAP_MAX) { g_snap_full = 1; return; }
    e = &g_snap[g_nsnap++]; e->root = root; e->key = key; e->name = 0; e->is_key = 1;
    e->existed = !RegOpenKeyExA(root, key, 0, KEY_QUERY_VALUE, &k);
    if (e->existed) RegCloseKey(k);
}
static void snap_val(HKEY root, const char *key, const char *name) {
    HKEY k; Snap *e; DWORD type = 0, cb = 0;
    if (g_nsnap >= SNAP_MAX) { g_snap_full = 1; return; }
    e = &g_snap[g_nsnap++]; e->root = root; e->key = key; e->name = name; e->is_key = 0; e->existed = 0; e->len = 0;
    if (RegOpenKeyExA(root, key, 0, KEY_QUERY_VALUE, &k)) return;
    if (!RegQueryValueExA(k, name, 0, &type, 0, &cb)) {
        if (g_snapused + cb > SNAP_POOL) g_snap_full = 1;
        else {
            DWORD got = cb;
            if (!RegQueryValueExA(k, name, 0, &type, g_snapdata + g_snapused, &got)) {
                e->existed = 1; e->type = type; e->len = got; e->off = g_snapused; g_snapused += got;
            } else g_snap_full = 1;
        }
    }
    RegCloseKey(k);
}

static const char *const A_KEYS[] = {
    "Software\\Classes\\" PROGID, "Software\\Classes\\" PROGID "\\DefaultIcon", "Software\\Classes\\" PROGID "\\shell",
    "Software\\Classes\\" PROGID "\\shell\\open", "Software\\Classes\\" PROGID "\\shell\\open\\command",
    "Software\\Classes\\.axis", "Software\\Classes\\.aeloxis", "Software\\Classes\\.pasm",
    "Software\\Classes\\PasmSource", "Software\\Classes\\PasmSource\\shell",
    "Software\\Classes\\PasmSource\\shell\\open", "Software\\Classes\\PasmSource\\shell\\open\\command",
    "Software\\Classes\\" PROGID_L, "Software\\Classes\\" PROGID_L "\\DefaultIcon", "Software\\Classes\\" PROGID_L "\\shell",
    "Software\\Classes\\" PROGID_L "\\shell\\open", "Software\\Classes\\" PROGID_L "\\shell\\open\\command", "Software\\Classes\\.axl" };
#define NA_KEYS 18
static const char *const U_VALS[] = { "DisplayName", "DisplayVersion", "Publisher", "InstallLocation",
                                      "UninstallString", "DisplayIcon", "NoModify", "NoRepair" };
static const char *const E_VALS[] = { "Path", "AELOXIS_HOME", "AeloxisPathBackup", "INCLUDE" };

static int snapshot_all(void) {
    int r, i;
    HKEY roots[2]; const char *envk[2] = { ENV_HKLM, ENV_HKCU };
    roots[0] = HKEY_LOCAL_MACHINE_; roots[1] = HKEY_CURRENT_USER_;
    for (r = 0; r < 2; r++) {
        for (i = 0; i < 4; i++) snap_val(roots[r], envk[r], E_VALS[i]);
        for (i = 0; i < NA_KEYS; i++) snap_key(roots[r], A_KEYS[i]);       /* พ่อก่อนลูก -> ย้อนกลับลูกก่อนพ่อ */
        for (i = 0; i < NA_KEYS; i++) snap_val(roots[r], A_KEYS[i], "");
        snap_val(roots[r], "Software\\Classes\\.axis", "Content Type");
        snap_val(roots[r], "Software\\Classes\\.axis", "PerceivedType");
    }
    snap_key(HKEY_LOCAL_MACHINE_, K_UNINST);
    for (i = 0; i < 8; i++) snap_val(HKEY_LOCAL_MACHINE_, K_UNINST, U_VALS[i]);
    return !g_snap_full;
}

static void snap_restore(void) {
    int i;
    for (i = g_nsnap - 1; i >= 0; i--) {        /* ค่า: คืนของเดิม หรือลบถ้าเดิมไม่มี */
        Snap *e = &g_snap[i]; HKEY k;
        if (e->is_key) continue;
        if (e->existed) {
            DWORD d;
            if (RegCreateKeyExA(e->root, e->key, 0, 0, 0, KEY_SET_VALUE, 0, &k, &d)) { g_rb_bad = 1; continue; }
            if (RegSetValueExA(k, e->name, 0, e->type, g_snapdata + e->off, e->len)) g_rb_bad = 1;
            RegCloseKey(k);
        } else if (!RegOpenKeyExA(e->root, e->key, 0, KEY_SET_VALUE, &k)) { RegDeleteValueA(k, e->name); RegCloseKey(k); }
    }
    for (i = g_nsnap - 1; i >= 0; i--) {        /* key ที่เดิมไม่มี -> ลบ (ลูกก่อนพ่อ) */
        Snap *e = &g_snap[i];
        if (e->is_key && !e->existed) RegDeleteKeyA(e->root, e->key);
    }
}

static int lnk_dir(int i, char *d) { return SHGetFolderPathA(0, i == 0 ? CSIDL_COMMON_DESKTOP : 0x10, 0, 0, d) == 0; }
static void lnk_each(int mode) {                /* 0 = ย้ายของเก่าไป .aeloxis-bak, 1 = คืน, 2 = ลบ .aeloxis-bak */
    int i, n; char d[300], p[400], b[420];
    for (i = 0; i < 2; i++) {
        if (!lnk_dir(i, d)) continue;
        for (n = 0; n < 2; n++) {
            if (join(p, sizeof p, d, LNK_OLD[n])) continue;
            b[0] = 0; ael_cat(b, sizeof b, p); if (ael_cat(b, sizeof b, ".aeloxis-bak")) continue;
            if (mode == 0 && exists(p)) { DeleteFileA(b); MoveFileA(p, b); }
            else if (mode == 1 && exists(b)) { DeleteFileA(p); if (!MoveFileA(b, p)) g_rb_bad = 1; }
            else if (mode == 2) DeleteFileA(b);
        }
    }
}

static void spawn_hidden(const char *cmdline_const);
static void rollback_all(void) {
    log_line("!!! ROLLBACK: undoing every change");
    if (g_lnk_made) { DeleteFileA(g_lnk_new); g_lnk_made = 0; }
    lnk_each(1);
    snap_restore();
    broadcast_env();
    SHChangeNotify(0x08000000, 0, 0, 0);
    if (g_root_new && exists(ROOT)) { delete_tree(ROOT, 0); RemoveDirectoryA(ROOT); }
    g_root_new = 0;
    if (g_have_old) {
        if (exists(ROOT) || !MoveFileA(BAK_ROOT, ROOT)) { g_rb_bad = 1; log_kv("rollback: could not restore ", ROOT); }
        else log_line("rollback: previous install restored");
        g_have_old = 0;
    }
    if (g_have_pasm) {
        if (exists("C:\\Pasm") || !MoveFileA(BAK_PASM, "C:\\Pasm")) { g_rb_bad = 1; log_kv("rollback: could not restore ", "C:\\Pasm"); }
        g_have_pasm = 0;
    }
    log_line(g_rb_bad ? "rollback finished WITH PROBLEMS" : "rollback complete");
}

/* ติดตั้งครั้งก่อนถูกฆ่ากลางทาง: คืนของเก่า (ถ้ามี) แล้วค่อยเริ่มใหม่ */
static void recover_interrupted(void) {
    int partial = exists(MARKER);
    if (partial) {
        log_line("previous setup was interrupted - cleaning up");
        delete_tree(ROOT, 0); RemoveDirectoryA(ROOT);
    }
    if (exists(BAK_ROOT)) {
        if (!exists(ROOT)) { if (MoveFileA(BAK_ROOT, ROOT)) log_line("recovered previous install"); }
        else { delete_tree(BAK_ROOT, 0); RemoveDirectoryA(BAK_ROOT); }
    }
    if (exists(BAK_PASM)) {
        if (!exists("C:\\Pasm")) MoveFileA(BAK_PASM, "C:\\Pasm");
        else { delete_tree(BAK_PASM, 0); RemoveDirectoryA(BAK_PASM); }
    }
    lnk_each(1);
}

static int has_file(const char *rel) {
    char p[400]; HANDLE f; DWORD sz;
    if (join(p, sizeof p, ROOT, rel)) return 0;
    f = CreateFileA(p, GENERIC_READ, FILE_SHARE_READ, 0, OPEN_EXISTING, 0, 0);
    if (f == INVALID_HANDLE) return 0;
    sz = GetFileSize(f, 0); CloseHandle(f);
    return sz != 0 && sz != 0xFFFFFFFFu;
}

static void commit_all(void) {
    DeleteFileA(MARKER);
    if (g_have_old) { delete_tree(BAK_ROOT, 0); RemoveDirectoryA(BAK_ROOT); if (exists(BAK_ROOT)) { log_line("note: old backup left, cleanup helper started"); spawn_hidden("cmd.exe /c ping 127.0.0.1 -n 3 >nul & rmdir /s /q C:\\Aeloxis.setup-bak"); } }
    if (g_have_pasm) { delete_tree(BAK_PASM, 0); RemoveDirectoryA(BAK_PASM); }
    g_have_old = g_have_pasm = 0;
    lnk_each(2);
    reg_del(HKEY_LOCAL_MACHINE_, K_UNINST_OLD);
    g_txn = 0;
}

/* ------------------------------------------------------------------ main */
static int has_arg(const char *cmd, const char *arg) {
    unsigned n = ael_len(arg), i;
    for (; *cmd; cmd++) {
        for (i = 0; i < n && cmd[i] && ael_lower(cmd[i]) == ael_lower(arg[i]); i++) ;
        if (i == n) return 1;
    }
    return 0;
}

static void open_log(void) {
    DWORD n = GetTempPathA(sizeof g_tmp, g_tmp);
    if (n && n < sizeof g_tmp - 30 && !ael_cat(g_tmp, sizeof g_tmp, "aeloxis-setup.log"))
        g_log = CreateFileA(g_tmp, GENERIC_WRITE, FILE_SHARE_READ, 0, CREATE_ALWAYS, 0x80, 0);
}

static void spawn_hidden(const char *cmdline_const) {
    STARTUPINFOA si; PROCESS_INFORMATION pi; char cmd[400];
    memset(&si, 0, sizeof si); si.cb = sizeof si; si.flags = STARTF_USESHOWWINDOW; si.show = 0;
    cmd[0] = 0; ael_cat(cmd, sizeof cmd, cmdline_const);
    if (CreateProcessA(0, cmd, 0, 0, 0, CREATE_NO_WINDOW, 0, "C:\\", &si, &pi)) { CloseHandle(pi.hThread); CloseHandle(pi.hProcess); }
}

static void do_uninstall(void) {
    int locked;
    if (!ask("Remove Aeloxis completely?\n\n"
             "  - delete C:\\Aeloxis (including the icon folder)\n"
             "  - remove its Path entries, AELOXIS_HOME, the .axis association,\n"
             "    the Apps list entry and the desktop shortcut\n\n"
             "Other programs and your own files are not touched."))
        ExitProcess(0);
    open_log(); log_line("=== aeloxis uninstall ===");
    close_running_ide();
    locked = preflight_tree(ROOT, 0, UNINST_EXE);
    if (locked) die("Some Aeloxis files are in use.\nClose every Aeloxis program / terminal in C:\\Aeloxis and run the uninstaller again.\nNothing was changed.");
    env_update(HKEY_LOCAL_MACHINE_, ENV_HKLM, 0, 1);
    env_update(HKEY_CURRENT_USER_, ENV_HKCU, 0, 0);
    broadcast_env();
    assoc_remove_root(HKEY_LOCAL_MACHINE_, 1);
    assoc_remove_root(HKEY_CURRENT_USER_, 1);
    SHChangeNotify(0x08000000, 0, 0, 0);
    reg_del(HKEY_LOCAL_MACHINE_, K_UNINST);
    shortcut_paths_remove("Aeloxis IDE.lnk");
    delete_tree(ROOT, 0);                               /* uninstall.exe ที่กำลังรันลบไม่ได้ - cmd ด้านล่างเก็บกวาด */
    log_line("uninstall done");
    msg("Aeloxis was removed.\nOpen a new terminal for the Path change to take effect.", MB_ICONINFO);
    spawn_hidden("cmd.exe /c ping 127.0.0.1 -n 3 >nul & rmdir /s /q C:\\Aeloxis");
    ExitProcess(0);
}

void setup_main(void) {
    char *cmd = GetCommandLineA();
    unsigned i, last = 0;

    if (has_arg(cmd, "/uninstall")) do_uninstall();

    GetModuleFileNameA(0, g_self, sizeof g_self);
    for (i = 0; g_self[i]; i++) if (g_self[i] == '\\') last = i;
    memcpy(g_dir, g_self, last); g_dir[last] = 0;

    if (ael_token_under(g_self, ael_len(g_self), ROOT))
        { msg("Run setup from a folder OUTSIDE C:\\Aeloxis\n(it would delete its own payload.zip).\n"
              "Copy both files to e.g. your Downloads folder and retry.", MB_ICONERROR); ExitProcess(1); }

    if (!ui_welcome()) ExitProcess(0);

    open_log(); log_line("=== aeloxis-setup starting ===");

    ui_progress(4, "Checking the install package...");
    if (!load_zip()) die("payload.zip was not found next to aeloxis-setup.exe (or could not be read).");
    if (validate_zip() <= 0) die("payload.zip is damaged or incomplete. Nothing was changed.");
    log_line("payload.zip OK");
    g_keep_linux = host_is_wine();
    g_keep_axlib = ui_want_kit();
    log_line(g_keep_axlib ? "KIT: Aeloxislibc kit (axlib) will be installed" : "KIT: Aeloxislibc kit (axlib) not chosen - its exe/elf are removed from the install");
    log_line(g_keep_linux ? "HOST: Wine on Linux -> both cores are installed" : "HOST: Windows -> Windows core only (Linux core is removed)");

    ui_progress(10, "Closing running Aeloxis programs...");
    close_running_ide();
    recover_interrupted();                               /* เหลือจากรอบที่ถูกขัดจังหวะ? คืนก่อน */

    /* ---- ตรวจทุกอย่างก่อนแตะระบบ: ถ้าไม่ผ่าน = ไม่มีอะไรเปลี่ยน ---- */
    if (exists(ROOT)) {
        int tries, bad = 1;
        /* uninstall.exe ที่ค้างจากรอบก่อน (ลบตัวเองไม่สำเร็จ) ถือโฟลเดอร์ไว้ -> ปิดมันก่อน */
        spawn_hidden("cmd.exe /c taskkill /f /im uninstall.exe >nul 2>&1");
        Sleep(1500);
        for (tries = 0; tries < 8 && bad; tries++) {          /* virus scanner / indexer ถือไฟล์แค่ชั่วคราว: ลองซ้ำ */
            g_lock1[0] = 0;
            bad = preflight_tree(ROOT, 0, 0);
            if (bad) Sleep(700);
        }
        if (bad) {
            static char pm[700];
            pm[0] = 0;
            ael_cat(pm, sizeof pm, "Could not replace the old installation (a file is in use).\nStill open:\n");
            ael_cat(pm, sizeof pm, g_lock1[0] ? g_lock1 : "(unknown - path too long?)");
            ael_cat(pm, sizeof pm, "\nClose the program that uses it (terminal, editor, Explorer preview, antivirus scan) and run setup again.\nNothing was changed.");
            die(pm);
        }
    }
    ui_progress(16, "Saving the current settings (so setup can be undone)...");
    if (!snapshot_all())
        die("Registry state is too large to back up safely. Nothing was changed.");

    /* ---- เริ่มธุรกรรม: จากจุดนี้ ถ้าพังจะย้อนกลับทั้งหมด ---- */
    g_txn = 1;
    lnk_each(0);
    if (exists(ROOT)) {
        log_kv("Moving old install aside: ", ROOT);
        if (!MoveFileA(ROOT, BAK_ROOT)) die("Could not move the old installation aside (files in use?).");
        g_have_old = 1;
    }
    if (exists("C:\\Pasm\\pasm\\fasmg.exe") || exists("C:\\Pasm\\pasmide\\pasm_ide.exe")) {
        log_kv("Moving old install aside: ", "C:\\Pasm");
        if (!MoveFileA("C:\\Pasm", BAK_PASM)) die("Could not move the old C:\\Pasm install aside.");
        g_have_pasm = 1;
    }
    assoc_remove_root(HKEY_LOCAL_MACHINE_, 1);
    assoc_remove_root(HKEY_CURRENT_USER_, 1);

    ui_progress(24, "Removing the old install...");
    /* ---- แกะไฟล์ ---- */
    if (!CreateDirectoryA(ROOT, 0)) die("Could not create C:\\Aeloxis.");
    g_root_new = 1;
    {   HANDLE mk = CreateFileA(MARKER, GENERIC_WRITE, 0, 0, CREATE_ALWAYS, 0x80, 0);
        if (mk == INVALID_HANDLE) die("Could not write inside C:\\Aeloxis (access denied?).");
        CloseHandle(mk); }
    ui_progress(34, "Copying files to C:\\Aeloxis ...");
    if (extract_zip()) die("Install failed while writing files (disk full or access denied).");
    CreateDirectoryA(ROOT "\\icon", 0);
    if (!CopyFileA(g_self, UNINST_EXE, 0)) die("Could not create uninstall.exe.");
    if (g_keep_axlib && !has_file("aeloxis\\axlib.exe"))
        die("Verification failed: aeloxis\\axlib.exe is missing after extraction.");
    if (!has_file("aeloxis\\aeloxisc.exe") || !has_file("aeloxis\\fasmg.exe") || !has_file("aeloxiside\\aeloxis_ide.exe") || !has_file("uninstall.exe"))
        die("Verification failed: a required file is missing or empty after extraction.");

    ui_progress(72, "Setting Path and AELOXIS_HOME...");
    /* ---- ตั้งค่าระบบ (ครั้งเดียว) ---- */
    if (env_update(HKEY_LOCAL_MACHINE_, ENV_HKLM, 1, 1)) die("Could not update the system Path / AELOXIS_HOME.");
    env_update(HKEY_CURRENT_USER_, ENV_HKCU, 1, 0);     /* ล้างของเก่าที่รุ่นก่อนเคยเขียนไว้ใน user env */
    broadcast_env();
    ui_progress(82, "Registering the .axis file type...");
    if (ui_want_assoc()) {
        int a = assoc_install();
        log_line(a > 0 ? "file type .axis registered" : a == 0 ? ".axis left to its current owner" : "file type registration failed");
        if (a < 0) die("Could not register the .axis file type.");
        if (g_keep_axlib) { int b = assoc_install_axl(); log_line(b > 0 ? "file type .axl registered (Aeloxislibc Studio)" : b == 0 ? ".axl left to its current owner" : "file type .axl registration failed"); }
    }
    ui_progress(90, "Adding Aeloxis to the Apps list...");
    if (app_register()) die("Could not register Aeloxis in the Apps list.");

    ui_progress(94, "Creating the shortcut...");
    if (ui_want_shortcut()) {
        char d[300];
        if (SHGetFolderPathA(0, CSIDL_COMMON_DESKTOP, 0, 0, d) == 0 && !join(g_lnk_new, sizeof g_lnk_new, d, "Aeloxis IDE.lnk")) {
            CoInitialize(0);
            if (make_shortcut(g_lnk_new)) { g_lnk_made = 1; log_line("shortcut created"); } else log_line("shortcut failed (optional)");
            CoUninitialize();
        }
    }
    ui_progress(98, "Finishing...");
    commit_all();
    ui_progress(100, "Done.");

    log_line("=== done ===");
    if (g_log && g_log != INVALID_HANDLE) CloseHandle(g_log);
    ui_done();
    ExitProcess(0);
}
