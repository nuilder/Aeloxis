; axlib_linux - โปรแกรมห่อ (CLI) ของ axlib บน Linux  *ไม่ใช่ส่วนแกน*  :  axlib [-t] input.axl [-o output.bin]
;   ไม่ใส่ -t : สร้างไฟล์ .bin (แปลเป็น fasm -> เข้ารหัส -> .bin)     -t : แค่ดูข้อความ fasm ที่แปลได้ (ออก stdout หรือ -o)
host_write_all:                         ; rdi=fd rsi=ptr rdx=len
.l:
    test rdx, rdx
    jz .done
    mov eax, 1
    push rdi
    push rsi
    push rdx
    syscall
    pop rdx
    pop rsi
    pop rdi
    test rax, rax
    jle .done
    add rsi, rax
    sub rdx, rax
    jmp .l
.done:
    ret
host_write_z:                           ; rdi=fd rsi=z
    mov rdx, rsi
@@:
    cmp byte [rdx], 0
    je @f
    inc rdx
    jmp @b
@@:
    sub rdx, rsi
    jmp host_write_all
host_exit:
    mov eax, 60
    syscall

start:
    mov rcx, [rsp]
    lea rbx, [rsp+16]
    dec rcx
    xor r12d, r12d                      ; โหมด
    xor r13d, r13d                      ; ไฟล์เข้า
    xor r14d, r14d                      ; ไฟล์ออก
.arg:
    test rcx, rcx
    jz .args_done
    mov rsi, [rbx]
    add rbx, 8
    dec rcx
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
    test rcx, rcx
    jz .usage
    mov r14, [rbx]
    add rbx, 8
    dec rcx
    jmp .arg
.file:
    test r13, r13
    jnz .usage
    mov r13, rsi
    jmp .arg
.args_done:
    test r13, r13
    jz .usage
    mov eax, 2                          ; open(input, O_RDONLY)
    mov rdi, r13
    xor esi, esi
    xor edx, edx
    syscall
    test rax, rax
    js .noopen
    mov r15, rax                        ; fd
    xor ebx, ebx                        ; ขนาดที่อ่านแล้ว
.rd:
    xor eax, eax
    mov rdi, r15
    lea rsi, [axl_in+rbx]
    mov edx, AXL_IN_MAX + 1
    sub rdx, rbx
    jz .toobig
    syscall
    test rax, rax
    js .noopen
    jz .rdone
    add rbx, rax
    jmp .rd
.rdone:
    mov eax, 3
    mov rdi, r15
    syscall
    cmp rbx, AXL_IN_MAX
    ja .toobig
    lea rsi, [axl_in]
    mov rdx, rbx
    mov ecx, r12d
    call axl_build
    test eax, eax
    jnz .fail
    test r14, r14
    jnz .haveout
    cmp r12d, 1
    jne .defout
    mov edi, 1                          ; -t ไม่มี -o : stdout
    mov rsi, [axl_res_ptr]
    mov rdx, [axl_res_len]
    call host_write_all
    xor edi, edi
    jmp host_exit
.defout:                                ; input.axl -> input.bin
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
    cmp byte [rdi+rcx-3], 'a'
    jne .app
    cmp byte [rdi+rcx-2], 'x'
    jne .app
    cmp byte [rdi+rcx-1], 'l'
    jne .app
    sub ecx, 4
.app:
    mov dword [rdi+rcx], '.bin'
    mov byte [rdi+rcx+4], 0
    mov r14, rdi
.haveout:
    mov eax, 2                          ; open(out, O_WRONLY|O_CREAT|O_TRUNC, 0644)
    mov rdi, r14
    mov esi, 0x241
    mov edx, 0x1A4
    syscall
    test rax, rax
    js .nowrite
    mov r15, rax
    mov rdi, r15
    mov rsi, [axl_res_ptr]
    mov rdx, [axl_res_len]
    call host_write_all
    mov eax, 3
    mov rdi, r15
    syscall
    mov edi, 1
    lea rsi, [m_wrote]
    call host_write_z
    mov edi, 1
    mov rsi, r14
    call host_write_z
    mov edi, 1
    lea rsi, [m_nl]
    call host_write_z
    xor edi, edi
    jmp host_exit
.fail:
    mov edi, 2
    lea rsi, [m_axlib]
    call host_write_z
    mov edi, 2
    mov rsi, r13
    call host_write_z
    mov edi, 2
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
    mov edi, 2
    call host_write_z
    mov edi, 2
    lea rsi, [m_colsp]
    call host_write_z
    mov edi, 2
    mov rsi, [axl_err_msg]
    call host_write_z
    mov edi, 2
    lea rsi, [m_nl]
    call host_write_z
    mov edi, 1
    jmp host_exit
.usage:
    mov edi, 2
    lea rsi, [m_usage]
    call host_write_z
    mov edi, 2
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
    mov edi, 2
    push rsi
    lea rsi, [m_axlib]
    call host_write_z
    mov edi, 2
    pop rsi
    call host_write_z
    mov edi, 2
    lea rsi, [m_nl]
    call host_write_z
    mov edi, 1
    jmp host_exit
