; axlib_core - แกนของ axlib (ไม่รู้จัก OS):  .axl (Aeloxislibc) --แปลเป็น--> ข้อความ fasm (inc.txt) --เข้ารหัส ChaCha20 + MAC SipHash--> .bin
;
;   axl_build(rsi = ข้อความ .axl, rdx = ความยาว, ecx = โหมด)   โหมด 0 = สร้าง .bin   1 = แค่แปลเป็นข้อความ fasm (axlib -t)
;   ผลลัพธ์: eax = 0 สำเร็จ  -> axl_res_ptr / axl_res_len = ไฟล์ที่ต้องเขียน
;            eax = 1 ผิด     -> axl_err_msg (ข้อความ z) + axl_err_line
;
;   ภาษา Aeloxislibc (ลดความยากของ asm แต่ยังคุมได้หมด) :
;     บรรทัดที่ไม่ใช่ fn ... end ผ่านไปตรง ๆ (name: desc: hint: doc cmd ... และบรรทัด asm ที่ย่อหน้า)
;     fn ชื่อ(p, n) [needs] ... end   =  cmd ชื่อ 2 needs  + ตัวโค้ดที่แปลแล้ว   (พารามิเตอร์: rax rcx rdx r8 ตามลำดับ ; p: f = double ใส่ xmm)
;       int a, b        ตัวแปรจำนวนเต็ม (r9 r10)      f64 s, c     ตัวแปร double (xmm ว่างตัวถัดไป)
;       reg x = rdx     ผูกชื่อกับรีจิสเตอร์เอง (ห้าม rbx rbp rsp rsi rdi r12-r15 : ตัวแปลง/ออปติไมเซอร์ของ Aeloxis ใช้อยู่ ; r11 = ที่พักของ bits())
;       a = b | a op= b | a = b op c      op: + - * / & | ^ << >> >>>   (จำนวนเต็ม: add sub imul and or xor shl shr sar ; double: addsd subsd mulsd divsd andpd xorpd)
;       a = sqrt(b)     [p]  [p + i*8]  u8[p]  u16[p]  u32[p]  i32[p]  f64[p]    อ่าน/เขียนหน่วยความจำ
;       a = bits(0x3FF0000000000000)    ใส่บิตของ double เข้า xmm
;       while a < b ... end   if a < b ... else ... end   break  continue  return x     (< <= > >= == != ; <u <=u >u >=u ไม่มีเครื่องหมาย ; double ใช้ < <= > >= ได้ NaN = เท็จ)
;       asm mov rax, 1  ใส่บรรทัด asm ตรง ๆ
;   ทุกข้อผิดพลาดบอกเลขบรรทัด ; ใช้ชื่อที่ไม่ได้ประกาศ / ลืม end / ใช้รีจิสเตอร์ต้องห้าม = หยุดทันที (ไม่สร้าง .bin)


macro axl_fail msg
    lea rsi, [msg]
    jmp axl_error
end macro

axl_error:                              ; rsi = ข้อความ
    mov [axl_err_msg], rsi
    mov rax, [axl_line]
    mov [axl_err_line], rax
    mov rsp, [axl_sp]
    mov eax, 1
    jmp axl_build_ret

; ---- ส่งออกข้อความ ----
axl_emit_ch:                            ; al
    mov rdx, [axl_tp]
    lea rcx, [axl_t+AXL_T_MAX-8]
    cmp rdx, rcx
    jae .big
    mov [rdx], al
    inc rdx
    mov [axl_tp], rdx
    ret
.big:
    axl_fail e_axl_big
axl_emit_z:                             ; rsi = ข้อความ z
.l:
    mov al, [rsi]
    test al, al
    jz .r
    push rsi
    call axl_emit_ch
    pop rsi
    inc rsi
    jmp .l
.r:
    ret
axl_emit_nl:
    mov al, 10
    jmp axl_emit_ch
macro emz s
    lea rsi, [s]
    call axl_emit_z
end macro
macro emo o                             ; ข้อความของ operand (o = ที่อยู่ struct)
    lea rsi, [o+2]
    call axl_emit_z
end macro
axl_emit_dec:                           ; eax = เลขฐานสิบ
    lea rdi, [axl_tmp+40]
    mov byte [rdi], 0
    mov ecx, 10
@@:
    xor edx, edx
    div ecx
    add dl, '0'
    dec rdi
    mov [rdi], dl
    test eax, eax
    jnz @b
    mov rsi, rdi
    jmp axl_emit_z

; ---- อ่านข้อความบรรทัดปัจจุบัน : [axl_cp] = ตำแหน่ง , [axl_le] = จบบรรทัด ----
axl_skip_sp:
    mov rsi, [axl_cp]
.l:
    cmp rsi, [axl_le]
    jae .r
    cmp byte [rsi], ' '
    je .a
    cmp byte [rsi], 9
    jne .r
.a:
    inc rsi
    jmp .l
.r:
    mov [axl_cp], rsi
    ret
axl_at_end:                             ; ZF=1 ถ้าถึงจบบรรทัด (หลังข้ามช่องว่าง)
    call axl_skip_sp
    mov rsi, [axl_cp]
    cmp rsi, [axl_le]
    jae .y
    cmp byte [rsi], '#'
    je .y
    or eax, 1                           ; ZF=0
    ret
.y:
    xor eax, eax                        ; ZF=1
    ret
axl_is_idc:                             ; al : CF=1 ถ้าเป็นตัวอักษรชื่อ (a-z A-Z 0-9 _)
    cmp al, '_'
    je .y
    cmp al, '0'
    jb .n
    cmp al, '9'
    jbe .y
    cmp al, 'A'
    jb .n
    cmp al, 'Z'
    jbe .y
    cmp al, 'a'
    jb .n
    cmp al, 'z'
    jbe .y
.n:
    clc
    ret
.y:
    stc
    ret
axl_ident:                              ; อ่านชื่อที่ cp -> axl_id (z, ยาว <= 31) ; eax = ความยาว (0 = ไม่ใช่ชื่อ)
    call axl_skip_sp
    mov rsi, [axl_cp]
    lea rdi, [axl_id]
    xor ecx, ecx
.l:
    cmp rsi, [axl_le]
    jae .e
    mov al, [rsi]
    push rcx
    call axl_is_idc
    pop rcx
    jnc .e
    cmp ecx, 31
    jae .long
    mov [rdi+rcx], al
    inc ecx
    inc rsi
    jmp .l
.long:
    axl_fail e_axl_idlong
.e:
    mov byte [rdi+rcx], 0
    test ecx, ecx
    jz .none
    cmp byte [axl_id], '0'
    jb .ok
    cmp byte [axl_id], '9'
    ja .ok
    xor ecx, ecx                        ; เริ่มด้วยเลข = ไม่ใช่ชื่อ
    jmp .none
.ok:
    mov [axl_cp], rsi
.none:
    mov eax, ecx
    ret
axl_idis:                               ; rsi = ข้อความ z -> ZF=1 ถ้าเท่ากับ axl_id
    lea rdi, [axl_id]
.l:
    mov al, [rsi]
    cmp al, [rdi]
    jne .n
    test al, al
    jz .y
    inc rsi
    inc rdi
    jmp .l
.n:
    or eax, 1
    ret
.y:
    xor eax, eax
    ret
macro idis s
    lea rsi, [s]
    call axl_idis
end macro

; ---- ตารางตัวแปร ----
axl_sym_find:                           ; axl_id -> eax = index หรือ -1
    xor ecx, ecx
.l:
    cmp ecx, [axl_nsym]
    jae .no
    mov eax, ecx
    imul eax, 32
    lea rdi, [axl_syms+rax]
    lea rsi, [axl_id]
.c:
    mov al, [rsi]
    cmp al, [rdi]
    jne .next
    test al, al
    jz .yes
    inc rsi
    inc rdi
    jmp .c
.next:
    inc ecx
    jmp .l
.yes:
    mov eax, ecx
    ret
.no:
    mov eax, -1
    ret
axl_reg_used:                           ; rsi = ชื่อรีจิสเตอร์ z -> ZF=1 ถ้ามีตัวแปรใช้อยู่แล้ว
    xor ecx, ecx
.l:
    cmp ecx, [axl_nsym]
    jae .no
    mov eax, ecx
    imul eax, 32
    lea rdi, [axl_syms+rax+17]
    push rsi
.c:
    mov al, [rsi]
    cmp al, [rdi]
    jne .next
    test al, al
    jz .yes
    inc rsi
    inc rdi
    jmp .c
.next:
    pop rsi
    inc ecx
    jmp .l
.yes:
    pop rsi
    xor eax, eax
    ret
.no:
    or eax, 1
    ret
axl_sym_add:                            ; axl_id = ชื่อ , bl = ชนิด (1 int, 2 f64) , rsi = ชื่อรีจิสเตอร์ z
    push rsi
    call axl_sym_find
    pop rsi
    cmp eax, -1
    jne .dup
    mov eax, [axl_nsym]
    cmp eax, AXL_SYM_MAX
    jae .full
    inc dword [axl_nsym]
    imul eax, 32
    lea rdi, [axl_syms+rax]
    push rsi
    lea rsi, [axl_id]
.n:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    test al, al
    jnz .n
    pop rsi
    mov eax, [axl_nsym]
    dec eax
    imul eax, 32
    lea rdi, [axl_syms+rax]
    mov [rdi+16], bl
    add rdi, 17
.r:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    test al, al
    jnz .r
    ret
.dup:
    axl_fail e_axl_dup
.full:
    axl_fail e_axl_full

; ---- operand : struct = [kind 1][elt 1][ข้อความ z 126] ----
OP_NONE = 0
OP_INT  = 1
OP_F64  = 2
OP_IMM  = 3
OP_MEM  = 4
OP_BITS = 5

axl_cpy_id:                             ; เติม axl_id ต่อท้ายที่ rdi
    lea rsi, [axl_id]
.l:
    mov al, [rsi]
    test al, al
    jz .r
    mov [rdi], al
    inc rsi
    inc rdi
    jmp .l
.r:
    ret
axl_parse_op:                           ; rbx = struct ปลายทาง
    push r12
    push r13
    mov byte [rbx], OP_NONE
    mov byte [rbx+1], 0
    call axl_skip_sp
    mov rsi, [axl_cp]
    cmp rsi, [axl_le]
    jae .need
    mov al, [rsi]
    cmp al, '['
    je .mem0
    cmp al, '-'
    je .num
    cmp al, '0'
    jb .idq
    cmp al, '9'
    jbe .num
.idq:
    call axl_ident
    test eax, eax
    jz .need
    mov rsi, [axl_cp]
    cmp rsi, [axl_le]
    jae .sym
    cmp byte [rsi], '['
    je .sized
    cmp byte [rsi], '('
    jne .sym
    idis s_bits
    jne .sym
    mov rsi, [axl_cp]
    inc rsi                             ; bits ( ตัวเลข )
    mov [axl_cp], rsi
    call axl_skip_sp
    lea rdi, [rbx+2]
    call axl_number
    call axl_skip_sp
    mov rsi, [axl_cp]
    cmp rsi, [axl_le]
    jae .paren
    cmp byte [rsi], ')'
    jne .paren
    inc rsi
    mov [axl_cp], rsi
    mov byte [rbx], OP_BITS
    jmp .out
.paren:
    axl_fail e_axl_paren
.sized:
    idis s_u8
    jne @f
    mov r12d, 1
    jmp .e1
@@:
    idis s_u16
    jne @f
    mov r12d, 2
    jmp .e1
@@:
    idis s_u32
    jne @f
    mov r12d, 3
    jmp .e1
@@:
    idis s_i32
    jne @f
    mov r12d, 4
    jmp .e1
@@:
    idis s_q
    jne @f
    xor r12d, r12d
    jmp .e1
@@:
    idis s_f64
    jne @f
    mov r12d, 5
    jmp .e1
@@:
    axl_fail e_axl_elt
.e1:
    mov [rbx+1], r12b
    jmp .mem
.mem0:
    mov byte [rbx+1], 0
.mem:
    call axl_parse_mem
    mov byte [rbx], OP_MEM
    jmp .out
.sym:
    call axl_sym_find
    cmp eax, -1
    je .unk
    imul eax, 32
    lea rsi, [axl_syms+rax+17]
    movzx ecx, byte [axl_syms+rax+16]
    mov byte [rbx], cl
    lea rdi, [rbx+2]
.c:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    test al, al
    jnz .c
    jmp .out
.unk:
    axl_fail e_axl_unk
.num:
    lea rdi, [rbx+2]
    call axl_number
    mov byte [rbx], OP_IMM
.out:
    pop r13
    pop r12
    ret
.need:
    axl_fail e_axl_operand

axl_number:                             ; อ่านตัวเลข ([-]digits หรือ 0x...) ที่ cp -> rdi (z)
    mov rsi, [axl_cp]
    xor ecx, ecx
    cmp rsi, [axl_le]
    jae .bad
    cmp byte [rsi], '-'
    jne .d
    mov byte [rdi], '-'
    inc rdi
    inc rsi
.d:
    cmp rsi, [axl_le]
    jae .bad
    cmp byte [rsi], '0'
    jb .bad
    cmp byte [rsi], '9'
    ja .bad
.l:
    cmp rsi, [axl_le]
    jae .e
    mov al, [rsi]
    cmp al, '0'
    jb .e
    cmp al, '9'
    jbe .t
    cmp al, 'x'
    je .t
    cmp al, 'X'
    je .t
    cmp al, 'A'
    jb .e
    cmp al, 'F'
    jbe .t
    cmp al, 'a'
    jb .e
    cmp al, 'f'
    ja .e
.t:
    cmp ecx, 40
    jae .bad
    mov [rdi], al
    inc rdi
    inc rsi
    inc ecx
    jmp .l
.e:
    mov byte [rdi], 0
    mov [axl_cp], rsi
    ret
.bad:
    axl_fail e_axl_operand

axl_parse_mem:                          ; cp ที่ '[' : แปลงชื่อในวงเล็บเป็นรีจิสเตอร์ -> rbx+2
    push r12
    lea rdi, [rbx+2]
    mov rsi, [axl_cp]
    cmp rsi, [axl_le]
    jae .bad
    cmp byte [rsi], '['
    jne .bad
    mov byte [rdi], '['
    inc rdi
    inc rsi
    mov [axl_cp], rsi
.l:
    mov rsi, [axl_cp]
    cmp rsi, [axl_le]
    jae .bad
    mov al, [rsi]
    cmp al, ']'
    je .done
    push rax
    call axl_is_idc
    pop rax
    jnc .copy
    cmp al, '0'
    jb .name
    cmp al, '9'
    ja .name
.copy:
    mov rsi, [axl_cp]
    mov al, [rsi]
    lea rcx, [rbx+120]
    cmp rdi, rcx
    jae .bad
    mov [rdi], al
    inc rdi
    inc rsi
    mov [axl_cp], rsi
    jmp .l
.name:
    push rdi
    call axl_ident
    pop rdi
    test eax, eax
    jz .bad
    push rdi
    call axl_sym_find
    pop rdi
    cmp eax, -1
    je .unk
    imul eax, 32
    cmp byte [axl_syms+rax+16], 1
    jne .notint
    lea rsi, [axl_syms+rax+17]
.c:
    mov al, [rsi]
    test al, al
    jz .l
    mov [rdi], al
    inc rsi
    inc rdi
    jmp .c
.done:
    mov byte [rdi], ']'
    mov byte [rdi+1], 0
    mov rsi, [axl_cp]
    inc rsi
    mov [axl_cp], rsi
    pop r12
    ret
.unk:
    axl_fail e_axl_unk
.notint:
    axl_fail e_axl_memreg
.bad:
    axl_fail e_axl_mem

; ---- ชื่อรีจิสเตอร์ 32 บิตของรีจิสเตอร์ 64 บิต (rsi = ชื่อ z) -> axl_tmp ----
axl_reg32:
    lea rdi, [axl_tmp]
    mov al, [rsi+1]
    cmp al, '0'
    jb .std
    cmp al, '9'
    ja .std
    xor ecx, ecx                        ; r8..r15 : เติม d
.a:
    mov al, [rsi+rcx]
    test al, al
    jz .b
    mov [rdi+rcx], al
    inc ecx
    jmp .a
.b:
    mov byte [rdi+rcx], 'd'
    mov byte [rdi+rcx+1], 0
    ret
.std:
    mov byte [rdi], 'e'
    mov al, [rsi+1]
    mov [rdi+1], al
    mov al, [rsi+2]
    mov [rdi+2], al
    mov byte [rdi+3], 0
    ret

axl_ops_same:                           ; rbx, r12 = struct สองตัว -> ZF=1 ถ้าเป็นรีจิสเตอร์ตัวเดียวกัน
    movzx eax, byte [rbx]
    cmp al, [r12]
    jne .n
    cmp al, OP_INT
    je .c
    cmp al, OP_F64
    jne .n
.c:
    lea rsi, [rbx+2]
    lea rdi, [r12+2]
.l:
    mov al, [rsi]
    cmp al, [rdi]
    jne .n
    test al, al
    jz .y
    inc rsi
    inc rdi
    jmp .l
.n:
    or eax, 1
    ret
.y:
    xor eax, eax
    ret

; ---- gen_move : rbx = ปลายทาง , r12 = ต้นทาง ----
axl_gen_move:
    movzx eax, byte [rbx]
    cmp al, OP_INT
    je .dint
    cmp al, OP_F64
    je .dflt
    cmp al, OP_MEM
    je .dmem
    axl_fail e_axl_dst
.dint:
    movzx eax, byte [r12]
    cmp al, OP_INT
    je .i_i
    cmp al, OP_IMM
    je .i_i
    cmp al, OP_F64
    je .i_f
    cmp al, OP_MEM
    je .i_m
    axl_fail e_axl_src
.i_i:
    emz s_mov
    emo rbx
    emz s_comma
    emo r12
    jmp .nl
.i_f:
    emz s_movq
    emo rbx
    emz s_comma
    emo r12
    jmp .nl
.i_m:
    movzx eax, byte [r12+1]
    cmp eax, 0
    je .im_q
    cmp eax, 1
    je .im_u8
    cmp eax, 2
    je .im_u16
    cmp eax, 3
    je .im_u32
    cmp eax, 4
    je .im_i32
    axl_fail e_axl_src
.im_q:
    emz s_mov
    emo rbx
    emz s_comma_q
    emo r12
    jmp .nl
.im_u8:
    lea rsi, [rbx+2]
    call axl_reg32
    emz s_movzx
    emz axl_tmp
    emz s_comma_b
    emo r12
    jmp .nl
.im_u16:
    lea rsi, [rbx+2]
    call axl_reg32
    emz s_movzx
    emz axl_tmp
    emz s_comma_w
    emo r12
    jmp .nl
.im_u32:
    lea rsi, [rbx+2]
    call axl_reg32
    emz s_mov
    emz axl_tmp
    emz s_comma_d
    emo r12
    jmp .nl
.im_i32:
    emz s_movsxd
    emo rbx
    emz s_comma_d
    emo r12
    jmp .nl
.dflt:
    movzx eax, byte [r12]
    cmp al, OP_F64
    je .f_f
    cmp al, OP_INT
    je .f_i
    cmp al, OP_MEM
    je .f_m
    cmp al, OP_BITS
    je .f_b
    cmp al, OP_IMM
    je .f_imm
    axl_fail e_axl_src
.f_f:
    emz s_movapd
    emo rbx
    emz s_comma
    emo r12
    jmp .nl
.f_i:
    emz s_movq
    emo rbx
    emz s_comma
    emo r12
    jmp .nl
.f_m:
    cmp byte [r12+1], 0
    je @f
    cmp byte [r12+1], 5
    jne .ebad
@@:
    emz s_movsd
    emo rbx
    emz s_comma_q
    emo r12
    jmp .nl
.f_b:
    emz s_mov_r11
    emo r12
    call axl_emit_nl
    emz s_movq
    emo rbx
    emz s_comma_r11
    jmp .nl
.f_imm:
    cmp byte [r12+2], '0'
    jne .imm_bad
    cmp byte [r12+3], 0
    jne .imm_bad
    emz s_xorpd
    emo rbx
    emz s_comma
    emo rbx
    jmp .nl
.imm_bad:
    axl_fail e_axl_fimm
.dmem:
    movzx eax, byte [rbx+1]
    movzx ecx, byte [r12]
    cmp cl, OP_F64
    je .m_f
    cmp cl, OP_INT
    je .m_i
    cmp cl, OP_IMM
    je .m_imm
    axl_fail e_axl_src
.m_f:
    emz s_movsd_m
    emo rbx
    emz s_comma
    emo r12
    jmp .nl
.m_i:
    cmp eax, 0
    je .mi_q
    cmp eax, 3
    je .mi_d
    axl_fail e_axl_store
.mi_q:
    emz s_mov_q
    emo rbx
    emz s_comma
    emo r12
    jmp .nl
.mi_d:
    lea rsi, [r12+2]
    call axl_reg32
    emz s_mov_d
    emo rbx
    emz s_comma
    emz axl_tmp
    jmp .nl
.m_imm:
    emz s_mov_q
    emo rbx
    emz s_comma
    emo r12
.nl:
    jmp axl_emit_nl
.ebad:
    axl_fail e_axl_src

; ---- gen_op : rbx = ปลายทาง , r12 = ต้นทาง , r13d = รหัสตัวดำเนินการ (ดู axl_opnames) ----
;   รหัส: 0 +  1 -  2 *  3 /  4 &  5 |  6 ^  7 <<  8 >>  9 >>>
axl_gen_op:
    movzx eax, byte [rbx]
    cmp al, OP_INT
    je .int
    cmp al, OP_F64
    je .flt
    axl_fail e_axl_dst
.int:
    cmp r13d, 3
    je .nodiv
    movzx eax, byte [r12]
    cmp r13d, 7
    jae .shift
    cmp r13d, 2
    jne .plain
    cmp al, OP_IMM
    jne .plain
    emz s_imul
    emo rbx
    emz s_comma
    emo rbx
    emz s_comma
    emo r12
    jmp axl_emit_nl
.plain:
    lea rsi, [i_names]
    mov ecx, r13d
    shl ecx, 4
    add rsi, rcx
    call axl_emit_z
    emo rbx
    emz s_comma
    movzx eax, byte [r12]
    cmp al, OP_MEM
    jne .pi
    cmp byte [r12+1], 0
    jne .esz
    emz s_qword
.pi:
    cmp al, OP_F64
    je .esrc
    cmp al, OP_BITS
    je .esrc
    emo r12
    jmp axl_emit_nl
.shift:
    cmp al, OP_IMM
    jne .noshift
    lea rsi, [i_names]
    mov ecx, r13d
    shl ecx, 4
    add rsi, rcx
    call axl_emit_z
    emo rbx
    emz s_comma
    emo r12
    jmp axl_emit_nl
.flt:
    cmp r13d, 4
    je .fand
    cmp r13d, 6
    je .fxor
    cmp r13d, 3
    ja .eflt
    movzx eax, byte [r12]
    cmp al, OP_F64
    je .fok
    cmp al, OP_MEM
    jne .esrc
    cmp byte [r12+1], 0
    je .fok
    cmp byte [r12+1], 5
    jne .esz
.fok:
    lea rsi, [f_names]
    mov ecx, r13d
    shl ecx, 4
    add rsi, rcx
    call axl_emit_z
    emo rbx
    emz s_comma
    cmp byte [r12], OP_MEM
    jne @f
    emz s_qword
@@:
    emo r12
    jmp axl_emit_nl
.fand:
    emz s_andpd
    jmp .fx
.fxor:
    emz s_xorpd
.fx:
    cmp byte [r12], OP_F64
    jne .esrc
    emo rbx
    emz s_comma
    emo r12
    jmp axl_emit_nl
.nodiv:
    axl_fail e_axl_idiv
.noshift:
    axl_fail e_axl_shift
.eflt:
    axl_fail e_axl_fop
.esrc:
    axl_fail e_axl_src
.esz:
    axl_fail e_axl_size

; ---- statement ----
; อ่านตัวดำเนินการ (ชุดอักขระ + - * / & | ^ < > = !) ที่ cp -> axl_opw (z)
axl_read_opw:
    call axl_skip_sp
    mov rsi, [axl_cp]
    lea rdi, [axl_opw]
    xor ecx, ecx
.l:
    cmp rsi, [axl_le]
    jae .e
    mov al, [rsi]
    cmp al, '+'
    je .t
    cmp al, '-'
    je .t
    cmp al, '*'
    je .t
    cmp al, '/'
    je .t
    cmp al, '&'
    je .t
    cmp al, '|'
    je .t
    cmp al, '^'
    je .t
    cmp al, '<'
    je .t
    cmp al, '>'
    je .t
    cmp al, '='
    je .t
    cmp al, '!'
    jne .e
.t:
    cmp ecx, 6
    jae .e
    mov [rdi+rcx], al
    inc ecx
    inc rsi
    jmp .l
.e:
    mov byte [rdi+rcx], 0
    mov [axl_cp], rsi
    ret
axl_opw_is:                             ; rsi = z -> ZF=1 ถ้า axl_opw เท่ากัน
    lea rdi, [axl_opw]
.l:
    mov al, [rsi]
    cmp al, [rdi]
    jne .n
    test al, al
    jz .y
    inc rsi
    inc rdi
    jmp .l
.n:
    or eax, 1
    ret
.y:
    xor eax, eax
    ret
macro opwis s
    lea rsi, [s]
    call axl_opw_is
end macro
axl_binop_code:                         ; axl_opw (ไม่มี '=' ท้าย) -> eax = รหัส หรือ -1
    xor ecx, ecx
    lea rbx, [op_codes]
.l:
    cmp ecx, 10
    jae .no
    mov rsi, [rbx+rcx*8]
    push rcx
    call axl_opw_is
    pop rcx
    je .y
    inc ecx
    jmp .l
.y:
    mov eax, ecx
    ret
.no:
    mov eax, -1
    ret

; ตัดตัวอักษร '=' ท้าย axl_opw : eax = 1 ถ้ามี
axl_opw_strip_eq:
    lea rdi, [axl_opw]
    xor ecx, ecx
@@:
    cmp byte [rdi+rcx], 0
    je @f
    inc ecx
    jmp @b
@@:
    test ecx, ecx
    jz .no
    cmp byte [rdi+rcx-1], '='
    jne .no
    mov byte [rdi+rcx-1], 0
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

axl_stmt_assign:                        ; บรรทัดเป็น  ปลายทาง ตัวดำเนินการ ...
    push rbx
    push r12
    push r13
    lea rbx, [axl_op1]
    call axl_parse_op
    call axl_read_opw
    cmp byte [axl_opw], 0
    je .noop
    opwis s_eq
    je .assign
    call axl_opw_strip_eq
    test eax, eax
    jz .noop
    call axl_binop_code
    cmp eax, -1
    je .noop
    mov r13d, eax
    lea rbx, [axl_op2]
    call axl_parse_op
    call axl_at_end
    jne .extra
    lea rbx, [axl_op1]
    lea r12, [axl_op2]
    call axl_gen_op
    jmp .ok
.assign:
    call axl_skip_sp
    mov rsi, [axl_cp]
    lea rdi, [s_sqrt]
    mov ecx, 5
    xor edx, edx
.sq:
    mov rax, rsi
    add rax, rcx
    cmp rax, [axl_le]
    ja .nosq
    mov al, [rsi+rdx]
    cmp al, [rdi+rdx]
    jne .nosq
    inc edx
    cmp edx, ecx
    jb .sq
    add rsi, 5
    mov [axl_cp], rsi
    lea rbx, [axl_op2]
    call axl_parse_op
    call axl_skip_sp
    mov rsi, [axl_cp]
    cmp rsi, [axl_le]
    jae .paren
    cmp byte [rsi], ')'
    jne .paren
    inc rsi
    mov [axl_cp], rsi
    call axl_at_end
    jne .extra
    cmp byte [axl_op1], OP_F64
    jne .sqt
    movzx eax, byte [axl_op2]
    cmp al, OP_F64
    je .sqok
    cmp al, OP_MEM
    jne .sqt
.sqok:
    emz s_sqrtsd
    emo axl_op1
    emz s_comma
    cmp byte [axl_op2], OP_MEM
    jne @f
    emz s_qword
@@:
    emo axl_op2
    call axl_emit_nl
    jmp .ok
.nosq:
    lea rbx, [axl_op2]
    call axl_parse_op
    call axl_at_end
    jne .three
    lea rbx, [axl_op1]
    lea r12, [axl_op2]
    call axl_gen_move
    jmp .ok
.three:
    call axl_read_opw
    call axl_binop_code
    cmp eax, -1
    je .noop
    mov r13d, eax
    lea rbx, [axl_op3]
    call axl_parse_op
    call axl_at_end
    jne .extra
    cmp byte [axl_op1], OP_INT
    je .t_ok
    cmp byte [axl_op1], OP_F64
    jne .tmem
.t_ok:
    lea rbx, [axl_op1]
    lea r12, [axl_op2]
    call axl_ops_same
    je .t_same
    lea rbx, [axl_op1]
    lea r12, [axl_op3]
    call axl_ops_same
    jne .t_move
    cmp r13d, 4
    jbe @f
    cmp r13d, 6
    ja .t_nc
@@:
    cmp r13d, 3
    je .t_nc
    cmp r13d, 1
    je .t_nc
    lea rbx, [axl_op1]
    lea r12, [axl_op2]
    call axl_gen_op
    jmp .ok
.t_nc:
    axl_fail e_axl_alias
.t_move:
    lea rbx, [axl_op1]
    lea r12, [axl_op2]
    call axl_gen_move
.t_same:
    lea rbx, [axl_op1]
    lea r12, [axl_op3]
    call axl_gen_op
.ok:
    pop r13
    pop r12
    pop rbx
    ret
.tmem:
    axl_fail e_axl_3mem
.noop:
    axl_fail e_axl_stmt
.extra:
    axl_fail e_axl_extra
.paren:
    axl_fail e_axl_paren
.sqt:
    axl_fail e_axl_sqrt

; ---- เงื่อนไข : แปลงเป็น cmp + กระโดดไป "ป้ายเท็จ" : edi = เลขบล็อก , esi = 'l' (if) หรือ 'e' (while) ----
axl_cond:                               ; eax = id , ecx = ตัวอักษรป้าย
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r14d, eax
    mov r15d, ecx
    lea rbx, [axl_op1]
    call axl_parse_op
    call axl_read_opw
    xor r13d, r13d                      ; รหัสเงื่อนไข 0 <,1 <=,2 >,3 >=,4 ==,5 !=
    mov r12d, 0                         ; 1 = ไม่มีเครื่องหมาย
    lea rax, [axl_opw]
    xor ecx, ecx
@@:
    cmp byte [rax+rcx], 0
    je @f
    inc ecx
    jmp @b
@@:
    test ecx, ecx
    jz .bad
    cmp byte [rax+rcx-1], 'u'
    jne @f
    mov r12d, 1
    mov byte [rax+rcx-1], 0
@@:
    opwis s_lt
    mov r13d, 0
    je .cc
    opwis s_le
    mov r13d, 1
    je .cc
    opwis s_gt
    mov r13d, 2
    je .cc
    opwis s_ge
    mov r13d, 3
    je .cc
    opwis s_eqeq
    mov r13d, 4
    je .cc
    opwis s_ne
    mov r13d, 5
    je .cc
    jmp .bad
.cc:
    lea rbx, [axl_op2]
    call axl_parse_op
    call axl_at_end
    jne .extra
    cmp byte [axl_op1], OP_F64
    je .fc
    cmp byte [axl_op1], OP_INT
    je .ic
    cmp byte [axl_op1], OP_MEM
    jne .bad
.ic:
    cmp byte [axl_op2], OP_F64
    je .bad
    cmp byte [axl_op1], OP_MEM
    jne @f
    cmp byte [axl_op2], OP_MEM
    je .bad
@@:
    emz s_cmp
    cmp byte [axl_op1], OP_MEM
    jne @f
    emz s_qword
@@:
    emo axl_op1
    emz s_comma
    cmp byte [axl_op2], OP_MEM
    jne @f
    emz s_qword
@@:
    emo axl_op2
    call axl_emit_nl
    emz s_j
    lea rsi, [jt_signed]
    test r12d, r12d
    jz @f
    lea rsi, [jt_unsigned]
@@:
    mov eax, r13d
    imul eax, 4
    add rsi, rax
    call axl_emit_z
    jmp .lab
.fc:
    cmp byte [axl_op2], OP_F64
    jne .bad
    cmp r13d, 3
    ja .fcbad
    test r12d, r12d
    jnz .bad
    emz s_ucomisd
    cmp r13d, 2
    jae .dir
    emo axl_op2                         ; a < b , a <= b : ucomisd b, a
    emz s_comma
    emo axl_op1
    jmp .fj
.dir:
    emo axl_op1                         ; a > b , a >= b : ucomisd a, b
    emz s_comma
    emo axl_op2
.fj:
    call axl_emit_nl
    emz s_j
    lea rsi, [jt_float]
    mov eax, r13d
    imul eax, 4
    add rsi, rax
    call axl_emit_z
.lab:
    emz s_dotax
    mov eax, r14d
    call axl_emit_dec
    mov eax, r15d
    call axl_emit_ch
    call axl_emit_nl
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.fcbad:
    axl_fail e_axl_fcmp
.bad:
    axl_fail e_axl_cond
.extra:
    axl_fail e_axl_extra

; ---- บล็อก (while / if) ----
axl_blk_push:                           ; al = ชนิด ('w' / 'i') -> eax = id
    mov ecx, [axl_bsp]
    cmp ecx, 16
    jae .deep
    mov edx, [axl_bnext]
    inc dword [axl_bnext]
    imul ecx, 8
    lea rsi, [axl_blk+rcx]
    mov [rsi], al
    mov byte [rsi+1], 0
    mov [rsi+4], edx
    inc dword [axl_bsp]
    mov eax, edx
    ret
.deep:
    axl_fail e_axl_deep

axl_label:                              ; eax = id , ecx = ตัวอักษร  -> "  .axNx:"
    push rcx
    push rax
    emz s_labpre
    pop rax
    call axl_emit_dec
    pop rax
    call axl_emit_ch
    mov al, ':'
    call axl_emit_ch
    jmp axl_emit_nl
axl_jmp:                                ; eax = id , ecx = ตัวอักษร
    push rcx
    push rax
    emz s_jmpax
    pop rax
    call axl_emit_dec
    pop rax
    call axl_emit_ch
    jmp axl_emit_nl

axl_find_while:                         ; -> eax = id ของ while ในสุด (หรือ error)
    mov ecx, [axl_bsp]
.l:
    test ecx, ecx
    jz .none
    dec ecx
    mov eax, ecx
    imul eax, 8
    cmp byte [axl_blk+rax], 'w'
    jne .l
    mov eax, [axl_blk+rax+4]
    ret
.none:
    axl_fail e_axl_nowhile

axl_stmt:                               ; cp = หลังช่องว่างนำหน้าของบรรทัดในตัว fn
    push rbx
    push r12
    push r13
    call axl_ident
    test eax, eax
    jz .assign0
    idis s_int
    je .k_int
    idis s_f64
    je .k_f64
    idis s_reg
    je .k_reg
    idis s_while
    je .k_while
    idis s_if
    je .k_if
    idis s_else
    je .k_else
    idis s_end
    je .k_end
    idis s_break
    je .k_break
    idis s_continue
    je .k_cont
    idis s_return
    je .k_ret
    idis s_asm
    je .k_asm
    mov rsi, [axl_lp0]                  ; ไม่ใช่คำสำคัญ = การกำหนดค่า : ย้อน cp ไปต้นคำสั่ง
    mov [axl_cp], rsi
.assign0:
    call axl_stmt_assign
    jmp .done
.k_int:
    mov dword [axl_decl_kind], 1
    jmp .decl
.k_f64:
    mov rsi, [axl_cp]                   ; f64[p] = x  (เขียนลงหน่วยความจำ) ไม่ใช่การประกาศ
    cmp rsi, [axl_le]
    jae @f
    cmp byte [rsi], '['
    jne @f
    mov rsi, [axl_lp0]
    mov [axl_cp], rsi
    jmp .assign0
@@:
    mov dword [axl_decl_kind], 2
.decl:
    call axl_ident
    test eax, eax
    jz .dname
    cmp dword [axl_decl_kind], 1
    jne .dflt
    xor r12d, r12d
.dtry:
    cmp r12d, 2
    jae .dout
    lea rsi, [int_pool]
    mov rsi, [rsi+r12*8]
    push rsi
    call axl_reg_used
    pop rsi
    je .dnext
    mov ebx, 1
    call axl_sym_add
    jmp .dmore
.dnext:
    inc r12d
    jmp .dtry
.dout:
    axl_fail e_axl_noint
.dflt:
    xor r12d, r12d
.ftry:
    cmp r12d, 8
    jae .fout
    lea rsi, [flt_pool]
    mov rsi, [rsi+r12*8]
    push rsi
    call axl_reg_used
    pop rsi
    je .fnext
    mov ebx, 2
    call axl_sym_add
    jmp .dmore
.fnext:
    inc r12d
    jmp .ftry
.fout:
    axl_fail e_axl_noflt
.dmore:
    call axl_skip_sp
    mov rsi, [axl_cp]
    cmp rsi, [axl_le]
    jae .done
    cmp byte [rsi], ','
    jne .done
    inc rsi
    mov [axl_cp], rsi
    jmp .decl
.dname:
    axl_fail e_axl_declname
.k_reg:
    call axl_ident
    test eax, eax
    jz .dname
    call axl_skip_sp
    mov rsi, [axl_cp]
    cmp rsi, [axl_le]
    jae .regsyn
    cmp byte [rsi], '='
    jne .regsyn
    inc rsi
    mov [axl_cp], rsi
    lea rdi, [axl_id2]
    lea rsi, [axl_id]
@@:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    test al, al
    jnz @b
    call axl_ident                       ; ชื่อรีจิสเตอร์ -> axl_id
    test eax, eax
    jz .regsyn
    lea rsi, [axl_id]
    call axl_check_reg                   ; eax = ชนิด (1 int / 2 f64) หรือ error
    mov ebx, eax
    lea rdi, [axl_regtmp]
    lea rsi, [axl_id]
@@:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    test al, al
    jnz @b
    lea rdi, [axl_id]
    lea rsi, [axl_id2]
@@:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    test al, al
    jnz @b
    lea rsi, [axl_regtmp]
    call axl_sym_add
    jmp .done
.regsyn:
    axl_fail e_axl_regsyn
.k_while:
    mov al, 'w'
    call axl_blk_push
    mov r12d, eax
    mov ecx, 's'
    call axl_label
    mov eax, r12d
    mov ecx, 'e'
    call axl_cond
    jmp .done
.k_if:
    mov al, 'i'
    call axl_blk_push
    mov ecx, 'l'
    call axl_cond
    jmp .done
.k_else:
    mov ecx, [axl_bsp]
    test ecx, ecx
    jz .noblk
    dec ecx
    imul ecx, 8
    cmp byte [axl_blk+rcx], 'i'
    jne .noblk
    cmp byte [axl_blk+rcx+1], 0
    jne .noblk
    mov byte [axl_blk+rcx+1], 1
    mov eax, [axl_blk+rcx+4]
    mov r12d, eax
    mov ecx, 'e'
    call axl_jmp
    mov eax, r12d
    mov ecx, 'l'
    call axl_label
    jmp .done
.k_end:
    mov ecx, [axl_bsp]
    test ecx, ecx
    jz .noblk
    dec ecx
    imul ecx, 8
    movzx eax, byte [axl_blk+rcx]
    mov r13d, eax
    movzx r12d, byte [axl_blk+rcx+1]
    mov eax, [axl_blk+rcx+4]
    dec dword [axl_bsp]
    mov ebx, eax
    cmp r13d, 'w'
    jne .e_if
    mov ecx, 's'
    call axl_jmp
    mov eax, ebx
    mov ecx, 'e'
    call axl_label
    jmp .done
.e_if:
    test r12d, r12d
    jnz .e_else
    mov eax, ebx
    mov ecx, 'l'
    call axl_label
.e_else:
    mov eax, ebx
    mov ecx, 'e'
    call axl_label
    jmp .done
.noblk:
    axl_fail e_axl_noblk
.k_break:
    call axl_find_while
    mov ecx, 'e'
    call axl_jmp
    jmp .done
.k_cont:
    call axl_find_while
    mov ecx, 's'
    call axl_jmp
    jmp .done
.k_ret:
    call axl_at_end
    je .r_jmp
    lea rbx, [axl_op1]
    call axl_parse_op
    call axl_at_end
    jne .extra
    movzx eax, byte [axl_op1]
    cmp al, OP_INT
    je .r_int
    cmp al, OP_IMM
    je .r_int
    cmp al, OP_F64
    je .r_f
    cmp al, OP_MEM
    je .r_int
    axl_fail e_axl_src
.r_int:
    cmp al, OP_INT
    jne .r_go
    cmp dword [axl_op1+2], 'rax'         ; 'rax\0' (4 ไบต์) : อยู่ใน rax แล้ว
    je .r_jmp
.r_go:
    mov byte [axl_op0], OP_INT
    mov dword [axl_op0+2], 'rax'
    lea rbx, [axl_op0]
    lea r12, [axl_op1]
    call axl_gen_move
    jmp .r_jmp
.r_f:
    mov byte [axl_op0], OP_INT
    mov dword [axl_op0+2], 'rax'
    lea rbx, [axl_op0]
    lea r12, [axl_op1]
    call axl_gen_move
.r_jmp:
    mov dword [axl_ret_used], 1
    emz s_jmpret
    jmp .done
.k_asm:
    call axl_skip_sp
    emz s_indent
    mov rsi, [axl_cp]
.a:
    cmp rsi, [axl_le]
    jae .a_done
    mov al, [rsi]
    push rsi
    call axl_emit_ch
    pop rsi
    inc rsi
    jmp .a
.a_done:
    call axl_emit_nl
    jmp .done
.extra:
    axl_fail e_axl_extra
.done:
    pop r13
    pop r12
    pop rbx
    ret

; ตรวจชื่อรีจิสเตอร์ของ `reg` : rsi = ชื่อ -> eax = ชนิด ; ห้ามใช้ตัวที่ Aeloxis ใช้เก็บตัวแปรลูป
axl_check_reg:
    lea rdi, [ok_int_regs]
.l:
    cmp byte [rdi], 0
    je .xmm
    push rsi
    push rdi
.c:
    mov al, [rsi]
    cmp al, [rdi]
    jne .n
    test al, al
    jz .yes
    inc rsi
    inc rdi
    jmp .c
.n:
    pop rdi
    pop rsi
@@:
    cmp byte [rdi], 0
    je @f
    inc rdi
    jmp @b
@@:
    inc rdi
    jmp .l
.yes:
    pop rdi
    pop rsi
    mov eax, 1
    ret
.xmm:
    cmp byte [rsi], 'x'
    jne .bad
    cmp byte [rsi+1], 'm'
    jne .bad
    cmp byte [rsi+2], 'm'
    jne .bad
    movzx eax, byte [rsi+3]
    cmp al, '0'
    jb .bad
    cmp al, '7'
    ja .bad
    cmp byte [rsi+4], 0
    jne .bad
    mov eax, 2
    ret
.bad:
    axl_fail e_axl_badreg

; ---- fn ชื่อ(p, n: f) [needs] ----
axl_fn_begin:
    push rbx
    push r12
    push r13
    mov dword [axl_nsym], 0
    mov dword [axl_bsp], 0
    mov dword [axl_bnext], 0
    mov dword [axl_ret_used], 0
    mov dword [axl_in_fn], 1
    mov rax, [axl_ls]
    add rax, 3
    mov [axl_cp], rax
    call axl_ident
    test eax, eax
    jz .name
    emz s_cmd
    lea rsi, [axl_id]
    call axl_emit_z
    lea rdi, [axl_fname]
    lea rsi, [axl_id]
@@:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    test al, al
    jnz @b
    call axl_skip_sp
    mov rsi, [axl_cp]
    cmp rsi, [axl_le]
    jae .syn
    cmp byte [rsi], '('
    jne .syn
    inc rsi
    mov [axl_cp], rsi
    xor r12d, r12d                      ; จำนวนพารามิเตอร์
    mov dword [axl_nflt], 0
    ; รอบแรก: นับพารามิเตอร์ + สร้างตัวแปร ; ข้อความโหลด xmm เก็บใน axl_pre
    mov qword [axl_pre_n], 0
    mov byte [axl_pre], 0
.p:
    call axl_skip_sp
    mov rsi, [axl_cp]
    cmp rsi, [axl_le]
    jae .syn
    cmp byte [rsi], ')'
    je .pclose
    call axl_ident
    test eax, eax
    jz .syn
    cmp r12d, 4
    jae .many
    mov ebx, 1
    lea rax, [arg_regs]
    mov r13, [rax+r12*8]                ; ชื่อรีจิสเตอร์ของพารามิเตอร์
    call axl_skip_sp
    mov rsi, [axl_cp]
    cmp rsi, [axl_le]
    jae .syn
    cmp byte [rsi], ':'
    jne .padd
    inc rsi
    mov [axl_cp], rsi
    push r13
    push r12
    call axl_ident_save
    pop r12
    pop r13
    lea rsi, [s_f]
    call axl_idis
    jne .syn
    mov eax, [axl_nflt]
    cmp eax, 8
    jae .syn
    lea rsi, [flt_pool]
    mov rsi, [rsi+rax*8]
    inc dword [axl_nflt]
    mov [axl_xreg], rsi
    call axl_restore_name
    mov ebx, 2
    mov rsi, [axl_xreg]
    call axl_sym_add
    ; เพิ่ม "  movq xmmN, argreg" ลงบัฟเฟอร์ pre
    call axl_pre_add
    jmp .pnext
.padd:
    mov ebx, 1
    mov rsi, r13
    call axl_sym_add
.pnext:
    inc r12d
    call axl_skip_sp
    mov rsi, [axl_cp]
    cmp rsi, [axl_le]
    jae .syn
    cmp byte [rsi], ','
    jne .p
    inc rsi
    mov [axl_cp], rsi
    jmp .p
.pclose:
    inc rsi
    mov [axl_cp], rsi
    mov al, ' '
    call axl_emit_ch
    mov eax, r12d
    call axl_emit_dec
    mov al, ' '
    call axl_emit_ch
    call axl_ident
    test eax, eax
    jnz .needs
    emz s_none
    jmp .hdr_done
.needs:
    lea rsi, [axl_id]
    call axl_emit_z
.hdr_done:
    call axl_emit_nl
    lea rsi, [axl_pre]
    call axl_emit_z
    pop r13
    pop r12
    pop rbx
    ret
.name:
    axl_fail e_axl_fnname
.syn:
    axl_fail e_axl_fnsyn
.many:
    axl_fail e_axl_args

axl_ident_save:                         ; อ่านชื่อถัดไปแต่เก็บชื่อเดิมไว้ใน axl_id3
    lea rdi, [axl_id3]
    lea rsi, [axl_id]
@@:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    test al, al
    jnz @b
    jmp axl_ident
axl_restore_name:
    lea rdi, [axl_id]
    lea rsi, [axl_id3]
@@:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    test al, al
    jnz @b
    ret
axl_pre_add:                            ; "  movq <xmm>, <argreg>\n" -> axl_pre   ([axl_xreg] = xmm , r13 = argreg)
    mov rdi, [axl_pre_n]
    lea rax, [axl_pre]
    add rdi, rax
    lea rsi, [s_movq]
    call .cp
    mov rsi, [axl_xreg]
    call .cp
    lea rsi, [s_comma]
    call .cp
    mov rsi, r13
    call .cp
    mov byte [rdi], 10
    inc rdi
    mov byte [rdi], 0
    lea rax, [axl_pre]
    sub rdi, rax
    mov [axl_pre_n], rdi
    ret
.cp:
    mov al, [rsi]
    test al, al
    jz .r
    mov [rdi], al
    inc rsi
    inc rdi
    jmp .cp
.r:
    ret

axl_fn_end:
    cmp dword [axl_bsp], 0
    jne .open
    cmp dword [axl_ret_used], 0
    je .no
    emz s_retlab
.no:
    mov dword [axl_in_fn], 0
    ret
.open:
    axl_fail e_axl_open

; ---- ทั้งไฟล์ ----
axl_build:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    mov [axl_sp], rsp
    mov [axl_inp], rsi
    lea rax, [rsi+rdx]
    mov [axl_ine], rax
    mov [axl_mode], ecx
    lea rax, [axl_t]
    mov [axl_tp], rax
    mov qword [axl_line], 0
    mov dword [axl_in_fn], 0
    mov byte [axl_pre], 0
    mov rax, rsi
    mov [axl_cur], rax
.line:
    mov rsi, [axl_cur]
    cmp rsi, [axl_ine]
    jae .eof
    inc qword [axl_line]
    mov [axl_ls], rsi
.nl:
    cmp rsi, [axl_ine]
    jae .got
    cmp byte [rsi], 10
    je .got
    inc rsi
    jmp .nl
.got:
    mov rax, rsi
    cmp rsi, [axl_ine]
    jae @f
    inc rsi
@@:
    mov [axl_cur], rsi
    mov rsi, [axl_ls]
@@:
    cmp rax, rsi
    jbe @f
    cmp byte [rax-1], 13
    jne @f
    dec rax
    jmp @b
@@:
    mov [axl_le], rax                   ; จบบรรทัด (ไม่รวม CR)
    cmp dword [axl_in_fn], 0
    jne .infn
    ; นอก fn : "fn " = เริ่มฟังก์ชัน ; อื่น ๆ ผ่านตรง ๆ
    mov rsi, [axl_ls]
    mov rax, [axl_le]
    sub rax, rsi
    cmp rax, 3
    jb .copy
    cmp byte [rsi], 'f'
    jne .copy
    cmp byte [rsi+1], 'n'
    jne .copy
    cmp byte [rsi+2], ' '
    jne .copy
    call axl_fn_begin
    jmp .line
.copy:
    mov rsi, [axl_ls]
    cmp rsi, [axl_le]
    jae .cl
    cmp byte [rsi], '#'                 ; บรรทัดหมายเหตุของ .axl ไม่ส่งต่อ
    je .line
.cl:
    cmp rsi, [axl_le]
    jae .cd
    mov al, [rsi]
    push rsi
    call axl_emit_ch
    pop rsi
    inc rsi
    jmp .cl
.cd:
    call axl_emit_nl
    jmp .line
.infn:
    mov rsi, [axl_ls]
    mov rax, [axl_le]
    sub rax, rsi
    cmp rax, 3
    jne .body
    cmp byte [rsi], 'e'
    jne .body
    cmp byte [rsi+1], 'n'
    jne .body
    cmp byte [rsi+2], 'd'
    jne .body
    call axl_fn_end
    jmp .line
.body:
    mov rsi, [axl_ls]
    mov [axl_cp], rsi
    call axl_skip_sp
    mov rsi, [axl_cp]
    cmp rsi, [axl_le]
    jae .line                           ; บรรทัดว่าง
    cmp byte [rsi], '#'
    je .line
    mov [axl_lp0], rsi
    call axl_stmt
    jmp .line
.eof:
    cmp dword [axl_in_fn], 0
    je .translated
    axl_fail e_axl_noend
.translated:
    mov rax, [axl_tp]
    lea rcx, [axl_t]
    sub rax, rcx
    mov [axl_t_len], rax
    cmp dword [axl_mode], 1
    je .text_only
    call axl_pack
    xor eax, eax
    jmp axl_build_ret
.text_only:
    lea rax, [axl_t]
    mov [axl_res_ptr], rax
    mov rax, [axl_t_len]
    mov [axl_res_len], rax
    xor eax, eax
axl_build_ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

; ---- .bin : หัว + ข้อความเปิด + ข้อมูลเข้ารหัส + MAC (ตรงกับ tools/pack.asm และ pk_bin ใน core) ----
axl_pack:
    push rbx
    push r12
    push r13
    lea rdi, [axl_out]
    mov dword [rdi], 'AXLB'
    mov dword [rdi+4], 1
    lea r12, [axl_t]
    mov r13, [axl_t_len]
    ; nonce = SipHash(ข้อความ) (กำหนดแน่นอน: ข้อความเดิม -> ไฟล์เดิมทุกไบต์)
    lea rdi, [pk_key_mac]
    mov rsi, r12
    mov rdx, r13
    call pk_sip
    mov [axl_out+16], rax
    lea rsi, [pk_key_mac]
    mov rax, [rsi]
    mov rcx, 0x5a5a5a5a5a5a5a5a
    xor rax, rcx
    mov [axl_tmp], rax
    mov rax, [rsi+8]
    mov rcx, 0x3c3c3c3c3c3c3c3c
    xor rax, rcx
    mov [axl_tmp+8], rax
    lea rdi, [axl_tmp]
    mov rsi, r12
    mov rdx, r13
    call pk_sip
    mov [axl_out+24], eax
    ; ข้อความเปิด = บรรทัดที่ไม่ย่อหน้า
    lea rdi, [axl_out+28]
    mov rsi, r12
    lea rbx, [r12+r13]
    mov ecx, 1                          ; ต้นบรรทัด
    xor r8d, r8d                        ; เก็บบรรทัดนี้ไหม
.pl:
    cmp rsi, rbx
    jae .pdone
    mov al, [rsi]
    test ecx, ecx
    jz .pc
    mov r8d, 1
    cmp al, ' '
    je .no
    cmp al, 9
    je .no
    cmp al, 13
    je .no
    cmp al, 10
    jne .pc
.no:
    xor r8d, r8d
.pc:
    xor ecx, ecx
    test r8d, r8d
    jz @f
    mov [rdi], al
    inc rdi
@@:
    cmp al, 10
    jne @f
    mov ecx, 1
@@:
    inc rsi
    jmp .pl
.pdone:
    lea rax, [axl_out+28]
    sub rdi, rax                        ; pub_len
    mov [axl_out+8], edi
    mov [axl_out+12], r13d
    lea rdx, [axl_out+28]
    add rdx, rdi
    mov rbx, rdx                        ; ปลายข้อความเปิด = ต้นข้อมูลเข้ารหัส
    mov rsi, r12
    mov rdi, rdx
    mov rcx, r13
    rep movsb
    mov rsi, rbx
    mov rdx, r13
    lea rdi, [pk_key_enc]
    lea r8, [axl_out+16]
    call pk_chacha_xor
    lea rsi, [axl_out]
    lea rdx, [rbx+r13]
    sub rdx, rsi
    mov r12, rdx
    lea rdi, [pk_key_mac]
    call pk_sip
    mov [rbx+r13], rax
    lea rax, [axl_out]
    mov [axl_res_ptr], rax
    lea rax, [r12+8]
    mov [axl_res_len], rax
    pop r13
    pop r12
    pop rbx
    ret

include '../core/pk_crypto.inc'
