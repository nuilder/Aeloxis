; codegen - CODE ----
; หมายเหตุ semantic: send(...) เป็นคำสั่งแบบ "ไม่รอ" - ปล่อยโค้ดต่อเนื่องเลย
; ไม่มีการหยุด/รอ/ออกจาก loop ในตัวมันเอง (การส่งงานข้ามไฟล์/คอร์ มาทีหลัง)

macro emit s&
    call emit_inl
    db s, 0
end macro

; พิมพ์ string ที่ตามหลัง call (zero-terminated) แล้วข้ามไป (ทับ rax rcx rdx rsi rdi r11)
emit_inl:
    mov rsi, [rsp]
    call print_str
    mov rsi, [rsp]
.s:
    cmp byte [rsi], 0
    je .e
    inc rsi
    jmp .s
.e:
    inc rsi
    mov [rsp], rsi
    ret


; ---------------------------------------------------------------
; cg_str_bytes(rsi = ข้อความดิบ, edx = ความยาว) : ปล่อยรายการ operand ของ db  เช่น  "abc",10,"d"
;   ตีความ escape: \n \t \r \0 \" \\ \'  ; ตัวควบคุม/  "  /ไบต์ ≥ 127 ปล่อยเป็นตัวเลข ; ข้อความว่าง -> ""
; ---------------------------------------------------------------
cg_str_bytes:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rsi
    mov r12d, edx
    xor r13d, r13d                ; อยู่ในเครื่องหมายคำพูดหรือไม่
    xor r14d, r14d                ; ปล่อยอะไรไปแล้วหรือยัง
.l:
    test r12d, r12d
    jz .end
    movzx eax, byte [rbx]
    inc rbx
    dec r12d
    cmp eax, '\'
    jne .have
    test r12d, r12d
    jz .have
    movzx ecx, byte [rbx]
    cmp ecx, 'n'
    jne .e1
    mov eax, 10
    jmp .eat
.e1:
    cmp ecx, 't'
    jne .e2
    mov eax, 9
    jmp .eat
.e2:
    cmp ecx, 'r'
    jne .e3
    mov eax, 13
    jmp .eat
.e3:
    cmp ecx, '0'
    jne .e4
    xor eax, eax
    jmp .eat
.e4:
    cmp ecx, '"'
    jne .e5
    mov eax, 34
    jmp .eat
.e5:
    cmp ecx, '\'
    jne .e6
    mov eax, 92
    jmp .eat
.e6:
    cmp ecx, 39
    jne .have                     ; \ ตามด้วยตัวอื่น = เครื่องหมาย \ ธรรมดา
    mov eax, 39
.eat:
    inc rbx
    dec r12d
.have:
    cmp eax, 32
    jb .num
    cmp eax, 126
    ja .num
    cmp eax, '"'
    je .num
    mov [cg_tmpb], al
    test r13d, r13d
    jnz .put
    push rax
    test r14d, r14d
    jz .q1
    emit ','
.q1:
    emit '"'
    pop rax
    mov r13d, 1
.put:
    lea rsi, [cg_tmpb]
    mov edx, 1
    call print_slice
    mov r14d, 1
    jmp .l
.num:
    push rax
    test r13d, r13d
    jz .n1
    emit '"'
    xor r13d, r13d
.n1:
    test r14d, r14d
    jz .n2
    emit ','
.n2:
    pop rax
    call print_num
    mov r14d, 1
    jmp .l
.end:
    test r13d, r13d
    jz .e_q
    emit '"'
.e_q:
    test r14d, r14d
    jnz .done
    emit '""'
.done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; cg_has_dot(rdi=node NUM) -> eax=1 ถ้ามี '.'
cg_has_dot:
    mov rsi, [rdi+8]
    mov ecx, [rdi+16]
    cmp ecx, 2
    jb .l
    cmp byte [rsi], '0'            ; 0x.. เป็นเลขฐาน 16 : ไม่ใช่ทศนิยม (มี e ได้)
    jne .l
    movzx eax, byte [rsi+1]
    or al, 20h
    cmp al, 'x'
    je .no
.l:
    test ecx, ecx
    jz .no
    cmp byte [rsi], '.'
    je .yes
    cmp byte [rsi], 'e'
    je .yes
    cmp byte [rsi], 'E'
    je .yes
    inc rsi
    dec ecx
    jmp .l
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret


; ---------------------------------------------------------------
; label ids / helpers
; ---------------------------------------------------------------
cg_new_label:                    ; -> eax = id ใหม่
    mov eax, [cg_lbl]
    inc dword [cg_lbl]
    ret

; cg_pl(eax = id) : พิมพ์ "L<id>"
cg_pl:
    push rax
    emit 'L'
    pop rax
    call print_num
    ret

; cg_pp(eax = id) : พิมพ์ "P<id>"   (pool: float / string)
cg_pp:
    push rax
    emit 'P'
    pop rax
    call print_num
    ret

; slice_eq(rsi,ecx , rdi,edx) -> eax=1 ถ้าเท่ากัน
slice_eq:
    cmp ecx, edx
    jne .no
    test ecx, ecx
    jz .yes
    push rsi
    push rdi
    repe cmpsb
    pop rdi
    pop rsi
    jne .no
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; ---------------------------------------------------------------
; ตารางตัวแปร (32 ไบต์/ช่อง) cg_seen
;   +0 name ptr  +8 len(dd)  +12 flags(dd: 1=const 4=scr)  +16 scope(dd)  +20 dup(dd)
;   +24 state(dd: 0=ปกติ 1=ถือค่า nldel 2=ถูก purge แล้ว)  +28 bits(dd: 1=มองเห็น 2=ประกาศแล้ว)
; slot label: dup=0 -> v_<name> ; dup>0 -> w<dup>_<name>  (scr ที่ชื่อซ้ำกับตัวที่มีอยู่)
; ---------------------------------------------------------------

; cg_sym_ptr(eax=index) -> rax = ช่องในตาราง   (ทับ rcx)
cg_sym_ptr:
    shl eax, 5
    lea rcx, [cg_seen]
    add rax, rcx
    ret

; cg_fail(rsi=ข้อความ, r8=ชื่อตัวแปร หรือ 0, r9d=ความยาวชื่อ) - พิมพ์ error ลง stderr แล้วออกด้วย code 1
cg_fail:
    mov [cg_err_msg], rsi
    mov [cg_err_name], r8
    mov [cg_err_nlen], r9d
    lea rsi, [msg_cg_err]
    call cg_err_z
    mov eax, [cg_cur_line]
    call ld_map
    call itoa_into_buf
    mov rdi, 2
    call core_write
    call ld_err_file
    lea rsi, [msg_cg_sep]
    call cg_err_z
    mov rsi, [cg_err_name]
    test rsi, rsi
    jz .noname
    lea rsi, [msg_cg_q2]
    call cg_err_z
    mov rsi, [cg_err_name]
    mov edx, [cg_err_nlen]
    mov rdi, 2
    call core_write
    lea rsi, [msg_cg_q]
    call cg_err_z
.noname:
    mov rsi, [cg_err_msg]
    call cg_err_z
    lea rsi, [msg_cg_nl]
    call cg_err_z
    mov edi, 1
    call core_abort

; cg_limit_fail(rsi=ข้อความ, eax=บรรทัด) : ขีดจำกัดของตัวแปล เต็ม -> แจ้งแล้วออก (ไม่เขียนทะลุบัฟเฟอร์)
cg_limit_fail:
    mov [cg_cur_line], eax
    xor r8d, r8d
    xor r9d, r9d
    jmp cg_fail

cg_err_z:                          ; rsi = z-string -> stderr
    mov rdx, rsi
.l:
    cmp byte [rdx], 0
    je .e
    inc rdx
    jmp .l
.e:
    sub rdx, rsi
    mov rdi, 2
    call core_write
    ret

; cg_declare_ex(rsi=name, edx=len, r8d=flags, r9d=bits ที่ตั้งเพิ่ม (0 หรือ 2=ประกาศแล้ว))
; ใช้ตอน collect: เพิ่มตัวแปร global ถ้ายังไม่มี
cg_declare_ex:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rsi
    mov r13d, edx
    mov r14d, r8d
    mov r15d, r9d
    xor ebx, ebx
.l:
    cmp ebx, [cg_seen_n]
    jae .add
    mov eax, ebx
    call cg_sym_ptr
    test dword [rax+12], 4
    jnz .nx
    mov rdi, [rax]
    mov edx, [rax+8]
    mov rsi, r12
    mov ecx, r13d
    call slice_eq
    test eax, eax
    jnz .found
.nx:
    inc ebx
    jmp .l
.found:
    cmp dword [cg_par_prog], 0
    je .done
    mov eax, ebx
    call cg_sym_ptr
    mov ecx, [rax+28]
    shr ecx, 4
    and ecx, 1
    xor edx, edx
    cmp dword [cg_col_priv], 0
    setne dl
    cmp ecx, edx
    je .done
    lea rsi, [e_par_shared]
    mov r8, r12
    mov r9d, r13d
    call cg_fail
.add:
    cmp ebx, CGS_MAX
    jb .ok
    lea rsi, [e_toomany]
    xor r8d, r8d
    xor r9d, r9d
    call cg_fail
.ok:
    mov eax, ebx
    call cg_sym_ptr
    mov [rax], r12
    mov [rax+8], r13d
    mov [rax+12], r14d
    mov dword [rax+16], 0
    mov dword [rax+20], 0
    mov dword [rax+24], 0
    mov ecx, r15d
    or ecx, 1
    cmp dword [cg_col_priv], 0
    je .gshared
    or ecx, 16
.gshared:
    mov [rax+28], ecx
    inc dword [cg_seen_n]
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; cg_declare(rsi=name, edx=len) : ตัวแปรโดยปริยาย (พารามิเตอร์ / ตัวนับ for / เป้าหมาย send) = ประกาศแล้ว
cg_declare:
    xor r8d, r8d
    mov r9d, 2
    jmp cg_declare_ex

; cg_find_global(rsi=name, edx=len) -> rax = ช่อง global (ไม่ใช่ scr) หรือ 0
cg_find_global:
    push rbx
    push r12
    push r13
    mov r12, rsi
    mov r13d, edx
    xor ebx, ebx
.l:
    cmp ebx, [cg_seen_n]
    jae .none
    mov eax, ebx
    call cg_sym_ptr
    test dword [rax+12], 4
    jnz .nx
    mov rdi, [rax]
    mov edx, [rax+8]
    mov rsi, r12
    mov ecx, r13d
    call slice_eq
    test eax, eax
    jz .nx
    mov eax, ebx
    call cg_sym_ptr
    jmp .out
.nx:
    inc ebx
    jmp .l
.none:
    xor eax, eax
.out:
    pop r13
    pop r12
    pop rbx
    ret

; cg_lookup(rsi=name, edx=len) -> rax = ตัวแปรที่มองเห็นอยู่ (ตัวในสุดก่อน) หรือ 0
cg_lookup:
    push rbx
    push r12
    push r13
    mov r12, rsi
    mov r13d, edx
    mov ebx, [cg_seen_n]
.l:
    test ebx, ebx
    jz .none
    dec ebx
    mov eax, ebx
    call cg_sym_ptr
    test dword [rax+28], 1
    jz .l
    mov rdi, [rax]
    mov edx, [rax+8]
    mov rsi, r12
    mov ecx, r13d
    call slice_eq
    test eax, eax
    jz .l
    mov eax, ebx
    call cg_sym_ptr
    jmp .out
.none:
    xor eax, eax
.out:
    pop r13
    pop r12
    pop rbx
    ret

; cg_pslot(rdi = ช่องตัวแปร) : พิมพ์ชื่อ label ของ slot
cg_pslot:
    push rbx
    mov rbx, rdi
    test dword [rbx+28], 16       ; ตัวแปรของ core นี้เอง (ใน do.all / ในฟังก์ชันของโปรแกรมที่ใช้ do.all) : แต่ละ core มีสำเนาของตัวเอง
    jz .nopriv
    cmp dword [cg_slot_raw], 0
    jne .nopriv
    emit 'rbp+'
.nopriv:
    mov eax, [rbx+20]
    test eax, eax
    jnz .dup
    emit 'v_'
    jmp .nm
.dup:
    push rax
    emit 'w'
    pop rax
    call print_num
    emit '_'
.nm:
    mov rsi, [rbx]
    mov edx, [rbx+8]
.mg:
    test edx, edx
    jz .mg_done
    cmp byte [rsi], '.'              ; group.field -> group__field (ชื่อ label ใช้จุดไม่ได้)
    jne .mg_c
    push rsi
    push rdx
    emit '__'
    pop rdx
    pop rsi
    jmp .mg_n
.mg_c:
    push rsi
    push rdx
    mov edx, 1
    call print_slice
    pop rdx
    pop rsi
.mg_n:
    inc rsi
    dec edx
    jmp .mg
.mg_done:
    pop rbx
    ret

; cg_ref(rsi=name, edx=len, ecx=mode) -> พิมพ์ slot label (พร้อมตรวจกติกา)
;   mode 0 = อ่าน   : ต้องมีอยู่ และต้องไม่ถูก purge
;   mode 1 = เขียน  : เหมือนอ่าน + ห้ามเป็น const ; ถ้าถือ nldel อยู่ จะกลับมาเป็นปกติ
;   mode 2 = ภายใน (พารามิเตอร์ ฯลฯ) : หา global ตรง ๆ ไม่ตรวจ
cg_ref:
    push rbx
    push r12
    push r13
    push r14
    mov r12, rsi
    mov r13d, edx
    mov r14d, ecx
    cmp r14d, 2
    jne .norm
    call cg_find_global
    jmp .got
.norm:
    call cg_lookup
.got:
    mov rbx, rax
    test rbx, rbx
    jnz .have
    lea rsi, [e_undecl]
    mov r8, r12
    mov r9d, r13d
    call cg_fail
.have:
    cmp r14d, 2
    je .print
    cmp dword [rbx+24], 2
    jne .notpurged
    lea rsi, [e_purged]
    mov r8, r12
    mov r9d, r13d
    call cg_fail
.notpurged:
    cmp r14d, 1
    jne .print
    test dword [rbx+12], 1
    jz .writable
    lea rsi, [e_const]
    mov r8, r12
    mov r9d, r13d
    call cg_fail
.writable:
    mov dword [rbx+24], 0
.print:
    mov rdi, rbx
    call cg_pslot
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; cg_scr_add(rsi=name, edx=len, r8d=flags) -> rax = ช่อง   (ประกาศ scr ที่จุดนี้ ณ scope ปัจจุบัน)
cg_scr_add:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rsi
    mov r13d, edx
    mov r14d, r8d
    xor r15d, r15d              ; จำนวนตัวแปรชื่อเดียวกันที่มีอยู่แล้ว (ไว้ทำ dup index)
    xor ebx, ebx
.l:
    cmp ebx, [cg_seen_n]
    jae .new
    mov eax, ebx
    call cg_sym_ptr
    mov rdi, [rax]
    mov edx, [rax+8]
    mov rsi, r12
    mov ecx, r13d
    call slice_eq
    test eax, eax
    jz .nx
    inc r15d
    mov eax, ebx
    call cg_sym_ptr
    ; ชื่อซ้ำใน scope เดียวกันและยังมองเห็นอยู่ -> ประกาศใหม่ได้เฉพาะตอนที่ไม่ใช่สถานะปกติ
    test dword [rax+28], 1
    jz .nx
    test dword [rax+12], 4
    jz .nx
    mov ecx, [cg_scope]
    cmp [rax+16], ecx
    jne .nx
    cmp dword [rax+24], 0
    jne .revive
    lea rsi, [e_already]
    mov r8, r12
    mov r9d, r13d
    call cg_fail
.revive:
    mov dword [rax+24], 0
    mov [rax+12], r14d
    jmp .out
.nx:
    inc ebx
    jmp .l
.new:
    cmp ebx, CGS_MAX
    jb .ok
    lea rsi, [e_toomany]
    xor r8d, r8d
    xor r9d, r9d
    call cg_fail
.ok:
    mov eax, ebx
    call cg_sym_ptr
    mov [rax], r12
    mov [rax+8], r13d
    or r14d, 4
    mov [rax+12], r14d
    mov ecx, [cg_scope]
    mov [rax+16], ecx
    mov [rax+20], r15d
    mov dword [rax+24], 0
    mov dword [rax+28], 3
    cmp dword [cg_par_depth], 0
    jne .priv
    cmp dword [cg_par_prog], 0
    je .nopriv
    cmp dword [cg_in_func], 0
    je .nopriv
.priv:
    or dword [rax+28], 16
.nopriv:
    inc dword [cg_seen_n]
.out:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; cg_scope_leave : ตัวแปร scr ของ scope นี้ "หายไปเอง" (มองไม่เห็นอีก)
cg_scope_leave:
    push rbx
    xor ebx, ebx
.l:
    cmp ebx, [cg_seen_n]
    jae .d
    mov eax, ebx
    call cg_sym_ptr
    test dword [rax+12], 4
    jz .nx
    mov ecx, [cg_scope]
    cmp [rax+16], ecx
    jne .nx
    and dword [rax+28], 0xFFFFFFFE
.nx:
    inc ebx
    jmp .l
.d:
    dec dword [cg_scope]
    pop rbx
    ret

; cg_purge(rdi = PURGE node) : ลบการประกาศของตัวแปรที่ถือ nldel
;   ไม่มีชื่อ -> ทุกตัวที่ "มองเห็นอยู่" และถือ nldel ; มีชื่อ -> เฉพาะตัวนั้น (ถ้าไม่ได้ถือ nldel = error)
cg_purge:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, [rbx+24]
    test r12, r12
    jnz .named
    xor ebx, ebx
.all:
    cmp ebx, [cg_seen_n]
    jae .done
    mov eax, ebx
    call cg_sym_ptr
    test dword [rax+28], 1
    jz .anx
    cmp dword [rax+24], 1
    jne .anx
    mov dword [rax+24], 2
    mov r13, rax
    emit '  ; purged '
    mov rdi, r13
    call cg_pslot
    call print_nl
.anx:
    inc ebx
    jmp .all
.named:
    mov rsi, [r12+8]
    mov edx, [r12+16]
    call cg_lookup
    test rax, rax
    jnz .found
    lea rsi, [e_undecl]
    mov r8, [r12+8]
    mov r9d, [r12+16]
    call cg_fail
.found:
    cmp dword [rax+24], 1
    je .okp
    lea rsi, [e_notnldel]
    mov r8, [r12+8]
    mov r9d, [r12+16]
    call cg_fail
.okp:
    mov dword [rax+24], 2
    mov r13, rax
    emit '  ; purged '
    mov rdi, r13
    call cg_pslot
    call print_nl
    mov r12, [r12+56]
    test r12, r12
    jnz .named
.done:
    pop r13
    pop r12
    pop rbx
    ret

; cg_find_func(rsi=name ptr, ecx=len) -> rax = FUNCDECL node หรือ 0
cg_find_func:
    push rbx
    push r12
    push r13
    mov r12, rsi
    mov r13d, ecx
    xor ebx, ebx
.l:
    cmp ebx, [cg_func_n]
    jae .no
    lea rax, [cg_funcs]
    mov rax, [rax+rbx*8]
    push rax
    mov rsi, r12
    mov ecx, r13d
    mov rdi, [rax+8]
    mov edx, [rax+16]
    call slice_eq
    pop rcx
    test eax, eax
    jnz .yes
    inc ebx
    jmp .l
.yes:
    mov rax, rcx
    jmp .out
.no:
    xor eax, eax
.out:
    pop r13
    pop r12
    pop rbx
    ret

; ---------------------------------------------------------------
; float : ค่าเป็นทศนิยม (double 64 บิตใน rax) ถ้า  เลขมีจุด / ตัวแปรที่ถูกกำหนดเป็น float / + - * / ที่มีข้างใดเป็น float / -float
;   ตัวแปรเป็น float ถ้าประกาศ float หรือเคยถูกกำหนดค่าเป็น float (ธง 4 ใน cg_sv_tab) ; int ที่ถูกเก็บลงตัวแปร float แปลงให้เอง
; ---------------------------------------------------------------
; list that holds floats (flag 16 on the list name): l[i] reads a float, l[i] = v turns an int into a float
cg_list_isf:                      ; rdi = CALL -> eax = 1 when it is list_get(l, i) and l holds floats
    push rdi
    mov rsi, [rdi+8]
    mov ecx, [rdi+16]
    lea rdx, [bin_list_get]
    call str_eq_slice
    pop rdi
    test eax, eax
    jz .no
    mov rax, [rdi+24]
    test rax, rax
    jz .no
    cmp dword [rax], N_IDENT
    jne .no
    mov rsi, [rax+8]
    mov edx, [rax+16]
    call cg_sv_get
    shr eax, 4
    and eax, 1
    ret
.no:
    xor eax, eax
    ret

cg_is_lput:                       ; rdi = CALL -> eax = 1 when list_put / list_set / list_push
    push rbx
    mov rbx, rdi
    lea rdx, [bin_list_put]
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    call str_eq_slice
    test eax, eax
    jnz .y
    lea rdx, [bin_list_set]
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    call str_eq_slice
    test eax, eax
    jnz .y
    lea rdx, [bin_list_push]
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    call str_eq_slice
.y:
    pop rbx
    ret

; cg_lconv(rbx = CALL, rdi = argument just evaluated into rax) : the value stored into a float list becomes a float
cg_lconv:
    push rdi
    push rbx
    mov rdi, rbx
    call cg_is_lput
    pop rbx
    pop rdi
    test eax, eax
    jz .r
    cmp qword [rdi+56], 0         ; only the last argument (the value)
    jne .r
    cmp rdi, [rbx+24]
    je .r
    mov rax, [rbx+24]
    cmp dword [rax], N_IDENT
    jne .r
    push rdi
    mov rsi, [rax+8]
    mov edx, [rax+16]
    call cg_sv_get
    pop rdi
    test eax, 16
    jz .r
    jmp cg_toflt
.r:
    ret

cg_isf:                           ; rdi = นิพจน์ -> eax = 1 ถ้าเป็น float
    test rdi, rdi
    jz .no
    cmp dword [cg_float_off], 0
    jne .no
    mov eax, [rdi]
    cmp eax, N_NUM
    je .num
    cmp eax, N_IDENT
    je .ident
    cmp eax, N_BINOP
    je .bin
    cmp eax, N_UNARY
    je .un
    cmp eax, N_CALL
    je .call
.no:
    xor eax, eax
    ret
.call:                            ; คำสั่งของ in:math ชื่อ f_... คืนค่า float (ยกเว้น f_lt f_le f_gt f_ge f_eq f_isnan f_isinf f_toint)
    push rdi                      ; list_get of a list that holds floats : float
    call cg_list_isf
    pop rdi
    test eax, eax
    jnz .yes
    push rdi                      ; function name ... float : a user function that gives a float back
    mov rsi, [rdi+8]
    mov edx, [rdi+16]
    call cg_sv_get
    pop rdi
    test eax, 8
    jnz .yes
    mov rsi, [rdi+8]
    mov ecx, [rdi+16]
    cmp ecx, 3
    jb .no
    cmp byte [rsi], 'f'
    jne .no
    cmp byte [rsi+1], '_'
    jne .no
    push rdi
    lea r8, [fp_int_cmds]
.cl:
    cmp qword [r8], 0
    je .cfl
    mov rdx, [r8]
    push r8
    push rsi
    push rcx
    call str_eq_slice
    pop rcx
    pop rsi
    pop r8
    test eax, eax
    jnz .cint
    add r8, 8
    jmp .cl
.cint:
    pop rdi
    xor eax, eax
    ret
.cfl:
    pop rdi
.yes:
    mov eax, 1
    ret
.num:
    jmp cg_has_dot
.ident:
    mov rsi, [rdi+8]
    mov edx, [rdi+16]
    call cg_sv_get
    shr eax, 2
    and eax, 1
    ret
.bin:
    mov rax, [rdi+8]
    cmp rax, OP_ADD
    je .ar
    cmp rax, OP_SUB
    je .ar
    cmp rax, OP_MUL
    je .ar
    cmp rax, OP_DIV
    jne .no
.ar:
    push rbx
    mov rbx, rdi
    mov rdi, [rbx+16]
    call cg_isf
    test eax, eax
    jnz .yes_pop
    mov rdi, [rbx+24]
    call cg_isf
.yes_pop:
    pop rbx
    ret
.un:
    cmp qword [rdi+8], OP_NEG
    jne .no
    mov rdi, [rdi+16]
    jmp cg_isf

; cg_isfop(rdi = BINOP) -> eax = 1 ถ้าต้องคำนวณแบบ float (+ - * / หรือเปรียบเทียบ ที่มีข้างใดเป็น float)
cg_isfop:
    mov rax, [rdi+8]
    cmp rax, OP_MOD
    je .chk
    cmp rax, OP_AND
    jae .no
.chk:
    push rbx
    mov rbx, rdi
    mov rdi, [rbx+16]
    call cg_isf
    test eax, eax
    jnz .y
    mov rdi, [rbx+24]
    call cg_isf
.y:
    pop rbx
    ret
.no:
    xor eax, eax
    ret

; cg_toflt(rdi = นิพจน์) : ถ้าค่าใน rax ไม่ใช่ float -> แปลงเป็น float
cg_toflt:
    push rdi
    call cg_isf
    pop rdi
    test eax, eax
    jnz .r
    call cg_certint
    test eax, eax
    jz .r
    emit '  ir_i2f',10
.r:
    ret

; cg_certint(rdi = นิพจน์) -> eax = 1 ถ้า "แน่ใจว่าเป็นจำนวนเต็ม" (เลขไม่มีจุด / ตัวแปรที่ไม่ใช่ float / คำนวณจากสิ่งเหล่านี้) ; ผลของคำสั่ง/ฟังก์ชันไม่รู้ชนิด -> ไม่แปลง
cg_certint:
    test rdi, rdi
    jz .no
    mov eax, [rdi]
    cmp eax, N_NUM
    je .num
    cmp eax, N_IDENT
    je .id
    cmp eax, N_BINOP
    je .bin
    cmp eax, N_UNARY
    jne .no
    mov rdi, [rdi+16]
    jmp cg_certint
.num:
    call cg_has_dot
    xor eax, 1
    ret
.id:
    mov rsi, [rdi+8]
    mov edx, [rdi+16]
    call cg_sv_get
    test eax, eax
    jz .no
    test eax, 5
    setz al
    movzx eax, al
    ret
.bin:
    push rbx
    mov rbx, rdi
    mov rdi, [rbx+16]
    call cg_certint
    test eax, eax
    jz .bo
    mov rdi, [rbx+24]
    call cg_certint
.bo:
    pop rbx
    ret
.no:
    xor eax, eax
    ret

; ---------------------------------------------------------------
; cg_value(rdi=node) -> ปล่อยโค้ดให้ค่าอยู่ใน rax
; ---------------------------------------------------------------
cg_value:
    core_stack_check
    push rbx
    push r12
    mov rbx, rdi
    test rbx, rbx
    jz .zero
    mov eax, [rbx]
    cmp eax, N_PROTECT
    jne .noprot
    mov rdi, rbx
    call cg_protect               ; protect({ ... }) : the value is the error code (0 = the block ran to its end)
    emit '  mov rax, [_aeloxis_err]',10
    jmp .done
.noprot:
    cmp eax, N_CALL
    jne .noinl
    mov rdi, rbx
    call cg_inline_try            ; a small function call becomes its expression (then evaluated as such)
    test eax, eax
    jz .noinl2
    mov rdi, rbx
    pop r12
    pop rbx
    jmp cg_value
.noinl2:
    mov eax, [rbx]
.noinl:
    cmp eax, N_CMDLIT
    jne .nocl
    mov rdi, rbx
    call cg_optval
    jmp .done
.nocl:
    cmp eax, N_NUM
    jne .n1
    mov rdi, rbx
    call cg_has_dot
    test eax, eax
    jnz .float
    emit '  ir_const '
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_slice
    call print_nl
    jmp .done
.float:
    call cg_new_label
    mov r12d, eax
    emit '  if ARCH = 0',10,'    virtual at 0',10,'      dq '           ; x86-64 : the 64 bits of the decimal go straight into rax (no jump over a constant, no memory load)
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_slice
    emit 10,'      load FC'
    mov eax, r12d
    call print_num
    emit ':8 from 0',10,'    end virtual',10,'    mov rax, FC'
    mov eax, r12d
    call print_num
    emit 10,'  else',10
    emit '  ir_jmp Q'
    mov eax, r12d
    call print_num
    call print_nl
    mov eax, r12d
    call cg_pp
    emit ': dq '
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_slice
    call print_nl
    emit '  ir_align',10,'Q'
    mov eax, r12d
    call print_num
    emit ':',10,'  ir_load P'
    mov eax, r12d
    call print_num
    emit 10,'  end if',10
    jmp .done
.n1:
    cmp eax, N_STR
    jne .n2
    call cg_new_label
    mov r12d, eax
    emit '  ir_jmp Q'
    mov eax, r12d
    call print_num
    call print_nl
    mov eax, r12d
    call cg_pp
    emit ': db '
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call cg_str_bytes
    emit ',0',10,'  ir_align',10,'Q'
    mov eax, r12d
    call print_num
    emit ':',10,'  ir_addr P'
    mov eax, r12d
    call print_num
    emit 10
    jmp .done
.n2:
    cmp eax, N_MCODE
    jne .n3
    emit '  ir_const '
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    call mc_prep
    test eax, eax
    jz .mc
    push rsi
    push rcx
    emit '0x'
    pop rcx
    pop rsi
    call mc_print_hex
    emit 10
    jmp .done
.mc:
    test ecx, ecx
    jz .mc_end
    cmp byte [rsi], '0'
    je .mc_out
    cmp byte [rsi], '1'
    jne .mc_skip
.mc_out:
    push rsi
    push rcx
    mov edx, 1
    call print_slice
    pop rcx
    pop rsi
.mc_skip:
    inc rsi
    dec ecx
    jmp .mc
.mc_end:
    emit 'b',10
    jmp .done
.n3:
    cmp eax, N_IDENT
    jne .n4
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    xor ecx, ecx
    call cg_pr_name
    test eax, eax
    js .id_mem
    lea rdx, [po_rld]
    lea r8, [po_xr2a]
    call cg_pr_op
    jmp .done
.id_mem:
    emit '  ir_load '
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    xor ecx, ecx
    call cg_ref
    emit 10
    jmp .done
.n4:
    cmp eax, N_BINOP
    jne .n5
    mov rdi, rbx
    call cg_binop
    jmp .done
.n5:
    cmp eax, N_UNARY
    jne .n6
    cmp qword [rbx+8], OP_NEG      ; -1.5  : ตัวเลขทศนิยมติดลบ = ค่าคงที่ (ไม่ใช่การกลับเครื่องหมายของบิต)
    jne .un
    mov rdi, [rbx+16]
    test rdi, rdi
    jz .un
    cmp dword [rdi], N_NUM
    jne .un
    push rdi
    call cg_has_dot
    pop rdi
    test eax, eax
    jz .un
    mov rbx, rdi
    call cg_new_label
    mov r12d, eax
    emit '  if ARCH = 0',10,'    virtual at 0',10,'      dq -'
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_slice
    emit 10,'      load FC'
    mov eax, r12d
    call print_num
    emit ':8 from 0',10,'    end virtual',10,'    mov rax, FC'
    mov eax, r12d
    call print_num
    emit 10,'  else',10
    emit '  ir_jmp Q'
    mov eax, r12d
    call print_num
    call print_nl
    mov eax, r12d
    call cg_pp
    emit ': dq -'
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_slice
    call print_nl
    emit '  ir_align',10,'Q'
    mov eax, r12d
    call print_num
    emit ':',10,'  ir_load P'
    mov eax, r12d
    call print_num
    emit 10,'  end if',10
    jmp .done
.un:
    mov rdi, rbx
    call cg_unary
    jmp .done
.n6:
    cmp eax, N_CALL
    jne .n7
    mov rdi, rbx
    call cg_call
    jmp .done
.n7:
    cmp eax, N_NLDEL
    je .zero
    emit '  ; TODO expr',10
.zero:
    emit '  ir_zero',10
.done:
    pop r12
    pop rbx
    ret


; ---------------------------------------------------------------
; ตัวเพิ่มประสิทธิภาพ (optimizer) : constant folding ระดับ AST  (ปิดได้ด้วย in:noopt)
;   opt_const(rdi = node) -> eax=1 และ rdx=ค่า ถ้านิพจน์นี้เป็นค่าคงที่ล้วน ๆ ; eax=0 ถ้าไม่ใช่
;   พับเฉพาะเลขฐานสิบจำนวนเต็ม  + - * เปรียบเทียบ and or xor not  และ - นำหน้า ; ใช้ผลแบบวนรอบ 64 บิตเหมือนที่ CPU ทำจริง
;   ไม่พับ / และ % ที่ตัวหารเป็น 0 หรือ -1 (ให้ตัวกันหารศูนย์ตอนรันทำงานตามเดิม)
;   จำผลไว้ใน node (+32 = สถานะ 1 ค่าคงที่ 2 ไม่ใช่ ; +40 = ค่า) จึงเป็นเวลาเชิงเส้น
; ---------------------------------------------------------------
opt_const:
    core_stack_check
    push rbx
    push r12
    mov rbx, rdi
    test rbx, rbx
    jz .no
    cmp dword [cg_noopt], 0
    jne .no
    test dword [cg_off], 1
    jnz .no
    mov eax, [rbx]
    cmp eax, N_NUM
    je .num
    cmp eax, N_BINOP
    je .bin
    cmp eax, N_UNARY
    je .un
    jmp .no
.num:
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    test ecx, ecx
    jz .no
    cmp ecx, 18
    ja .no
    xor edx, edx
.nl:
    movzx r8d, byte [rsi]
    sub r8d, '0'
    cmp r8d, 9
    ja .no
    imul rdx, rdx, 10
    add rdx, r8
    inc rsi
    dec ecx
    jnz .nl
    mov eax, 1
    jmp .out
.bin:
    mov eax, [rbx+32]
    cmp eax, 1
    je .cached
    cmp eax, 2
    je .no
    mov rdi, [rbx+16]
    call opt_const
    test eax, eax
    jz .mark
    mov r12, rdx
    mov rdi, [rbx+24]
    call opt_const
    test eax, eax
    jz .mark
    mov rcx, rdx
    mov rax, r12
    mov rdx, [rbx+8]
    cmp rdx, OP_ADD
    jne .b1
    add rax, rcx
    jo .ovf
    jmp .done
.b1:
    cmp rdx, OP_SUB
    jne .b2
    sub rax, rcx
    jo .ovf
    jmp .done
.b2:
    cmp rdx, OP_MUL
    jne .b3
    imul rax, rcx
    jo .ovf
    jmp .done
.b3:
    cmp rdx, OP_DIV
    je .dv
    cmp rdx, OP_MOD
    je .dv
    cmp rdx, OP_AND
    je .and
    cmp rdx, OP_OR
    je .or
    cmp rdx, OP_XOR
    je .xor
    cmp rdx, OP_EQEQ
    jb .mark
    cmp rdx, OP_LE
    ja .mark
    xor r8d, r8d                  ; เปรียบเทียบ : EQEQ NEQ GT LT GE LE (3..8) ; cmp ต้องมาหลังเลือกตัวดำเนินการ (cmp rdx ทำลายแฟลก)
    cmp rdx, OP_EQEQ
    jne .c1
    cmp rax, rcx
    sete r8b
    jmp .cset
.c1:
    cmp rdx, OP_NEQ
    jne .c2
    cmp rax, rcx
    setne r8b
    jmp .cset
.c2:
    cmp rdx, OP_GT
    jne .c3
    cmp rax, rcx
    setg r8b
    jmp .cset
.c3:
    cmp rdx, OP_LT
    jne .c4
    cmp rax, rcx
    setl r8b
    jmp .cset
.c4:
    cmp rdx, OP_GE
    jne .c5
    cmp rax, rcx
    setge r8b
    jmp .cset
.c5:
    cmp rax, rcx
    setle r8b
.cset:
    mov eax, r8d
    jmp .done
.and:
    test rax, rax
    setne al
    test rcx, rcx
    setne cl
    and al, cl
    movzx eax, al
    jmp .done
.or:
    test rax, rax
    setne al
    test rcx, rcx
    setne cl
    or al, cl
    movzx eax, al
    jmp .done
.xor:
    test rax, rax
    setne al
    test rcx, rcx
    setne cl
    xor al, cl
    movzx eax, al
    jmp .done
.dv:
    test rcx, rcx
    jz .mark
    cmp rcx, -1
    je .mark
    mov r8, rdx
    cqo
    idiv rcx
    cmp r8, OP_MOD
    jne .done
    mov rax, rdx
    jmp .done
.un:
    mov eax, [rbx+32]
    cmp eax, 1
    je .cached
    cmp eax, 2
    je .no
    mov rdi, [rbx+16]
    call opt_const
    test eax, eax
    jz .mark
    mov rax, rdx
    cmp qword [rbx+8], OP_NOT
    je .not
    neg rax
    jmp .done
.not:
    test rax, rax
    sete al
    movzx eax, al
.ovf:
    cmp dword [cg_checked], 0     ; in:checked : ล้น = ไม่พับ (ให้ตัวตรวจตอนรันหยุดโปรแกรม)
    je .done
    jmp .mark
.done:
    mov [rbx+40], rax
    mov dword [rbx+32], 1
.cached:
    mov rdx, [rbx+40]
    mov eax, 1
    jmp .out
.mark:
    mov dword [rbx+32], 2
.no:
    xor eax, eax
.out:
    pop r12
    pop rbx
    ret

; cg_emit_imm(rax = ค่า) : พิมพ์ตัวเลขฐานสิบมีเครื่องหมาย (ใช้หลัง  mov rax,  ) ; ครอบคลุม INT_MIN
cg_emit_imm:
    push rbx
    sub rsp, 32
    mov rbx, rax
    test rbx, rbx
    jns .pos
    emit '-'
    neg rbx
.pos:
    lea rdi, [rsp+32]
.dl:
    mov rax, rbx
    xor edx, edx
    mov ecx, 10
    div rcx
    mov rbx, rax
    add dl, '0'
    dec rdi
    mov [rdi], dl
    test rbx, rbx
    jnz .dl
    lea rsi, [rsp+32]
    sub rsi, rdi
    mov edx, esi
    mov rsi, rdi
    call print_slice
    add rsp, 32
    pop rbx
    ret

; cg_fold(rdi = node BINOP/UNARY) -> eax=1 ถ้าพับแล้ว (ปล่อย  mov rax, ค่า  ให้เรียบร้อย)
cg_fold:
    call opt_const
    test eax, eax
    jz .no
    mov rax, rdx
    push rax
    emit '  ir_const '
    pop rax
    call cg_emit_imm
    call print_nl
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; cg_simple_rcx(rdi = node) -> eax=1 ถ้าเป็นค่าคงที่ / ตัวแปร แล้วปล่อย  mov rcx, ...  (ไม่แตะ rax) ; 0 ถ้าไม่ใช่
cg_simple_rcx:
    push rbx
    mov rbx, rdi
    cmp dword [cg_noopt], 0
    jne .no
    call opt_const
    test eax, eax
    jz .ident
    mov rax, rdx
    push rax
    emit '  ir_constb '
    pop rax
    call cg_emit_imm
    call print_nl
    mov eax, 1
    pop rbx
    ret
.ident:
    cmp dword [rbx], N_IDENT
    jne .no
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    xor ecx, ecx
    call cg_pr_name
    test eax, eax
    js .id_mem
    lea rdx, [po_rldb]
    lea r8, [po_xr2b]
    call cg_pr_op
    mov eax, 1
    pop rbx
    ret
.id_mem:
    emit '  ir_loadb '
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    xor ecx, ecx
    call cg_ref
    emit 10
    mov eax, 1
    pop rbx
    ret
.no:
    xor eax, eax
    pop rbx
    ret

; cg_is_simple(rdi = node) -> eax = 1 ถ้าเป็นค่าคงที่ล้วน หรือชื่อตัวแปร (โหลดเข้า rcx ตรงได้ และไม่มีผลข้างเคียง)
cg_is_simple:
    cmp dword [rdi], N_IDENT
    je .y
    push rdi
    call opt_const
    pop rdi
    ret
.y:
    mov eax, 1
    ret

; cg_pure_expr(rdi = node) -> eax = 1 ถ้านิพจน์ไม่มีผลข้างเคียงและไม่เรียกฟังก์ชันของผู้ใช้ (เปลี่ยนลำดับการคำนวณได้โดยผลเหมือนเดิม)
cg_pure_expr:
    core_stack_check
    push rbx
    push r12
    mov rbx, rdi
    mov eax, [rbx]
    cmp eax, N_NUM
    je .y
    cmp eax, N_IDENT
    je .y
    cmp eax, N_BINOP
    jne .n1
    mov rdi, [rbx+16]
    call cg_pure_expr
    test eax, eax
    jz .o
    mov rdi, [rbx+24]
    call cg_pure_expr
    jmp .o
.n1:
    cmp eax, N_UNARY
    jne .n2
    mov rdi, [rbx+16]
    call cg_pure_expr
    jmp .o
.n2:
    cmp eax, N_CALL
    jne .no
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    call cg_find_func
    test rax, rax
    jnz .no
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    call cg_bi_find
    test rax, rax
    jz .no
    cmp dword [rax+24], 0
    jne .no
    cmp qword [rax+16], 3
    jbe .no
    mov r12, [rbx+24]
.ca:
    test r12, r12
    jz .y
    mov rdi, r12
    call cg_pure_expr
    test eax, eax
    jz .o
    mov r12, [r12+56]
    jmp .ca
.y:
    mov eax, 1
    jmp .o
.no:
    xor eax, eax
.o:
    pop r12
    pop rbx
    ret

cg_binop:
    push rbx
    mov rbx, rdi
    mov rdi, rbx
    call cg_isfop
    test eax, eax
    jnz .flt
    mov rdi, rbx
    call cg_fold
    test eax, eax
    jnz .done
    cmp dword [cg_noopt], 0
    jne .norm
    mov rax, [rbx+8]
    cmp rax, OP_SUB               ; x - (ซับซ้อน): คำนวณข้างขวาก่อน แล้ว ir_subr (rax = x - rax) ไม่ต้อง push/pop
    je .subr
    cmp rax, OP_ADD               ; + * == != สลับข้างได้ : x + (ซับซ้อน) -> คำนวณข้างขวาก่อนแล้วโหลด x ตรง ๆ (ไม่ต้อง push/pop)
    je .comm
    cmp rax, OP_MUL
    je .comm
    cmp rax, OP_EQEQ
    je .comm
    cmp rax, OP_NEQ
    jne .norm
.subr:
    cmp dword [cg_checked], 0
    jne .norm
    mov rdi, [rbx+16]
    call cg_is_simple
    test eax, eax
    jz .norm
    mov rdi, [rbx+24]
    call cg_is_simple
    test eax, eax
    jnz .norm
    mov rdi, [rbx+24]
    call cg_pure_expr
    test eax, eax
    jz .norm
    mov rdi, [rbx+24]
    call cg_value
    mov rdi, [rbx+16]
    call cg_simple_rcx
    test eax, eax
    jz .norm
    emit '  ir_subr',10
    jmp .done
.comm:
    mov rdi, [rbx+16]
    call cg_is_simple
    test eax, eax
    jz .norm
    mov rdi, [rbx+24]
    call cg_is_simple
    test eax, eax
    jnz .norm
    mov rdi, [rbx+24]
    call cg_pure_expr
    test eax, eax
    jz .norm
    mov rdi, [rbx+24]
    call cg_value
    mov rdi, [rbx+16]
    call cg_simple_rcx
    test eax, eax
    jnz .have_rcx
.norm:
    mov rdi, [rbx+16]
    call cg_value
    mov rdi, [rbx+24]
    call cg_simple_rcx
    test eax, eax
    jnz .have_rcx
    emit '  ir_push',10
    mov rdi, [rbx+24]
    call cg_value
    emit '  ir_popb',10
.have_rcx:
    mov rax, [rbx+8]
    cmp rax, OP_DIV
    je .div
    cmp rax, OP_MOD
    je .div
    cmp rax, 16
    ja .done
    lea rcx, [op_table]
    mov rsi, [rcx+rax*8]
    test rsi, rsi
    jz .done
    call print_str
    cmp dword [cg_checked], 0     ; in:checked : jo right after + - *
    je .done
    mov rax, [rbx+8]
    cmp rax, OP_ADD
    je .jo
    cmp rax, OP_SUB
    je .jo
    cmp rax, OP_MUL
    jne .done
.jo:
    emit '  ir_jo',10
.done:
    pop rbx
    ret
.div:
    mov rdi, rbx
    call cg_divop
    jmp .done
.flt:
    cmp qword [rbx+8], OP_MOD
    jne .flt_ok
    mov eax, [rbx+4]
    mov [cg_cur_line], eax
    lea rsi, [e_float_mod]
    xor r8d, r8d
    xor r9d, r9d
    jmp cg_fail
.flt_ok:
    mov rdi, rbx
    call cg_fx_try                ; float tree in xmm registers
    test eax, eax
    jnz .done
    mov rdi, [rbx+16]
    call cg_value
    mov rdi, [rbx+16]
    call cg_toflt
    cmp dword [cg_noopt], 0
    jne .flt_gen
    mov rdi, [rbx+24]
    cmp dword [rdi], N_IDENT
    jne .flt_lit
    call cg_isf                   ; float variable on the right : load it straight into rcx (no push/pop through memory)
    test eax, eax
    jz .flt_gen
    mov rdi, [rbx+24]
    call cg_simple_rcx
    test eax, eax
    jnz .flt_op
    jmp .flt_gen
.flt_lit:
    cmp dword [rdi], N_NUM
    jne .flt_gen
    call cg_has_dot               ; decimal literal on the right : its 64 bits go straight into rcx
    test eax, eax
    jz .flt_gen
    call cg_new_label
    push rax
    emit '  if ARCH = 0',10,'    virtual at 0',10,'      dq '
    mov rdi, [rbx+24]
    mov rsi, [rdi+8]
    mov edx, [rdi+16]
    call print_slice
    emit 10,'      load FC'
    mov eax, [rsp]
    call print_num
    emit ':8 from 0',10,'    end virtual',10,'    mov rcx, FC'
    mov eax, [rsp]
    call print_num
    emit 10,'  else',10,'  ir_push',10
    mov rdi, [rbx+24]
    call cg_value
    emit '  ir_popb',10,'  end if',10
    add rsp, 8
    jmp .flt_op
.flt_gen:
    emit '  ir_push',10
    mov rdi, [rbx+24]
    call cg_value
    mov rdi, [rbx+24]
    call cg_toflt
    emit '  ir_popb',10
.flt_op:
    mov rax, [rbx+8]
    lea rsi, [fop_names]
    mov rsi, [rsi+rax*8]
    call print_str
    pop rbx
    ret


; ---------------------------------------------------------------
; float expression trees in xmm registers (x86-64) :  (a * b) + (c * d)  needs no push / pop and no movq per operation.
;   cg_fx_need(rdi)  = xmm registers the tree needs (0 = not supported : the old accumulator path does it)
;   cg_fx_gen(rdi, esi) = code that leaves the value in xmm<esi>
;   leaves : float literal, variable (loaded by cg_value, then ir_a2x), integer subexpression (ir_i2x), f_sqrt(x), unary -
; ---------------------------------------------------------------
cg_fx_kid:                        ; rdi = operand of a float operator -> eax = registers needed (0 = no)
    push rdi
    call cg_isf
    pop rdi
    test eax, eax
    jnz cg_fx_need
    push rdi
    call cg_certint
    pop rdi
    ret

cg_fx_need:
    core_stack_check
    push rbx
    push r12
    mov rbx, rdi
    mov eax, [rbx]
    cmp eax, N_NUM
    je .one
    cmp eax, N_IDENT
    je .one
    cmp eax, N_UNARY
    je .un
    cmp eax, N_CALL
    je .call
    cmp eax, N_BINOP
    jne .zero
    mov rax, [rbx+8]
    cmp rax, OP_ADD
    je .ar
    cmp rax, OP_SUB
    je .ar
    cmp rax, OP_MUL
    je .ar
    cmp rax, OP_DIV
    jne .zero
.ar:
    mov rdi, [rbx+16]
    call cg_fx_kid
    test eax, eax
    jz .out
    mov r12d, eax
    mov rdi, [rbx+24]
    call cg_fx_kid
    test eax, eax
    jz .out
    inc eax                       ; the right side sits one register higher
    cmp eax, r12d
    jae .out
    mov eax, r12d
    jmp .out
.one:
    mov eax, 1
    jmp .out
.un:
    cmp qword [rbx+8], OP_NEG
    jne .zero
    mov rdi, [rbx+16]
    call cg_fx_kid
    jmp .out
.call:
    mov rdi, rbx                  ; l[i] of a float list : one leaf
    call cg_list_isf
    test eax, eax
    jz .nolist
    mov eax, 1
    jmp .out
.nolist:
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    lea rdx, [fx_sqrt]
    call str_eq_slice
    test eax, eax
    jz .zero
    mov rax, [rbx+24]
    test rax, rax
    jz .zero
    cmp qword [rax+56], 0
    jne .zero
    mov rdi, rax
    call cg_fx_kid
    jmp .out
.zero:
    xor eax, eax
.out:
    pop r12
    pop rbx
    ret

; print "<esi>" then newline
cg_fx_reg_nl:
    mov eax, esi
    call print_num
    jmp print_nl

cg_fx_gen:
    core_stack_check
    push rbx
    push r12
    mov rbx, rdi
    mov r12d, esi
    call cg_isf
    test eax, eax
    jnz .tree
    mov rdi, rbx                  ; integer subexpression : value in rax, then cvtsi2sd
    call cg_value
    emit '  ir_i2x '
    mov esi, r12d
    call cg_fx_reg_nl
    jmp .out
.tree:
    mov eax, [rbx]
    cmp eax, N_NUM
    je .num
    cmp eax, N_IDENT
    je .id
    cmp eax, N_UNARY
    je .un
    cmp eax, N_CALL
    je .sq
    jmp .bin
.id:
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    xor ecx, ecx
    call cg_pr_name
    test eax, eax
    js .id_old
    lea rcx, [cg_pr_isx]
    cmp dword [rcx+rax*4], 0
    je .id_old
    push rax                      ; a float variable that lives in an xmm register : register to register
    emit '  ir_xmov '
    mov eax, r12d
    call print_num
    emit ', '
    pop rax
    add eax, 10
    call print_num
    call print_nl
    jmp .out
.id_old:
    mov rdi, rbx
    call cg_value
    emit '  ir_a2x '
    mov esi, r12d
    call cg_fx_reg_nl
    jmp .out
.num:
    call cg_new_label
    push rax
    emit '  if ARCH = 0',10,'    virtual at 0',10,'      dq '
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_slice
    emit 10,'      load FC'
    mov eax, [rsp]
    call print_num
    emit ':8 from 0',10,'    end virtual',10,'    mov rax, FC'
    mov eax, [rsp]
    call print_num
    emit 10,'  else',10,'  end if',10,'  ir_a2x '
    add rsp, 8
    mov esi, r12d
    call cg_fx_reg_nl
    jmp .out
.un:
    mov rdi, [rbx+16]
    mov esi, r12d
    call cg_fx_gen
    emit '  ir_xneg '
    mov esi, r12d
    call cg_fx_reg_nl
    jmp .out
.sq:
    mov rdi, rbx
    call cg_list_isf
    test eax, eax
    jnz .id_old
    mov rax, [rbx+24]
    mov rdi, rax
    mov esi, r12d
    call cg_fx_gen
    emit '  ir_xsqrt '
    mov esi, r12d
    call cg_fx_reg_nl
    jmp .out
.bin:
    mov rdi, [rbx+16]
    mov esi, r12d
    call cg_fx_gen
    mov rdi, [rbx+24]
    lea esi, [r12+1]
    call cg_fx_gen
    mov rax, [rbx+8]
    lea rsi, [xop_names]
    mov rsi, [rsi+rax*8]
    call print_str
    mov eax, r12d
    call print_num
    emit ', '
    lea esi, [r12+1]
    call cg_fx_reg_nl
.out:
    pop r12
    pop rbx
    ret

; cg_fx_try(rdi = BINOP that is a float operation) -> eax = 1 when the xmm path produced the code (result in rax)
cg_fx_try:
    push rbx
    mov rbx, rdi
    cmp dword [cg_noopt], 0
    jne .no
    test dword [cg_off], 2
    jnz .no
    mov rax, [rbx+8]
    cmp rax, OP_ADD
    je .ar
    cmp rax, OP_SUB
    je .ar
    cmp rax, OP_MUL
    je .ar
    cmp rax, OP_DIV
    je .ar
    cmp rax, OP_EQEQ
    jb .no
    cmp rax, OP_LE
    ja .no
    mov rdi, [rbx+16]             ; comparison : left in xmm0, right in xmm1, 0 / 1 in rax
    call cg_fx_kid
    test eax, eax
    jz .no
    mov ecx, eax
    mov rdi, [rbx+24]
    push rcx
    call cg_fx_kid
    pop rcx
    test eax, eax
    jz .no
    inc eax
    cmp eax, ecx
    jae .c1
    mov eax, ecx
.c1:
    cmp eax, 10
    ja .no
    mov rdi, [rbx+16]
    xor esi, esi
    call cg_fx_gen
    mov rdi, [rbx+24]
    mov esi, 1
    call cg_fx_gen
    mov rax, [rbx+8]
    lea rsi, [xop_names]
    mov rsi, [rsi+rax*8]
    call print_str
    emit '0, 1',10
    jmp .yes
.ar:
    mov rdi, rbx
    call cg_fx_need
    test eax, eax
    jz .no
    cmp eax, 10
    ja .no
    mov rdi, rbx
    xor esi, esi
    call cg_fx_gen
    emit '  ir_x2a 0',10
    mov rax, [core_out_len]
    mov [cg_fx_pos], rax          ; "the last thing emitted is ir_x2a 0" : xmm0 holds the value too
.yes:
    mov eax, 1
    pop rbx
    ret
.no:
    xor eax, eax
    pop rbx
    ret

; cg_divop(rdi = BINOP) : หาร/เศษ แบบปลอดภัย  หารด้วย 0 -> _aeloxis_div_zero (ไม่ปล่อยให้ CPU ล้ม)
;   x / -1 และ x % -1 ไม่ใช้ idiv (INT_MIN / -1 ทำให้ CPU ล้มเหมือนกัน) : x / -1 = -x , x % -1 = 0
cg_divop:
    cmp dword [cg_noopt], 0
    jne .plain
    test dword [cg_off], 4
    jnz .plain
    mov rax, [rdi+24]
    test rax, rax
    jz .plain
    cmp dword [rax], N_NUM
    jne .plain
    mov ecx, [rax+16]             ; only plain decimal digits, at most 9 : K is known when fasmg assembles it
    test ecx, ecx
    jz .plain
    cmp ecx, 9
    ja .plain
    mov rsi, [rax+8]
    xor edx, edx
.dg:
    movzx r8d, byte [rsi+rdx]
    sub r8d, '0'
    cmp r8d, 9
    ja .plain
    inc edx
    cmp edx, ecx
    jb .dg
    push rax
    cmp qword [rdi+8], OP_MOD
    je .km
    emit '  ir_divk '
    jmp .kv
.km:
    emit '  ir_modk '
.kv:
    pop rax
    mov rsi, [rax+8]
    mov edx, [rax+16]
    call print_slice
    call print_nl
    ret
.plain:
    cmp qword [rdi+8], OP_MOD
    je .m
    emit '  ir_div',10
    ret
.m:
    emit '  ir_mod',10
    ret

cg_unary:
    push rbx
    mov rbx, rdi
    mov rdi, rbx
    call cg_fold
    test eax, eax
    jnz .done
    mov rdi, [rbx+16]
    call cg_value
    cmp qword [rbx+8], OP_NOT
    je .not
    mov rdi, [rbx+16]
    call cg_isf
    test eax, eax
    jz .ineg
    emit '  ir_fneg',10
    jmp .done
.ineg:
    emit '  ir_neg',10
    jmp .done
.not:
    emit '  ir_not',10
.done:
    pop rbx
    ret

; ---------------------------------------------------------------
; sendregisters('name:lo-hi,name:lo-hi,...', ค่า...)
;   ค่า = |บิตทั้งหมด| ก้อนเดียว (แบ่งตามความกว้างของแต่ละฟิลด์ ตามลำดับที่เขียน)
;      หรือ ตัวเลข/|บิต| ต่อฟิลด์ละหนึ่งค่า
;   ผลลัพธ์: ไบต์ภาษาเครื่องที่ประกอบแล้ว (เรียงตามที่เขียน บิตสูงก่อน) ถูกฝังในโค้ดตรงนี้ แล้ว CPU รันต่อทันที
;   ค่าที่ได้กลับมา (ถ้ามี) อยู่ใน rax ; ขนาด = บิตสูงสุด ปัดขึ้นเป็นไบต์ ; ค่าต้องเป็นค่าคงที่ ; fasmg คำนวณให้
; ---------------------------------------------------------------
cg_sendreg_fail:                 ; rsi = ข้อความ
    xor r8d, r8d
    xor r9d, r9d
    jmp cg_fail

cg_sendreg:
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp
    mov rbx, rdi
    mov rax, [rbx+24]
    test rax, rax
    jz .bad_fmt
    cmp dword [rax], N_STR
    je .fmt_ok
    cmp dword [rax], N_CMDLIT
    jne .bad_fmt
.fmt_ok:
    mov r12, [rax+8]
    mov r13d, [rax+16]
    mov rbp, [rax+56]             ; รายการค่า
    mov rsi, r12
    lea rdi, [r12+r13]
    xor r14d, r14d
    xor r9d, r9d
.fp:
    cmp rsi, rdi
    jae .fp_done
    cmp byte [rsi], ':'
    je .fp_colon
    inc rsi
    jmp .fp
.fp_colon:
    inc rsi
.fp_sp:
    cmp rsi, rdi
    jae .bad_fmt
    cmp byte [rsi], ' '
    jne .d1
    inc rsi
    jmp .fp_sp
.d1:
    xor eax, eax
    xor ecx, ecx
.d1l:
    cmp rsi, rdi
    jae .d1e
    movzx edx, byte [rsi]
    sub edx, '0'
    cmp edx, 9
    ja .d1e
    imul eax, eax, 10
    add eax, edx
    inc ecx
    inc rsi
    jmp .d1l
.d1e:
    test ecx, ecx
    jz .bad_fmt
    mov r10d, eax
    mov r11d, eax
    cmp rsi, rdi
    jae .store
    cmp byte [rsi], '-'
    jne .store
    inc rsi
    xor eax, eax
    xor ecx, ecx
.d2l:
    cmp rsi, rdi
    jae .d2e
    movzx edx, byte [rsi]
    sub edx, '0'
    cmp edx, 9
    ja .d2e
    imul eax, eax, 10
    add eax, edx
    inc ecx
    inc rsi
    jmp .d2l
.d2e:
    test ecx, ecx
    jz .bad_fmt
    mov r11d, eax
.store:
    cmp r11d, r10d
    jb .bad_fmt
    cmp r11d, 63
    ja .bad_fmt
    cmp r14d, 32
    jae .bad_fmt
    lea rax, [sr_lo]
    mov [rax+r14*4], r10d
    lea rax, [sr_hi]
    mov [rax+r14*4], r11d
    inc r14d
    lea eax, [r11+1]
    cmp eax, r9d
    jbe .fp
    mov r9d, eax
    jmp .fp
.fp_done:
    test r14d, r14d
    jz .bad_fmt
    lea eax, [r9+7]
    shr eax, 3
    mov [sr_nbytes], eax

    ; ---- ตรวจค่า ----
    test rbp, rbp
    jz .bad_cnt
    mov dword [sr_mode], 0
    mov dword [sr_cur], 0
    cmp dword [rbp], N_MCODE
    jne .mode0
    cmp qword [rbp+56], 0
    jne .mode0
    ; โหมด 1: บิตก้อนเดียว -> คัดลอกเฉพาะ 0/1 ลง sr_bits
    mov dword [sr_mode], 1
    mov rsi, [rbp+8]
    mov ecx, [rbp+16]
    call mc_prep
    lea rdi, [sr_bits]
    xor edx, edx
    test eax, eax
    jnz .cph
.cp:
    test ecx, ecx
    jz .cp_end
    mov al, [rsi]
    cmp al, '0'
    je .cp_put
    cmp al, '1'
    jne .cp_skip
.cp_put:
    cmp edx, 64
    jae .bad_cnt
    mov [rdi+rdx], al
    inc edx
.cp_skip:
    inc rsi
    dec ecx
    jmp .cp
    jmp .cp_end
.cph:
    test ecx, ecx
    jz .cp_end
    movzx eax, byte [rsi]
    call mc_hexval
    cmp eax, -1
    je .cph_skip
    cmp edx, 60
    ja .bad_cnt
    mov r8d, eax
    mov r9d, 3
.cph_b:
    mov eax, r8d
    push rcx
    mov ecx, r9d
    shr eax, cl
    pop rcx
    and eax, 1
    add eax, '0'
    mov [rdi+rdx], al
    inc edx
    dec r9d
    jns .cph_b
.cph_skip:
    inc rsi
    dec ecx
    jmp .cph
.cp_end:
    xor eax, eax                  ; รวมความกว้างทุกฟิลด์
    xor ecx, ecx
.sw:
    cmp ecx, r14d
    jae .sw_end
    lea rsi, [sr_hi]
    add eax, [rsi+rcx*4]
    lea rsi, [sr_lo]
    sub eax, [rsi+rcx*4]
    inc eax
    inc ecx
    jmp .sw
.sw_end:
    cmp eax, edx
    jne .bad_bits
    jmp .gen
.mode0:
    xor ecx, ecx
    mov rax, rbp
.m0:
    test rax, rax
    jz .m0_end
    cmp dword [rax], N_NUM
    je .m0_ok
    cmp dword [rax], N_MCODE
    jne .bad_val
.m0_ok:
    inc ecx
    mov rax, [rax+56]
    jmp .m0
.m0_end:
    cmp ecx, r14d
    jne .bad_cnt

    ; ---- สร้างโค้ด ----
.gen:
    call cg_new_label
    mov r15d, eax
    emit 'MCV'
    mov eax, r15d
    call print_num
    emit ':',10
    emit '  SR'
    mov eax, r15d
    call print_num
    emit ' = 0',10
    xor r12d, r12d                ; ฟิลด์ที่ i
    mov r13, rbp                  ; ค่าตัวปัจจุบัน (โหมด 0)
.fl:
    cmp r12d, r14d
    jae .fl_end
    emit '  SR'
    mov eax, r15d
    call print_num
    emit ' = SR'
    mov eax, r15d
    call print_num
    emit ' or ((('
    cmp dword [sr_mode], 1
    jne .v0
    lea rcx, [sr_hi]
    mov edx, [rcx+r12*4]
    lea rcx, [sr_lo]
    sub edx, [rcx+r12*4]
    inc edx                       ; กว้าง
    mov eax, [sr_cur]
    lea rsi, [sr_bits]
    add rsi, rax
    add [sr_cur], edx
    call print_slice
    emit 'b'
    jmp .vend
.v0:
    cmp dword [r13], N_NUM
    jne .v0m
    mov rsi, [r13+8]
    mov edx, [r13+16]
    call print_slice
    jmp .v0n
.v0m:
    mov rsi, [r13+8]
    mov ecx, [r13+16]
    call mc_prep
    test eax, eax
    jz .v0l
    push rsi
    push rcx
    emit '0x'
    pop rcx
    pop rsi
    call mc_print_hex
    jmp .v0n
.v0l:
    test ecx, ecx
    jz .v0e
    cmp byte [rsi], '0'
    je .v0o
    cmp byte [rsi], '1'
    jne .v0s
.v0o:
    push rsi
    push rcx
    mov edx, 1
    call print_slice
    pop rcx
    pop rsi
.v0s:
    inc rsi
    dec ecx
    jmp .v0l
.v0e:
    emit 'b'
.v0n:
    mov r13, [r13+56]
.vend:
    emit ') and ((1 shl '
    lea rcx, [sr_hi]
    mov eax, [rcx+r12*4]
    lea rcx, [sr_lo]
    sub eax, [rcx+r12*4]
    inc eax
    call print_num
    emit ')-1)) shl '
    lea rcx, [sr_lo]
    mov eax, [rcx+r12*4]
    call print_num
    emit ')',10
    inc r12d
    jmp .fl
.fl_end:
    emit '  repeat '
    mov eax, [sr_nbytes]
    call print_num
    emit 10,'    db (SR'
    mov eax, r15d
    call print_num
    emit ' shr (8*('
    mov eax, [sr_nbytes]
    call print_num
    emit '-%))) and 0FFh',10,'  end repeat',10
    emit '  ir_mcverify MCV'
    mov eax, r15d
    call print_num
    emit ', $, '
    xor eax, eax
    cmp dword [cg_use_os], 0
    setne al
    call print_num
    call print_nl
    jmp .done
.bad_fmt:
    lea rsi, [e_sr_fmt]
    jmp cg_sendreg_fail
.bad_cnt:
    lea rsi, [e_sr_cnt]
    jmp cg_sendreg_fail
.bad_val:
    lea rsi, [e_sr_val]
    jmp cg_sendreg_fail
.bad_bits:
    lea rsi, [e_sr_bits]
    jmp cg_sendreg_fail
.done:
    pop rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; cg_call(rdi=CALL node) : send / ฟังก์ชันของผู้ใช้ ; ผลลัพธ์อยู่ใน rax
cg_call:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    lea rdx, [kwtxt_send]
    call str_eq_slice
    test eax, eax
    jz .not_send
    mov rdi, rbx
    call cg_send
    emit '  ir_zero',10
    jmp .done
.not_send:
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    lea rdx, [kwtxt_print]
    call str_eq_slice
    test eax, eax
    jz .not_print
    mov rdi, rbx
    call cg_print
    emit '  ir_zero',10
    jmp .done
.not_print:
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    lea rdx, [kwtxt_sendregisters]
    call str_eq_slice
    test eax, eax
    jz .not_sr
    mov rdi, rbx
    call cg_sendreg               ; คำสั่งถูกฝังในโค้ดและรันจริง: rax คือค่าที่ได้กลับมา
    jmp .done
.not_sr:
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    call cg_find_func
    test rax, rax
    jz .unknown
    mov r13, rax                  ; FUNCDECL
    mov r12, [rbx+24]             ; arg
    xor r15d, r15d                ; จำนวนพารามิเตอร์ที่เซฟไว้
    cmp dword [cg_in_func], 0
    je .nosave
    mov rbx, [r13+24]             ; อยู่ในฟังก์ชัน : เซฟค่าพารามิเตอร์ของฟังก์ชันที่จะเรียก (เรียกซ้ำ เช่น fib(n-1) + fib(n-2) ใช้ n ต่อได้)
.sv:
    test rbx, rbx
    jz .nosave
    mov rdi, r13
    mov rsi, rbx
    call cg_np_skip               ; the name is private to the callee and the callee cannot be running already : nothing to protect
    test eax, eax
    jz .svdo
    mov rbx, [rbx+56]
    jmp .sv
.svdo:
    emit '  ir_pushm '
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    mov ecx, 2
    call cg_ref
    emit 10
    push rbx
    inc r15d
    mov rbx, [rbx+56]
    jmp .sv
.nosave:
    mov rbx, [r13+24]             ; rbx = param
    xor r14d, r14d
.args:                            ; คำนวณอาร์กิวเมนต์ทั้งหมดก่อน (push ไว้) แล้วค่อยเก็บลงพารามิเตอร์ : f(g(x), h(y)) ไม่ทับกัน
    test r12, r12
    jz .store
    test rbx, rbx
    jz .store
    mov rdi, r12
    call cg_value
    cmp qword [rbx+24], 1         ; float parameter : an int argument becomes a float
    jne .argnf
    mov rdi, r12
    call cg_toflt
.argnf:
    emit '  ir_push',10
    push rbx
    inc r14d
    mov r12, [r12+56]
    mov rbx, [rbx+56]
    jmp .args
.store:
    test r14d, r14d
    jz .do_call
    emit '  ir_popb',10
    pop rbx
    emit '  ir_store '
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    mov ecx, 2
    call cg_ref
    emit 10
    dec r14d
    jmp .store
.do_call:
    emit '  ir_call fn_'
    mov rsi, [r13+8]
    mov edx, [r13+16]
    call print_fname
    call print_nl
.rs:
    test r15d, r15d
    jz .done
    pop rbx
    emit '  ir_popm '
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    mov ecx, 2
    call cg_ref
    emit 10
    dec r15d
    jmp .rs
.unknown:
    mov rdi, rbx
    call cg_builtin               ; คำสั่งสำเร็จรูป (abs/min/max/shl/swap ...) ; ไม่ใช่ -> ไม่รู้จัก
    test eax, eax
    jnz .done
    mov eax, [rbx+4]
    mov [cg_cur_line], eax
    lea rsi, [e_unknown_cmd]
    mov r8, [rbx+8]
    mov r9d, [rbx+16]
    jmp cg_fail
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret



; ---- parameter save elision : a call made inside a function saves (ir_pushm / ir_popm) the parameters of the called function, because the same name may be live in
;      the caller (variables are global by name) or the callee may be running already (recursion).  When the parameter's name is used by this function only and the function
;      cannot reach itself through calls, the save is useless : skipped.  Anything the walker does not understand (asm blocks, par, nested function ...) turns it all off. ----
cg_np_idx:                        ; rdi = FUNCDECL -> eax = its index in cg_funcs (-1 : none)
    xor ecx, ecx
    lea rdx, [cg_funcs]
.l:
    cmp ecx, [cg_func_n]
    jae .no
    cmp rdi, [rdx+rcx*8]
    je .y
    inc ecx
    jmp .l
.y:
    mov eax, ecx
    ret
.no:
    mov eax, -1
    ret

cg_np_note:                       ; rsi = name, edx = length : the current function (or main) uses this name
    push rbx
    push r12
    push r13
    push r14
    mov r12, rsi
    mov r13d, edx
    mov ebx, [cg_np_cur]
    inc ebx
    xor r14d, r14d
.f:
    cmp r14d, [cg_nm_n]
    jae .new
    lea rax, [cg_nm_l]
    cmp [rax+r14*4], r13d
    jne .nx
    lea rax, [cg_nm_p]
    mov rdi, [rax+r14*8]
    mov rsi, r12
    mov ecx, r13d
    mov edx, r13d
    call slice_eq
    test eax, eax
    jnz .hit
.nx:
    inc r14d
    jmp .f
.hit:
    lea rax, [cg_nm_o]
    cmp [rax+r14*4], ebx
    je .done
    lea rax, [cg_nm_s]
    mov byte [rax+r14], 1
    jmp .done
.new:
    mov eax, [cg_nm_n]
    cmp eax, 1024
    jb .ok
    mov dword [cg_np_off], 1
    jmp .done
.ok:
    lea rcx, [cg_nm_p]
    mov [rcx+rax*8], r12
    lea rcx, [cg_nm_l]
    mov [rcx+rax*4], r13d
    lea rcx, [cg_nm_o]
    mov [rcx+rax*4], ebx
    lea rcx, [cg_nm_s]
    mov byte [rcx+rax], 0
    inc dword [cg_nm_n]
.done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

cg_np_wk_e:                       ; rdi = expression
    push rbx
    push r12
    mov rbx, rdi
    test rbx, rbx
    jz .out
    mov eax, [rbx]
    cmp eax, N_NUM
    je .out
    cmp eax, N_STR
    je .out
    cmp eax, N_CMDLIT
    je .out
    cmp eax, N_EMPTY
    je .out
    cmp eax, N_IDENT
    jne .e1
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call cg_np_note
    jmp .out
.e1:
    cmp eax, N_BINOP
    jne .e2
    mov rdi, [rbx+16]
    call cg_np_wk_e
    mov rdi, [rbx+24]
    call cg_np_wk_e
    jmp .out
.e2:
    cmp eax, N_UNARY
    jne .e3
    mov rdi, [rbx+16]
    call cg_np_wk_e
    jmp .out
.e3:
    cmp eax, N_MEMREF
    jne .e4
    mov rdi, [rbx+8]
    call cg_np_wk_e
    jmp .out
.e4:
    cmp eax, N_CALL
    jne .bad
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    call cg_find_func
    test rax, rax
    jz .args
    mov rdi, rax
    call cg_np_idx
    test eax, eax
    js .bad
    mov ecx, [cg_np_cur]
    test ecx, ecx
    js .args                      ; called from main : no recursion to worry about
    shl ecx, 7
    add ecx, eax
    lea rdx, [cg_np_edge]
    mov byte [rdx+rcx], 1
.args:
    mov r12, [rbx+24]
.al:
    test r12, r12
    jz .out
    mov rdi, r12
    call cg_np_wk_e
    mov r12, [r12+56]
    jmp .al
.bad:
    mov dword [cg_np_off], 1
.out:
    pop r12
    pop rbx
    ret

cg_np_wk_s:                       ; rdi = statement list
    push rbx
    mov rbx, rdi
.l:
    test rbx, rbx
    jz .d
    mov rdi, rbx
    call cg_np_stmt
    mov rbx, [rbx+56]
    jmp .l
.d:
    pop rbx
    ret

cg_np_stmt:                       ; rdi = one statement
    push rbx
    push r12
    mov rbx, rdi
    mov eax, [rbx]
    cmp eax, N_VARDECL
    jne .s1
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call cg_np_note
    mov r12, [rbx+48]
.vx:
    test r12, r12
    jz .vi
    mov rsi, [r12+8]
    mov edx, [r12+16]
    call cg_np_note
    mov r12, [r12+56]
    jmp .vx
.vi:
    mov rdi, [rbx+24]
    call cg_np_wk_e
    jmp .out
.s1:
    cmp eax, N_INCDEC
    jne .s2
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call cg_np_note
    jmp .out
.s2:
    cmp eax, N_IF
    jne .s3
    mov rdi, [rbx+8]
    call cg_np_wk_e
    mov rdi, [rbx+48]
    call cg_np_wk_s
    mov r12, [rbx+32]
.ie:
    test r12, r12
    jz .iel
    mov rdi, [r12+8]
    call cg_np_wk_e
    mov rdi, [r12+48]
    call cg_np_wk_s
    mov r12, [r12+56]
    jmp .ie
.iel:
    mov rdi, [rbx+40]
    call cg_np_wk_s
    jmp .out
.s3:
    cmp eax, N_WHILE
    jne .s4
    mov rdi, [rbx+8]
    call cg_np_wk_e
    mov rdi, [rbx+48]
    call cg_np_wk_s
    jmp .out
.s4:
    cmp eax, N_FOR
    jne .s5
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call cg_np_note
    mov rdi, [rbx+24]
    call cg_np_wk_e
    mov rdi, [rbx+32]
    call cg_np_wk_e
    mov rdi, [rbx+48]
    call cg_np_wk_s
    jmp .out
.s5:
    cmp eax, N_RETURN
    je .ex
    cmp eax, N_EXPRSTMT
    jne .s6
.ex:
    mov rdi, [rbx+8]
    call cg_np_wk_e
    jmp .out
.s6:
    cmp eax, N_BREAK
    je .out
    cmp eax, N_CONTINUE
    je .out
    cmp eax, N_EMPTY
    je .out
    cmp eax, N_NLDEL
    je .out
    cmp eax, N_LABEL
    je .out
    cmp eax, N_GOTO
    je .out
    cmp eax, N_INOS
    je .out                       ; in:os / in:math ... (no names)
    mov dword [cg_np_off], 1      ; asm block, par, nested function, purge ... : not understood
.out:
    pop r12
    pop rbx
    ret

cg_np_analyze:
    push rbx
    push r12
    push r13
    mov dword [cg_np_off], 1
    cmp dword [cg_noopt], 0
    jne .out
    test dword [cg_off], 8
    jnz .out
    mov eax, [cg_func_n]
    test eax, eax
    jz .out
    cmp eax, 128
    ja .out
    lea rdi, [cg_np_edge]
    mov ecx, 128*128
    xor eax, eax
    rep stosb
    lea rdi, [cg_np_rec]
    mov ecx, 128
    rep stosb
    mov dword [cg_nm_n], 0
    mov dword [cg_np_off], 0
    mov dword [cg_np_cur], -1
    mov rbx, [ast_root]
.t:
    test rbx, rbx
    jz .td
    cmp dword [rbx], N_FUNCDECL
    jne .m
    mov rdi, rbx
    call cg_np_idx
    test eax, eax
    js .bad
    mov [cg_np_cur], eax
    mov r12, [rbx+24]
.p:
    test r12, r12
    jz .pb
    mov rsi, [r12+8]
    mov edx, [r12+16]
    call cg_np_note
    mov r12, [r12+56]
    jmp .p
.pb:
    mov rdi, [rbx+48]
    call cg_np_wk_s
    mov dword [cg_np_cur], -1
    jmp .n
.m:
    mov rdi, rbx
    call cg_np_stmt
.n:
    mov rbx, [rbx+56]
    jmp .t
.bad:
    mov dword [cg_np_off], 1
.td:
    cmp dword [cg_np_off], 0
    jne .out
    mov r13d, [cg_func_n]         ; reachability (Floyd-Warshall) : edge[i][i] = 1 means function i can call itself
    xor ebx, ebx
.k:
    cmp ebx, r13d
    jae .kd
    xor r12d, r12d
.i:
    cmp r12d, r13d
    jae .id
    lea rax, [cg_np_edge]
    mov ecx, r12d
    shl ecx, 7
    add ecx, ebx
    cmp byte [rax+rcx], 0
    je .in
    xor edx, edx
.j:
    cmp edx, r13d
    jae .in
    mov ecx, ebx
    shl ecx, 7
    add ecx, edx
    cmp byte [rax+rcx], 0
    je .jn
    mov ecx, r12d
    shl ecx, 7
    add ecx, edx
    mov byte [rax+rcx], 1
.jn:
    inc edx
    jmp .j
.in:
    inc r12d
    jmp .i
.id:
    inc ebx
    jmp .k
.kd:
    xor ecx, ecx
.r:
    cmp ecx, r13d
    jae .out
    mov edx, ecx
    shl edx, 7
    add edx, ecx
    lea rax, [cg_np_edge]
    mov al, [rax+rdx]
    lea rdx, [cg_np_rec]
    mov [rdx+rcx], al
    inc ecx
    jmp .r
.out:
    pop r13
    pop r12
    pop rbx
    ret

cg_np_skip:                       ; rdi = FUNCDECL, rsi = one of its parameters -> eax = 1 : no need to save it around the call
    cmp dword [cg_np_off], 0
    jne .no
    push rbx
    push r12
    mov rbx, rsi
    call cg_np_idx
    test eax, eax
    js .no2
    lea rcx, [cg_np_rec]
    cmp byte [rcx+rax], 0
    jne .no2
    mov r12d, [rbx+16]
    xor ecx, ecx
.f:
    cmp ecx, [cg_nm_n]
    jae .no2
    lea rax, [cg_nm_l]
    cmp [rax+rcx*4], r12d
    jne .nx
    push rcx
    lea rax, [cg_nm_p]
    mov rdi, [rax+rcx*8]
    mov rsi, [rbx+8]
    mov ecx, r12d
    mov edx, r12d
    call slice_eq
    pop rcx
    test eax, eax
    jnz .hit
.nx:
    inc ecx
    jmp .f
.hit:
    lea rax, [cg_nm_s]
    movzx eax, byte [rax+rcx]
    xor eax, 1
    pop r12
    pop rbx
    ret
.no2:
    pop r12
    pop rbx
.no:
    xor eax, eax
    ret

; ---- inlining of small functions : a call to `function f(a, b): { return <expression> }` becomes the expression itself ----
; (only when the body is one `return`, uses only its parameters / numbers / pure built-ins, and the arguments are pure too ; the call node is rewritten in place,
;  so the loop scan (register promotion) and the xmm evaluator see an ordinary expression.  in:noopt keeps the real call.)
cg_inl_pure:                      ; rdi = expression -> eax = 1 : numbers, names, operators and pure built-ins only (no user function, no memory write)
    push rbx
    mov rbx, rdi
    test rbx, rbx
    jz .no
    mov eax, [rbx]
    cmp eax, N_NUM
    jne .i1
    cmp dword [rbx+32], 1
    je .no
    jmp .yes
.i1:
    cmp eax, N_IDENT
    je .yes
    cmp eax, N_BINOP
    jne .i2
    mov rdi, [rbx+16]
    call cg_inl_pure
    test eax, eax
    jz .out
    mov rdi, [rbx+24]
    call cg_inl_pure
    jmp .out
.i2:
    cmp eax, N_UNARY
    jne .i3
    mov rdi, [rbx+16]
    call cg_inl_pure
    jmp .out
.i3:
    cmp eax, N_CALL
    jne .no
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    call cg_find_func
    test rax, rax
    jnz .no
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    call cg_bi_find
    test rax, rax
    jnz .bi
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    call cg_pr_pure_f
    test eax, eax
    jz .no
    jmp .args
.bi:
    cmp dword [rax+24], 0
    jne .no
    cmp qword [rax+16], 3
    jbe .no
.args:
    mov rbx, [rbx+24]
.al:
    test rbx, rbx
    jz .yes
    mov rdi, rbx
    call cg_inl_pure
    test eax, eax
    jz .out
    mov rbx, [rbx+56]
    jmp .al
.yes:
    mov eax, 1
    jmp .out
.no:
    xor eax, eax
.out:
    pop rbx
    ret

cg_inl_cp:                        ; rdi = node -> rax = a copy (not linked to a next sibling)
    push rbx
    mov rbx, rdi
    mov ecx, [rbx]
    mov edx, [rbx+4]
    call alloc_node
    mov rdi, rax
    mov rsi, rbx
    mov ecx, 8
    rep movsq
    mov qword [rax+56], 0
    pop rbx
    ret

cg_inl_clone:                     ; rdi = a node of the body -> rax = copy where each parameter is replaced by (a copy of) its argument ; 0 = not possible
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    test rbx, rbx
    jz .fail
    mov eax, [rbx]
    cmp eax, N_IDENT
    jne .c1
    xor r12d, r12d
.pl:
    cmp r12d, [cg_inl_np]
    jae .fail                     ; a name that is not a parameter (a global : could be hidden by a local of the caller)
    lea rax, [cg_inl_pp]
    mov rdx, [rax+r12*8]
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    mov rdi, [rdx+8]
    mov edx, [rdx+16]
    call slice_eq
    test eax, eax
    jnz .found
    inc r12d
    jmp .pl
.found:
    lea rax, [cg_inl_cnt]
    inc dword [rax+r12*4]
    lea rax, [cg_inl_pa]
    mov rdi, [rax+r12*8]
    call cg_inl_cp
    jmp .ret
.c1:
    cmp eax, N_NUM
    jne .c2
    mov rdi, rbx
    call cg_inl_cp
    jmp .ret
.c2:
    cmp eax, N_BINOP
    jne .c3
    mov rdi, rbx
    call cg_inl_cp
    mov r13, rax
    mov rdi, [rbx+16]
    call cg_inl_clone
    test rax, rax
    jz .fail
    mov [r13+16], rax
    mov rdi, [rbx+24]
    call cg_inl_clone
    test rax, rax
    jz .fail
    mov [r13+24], rax
    mov rax, r13
    jmp .ret
.c3:
    cmp eax, N_UNARY
    jne .c4
    mov rdi, rbx
    call cg_inl_cp
    mov r13, rax
    mov rdi, [rbx+16]
    call cg_inl_clone
    test rax, rax
    jz .fail
    mov [r13+16], rax
    mov rax, r13
    jmp .ret
.c4:
    cmp eax, N_CALL
    jne .fail
    mov rdi, rbx
    call cg_inl_cp
    mov r13, rax
    mov qword [r13+24], 0
    xor r14d, r14d                ; the previous argument copy
    mov r12, [rbx+24]
.ca:
    test r12, r12
    jz .cdone
    mov rdi, r12
    call cg_inl_clone
    test rax, rax
    jz .fail
    test r14, r14
    jnz .clink
    mov [r13+24], rax
    jmp .cnext
.clink:
    mov [r14+56], rax
.cnext:
    mov r14, rax
    mov r12, [r12+56]
    jmp .ca
.cdone:
    mov rax, r13
    jmp .ret
.fail:
    xor eax, eax
.ret:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; cg_inline_try(rdi = N_CALL node) -> eax = 1 : the node was rewritten into the function's expression
cg_inline_try:
    cmp dword [cg_noopt], 0
    jne .none
    test dword [cg_off], 16
    jnz .none
    cmp dword [rdi+48], 0         ; tried already
    jne .none
    mov dword [rdi+48], 1
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    call cg_find_func
    test rax, rax
    jz .no
    mov r13, rax
    mov rax, [r13+48]
    test rax, rax
    jz .no
    cmp dword [rax], N_RETURN
    jne .no
    cmp qword [rax+56], 0
    jne .no
    mov r14, [rax+8]
    test r14, r14
    jz .no
    mov rdi, r14
    call cg_inl_pure
    test eax, eax
    jz .no
    mov dword [cg_inl_np], 0
    mov r12, [r13+24]
    mov r15, [rbx+24]
.pa:
    test r12, r12
    jz .pdone
    test r15, r15
    jz .no
    mov eax, [cg_inl_np]
    cmp eax, 8
    jae .no
    lea rdx, [cg_inl_pp]
    mov [rdx+rax*8], r12
    lea rdx, [cg_inl_pa]
    mov [rdx+rax*8], r15
    lea rdx, [cg_inl_cnt]
    mov dword [rdx+rax*4], 0
    inc dword [cg_inl_np]
    mov rdi, r15
    call cg_inl_pure
    test eax, eax
    jz .no
    mov rdi, r15
    call cg_isf
    xor ecx, ecx
    cmp qword [r12+24], 1         ; a float parameter wants a float argument, an int one an int argument (no conversion to do)
    sete cl
    cmp eax, ecx
    jne .no
    mov r12, [r12+56]
    mov r15, [r15+56]
    jmp .pa
.pdone:
    test r15, r15
    jnz .no
    mov rdi, r14
    call cg_inl_clone
    test rax, rax
    jz .no
    mov r14, rax
    xor ecx, ecx
.uc:
    cmp ecx, [cg_inl_np]
    jae .ucd
    lea rdx, [cg_inl_cnt]
    cmp dword [rdx+rcx*4], 1
    jbe .ucn
    lea rdx, [cg_inl_pa]          ; used more than once : the argument must be a name or a number (no work done twice)
    mov rdx, [rdx+rcx*8]
    cmp dword [rdx], N_NUM
    je .ucn
    cmp dword [rdx], N_IDENT
    jne .no
.ucn:
    inc ecx
    jmp .uc
.ucd:
    mov rdi, r14
    call cg_isf
    xor ecx, ecx
    cmp qword [r13+32], 1
    sete cl
    cmp eax, ecx
    jne .no
    mov rax, [rbx+56]
    mov rdi, rbx
    mov rsi, r14
    mov ecx, 8
    rep movsq
    mov [rbx+56], rax
    mov eax, 1
    jmp .out
.no:
    xor eax, eax
.out:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.none:
    xor eax, eax
    ret

; cg_bi_fast2 : (rbx = CALL 2 อาร์กิวเมนต์ , r12 = แถวในตาราง) -> eax = 1 ถ้าปล่อยโค้ดครบแล้ว (ผลใน rax)
;   อาร์กิวเมนต์ที่สองเป็นค่าคงที่ 0..63 และคำสั่งเป็น shl/shr/sar/rol/ror : คำสั่ง CPU เดียว (ไม่เช็ค >=64 เพราะรู้แล้วว่าไม่เกิน)
;   อย่างอื่น : คำนวณตัวแรกใน rax , ตัวที่สองใส่ rcx ตรง ๆ (ถ้าเรียบง่าย) หรือผ่าน push/pop (เมื่อซับซ้อน) แล้วต่อ snippet ตามเดิม
cg_bi_fast2:
    cmp dword [cg_noopt], 0       ; in:noopt : โค้ดแบบเดิมทุกไบต์
    je .opt
    xor eax, eax
    ret
.opt:
    push r14
    push r15
    mov r14, [rbx+24]
    mov r15, [r14+56]
    cmp dword [cg_noopt], 0
    jne .gen
    mov rdi, r15
    call opt_const
    test eax, eax
    jz .gen
    lea rax, [bin_band]
    cmp rax, [r12]
    jne .notband
    cmp rdx, 7fffffffh            ; band(x, K) : K เป็น imm32 บวก -> and rax, K คำสั่งเดียว
    ja .gen
    push rdx
    mov rdi, r14
    call cg_value
    emit '  and rax, '
    pop rax
    call print_num
    call print_nl
    mov eax, 1
    pop r15
    pop r14
    ret
.notband:
    cmp rdx, 64
    jae .gen                      ; ใหญ่/ลบ : ให้ snippet เดิมจัดการ (ผลต้องตรงกัน)
    mov r8, rdx                   ; r8 = n
    lea rax, [shift_ops]
    xor ecx, ecx
.fm:
    mov rdx, [rax+rcx*8]
    test rdx, rdx
    jz .gen
    cmp rdx, [r12]
    je .shift
    inc ecx
    jmp .fm
.shift:
    push r8
    push rcx
    mov rdi, r14
    call cg_value
    pop rcx
    pop r8
    push r8
    push rcx
    emit '  '
    pop rcx
    lea rax, [shift_mn]
    mov rsi, [rax+rcx*8]
    call print_str
    emit ' rax, '
    pop rax
    call print_num
    call print_nl
    mov eax, 1
    pop r15
    pop r14
    ret
.gen:
    mov rdi, r14
    call cg_value
    mov rdi, r15
    call cg_simple_rcx
    test eax, eax
    jnz .snip
    emit '  push rax',10
    mov rdi, r15
    call cg_value
    emit '  mov rcx, rax',10,'  pop rax',10
.snip:
    call cg_new_label
    call cg_lab
    mov rsi, [r12+16]
    call print_str
    mov eax, 1
    pop r15
    pop r14
    ret

; ---------------------------------------------------------------
; cg_builtin(rdi = CALL) -> eax = 1 ถ้าเป็นคำสั่งสำเร็จรูป (ผลลัพธ์อยู่ใน rax) , 0 ถ้าไม่ใช่
;   ฟังก์ชันที่ผู้ใช้ประกาศเองมาก่อนเสมอ (cg_call หาฟังก์ชันของผู้ใช้ก่อน)
;   ทุกคำสั่งเป็นโค้ดสั้น ไม่มีลูป ไม่มี OS ไม่มีหน่วยความจำเพิ่ม : ค่า a=rax, b=rcx, c=rdx
; ---------------------------------------------------------------
cg_builtin:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov dword [pk_scan2], 0
    lea r12, [bi_table]
.scan:
    mov rdx, [r12]
    test rdx, rdx
    jz .scan_end
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    call str_eq_slice
    test eax, eax
    jnz .found
    add r12, 32
    jmp .scan
.scan_end:
    cmp dword [pk_scan2], 0       ; ตารางในตัวหมดแล้ว -> ดูคำสั่งจากแพ็กเกจ inc
    jne .no
    mov dword [pk_scan2], 1
    lea r12, [pk_cmds]
    jmp .scan
.found:
    mov eax, [r12+24]             ; ต้องมี in:cpu (1) หรือ in:time (2) ? ; 3 = คำสั่งหน่วยความจำ (เปิด arena ให้)
    cmp eax, 9
    jne .nd9
    cmp dword [cg_use_os], 0      ; 9 = คำสั่งจากแพ็กเกจที่ต้องมี in:os
    jne .nd_ok
    lea rsi, [e_bi_needs_os]
    jmp .nd_fail
.nd9:
    cmp eax, 10
    jne .nd10
    cmp dword [cg_use_os], 0       ; 10 = core_id / core_count : ต้องมี in:os + in:cpu + in:hw
    je .nd10bad
    cmp dword [cg_use_cpu], 0
    je .nd10bad
    cmp dword [cg_use_hw], 0
    je .nd10bad
    mov dword [cg_use_par], 1
    jmp .nd_ok
.nd10bad:
    lea rsi, [e_par_needs_bi]
    jmp .nd_fail
.nd10:
    cmp eax, 8
    jne .nd8
    cmp dword [cg_use_cpu], 0
    jne .nd8ok
    lea rsi, [e_bi_needs_cpu]
    jmp .nd_fail
.nd8ok:
    mov dword [cg_use_str], 1     ; 8 = in:cpu + ข้อความ + arena (cpubrand / cpuvendor)
    mov dword [cg_use_mem], 1
    mov dword [cg_use_cpuh], 1
    jmp .nd_ok
.nd8:
    cmp eax, 5
    jb .ndlow
    mov dword [cg_use_str], 1     ; 5 = คำสั่งข้อความ ; 6 = + arena ; 7 = + ต้องมี in:os (prints)
    cmp eax, 6
    jne .nd5b
    mov dword [cg_use_mem], 1
    jmp .nd_ok
.nd5b:
    cmp eax, 7
    jne .nd_ok
    cmp dword [cg_use_os], 0
    jne .nd_ok
    lea rsi, [e_bi_needs_os]
    jmp .nd_fail
.ndlow:
    cmp eax, 3
    jne .nd0
    mov dword [cg_use_mem], 1
    jmp .nd_ok
.nd0:
    cmp eax, 1
    jne .nd1
    cmp dword [cg_use_cpu], 0
    jne .nd_ok
    lea rsi, [e_bi_needs_cpu]
    jmp .nd_fail
.nd1:
    cmp eax, 2
    jne .nd_ok
    cmp dword [cg_use_time], 0
    jne .nd_ok
    lea rsi, [e_bi_needs_time]
.nd_fail:
    mov eax, [rbx+4]
    mov [cg_cur_line], eax
    mov r8, [rbx+8]
    mov r9d, [rbx+16]
    jmp cg_fail
.nd_ok:
    mov r13d, [r12+8]             ; จำนวนอาร์กิวเมนต์ที่ต้องการ
    xor r14d, r14d
    mov rdi, [rbx+24]
.cnt:
    test rdi, rdi
    jz .cnt_done
    inc r14d
    mov rdi, [rdi+56]
    jmp .cnt
.cnt_done:
    cmp r14d, r13d
    je .argsok
    mov eax, [rbx+4]
    mov [cg_cur_line], eax
    lea rsi, [e_bi_args]
    mov r8, [rbx+8]
    mov r9d, [rbx+16]
    jmp cg_fail
.argsok:
    emit 'if ARCH <> 0',10,'  err ',39
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_slice
    emit ' is only available on x86-64 for now',39,10,'end if',10
    mov rax, [r12+16]
    cmp rax, 0
    je .swap
    cmp rax, 1
    je .wipe
    cmp rax, 2
    je .exit
    cmp rax, 3
    je .random
    cmp r13d, 2
    jne .ev_gen
    call cg_bi_fast2              ; 2 อาร์กิวเมนต์ : ไม่ต้อง push/pop ถ้าตัวที่สองเป็นค่าคงที่/ตัวแปร ; shift ด้วยค่าคงที่ = คำสั่งเดียว
    test eax, eax
    jnz .yes
.ev_gen:
    mov r14, [rbx+24]
.ev:
    test r14, r14
    jz .ev_done
    mov rdi, r14
    call cg_value
    mov rdi, r14
    call cg_lconv
    emit '  push rax',10
    mov r14, [r14+56]
    jmp .ev
.ev_done:
    test r13d, r13d
    jz .snip
    cmp r13d, 4
    jne .p3
    emit '  pop r8',10
.p3:
    cmp r13d, 3
    jb .p2
    emit '  pop rdx',10
.p2:
    cmp r13d, 2
    jb .p1
    emit '  pop rcx',10
.p1:
    emit '  pop rax',10
.snip:
    call cg_new_label              ; label ใหม่ทุกครั้งที่ใช้คำสั่ง -> label ย่อย (.x) ในโค้ดแพ็กเกจไม่ชนกันเมื่อเรียกซ้ำ
    call cg_lab
    mov rsi, [r12+16]
    call print_str
    jmp .yes
.swap:                            ; swap(a, b) : สลับค่าของตัวแปรสองตัว (ต้องเป็นชื่อตัวแปร ไม่ใช่ con)
    mov r12, [rbx+24]
    mov r13, [r12+56]
    cmp dword [r12], N_IDENT
    jne .swap_bad
    cmp dword [r13], N_IDENT
    je .swap_ok
.swap_bad:
    mov eax, [rbx+4]
    mov [cg_cur_line], eax
    lea rsi, [e_bi_swap]
    mov r8, [rbx+8]
    mov r9d, [rbx+16]
    jmp cg_fail
.swap_ok:
    emit '  ir_load '
    mov rsi, [r12+8]
    mov edx, [r12+16]
    xor ecx, ecx
    call cg_ref
    emit 10,'  ir_loadb '
    mov rsi, [r13+8]
    mov edx, [r13+16]
    xor ecx, ecx
    call cg_ref
    emit 10,'  ir_store_b '
    mov rsi, [r12+8]
    mov edx, [r12+16]
    mov ecx, 1
    call cg_ref
    emit 10,'  ir_store '
    mov rsi, [r13+8]
    mov edx, [r13+16]
    mov ecx, 1
    call cg_ref
    emit 10,'  ir_zero',10
    jmp .yes
.wipe:                            ; wipe(var) : เขียนศูนย์ทับทั้งช่อง 64 ไบต์ (ล้างความลับออกจากหน่วยความจำ) ; ต้องเป็นชื่อตัวแปร ไม่ใช่ con
    mov r12, [rbx+24]
    cmp dword [r12], N_IDENT
    je .wipe_ok
    mov eax, [rbx+4]
    mov [cg_cur_line], eax
    lea rsi, [e_bi_wipe]
    mov r8, [rbx+8]
    mov r9d, [rbx+16]
    jmp cg_fail
.wipe_ok:
    emit '  ir_zero',10
    xor r13d, r13d
.wipe_l:
    emit '  ir_store '
    mov rsi, [r12+8]
    mov edx, [r12+16]
    mov ecx, 1
    call cg_ref
    emit '+'
    mov eax, r13d
    shl eax, 3
    call print_num
    emit 10
    inc r13d
    cmp r13d, SLOT_VALUES
    jb .wipe_l
    jmp .yes
.exit:                            ; exit(code) : จบโปรแกรมทันที (ต้องมี in:os)
    cmp dword [cg_use_os], 0
    jne .exit_ok
    mov eax, [rbx+4]
    mov [cg_cur_line], eax
    lea rsi, [e_exit_os]
    xor r8d, r8d
    xor r9d, r9d
    jmp cg_fail
.exit_ok:
    mov rdi, [rbx+24]
    call cg_value
    emit 'if TARGET = 1',10,'  mov ecx, eax',10,'  and rsp, -16',10,'  sub rsp, 48',10,'  call [ExitProcess]',10
    emit 'else if TARGET = 2',10,'  mov edi, eax',10,'  mov eax, 231',10,'  syscall',10
    emit 'else',10,'  hlt',10,'end if',10
    jmp .yes
.random:                          ; random() : เลขสุ่มจากฮาร์ดแวร์ (rdrand) ลองซ้ำ 16 ครั้ง ไม่ได้ -> หยุดพร้อมข้อความ (ไม่คืนเลขที่ไม่สุ่ม)
    call cg_new_label
    mov r12d, eax
    call cg_new_label
    mov r13d, eax
    emit '  mov ecx, 16',10
    mov eax, r12d
    call cg_lab
    emit '  rdrand rax',10,'  jc '
    mov eax, r13d
    call cg_pl
    call print_nl
    emit '  dec ecx',10,'  jnz '
    mov eax, r12d
    call cg_pl
    call print_nl
    emit '  jmp _aeloxis_rng',10
    mov eax, r13d
    call cg_lab
    jmp .yes

.yes:
    mov eax, 1
    jmp .out
.no:
    xor eax, eax
.out:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret


; ---------------------------------------------------------------
; cg_asm(rdi = N_ASMBLOCK) : asm64x: { ... }  (ต้องมี in:cpu)
;   ส่งทีละบรรทัดลงไฟล์ asm ตรง ๆ ; ตัด # คอมเมนต์ ; $ชื่อ = ป้ายของตัวแปร (เช่น mov rax, [$a]) ;
;   ปฏิเสธคำที่เปลี่ยนวิธีประกอบไฟล์ (include, format, macro, ...) และเครื่องหมาย =
; ---------------------------------------------------------------
cg_asm:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    mov eax, [rbx+4]
    mov [cg_cur_line], eax
    cmp qword [rbx+24], 0
    je .v64
    lea rsi, [e_asm86]
    xor r8d, r8d
    xor r9d, r9d
    call cg_fail
.v64:
    cmp dword [cg_use_cpu], 0
    jne .ok
    lea rsi, [e_asm_cpu]
    xor r8d, r8d
    xor r9d, r9d
    call cg_fail
.ok:
    emit 'if ARCH <> 0',10,'  err ',39,'asm64x is x86-64 assembly: it only works when building for x86-64',39,10,'end if',10
    mov r12, [rbx+8]
    mov r13, r12
    add r13, [rbx+16]
.line:
    cmp r12, r13
    jae .done
    mov r14, r12
.eol:
    cmp r14, r13
    jae .eolx
    cmp byte [r14], 10
    je .eolx
    inc r14
    jmp .eol
.eolx:
    mov r15, r12
.cut:
    cmp r15, r14
    jae .cutx
    cmp byte [r15], '#'
    je .cutx
    inc r15
    jmp .cut
.cutx:
    mov rbx, r12                  ; rbx = ต้นบรรทัด (ตัดช่องว่างหน้า-หลัง)
.lt:
    cmp rbx, r15
    jae .next
    movzx eax, byte [rbx]
    cmp al, ' '
    je .lt1
    cmp al, 9
    je .lt1
    cmp al, 13
    jne .rt
.lt1:
    inc rbx
    jmp .lt
.rt:
    movzx eax, byte [r15-1]
    cmp al, ' '
    je .rt1
    cmp al, 9
    je .rt1
    cmp al, 13
    jne .chk
.rt1:
    dec r15
    cmp r15, rbx
    ja .rt
    jmp .next
.chk:                             ; ตรวจคำต้องห้ามและ '='
    mov r12, rbx
.cs:
    cmp r12, r15
    jae .emit
    movzx eax, byte [r12]
    cmp al, '='
    jne .c1
    lea rsi, [e_asm_deny]
    lea r8, [asm_eq_txt]
    mov r9d, 1
    call cg_fail
.c1:
    cmp al, '0'
    jb .c2
    cmp al, '9'
    ja .c2
.numskip:                         ; ตัวเลข (รวม 0x..) ข้ามทั้งก้อน
    inc r12
    cmp r12, r15
    jae .emit
    movzx eax, byte [r12]
    call asm_is_idc
    test eax, eax
    jnz .numskip
    jmp .cs
.c2:
    call asm_is_ids
    test eax, eax
    jnz .word
    inc r12
    jmp .cs
.word:
    mov rsi, r12
.wl:
    inc r12
    cmp r12, r15
    jae .wd
    movzx eax, byte [r12]
    call asm_is_idc
    test eax, eax
    jnz .wl
.wd:
    mov ecx, r12d
    sub ecx, esi
    push rsi
    push rcx
    call asm_denied
    pop rcx
    pop rsi
    test eax, eax
    jz .cs
    mov r8, rsi
    mov r9d, ecx
    lea rsi, [e_asm_deny]
    call cg_fail
.emit:
    mov r12, rbx
.el:
    cmp r12, r15
    jae .eout
    movzx eax, byte [r12]
    cmp al, '$'
    jne .plain
    lea rcx, [r12+1]
    cmp rcx, r15
    jae .plain
    movzx eax, byte [rcx]
    call asm_is_ids
    test eax, eax
    jz .plain
    mov rdx, rcx                  ; $ชื่อ -> ป้ายของตัวแปร
.vl:
    inc rdx
    cmp rdx, r15
    jae .vd
    movzx eax, byte [rdx]
    call asm_is_idc
    test eax, eax
    jnz .vl
.vd:
    sub rdx, rcx                  ; ความยาวชื่อ
    push rbx
    push r14
    push r15
    push rcx
    push rdx
    mov rsi, rcx
    xor ecx, ecx
    call cg_ref
    pop rdx
    pop rcx
    pop r15
    pop r14
    pop rbx
    lea r12, [rcx+rdx]
    jmp .el
.plain:
    mov rsi, r12
    mov edx, 1
    call print_slice
    inc r12
    jmp .el
.eout:
    call print_nl
.next:
    lea r12, [r14+1]
    jmp .line
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; al = ตัวอักษร -> eax=1 ถ้าเป็นตัวเริ่มชื่อ (a-z A-Z _ .)
asm_is_ids:
    cmp al, '_'
    je .y
    cmp al, '.'
    je .y
    or al, 0x20
    cmp al, 'a'
    jb .n
    cmp al, 'z'
    ja .n
.y:
    mov eax, 1
    ret
.n:
    xor eax, eax
    ret
; al = ตัวอักษร -> eax=1 ถ้าเป็นส่วนของชื่อ (เพิ่มตัวเลข)
asm_is_idc:
    cmp al, '0'
    jb .nd
    cmp al, '9'
    ja .nd
    mov eax, 1
    ret
.nd:
    jmp asm_is_ids

; asm_denied(rsi=คำ, ecx=ความยาว) -> eax=1 ถ้าอยู่ใน denylist (ไม่สนตัวพิมพ์)
asm_denied:
    push rbx
    lea rbx, [asm_deny_tab]
.nx:
    cmp byte [rbx], 0
    je .no
    xor edx, edx
.cm:
    cmp edx, ecx
    jae .endw
    movzx eax, byte [rsi+rdx]
    cmp al, 'A'
    jb .lc
    cmp al, 'Z'
    ja .lc
    or al, 0x20
.lc:
    cmp al, [rbx+rdx]
    jne .skip
    inc edx
    jmp .cm
.endw:
    cmp byte [rbx+rdx], 0
    jne .skip
    mov eax, 1
    pop rbx
    ret
.skip:
    cmp byte [rbx], 0
    je .sk2
    inc rbx
    jmp .skip
.sk2:
    inc rbx
    jmp .nx
.no:
    xor eax, eax
    pop rbx
    ret

; ---------------------------------------------------------------
; cg_print(rdi = CALL) : print(a, "text", b + 1, ...)   ต้องมี in:os
;   ข้อความ "..." พิมพ์ตรง ๆ ; นิพจน์อื่นพิมพ์เป็นเลขฐาน 10 (มีเครื่องหมาย) ; คั่นด้วยช่องว่าง ; ปิดท้ายด้วยขึ้นบรรทัดใหม่
; ---------------------------------------------------------------
cg_print:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    cmp dword [cg_use_os], 0
    jne .os_ok
    mov eax, [rbx+4]
    mov [cg_cur_line], eax
    lea rsi, [e_print_os]
    xor r8d, r8d
    xor r9d, r9d
    jmp cg_fail
.os_ok:
    mov r12, [rbx+24]
    xor r13d, r13d                ; ตัวที่เท่าไร (ไว้ใส่ช่องว่างคั่น)
.arg:
    test r12, r12
    jz .endl
    test r13d, r13d
    jz .nosp
    mov eax, ' '
    call cg_print_byte
.nosp:
    inc r13d
    cmp dword [r12], N_STR
    je .str
    mov rdi, r12
    call cg_sv_class              ; ตัวแปร/ผลลัพธ์ที่เป็นข้อความ -> พิมพ์เป็นข้อความ
    test eax, eax
    jz .numarg
    mov rdi, r12
    call cg_value
    mov dword [cg_use_str], 1
    emit '  ir_puts',10
    jmp .next
.numarg:
    mov rdi, r12
    call cg_value
    mov rdi, r12
    call cg_isf
    test eax, eax
    jnz .fltarg
    emit '  ir_putnum',10
    jmp .next
.fltarg:
    mov dword [cg_use_fp], 1
    emit '  call _aeloxis_print_f',10
    jmp .next
.str:
    call cg_new_label
    mov ebx, eax                  ; ebx = id ของข้อความ (CALL ไม่ต้องใช้แล้วหลังอ่านอาร์กิวเมนต์แรก)
    emit '  ir_jmp Q'
    mov eax, ebx
    call print_num
    call print_nl
    mov eax, ebx
    call cg_pp
    emit ': db '
    mov rsi, [r12+8]
    mov edx, [r12+16]
    call cg_str_bytes
    emit 10,'Z'                   ; Z<n> = จบข้อความจริง (ก่อนเว้นให้ตรงแนว) ใช้คิดความยาว
    mov eax, ebx
    call print_num
    emit ':',10,'  ir_align',10,'Q'
    mov eax, ebx
    call print_num
    emit ':',10,'  ir_write P'
    mov eax, ebx
    call print_num
    emit ', Z'
    mov eax, ebx
    call print_num
    emit ' - P'
    mov eax, ebx
    call print_num
    emit 10
.next:
    mov r12, [r12+56]
    jmp .arg
.endl:
    mov eax, 10
    call cg_print_byte
    pop r13
    pop r12
    pop rbx
    ret

; cg_print_byte(eax = ไบต์) : พิมพ์ไบต์เดียวออก stdout ตอนรัน
cg_print_byte:
    push rbx
    mov ebx, eax
    call cg_new_label
    push rax
    emit '  ir_jmp Q'
    pop rax
    push rax
    call print_num
    call print_nl
    pop rax
    push rax
    call cg_pp
    emit ': db '
    mov eax, ebx
    call print_num
    emit 10,'  ir_align',10,'Q'
    pop rax
    push rax
    call print_num
    emit ':',10,'  ir_write P'
    pop rax
    push rax
    call print_num
    emit ', 1',10
    pop rax
    pop rbx
    ret

; cg_store(rdi=name ptr, esi=len, edx=index, r8d=mode ของ cg_ref) : mov [slot+8*index], rax
cg_store:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r12d, esi
    mov r13d, edx
    mov r14d, r8d
    test r13d, r13d
    jnz .st_mem
    cmp r14d, 1
    jne .st_mem
    mov rsi, rbx
    mov edx, r12d
    xor ecx, ecx
    call cg_pr_name
    test eax, eax
    js .st_mem
    lea rcx, [cg_pr_isx]
    cmp dword [rcx+rax*4], 0
    je .st_gpr
    mov rcx, [core_out_len]       ; the value was just made by a float tree : it is still in xmm0, move it register to register
    cmp rcx, [cg_fx_pos]
    jne .st_gpr
    push rax
    emit '  ir_xmovr '
    pop rax
    add eax, 10
    call print_num
    emit ', 0',10
    jmp .st_out
.st_gpr:
    lea rdx, [po_rst]
    lea r8, [po_a2xr]
    call cg_pr_op
    jmp .st_out
.st_mem:
    emit '  ir_store '
    mov rsi, rbx
    mov edx, r12d
    mov ecx, r14d
    call cg_ref
    emit '+'
    mov eax, r13d
    shl eax, 3
    call print_num
    emit 10
.st_out:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ---- |...| : ฐาน 2 (ปกติ) หรือฐาน 16 (ขึ้นต้นด้วย 0x เช่น |0x48 FF C0|) ----
; mc_prep(rsi,ecx) -> eax=1 ถ้าเป็นฐาน 16 (rsi,ecx เลื่อนข้าม "0x"), eax=0 ฐาน 2 (rsi,ecx เหมือนเดิม)
mc_prep:
    mov r10, rsi
    mov r11d, ecx
.s:
    test ecx, ecx
    jz .no
    mov al, [rsi]
    cmp al, '|'
    je .adv
    cmp al, ' '
    je .adv
    cmp al, 9
    je .adv
    cmp al, '0'
    jne .no
    cmp ecx, 2
    jb .no
    mov al, [rsi+1]
    or al, 20h
    cmp al, 'x'
    jne .no
    add rsi, 2
    sub ecx, 2
    mov eax, 1
    ret
.adv:
    inc rsi
    dec ecx
    jmp .s
.no:
    mov rsi, r10
    mov ecx, r11d
    xor eax, eax
    ret

; mc_hexval(eax=ตัวอักษร) -> eax = 0..15 หรือ -1
mc_hexval:
    cmp eax, '0'
    jb .no
    cmp eax, '9'
    jbe .d
    or eax, 20h
    cmp eax, 'a'
    jb .no
    cmp eax, 'f'
    ja .no
    sub eax, 'a' - 10
    ret
.d:
    sub eax, '0'
    ret
.no:
    mov eax, -1
    ret

; mc_print_hex(rsi,ecx) : พิมพ์เฉพาะตัวเลขฐาน 16 ในช่วงนี้
mc_print_hex:
.l:
    test ecx, ecx
    jz .e
    movzx eax, byte [rsi]
    call mc_hexval
    cmp eax, -1
    je .sk
    push rsi
    push rcx
    mov edx, 1
    call print_slice
    pop rcx
    pop rsi
.sk:
    inc rsi
    dec ecx
    jmp .l
.e:
    ret

; cg_send(rdi=CALL node)
cg_send:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    mov r12, [rbx+24]            ; arg แรก = ปลายทาง
    test r12, r12
    jz .done
    xor r13d, r13d               ; index ของข้อมูล
    mov r14, [r12+56]
    cmp dword [r12], N_EMPTY
    je .stream
.to_var:
    test r14, r14
    jz .done
    cmp dword [r12], N_IDENT
    jne .done
    cmp r13d, SLOT_VALUES              ; ช่องตัวแปรจุได้ SLOT_VALUES ค่า : เกินแล้วจะไปทับตัวแปรอื่น -> ห้าม
    jb .slot_ok
    mov eax, [r14+4]
    mov [cg_cur_line], eax
    lea rsi, [e_lim_slot]
    mov r8, [r12+8]
    mov r9d, [r12+16]
    jmp cg_fail
.slot_ok:
    mov rdi, r14
    call cg_value
    mov rdi, [r12+8]
    mov esi, [r12+16]
    mov edx, r13d
    mov r8d, 1
    call cg_store
    inc r13d
    mov r14, [r14+56]
    jmp .to_var

.stream:
    ; ส่งข้อมูลต่อท้ายใน output ตรงตำแหน่งนี้ (ข้ามด้วย jmp ไม่ให้ถูกรันเป็นโค้ด)
    call cg_new_label
    mov r15d, eax
    emit '  ir_jmp '
    mov eax, r15d
    call cg_pl
    call print_nl
.st_loop:
    test r14, r14
    jz .st_end
    mov eax, [r14]
    cmp eax, N_NUM
    jne .st_str
    emit '  db '
    mov rsi, [r14+8]
    mov edx, [r14+16]
    call print_slice
    call print_nl
    jmp .st_next
.st_str:
    cmp eax, N_STR
    je .st_str_ok
    mov eax, [r14+4]
    mov [cg_cur_line], eax
    lea rsi, [e_send_val]
    xor r8d, r8d
    xor r9d, r9d
    jmp cg_fail
.st_str_ok:
    emit '  db '
    mov rsi, [r14+8]
    mov edx, [r14+16]
    call cg_str_bytes
    emit 10
.st_next:
    mov r14, [r14+56]
    jmp .st_loop
.st_end:
    mov eax, r15d
    call cg_pl
    emit ':',10
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ---------------------------------------------------------------
; statements
; ---------------------------------------------------------------
; cg_loop_push(eax = continue label, edx = break label)
cg_loop_push:
    inc dword [cg_loops_seen]
    mov ecx, [cg_loop_depth]
    cmp ecx, LOOP_MAX
    jae .full
    lea rsi, [cg_loop_cont]
    mov [rsi+rcx*4], eax
    lea rsi, [cg_loop_brk]
    mov [rsi+rcx*4], edx
    lea rsi, [cg_loop_pd]
    mov eax, [cg_prot_depth]
    mov [rsi+rcx*4], eax
    inc dword [cg_loop_depth]
    ret
.full:
    lea rsi, [e_lim_loop]
    xor r8d, r8d
    xor r9d, r9d
    jmp cg_fail

; cg_test_jz(eax = label id) : test rax,rax ; jz L<id>
cg_test_jz:
    push rax
    emit '  ir_jz '
    pop rax
    call cg_pl
    call print_nl
    ret

; cg_jmp(eax = label id)
cg_jmp:
    push rax
    emit '  ir_jmp '
    pop rax
    call cg_pl
    call print_nl
    ret

; cg_lab(eax = label id) : L<id>:
cg_lab:
    call cg_pl
    emit ':',10
    ret

; cg_cond(rdi = นิพจน์เงื่อนไข, eax = ป้ายที่จะกระโดดไปเมื่อเท็จ)
;   ถ้าเงื่อนไขเป็นค่าคงที่ (optimizer) : จริง -> ไม่ปล่อยอะไรเลย ; เท็จ -> กระโดดตรง ; ไม่งั้นคำนวณแล้ว test/jz ตามปกติ
;   (ยังปล่อยตัว body ไว้เสมอ เพื่อให้การประกาศตัวแปร/ฟังก์ชันในบล็อกยังทำงานตามเดิม)
cg_cond:
    push rbx
    push r12
    push r13
    mov ebx, eax
    mov r12, rdi
    call opt_const
    test eax, eax
    jz .gen
    test rdx, rdx
    jnz .out
    mov eax, ebx
    call cg_jmp
    jmp .out
.gen:
    cmp dword [cg_noopt], 0
    jne .plain
    test dword [cg_off], 256
    jnz .plain
    test r12, r12
    jz .plain
    cmp dword [r12], N_BINOP          ; a < b  ฯลฯ : เปรียบเทียบแล้วกระโดดเลย (cmp + jcc) ไม่ต้องสร้างค่า 0/1 ก่อน
    jne .plain
    mov r13, [r12+8]
    lea rax, [r13-OP_EQEQ]
    cmp rax, 5
    ja .plain
    mov rdi, r12
    call cg_isfop                     ; เปรียบเทียบ float : สร้างค่า 0/1 แล้วทดสอบ
    test eax, eax
    jnz .plain
    mov rdi, [r12+16]
    call cg_value
    mov rdi, [r12+24]
    call cg_simple_rcx
    test eax, eax
    jnz .have
    emit '  ir_push',10
    mov rdi, [r12+24]
    call cg_value
    emit '  ir_popb',10
.have:
    cmp r13, OP_EQEQ
    jne .c1
    emit '  ir_jf_eq '
    jmp .cj
.c1:
    cmp r13, OP_NEQ
    jne .c2
    emit '  ir_jf_ne '
    jmp .cj
.c2:
    cmp r13, OP_GT
    jne .c3
    emit '  ir_jf_gt '
    jmp .cj
.c3:
    cmp r13, OP_LT
    jne .c4
    emit '  ir_jf_lt '
    jmp .cj
.c4:
    cmp r13, OP_GE
    jne .c5
    emit '  ir_jf_ge '
    jmp .cj
.c5:
    emit '  ir_jf_le '
.cj:
    mov eax, ebx
    call cg_pl
    call print_nl
    jmp .out
.plain:
    mov rdi, r12
    call cg_value
    mov eax, ebx
    call cg_test_jz
.out:
    pop r13
    pop r12
    pop rbx
    ret

cg_if:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    call cg_new_label
    mov r12d, eax                 ; end
    call cg_new_label
    mov r13d, eax                 ; next
    mov rdi, [rbx+8]
    mov eax, r13d
    call cg_cond
    mov rdi, [rbx+48]
    call cg_stmts
    mov eax, r12d
    call cg_jmp
    mov eax, r13d
    call cg_lab
    mov r14, [rbx+32]
.elif:
    test r14, r14
    jz .else
    call cg_new_label
    mov r13d, eax
    mov rdi, [r14+8]
    mov eax, r13d
    call cg_cond
    mov rdi, [r14+48]
    call cg_stmts
    mov eax, r12d
    call cg_jmp
    mov eax, r13d
    call cg_lab
    mov r14, [r14+56]
    jmp .elif
.else:
    mov rdi, [rbx+40]
    call cg_stmts
    mov eax, r12d
    call cg_lab
    pop r14
    pop r13
    pop r12
    pop rbx
    ret


; ===================================================================
;  Register promotion : ตัวแปรที่ใช้ในลูป (ที่ไม่มีการเรียกฟังก์ชัน) ถูกเก็บใน register ตลอดลูป
;  (โหลดครั้งเดียวก่อนเข้าลูป เขียนกลับตอนออก) -> ไม่ต้องอ่าน/เขียน RAM ทุกรอบ
;  x86-64 : rbx r12 r13 r14 r15   ;  ARCH อื่น : ใช้ช่องหน่วยความจำ _aeloxis_rv (ผลลัพธ์เหมือนเดิม)
; ===================================================================
PR_N = 5

; cg_pr_find(rdi = symbol) -> eax = เลข register หรือ -1
cg_pr_find:
    xor eax, eax
    lea rcx, [cg_pr_sym]
.l:
    cmp rdi, [rcx+rax*8]
    je .y
    inc eax
    cmp eax, PR_N
    jb .l
    mov eax, -1
.y:
    ret

; cg_pr_name(rsi = ชื่อ, edx = ความยาว, ecx = 0 ปกติ / 2 global) -> eax = เลข register หรือ -1
cg_pr_name:
    cmp dword [cg_pr_active], 0
    je .no
    cmp ecx, 2
    jne .lk
    call cg_find_global
    jmp .got
.lk:
    call cg_lookup
.got:
    test rax, rax
    jz .no
    mov rdi, rax
    jmp cg_pr_find
.no:
    mov eax, -1
    ret

; cg_pr_note(rsi = ชื่อ, edx = ยาว, ecx = mode, r8d = น้ำหนัก, r9d = 1 ถ้าเขียน)
cg_pr_note:
    push rbx
    push r12
    push r13
    mov r12d, r8d
    mov r13d, r9d
    cmp ecx, 2
    jne .lk
    call cg_find_global
    jmp .got
.lk:
    call cg_lookup
.got:
    test rax, rax
    jz .done                      ; a name not declared yet (a loop-local `scr`): it just stays in memory, the loop can still be promoted
    mov rbx, rax
    cmp dword [rbx+24], 2
    je .bad
    test r13d, r13d
    jz .nc
    test dword [rbx+12], 1
    jnz .bad
.nc:
    mov rdi, rbx
    call cg_pr_find
    test eax, eax
    jns .done
    mov ecx, [cg_pc_n]
    xor eax, eax
    lea rdx, [cg_pc_sym]
.f:
    cmp eax, ecx
    jae .new
    cmp rbx, [rdx+rax*8]
    je .have
    inc eax
    jmp .f
.new:
    cmp ecx, 16
    jae .done
    mov [rdx+rcx*8], rbx
    lea rdx, [cg_pc_w]
    mov dword [rdx+rcx*4], 0
    lea rdx, [cg_pc_d]
    mov dword [rdx+rcx*4], 0
    inc dword [cg_pc_n]
    mov eax, ecx
.have:
    lea rdx, [cg_pc_w]
    mov ecx, [rdx+rax*4]
    add ecx, r12d
    cmp ecx, 0x10000000
    jbe .wok
    mov ecx, 0x10000000
.wok:
    mov [rdx+rax*4], ecx
    lea rdx, [cg_pc_d]
    or [rdx+rax*4], r13d
    jmp .done
.bad:
    mov dword [cg_pr_bad], 1
.done:
    pop r13
    pop r12
    pop rbx
    ret

; cg_pr_w8(esi = น้ำหนัก) -> esi = น้ำหนัก * 8 (มีเพดาน)
cg_pr_w8:
    shl esi, 3
    cmp esi, 0x1000000
    jbe .o
    mov esi, 0x1000000
.o:
    ret

; cg_pr_op(eax = register, rdx = text for a general register, r8 = text for an xmm-resident float variable) : "<op> <n>" + newline
cg_pr_op_nonl:
    push rbx
    mov eax, eax                  ; (the upper half may hold anything)
    mov ebx, eax
    lea rcx, [cg_pr_isx]
    cmp dword [rcx+rax*4], 0
    je .i
    mov rsi, r8
    call print_str
    lea eax, [rbx+10]
    jmp .n
.i:
    mov rsi, rdx
    call print_str
    mov eax, ebx
.n:
    call print_num
    pop rbx
    ret
cg_pr_op:
    call cg_pr_op_nonl
    jmp print_nl

; cg_pr_pure_f(rsi = name, ecx = length) -> eax = 1 for the in:math commands that only use rax / xmm0 / xmm1 (no call, no promoted register)
cg_pr_pure_f:
    push rbx
    push r12
    push r13
    mov rbx, rsi
    mov r13d, ecx
    lea r12, [pr_fwl]
.l:
    mov rdx, [r12]
    test rdx, rdx
    jz .no
    mov rsi, rbx
    mov ecx, r13d
    call str_eq_slice
    test eax, eax
    jnz .yes
    add r12, 8
    jmp .l
.yes:
    mov eax, 1
    jmp .o
.no:
    xor eax, eax
.o:
    pop r13
    pop r12
    pop rbx
    ret

; cg_pr_scan_expr(rdi = node, esi = น้ำหนัก)
cg_pr_scan_expr:
    test rdi, rdi
    jz .ret
    cmp dword [cg_pr_bad], 0
    jne .ret
    push rbx
    push r12
    mov rbx, rdi
    mov r12d, esi
    mov eax, [rbx]
    cmp eax, N_NUM
    je .ok
    cmp eax, N_STR
    je .ok
    cmp eax, N_IDENT
    jne .n1
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    xor ecx, ecx
    mov r8d, r12d
    xor r9d, r9d
    call cg_pr_note
    jmp .ok
.n1:
    cmp eax, N_BINOP
    jne .n2
    mov rdi, [rbx+16]
    mov esi, r12d
    call cg_pr_scan_expr
    mov rdi, [rbx+24]
    mov esi, r12d
    call cg_pr_scan_expr
    jmp .ok
.n2:
    cmp eax, N_CALL
    je .call
    cmp eax, N_UNARY
    jne .bad
    mov rdi, [rbx+16]
    mov esi, r12d
    call cg_pr_scan_expr
    jmp .ok
.call:
    mov rdi, rbx
    call cg_inline_try            ; a call of a small function is rewritten into its expression : scan that instead
    test eax, eax
    jz .callold
    mov rdi, rbx
    mov esi, r12d
    call cg_pr_scan_expr
    jmp .ok
.callold:                         ; คำสั่งสำเร็จรูปแบบบริสุทธิ์ (band bxor shl shr min max abs ...) ใช้แค่ rax rcx rdx r8 : ไม่ชนกับ register ที่เก็บตัวแปร
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    call cg_find_func
    test rax, rax
    jnz .bad                      ; ฟังก์ชันของผู้ใช้ : ไม่แตะ
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    call cg_bi_find
    test rax, rax
    jnz .have
    mov rsi, [rbx+8]              ; in:math float commands that are one SSE instruction (rax, xmm0, xmm1 only)
    mov ecx, [rbx+16]
    call cg_pr_pure_f
    test eax, eax
    jz .bad
    mov rbx, [rbx+24]
    jmp .cargs
.have:
    cmp dword [rax+24], 0         ; ต้องไม่ใช้ in:cpu/time/os  (in:mem = 3 : peek poke peekq pokeq alloc ... use only rax rcx rdx r8 rdi, no call : allowed)
    je .okcls
    cmp dword [rax+24], 3
    jne .bad
.okcls:
    cmp qword [rax+16], 3         ; swap/wipe/exit/random เป็นกรณีพิเศษ
    jbe .bad
    mov rbx, [rbx+24]
.cargs:
    test rbx, rbx
    jz .ok
    cmp dword [cg_pr_bad], 0
    jne .ok
    mov rdi, rbx
    mov esi, r12d
    call cg_pr_scan_expr
    mov rbx, [rbx+56]
    jmp .cargs
.bad:
    mov dword [cg_pr_bad], 1
.ok:
    pop r12
    pop rbx
.ret:
    ret

cg_jo_chk:                        ; in:checked : overflow check after inc / dec
    cmp dword [cg_checked], 0
    je .r
    emit '  ir_jo',10
.r:
    ret

; cg_bi_find(rsi = ชื่อ, ecx = ยาว) -> rax = แถวใน bi_table หรือ 0
cg_bi_find:
    push rbx
    push r12
    push r13
    mov rbx, rsi
    mov r13d, ecx
    lea r12, [bi_table]
.l:
    mov rdx, [r12]
    test rdx, rdx
    jz .no
    mov rsi, rbx
    mov ecx, r13d
    call str_eq_slice
    test eax, eax
    jnz .y
    add r12, 32
    jmp .l
.y:
    mov rax, r12
    jmp .o
.no:
    xor eax, eax
.o:
    pop r13
    pop r12
    pop rbx
    ret

; cg_pr_scan_stmts(rdi = รายการคำสั่ง, esi = น้ำหนัก)
cg_pr_scan_stmts:
    push rbx
    push r12
    mov rbx, rdi
    mov r12d, esi
.l:
    test rbx, rbx
    jz .d
    cmp dword [cg_pr_bad], 0
    jne .d
    mov rdi, rbx
    mov esi, r12d
    call cg_pr_scan_stmt
    mov rbx, [rbx+56]
    jmp .l
.d:
    pop r12
    pop rbx
    ret

; cg_pr_scan_stmt(rdi = node, esi = น้ำหนัก)
cg_pr_scan_stmt:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12d, esi
    mov eax, [rbx]
    cmp eax, N_VARDECL
    jne .s1
    test dword [rbx+32], not 4    ; `scr` (a local of the loop body) is fine; pub/con/ghost are not
    jnz .bad
    cmp qword [rbx+48], 0
    jne .bad
    mov rdi, [rbx+24]
    test rdi, rdi
    jz .bad
    mov esi, r12d
    call cg_pr_scan_expr
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    xor ecx, ecx
    mov r8d, r12d
    mov r9d, 1
    call cg_pr_note
    jmp .out
.s1:
    cmp eax, N_INCDEC
    jne .s2
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    xor ecx, ecx
    mov r8d, r12d
    mov r9d, 1
    call cg_pr_note
    jmp .out
.s2:
    cmp eax, N_IF
    jne .s3
    mov rdi, [rbx+8]
    mov esi, r12d
    call cg_pr_scan_expr
    mov rdi, [rbx+48]
    mov esi, r12d
    call cg_pr_scan_stmts
    mov r13, [rbx+32]
.el:
    test r13, r13
    jz .els
    mov rdi, [r13+8]
    mov esi, r12d
    call cg_pr_scan_expr
    mov rdi, [r13+48]
    mov esi, r12d
    call cg_pr_scan_stmts
    mov r13, [r13+56]
    jmp .el
.els:
    mov rdi, [rbx+40]
    mov esi, r12d
    call cg_pr_scan_stmts
    jmp .out
.s3:
    cmp eax, N_WHILE
    jne .s4
    mov esi, r12d
    call cg_pr_w8
    mov r12d, esi
    mov rdi, [rbx+8]
    call cg_pr_scan_expr
    mov rdi, [rbx+48]
    mov esi, r12d
    call cg_pr_scan_stmts
    jmp .out
.s4:
    cmp eax, N_FOR
    jne .s5
    mov rdi, [rbx+24]
    mov esi, r12d
    call cg_pr_scan_expr
    mov esi, r12d
    call cg_pr_w8
    mov r12d, esi
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    mov ecx, 2
    mov r8d, r12d
    mov r9d, 1
    call cg_pr_note
    mov rdi, [rbx+32]
    mov esi, r12d
    call cg_pr_scan_expr
    mov rdi, [rbx+48]
    mov esi, r12d
    call cg_pr_scan_stmts
    jmp .out
.s5:
    cmp eax, N_BREAK
    je .out
    cmp eax, N_CONTINUE
    je .out
    cmp eax, N_EXPRSTMT           ; pokeq(a, i, v) ... : a call statement (cg_pr_scan_expr says if the call is safe)
    jne .bad
    mov rdi, [rbx+8]
    test rdi, rdi
    jz .out
    mov esi, r12d
    call cg_pr_scan_expr
    jmp .out
.bad:
    mov dword [cg_pr_bad], 1
.out:
    pop r13
    pop r12
    pop rbx
    ret

; cg_promo_begin(rdi = node ลูป) -> eax = bitmask ของ register ที่เพิ่งถูกใช้ (ปล่อย ir_rin ให้เรียบร้อย)
cg_promo_begin:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    xor r15d, r15d
    cmp dword [cg_noopt], 0
    jne .none
    test dword [cg_off], 32
    jnz .none
    mov dword [cg_pc_n], 0
    mov dword [cg_pr_bad], 0
    mov rdi, rbx
    mov esi, 1
    call cg_pr_scan_stmt
    cmp dword [cg_pr_bad], 0
    jne .none
    xor r13d, r13d                  ; จำนวนที่เลือกแล้ว
.pick:
    cmp r13d, PR_N
    jae .none
    ; หา register ว่าง
    xor r14d, r14d
    lea rcx, [cg_pr_sym]
.fr:
    cmp r14d, PR_N
    jae .none
    cmp qword [rcx+r14*8], 0
    je .got_free
    inc r14d
    jmp .fr
.got_free:
    ; หาตัวแปรที่น้ำหนักมากสุด (>= 2)
    xor r12d, r12d
    mov ecx, [cg_pc_n]
    xor edx, edx
    mov r8d, 1                      ; น้ำหนักต่ำสุดที่ยอมรับ - 1
    mov r9d, -1
    lea r10, [cg_pc_w]
.bw:
    cmp edx, ecx
    jae .bw_done
    mov eax, [r10+rdx*4]
    cmp eax, r8d
    jbe .bw_n
    mov r8d, eax
    mov r9d, edx
.bw_n:
    inc edx
    jmp .bw
.bw_done:
    cmp r9d, -1
    je .none
    lea r10, [cg_pc_sym]
    mov rdi, [r10+r9*8]
    lea r10, [cg_pc_w]
    mov dword [r10+r9*4], 0         ; ใช้แล้ว
    lea rcx, [cg_pr_sym]
    mov [rcx+r14*8], rdi
    lea r10, [cg_pc_d]
    mov eax, [r10+r9*4]
    lea rcx, [cg_pr_dirty]
    mov [rcx+r14*4], eax
    mov dword [cg_pr_active], 1
    mov dword [cg_pr_used], 1
    mov eax, 1
    mov ecx, r14d
    shl eax, cl
    or r15d, eax
    cmp dword [cg_in_func], 0
    je .norsave
    emit '  ir_rsave '
    mov eax, r14d
    call print_num
    call print_nl
.norsave:
    lea rcx, [cg_pr_sym]
    mov rdi, [rcx+r14*8]
    mov rsi, [rdi]                ; float variable -> lives in an xmm register
    mov edx, [rdi+8]
    call cg_sv_get
    shr eax, 2
    and eax, 1
    lea rcx, [cg_pr_isx]
    mov [rcx+r14*4], eax
    mov eax, r14d
    lea rdx, [po_rin]
    lea r8, [po_xin]
    call cg_pr_op_nonl
    emit ', '
    lea rcx, [cg_pr_sym]
    mov rdi, [rcx+r14*8]
    call cg_pslot
    call print_nl
    inc r13d
    jmp .pick
.none:
    mov eax, r15d
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; cg_promo_end(eax = mask) : เขียนค่ากลับ (เฉพาะตัวที่ถูกเขียนในลูป) แล้วคืน register
cg_promo_end:
    push rbx
    push r12
    mov r12d, eax
    test r12d, r12d
    jz .out
    xor ebx, ebx
.w:
    cmp ebx, PR_N
    jae .restore
    bt r12d, ebx
    jnc .wn
    lea rcx, [cg_pr_dirty]
    cmp dword [rcx+rbx*4], 0
    je .wn
    mov eax, ebx
    lea rdx, [po_rout]
    lea r8, [po_xout]
    call cg_pr_op_nonl
    emit ', '
    lea rcx, [cg_pr_sym]
    mov rdi, [rcx+rbx*8]
    call cg_pslot
    call print_nl
.wn:
    inc ebx
    jmp .w
.restore:
    cmp dword [cg_in_func], 0
    je .clr
    mov ebx, PR_N
.rr:
    test ebx, ebx
    jz .clr
    dec ebx
    bt r12d, ebx
    jnc .rr
    emit '  ir_rrest '
    mov eax, ebx
    call print_num
    call print_nl
    jmp .rr
.clr:
    xor ebx, ebx
    xor r8d, r8d
.cl:
    cmp ebx, PR_N
    jae .act
    bt r12d, ebx
    jnc .cn
    lea rcx, [cg_pr_sym]
    mov qword [rcx+rbx*8], 0
.cn:
    inc ebx
    jmp .cl
.act:
    xor ebx, ebx
    xor eax, eax
    lea rcx, [cg_pr_sym]
.ac:
    cmp ebx, PR_N
    jae .set
    cmp qword [rcx+rbx*8], 0
    je .an
    mov eax, 1
.an:
    inc ebx
    jmp .ac
.set:
    mov [cg_pr_active], eax
.out:
    pop r12
    pop rbx
    ret

cg_par:
    ; hardware:cpu:core:do.all: { ... } : ทุก core รันบล็อกนี้ (ตัวแปรร่วมอยู่ในหน่วยความจำเดียวกัน ; ใช้ core_id() / core_count())
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    cmp dword [cg_use_os], 0
    je .need
    cmp dword [cg_use_cpu], 0
    je .need
    cmp dword [cg_use_hw], 0
    je .need
    mov dword [cg_use_par], 1
    emit 'if ARCH <> 0',10,'  err ',39,'hardware:cpu:core:do.all is only available on x86-64 for now',39,10,'end if',10
    emit 'if ARCH = 0 & TARGET <> 1 & TARGET <> 2',10,'  err ',39,'hardware:cpu:core:do.all needs a Windows .exe or a Linux .elf (the OS starts the other cores): it cannot be a raw .bin / .efi',39,10,'end if',10
    call cg_new_label
    mov r12d, eax                 ; ตัวบล็อก
    call cg_new_label
    mov r13d, eax                 ; หลังบล็อก
    emit '  lea rax, ['
    mov eax, r12d
    call cg_pl
    emit ']',10,'  call _aeloxis_par',10
    mov eax, r13d
    call cg_jmp
    mov eax, r12d
    call cg_lab
    inc dword [cg_par_depth]
    push qword [cg_loop_depth]
    mov dword [cg_loop_depth], 0  ; break / continue ข้ามบล็อกนี้ออกไปไม่ได้
    xor r14d, r14d
    cmp qword [rbx+8], 0
    je .allcores
    call cg_new_label             ; core:N -> ทุก core เข้าบล็อก แต่ข้ามทันทีถ้าไม่ใช่หมายเลข N
    mov r14d, eax
    emit '  call _aeloxis_core_id',10,'  cmp eax, '
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_slice
    emit 10,'  jne '
    mov eax, r14d
    call cg_pl
    emit 10
.allcores:
    mov rdi, [rbx+48]
    call cg_stmts
    pop rax
    mov [cg_loop_depth], eax
    dec dword [cg_par_depth]
    test r14d, r14d
    jz .noskip
    mov eax, r14d
    call cg_lab
.noskip:
    emit '  ret',10
    mov eax, r13d
    call cg_lab
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.need:
    pop r14
    pop r13
    pop r12
    pop rbx
    lea rsi, [e_par_needs]
    xor r8d, r8d
    xor r9d, r9d
    jmp cg_fail


; cg_prot_unwind(ecx = how many) : drop that many saved protect( ) handlers from the stack (return / break / continue leaving the body)
cg_prot_unwind:
    test ecx, ecx
    jz .d
.l:
    push rcx
    emit '  pop qword [_aeloxis_pf_ip]',10,'  pop qword [_aeloxis_pf_sp]',10
    pop rcx
    dec ecx
    jnz .l
.d:
    ret

; cg_protect(rdi = N_PROTECT) : protect( ... )  runs the block ; a run-time error inside it (division by zero, bad memory access, overflow, ensure, out of memory,
; index out of range, stack overflow) stops the block, drops everything it had called, and the program goes on after the block with errcode() <> 0
cg_protect:
    push rbx
    push r12
    mov rbx, rdi
    mov eax, [rbx+4]
    mov [cg_cur_line], eax
    cmp dword [cg_use_os], 0
    jne .osok
    lea rsi, [e_prot_os]
    xor r8d, r8d
    xor r9d, r9d
    call cg_fail
.osok:
    emit 'if ARCH <> 0',10,'  err ',39
    lea rsi, [e_prot_arch]
    call print_str
    emit 39,10,'end if',10
    call cg_new_label
    mov r12d, eax                 ; the handler = also the normal end of the block
    emit '  push qword [_aeloxis_pf_sp]',10,'  push qword [_aeloxis_pf_ip]',10,'  mov qword [_aeloxis_err], 0',10,'  lea rax, [L'
    mov eax, r12d
    call print_num
    emit ']',10,'  mov [_aeloxis_pf_ip], rax',10,'  mov [_aeloxis_pf_sp], rsp',10
    inc dword [cg_prot_depth]
    mov rdi, [rbx+48]
    call cg_stmts
    dec dword [cg_prot_depth]
    emit '  mov qword [_aeloxis_err], 0',10       ; the block ran to its end (a handler arrives below with the error code already set)
    mov eax, r12d
    call cg_lab
    emit '  pop qword [_aeloxis_pf_ip]',10,'  pop qword [_aeloxis_pf_sp]',10
    pop r12
    pop rbx
    ret


; cg_prot_of(rdi = statement) -> rax = the protect( ) expression it holds (an expression statement, or the value of name = protect(..) / scr name = protect(..)), else 0
cg_prot_of:
    xor eax, eax
    mov ecx, [rdi]
    cmp ecx, N_EXPRSTMT
    jne .v
    mov rdx, [rdi+8]
    jmp .t
.v:
    cmp ecx, N_VARDECL
    jne .n
    mov rdx, [rdi+24]
.t:
    test rdx, rdx
    jz .n
    cmp dword [rdx], N_PROTECT
    jne .n
    mov rax, rdx
.n:
    ret

cg_while:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    call cg_promo_begin
    mov r14d, eax
    call cg_new_label
    mov r12d, eax                 ; top
    call cg_new_label
    mov r13d, eax                 ; end
    mov eax, r12d
    call cg_lab
    mov rdi, [rbx+8]
    mov eax, r13d
    call cg_cond
    mov eax, r12d
    mov edx, r13d
    call cg_loop_push
    mov ecx, [cg_loop_depth]
    lea rsi, [cg_loop_node]
    mov [rsi+rcx*8-8], rbx
    mov rdi, [rbx+48]
    call cg_stmts
    dec dword [cg_loop_depth]
    mov eax, r12d
    call cg_jmp
    mov eax, r13d
    call cg_lab
    mov eax, r14d
    call cg_promo_end
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

UNROLL_MAX = 3000                 ; bytes of IR text : a body bigger than this is not copied

; cg_unroll_factor(rdi = N_FOR node) -> eax = how many rounds one pass of the loop code holds (1 = normal loop)
;   in:unrollN = every loop ; in:uLxF = the loop on source line L gets factor F ; in:nounroll / in:noopt = 1
cg_unroll_factor:
    cmp dword [cg_noopt], 0
    jne .one
    test dword [cg_off], 512
    jnz .one
    mov ecx, [rdi+4]
    mov eax, [cg_unroll]
    xor edx, edx
.l:
    cmp edx, [cg_unl]
    jae .done
    lea rsi, [cg_uloops]
    cmp [rsi+rdx*8], ecx
    jne .n
    mov eax, [rsi+rdx*8+4]
    jmp .done
.n:
    inc edx
    jmp .l
.done:
    cmp eax, 1
    jl .one
    cmp eax, 16
    jbe .ret
    mov eax, 16
.ret:
    ret
.one:
    mov eax, 1
    ret

cg_for:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24                   ; [rsp] = copies still to write, [rsp+8] = loops seen before the body, [rsp+16] = output size before the body
    mov rbx, rdi
    call cg_promo_begin
    mov r15d, eax
    call cg_new_label
    mov r12d, eax                 ; top
    call cg_new_label
    mov r13d, eax                 ; end
    call cg_new_label
    mov r14d, eax                 ; continue
    mov rdi, [rbx+24]             ; start
    call cg_value
    mov rdi, [rbx+8]
    mov esi, [rbx+16]
    xor edx, edx
    mov r8d, 1
    call cg_store
    mov eax, r12d
    call cg_lab
    mov rdi, rbx                  ; unroll factor U : the test + body + step are written U times, one jump back per U rounds
    call cg_unroll_factor
    mov [rsp], eax
.copy:
    mov rdi, [rbx+32]             ; end (คำนวณใหม่ทุกรอบ)
    call cg_simple_rcx            ; ค่าคงที่/ตัวแปร : ใส่ rcx ตรง ๆ
    test eax, eax
    jnz .have_end
    mov rdi, [rbx+32]
    call cg_value
    emit '  ir_movba',10
.have_end:
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    mov ecx, 2
    call cg_pr_name
    test eax, eax
    js .cmp_mem
    lea rdx, [po_rld]
    lea r8, [po_xr2a]
    call cg_pr_op
    jmp .cmp_done
.cmp_mem:
    emit '  ir_load '
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    mov ecx, 2
    call cg_ref
    emit 10
.cmp_done:
    cmp qword [rbx+40], 2
    je .down
    emit '  ir_jcmp_g '
    jmp .jend
.down:
    emit '  ir_jcmp_l '
.jend:
    mov eax, r13d
    call cg_pl
    call print_nl
    mov eax, r14d
    mov edx, r13d
    call cg_loop_push
    mov ecx, [cg_loop_depth]
    lea rsi, [cg_loop_node]
    mov [rsi+rcx*8-8], rbx
    mov eax, [cg_loops_seen]
    mov [rsp+8], eax
    mov rax, [core_out_len]
    mov [rsp+16], rax
    mov rdi, [rbx+48]
    call cg_stmts
    dec dword [cg_loop_depth]
    mov eax, r14d
    call cg_lab
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    mov ecx, 2
    call cg_pr_name
    test eax, eax
    js .inc_mem
    cmp qword [rbx+40], 2
    je .rdec
    lea rdx, [po_rinc]
    lea r8, [po_xrinc]
    jmp .rname
.rdec:
    lea rdx, [po_rdec]
    lea r8, [po_xrdec]
.rname:
    call cg_pr_op
    call cg_jo_chk
    jmp .inc_done
.inc_mem:
    cmp qword [rbx+40], 2
    je .dec
    emit '  ir_inc '
    jmp .name
.dec:
    emit '  ir_dec '
.name:
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    mov ecx, 2
    call cg_ref
    emit 10
    call cg_jo_chk
.inc_done:
    cmp dword [rsp], 1            ; more copies wanted ?  only an innermost loop with a small body is written again
    jbe .back
    mov eax, [cg_loops_seen]
    cmp eax, [rsp+8]
    jne .back
    mov rax, [core_out_len]
    sub rax, [rsp+16]
    cmp rax, UNROLL_MAX
    ja .back
    dec dword [rsp]
    call cg_new_label
    mov r14d, eax                 ; each copy has its own 'continue' label
    jmp .copy
.back:
    mov eax, r12d
    call cg_jmp
    mov eax, r13d
    call cg_lab
    mov eax, r15d
    call cg_promo_end
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret


; ---------------------------------------------------------------
; ตัวแปรข้อความ (เพื่อให้ print(s) พิมพ์เป็นข้อความ) : ตัวแปรชื่อหนึ่งเป็น "ข้อความ" ถ้า *ทุกครั้ง* ที่ถูกกำหนดค่า
; (ประกาศ / name = ... ) ค่าเป็นข้อความ ("..." หรือ strcat/substr/itos/strdup หรือตัวแปรข้อความอื่น) ;
; ถ้ามีที่ไหนกำหนดเป็นอย่างอื่น / ++ / ตัวนับ for / พารามิเตอร์ฟังก์ชัน -> ถือเป็นตัวเลข (print พิมพ์เลขเหมือนเดิม ไม่มีทางพัง)
; ตาราง cg_sv_tab : ชื่อ(8) ยาว(4) ธง(4) ; ธง 1 = เคยเป็นข้อความ 2 = เคยเป็นอย่างอื่น
; ---------------------------------------------------------------
cg_sv_mark:                       ; rsi=ชื่อ edx=ยาว ecx=ธง
    push rbx
    push r12
    push r13
    push r14
    mov r12, rsi
    mov r13d, edx
    mov r14d, ecx
    xor ebx, ebx
.l:
    cmp ebx, [cg_sv_n]
    jae .add
    mov eax, ebx
    shl eax, 4
    lea rdx, [cg_sv_tab]
    add rdx, rax
    push rdx
    mov rdi, [rdx]
    mov edx, [rdx+8]
    mov rsi, r12
    mov ecx, r13d
    call slice_eq
    pop rdx
    test eax, eax
    jnz .found
    inc ebx
    jmp .l
.found:
    or [rdx+12], r14d
    jmp .out
.add:
    cmp ebx, 256
    jae .out
    mov eax, ebx
    shl eax, 4
    lea rdx, [cg_sv_tab]
    add rdx, rax
    mov [rdx], r12
    mov [rdx+8], r13d
    mov [rdx+12], r14d
    inc dword [cg_sv_n]
.out:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

cg_sv_get:                        ; rsi=ชื่อ edx=ยาว -> eax=ธง (0 = ไม่เคยเจอ)
    push rbx
    push r12
    push r13
    mov r12, rsi
    mov r13d, edx
    xor ebx, ebx
.l:
    cmp ebx, [cg_sv_n]
    jae .no
    mov eax, ebx
    shl eax, 4
    lea rdx, [cg_sv_tab]
    add rdx, rax
    push rdx
    mov rdi, [rdx]
    mov edx, [rdx+8]
    mov rsi, r12
    mov ecx, r13d
    call slice_eq
    pop rdx
    test eax, eax
    jnz .got
    inc ebx
    jmp .l
.got:
    mov eax, [rdx+12]
    jmp .out
.no:
    xor eax, eax
.out:
    pop r13
    pop r12
    pop rbx
    ret

; cg_sv_class(rdi = นิพจน์) -> eax=1 ถ้าเป็นค่าข้อความ
cg_sv_class:
    test rdi, rdi
    jz .no
    mov eax, [rdi]
    cmp eax, N_STR
    je .yes
    cmp eax, N_IDENT
    je .ident
    cmp eax, N_CALL
    jne .no
    push rbx
    mov rbx, rdi
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    lea rdx, [svn_strcat]
    call str_eq_slice
    test eax, eax
    jnz .yes_pop
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    lea rdx, [svn_substr]
    call str_eq_slice
    test eax, eax
    jnz .yes_pop
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    lea rdx, [svn_itos]
    call str_eq_slice
    test eax, eax
    jnz .yes_pop
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    lea rdx, [svn_strdup]
    call str_eq_slice
    pop rbx
    ret
.yes_pop:
    pop rbx
.yes:
    mov eax, 1
    ret
.ident:
    mov rsi, [rdi+8]
    mov edx, [rdi+16]
    call cg_sv_get
    cmp eax, 1
    je .yes
.no:
    xor eax, eax
    ret

; cg_sv_collect(rdi = รายการคำสั่ง)
cg_sv_collect:
    core_stack_check
    push rbx
    push r12
    push r13
    mov rbx, rdi
.l:
    test rbx, rbx
    jz .d
    mov rdi, rbx
    call cg_prot_of
    test rax, rax
    jz .np_in
    mov rdi, [rax+48]             ; the block of a protect( ) : its variables count too
    call cg_sv_collect
.np_in:
    mov eax, [rbx]
    cmp eax, N_VARDECL
    jne .c1
    mov rdi, [rbx+24]
    call cg_sv_class
    mov r13d, 2
    test eax, eax
    jz .vf
    mov r13d, 1
    jmp .vd
.vf:
    cmp qword [rbx+40], 6         ; ประกาศชนิด float
    je .vff
    mov rdi, [rbx+24]
    call cg_isf
    test eax, eax
    jz .vd
.vff:
    mov r13d, 6                   ; 2 (ไม่ใช่ข้อความ) + 4 (float)
.vd:
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    mov ecx, r13d
    call cg_sv_mark
    mov r12, [rbx+48]
.vx:
    test r12, r12
    jz .next
    mov rsi, [r12+8]
    mov edx, [r12+16]
    mov ecx, r13d
    call cg_sv_mark
    mov r12, [r12+56]
    jmp .vx
.c1:
    cmp eax, N_INCDEC
    jne .c2
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    mov ecx, 2
    call cg_sv_mark
    jmp .next
.c2:
    cmp eax, N_FOR
    jne .c3
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    mov ecx, 2
    call cg_sv_mark
    mov rdi, [rbx+48]
    call cg_sv_collect
    jmp .next
.c3:
    cmp eax, N_PAR
    jne .np3544
    mov eax, N_WHILE
.np3544:
    cmp eax, N_WHILE
    jne .c4
    mov rdi, [rbx+48]
    call cg_sv_collect
    jmp .next
.c4:
    cmp eax, N_IF
    jne .c5
    mov rdi, [rbx+48]
    call cg_sv_collect
    mov r12, [rbx+32]
.ie:
    test r12, r12
    jz .ielse
    mov rdi, [r12+48]
    call cg_sv_collect
    mov r12, [r12+56]
    jmp .ie
.ielse:
    mov rdi, [rbx+40]
    call cg_sv_collect
    jmp .next
.c5:
    cmp eax, N_FUNCDECL
    je .c5y
    cmp eax, N_EXPRSTMT           ; l[i] = 2.5 / l:[i] = 2.5 / list_push(l, 2.5) : the list holds floats (flag 16)
    jne .next
    mov r12, [rbx+8]
    test r12, r12
    jz .next
    cmp dword [r12], N_CALL
    jne .next
    mov rdi, r12
    call cg_is_lput
    test eax, eax
    jz .next
    mov r13, [r12+24]
    test r13, r13
    jz .next
    cmp dword [r13], N_IDENT
    jne .next
    mov rdi, [r13+56]
.lastarg:
    test rdi, rdi
    jz .next
    cmp qword [rdi+56], 0
    je .lastok
    mov rdi, [rdi+56]
    jmp .lastarg
.lastok:
    call cg_isf
    test eax, eax
    jz .next
    mov rsi, [r13+8]
    mov edx, [r13+16]
    mov ecx, 16
    call cg_sv_mark
    jmp .next
.c5y:
    mov r12, [rbx+24]
.fp:
    test r12, r12
    jz .fbody
    mov rsi, [r12+8]
    mov edx, [r12+16]
    mov ecx, 2
    cmp qword [r12+24], 1          ; float parameter
    jne .fpm
    mov ecx, 6
.fpm:
    call cg_sv_mark
    mov r12, [r12+56]
    jmp .fp
.fbody:
    cmp qword [rbx+32], 1          ; the function gives a float back : flag 8 on its name
    jne .fnr
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    mov ecx, 8
    call cg_sv_mark
.fnr:
    mov rdi, [rbx+48]
    call cg_sv_collect
.next:
    mov rbx, [rbx+56]
    jmp .l
.d:
    pop r13
    pop r12
    pop rbx
    ret

; ---------------------------------------------------------------
; label ชื่อ: / goto ชื่อ
;   ป้ายอยู่ในตาราง cg_ul_tab (ชื่อ, ความยาว, loop ที่ครอบ, scope = main หรือฟังก์ชันไหน) ; กระโดดได้ภายใน scope เดียวกัน
;   ห้ามกระโดดเข้ากลาง for/while จากข้างนอก (จะข้ามการตั้งค่าตัวนับ)
; ---------------------------------------------------------------
cg_ul_find:                       ; rsi=ชื่อ edx=ยาว ecx=scope -> rax=รายการ หรือ 0
    mov r8d, [cg_ul_n]
    lea r9, [cg_ul_tab]
.l:
    test r8d, r8d
    jz .no
    mov rax, [r9+24]
    cmp rax, rcx
    jne .nx
    mov rax, [r9+8]
    cmp rax, rdx
    jne .nx
    mov r10, [r9]
    xor r11d, r11d
.cm:
    cmp r11, rdx
    jae .yes
    mov al, [r10+r11]
    cmp al, [rsi+r11]
    jne .nx
    inc r11
    jmp .cm
.yes:
    mov rax, r9
    ret
.nx:
    add r9, 32
    dec r8d
    jmp .l
.no:
    xor eax, eax
    ret

; cg_ul_collect(rdi = รายการคำสั่ง, rsi = loop ที่ครอบอยู่ (0 = ไม่มี))
cg_ul_collect:
    core_stack_check
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
.l:
    test rbx, rbx
    jz .d
    mov rdi, rbx
    call cg_prot_of
    test rax, rax
    jz .np_in
    mov rdi, [rax+48]
    mov rsi, r12
    call cg_ul_collect
.np_in:
    mov eax, [rbx]
    cmp eax, N_LABEL
    jne .c1
    mov eax, [rbx+4]
    mov [cg_cur_line], eax
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    mov ecx, [cg_ul_scope]
    call cg_ul_find
    test rax, rax
    jz .add
    lea rsi, [e_ul_dup]
    mov r8, [rbx+8]
    mov r9d, [rbx+16]
    call cg_fail
.add:
    mov eax, [cg_ul_n]
    cmp eax, UL_MAX
    jb .room
    lea rsi, [e_ul_many]
    xor r8d, r8d
    xor r9d, r9d
    call cg_fail
.room:
    shl rax, 5
    lea rdx, [cg_ul_tab]
    add rdx, rax
    mov rsi, [rbx+8]
    mov [rdx], rsi
    mov ecx, [rbx+16]
    mov [rdx+8], rcx
    mov [rdx+16], r12
    mov ecx, [cg_ul_scope]
    mov [rdx+24], rcx
    inc dword [cg_ul_n]
    jmp .next
.c1:
    cmp eax, N_IF
    jne .c2
    mov rdi, [rbx+48]
    mov rsi, r12
    call cg_ul_collect
    mov r13, [rbx+32]
.el:
    test r13, r13
    jz .els
    mov rdi, [r13+48]
    mov rsi, r12
    call cg_ul_collect
    mov r13, [r13+56]
    jmp .el
.els:
    mov rdi, [rbx+40]
    mov rsi, r12
    call cg_ul_collect
    jmp .next
.c2:
    cmp eax, N_PAR
    jne .np3697
    mov eax, N_WHILE
.np3697:
    cmp eax, N_WHILE
    je .loop
    cmp eax, N_FOR
    jne .next
.loop:
    mov rdi, [rbx+48]
    mov rsi, rbx
    call cg_ul_collect
.next:
    mov rbx, [rbx+56]
    jmp .l
.d:
    pop r13
    pop r12
    pop rbx
    ret

; cg_label_stmt(rdi = N_LABEL)
cg_label_stmt:
    push rbx
    mov rbx, rdi
    emit '_al'
    mov eax, [cg_ul_scope]
    call print_num
    emit '_'
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_slice
    emit ':',10
    pop rbx
    ret

; cg_goto_stmt(rdi = N_GOTO)
cg_goto_stmt:
    push rbx
    mov rbx, rdi
    cmp dword [cg_prot_depth], 0
    je .noprot
    mov eax, [rbx+4]
    mov [cg_cur_line], eax
    lea rsi, [e_prot_goto]
    xor r8d, r8d
    xor r9d, r9d
    call cg_fail
.noprot:
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    mov ecx, [cg_ul_scope]
    call cg_ul_find
    test rax, rax
    jnz .ok
    lea rsi, [e_ul_none]
    mov r8, [rbx+8]
    mov r9d, [rbx+16]
    call cg_fail
.ok:
    mov rdx, [rax+16]
    test rdx, rdx
    jz .emit
    mov ecx, [cg_loop_depth]
    lea rsi, [cg_loop_node]
.s:
    test ecx, ecx
    jz .into
    cmp [rsi+rcx*8-8], rdx
    je .emit
    dec ecx
    jmp .s
.into:
    lea rsi, [e_ul_in]
    mov r8, [rbx+8]
    mov r9d, [rbx+16]
    call cg_fail
.emit:
    emit '  ir_jmp _al'
    mov eax, [cg_ul_scope]
    call print_num
    emit '_'
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_slice
    call print_nl
    pop rbx
    ret

; print_fname(rsi=ชื่อ, edx=ยาว) : พิมพ์ชื่อฟังก์ชันเป็นส่วนของ label  (you|method และ you.method -> you__method)
print_fname:
    push rbx
    push r12
    mov rbx, rsi
    mov r12d, edx
.l:
    test r12d, r12d
    jz .d
    movzx eax, byte [rbx]
    cmp al, '|'
    je .mb
    cmp al, '.'
    je .m
    mov rsi, rbx
    mov edx, 1
    call print_slice
    jmp .n
.mb:
    emit '__m_'                      ; g|f กับ g.f เป็นคนละฟังก์ชัน (ชื่อ label ต่างกัน)
    jmp .n
.m:
    emit '__'
.n:
    inc rbx
    dec r12d
    jmp .l
.d:
    pop r12
    pop rbx
    ret

cg_func:
    push rbx
    push r12
    mov rbx, rdi
    call cg_new_label
    mov r12d, eax
    mov eax, r12d
    call cg_jmp
    emit 'fn_'
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_fname
    emit ':',10,'  ir_enter',10
    mov [cg_cur_fn], rbx
    mov dword [cg_in_func], 1
    push qword [cg_ul_scope]
    inc dword [cg_ul_next]
    mov eax, [cg_ul_next]
    mov [cg_ul_scope], eax
    mov rdi, [rbx+48]
    xor esi, esi
    call cg_ul_collect
    mov rdi, [rbx+48]
    call cg_stmts
    pop rax
    mov [cg_ul_scope], eax
    mov dword [cg_in_func], 0
    emit '  ir_zero',10,'  ir_ret',10
    mov eax, r12d
    call cg_lab
    pop r12
    pop rbx
    ret

; cg_optval(rdi = CMDLIT) : 'stop' as an argument = the value the command's package gave it (opt COMMAND WORD VALUE)
cg_optval:
    push rbx
    push r12
    mov rbx, rdi
    mov r12, [rbx+32]                 ; the call this word belongs to
    test r12, r12
    jz .bad
    xor r9d, r9d
.l:
    cmp r9d, [pk_op_n]
    jae .bad
    lea rax, [pk_op_clen]
    mov ecx, [rax+r9*4]
    cmp ecx, [r12+16]
    jne .nx
    push r9
    lea rax, [pk_op_cmd]
    mov rdi, [rax+r9*8]
    mov rsi, [r12+8]
    mov edx, ecx
    call slice_eq
    pop r9
    test eax, eax
    jz .nx
    lea rax, [pk_op_max]
    cmp qword [rax+r9*8], -1
    jne .range
    lea rax, [pk_op_wlen]
    mov edx, [rax+r9*4]
    cmp edx, [rbx+16]
    jne .nx
    push r9
    lea rax, [pk_op_word]
    mov rdi, [rax+r9*8]
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    mov edx, ecx
    call slice_eq
    pop r9
    test eax, eax
    jz .nx
    emit '  ir_const '
    lea rax, [pk_op_val]
    mov rax, [rax+r9*8]
    call print_num
    call print_nl
    pop r12
    pop rbx
    ret
.range:                           ; 'x:120' : prefix + decimal inside [min, max]
    lea rax, [pk_op_wlen]
    mov edx, [rax+r9*4]
    mov ecx, [rbx+16]
    cmp ecx, edx
    jbe .nx
    push r9
    lea rax, [pk_op_word]
    mov rdi, [rax+r9*8]
    mov rsi, [rbx+8]
    mov ecx, edx
    call slice_eq
    pop r9
    test eax, eax
    jz .nx
    lea rax, [pk_op_wlen]
    mov edx, [rax+r9*4]
    mov rsi, [rbx+8]
    add rsi, rdx
    mov ecx, [rbx+16]
    sub ecx, edx
    xor eax, eax
    xor edx, edx
.rd:
    cmp edx, ecx
    jae .rdone
    movzx edi, byte [rsi+rdx]
    sub edi, '0'
    cmp edi, 9
    ja .nx
    imul rax, rax, 10
    add rax, rdi
    cmp rax, 1000000
    ja .nx
    inc edx
    jmp .rd
.rdone:
    lea rdi, [pk_op_val]
    cmp rax, [rdi+r9*8]
    jb .nx
    lea rdi, [pk_op_max]
    cmp rax, [rdi+r9*8]
    ja .nx
    push rax
    emit '  ir_const '
    pop rax
    call print_num
    call print_nl
    pop r12
    pop rbx
    ret
.nx:
    inc r9d
    jmp .l
.bad:
    mov eax, [rbx+4]
    mov [cg_cur_line], eax
    lea rsi, [e_opt_bad]
    mov r8, [rbx+8]
    mov r9d, [rbx+16]
    jmp cg_fail

; cg_value_init(rdi = นิพจน์, rsi = ชื่อ, edx = ยาว) : เหมือน cg_value แต่ {} ว่างของชื่อที่ถูกใช้เป็น name[i] -> สร้าง list (256 ช่อง)
cg_value_init:
    test rdi, rdi
    jz cg_value
    cmp dword [rdi], N_NUM
    jne cg_value
    cmp dword [rdi+32], 1
    jne cg_value
    mov ecx, edx
    mov r8d, [ls_nn]
    lea r9, [ls_names]
.l:
    test r8d, r8d
    jz cg_value
    push rdi
    push rsi
    push rcx
    push r8
    push r9
    mov rdi, [r9]
    mov edx, [r9+8]
    call slice_eq
    pop r9
    pop r8
    pop rcx
    pop rsi
    pop rdi
    test eax, eax
    jnz .list
    add r9, 16
    dec r8d
    jmp .l
.list:
    mov dword [cg_use_mem], 1
    emit '  ir_const 256',10
    lea rsi, [bis_list_new]
    call print_str
    ret

; cg_fconv(rdi = VARDECL) : หลัง cg_value ถ้าตัวแปรเป็น float แต่ค่าเป็น int -> แปลงเป็น float
cg_fconv:
    mov rax, [rdi+24]
    test rax, rax
    jz .r
    cmp dword [rax], N_NLDEL
    je .r
    push rdi
    mov rsi, [rdi+8]
    mov edx, [rdi+16]
    call cg_sv_get
    pop rdi
    test eax, 4
    jz .r
    mov rdi, [rdi+24]
    jmp cg_toflt
.r:
    ret

; cg_stmt(rdi=node)
cg_stmt:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov eax, [rbx+4]
    mov [cg_cur_line], eax
    mov eax, [rbx]
    cmp eax, N_VARDECL
    jne .s0
    mov r13d, [rbx+32]            ; flags: 1=con 4=scr 8=pub 2=ghost (0 = แค่กำหนดค่า name = expr)
    test r13d, r13d
    jnz .decl
    ; ---- name = expr : ต้องประกาศไว้แล้ว / ห้ามเป็น const / ห้ามถูก purge ----
    mov rdi, [rbx+24]
    call cg_value
    mov rdi, rbx
    call cg_fconv
    mov rdi, [rbx+8]
    mov esi, [rbx+16]
    xor edx, edx
    mov r8d, 1
    call cg_store
    mov rax, [rbx+24]
    test rax, rax
    jz .done
    cmp dword [rax], N_NLDEL      ; name = nldel -> ตัวแปรนี้ "ไม่มีค่าจริง ๆ" รอถูก purge
    jne .done
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call cg_lookup
    test rax, rax
    jz .done
    mov dword [rax+24], 1
    jmp .done
.decl:
    mov rdi, [rbx+24]             ; ประเมินค่าก่อนประกาศ (scr x = x + 1 อ่าน x ตัวนอก)
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call cg_value_init
    mov rdi, rbx
    call cg_fconv
    xor r12d, r12d
    mov rax, [rbx+24]
    test rax, rax
    jz .nn
    cmp dword [rax], N_NLDEL
    jne .nn
    mov r12d, 1
.nn:
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    test r13d, 4
    jz .gdecl
    mov r8d, r13d
    and r8d, 1
    call cg_scr_add
    jmp .declared
.gdecl:
    call cg_find_global
    test rax, rax
    jnz .gfound
    lea rsi, [e_undecl]
    mov r8, [rbx+8]
    mov r9d, [rbx+16]
    call cg_fail
.gfound:
    test dword [rax+28], 2
    jz .gfirst
    cmp dword [rax+24], 0
    jne .gfirst
    lea rsi, [e_already]
    mov r8, [rbx+8]
    mov r9d, [rbx+16]
    call cg_fail
.gfirst:
    test r13d, 8
    jz .gnp
    or dword [rax+28], 8          ; pub : ส่งออกให้ py / lua อ่านได้ (ไลบรารี)
.gnp:
    or dword [rax+28], 2
    mov dword [rax+24], 0
    mov ecx, r13d
    and ecx, 1
    mov [rax+12], ecx
.declared:
    mov r14, rax
    test r12d, r12d
    jz .dstore
    mov dword [r14+24], 1         ; pub/scr x = nldel
.dstore:
    emit '  ir_store '
    mov rdi, r14
    call cg_pslot
    emit 10
    mov r12, [rbx+48]             ; ชื่อเพิ่มเติม  pub a, b = ...
.xl:
    test r12, r12
    jz .done
    mov rsi, [r12+8]
    mov edx, [r12+16]
    test r13d, 4
    jz .xg
    mov r8d, r13d
    and r8d, 1
    call cg_scr_add
    jmp .xn
.xg:
    call cg_find_global
    test rax, rax
    jz .xn
    or dword [rax+28], 2
.xn:
    test rax, rax                 ; สมาชิกกลุ่มที่มีค่าเริ่มต้นของตัวเอง  pub g = { a = 1, b = 2 }
    jz .xnx
    cmp qword [r12+24], 0
    je .xnx
    push r14
    mov r14, rax
    mov rdi, [r12+24]
    mov rsi, [r12+8]
    mov edx, [r12+16]
    call cg_value_init
    emit '  ir_store '
    mov rdi, r14
    call cg_pslot
    emit 10
    pop r14
.xnx:
    mov r12, [r12+56]
    jmp .xl
.s0:
    cmp eax, N_ASMBLOCK
    jne .notasm
    mov rdi, rbx
    call cg_asm
    jmp .done
.notasm:
    cmp eax, N_INOS
    je .done                      ; in:os : ไม่สร้างโค้ด (เป็นแค่ตัวบอก core ว่าโปรแกรมใช้ OS)
    cmp eax, N_PURGE
    jne .s1
    mov rdi, rbx
    call cg_purge
    jmp .done
.s1:
    cmp eax, N_EXPRSTMT
    jne .s2
    mov r12, [rbx+8]
    test r12, r12
    jz .done
    cmp dword [r12], N_PROTECT
    jne .notprot
    mov rdi, r12
    call cg_protect               ; protect({ ... }) as a statement : the error code is simply dropped (errcode() has it)
    jmp .done
.notprot:
    cmp dword [r12], N_CALL
    jne .todo
    mov rdi, r12
    call cg_call
    jmp .done
.s2:
    cmp eax, N_INCDEC
    jne .s3
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    xor ecx, ecx
    call cg_pr_name
    test eax, eax
    js .incmem
    cmp qword [rbx+24], 2
    je .rdec
    lea rdx, [po_rinc]
    lea r8, [po_xrinc]
    jmp .rinc2
.rdec:
    lea rdx, [po_rdec]
    lea r8, [po_xrdec]
.rinc2:
    call cg_pr_op
    call cg_jo_chk
    jmp .done
.incmem:
    cmp qword [rbx+24], 2
    je .dec
    emit '  ir_inc '
    jmp .incname
.dec:
    emit '  ir_dec '
.incname:
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    mov ecx, 1
    call cg_ref
    emit 10
    call cg_jo_chk
    jmp .done
.s3:
    cmp eax, N_IF
    jne .s4
    mov rdi, rbx
    call cg_if
    jmp .done
.s4:
    cmp eax, N_PAR
    jne .s4w
    mov rdi, rbx
    call cg_par
    jmp .done
.s4w:
    cmp eax, N_THREAD
    jne .s4x
    lea rsi, [e_thread_later]
    xor r8d, r8d
    xor r9d, r9d
    call cg_fail
.s4x:
    cmp eax, N_WHILE
    jne .s5
    mov rdi, rbx
    call cg_while
    jmp .done
.s5:
    cmp eax, N_FOR
    jne .s6
    mov rdi, rbx
    call cg_for
    jmp .done
.s6:
    cmp eax, N_FUNCDECL
    jne .s7
    mov rdi, rbx
    call cg_func
    jmp .done
.s7:
    cmp eax, N_RETURN
    jne .s8
    mov rdi, [rbx+8]
    call cg_value
    cmp dword [cg_in_func], 0
    je .top_ret
    mov rax, [cg_cur_fn]
    cmp qword [rax+32], 1         ; float function : return an int as a float
    jne .retnf
    mov rdi, [rbx+8]
    call cg_toflt
.retnf:
    mov ecx, [cg_prot_depth]
    call cg_prot_unwind           ; return from inside protect( ) : drop the saved handlers first
    emit '  ir_ret',10
    jmp .done
.top_ret:
    emit '  ir_jmp _aeloxis_end',10
    jmp .done
.s8:
    cmp eax, N_BREAK
    jne .s9
    mov ecx, [cg_loop_depth]
    test ecx, ecx
    jz .todo
    mov edx, [cg_prot_depth]
    lea rsi, [cg_loop_pd]
    sub edx, [rsi+rcx*4-4]
    mov ecx, edx
    call cg_prot_unwind
    mov ecx, [cg_loop_depth]
    lea rsi, [cg_loop_brk]
    mov eax, [rsi+rcx*4-4]
    call cg_jmp
    jmp .done
.s9:
    cmp eax, N_CONTINUE
    jne .s10
    mov ecx, [cg_loop_depth]
    test ecx, ecx
    jz .todo
    mov edx, [cg_prot_depth]
    lea rsi, [cg_loop_pd]
    sub edx, [rsi+rcx*4-4]
    mov ecx, edx
    call cg_prot_unwind
    mov ecx, [cg_loop_depth]
    lea rsi, [cg_loop_cont]
    mov eax, [rsi+rcx*4-4]
    call cg_jmp
    jmp .done
.s10:
    cmp eax, N_LABEL
    jne .s11
    mov rdi, rbx
    call cg_label_stmt
    jmp .done
.s11:
    cmp eax, N_GOTO
    jne .todo
    mov rdi, rbx
    call cg_goto_stmt
    jmp .done
.todo:
    emit '  ; TODO stmt',10
.done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

cg_stmts:
    core_stack_check
    push rbx
    mov rbx, rdi
    inc dword [cg_scope]          ; เข้า scope ใหม่ (scr ที่ประกาศข้างในจะหายเมื่อออก)
.l:
    test rbx, rbx
    jz .d
    mov rdi, rbx
    call cg_stmt
    mov rbx, [rbx+56]
    jmp .l
.d:
    call cg_scope_leave
    pop rbx
    ret

; ---------------------------------------------------------------
; รวบรวมชื่อตัวแปร (ทุกระดับ) + ฟังก์ชันระดับบนสุด -> ตาราง cg_seen / cg_funcs
; ---------------------------------------------------------------
cg_collect:
    push rbx
    push r12
    push r13
    mov rbx, rdi
.l:
    test rbx, rbx
    jz .done
    mov rdi, rbx
    call cg_prot_of
    test rax, rax
    jz .np_in
    mov rdi, [rax+48]
    call cg_collect
.np_in:
    test rbx, rbx
    jz .done
    mov eax, [rbx]
    cmp eax, N_VARDECL
    jne .c1
    mov r13d, [rbx+32]            ; flags ของคำสั่ง
    test r13d, r13d
    jz .next                      ; name = expr (ไม่ได้ประกาศ) ไม่ลงทะเบียน - ต้องประกาศก่อนด้วย pub/scr
    test r13d, 4
    jnz .next                     ; scr: ลงทะเบียนตอนปล่อยโค้ด (ตาม scope)
    and r13d, 1                   ; เหลือเฉพาะบิต const
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    mov r8d, r13d
    xor r9d, r9d
    call cg_declare_ex
    mov r12, [rbx+48]
.also:
    test r12, r12
    jz .next
    mov rsi, [r12+8]
    mov edx, [r12+16]
    mov r8d, r13d
    xor r9d, r9d
    call cg_declare_ex
    mov r12, [r12+56]
    jmp .also
.c1:
    cmp eax, N_FOR
    jne .c2
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call cg_declare
    mov rdi, [rbx+48]
    call cg_collect
    jmp .next
.c2:
    cmp eax, N_IF
    jne .c3
    mov rdi, [rbx+48]
    call cg_collect
    mov r12, [rbx+32]
.elifs:
    test r12, r12
    jz .else
    mov rdi, [r12+48]
    call cg_collect
    mov r12, [r12+56]
    jmp .elifs
.else:
    mov rdi, [rbx+40]
    call cg_collect
    jmp .next
.c3:
    cmp eax, N_PAR
    jne .np4134
    inc dword [cg_col_priv]
    mov rdi, [rbx+48]
    call cg_collect
    dec dword [cg_col_priv]
    jmp .next
.np4134:
    cmp eax, N_WHILE
    jne .c4
    mov rdi, [rbx+48]
    call cg_collect
    jmp .next
.c4:
    cmp eax, N_FUNCDECL
    jne .c5
    cmp dword [cg_par_prog], 0
    je .fnp
    inc dword [cg_col_priv]
.fnp:
    mov r12, [rbx+24]
.params:
    test r12, r12
    jz .fbody
    mov rsi, [r12+8]
    mov edx, [r12+16]
    call cg_declare
    mov r12, [r12+56]
    jmp .params
.fbody:
    mov rdi, [rbx+48]
    call cg_collect
    cmp dword [cg_par_prog], 0
    je .next
    dec dword [cg_col_priv]
    jmp .next
.c5:
    cmp eax, N_EXPRSTMT
    jne .next
    mov r12, [rbx+8]
    test r12, r12
    jz .next
    cmp dword [r12], N_CALL
    jne .next
    mov rsi, [r12+8]
    mov ecx, [r12+16]
    lea rdx, [kwtxt_send]
    call str_eq_slice
    test eax, eax
    jz .next
    mov r13, [r12+24]
    test r13, r13
    jz .next
    cmp dword [r13], N_IDENT
    jne .next
    mov rsi, [r13+8]
    mov edx, [r13+16]
    call cg_declare
.next:
    mov rbx, [rbx+56]
    jmp .l
.done:
    pop r13
    pop r12
    pop rbx
    ret

; funcs: เฉพาะระดับบนสุด
cg_collect_funcs:
    push rbx
    mov rbx, rdi
.l:
    test rbx, rbx
    jz .d
    cmp dword [rbx], N_FUNCDECL
    jne .n
    mov eax, [cg_func_n]
    cmp eax, FUNCS_MAX
    jb .fok
    mov eax, [rbx+4]
    lea rsi, [e_lim_func]
    jmp cg_limit_fail
.fok:
    mov rsi, [rbx+8]
    mov ecx, [rbx+16]
    call cg_find_func              ; ชื่อฟังก์ชันซ้ำ -> error ชัดเจน (ไม่ปล่อยให้ fasmg ฟ้อง label ซ้ำ)
    test rax, rax
    jz .fnew
    mov eax, [rbx+4]
    mov [cg_cur_line], eax
    lea rsi, [e_func_dup]
    mov r8, [rbx+8]
    mov r9d, [rbx+16]
    jmp cg_fail
.fnew:
    mov eax, [cg_func_n]
    lea rcx, [cg_funcs]
    mov [rcx+rax*8], rbx
    inc dword [cg_func_n]
.n:
    mov rbx, [rbx+56]
    jmp .l
.d:
    pop rbx
    ret

cg_emit_slots:
    push rbx
    mov dword [cg_slot_raw], 1
    cmp dword [cg_use_par], 0
    je .nopl
    emit 'align 64',10,'_aeloxis_slots:',10
.nopl:
    xor ebx, ebx
.l:
    cmp ebx, [cg_seen_n]
    jae .d
    mov eax, ebx
    call cg_sym_ptr
    mov rdi, rax
    call cg_pslot
    emit ': db 64 dup 0',10
    inc ebx
    jmp .l
.d:
    mov dword [cg_slot_raw], 0
    cmp dword [cg_use_par], 0
    je .nopl2
    emit '_aeloxis_slots_end:',10,'_AEL_REP = (_aeloxis_slots_end - _aeloxis_slots + 4095) and (not 4095)',10
.nopl2:
    cmp dword [cg_pr_used], 0
    je .nr
    emit '_aeloxis_rv: db 64 dup 0',10
.nr:
    pop rbx
    ret

; ---- ไลบรารี (in:py / in:lua / in:c) : ทางเข้าให้ภาษาอื่นเรียก ----
;   axis_main()        รันโค้ดบนสุดของโปรแกรม (กำหนดค่า pub ฯลฯ)
;   <ชื่อฟังก์ชัน>(a,b,c,d)  เรียกฟังก์ชันของ Aeloxis ด้วยการเรียกแบบ C (Windows: rcx rdx r8 r9 / Linux: rdi rsi rdx rcx) ค่าคืน = rax
;   pub x              ตัวแปร pub ทุกตัวถูกส่งออกเป็นข้อมูล (int64) อ่าน/เขียนได้
cg_lib_thunks:
    push rbx
    push r12
    push r13
    push r14
    emit 'ex_axis_main:',10
    lea rsi, [lib_pro]
    call print_str
    emit '  call _aeloxis_main',10,'  xor eax, eax',10
    lea rsi, [lib_epi]
    call print_str
    xor r14d, r14d
.fl:
    cmp r14d, [cg_func_n]
    jae .fd
    lea rcx, [cg_funcs]
    mov rbx, [rcx+r14*8]
    mov eax, [rbx+4]
    mov [cg_cur_line], eax
    emit 'ex_'
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_slice
    emit ':',10
    lea rsi, [lib_pro]
    call print_str
    mov r12d, 0                    ; ABI 0 = Windows , 1 = Linux
.abi:
    cmp r12d, 0
    jne .abi_l
    emit 'if TARGET = 1',10
    jmp .abi_go
.abi_l:
    emit 'else',10
.abi_go:
    mov r13, [rbx+24]
    xor eax, eax
    mov [cg_lib_i], eax
.pl:
    test r13, r13
    jz .pd
    mov eax, [cg_lib_i]
    cmp eax, 4
    jb .pok
    lea rsi, [e_lib_params]
    mov r8, [rbx+8]
    mov r9d, [rbx+16]
    jmp cg_fail
.pok:
    emit '  mov ['
    mov rsi, [r13+8]
    mov edx, [r13+16]
    mov ecx, 2
    call cg_ref
    emit '], '
    mov eax, [cg_lib_i]
    lea rcx, [lib_regs_win]
    test r12d, r12d
    jz .rw
    lea rcx, [lib_regs_sys]
.rw:
    mov rsi, [rcx+rax*8]
    call print_str
    call print_nl
    inc dword [cg_lib_i]
    mov r13, [r13+56]
    jmp .pl
.pd:
    inc r12d
    cmp r12d, 2
    jb .abi
    emit 'end if',10,'  call fn_'
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_fname
    call print_nl
    lea rsi, [lib_epi]
    call print_str
    inc r14d
    jmp .fl
.fd:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; รายการส่งออก (ท้ายไฟล์) : DLL = ตาราง export ; .o / .obj = public
cg_lib_tail:
    push rbx
    push r12
    emit 'define EXL ex_axis_main,',39,'axis_main',39
    xor ebx, ebx
.f:
    cmp ebx, [cg_func_n]
    jae .fv
    lea rcx, [cg_funcs]
    mov r12, [rcx+rbx*8]
    emit ',ex_'
    mov rsi, [r12+8]
    mov edx, [r12+16]
    call print_slice
    emit ',',39
    mov rsi, [r12+8]
    mov edx, [r12+16]
    call print_slice
    emit 39
    inc ebx
    jmp .f
.fv:
    xor ebx, ebx
.v:
    cmp ebx, [cg_seen_n]
    jae .vd
    mov eax, ebx
    call cg_sym_ptr
    mov r12, rax
    test dword [r12+28], 8
    jz .vn
    test dword [r12+12], 4
    jnz .vn
    cmp dword [r12+20], 0
    jne .vn
    emit ','
    mov rdi, r12
    call cg_pslot
    emit ',',39
    mov rsi, [r12]
    mov edx, [r12+8]
    call print_slice
    emit 39
.vn:
    inc ebx
    jmp .v
.vd:
    call print_nl
    emit 'if KIND = 4',10,'  section ',39,'.edata',39,' export data readable',10,'  match l, EXL',10,'    export ',39,'aeloxis.dll',39,', l',10,'  end match',10
    emit 'else',10,'  match l, EXL',10,'    iterate <a,b>, l',10,'      public a as b',10,'    end iterate',10,'  end match',10,'end if',10
    pop r12
    pop rbx
    ret

cg_program:
    push rbx
    ; prelude: เลือกชนิดไฟล์ปลายทางตอนแปล asm ด้วย  fasmg -i "TARGET=n"
    ;   TARGET=0 raw .bin (ค่าเริ่มต้น)   1 = Windows PE64 .exe   2 = Linux ELF64
    emit 'if ~ defined x86.mode',10,'  include ',39,'fasm2.inc',39,10,'end if',10      ; fasm2 / fasmgw ใส่ fasm2.inc ให้แล้วตอนเริ่ม : ห้ามรวมซ้ำ (ไม่งั้น symbol ซ้ำ)
    ; IR (ภาษากลาง): codegen ปล่อย ir_xxx แทนคำสั่ง CPU ตรง ๆ ; ir/ir.inc แปลง ir_xxx -> ชุดคำสั่งจริงของ ARCH ที่เลือก
    ;   fasmg -i "ARCH=n"   0 = x86-64 (ค่าเริ่มต้น ; ตัวอื่นยังไม่ทำ)
    emit 'if ~ definite ARCH',10,'  ARCH = 0',10,'end if',10
    cmp dword [cg_checked], 0
    je .nochk
    emit 'CHECKED = 1',10
.nochk:
    cmp dword [cg_mode], 2
    jne .noxl
    emit 'if ARCH <> 0',10,'  err ',39,'this .asm was made with aeloxisc -X: it only works for x86-64 (ARCH = 0); make it again with -S for other CPUs',39,10,'end if',10
.noxl:
    lea rsi, [ir_blob]
    call print_str
    lea rsi, [bios_blob]           ; kind boot (BIOS disk image): the boot stub (a macro; nothing is emitted for the other kinds)
    call print_str
    cmp dword [cg_use_os], 0
    je .tg0
    emit 'if ~ definite TARGET',10,'  TARGET = 1',10,'end if',10          ; in:os und kein TARGET -> Windows .exe (ผู้ใช้เปิด .asm ใน fasmg ตรง ๆ)
    jmp .tgd
.tg0:
    emit 'if ~ definite TARGET',10,'  TARGET = 0',10,'end if',10
.tgd:
    ; ชนิดไฟล์ KIND: 0 bin 1 exe 2 elf 3 efi 4 dll 5 .o(ELF) 6 .obj(COFF) 7 sys 8 rom 9 img
    ; TARGET (ใช้ในโค้ดสำเร็จรูป) ถูกแปลงเป็น 0 ดิบ / 1 Windows / 2 Linux ตามชนิด
    emit 'KIND = TARGET',10,'RAWK = 0',10,'if KIND = 0 | KIND = 8 | KIND = 9 | KIND = 10',10,'  RAWK = 1',10,'end if',10
    emit 'if KIND = 3 | KIND = 7 | KIND = 8 | KIND = 9 | KIND = 10',10,'  TARGET = 0',10,'else if KIND = 4 | KIND = 6',10,'  TARGET = 1',10,'else if KIND = 5',10,'  TARGET = 2',10,'end if',10
    emit 'if KIND > 10',10,'  err ',39,'unknown output kind',39,10,'end if',10
    emit 'if ARCH > 2',10,'  err ',39,'unknown CPU (ARCH): 0 = x86-64, 1 = x86-32, 2 = ARM64',39,10,'end if',10
    emit 'if ARCH <> 0 & KIND > 2',10,'  err ',39,'for this CPU only .bin / .exe / .elf can be built for now',39,10,'end if',10
    cmp dword [cg_use_lib], 0
    je .nolib_chk
    emit 'if KIND <> 4 & KIND <> 5 & KIND <> 6',10,'  err ',39,'this program says in:py / in:lua / in:c, so it is a library for other languages: build it as a Windows .dll, a Linux .o (then link it into a .so) or a .obj',39,10,'end if',10
    jmp .lib_chk_done
.nolib_chk:
    emit 'if KIND = 4 | KIND = 5 | KIND = 6',10,'  err ',39,'a .dll / .o / .obj needs something to export: add the line  in:py  (or in:lua / in:c) at the top',39,10,'end if',10
.lib_chk_done:
    cmp dword [cg_use_os], 0
    je .os_free_chk
    emit 'if KIND = 3 | KIND = 7 | KIND = 8 | KIND = 9 | KIND = 10',10,'  err ',39,'.efi / .sys / .rom / .img / boot run without an OS: remove the in:os (in:linux / in:windows / in:time) lines',39,10,'end if',10
    emit 'if KIND = 6',10,'  err ',39,'a .obj cannot use in:os yet: build a .dll (Windows) or a .o (Linux) instead',39,10,'end if',10
.os_free_chk:
    ; ---- ชุดคำสั่ง/รันไทม์ของ CPU อื่น (ARCH <> 0) : backend (ir/ir.inc) เป็นคนสร้าง format + _start + ตัวจัดการความผิดพลาด ----
    cmp dword [cg_os_only], 2
    jne .not_lin
    emit 'if TARGET = 1',10,'  err ',39,'this program says in:linux, so it cannot be built as a Windows .exe (use in:os for both, or build the .elf)',39,10,'end if',10
.not_lin:
    cmp dword [cg_os_only], 3
    jne .not_win
    emit 'if TARGET = 2',10,'  err ',39,'this program says in:windows, so it cannot be built as a Linux .elf (use in:os for both, or build the .exe)',39,10,'end if',10
.not_win:
    emit 'if ARCH <> 0',10,'  ir_rt_prelude '
    mov eax, [cg_use_os]
    call print_num
    emit ', '
    mov eax, [cg_has_func]
    call print_num
    emit ', '
    mov eax, [cg_os_only]
    call print_num
    emit 10,'else',10
    cmp dword [cg_use_os], 0
    jne .has_os0
    ; ไม่มี in:os -> โปรแกรมต้องไม่พึ่ง OS : ไฟล์ asm นี้ไม่มีชื่อ OS / syscall / API เลย  สร้างได้เฉพาะ .bin ดิบ
    emit 'if KIND = 1 | KIND = 2',10,'  err ',39,'this program has no in:os line, so it must not depend on an OS: build it as a raw .bin, or add the line  in:os  to use .exe / .elf',39,10,'end if',10
    emit 'if KIND = 3',10,'  format PE64 EFI',10,'  entry _start',10,'  section ',39,'.text',39,' code readable executable',10
    emit 'else if KIND = 7',10,'  format PE64 native',10,'  entry _start',10,'  section ',39,'.text',39,' code readable executable',10
    emit 'else if KIND = 4',10,'  include ',39,'win64a.inc',39,10,'  format PE64 DLL',10,'  entry _start',10,'  section ',39,'.text',39,' code readable executable',10
    emit 'else if KIND = 5',10,'  format ELF64',10,'  section ',39,'.text',39,' executable',10
    emit 'else if KIND = 6',10,'  format MS64 COFF',10,'  section ',39,'.text',39,' code readable executable',10
    emit 'else if KIND = 10',10,'  format binary',10,'  aeloxis_boot_begin',10
    emit 'else',10,'  format binary',10,'  use64',10,'  org 0',10,'end if',10
    jmp .fmt_done
.has_os0:
    emit 'if ~ definite STACK_MB',10,'  STACK_MB = 512',10,'end if',10
    emit 'if TARGET = 1',10,'  include ',39,'win64a.inc',39,10,'  if KIND = 4',10,'    format PE64 DLL',10,'  else',10,'    format PE64 console 5.0',10,'    stack STACK_MB * 1048576, 0x10000',10,'  end if',10
    emit '  entry _start',10,'  section ',39,'.text',39,' code readable executable',10
    emit 'else if TARGET = 2',10,'  if KIND = 5',10,'    format ELF64',10,'    section ',39,'.text',39,' executable',10,'  else',10,'    format ELF64 executable 3',10,'    entry _start',10
    emit '    segment readable executable',10,'  end if',10
    emit 'else',10,'  format binary',10,'  use64',10,'  org 0',10,'end if',10
.fmt_done:
    emit '_start:',10
    cmp dword [cg_use_mem], 0
    je .nozero
    emit 'if KIND = 10',10,'  lea rdi, [_aeloxis_arena]',10,'  mov ecx, AEL_ARENA / 8',10,'  xor eax, eax',10,'  rep stosq',10,'end if',10   ; boot image: RAM is not zeroed by anyone : clear the arena (it is not stored in the image)
.nozero:
    cmp dword [cg_par_prog], 0
    je .no_rbp0
    emit 'if ARCH = 0',10,'  xor ebp, ebp',10,'end if',10
.no_rbp0:
    cmp dword [cg_use_lib], 0
    je .not_lib_start
    emit 'if KIND = 4',10,'  mov eax, 1',10,'  ret',10,'end if',10        ; DllMain : ตอบ TRUE เฉย ๆ
    cmp dword [cg_use_os], 0
    jne .so_os                     ; ไลบรารี: ไม่ติดตั้งตัวจับ crash / ไม่ตั้ง stack floor ในโปรเซสของคนอื่น
    jmp .so_end
.not_lib_start:
    cmp dword [cg_use_os], 0
    jne .not_efi_pro
    emit 'if KIND = 3 | KIND = 7',10                                       ; efi / sys: คืนค่ากลับเฟิร์มแวร์/เคอร์เนล ต้องเก็บ register ที่ ABI สั่งให้รักษา
    lea rsi, [lib_pro]
    call print_str
    emit 'end if',10
.not_efi_pro:
    cmp dword [cg_has_func], 0
    je .no_floor
    cmp dword [cg_use_os], 0
    je .floor_old
    ; in:os : the stack is not a fixed 4 MB.  Linux: a STACK_MB (default 1024) virtual stack from mmap, the OS gives physical pages only as the calls go deeper ;
    ;        Windows: the exe reserves STACK_MB and the OS commits it page by page.  (-i STACK_MB=n to change ; falls back to the OS stack if mmap fails)
    emit 'if TARGET = 2 & KIND = 2',10,'  mov eax, 9',10,'  xor edi, edi',10,'  mov rsi, STACK_MB * 1048576',10,'  mov edx, 3',10,'  mov r10d, 0x4022',10,'  mov r8, -1',10,'  xor r9d, r9d',10,'  syscall',10
    emit '  cmp rax, -4096',10,'  ja @f',10,'  mov rcx, STACK_MB * 1048576',10,'  lea rsp, [rax+rcx]',10,'  add rax, 65536',10,'  mov [_aeloxis_stack_floor], rax',10,'  jmp .stk_done',10,'@@:',10
    emit '  lea rax, [rsp-4194304]',10,'  mov [_aeloxis_stack_floor], rax',10,'.stk_done:',10
    emit 'else if TARGET = 1',10,'  mov rax, STACK_MB * 1048576 - 262144',10,'  mov rcx, rsp',10,'  sub rcx, rax',10,'  mov [_aeloxis_stack_floor], rcx',10
    emit 'else',10,'  lea rax, [rsp-4194304]',10,'  mov [_aeloxis_stack_floor], rax',10,'end if',10
    jmp .no_floor
.floor_old:
    emit '  lea rax, [rsp-4194304]',10,'  mov [_aeloxis_stack_floor], rax',10      ; เรียกฟังก์ชันซ้อนได้ลึกสุด ~4 MB (เฉพาะโปรแกรมที่มีฟังก์ชัน)
.no_floor:
    cmp dword [cg_use_os], 0
    je .no_hooks
    ; in:os : ติดตั้งตัวจับ crash (Linux: sigaction ของ SIGSEGV/SIGFPE/SIGILL/SIGBUS ; Windows: unhandled-exception filter)
    emit 'if TARGET = 2',10,'  mov r8d, 4',10,'.sigs:',10,'  mov eax, 13',10,'  mov edi, r8d',10,'  lea rsi, [_aeloxis_sigact]',10,'  xor edx, edx',10,'  mov r10d, 8',10,'  syscall',10
    emit '  mov eax, r8d',10,'  cmp eax, 4',10,'  jne @f',10,'  mov r8d, 7',10,'  jmp .sigs',10,'@@:',10,'  cmp eax, 7',10,'  jne @f',10,'  mov r8d, 8',10,'  jmp .sigs',10,'@@:',10,'  cmp eax, 8',10,'  jne @f',10,'  mov r8d, 11',10,'  jmp .sigs',10,'@@:',10
    emit 'end if',10
    emit 'if TARGET = 1',10,'  sub rsp, 40',10,'  lea rcx, [_aeloxis_filter]',10,'  call [SetUnhandledExceptionFilter]',10,'  add rsp, 40',10,'end if',10
.no_hooks:
    cmp dword [cg_use_os], 0
    jne .so_os0
    jmp .so_end                    ; ไม่มี in:os: ไม่มีอะไรคั่นก่อนโปรแกรมหลัก (ตัวจัดการความผิดพลาดไปรวมกับ hlt ตอนท้ายแล้ว)
.so_os0:
    emit '  jmp _aeloxis_main',10
.so_os:
    cmp dword [cg_use_protect], 0
    je .pf_off
    emit 'macro _pf n',10,'  mov eax, n',10,'  cmp qword [_aeloxis_pf_sp], 0',10,'  jne _aeloxis_catch',10,'end macro',10
    emit '_aeloxis_catch:',10,'  mov [_aeloxis_err], rax',10,'  mov rsp, [_aeloxis_pf_sp]',10
    cmp dword [cg_has_func], 0
    je .pf_notrim
    emit 'if TARGET = 2 & KIND = 2',10,'  mov rdi, [_aeloxis_stack_floor]',10,'  add rdi, 4095',10,'  and rdi, -4096',10,'  lea rsi, [rsp-65536]',10,'  and rsi, -4096',10,'  sub rsi, rdi',10,'  jbe @f',10,'  mov eax, 28',10,'  mov edx, 4',10,'  syscall',10,'@@:',10,'end if',10      ; MADV_DONTNEED : the pages of the abandoned calls go back to the OS
.pf_notrim:
    emit '  jmp qword [_aeloxis_pf_ip]',10
    jmp .pf_done
.pf_off:
    emit 'macro _pf n',10,'end macro',10
.pf_done:
    ; มี in:os: ทุกความผิดพลาดตอนรัน (stack ล้น / หารด้วย 0 / segfault ฯลฯ) พิมพ์ข้อความแล้วจบด้วย exit code 1 (ไม่ปล่อยให้ OS ฆ่าเงียบ ๆ)
    emit '_aeloxis_stack_overflow:',10,'  _pf 7',10,'  lea rsi, [_aeloxis_so_msg]',10,'  mov edx, _aeloxis_so_len',10,'  jmp _aeloxis_fatal',10
    emit '_aeloxis_div_zero:',10,'  _pf 1',10,'  lea rsi, [_aeloxis_dz_msg]',10,'  mov edx, _aeloxis_dz_len',10,'  jmp _aeloxis_fatal',10
    emit '_aeloxis_overflow:',10,'  _pf 3',10,'  lea rsi, [_aeloxis_ov_msg]',10,'  mov edx, _aeloxis_ov_len',10,'  jmp _aeloxis_fatal',10
    emit '_aeloxis_assert:',10,'  _pf 4',10,'  lea rsi, [_aeloxis_as_msg]',10,'  mov edx, _aeloxis_as_len',10,'  jmp _aeloxis_fatal',10
    emit '_aeloxis_bounds:',10,'  _pf 6',10,'  lea rsi, [_aeloxis_bd_msg]',10,'  mov edx, _aeloxis_bd_len',10,'  jmp _aeloxis_fatal',10
    emit '_aeloxis_oom:',10,'  _pf 5',10,'  lea rsi, [_aeloxis_om_msg]',10,'  mov edx, _aeloxis_om_len',10,'  jmp _aeloxis_fatal',10
    emit '_aeloxis_rng:',10,'  _pf 8',10,'  lea rsi, [_aeloxis_rn_msg]',10,'  mov edx, _aeloxis_rn_len',10,'  jmp _aeloxis_fatal',10
    emit '_aeloxis_crash:',10,'  _pf 2',10,'  lea rsi, [_aeloxis_cr_msg]',10,'  mov edx, _aeloxis_cr_len',10
    emit '_aeloxis_fatal:',10
    emit 'if TARGET = 1',10,'  mov edi, edx',10,'  and rsp, -16',10,'  sub rsp, 64',10,'  mov ecx, -12',10,'  call [GetStdHandle]',10
    emit '  mov rcx, rax',10,'  mov rdx, rsi',10,'  mov r8d, edi',10,'  lea r9, [rsp+40]',10
    emit '  mov qword [rsp+32], 0',10,'  call [WriteFile]',10,'  mov ecx, 1',10,'  call [ExitProcess]',10
    emit 'else if TARGET = 2',10,'  mov eax, 1',10,'  mov edi, 2',10,'  syscall',10,'  mov eax, 231',10,'  mov edi, 1',10,'  syscall',10
    emit 'else',10,'  hlt',10,'end if',10
    emit '_aeloxis_so_msg: db ',39,'aeloxis: stack overflow (function calls nested too deeply)',39,', 10',10
    emit '_aeloxis_so_len = $ - _aeloxis_so_msg',10
    emit '_aeloxis_dz_msg: db ',39,'aeloxis: division by zero',39,', 10',10
    emit '_aeloxis_dz_len = $ - _aeloxis_dz_msg',10
    emit '_aeloxis_cr_msg: db ',39,'aeloxis: the program crashed (bad memory access, illegal instruction or arithmetic fault)',39,', 10',10
    emit '_aeloxis_cr_len = $ - _aeloxis_cr_msg',10
    emit '_aeloxis_ov_msg: db ',39,'aeloxis: integer overflow (safe_add / safe_sub / safe_mul)',39,', 10',10,'_aeloxis_ov_len = $ - _aeloxis_ov_msg',10
    emit '_aeloxis_as_msg: db ',39,'aeloxis: assertion failed (ensure)',39,', 10',10,'_aeloxis_as_len = $ - _aeloxis_as_msg',10
    emit '_aeloxis_om_msg: db ',39,'aeloxis: out of memory (alloc: the arena is full - build with -i ARENA_MB=16 for more)',39,', 10',10,'_aeloxis_om_len = $ - _aeloxis_om_msg',10
    emit '_aeloxis_bd_msg: db ',39,'aeloxis: index out of range (check)',39,', 10',10,'_aeloxis_bd_len = $ - _aeloxis_bd_msg',10
    emit '_aeloxis_rn_msg: db ',39,'aeloxis: the hardware random generator (rdrand) is not available',39,', 10',10,'_aeloxis_rn_len = $ - _aeloxis_rn_msg',10
    emit 'if TARGET = 1',10,'_aeloxis_filter:',10,'  jmp _aeloxis_crash',10,'end if',10
    cmp dword [cg_use_protect], 0
    jne .sigp
    emit 'if KIND = 2',10,'_aeloxis_sigact: dq _aeloxis_crash, 0x04000000, _aeloxis_crash, 0',10,'end if',10
    jmp .sigd
.sigp:
    emit 'if KIND = 2',10,'_aeloxis_sigact: dq _aeloxis_crash, 0x44000000, _aeloxis_crash, 0',10,'end if',10    ; SA_NODEFER : leaving the handler without sigreturn must not keep the signal blocked
.sigd:
    cmp dword [cg_has_func], 0
    je .no_f0
    emit 'if TARGET = 0',10,'_aeloxis_stack_floor: dq 0',10,'end if',10
.no_f0:
.so_end:
    emit 'end if',10                                       ; จบทางของ x86-64 (ARCH = 0) ; CPU อื่นใช้ ir_rt_prelude ด้านบน
    emit '_aeloxis_main:',10
    mov dword [cg_scope], 0
    mov rdi, [ast_root]
    call cg_collect_funcs
    mov rdi, [ast_root]
    call cg_collect
    mov dword [cg_sv_n], 0
    mov rdi, [ast_root]
    call cg_sv_collect
    mov rdi, [ast_root]               ; รอบสอง/สาม : ตัวแปรที่รับค่าจากตัวแปร float อีกที (a = b + 1 ; b = 0.5)
    call cg_sv_collect
    mov rdi, [ast_root]
    call cg_sv_collect
    mov dword [cg_ul_scope], 0
    mov rdi, [ast_root]
    xor esi, esi
    call cg_ul_collect
    call cg_np_analyze
    mov rdi, [ast_root]
    call cg_stmts
    emit '_aeloxis_end:',10
    emit 'if ARCH <> 0',10,'  ir_rt_epilogue '
    mov eax, [cg_use_os]
    call print_num
    emit 10,'else',10
    cmp dword [cg_use_lib], 0
    je .nl_end
    emit '  ret',10                                                       ; ไลบรารี: จบ axis_main = กลับไปหาผู้เรียก (ไม่ปิดโปรเซส)
    cmp dword [cg_use_os], 0
    jne .end_done
    jmp .end_free
.nl_end:
    cmp dword [cg_use_os], 0
    jne .end_os
    emit 'if KIND = 3 | KIND = 7',10,'  xor eax, eax',10                    ; efi / sys: จบปกติ = EFI_SUCCESS / STATUS_SUCCESS
    lea rsi, [lib_epi]
    call print_str
    emit 'end if',10
.end_free:
    ; ไม่มี in:os: ไม่มี OS ให้พิมพ์ข้อความ -> ทุกความผิดพลาดตอนรัน = หยุดเครื่อง (hlt ตัวเดียวกับตอนจบโปรแกรม)
    emit '_aeloxis_stack_overflow:',10,'_aeloxis_div_zero:',10,'_aeloxis_overflow:',10,'_aeloxis_assert:',10,'_aeloxis_bounds:',10,'_aeloxis_oom:',10,'_aeloxis_rng:',10,'  hlt',10
    cmp dword [cg_has_func], 0
    je .end_done
    emit 'if RAWK',10,'_aeloxis_stack_floor: dq 0',10,'end if',10
    jmp .end_done
.end_os:
    emit 'if TARGET = 1',10,'  and rsp, -16',10,'  sub rsp, 48',10,'  xor ecx, ecx',10,'  call [ExitProcess]',10
    emit 'else if TARGET = 2',10,'  mov eax, 231',10,'  xor edi, edi',10,'  syscall',10
    emit 'else',10,'  hlt',10,'end if',10
.end_done:
    emit 'end if',10                                       ; จบทางของ x86-64
    cmp dword [cg_use_lib], 0
    je .no_thunks
    call cg_lib_thunks
.no_thunks:
    cmp dword [cg_use_os], 0
    je .no_oshelp
    emit 'if ARCH <> 0',10,'  ir_rt_helpers',10,'else',10
    lea rsi, [print_helpers]       ; _aeloxis_write / _aeloxis_print_num (ใช้โดย print)
    call print_str
    emit 'end if',10
.no_oshelp:
    emit 'if ARCH = 0',10                                  ; คำสั่งข้อความ / arena / cpu helpers = x86-64 เท่านั้น (ตอนนี้)
    cmp dword [cg_use_fp], 0
    je .no_fphelp
    lea rsi, [fp_helpers]          ; _aeloxis_print_f
    call print_str
.no_fphelp:
    cmp dword [cg_use_str], 0
    je .no_helpers
    lea rsi, [str_helpers_a]       ; คำสั่งข้อความ (strlen / streq / ...) : ใส่เฉพาะเมื่อมีใช้
    call print_str
    cmp dword [cg_use_os], 0
    je .no_strc
    lea rsi, [str_helpers_c]       ; prints / print(ข้อความ) : ต้องมี _aeloxis_write
    call print_str
.no_strc:
    cmp dword [cg_use_mem], 0
    je .no_helpers
    lea rsi, [str_helpers_b]       ; strcat / substr / itos / strdup : ต้องมี arena
    call print_str
    cmp dword [cg_use_cpuh], 0
    je .no_helpers
    lea rsi, [cpu_helpers]         ; cpubrand / cpuvendor
    call print_str
.no_helpers:
    cmp dword [cg_use_par], 0
    je .no_par
    emit 'if TARGET = 2',10,'  _AEL_STK = 0x800000',10,'else',10,'  _AEL_STK = 0x100000',10,'end if',10
    cmp dword [cg_has_func], 0
    je .par_nf
    emit '_AEL_FLOOR = 1',10
    jmp .par_f
.par_nf:
    emit '_AEL_FLOOR = 0',10
.par_f:
    lea rsi, [par_helpers]
    call print_str
.no_par:
    emit 'end if',10
    ; W^X: โค้ด = อ่าน/รันเท่านั้น ; ตัวแปร = อ่าน/เขียนเท่านั้น (ข้อมูลเขียนล้นก็ไปทับโค้ดไม่ได้)
.data_os:
    emit 'if ARCH <> 0',10,'  ir_rt_data '
    mov eax, [cg_has_func]
    call print_num
    emit 10,'else if KIND = 1 | KIND = 3 | KIND = 4 | KIND = 7',10,'section ',39,'.data',39,' data readable writeable',10
    cmp dword [cg_has_func], 0
    je .nf1
    emit '_aeloxis_stack_floor: dq 0',10
.nf1:
    emit 'else if KIND = 2',10,'segment readable writeable',10
    cmp dword [cg_has_func], 0
    je .nf2
    emit '_aeloxis_stack_floor: dq 0',10
.nf2:
    emit 'else if KIND = 5',10,'section ',39,'.note.GNU-stack',39,10,'section ',39,'.data',39,' writeable',10
    cmp dword [cg_has_func], 0
    je .nf3
    emit '_aeloxis_stack_floor: dq 0',10
.nf3:
    emit 'else if KIND = 6',10,'section ',39,'.data',39,' data readable writeable',10
    cmp dword [cg_has_func], 0
    je .nf4
    emit '_aeloxis_stack_floor: dq 0',10
.nf4:
    emit 'end if',10
.data_done:
    cmp dword [cg_use_protect], 0
    je .no_pfd
    emit 'if ARCH = 0',10,'_aeloxis_pf_sp: dq 0',10,'_aeloxis_pf_ip: dq 0',10,'_aeloxis_err: dq 0',10,'end if',10
.no_pfd:
    cmp dword [cg_use_par], 0
    je .no_pard
    lea rsi, [par_data]
    call print_str
.no_pard:
    call cg_emit_slots
    cmp dword [cg_use_mem], 0
    je .no_arena
    emit 'if ARCH = 0',10,'_aeloxis_arena_off: dq 0',10
    emit 'if KIND = 10',10,'_aeloxis_kend:',10,'  db (512 - (_aeloxis_kend - KBASE) mod 512) mod 512 dup 0',10,'  KSECT = (_aeloxis_kend - KBASE + 511) / 512',10,'end if',10
    emit 'if ~ definite ARENA_MB',10,'  if RAWK | KIND = 10',10,'    ARENA_MB = 1',10,'  else',10,'    ARENA_MB = 64',10,'  end if',10,'end if',10,'AEL_ARENA = ARENA_MB * 1048576',10,'align 16',10,'_aeloxis_arena:',10,'if RAWK & KIND <> 10',10,'  db AEL_ARENA dup 0',10,'else',10,'  rb AEL_ARENA',10,'end if',10,'end if',10
.no_arena:
    cmp dword [cg_use_os], 0
    je .no_idata
    emit 'if ARCH <> 0',10,'  ir_rt_imports',10,'else if TARGET = 1',10,'section ',39,'.idata',39,' import data readable writeable',10
    emit '  library kernel32, ',39,'kernel32.dll',39,10,'  include ',39,'api/kernel32.inc',39,10,'end if',10
.no_idata:
    cmp dword [cg_use_lib], 0
    je .no_tail
    call cg_lib_tail
.no_tail:
    emit 'if KIND = 8',10,'  ROMSZ = 512',10,'  while ROMSZ < $ + 1',10,'    ROMSZ = ROMSZ * 2',10,'  end while',10
    emit '  db ROMSZ - 1 - $ dup 0',10,'  ROMSUM = 0',10,'  repeat $',10,'    load ROMB:byte from % - 1',10,'    ROMSUM = ROMSUM + ROMB',10,'  end repeat',10
    emit '  db (0 - ROMSUM) and 0FFh',10                                  ; .rom : ขนาดยกกำลังสอง + ไบต์สุดท้ายทำให้ผลรวมทั้งไฟล์ = 0
    emit 'else if KIND = 9',10,'  db (512 - $ mod 512) mod 512 dup 0',10   ; .img : เต็มเซกเตอร์ 512 ไบต์
    emit 'end if',10
    cmp dword [cg_use_mem], 0
    jne .no_tail_k
    emit 'if KIND = 10',10,'_aeloxis_kend:',10,'  db (512 - (_aeloxis_kend - KBASE) mod 512) mod 512 dup 0',10,'  KSECT = (_aeloxis_kend - KBASE + 511) / 512',10,'end if',10
.no_tail_k:
    pop rbx
    ret

; ---- ข้อความคำสั่งของตัวดำเนินการ (rax = ซ้าย, rcx = ขวา) ----
ot_add db '  ir_add',10,0
ot_sub db '  ir_sub',10,0
ot_mul db '  ir_mul',10,0
ot_div db 0                     ; div/mod ไม่ได้มาจากตารางนี้ (cg_divop ปล่อย ir_div / ir_mod เอง)
ot_mod db 0
ot_eq  db '  ir_eq',10,0
ot_ne  db '  ir_ne',10,0
ot_gt  db '  ir_gt',10,0
ot_lt  db '  ir_lt',10,0
ot_ge  db '  ir_ge',10,0
ot_le  db '  ir_le',10,0
ot_and db '  ir_and',10,0
ot_or  db '  ir_or',10,0
ot_xor db '  ir_xor',10,0
fp_int_cmds dq fi_lt, fi_le, fi_gt, fi_ge, fi_eq, fi_isnan, fi_isinf, fi_toint, fi_str, fi_print, fi_bits, 0
fi_str db 'f_str',0
fi_print db 'f_print',0
fi_bits db 'f_bits',0
fi_lt db 'f_lt',0
fi_le db 'f_le',0
fi_gt db 'f_gt',0
fi_ge db 'f_ge',0
fi_eq db 'f_eq',0
fi_isnan db 'f_isnan',0
fi_isinf db 'f_isinf',0
fi_toint db 'f_toint',0
pr_fwl dq prf_f_add, prf_f_sub, prf_f_mul, prf_f_div, prf_f_sqrt, prf_f_neg, prf_f_abs, prf_f_bits, prf_f_frombits, prf_f_toint, prf_f_floor, prf_f_ceil, prf_f_trunc, prf_f_lt, prf_f_le, prf_f_gt, prf_f_ge, prf_f_eq, 0
prf_f_add db 'f_add',0
prf_f_sub db 'f_sub',0
prf_f_mul db 'f_mul',0
prf_f_div db 'f_div',0
prf_f_sqrt db 'f_sqrt',0
prf_f_neg db 'f_neg',0
prf_f_abs db 'f_abs',0
prf_f_bits db 'f_bits',0
prf_f_frombits db 'f_frombits',0
prf_f_toint db 'f_toint',0
prf_f_floor db 'f_floor',0
prf_f_ceil db 'f_ceil',0
prf_f_trunc db 'f_trunc',0
prf_f_lt db 'f_lt',0
prf_f_le db 'f_le',0
prf_f_gt db 'f_gt',0
prf_f_ge db 'f_ge',0
prf_f_eq db 'f_eq',0
po_rld db '  ir_rld ',0
po_xr2a db '  ir_xr2a ',0
po_rldb db '  ir_rldb ',0
po_xr2b db '  ir_xr2b ',0
po_rst db '  ir_rst ',0
po_a2xr db '  ir_a2xr ',0
po_rinc db '  ir_rinc ',0
po_xrinc db '  ir_xrinc ',0
po_rdec db '  ir_rdec ',0
po_xrdec db '  ir_xrdec ',0
po_rin db '  ir_rin ',0
po_xin db '  ir_xin ',0
po_rout db '  ir_rout ',0
po_xout db '  ir_xout ',0
xop_names:
    dq 0, xo_add, xo_sub, xo_eq, xo_ne, xo_gt, xo_lt, xo_ge, xo_le, 0
    dq xo_mul, xo_div, 0, 0, 0, 0, 0
xo_add db '  ir_xadd ',0
xo_sub db '  ir_xsub ',0
xo_eq db '  ir_xeq ',0
xo_ne db '  ir_xne ',0
xo_gt db '  ir_xgt ',0
xo_lt db '  ir_xlt ',0
xo_ge db '  ir_xge ',0
xo_le db '  ir_xle ',0
xo_mul db '  ir_xmul ',0
xo_div db '  ir_xdiv ',0
fx_sqrt db 'f_sqrt',0
fop_names:
    dq 0, fo_add, fo_sub, fo_eq, fo_ne, fo_gt, fo_lt, fo_ge, fo_le, 0
    dq fo_mul, fo_div, 0, 0, 0, 0, 0
fo_add db '  ir_fadd',10,0
fo_sub db '  ir_fsub',10,0
fo_eq db '  ir_feq',10,0
fo_ne db '  ir_fne',10,0
fo_gt db '  ir_fgt',10,0
fo_lt db '  ir_flt',10,0
fo_ge db '  ir_fge',10,0
fo_le db '  ir_fle',10,0
fo_mul db '  ir_fmul',10,0
fo_div db '  ir_fdiv',10,0
e_opt_bad db 'is not an option or enum name here (single quotes hold a command option or an enum member; text goes in double quotes)',0
e_float_mod db 'the % operator works only on integers (a float has no remainder here; use in:math)',0
op_table:
    dq 0, ot_add, ot_sub, ot_eq, ot_ne, ot_gt, ot_lt, ot_ge, ot_le, 0
    dq ot_mul, ot_div, ot_mod, ot_and, ot_or, ot_xor, 0
