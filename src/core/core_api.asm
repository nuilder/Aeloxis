; core_api - ทางเข้า/ออกเดียวของ core  (ไม่มี OS: ไม่มี syscall, ไม่มี Win32, ไม่ขอหน่วยความจำจากใคร)
;
;   aeloxis_compile(block*)  -> eax = status        (SysV: block ใน rdi)
;   aeloxis_compile_ms(block*) -> eax = status      (Win64: block ใน rcx)   ทั้งสองทำงานเหมือนกัน
;
;   host เตรียม block (ดูค่า BLK_* ใน aeloxis.inc): ซอร์สในหน่วยความจำ + บัฟเฟอร์ OUT/ERR ที่ host จัดให้เอง
;   core อ่านซอร์ส -> เขียนข้อความ fasm2 ลง OUT -> ข้อความ error ลง ERR -> คืน status
;   ทุกการเขียนตรวจขอบเขตบัฟเฟอร์ ; เรียกซ้ำได้ (ทุกครั้งรีเซ็ตสถานะทั้งหมด) ; ไม่ใช่ thread-safe (สถานะเป็น global)
;   register: รักษา rbx rbp r12-r15 (+ rdi rsi สำหรับ _ms) ; ไม่ใช้ SSE จึงไม่แตะ xmm
;   code นี้ไม่มี absolute address ที่ต้อง relocate ยกเว้นตัวชี้ใน data (ลิงก์เข้า exe/dll ได้ทั้ง ELF และ COFF)

aeloxis_compile_ms:
    push rdi
    push rsi
    mov rdi, rcx
    call aeloxis_compile
    pop rsi
    pop rdi
    ret

aeloxis_compile:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    mov [core_blk], rbx
    mov [core_sp], rsp
    call core_reset
    mov rcx, [rbx+BLK_SRCLEN]
    cmp rcx, SRC_MAX - 1
    ja .too_big
    mov rsi, [rbx+BLK_SRC]
    lea rdi, [src_copy]
    rep movsb
    mov byte [rdi], 0                   ; ปิดท้ายซอร์สด้วย 0 เอง (host ไม่ต้องทำ)
    mov rax, [rbx+BLK_SRCLEN]
    mov [ld_len], rax
    call src_expand
    mov eax, [rbx+BLK_MODE]
    mov [cg_mode], eax
    lea rdi, [src_copy]
    call core_run
    xor edi, edi
    jmp core_finish
.too_big:
    lea rsi, [e_core_srcbig]
    call core_err_z
    mov edi, 2
    jmp core_abort

; core_abort(edi = status) : ทิ้งการทำงานทั้งหมดแล้วกลับไปหา host (แทน exit ของ OS)
core_abort:
    mov rsp, [core_sp]
core_finish:
    call xl_flush
    test edi, edi
    jnz .nopeep
    push rdi
    call ir_peep
    call ir_exam
    cmp dword [cg_mode], 2
    jne .nx
    call xl_expand_all                  ; -X : the IR text is now final -> expand the macros ourselves
.nx:
    pop rdi
.nopeep:
    mov rbx, [core_blk]
    mov eax, edi
    mov [rbx+BLK_STATUS], rax
    mov rcx, [core_out_len]
    mov [rbx+BLK_OUTLEN], rcx
    mov rcx, [core_err_len]
    mov [rbx+BLK_ERRLEN], rcx
    cmp qword [rbx+BLK_ERRCAP], 0
    je .noerr
    mov rdx, [rbx+BLK_ERR]
    mov byte [rdx+rcx], 0               ; ข้อความ error ปิดท้ายด้วย 0
.noerr:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

; core_write(rdi=fd, rsi=ptr, rdx=len) : fd 2 -> ERR, อย่างอื่น -> OUT  (รักษา register ทุกตัวยกเว้น rax rcx r11)
core_write:
    push rsi
    push rdi
    push rdx
    push r8
    mov r8, [core_blk]
    cmp edi, 2
    je .err
.direct:
    mov rax, [core_out_len]
    add rax, rdx
    jc .full
    cmp rax, [r8+BLK_OUTCAP]
    ja .full
    mov rdi, [r8+BLK_OUT]
    add rdi, [core_out_len]
    mov rcx, rdx
    rep movsb
    mov [core_out_len], rax
    jmp .ret
.err:
    mov rax, [r8+BLK_ERRCAP]
    test rax, rax
    jz .ret
    dec rax                             ; เหลือที่ให้ 0 ปิดท้าย
    mov rcx, [core_err_len]
    sub rax, rcx                        ; ที่ว่างที่เหลือ
    jbe .ret
    cmp rdx, rax
    jbe .e_ok
    mov rdx, rax                        ; ข้อความยาวเกิน -> ตัดทิ้ง ไม่ทะลุ
.e_ok:
    mov rdi, [r8+BLK_ERR]
    add rdi, rcx
    mov rcx, rdx
    rep movsb
    add [core_err_len], rdx
.ret:
    pop r8
    pop rdx
    pop rdi
    pop rsi
    ret
.full:
    cmp dword [xl_expanding], 0
    je .full_abort
    mov dword [xl_over], 1              ; -X expansion at the end did not fit: the caller keeps the plain IR
    jmp .ret
.full_abort:
    lea rsi, [e_core_outfull]
    call core_err_z
    mov edi, 2
    jmp core_abort

; core_err_z(rsi = z-string) : ต่อท้ายข้อความ error
core_err_z:
    mov rdx, rsi
.l:
    cmp byte [rdx], 0
    je .e
    inc rdx
    jmp .l
.e:
    sub rdx, rsi
    mov edi, 2
    jmp core_write

; core_reset : ล้างสถานะทั้งหมดก่อนแปลทุกครั้ง (เรียกซ้ำได้)
core_reset:
    ; node ที่ใช้ไปในรอบก่อน (node ใหม่ต้องเริ่มจากศูนย์)
    lea rdi, [node_arena]
    mov rcx, [node_arena_next]
    sub rcx, rdi
    xor eax, eax
    rep stosb
    lea rax, [node_arena]
    mov [node_arena_next], rax
    lea rdi, [cg_seen]
    mov ecx, CGS_MAX * 4
    xor eax, eax
    rep stosq
    lea rdi, [cg_funcs]
    mov ecx, FUNCS_MAX
    rep stosq
    lea rdi, [core_state_begin]
    mov ecx, core_state_end - core_state_begin
    rep stosb
    mov dword [token_count], 0
    mov dword [tok_index], 0
    mov qword [ast_root], 0
    mov dword [dbg_on], 0
    mov dword [pending_type], 0
    mov qword [extra_head], 0
    mov qword [parse_hint], 0
    mov dword [ls_nn], 0
    mov qword [grp_pend_head], 0
    mov qword [grp_pend_tail], 0
    mov dword [en_n], 0
    mov qword [extra_tail], 0
    mov dword [cg_use_os], 0
    mov dword [cg_os_only], 0
    mov dword [cg_use_cpu], 0
    mov dword [cg_use_par], 0
    mov dword [cg_par_prog], 0
    mov dword [cg_par_depth], 0
    mov dword [cg_col_priv], 0
    mov dword [cg_slot_raw], 0
    mov dword [cg_use_hw], 0
    mov dword [cg_use_time], 0
    mov dword [cg_noopt], 0
    mov dword [cg_noexam], 0
    mov dword [cg_exam_rep], 0
    mov dword [cg_np_off], 1
    mov dword [cg_use_protect], 0
    mov dword [cg_use_thread], 0
    mov dword [cg_prot_depth], 0
    mov dword [cg_checked], 0
    mov dword [cg_use_mem], 0
    mov dword [cg_use_str], 0
    mov dword [cg_use_fp], 0
    mov dword [cg_use_cpuh], 0
    mov dword [cg_use_lib], 0
    mov dword [cg_sv_n], 0
    mov dword [cg_has_func], 0
    mov dword [cg_arg_idx], 0
    mov dword [cg_lbl], 0
    mov dword [cg_loop_depth], 0
    mov dword [cg_pr_active], 0
    mov dword [cg_pr_used], 0
    mov dword [cg_pr_bad], 0
    mov dword [cg_pc_n], 0
    lea rdi, [cg_pr_sym]
    xor eax, eax
    mov ecx, 8
    rep stosq
    lea rdi, [cg_pr_dirty]
    mov ecx, 8
    rep stosd
    mov dword [cg_ul_n], 0
    mov dword [cg_ul_scope], 0
    mov dword [cg_ul_next], 0
    mov dword [cg_in_func], 0
    mov dword [cg_seen_n], 0
    mov dword [cg_func_n], 0
    mov dword [cg_scope], 0
    mov dword [cg_cur_line], 0
    mov qword [cg_err_msg], 0
    mov qword [cg_err_name], 0
    mov dword [cg_err_nlen], 0
    ret

; core_too_deep : ซ้อนลึกเกินงบ stack -> แจ้ง error แล้วกลับไปหา host (ไม่ล้ม)
core_too_deep:
    mov eax, [token_count]
    cmp [tok_index], eax
    jae .noline
    call cur_line
    mov [cg_cur_line], eax
.noline:
    lea rsi, [e_core_deep]
    xor r8d, r8d
    xor r9d, r9d
    jmp cg_fail
