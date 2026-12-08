; host_windows - โปรแกรมห่อ (CLI) สำหรับ Windows  *ไม่ใช่ส่วนของ core*  : อ่านไฟล์ -> aeloxis_compile_ms -> พิมพ์ผล
; ตัด command line เป็น token: rsi=cmdline  -> argv_buf, คืนจำนวน token ใน eax
; token ที่ i อยู่ที่ argv_ptrs[i]

split_cmdline:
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
    cmp ebx, 4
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


host_write_all:                 ; ecx = 1 stdout / 2 stderr , rsi = ptr , rdx = len  (วนจนครบ ; จัด stack เอง)
    push rbx
    push rdi
    push r12
    push r13
    push r14
    mov rbx, rsp
    mov r12, rsi
    mov r13, rdx
    neg ecx
    sub ecx, 10                  ; 1 -> -11 (STD_OUTPUT_HANDLE) , 2 -> -12 (STD_ERROR_HANDLE)
    and rsp, -16
    sub rsp, 48
    call [GetStdHandle]
    mov r14, rax
.l:
    test r13, r13
    jz .done
    mov rcx, r14
    mov rdx, r12
    mov r8d, 0x40000000          ; ครั้งละไม่เกิน 1 GB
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

host_exit:                      ; ecx = code
    and rsp, -16
    sub rsp, 32
    call [ExitProcess]

start:
    and rsp, -16
    sub rsp, 64
    call [GetCommandLineA]
    mov rsi, rax
    call split_cmdline
    cmp dword [argc_val], 2
    jl .usage
    mov rcx, [argv_ptrs+8]       ; argv[1]
    cmp byte [rcx], '-'
    jne .gotfile
    mov eax, 1
    cmp byte [rcx+1], 'S'
    je .modeok
    mov eax, 2                   ; -X = -S + ขยายแมโคร IR (x86-64)
    cmp byte [rcx+1], 'X'
    je .modeok
    cmp byte [rcx+1], 'B'        ; -B file.axis [kind] = แปลแล้วประกอบเป็นไฟล์ปลายทางเลย (fasmg อยู่ในตัว exe นี้)
    jne .gotfile
    cmp dword [argc_val], 3
    jl .usage
    mov dword [build_flag], 1
    lea rsi, [kind_default]
    cmp dword [argc_val], 4
    jl .kind_set
    mov rsi, [argv_ptrs+24]
.kind_set:
    call host_kind_lookup
    test eax, eax
    jnz .badkind
    mov eax, 1
    cmp dword [build_a], 0
    jne .modeok                  ; ไม่ใช่ x86-64 : -S
    mov eax, 2                   ; x86-64 : -X (เร็วกว่า เหมือน build.bat)
.modeok:
    cmp dword [argc_val], 3
    jl .usage
    mov [hblk+BLK_MODE], rax
    mov rcx, [argv_ptrs+16]
.gotfile:
    mov [main_path], rcx
    ; CreateFileA(path, GENERIC_READ, FILE_SHARE_READ, 0, OPEN_EXISTING, 0, 0)
    mov edx, 0x80000000
    mov r8d, 1
    xor r9d, r9d
    mov dword [rsp+32], 3
    mov dword [rsp+40], 0
    mov qword [rsp+48], 0
    call [CreateFileA]
    cmp rax, -1
    je .openfail
    mov [hFile], rax
    mov rcx, rax
    xor edx, edx
    call [GetFileSize]
    cmp eax, -1
    je .openfail
    mov eax, eax
    mov [fsize], rax
    mov [hblk+BLK_SRCLEN], rax
    ; VirtualAlloc(0, size+4096, MEM_COMMIT|MEM_RESERVE, PAGE_READWRITE)
    xor ecx, ecx
    lea rdx, [rax+4096]
    mov r8d, 0x3000
    mov r9d, 4
    call [VirtualAlloc]
    test rax, rax
    jz .openfail
    mov [hblk+BLK_SRC], rax
    mov rcx, [hFile]
    mov rdx, rax
    mov r8d, dword [fsize]
    lea r9, [os_written]
    mov qword [rsp+32], 0
    call [ReadFile]
    ; บัฟเฟอร์ผลลัพธ์ 128 MB
    xor ecx, ecx
    mov edx, HOST_OUT_SIZE
    mov r8d, 0x3000
    mov r9d, 4
    call [VirtualAlloc]
    test rax, rax
    jz .openfail
    mov [hblk+BLK_OUT], rax
    mov qword [hblk+BLK_OUTCAP], HOST_OUT_SIZE
    lea rax, [herr]
    mov [hblk+BLK_ERR], rax
    mov qword [hblk+BLK_ERRCAP], 65536
.compile:
    lea rcx, [hblk]
    call aeloxis_compile_ms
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
    cmp eax, 3                  ; 3 = ต้องการแพ็กเกจ inc\NAME.inc : โหลดแล้วแปลใหม่
    jne .compiled
    inc dword [inc_rounds]
    cmp dword [inc_rounds], 32
    ja .incfail
    call host_load_inc
    test eax, eax
    jz .compile
.incfail:
    mov ecx, 1
    jmp host_exit
.compiled:
    mov [hstatus], eax
    cmp dword [build_flag], 0
    je .plain_out
    test eax, eax
    jnz .plain_out               ; แปลไม่ผ่าน : แสดง error ตามปกติ (ไม่เรียก fasmg)
    lea rsi, [herr]
    mov rdx, [hblk+BLK_ERRLEN]
    mov ecx, 2
    call host_write_all
    call host_build
    mov ecx, eax
    jmp host_exit
.plain_out:
    mov ecx, 1
    mov rsi, [hblk+BLK_OUT]
    mov rdx, [hblk+BLK_OUTLEN]
    call host_write_all
    mov ecx, 2
    lea rsi, [herr]
    mov rdx, [hblk+BLK_ERRLEN]
    call host_write_all
    xor ecx, ecx
    cmp dword [hstatus], 0
    je host_exit
    mov ecx, 1
    jmp host_exit
.usage:
    mov ecx, 2
    lea rsi, [msg_usage]
    mov edx, msg_usage_len
    call host_write_all
    mov ecx, 1
    jmp host_exit
.badkind:
    mov ecx, 2
    lea rsi, [msg_badkind]
    mov edx, msg_badkind_len
    call host_write_all
    mov ecx, 1
    jmp host_exit
.openfail:
    mov ecx, 2
    lea rsi, [msg_openfail]
    mov edx, msg_openfail_len
    call host_write_all
    mov ecx, 1
    jmp host_exit

; host_load_inc : อ่านชื่อจาก "need-inc:NAME" ใน herr แล้วโหลด <โฟลเดอร์ของ aeloxisc.exe>\inc\NAME.inc (ไม่เจอ -> inc\NAME.inc ในโฟลเดอร์ปัจจุบัน)
;   ต่อท้าย incbuf เป็น [ความยาว 8 ไบต์][ไฟล์ zip] ; คืน eax = 0 สำเร็จ , 1 ไม่พบ (พิมพ์ข้อความแล้ว)
host_load_inc:
    push rbx
    push r12
    sub rsp, 72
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
    xor ecx, ecx                ; GetModuleFileNameA(NULL, incpath, 3000)
    lea rdx, [incpath]
    mov r8d, 3000
    call [GetModuleFileNameA]
    mov rcx, rax
    cmp rcx, 3000
    jae .cwd
.sl:
    test rcx, rcx
    jz .cwd
    cmp byte [incpath+rcx-1], '\'
    je .gotdir
    dec rcx
    jmp .sl
.gotdir:
    lea rdi, [incpath+rcx]
    call host_inc_name
    call host_open_inc
    cmp rax, -1
    jne .opened
.cwd:
    lea rdi, [incpath]
    call host_inc_name
    call host_open_inc
    cmp rax, -1
    je .notfound
.opened:
    mov rbx, rax
    mov r12, INC_MAX
    sub r12, [inc_used]
    sub r12, 16
    jbe .toobig
    mov rcx, rbx                ; ReadFile(h, incbuf+used+8, r12, &n, 0)
    lea rdx, [incbuf]
    add rdx, [inc_used]
    add rdx, 8
    mov r8d, r12d
    lea r9, [os_written]
    mov qword [rsp+32], 0
    call [ReadFile]
    mov eax, [os_written]
    lea rsi, [incbuf]
    mov rcx, [inc_used]
    mov [rsi+rcx], rax
    lea rax, [rcx+rax+8]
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
    add rsp, 72
    pop r12
    pop rbx
    ret
.toobig:
    mov ecx, 2
    lea rsi, [msg_incbig]
    mov edx, msg_incbig_len
    call host_write_all
    mov eax, 1
    add rsp, 72
    pop r12
    pop rbx
    ret
.badpk:
    mov ecx, 2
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
    mov ecx, 2
    call host_write_all
    mov ecx, 2
    lea rsi, [msg_badpk2]
    mov edx, msg_badpk2_len
    call host_write_all
    mov eax, 1
    add rsp, 72
    pop r12
    pop rbx
    ret
.notfound:
    mov ecx, 2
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
    mov ecx, 2
    call host_write_all
    mov ecx, 2
    lea rsi, [msg_nomod2]
    mov edx, msg_nomod2_len
    call host_write_all
    mov eax, 1
    add rsp, 72
    pop r12
    pop rbx
    ret

host_open_inc:                  ; เปิด incpath อ่านอย่างเดียว -> rax = handle / -1
    sub rsp, 72
    lea rcx, [incpath]
    mov edx, 0x80000000
    mov r8d, 1
    xor r9d, r9d
    mov dword [rsp+32], 3
    mov dword [rsp+40], 0
    mov qword [rsp+48], 0
    call [CreateFileA]
    add rsp, 72
    ret

host_inc_name:                  ; rdi = ปลายทาง : เขียน  inc\NAME.inc  แล้วปิดท้าย 0
    mov dword [rdi], 'inc\'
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

; host_load_src : "need-src:PATH" ใน herr -> อ่านไฟล์ (path สัมพันธ์กับโฟลเดอร์ของไฟล์หลัก ; ห้าม / หรือ \ นำหน้า, ห้าม ".." และ ":" )
;   ต่อท้าย filebuf เป็น [ความยาว path 8][path][ความยาวข้อมูล 8][ข้อมูล] ; eax = 0 สำเร็จ , 1 ผิดพลาด (พิมพ์ข้อความแล้ว)
host_load_src:
    push rbx
    push r12
    sub rsp, 72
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
    mov r12d, ecx
.dd_ok:
    xor ebx, ebx
    lea rsi, [herr+9]
    cmp byte [rsi], '/'                 ; path เต็ม : /... \... หรือ C:... ใช้ตรง ๆ
    je .sl_e
    cmp byte [rsi], '\'
    je .sl_e
    cmp byte [rsi+1], ':'
    je .sl_e
    mov rdi, [main_path]                        ; ebx = ความยาวโฟลเดอร์ของไฟล์หลัก (รวม \ หรือ /)
    xor edx, edx
.sl:
    cmp byte [rdi+rdx], 0
    je .sl_e
    cmp byte [rdi+rdx], '\'
    je .sl_s
    cmp byte [rdi+rdx], '/'
    jne .sl_n
.sl_s:
    lea ebx, [rdx+1]
.sl_n:
    inc edx
    jmp .sl
.sl_e:
    lea rdi, [srcpath]
    mov rsi, [main_path]
    mov ecx, ebx
    rep movsb
    lea rsi, [herr+9]
    mov ecx, r12d
    rep movsb
    mov byte [rdi], 0
    lea rcx, [srcpath]
    mov edx, 0x80000000
    mov r8d, 1
    xor r9d, r9d
    mov dword [rsp+32], 3
    mov dword [rsp+40], 0
    mov qword [rsp+48], 0
    call [CreateFileA]
    cmp rax, -1
    je .nofile
    mov rbx, rax
    mov rdi, [file_used]
    lea rax, [rdi+r12+24]
    cmp rax, FILE_MAX
    jae .big_close
    lea rcx, [filebuf]
    add rcx, rdi
    mov [rcx], r12
    lea rdi, [rcx+8]
    lea rsi, [herr+9]
    mov ecx, r12d
    rep movsb                           ; rdi = ตำแหน่งความยาวข้อมูล
    mov [src_lenpos], rdi
    mov r12, FILE_MAX
    lea rax, [filebuf]
    sub rax, rdi
    add r12, rax
    sub r12, 8
    jbe .big_close
    mov rcx, rbx                        ; ReadFile(h, data, r12, &n, 0)
    mov rdx, [src_lenpos]
    add rdx, 8
    mov r8d, r12d
    lea r9, [os_written]
    mov qword [rsp+32], 0
    call [ReadFile]
    mov rcx, rbx
    call [CloseHandle]
    mov eax, [os_written]
    mov rcx, [src_lenpos]
    mov [rcx], rax
    lea rax, [rcx+rax+8]
    lea rdx, [filebuf]
    sub rax, rdx
    mov [file_used], rax
    mov [hblk+BLK_FILESLEN], rax
    mov [hblk+BLK_FILES], rdx
    xor eax, eax
    jmp .out
.big_close:
    mov rcx, rbx
    call [CloseHandle]
    mov ecx, 2
    lea rsi, [msg_filebig]
    mov edx, msg_filebig_len
    call host_write_all
    mov eax, 1
    jmp .out
.nofile:
    mov ecx, 2
    lea rsi, [msg_nofile1]
    mov edx, msg_nofile1_len
    call host_write_all
    mov ecx, 2
    lea rsi, [herr+9]
    mov edx, r12d
    call host_write_all
    mov ecx, 2
    lea rsi, [msg_nofile2]
    mov edx, msg_nofile2_len
    call host_write_all
    mov eax, 1
    jmp .out
.bad:
    mov ecx, 2
    lea rsi, [msg_badload]
    mov edx, msg_badload_len
    call host_write_all
    mov eax, 1
.out:
    add rsp, 72
    pop r12
    pop rbx
    ret

; ---------------------------------------------------------------------------------------------
; -B : fasmg.exe อยู่ในตัว aeloxisc.exe (fasmg_blob) -> เขียนลง %TEMP% แล้วเรียกประกอบ  (ไม่ต้องมีไฟล์ fasmg.exe ข้างกัน)
; host_kind_lookup : rsi = ชื่อชนิด (bin exe elf ... ไม่สนตัวพิมพ์) -> eax = 0 พบ ; ตั้ง build_n build_a build_ext (ptr)
host_kind_lookup:
    push rbx
    push rdi
    lea rbx, [kind_table]
.rec:
    cmp byte [rbx], 0
    je .nf
    xor ecx, ecx
.cmp:
    movzx eax, byte [rsi+rcx]
    cmp al, 'A'
    jb .lc
    cmp al, 'Z'
    ja .lc
    or al, 32
.lc:
    cmp al, [rbx+rcx]
    jne .next
    test al, al
    jz .hit
    inc ecx
    jmp .cmp
.next:
    xor eax, eax
.skip:
    cmp byte [rbx], 0
    je .skip_e
    inc rbx
    jmp .skip
.skip_e:
    lea rbx, [rbx+1+2]                  ; ข้าม 0 ท้ายชื่อ + N + A
.sk2:
    cmp byte [rbx], 0
    je .sk2e
    inc rbx
    jmp .sk2
.sk2e:
    inc rbx
    jmp .rec
.hit:
    lea rbx, [rbx+rcx+1]
    movzx eax, byte [rbx]
    mov [build_n], eax
    movzx eax, byte [rbx+1]
    mov [build_a], eax
    lea rax, [rbx+2]
    mov [build_ext], rax
    xor eax, eax
    jmp .out
.nf:
    mov eax, 1
.out:
    pop rdi
    pop rbx
    ret

; host_cat : rdi = ปลายทาง , rsi = ข้อความ 0 -> rdi ชี้ที่ 0 ท้ายสุด (เขียน 0 ให้)
host_cat:
.l:
    mov al, [rsi]
    mov [rdi], al
    test al, al
    jz .e
    inc rsi
    inc rdi
    jmp .l
.e:
    ret

; host_itoa : eax = ตัวเลข -> เขียนทศนิยมที่ rdi (rdi ขยับ)
host_itoa:
    push rbx
    sub rsp, 16
    lea rbx, [rsp+16]
    mov ecx, 10
.d:
    xor edx, edx
    div ecx
    add dl, 48
    dec rbx
    mov [rbx], dl
    test eax, eax
    jnz .d
.c:
    lea rdx, [rsp+16]
    cmp rbx, rdx
    jae .e
    mov al, [rbx]
    mov [rdi], al
    inc rdi
    inc rbx
    jmp .c
.e:
    mov byte [rdi], 0
    add rsp, 16
    pop rbx
    ret

; host_put_file : rcx = path , rdx = data , r8 = length -> eax = 0 สำเร็จ , 1 ผิดพลาด   (สร้าง/เขียนทับไฟล์)
host_put_file:
    push rbx
    push r12
    push r13
    sub rsp, 64
    mov r12, rdx
    mov r13, r8
    mov edx, 0x40000000                 ; GENERIC_WRITE
    xor r8d, r8d
    xor r9d, r9d
    mov dword [rsp+32], 2               ; CREATE_ALWAYS
    mov dword [rsp+40], 0x80            ; FILE_ATTRIBUTE_NORMAL
    mov qword [rsp+48], 0
    call [CreateFileA]
    cmp rax, -1
    je .fail
    mov rbx, rax
.w:
    test r13, r13
    jz .done
    mov rcx, rbx
    mov rdx, r12
    mov r8d, 0x10000000                 ; ครั้งละไม่เกิน 256 MB
    cmp r13, r8
    jae @f
    mov r8d, r13d
@@:
    lea r9, [os_written]
    mov qword [rsp+32], 0
    call [WriteFile]
    test eax, eax
    jz .wfail
    mov eax, [os_written]
    test eax, eax
    jz .wfail
    add r12, rax
    sub r13, rax
    jmp .w
.done:
    mov rcx, rbx
    call [CloseHandle]
    xor eax, eax
    jmp .out
.wfail:
    mov rcx, rbx
    call [CloseHandle]
.fail:
    mov eax, 1
.out:
    add rsp, 64
    pop r13
    pop r12
    pop rbx
    ret

; host_build : แปลสำเร็จแล้ว (asm อยู่ใน BLK_OUT) -> เขียน asm + fasmg ลง %TEMP% , ตั้ง INCLUDE=<โฟลเดอร์ exe>\include , เรียก fasmg , ลบไฟล์ชั่วคราว
;   คืน eax = exit code (0 = สำเร็จ)
host_build:
    push rbx
    push r12
    push r13
    sub rsp, 96
    mov ecx, 260
    lea rdx, [tmpdir]
    call [GetTempPathA]
    test eax, eax
    jz .nodir
    cmp eax, 200
    ja .nodir
    call [GetCurrentProcessId]
    mov ebx, eax
    ; asmpath / exepath = <temp>aeloxis_<pid>.asm / .exe
    lea rdi, [asmpath]
    lea rsi, [tmpdir]
    call host_cat
    lea rsi, [str_prefix]
    call host_cat
    mov eax, ebx
    call host_itoa
    lea rsi, [str_dot_asm]
    call host_cat
    lea rdi, [fasmgpath]
    lea rsi, [tmpdir]
    call host_cat
    lea rsi, [str_prefix]
    call host_cat
    mov eax, ebx
    call host_itoa
    lea rsi, [str_dot_exe]
    call host_cat
    ; outpath = ไฟล์ต้นฉบับเปลี่ยนนามสกุล
    mov rsi, [argv_ptrs+16]
    lea rdi, [outpath]
    xor ecx, ecx
    xor edx, edx                        ; edx = ตำแหน่งจุดสุดท้ายหลัง / (0 = ไม่มี)
.op:
    mov al, [rsi+rcx]
    test al, al
    jz .op_e
    cmp al, '\'
    je .op_s
    cmp al, '/'
    jne .op_n
.op_s:
    xor edx, edx
    jmp .op_c
.op_n:
    cmp al, '.'
    jne .op_c
    mov edx, ecx
.op_c:
    inc ecx
    cmp ecx, 300
    jb .op
    jmp .nodir
.op_e:
    test edx, edx
    jnz @f
    mov edx, ecx
@@:
    xor ecx, ecx
.oc:
    cmp ecx, edx
    jae .oc_e
    mov al, [rsi+rcx]
    mov [rdi+rcx], al
    inc ecx
    jmp .oc
.oc_e:
    add rdi, rdx
    mov byte [rdi], '.'
    inc rdi
    mov rsi, [build_ext]
    call host_cat
    ; INCLUDE = <โฟลเดอร์ของ exe>\include
    xor ecx, ecx
    lea rdx, [incdir]
    mov r8d, 300
    call [GetModuleFileNameA]
    mov rcx, rax
    cmp rcx, 300
    jae .nodir
.sl:
    test rcx, rcx
    jz .sl_e
    cmp byte [incdir+rcx-1], '\'
    je .sl_e
    cmp byte [incdir+rcx-1], '/'
    je .sl_e
    dec rcx
    jmp .sl
.sl_e:
    lea rdi, [incdir+rcx]
    lea rsi, [str_include]
    call host_cat
    lea rcx, [str_include_name]
    lea rdx, [incdir]
    call [SetEnvironmentVariableA]
    ; เขียน asm และ fasmg
    lea rcx, [asmpath]
    mov rdx, [hblk+BLK_OUT]
    mov r8, [hblk+BLK_OUTLEN]
    call host_put_file
    test eax, eax
    jnz .wfail
    lea rcx, [fasmgpath]
    lea rdx, [fasmg_blob]
    mov r8d, fasmg_blob_len
    call host_put_file
    test eax, eax
    jnz .wfail
    ; command line
    lea rdi, [cmdbuf]
    mov byte [rdi], '"'
    inc rdi
    lea rsi, [fasmgpath]
    call host_cat
    lea rsi, [str_cmd1]
    call host_cat
    mov eax, [build_n]
    call host_itoa
    lea rsi, [str_cmd2]
    call host_cat
    mov eax, [build_a]
    call host_itoa
    lea rsi, [str_cmd3]
    call host_cat
    lea rsi, [asmpath]
    call host_cat
    lea rsi, [str_cmd4]
    call host_cat
    lea rsi, [outpath]
    call host_cat
    mov byte [rdi], '"'
    mov byte [rdi+1], 0
    ; STARTUPINFOA (104 ไบต์) ใช้ std handle เดียวกับเรา
    lea rdi, [startinfo]
    mov ecx, 104
    xor eax, eax
    rep stosb
    mov dword [startinfo], 104
    mov dword [startinfo+60], 0x100     ; STARTF_USESTDHANDLES
    mov ecx, -10
    call [GetStdHandle]
    mov qword [startinfo+80], rax
    mov ecx, -11
    call [GetStdHandle]
    mov qword [startinfo+88], rax
    mov ecx, -12
    call [GetStdHandle]
    mov qword [startinfo+96], rax
    lea rcx, [fasmgpath]
    lea rdx, [cmdbuf]
    xor r8d, r8d
    xor r9d, r9d
    mov dword [rsp+32], 1               ; bInheritHandles
    mov dword [rsp+40], 0
    mov qword [rsp+48], 0
    mov qword [rsp+56], 0
    lea rax, [startinfo]
    mov [rsp+64], rax
    lea rax, [procinfo]
    mov [rsp+72], rax
    call [CreateProcessA]
    test eax, eax
    jz .nostart
    mov rcx, qword [procinfo]
    mov edx, -1                         ; INFINITE
    call [WaitForSingleObject]
    mov rcx, qword [procinfo]
    lea rdx, [exitcode]
    call [GetExitCodeProcess]
    mov rcx, qword [procinfo]
    call [CloseHandle]
    mov rcx, qword [procinfo+8]
    call [CloseHandle]
    jmp .cleanup
.nostart:
    mov dword [exitcode], 1
    mov ecx, 2
    lea rsi, [msg_nofasmg]
    mov edx, msg_nofasmg_len
    call host_write_all
    jmp .cleanup
.wfail:
    mov dword [exitcode], 1
    mov ecx, 2
    lea rsi, [msg_tmpwrite]
    mov edx, msg_tmpwrite_len
    call host_write_all
.cleanup:
    lea rcx, [asmpath]
    call [DeleteFileA]
    lea rcx, [fasmgpath]
    call [DeleteFileA]
    cmp dword [exitcode], 0
    jne .ret
    mov ecx, 1
    lea rsi, [msg_built]
    mov edx, msg_built_len
    call host_write_all
    lea rsi, [outpath]
    xor edx, edx
@@:
    cmp byte [rsi+rdx], 0
    je @f
    inc edx
    jmp @b
@@:
    mov ecx, 1
    call host_write_all
    mov ecx, 1
    lea rsi, [str_nl_only]
    mov edx, 1
    call host_write_all
.ret:
    mov eax, [exitcode]
    add rsp, 96
    pop r13
    pop r12
    pop rbx
    ret
.nodir:
    mov ecx, 2
    lea rsi, [msg_tmpwrite]
    mov edx, msg_tmpwrite_len
    call host_write_all
    mov eax, 1
    add rsp, 96
    pop r13
    pop r12
    pop rbx
    ret
