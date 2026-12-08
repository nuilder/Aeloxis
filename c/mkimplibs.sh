#!/bin/sh
# import library ทำเองด้วย llvm-dlltool (ไม่ต้องมี Windows SDK) - ระบุชื่อฟังก์ชันตรง ๆ
set -e
cd "$(dirname "$0")"; mkdir -p lib
gen() { d=$1; shift; { echo "LIBRARY $d.dll"; echo EXPORTS; for n in "$@"; do echo "$n"; done; } > lib/$d.def
        llvm-dlltool -m i386:x86-64 -d lib/$d.def -l lib/$d.lib; }
gen kernel32 GetModuleFileNameA CreateFileA ReadFile WriteFile CloseHandle GetFileSize GetFileAttributesA \
  CreateDirectoryA RemoveDirectoryA DeleteFileA SetFileAttributesA FindFirstFileA FindNextFileA FindClose \
  CopyFileA MoveFileA GetTempPathA VirtualAlloc VirtualFree GetCommandLineA ExitProcess CreateProcessA WaitForSingleObject TerminateProcess \
  GetExitCodeProcess GetLastError Sleep SetEnvironmentVariableA GetEnvironmentVariableA MultiByteToWideChar WideCharToMultiByte \
  SetCurrentDirectoryA GetModuleHandleA GetProcAddress CreatePipe SetHandleInformation PeekNamedPipe GetCurrentProcessId
gen user32 MessageBoxA FindWindowA PostMessageA SendMessageA SendMessageTimeoutA IsWindow RegisterClassExA \
  CreateWindowExA DefWindowProcA ShowWindow UpdateWindow GetMessageA TranslateMessage DispatchMessageA \
  PostQuitMessage DestroyWindow GetClientRect MoveWindow SetWindowTextA GetWindowTextA GetWindowTextLengthA \
  SetFocus GetFocus LoadCursorA LoadImageA GetDlgItem SetTimer KillTimer EnableWindow GetKeyState InvalidateRect FillRect \
  RegisterClassExW CreateWindowExW DefWindowProcW GetMessageW TranslateMessage DispatchMessageW SetWindowTextW GetWindowTextW \
  GetWindowTextLengthW SetTimer KillTimer SendMessageW MessageBoxW LoadCursorW LoadImageW SetWindowLongPtrW CallWindowProcW GetDC ReleaseDC HideCaret ShowCaret ClientToScreen ScreenToClient PeekMessageW BeginPaint EndPaint EnableWindow GetSystemMetrics SetWindowPos CreateProcessW GetDlgItem
gen advapi32 RegCreateKeyExA RegOpenKeyExA RegQueryValueExA RegSetValueExA RegDeleteKeyA RegDeleteValueA RegCloseKey
gen shell32 SHGetFolderPathA SHChangeNotify
gen ole32 CoInitialize CoUninitialize CoCreateInstance
gen comdlg32 GetOpenFileNameA GetSaveFileNameA
gen gdi32 GetStockObject CreateFontA CreateFontW DeleteObject SetTextColor SetBkColor CreateSolidBrush SelectObject TextOutW SetDIBitsToDevice SetBkMode GetTextMetricsW Rectangle CreatePen
