; ทดสอบเส้นทางโค้ด Windows (core + host_windows) บน Linux
; โดยจำลอง kernel32 ด้วย stub ที่ทำตาม Win64 ABI และตรวจ stack alignment
include 'fasm2.inc'
include '../src/aeloxis.inc'
HOST_OUT_SIZE = 134217728
format ELF64 executable 3
entry boot

segment readable writeable
CMDLINE_PLACEHOLDER
INCENV_PLACEHOLDER
envp_arr dq envinc, 0
sh_path db '/bin/sh',0
sh_a0 db 'sh',0
sh_a1 db '-c',0
fg_path db 'tc/fasmg.x64',0
tmp_slash db '/tmp/',0
wstatus dq 0
cmdout rb 2048
argv_sh dq sh_a0, sh_a1, cmdout, 0
GetStdHandle dq s_GetStdHandle
WriteFile dq s_WriteFile
ExitProcess dq s_ExitProcess
GetCommandLineA dq s_GetCommandLineA
CreateFileA dq s_CreateFileA
GetFileSize dq s_GetFileSize
VirtualAlloc dq s_VirtualAlloc
ReadFile dq s_ReadFile
CloseHandle dq s_CloseHandle
GetModuleFileNameA dq s_GetModuleFileNameA
GetTempPathA dq s_GetTempPathA
GetCurrentProcessId dq s_GetCurrentProcessId
SetEnvironmentVariableA dq s_SetEnvironmentVariableA
CreateProcessA dq s_CreateProcessA
WaitForSingleObject dq s_WaitForSingleObject
GetExitCodeProcess dq s_GetExitCodeProcess
DeleteFileA dq s_DeleteFileA
statbuf rb 144
include '../src/core/core_data.asm'
include '../src/host/windows/host_windows_data.asm'

segment readable executable
include '../src/core/core_code.asm'
include '../src/host/windows/host_windows.asm'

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
    mov [r9], eax                ; WriteFile: จำนวนไบต์ที่เขียนจริง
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
    mov rsi, rcx                 ; Windows ใช้ \ ; Linux ใช้ / : แปลงในที่เดิม
.cv:
    cmp byte [rsi], 0
    je .cvd
    cmp byte [rsi], 5Ch
    jne .cvn
    mov byte [rsi], '/'
.cvn:
    inc rsi
    jmp .cv
.cvd:
    xor esi, esi
    test edx, 0x40000000
    jz .ro
    mov esi, 0x241                ; O_WRONLY|O_CREAT|O_TRUNC
    mov edx, 0x1A4                ; 0644
    jmp .op
.ro:
    xor edx, edx
.op:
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
s_CloseHandle:
    chk_align
    push rsi
    push rdi
    mov rdi, rcx
    mov eax, 3
    syscall
    pop rdi
    pop rsi
    mov eax, 1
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
    mov [r9], eax                ; จำนวนไบต์ที่อ่านได้
    pop rdi
    pop rsi
    mov eax, 1
    ret
s_GetModuleFileNameA:
    chk_align
    mov dword [rdx], 'x.ex'
    mov word [rdx+4], 'e'
    mov eax, 5
    ret

s_GetTempPathA:
    chk_align
    mov dword [rdx], '/tmp'
    mov word [rdx+4], '/'
    mov eax, 5
    ret
s_GetCurrentProcessId:
    chk_align
    mov eax, 39
    syscall
    ret
s_SetEnvironmentVariableA:
    chk_align
    mov eax, 1
    ret
s_DeleteFileA:
    chk_align
    push rdi
    mov rdi, rcx
    mov eax, 87
    syscall
    pop rdi
    mov eax, 1
    ret
s_CreateProcessA:
    chk_align
    push rbx
    push rsi
    push rdi
    mov rbx, [rsp+24+80]      ; lpProcessInformation (arg10) = [rsp+8+..]
    ; cmdline (rdx) : แทนชื่อโปรแกรมตัวแรก ("...") ด้วย tc/fasmg.x64
    lea rdi, [cmdout]
    lea rsi, [fg_path]
.c1:
    lodsb
    stosb
    test al, al
    jnz .c1
    dec rdi
    mov rsi, rdx
    inc rsi
.c2:
    lodsb
    cmp al, '"'
    jne .c2
.c3:
    lodsb
    stosb
    test al, al
    jnz .c3
    mov eax, 57
    syscall
    test eax, eax
    jnz .parent
    lea rdi, [sh_path]
    lea rsi, [argv_sh]
    lea rdx, [envp_arr]
    mov eax, 59
    syscall
    mov edi, 127
    mov eax, 60
    syscall
.parent:
    mov [rbx], rax
    mov qword [rbx+8], 99
    mov eax, 1
    pop rdi
    pop rsi
    pop rbx
    ret
s_WaitForSingleObject:
    chk_align
    push rsi
    push rdi
    push r10
    mov rdi, rcx
    lea rsi, [wstatus]
    xor edx, edx
    xor r10d, r10d
    mov eax, 61
    syscall
    pop r10
    pop rdi
    pop rsi
    xor eax, eax
    ret
s_GetExitCodeProcess:
    chk_align
    mov eax, dword [wstatus]
    shr eax, 8
    and eax, 255
    mov [rdx], eax
    mov eax, 1
    ret

boot:
    ; เข้า start แบบ Windows (rsp ≡ 8 mod 16 เหมือนตอนถูกเรียกจริง)
    sub rsp, 8
    call start

segment readable writeable
include '../src/core/core_bss.asm'
