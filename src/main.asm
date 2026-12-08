; =====================================================================
; main.asm  -  สร้าง "aeloxisc" (โปรแกรมบรรทัดคำสั่ง) = core + โฮสต์บาง ๆ ของแต่ละ OS
;     fasmg -i "OS=0" src/main.asm aeloxisc        Linux ELF64   (ค่าเริ่มต้น)
;     fasmg -i "OS=1" src/main.asm aeloxisc.exe    Windows PE64 (console)
; ตัว core (core/ lexer/ parser/ codegen/ debug/) ไม่รู้จัก OS เลย - รู้จักแค่หน่วยความจำ
; ส่วนที่ผูก OS อยู่ใน host/ เท่านั้น (อ่านไฟล์ / พิมพ์ผล / จบโปรแกรม)
;
; ถ้าต้องการ core เปล่า ๆ ไว้ลิงก์เข้าโปรแกรมอื่น (เช่น IDE ที่เขียนด้วย C) ดู core_obj.asm
; =====================================================================
include 'fasm2.inc'
include 'aeloxis.inc'

OS_LINUX   = 0
OS_WINDOWS = 1
if ~ definite OS
  OS = OS_LINUX
end if

if OS = OS_WINDOWS
    HOST_OUT_SIZE = 134217728          ; 128 MB
    include 'win64a.inc'
    format PE64 console 5.0
    entry start

    section '.data' data readable writeable
    include 'core/core_data.asm'
    include 'host/windows/host_windows_data.asm'

    section '.text' code readable executable
    include 'core/core_code.asm'
    include 'host/windows/host_windows.asm'

    section '.idata' import data readable writeable
        library kernel32, 'kernel32.dll'
        include 'api/kernel32.inc'

    section '.bss' data readable writeable
    include 'core/core_bss.asm'

    section '.rsrc' resource data readable
    directory RT_ICON, ico_images, RT_GROUP_ICON, ico_groups
    resource ico_images, 1, LANG_NEUTRAL, ico_data
    resource ico_groups, 1, LANG_NEUTRAL, ico_main
    icon ico_main, ico_data, 'res/aeloxis.ico'
else
    HOST_OUT_SIZE = 268435456          ; 256 MB (mmap แบบ NORESERVE)
    format ELF64 executable 3
    entry start

    segment readable writeable
    include 'core/core_data.asm'
    include 'host/linux/host_linux_data.asm'

    segment readable executable
    include 'core/core_code.asm'
    include 'host/linux/host_linux.asm'

    segment readable writeable
    include 'core/core_bss.asm'
end if
