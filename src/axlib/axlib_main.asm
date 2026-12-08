; =====================================================================
; axlib_main.asm - สร้าง "axlib" (ตัวแปล Aeloxislibc -> fasm -> เข้ารหัส -> .bin)
;     fasmg -i "OS=0" src/axlib/axlib_main.asm axlib         Linux ELF64   (ค่าเริ่มต้น)
;     fasmg -i "OS=1" src/axlib/axlib_main.asm axlib.exe     Windows PE64 (console)
; แกน (axlib_core.asm) ไม่รู้จัก OS ; ส่วนที่ผูก OS = axlib_linux.asm / axlib_windows.asm (อ่านไฟล์ / เขียนไฟล์ / พิมพ์)
; =====================================================================
include 'fasm2.inc'
OS_LINUX   = 0
OS_WINDOWS = 1
if ~ definite OS
  OS = OS_LINUX
end if
AXL_IN_MAX  = 1048576
AXL_T_MAX   = 2097152
AXL_SYM_MAX = 24
if OS = OS_WINDOWS
    include 'win64a.inc'
    format PE64 console 5.0
    entry start
    section '.data' data readable writeable
    include 'axlib_data.asm'
    include 'axlib_windows_data.asm'
    section '.text' code readable executable
    include 'axlib_core.asm'
    include 'axlib_windows.asm'
    section '.idata' import data readable writeable
        library kernel32, 'kernel32.dll'
        include 'api/kernel32.inc'
    section '.bss' data readable writeable
    include 'axlib_bss.asm'

    section '.rsrc' resource data readable
    directory RT_ICON, ico_images, RT_GROUP_ICON, ico_groups
    resource ico_images, 1, LANG_NEUTRAL, ico_data
    resource ico_groups, 1, LANG_NEUTRAL, ico_main
    icon ico_main, ico_data, '../res/aeloxislibc.ico'
else
    format ELF64 executable 3
    entry start
    segment readable writeable
    include 'axlib_data.asm'
    include 'axlib_linux_data.asm'
    segment readable executable
    include 'axlib_core.asm'
    include 'axlib_linux.asm'
    segment readable writeable
    include 'axlib_bss.asm'
end if
