; axlib_windows - โปรแกรมห่อ (CLI) ของ axlib บน Windows (kernel32 ล้วน ๆ)  :  axlib [-t] input.axl [-o output.bin]
;   (ยังไม่เคยรันบน Windows จริง - ประกอบผ่านและตรรกะเหมือนฝั่ง Linux ที่ทดสอบแล้ว ; ถ้าพังช่วยแจ้ง)
split_cmdline:                          ; rsi = command line -> argv_ptrs / argc_val (สูงสุด 8 คำ)
    push rbx
    lea rdi, [argv_buf]
    xor ebx, ebx
.next_tok:
.skip_ws:
    mov al, [rsi]
    cmp al, ' '
    je .adv
    cmp al, 9
    jne .tok_start
.adv:
    inc rsi
    jmp .skip_ws
.tok_start:
    test al, al
    jz .done
    cmp ebx, 8
    jae .done
    lea rax, [argv_ptrs]
    mov [rax+rbx*8], rdi
    inc ebx
    cmp byte [rsi], '"'
    je .quoted
.plain:
    mov al, [rsi]
    test al, al
    jz .endtok
    cmp al, ' '
    je .endtok
    mov [rdi], al
    inc rdi
    inc rsi
    jmp .plain
.quoted:
    inc rsi
.q:
    mov al, [rsi]
    test al, al
    jz .endtok
    cmp al, '"'
    je .qend
    mov [rdi], al
    inc rdi
    inc rsi
    jmp .q
.qend:
    inc rsi
.endtok:
    mov byte [rdi], 0
    inc rdi
    jmp .next_tok
.done:
    mov [argc_val], ebx
    pop rbx
    ret

host_write_all:                         ; ecx = 1 stdout / 2 stderr , rsi = ptr , rdx = len
    push rbx
    push rdi
    push r12
    push r13
    push r14
    mov rbx, rsp
    mov r12, rsi
    mov r13, rdx
    neg ecx
    sub ecx, 10
    and rsp, -16
    sub rsp, 48
    call [GetStdHandle]
    mov r14, rax
.l:
    test r13, r13
    jz .done
    mov rcx, r14
    mov rdx, r12
    mov r8d, 0x40000000
    cmp r13, r8
    jae @f
    mov r8d, r13d
@@:
    lea r9, [os_written]
    mov qword [rsp+32], 0
    call [WriteFile]
    test eax, eax
    jz .done
    mov eax, [os_written]
    test eax, eax
    jz .done
    add r12, rax
    sub r13, rax
    jmp .l
.done:
    mov rsp, rbx
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rbx
    ret
host_write_z:                           ; ecx = 1/2 , rsi = z
    mov rdx, rsi
@@:
    cmp byte [rdx], 0
    je @f
    inc rdx
    jmp @b
@@:
    sub rdx, rsi
    jmp host_write_all
host_exit:                              ; ecx = code
    and rsp, -16
    sub rsp, 32
    call [ExitProcess]

start:
    and rsp, -16
    sub rsp, 64
    call [GetCommandLineA]
    mov rsi, rax
    call split_cmdline
    xor r12d, r12d                      ; โหมด
    xor r13d, r13d                      ; ไฟล์เข้า
    xor r14d, r14d                      ; ไฟล์ออก
    mov ebx, 1                          ; ดัชนี argv
.arg:
    cmp ebx, [argc_val]
    jae .args_done
    lea rax, [argv_ptrs]
    mov rsi, [rax+rbx*8]
    inc ebx
    cmp byte [rsi], '-'
    jne .file
    cmp byte [rsi+2], 0
    jne .usage
    cmp byte [rsi+1], 't'
    jne .o
    mov r12d, 1
    jmp .arg
.o:
    cmp byte [rsi+1], 'o'
    jne .usage
    cmp ebx, [argc_val]
    jae .usage
    lea rax, [argv_ptrs]
    mov r14, [rax+rbx*8]
    inc ebx
    jmp .arg
.file:
    test r13, r13
    jnz .usage
    mov r13, rsi
    jmp .arg
.args_done:
    test r13, r13
    jz .usage
    mov rcx, r13                        ; CreateFileA(input, GENERIC_READ, SHARE_READ, 0, OPEN_EXISTING, NORMAL, 0)
    mov edx, 0x80000000
    mov r8d, 1
    xor r9d, r9d
    mov dword [rsp+32], 3
    mov dword [rsp+40], 0x80
    mov qword [rsp+48], 0
    call [CreateFileA]
    cmp rax, -1
    je .noopen
    mov r15, rax
    xor ebx, ebx
.rd:
    mov ecx, AXL_IN_MAX + 1
    sub ecx, ebx
    jz .toobig
    mov r8d, ecx
    mov rcx, r15
    lea rdx, [axl_in+rbx]
    lea r9, [os_read]
    mov qword [rsp+32], 0
    call [ReadFile]
    test eax, eax
    jz .noopen
    mov eax, [os_read]
    test eax, eax
    jz .rdone
    add ebx, eax
    jmp .rd
.rdone:
    mov rcx, r15
    call [CloseHandle]
    cmp ebx, AXL_IN_MAX
    ja .toobig
    lea rsi, [axl_in]
    mov edx, ebx
    mov ecx, r12d
    call axl_build
    test eax, eax
    jnz .fail
    test r14, r14
    jnz .haveout
    cmp r12d, 1
    jne .defout
    mov ecx, 1
    mov rsi, [axl_res_ptr]
    mov rdx, [axl_res_len]
    call host_write_all
    xor ecx, ecx
    jmp host_exit
.defout:
    lea rdi, [outname]
    mov rsi, r13
    xor ecx, ecx
@@:
    mov al, [rsi+rcx]
    test al, al
    jz @f
    cmp ecx, 500
    jae .toolong
    mov [rdi+rcx], al
    inc ecx
    jmp @b
@@:
    cmp ecx, 4
    jb .app
    cmp byte [rdi+rcx-4], '.'
    jne .app
    mov al, [rdi+rcx-3]
    or al, 32
    cmp al, 'a'
    jne .app
    mov al, [rdi+rcx-2]
    or al, 32
    cmp al, 'x'
    jne .app
    mov al, [rdi+rcx-1]
    or al, 32
    cmp al, 'l'
    jne .app
    sub ecx, 4
.app:
    mov dword [rdi+rcx], '.bin'
    mov byte [rdi+rcx+4], 0
    mov r14, rdi
.haveout:
    mov rcx, r14                        ; CreateFileA(out, GENERIC_WRITE, 0, 0, CREATE_ALWAYS, NORMAL, 0)
    mov edx, 0x40000000
    xor r8d, r8d
    xor r9d, r9d
    mov dword [rsp+32], 2
    mov dword [rsp+40], 0x80
    mov qword [rsp+48], 0
    call [CreateFileA]
    cmp rax, -1
    je .nowrite
    mov r15, rax
    mov rcx, r15
    mov rsi, [axl_res_ptr]
    mov rdx, [axl_res_len]
    mov r12, rsi
    mov r13, rdx
.wl:
    test r13, r13
    jz .wdone
    mov rcx, r15
    mov rdx, r12
    mov r8d, 0x40000000
    cmp r13, r8
    jae @f
    mov r8d, r13d
@@:
    lea r9, [os_written]
    mov qword [rsp+32], 0
    call [WriteFile]
    test eax, eax
    jz .nowrite
    mov eax, [os_written]
    test eax, eax
    jz .nowrite
    add r12, rax
    sub r13, rax
    jmp .wl
.wdone:
    mov rcx, r15
    call [CloseHandle]
    mov ecx, 1
    lea rsi, [m_wrote]
    call host_write_z
    mov ecx, 1
    mov rsi, r14
    call host_write_z
    mov ecx, 1
    lea rsi, [m_nl]
    call host_write_z
    xor ecx, ecx
    jmp host_exit
.fail:
    mov ecx, 2
    lea rsi, [m_axlib]
    call host_write_z
    mov ecx, 2
    mov rsi, r13
    call host_write_z
    mov ecx, 2
    lea rsi, [m_colon]
    call host_write_z
    mov rax, [axl_err_line]
    lea rdi, [axl_tmp+40]
    mov byte [rdi], 0
    mov ecx, 10
@@:
    xor edx, edx
    div rcx
    add dl, '0'
    dec rdi
    mov [rdi], dl
    test rax, rax
    jnz @b
    mov rsi, rdi
    mov ecx, 2
    call host_write_z
    mov ecx, 2
    lea rsi, [m_colsp]
    call host_write_z
    mov ecx, 2
    mov rsi, [axl_err_msg]
    call host_write_z
    mov ecx, 2
    lea rsi, [m_nl]
    call host_write_z
    mov ecx, 1
    jmp host_exit
.usage:
    mov ecx, 2
    lea rsi, [m_usage]
    call host_write_z
    mov ecx, 2
    jmp host_exit
.noopen:
    lea rsi, [m_noopen]
    jmp .msg
.nowrite:
    lea rsi, [m_nowrite]
    jmp .msg
.toobig:
    lea rsi, [m_toobig]
    jmp .msg
.toolong:
    lea rsi, [m_toolong]
.msg:
    push rsi
    push rsi
    mov ecx, 2
    lea rsi, [m_axlib]
    call host_write_z
    pop rsi
    pop rsi
    mov ecx, 2
    call host_write_z
    mov ecx, 2
    lea rsi, [m_nl]
    call host_write_z
    mov ecx, 1
    jmp host_exit
