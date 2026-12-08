; =====================================================================
; core_obj.asm  -  core เปล่า ๆ (ไม่มี OS, ไม่มี host) เป็นไฟล์ object ไว้ลิงก์เข้าโปรแกรมอื่น
;     fasmg -i "FMT=0" src/core_obj.asm aeloxis_core.o     ELF64 relocatable  (Linux/gcc/ld/lld)
;     fasmg -i "FMT=1" src/core_obj.asm aeloxis_core.obj   COFF x64           (Windows/lld-link)
; ฟังก์ชันที่ส่งออก:   aeloxis_compile(block*)      SysV ABI   (block ใน rdi)
;                      aeloxis_compile_ms(block*)   Win64 ABI  (block ใน rcx)
; ดู core/core_api.asm และ include/aeloxis_core.h
; =====================================================================
include 'fasm2.inc'
include 'aeloxis.inc'

if ~ definite FMT
  FMT = 0
end if

if FMT = 1
    format MS64 COFF
    section '.text' code readable executable align 16
    public aeloxis_compile
    public aeloxis_compile_ms
    include 'core/core_code.asm'
    section '.data' data readable writeable align 16
    include 'core/core_data.asm'
    section '.bss' data readable writeable align 16
    include 'core/core_bss.asm'
else
    format ELF64
    section '.text' executable align 16
    public aeloxis_compile
    public aeloxis_compile_ms
    include 'core/core_code.asm'
    section '.data' writeable align 16
    include 'core/core_data.asm'
    section '.bss' writeable align 16
    include 'core/core_bss.asm'
end if
