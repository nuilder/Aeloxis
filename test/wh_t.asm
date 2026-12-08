; ทดสอบเส้นทางโค้ด Windows (os_win + win_start) บน Linux
; โดยจำลอง kernel32 ด้วย stub ที่ทำตาม Win64 ABI และตรวจ stack alignment
include 'fasm2.inc'
format ELF64 executable 3
entry boot

segment readable writeable
cmdline db 'aeloxisc.exe /tmp/nonexistent.pasm',0
GetStdHandle dq s_GetStdHandle
WriteFile dq s_WriteFile
ExitProcess dq s_ExitProcess
GetCommandLineA dq s_GetCommandLineA
CreateFileA dq s_CreateFileA
GetFileSize dq s_GetFileSize
VirtualAlloc dq s_VirtualAlloc
ReadFile dq s_ReadFile
statbuf rb 144
include '../src/win_data.asm'

segment readable executable
include '../src/core_code.asm'
include '../src/os_win.asm'
include '../src/win_start.asm'

macro chk_align
    lea rax, [rsp+8]
    test al, 15
    jz @f
    ud2
@@:
end macro

s_GetStdHandle:
    chk_align
    mov eax, 1
    cmp ecx, -12
    jne .r
    mov eax, 2
.r: ret
s_WriteFile:
    chk_align
    push rsi
    push rdi
    mov rdi, rcx
    mov rsi, rdx
    mov rdx, r8
    mov eax, 1
    syscall
    pop rdi
    pop rsi
    mov eax, 1
    ret
s_ExitProcess:
    chk_align
    mov edi, ecx
    mov eax, 60
    syscall
s_GetCommandLineA:
    chk_align
    lea rax, [cmdline]
    ret
s_CreateFileA:
    chk_align
    push rsi
    push rdi
    mov rdi, rcx
    xor esi, esi
    xor edx, edx
    mov eax, 2
    syscall
    test rax, rax
    jns .ok
    mov rax, -1
.ok:
    pop rdi
    pop rsi
    ret
s_GetFileSize:
    chk_align
    push rsi
    push rdi
    mov rdi, rcx
    lea rsi, [statbuf]
    mov eax, 5
    syscall
    mov rax, qword [statbuf+48]
    pop rdi
    pop rsi
    ret
s_VirtualAlloc:
    chk_align
    push rsi
    push rdi
    push r10
    push r8
    push r9
    xor edi, edi
    mov rsi, rdx
    mov edx, 3
    mov r10d, 0x22
    mov r8, -1
    xor r9d, r9d
    mov eax, 9
    syscall
    pop r9
    pop r8
    pop r10
    pop rdi
    pop rsi
    ret
s_ReadFile:
    chk_align
    push rsi
    push rdi
    mov rdi, rcx
    mov rsi, rdx
    mov rdx, r8
    xor eax, eax
    syscall
    pop rdi
    pop rsi
    mov eax, 1
    ret

boot:
    ; เข้า start แบบ Windows (rsp ≡ 8 mod 16 เหมือนตอนถูกเรียกจริง)
    sub rsp, 8
    call start

segment readable writeable
include '../src/core_bss.asm'
