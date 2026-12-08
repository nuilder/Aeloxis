/* winapi.h - ประกาศ Win32 API เท่าที่ใช้ (ไม่พึ่ง Windows SDK) */
#ifndef AEL_WINAPI_H
#define AEL_WINAPI_H
#include "logic.h"
typedef void *HANDLE; typedef void *HWND; typedef void *HKEY; typedef void *HINSTANCE;
typedef u32 DWORD; typedef int BOOL; typedef u16 WORD; typedef long LONG_; typedef long long LPARAM_;
typedef u64 WPARAM_;
#ifdef AEL_NATIVE_TEST
#define DLL
#define __stdcall
#else
#define DLL __declspec(dllimport)
#endif
#define INVALID_HANDLE ((HANDLE)(long long)-1)

/* ---- kernel32 ---- */
typedef struct { DWORD cb; char *r1, *desk, *title; DWORD x,y,xs,ys,xc,yc,fill,flags; WORD show, r2; u8 *r3; HANDLE in,out,err; } STARTUPINFOA;
typedef struct { HANDLE hProcess, hThread; DWORD pid, tid; } PROCESS_INFORMATION;
typedef struct { DWORD attr; u32 ct[2], at[2], wt[2]; DWORD hi, lo, r0, r1; char name[260]; char alt[14]; } WIN32_FIND_DATAA;
typedef struct { DWORD len; void *sd; BOOL inherit; } SECURITY_ATTRIBUTES;
DLL DWORD __stdcall GetModuleFileNameA(HANDLE, char *, DWORD);
DLL HANDLE __stdcall CreateFileA(const char *, DWORD, DWORD, void *, DWORD, DWORD, HANDLE);
DLL BOOL __stdcall ReadFile(HANDLE, void *, DWORD, DWORD *, void *);
DLL BOOL __stdcall WriteFile(HANDLE, const void *, DWORD, DWORD *, void *);
DLL BOOL __stdcall CloseHandle(HANDLE);
DLL DWORD __stdcall GetFileSize(HANDLE, DWORD *);
DLL DWORD __stdcall GetFileAttributesA(const char *);
DLL BOOL __stdcall CreateDirectoryA(const char *, void *);
DLL BOOL __stdcall RemoveDirectoryA(const char *);
DLL BOOL __stdcall DeleteFileA(const char *);
DLL BOOL __stdcall SetFileAttributesA(const char *, DWORD);
DLL HANDLE __stdcall FindFirstFileA(const char *, WIN32_FIND_DATAA *);
DLL BOOL __stdcall FindNextFileA(HANDLE, WIN32_FIND_DATAA *);
DLL BOOL __stdcall FindClose(HANDLE);
DLL BOOL __stdcall CopyFileA(const char *, const char *, BOOL);
DLL BOOL __stdcall MoveFileA(const char *, const char *);
DLL DWORD __stdcall GetTempPathA(DWORD, char *);
DLL void *__stdcall VirtualAlloc(void *, u64, DWORD, DWORD);
DLL char *__stdcall GetCommandLineA(void);
DLL void __stdcall ExitProcess(DWORD);
DLL BOOL __stdcall CreateProcessA(const char *, char *, void *, void *, BOOL, DWORD, void *, const char *, STARTUPINFOA *, PROCESS_INFORMATION *);
DLL DWORD __stdcall WaitForSingleObject(HANDLE, DWORD);
DLL BOOL __stdcall TerminateProcess(HANDLE, DWORD);
DLL BOOL __stdcall GetExitCodeProcess(HANDLE, DWORD *);
DLL DWORD __stdcall GetLastError(void);
DLL void __stdcall Sleep(DWORD);
DLL BOOL __stdcall SetEnvironmentVariableA(const char *, const char *);
DLL int __stdcall MultiByteToWideChar(DWORD, DWORD, const char *, int, u16 *, int);
DLL BOOL __stdcall SetCurrentDirectoryA(const char *);
DLL HANDLE __stdcall GetModuleHandleA(const char *);
DLL void *__stdcall GetProcAddress(HANDLE, const char *);
#define GENERIC_READ 0x80000000u
#define GENERIC_WRITE 0x40000000u
#define FILE_SHARE_READ 1
#define CREATE_ALWAYS 2
#define OPEN_EXISTING 3
#define INVALID_ATTR 0xFFFFFFFFu
#define ATTR_DIR 0x10
#define ATTR_REPARSE 0x400
#define ATTR_RO 1
#define MEM_COMMIT_RESERVE 0x3000
#define PAGE_RW 4
#define INFINITE_ 0xFFFFFFFFu
#define CREATE_NO_WINDOW 0x08000000
#define STARTF_USESTDHANDLES 0x100
#define STARTF_USESHOWWINDOW 1

/* ---- advapi32 ---- */
#define HKEY_CURRENT_USER_ ((HKEY)(u64)0xFFFFFFFF80000001ull)
#define HKEY_LOCAL_MACHINE_ ((HKEY)(u64)0xFFFFFFFF80000002ull)
DLL LONG_ __stdcall RegCreateKeyExA(HKEY, const char *, DWORD, char *, DWORD, DWORD, void *, HKEY *, DWORD *);
DLL LONG_ __stdcall RegOpenKeyExA(HKEY, const char *, DWORD, DWORD, HKEY *);
DLL LONG_ __stdcall RegQueryValueExA(HKEY, const char *, DWORD *, DWORD *, u8 *, DWORD *);
DLL LONG_ __stdcall RegSetValueExA(HKEY, const char *, DWORD, DWORD, const u8 *, DWORD);
DLL LONG_ __stdcall RegDeleteKeyA(HKEY, const char *);
DLL LONG_ __stdcall RegDeleteValueA(HKEY, const char *);
DLL LONG_ __stdcall RegCloseKey(HKEY);
#define REG_SZ_ 1
#define REG_EXPAND_SZ_ 2
#define REG_DWORD_ 4
#define KEY_SET_VALUE 2
#define KEY_QUERY_VALUE 1
#define KEY_WOW64_64 0x100

/* ---- user32 ---- */
DLL int __stdcall MessageBoxA(HWND, const char *, const char *, DWORD);
DLL HWND __stdcall FindWindowA(const char *, const char *);
DLL BOOL __stdcall PostMessageA(HWND, DWORD, u64, long long);
DLL long long __stdcall SendMessageA(HWND, DWORD, u64, long long);
DLL long long __stdcall SendMessageTimeoutA(HWND, DWORD, u64, long long, DWORD, DWORD, u64 *);
DLL BOOL __stdcall IsWindow(HWND);
DLL BOOL __stdcall InvalidateRect(HWND, const void *, BOOL);
#define MB_OK 0
#define MB_YESNO 4
#define MB_ICONERROR 0x10
#define MB_ICONQUESTION 0x20
#define MB_ICONINFO 0x40
#define IDYES 6
#define WM_CLOSE 0x10
#define WM_SETTINGCHANGE 0x1A

/* ---- shell32 / ole32 ---- */
DLL LONG_ __stdcall SHGetFolderPathA(HWND, int, HANDLE, DWORD, char *);
DLL void __stdcall SHChangeNotify(LONG_, u32, const void *, const void *);
DLL LONG_ __stdcall CoInitialize(void *);
DLL void __stdcall CoUninitialize(void);
typedef struct { u32 a; u16 b, c; u8 d[8]; } GUID_;
DLL LONG_ __stdcall CoCreateInstance(const GUID_ *, void *, DWORD, const GUID_ *, void **);
#define CSIDL_COMMON_DESKTOP 0x19

/* ---- ฟังก์ชันพื้นฐานแทน CRT (clang อาจสร้างการเรียก memcpy/memset เอง) ---- */

/* ---- GUI (IDE) ---- */
typedef struct { u32 cb, style; long long (__stdcall *proc)(HWND, u32, u64, long long); int cbc, cbw; HANDLE inst, icon, cursor, brush;
                 const u16 *menu, *cls; HANDLE iconsm; } WNDCLASSEXW;
typedef struct { HWND h; u32 msg; u64 w; long long l; u32 time; long px, py; } MSG_;
typedef struct { long l, t, r, b; } RECT_;
typedef struct { u32 size; HWND owner; HANDLE inst; const char *filter; char *custom; u32 ncust, findex; char *file; u32 nfile;
                 char *title; u32 ntitle; const char *initdir; const char *dlgtitle; u32 flags; u16 foff, fext; const char *defext;
                 long long cust; void *hook; const char *tmpl; void *res; u32 resd, flagsex; } OPENFILENAMEA;
_Static_assert(sizeof(OPENFILENAMEA) == 152 || sizeof(void *) != 8 || sizeof(long) != 4, "OPENFILENAMEA layout");
DLL u16 __stdcall RegisterClassExW(const WNDCLASSEXW *);
DLL HWND __stdcall CreateWindowExW(DWORD, const u16 *, const u16 *, DWORD, int, int, int, int, HWND, HANDLE, HANDLE, void *);
DLL long long __stdcall DefWindowProcW(HWND, u32, u64, long long);
DLL BOOL __stdcall GetMessageW(MSG_ *, HWND, u32, u32);
DLL BOOL __stdcall TranslateMessage(const MSG_ *);
DLL long long __stdcall DispatchMessageW(const MSG_ *);
DLL void __stdcall PostQuitMessage(int);
DLL BOOL __stdcall DestroyWindow(HWND);
DLL BOOL __stdcall ShowWindow(HWND, int);
DLL BOOL __stdcall UpdateWindow(HWND);
DLL BOOL __stdcall MoveWindow(HWND, int, int, int, int, BOOL);
DLL BOOL __stdcall GetClientRect(HWND, RECT_ *);
DLL int  __stdcall FillRect(HANDLE, const RECT_ *, HANDLE);
DLL BOOL __stdcall SetWindowTextW(HWND, const u16 *);
DLL int __stdcall GetWindowTextW(HWND, u16 *, int);
DLL int __stdcall GetWindowTextLengthW(HWND);
DLL u64 __stdcall SetTimer(HWND, u64, u32, void *);
DLL BOOL __stdcall KillTimer(HWND, u64);
DLL long long __stdcall SendMessageW(HWND, u32, u64, long long);
DLL int __stdcall MessageBoxW(HWND, const u16 *, const u16 *, DWORD);
DLL HANDLE __stdcall LoadCursorW(HANDLE, const u16 *);
DLL HANDLE __stdcall LoadImageW(HANDLE, const u16 *, u32, int, int, u32);
DLL HWND __stdcall SetFocus(HWND);
DLL HWND __stdcall GetFocus(void);
DLL short __stdcall GetKeyState(int);
DLL BOOL __stdcall GetOpenFileNameA(OPENFILENAMEA *);
DLL BOOL __stdcall GetSaveFileNameA(OPENFILENAMEA *);
DLL HANDLE __stdcall GetStockObject(int);
typedef struct { long x, y; } POINT_;
DLL BOOL __stdcall ClientToScreen(HWND, POINT_ *);
DLL BOOL __stdcall ScreenToClient(HWND, POINT_ *);
typedef struct { HANDLE hdc; BOOL erase; RECT_ rc; BOOL restore, incupdate; u8 res[32]; } PAINTSTRUCT_;
DLL BOOL __stdcall PeekMessageW(MSG_ *, HWND, u32, u32, u32);
DLL HANDLE __stdcall BeginPaint(HWND, PAINTSTRUCT_ *);
DLL BOOL __stdcall EndPaint(HWND, const PAINTSTRUCT_ *);
DLL BOOL __stdcall EnableWindow(HWND, BOOL);
DLL int __stdcall GetSystemMetrics(int);
typedef long long (__stdcall *WNDPROC_)(HWND, u32, u64, long long);
DLL long long __stdcall SetWindowLongPtrW(HWND, int, long long);
DLL long long __stdcall CallWindowProcW(WNDPROC_, HWND, u32, u64, long long);
DLL HANDLE __stdcall GetDC(HWND);
DLL int  __stdcall ReleaseDC(HWND, HANDLE);
DLL HANDLE __stdcall SelectObject(HANDLE, HANDLE);
DLL BOOL __stdcall TextOutW(HANDLE, int, int, const u16 *, int);
DLL int  __stdcall SetBkMode(HANDLE, int);
typedef struct { u32 size; int w, h; u16 planes, bpp; u32 comp, sizeimg; int xppm, yppm; u32 used, imp; } BITMAPINFOHEADER_;
DLL int  __stdcall SetDIBitsToDevice(HANDLE, int, int, u32, u32, int, int, u32, u32, const void *, const BITMAPINFOHEADER_ *, u32);
DLL BOOL __stdcall HideCaret(HWND);
DLL BOOL __stdcall ShowCaret(HWND);
typedef struct { long h, ascent, descent, intlead, extlead, avew, maxw, weight, over, dx, dy; u16 first, last, def, brk; u8 italic, under, strike, pitch, charset; } TEXTMETRIC_;
DLL BOOL __stdcall GetTextMetricsW(HANDLE, TEXTMETRIC_ *);
DLL u32 __stdcall SetTextColor(HANDLE, u32);
DLL u32 __stdcall SetBkColor(HANDLE, u32);
DLL HANDLE __stdcall CreateSolidBrush(u32);
DLL BOOL __stdcall DeleteObject(HANDLE);
DLL HANDLE __stdcall CreateFontW(int, int, int, int, int, DWORD, DWORD, DWORD, DWORD, DWORD, DWORD, DWORD, DWORD, const u16 *);
DLL int __stdcall WideCharToMultiByte(u32, u32, const u16 *, int, char *, int, const char *, int *);
DLL BOOL __stdcall CreatePipe(HANDLE *, HANDLE *, void *, DWORD);
DLL BOOL __stdcall PeekNamedPipe(HANDLE, void *, DWORD, DWORD *, DWORD *, DWORD *);
DLL BOOL __stdcall SetHandleInformation(HANDLE, DWORD, DWORD);
#ifndef AEL_NATIVE_TEST
void *memcpy(void *d, const void *s, u64 n);
void *memset(void *d, int c, u64 n);
#else
#include <string.h>
#endif
#endif
