; host_linux - โปรแกรมห่อ (CLI) สำหรับ Linux  *ไม่ใช่ส่วนของ core*  : อ่านไฟล์ -> เรียก aeloxis_compile -> พิมพ์ผล
;   aeloxisc [-S] file.axis   (-S = ปล่อยข้อความ fasm2 ออก stdout ; ไม่ใส่ = dump AST ดีบัก)
host_write_all:                 ; rdi=fd rsi=ptr rdx=len  (วนจนครบ)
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

host_exit:
    mov eax, 60
    syscall

start:
    mov rax, [rsp]
    cmp rax, 2
    jl .usage
    mov rax, [rsp+16]
    cmp byte [rax], '-'
    jne .gotfile
    mov ecx, 1
    cmp byte [rax+1], 'S'
    je .modeok
    mov ecx, 2                  ; -X = -S + ขยายแมโคร IR (x86-64) ให้ fasmg ประกอบเร็วขึ้น
    cmp byte [rax+1], 'X'
    jne .gotfile
.modeok:
    cmp qword [rsp], 3
    jl .usage
    mov [hblk+BLK_MODE], rcx
    mov rax, [rsp+24]
.gotfile:
    mov rdi, rax
    mov [main_path], rax
    mov eax, 2                  ; open
    xor esi, esi
    xor edx, edx
    syscall
    test rax, rax
    js .openfail
    mov r15, rax
    mov eax, 5                  ; fstat
    mov rdi, r15
    lea rsi, [statbuf]
    syscall
    mov rsi, qword [statbuf+48]
    mov [hblk+BLK_SRCLEN], rsi
    test rsi, rsi
    jz .nosrc
    mov eax, 9                  ; mmap ซอร์ส (อ่านอย่างเดียว)
    xor edi, edi
    mov edx, 1
    mov r10d, 2
    mov r8, r15
    xor r9d, r9d
    syscall
    cmp rax, -4096
    ja .openfail
    mov [hblk+BLK_SRC], rax
.nosrc:
    mov eax, 9                  ; mmap บัฟเฟอร์ผลลัพธ์ 256 MB (หน่วยความจำจริงใช้ตามที่เขียนเท่านั้น)
    xor edi, edi
    mov esi, HOST_OUT_SIZE
    mov edx, 3
    mov r10d, 0x4022            ; MAP_PRIVATE|MAP_ANONYMOUS|MAP_NORESERVE
    mov r8, -1
    xor r9d, r9d
    syscall
    cmp rax, -4096
    ja .openfail
    mov [hblk+BLK_OUT], rax
    mov qword [hblk+BLK_OUTCAP], HOST_OUT_SIZE
    lea rax, [herr]
    mov [hblk+BLK_ERR], rax
    mov qword [hblk+BLK_ERRCAP], 65536
.compile:
    lea rdi, [hblk]
    call aeloxis_compile
    cmp eax, 4                  ; 4 = load("path") ต้องการไฟล์ : อ่านแล้วแปลใหม่
    jne .not_src
    inc dword [src_rounds]
    cmp dword [src_rounds], 256
    ja .incfail
    call host_load_src
    test eax, eax
    jz .compile
    jmp .incfail
.not_src:
    cmp eax, 3                  ; 3 = ต้องการแพ็กเกจ inc/NAME.inc : โหลดแล้วแปลใหม่
    jne .compiled
    inc dword [inc_rounds]
    cmp dword [inc_rounds], 32
    ja .incfail
    call host_load_inc
    test eax, eax
    jz .compile
.incfail:
    mov edi, 1
    jmp host_exit
.compiled:
    mov r12d, eax
    mov rsi, [hblk+BLK_OUT]
    mov rdx, [hblk+BLK_OUTLEN]
    mov edi, 1
    call host_write_all
    lea rsi, [herr]
    mov rdx, [hblk+BLK_ERRLEN]
    mov edi, 2
    call host_write_all
    xor edi, edi
    test r12d, r12d
    jz host_exit
    mov edi, 1
    jmp host_exit
.usage:
    mov edi, 2
    lea rsi, [msg_usage]
    mov edx, msg_usage_len
    call host_write_all
    mov edi, 1
    jmp host_exit
.openfail:
    mov edi, 2
    lea rsi, [msg_openfail]
    mov edx, msg_openfail_len
    call host_write_all
    mov edi, 1
    jmp host_exit

; host_load_inc : อ่านชื่อจาก "need-inc:NAME" ใน herr แล้วโหลด <โฟลเดอร์ของ aeloxisc>/inc/NAME.inc (ไม่เจอ -> ./inc/NAME.inc)
;   ต่อท้าย incbuf เป็น [ความยาว 8 ไบต์][ไฟล์ zip] ; คืน eax = 0 สำเร็จ , 1 ไม่พบ (พิมพ์ข้อความแล้ว)
host_load_inc:
    push rbx
    lea rsi, [herr+9]
    lea rdi, [incname]
    xor ecx, ecx
.nm:
    movzx eax, byte [rsi+rcx]
    cmp al, 10
    je .nm_end
    test al, al
    jz .nm_end
    cmp ecx, 24
    jae .notfound
    cmp al, '_'
    je .nm_ok
    cmp al, '0'
    jb .notfound
    cmp al, '9'
    jbe .nm_ok
    cmp al, 'a'
    jb .notfound
    cmp al, 'z'
    ja .notfound
.nm_ok:
    mov [rdi+rcx], al
    inc ecx
    jmp .nm
.nm_end:
    test ecx, ecx
    jz .notfound
    mov byte [rdi+rcx], 0
    lea rsi, [incname]                  ; ขอชื่อเดิมซ้ำ = โหลดแล้วแต่แพ็กเกจไม่ตรงชื่อ / ไฟล์เสีย -> หยุดพร้อมข้อความ (ไม่วนซ้ำเงียบ ๆ)
    lea rdi, [incprev]
    cmp byte [rdi], 0
    je .fresh
.cmp:
    mov al, [rsi]
    cmp al, [rdi]
    jne .fresh
    test al, al
    jz .samename
    inc rsi
    inc rdi
    jmp .cmp
.samename:
    jmp .badpk
.fresh:
    mov eax, 89                 ; readlink("/proc/self/exe")
    lea rdi, [exe_self]
    lea rsi, [incpath]
    mov edx, 3000
    syscall
    test rax, rax
    jle .cwd
    mov rcx, rax
.sl:
    test rcx, rcx
    jz .cwd
    cmp byte [incpath+rcx-1], '/'
    je .gotdir
    dec rcx
    jmp .sl
.gotdir:
    mov r9, rcx                         ; ความยาวของ "<โฟลเดอร์>/"
    lea rdi, [incpath+rcx]
    call host_inc_name
    mov eax, 2
    lea rdi, [incpath]
    xor esi, esi
    xor edx, edx
    syscall
    test rax, rax
    jns .opened
    lea rdi, [incpath+r9]               ; ไม่เจอ -> ลอง <โฟลเดอร์>/../inc/NAME.inc (aeloxisc อยู่ในโฟลเดอร์ย่อย linux/ ของชุดติดตั้ง)
    mov word [rdi], '..'
    mov byte [rdi+2], '/'
    add rdi, 3
    call host_inc_name
    mov eax, 2
    lea rdi, [incpath]
    xor esi, esi
    xor edx, edx
    syscall
    test rax, rax
    jns .opened
.cwd:
    lea rdi, [incpath]
    call host_inc_name
    mov eax, 2
    lea rdi, [incpath]
    xor esi, esi
    xor edx, edx
    syscall
    test rax, rax
    js .notfound
.opened:
    mov rbx, rax
    mov rdx, INC_MAX
    sub rdx, [inc_used]
    sub rdx, 16
    jbe .toobig
    lea rsi, [incbuf]
    add rsi, [inc_used]
    add rsi, 8
    xor r8d, r8d                ; จำนวนที่อ่านได้รวม
.rd:
    mov eax, 0
    mov rdi, rbx
    push rsi
    push rdx
    push r8
    syscall
    pop r8
    pop rdx
    pop rsi
    test rax, rax
    jle .rd_done
    add rsi, rax
    sub rdx, rax
    add r8, rax
    test rdx, rdx
    jnz .rd
.rd_done:
    mov eax, 3                  ; close
    mov rdi, rbx
    push r8
    syscall
    pop r8
    lea rsi, [incbuf]
    mov rax, [inc_used]
    mov [rsi+rax], r8
    lea rax, [rax+r8+8]
    mov [inc_used], rax
    mov [hblk+BLK_INCLEN], rax
    mov [hblk+BLK_INC], rsi
    lea rsi, [incname]
    lea rdi, [incprev]
    xor ecx, ecx
@@:
    mov al, [rsi+rcx]
    mov [rdi+rcx], al
    inc ecx
    test al, al
    jnz @b
    xor eax, eax
    pop rbx
    ret
.toobig:
    mov edi, 2
    lea rsi, [msg_incbig]
    mov edx, msg_incbig_len
    call host_write_all
    mov eax, 1
    pop rbx
    ret
.badpk:
    mov edi, 2
    lea rsi, [msg_badpk1]
    mov edx, msg_badpk1_len
    call host_write_all
    lea rsi, [incname]
    xor edx, edx
@@:
    cmp byte [rsi+rdx], 0
    je @f
    inc edx
    jmp @b
@@:
    mov edi, 2
    call host_write_all
    mov edi, 2
    lea rsi, [msg_badpk2]
    mov edx, msg_badpk2_len
    call host_write_all
    mov eax, 1
    pop rbx
    ret
.notfound:
    mov edi, 2
    lea rsi, [msg_nomod1]
    mov edx, msg_nomod1_len
    call host_write_all
    lea rsi, [herr+9]
    xor edx, edx
.cnt:
    cmp byte [rsi+rdx], 10
    je .cnt_e
    cmp byte [rsi+rdx], 0
    je .cnt_e
    inc edx
    jmp .cnt
.cnt_e:
    mov edi, 2
    call host_write_all
    mov edi, 2
    lea rsi, [msg_nomod2]
    mov edx, msg_nomod2_len
    call host_write_all
    mov eax, 1
    pop rbx
    ret

host_inc_name:                  ; rdi = ปลายทาง : เขียน  inc/NAME.inc  แล้วปิดท้าย 0
    mov dword [rdi], 'inc/'
    add rdi, 4
    lea rsi, [incname]
.l:
    mov al, [rsi]
    test al, al
    jz .e
    mov [rdi], al
    inc rdi
    inc rsi
    jmp .l
.e:
    mov dword [rdi], '.bin'
    mov byte [rdi+4], 0
    ret

; host_load_src : "need-src:PATH" ใน herr -> อ่านไฟล์ (path สัมพันธ์กับโฟลเดอร์ของไฟล์หลัก ; path เต็มที่ขึ้นต้นด้วย / ใช้ตรง ๆ)
;   ต่อท้าย filebuf เป็น [ความยาว path 8][path][ความยาวข้อมูล 8][ข้อมูล] ; eax = 0 สำเร็จ , 1 ผิดพลาด (พิมพ์ข้อความแล้ว)
host_load_src:
    push rbx
    push r12
    push r13
    lea rsi, [herr+9]
    xor ecx, ecx
.len:
    movzx eax, byte [rsi+rcx]
    cmp al, 10
    je .len_e
    test al, al
    jz .len_e
    inc ecx
    cmp ecx, 1000
    jb .len
    jmp .bad
.len_e:
    test ecx, ecx
    jz .bad
    mov r12d, ecx                       ; r12 = ความยาว path
.dd_ok:
    xor r13d, r13d
    lea rsi, [herr+9]
    cmp byte [rsi], '/'
    je .sl_e                            ; path เต็ม (เริ่มด้วย /) : ไม่ต่อโฟลเดอร์ของไฟล์หลัก
    mov rdi, [main_path]
    mov rcx, rdi                        ; r13 = ความยาวโฟลเดอร์ของไฟล์หลัก (รวม /) ; 0 ถ้าเป็น path เต็ม
    xor edx, edx
.sl:
    cmp byte [rdi+rdx], 0
    je .sl_e
    cmp byte [rdi+rdx], '/'
    jne .sl_n
    lea r13d, [rdx+1]
.sl_n:
    inc edx
    jmp .sl
.sl_e:
    lea rdi, [srcpath]
    mov rsi, [main_path]
    mov ecx, r13d
    rep movsb
    lea rsi, [herr+9]
    mov ecx, r12d
    rep movsb
    mov byte [rdi], 0
    mov eax, 2
    lea rdi, [srcpath]
    xor esi, esi
    xor edx, edx
    syscall
    test rax, rax
    js .nofile
    mov rbx, rax
    ; ส่วนหัว: [ความยาว path][path]
    mov rdi, [file_used]
    lea rax, [rdi+r12+24]
    cmp rax, FILE_MAX
    jae .big
    lea r13, [filebuf]
    add r13, rdi
    mov [r13], r12
    lea rdi, [r13+8]
    lea rsi, [herr+9]
    mov ecx, r12d
    rep movsb                           ; rdi = ตำแหน่งความยาวข้อมูล
    mov r13, rdi
    lea rsi, [rdi+8]
    mov rdx, FILE_MAX
    lea rax, [filebuf]
    sub rdx, rsi
    add rdx, rax
    sub rdx, 8
    jbe .big_close
    xor r8d, r8d
.rd:
    mov eax, 0
    mov rdi, rbx
    push rsi
    push rdx
    push r8
    syscall
    pop r8
    pop rdx
    pop rsi
    test rax, rax
    jle .rd_done
    add rsi, rax
    sub rdx, rax
    add r8, rax
    test rdx, rdx
    jnz .rd
.rd_done:
    mov eax, 3
    mov rdi, rbx
    push r8
    syscall
    pop r8
    mov [r13], r8
    lea rax, [r13+8+r8]
    lea rdx, [filebuf]
    sub rax, rdx
    mov [file_used], rax
    mov [hblk+BLK_FILESLEN], rax
    mov [hblk+BLK_FILES], rdx
    xor eax, eax
    jmp .out
.big_close:
    mov eax, 3
    mov rdi, rbx
    syscall
.big:
    mov edi, 2
    lea rsi, [msg_filebig]
    mov edx, msg_filebig_len
    call host_write_all
    mov eax, 1
    jmp .out
.nofile:
    mov edi, 2
    lea rsi, [msg_nofile1]
    mov edx, msg_nofile1_len
    call host_write_all
    mov edi, 2
    lea rsi, [herr+9]
    mov edx, r12d
    call host_write_all
    mov edi, 2
    lea rsi, [msg_nofile2]
    mov edx, msg_nofile2_len
    call host_write_all
    mov eax, 1
    jmp .out
.bad:
    mov edi, 2
    lea rsi, [msg_badload]
    mov edx, msg_badload_len
    call host_write_all
    mov eax, 1
.out:
    pop r13
    pop r12
    pop rbx
    ret
