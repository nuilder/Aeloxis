; core_pkg - แพ็กเกจ "inc" (ไฟล์ zip แบบ stored) : โมดูลนอกอย่าง in:py / in:lua / in:gpu ... อยู่ในไฟล์ inc/NAME.inc
;   host อ่านไฟล์ zip มาวางต่อกันใน BLK_INC  (แต่ละก้อน = 8 ไบต์ความยาว + ไฟล์ zip)  core ไม่แตะ OS
;   ในแต่ละ zip core อ่านไฟล์ inc.txt (ข้อความ):
;       name: gpu                  ชื่อโมดูล (ตรงกับ in:gpu)
;       kind: lib                  (ไม่ใส่ก็ได้)  lib = โปรแกรมกลายเป็นไลบรารีให้ภาษาอื่นเรียก
;       cmd ชื่อ จำนวนอาร์ก needs  เริ่มคำสั่งใหม่ (needs = none cpu time mem os) ; บรรทัดที่ย่อหน้าต่อจากนั้น = โค้ด asm ของคำสั่ง
;                                  ค่า a=rax b=rcx c=rdx ผลลัพธ์ใน rax
;   บรรทัดอื่นเป็นของ IDE (desc: hint: ...) core ข้าม
;   ถ้า in:NAME ยังไม่มีแพ็กเกจ -> core จบด้วย status 3 และข้อความ  need-inc:NAME  host โหลด inc/NAME.inc แล้วเรียกใหม่
PK_MAX      = 32
PK_CMD_MAX  = 512
PK_TEXT_MAX = 262144
PK_BAD_MSG  = 1

pk_overflow:
    lea rsi, [e_pk_big]
    call core_err_z
    mov edi, 2
    jmp core_abort

macro pk_putc_al
    mov rdx, [pk_text_n]
    cmp rdx, PK_TEXT_MAX - 8
    jae pk_overflow
    lea rcx, [pk_text]
    mov [rcx+rdx], al
    inc rdx
    mov [pk_text_n], rdx
end macro

; pk_load : อ่านทุก zip ใน BLK_INC
pk_load:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov dword [pk_n], 0
    mov dword [pk_cmd_n], 0
    mov dword [pk_al_n], 0
    mov dword [pk_op_n], 0
    mov qword [pk_text_n], 0
    lea rdi, [pk_cmds]
    mov ecx, (PK_CMD_MAX + 1) * 32
    xor eax, eax
    rep stosb
    mov rbx, [core_blk]
    mov r12, [rbx+BLK_INC]
    test r12, r12
    jz .done
    mov r13, [rbx+BLK_INCLEN]
    add r13, r12
.zip:
    lea rax, [r12+8]
    cmp rax, r13
    ja .done
    mov r14, [r12]
    mov r12, rax
    lea r15, [r12+r14]
    cmp r15, r12                         ; ความยาวใหญ่จนวนรอบ = ไฟล์เสีย
    jb .done
    cmp r15, r13
    ja .done
    mov rsi, r12
    mov rdx, r15
    call pk_bin
    mov r12, r15
    jmp .zip
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret


; ---------------------------------------------------------------------------------------------------
; แพ็กเกจ .bin (AXLB) : ส่วนหัวอ่านได้ (ให้ IDE) + ตัวโค้ดเข้ารหัส ChaCha20 + ตรวจด้วย SipHash-2-4 (เข้ารหัสแล้วค่อยคิด MAC)
;   0  "AXLB"   4 เวอร์ชัน 1   8 u32 pub_len   12 u32 body_len   16 nonce 12 ไบต์   28 ข้อความเปิด (pub_len)
;   28+pub_len  ข้อมูลเข้ารหัส (body_len = inc.txt เต็ม)   แล้ว MAC 8 ไบต์ (ครอบ 0 .. ท้ายข้อมูลเข้ารหัส)
;   ถอดแล้วแก้ในที่เดิมและเปลี่ยนหัวเป็น "AXLD" (host เรียก core ซ้ำด้วยบัฟเฟอร์เดิม ต้องไม่ถอดซ้ำ)
; pk_bin(rsi = เริ่มไฟล์, rdx = จบไฟล์) : ตรวจ + ถอด + อ่าน manifest
pk_bin:
    push rbx
    push r12
    push r13
    mov rbx, rsi
    mov r12, rdx
    lea rax, [rsi+36]
    cmp rax, rdx
    ja .bad
    mov eax, [rsi]
    cmp eax, 'AXLD'
    je .plain
    cmp eax, 'AXLB'
    jne .bad
    cmp byte [rsi+4], 1
    jne .bad
    mov eax, [rsi+8]                    ; pub_len
    mov ecx, [rsi+12]                   ; body_len
    lea r13, [rax+rcx]
    add r13, 36                         ; ขนาดไฟล์ที่ควรเป็น
    mov rax, r12
    sub rax, rsi
    cmp rax, r13
    jne .bad
    lea rsi, [rbx]                      ; MAC ครอบทุกไบต์ก่อน MAC 8 ไบต์
    lea rdx, [r13-8]
    lea rdi, [pk_key_mac]
    call pk_sip
    cmp rax, [rbx+r13-8]
    jne .bad
    mov eax, [rbx+8]
    lea rsi, [rbx+28+rax]               ; ข้อมูลเข้ารหัส
    mov edx, [rbx+12]
    lea rdi, [pk_key_enc]
    lea r8, [rbx+16]
    call pk_chacha_xor
    mov dword [rbx], 'AXLD'
.plain:
    mov eax, [rbx+8]
    mov edx, [rbx+12]
    lea rsi, [rbx+28+rax]
    call pk_manifest
    pop r13
    pop r12
    pop rbx
    ret
.bad:
    lea rsi, [e_pk_bad]
    call core_err_z
    mov edi, 2
    jmp core_abort

include 'pk_crypto.inc'

; (เดิม) pk_zip(rsi = เริ่ม zip, rdx = จบ zip) : หาไฟล์ inc.txt (stored) ใน local header
pk_zip:
    push rbx
    mov rbx, rdx
.hdr:
    lea rax, [rsi+30]
    cmp rax, rbx
    ja .ret
    cmp dword [rsi], 0x04034b50
    jne .ret
    movzx ecx, word [rsi+8]
    mov r8d, [rsi+18]
    movzx r9d, word [rsi+26]
    movzx r10d, word [rsi+28]
    lea rdi, [rsi+30]
    add rdi, r9
    add rdi, r10
    lea rax, [rdi+r8]
    cmp rax, rbx
    ja .ret
    cmp r9d, 7
    jne .next
    test ecx, ecx
    jnz .next
    cmp dword [rsi+30], 'inc.'
    jne .next
    cmp dword [rsi+33], '.txt'
    jne .next
    push rax
    push rsi
    mov rsi, rdi
    mov edx, r8d
    call pk_manifest
    pop rsi
    pop rax
.next:
    mov rsi, rax
    jmp .hdr
.ret:
    pop rbx
    ret

; pk_skip_ws(rsi, r14=end) -> rsi
pk_skip_ws:
.l:
    cmp rsi, r14
    jae .r
    cmp byte [rsi], 32
    je .a
    cmp byte [rsi], 9
    jne .r
.a:
    inc rsi
    jmp .l
.r:
    ret

; pk_word(rsi, r14=end) -> rsi = ต้นคำ , rdx = ยาว , r8 = หลังคำ
pk_word:
    call pk_skip_ws
    mov r8, rsi
.l:
    cmp r8, r14
    jae .r
    cmp byte [r8], 32
    je .r
    cmp byte [r8], 9
    je .r
    inc r8
    jmp .l
.r:
    mov rdx, r8
    sub rdx, rsi
    ret

; pk_dec(rsi=text, rdx=length) -> rax=decimal value, CF=1 if not all digits
pk_dec:
    xor eax, eax
    xor ecx, ecx
    test rdx, rdx
    jz .bad
.l:
    cmp rcx, rdx
    jae .ok
    movzx edi, byte [rsi+rcx]
    sub edi, '0'
    cmp edi, 9
    ja .bad
    imul rax, rax, 10
    add rax, rdi
    inc rcx
    jmp .l
.ok:
    clc
    ret
.bad:
    stc
    ret

; pk_prefix(rbx=บรรทัด, r14=จบ, rdx=ข้อความตัวอย่าง z) -> eax=1 และ rsi=หลังคำนำหน้า / 0
pk_prefix:
    mov rsi, rbx
.l:
    cmp byte [rdx], 0
    je .y
    cmp rsi, r14
    jae .n
    mov al, [rdx]
    cmp al, [rsi]
    jne .n
    inc rsi
    inc rdx
    jmp .l
.y:
    mov eax, 1
    ret
.n:
    xor eax, eax
    ret

; pk_close : ปิดเทมเพลตคำสั่งที่เปิดอยู่ (ใส่ 0 ปิดท้าย)
pk_close:
    cmp dword [pk_open], 0
    je .r
    mov dword [pk_open], 0
    xor eax, eax
    pk_putc_al
.r:
    ret

; pk_manifest(rsi = ข้อความ, edx = ความยาว)
pk_manifest:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rsi
    mov edx, edx
    lea r13, [rsi+rdx]
    mov dword [pk_cur], -1
    mov dword [pk_open], 0
.line:
    cmp r12, r13
    jae .eof
    mov rbx, r12
.nl:
    cmp r12, r13
    jae .got
    cmp byte [r12], 10
    je .got
    inc r12
    jmp .nl
.got:
    mov r14, r12
    cmp r12, r13
    jae .trim
    inc r12
.trim:
    cmp r14, rbx
    jbe .trimmed
    movzx eax, byte [r14-1]
    cmp al, 13
    je .tr
    cmp al, 32
    je .tr
    cmp al, 9
    jne .trimmed
.tr:
    dec r14
    jmp .trim
.trimmed:
    cmp rbx, r14
    je .blank
    cmp byte [rbx], '#'
    je .line
    cmp byte [rbx], 32
    je .indent
    cmp byte [rbx], 9
    je .indent
    call pk_close
    lea rdx, [pk_k_name]
    call pk_prefix
    test eax, eax
    jnz .name
    lea rdx, [pk_k_kind]
    call pk_prefix
    test eax, eax
    jnz .kind
    lea rdx, [pk_k_cmd]
    call pk_prefix
    test eax, eax
    jnz .cmd
    lea rdx, [pk_k_alias]
    call pk_prefix
    test eax, eax
    jnz .alias
    lea rdx, [pk_k_optn]
    call pk_prefix
    test eax, eax
    jnz .optn
    lea rdx, [pk_k_opt]
    call pk_prefix
    test eax, eax
    jnz .opt
    jmp .line
.blank:
    call pk_close
    jmp .line
.indent:
    cmp dword [pk_open], 0
    je .line
    mov rsi, rbx
    call pk_skip_ws
    mov al, 32
    pk_putc_al
    mov al, 32
    pk_putc_al
    mov r15, rsi
.ind_c:
    cmp r15, r14
    jae .ind_e
    mov al, [r15]
    pk_putc_al
    inc r15
    jmp .ind_c
.ind_e:
    mov al, 10
    pk_putc_al
    jmp .line
.name:
    call pk_skip_ws
    mov rdx, r14
    sub rdx, rsi
    jz .line
    cmp rdx, 32
    ja .line
    mov eax, [pk_n]
    cmp eax, PK_MAX
    jae .line
    lea rcx, [pk_name_ptr]
    mov [rcx+rax*8], rsi
    lea rcx, [pk_name_len]
    mov [rcx+rax*4], edx
    lea rcx, [pk_flags]
    mov dword [rcx+rax*4], 0
    mov [pk_cur], eax
    inc dword [pk_n]
    jmp .line
.kind:
    call pk_skip_ws
    mov eax, [pk_cur]
    test eax, eax
    js .line
    mov rdx, r14
    sub rdx, rsi
    cmp rdx, 3
    jne .line
    cmp word [rsi], 'li'
    jne .line
    cmp byte [rsi+2], 'b'
    jne .line
    lea rcx, [pk_flags]
    or dword [rcx+rax*4], 1
    jmp .line
.opt:                            ; opt COMMAND WORD VALUE   : 'WORD' as an argument of COMMAND means VALUE
    mov eax, [pk_op_n]
    cmp eax, PK_OP_MAX
    jae .line
    call pk_word
    test rdx, rdx
    jz .line
    mov r9, rsi
    mov r10, rdx
    mov rsi, r8
    call pk_word
    test rdx, rdx
    jz .line
    mov r11, rsi
    mov r15, rdx
    mov rsi, r8
    call pk_word
    test rdx, rdx
    jz .line
    xor eax, eax
    xor ecx, ecx
.opv:
    cmp rcx, rdx
    jae .opd
    movzx edi, byte [rsi+rcx]
    sub edi, '0'
    cmp edi, 9
    ja .line
    imul rax, rax, 10
    add rax, rdi
    inc rcx
    jmp .opv
.opd:
    mov edi, [pk_op_n]
    lea rcx, [pk_op_val]
    mov [rcx+rdi*8], rax
    lea rcx, [pk_op_max]
    mov qword [rcx+rdi*8], -1
    lea rcx, [pk_op_cmd]
    mov [rcx+rdi*8], r9
    lea rcx, [pk_op_clen]
    mov [rcx+rdi*4], r10d
    lea rcx, [pk_op_word]
    mov [rcx+rdi*8], r11
    lea rcx, [pk_op_wlen]
    mov [rcx+rdi*4], r15d
    inc dword [pk_op_n]
    jmp .line
.optn:                           ; optn COMMAND PREFIX MIN MAX : 'PREFIXn' (e.g. 'x:120') as an argument of COMMAND means n, MIN <= n <= MAX
    mov eax, [pk_op_n]
    cmp eax, PK_OP_MAX
    jae .line
    call pk_word
    test rdx, rdx
    jz .line
    mov r9, rsi
    mov r10, rdx
    mov rsi, r8
    call pk_word
    test rdx, rdx
    jz .line
    mov r11, rsi
    mov r15, rdx
    mov rsi, r8
    call pk_word
    test rdx, rdx
    jz .line
    push r8
    call pk_dec
    pop r8
    jc .line
    push rax
    mov rsi, r8
    call pk_word
    test rdx, rdx
    jz .on_drop
    push r8
    call pk_dec
    pop r8
    jc .on_drop
    mov rdx, rax
    pop rax
    mov edi, [pk_op_n]
    lea rcx, [pk_op_val]
    mov [rcx+rdi*8], rax
    lea rcx, [pk_op_max]
    mov [rcx+rdi*8], rdx
    lea rcx, [pk_op_cmd]
    mov [rcx+rdi*8], r9
    lea rcx, [pk_op_clen]
    mov [rcx+rdi*4], r10d
    lea rcx, [pk_op_word]
    mov [rcx+rdi*8], r11
    lea rcx, [pk_op_wlen]
    mov [rcx+rdi*4], r15d
    inc dword [pk_op_n]
    jmp .line
.on_drop:
    pop rax
    jmp .line
.alias:
    mov eax, [pk_al_n]
    cmp eax, PK_AL_MAX
    jae .line
    mov r15d, eax
    call pk_word
    test rdx, rdx
    jz .line
    mov r9, rsi
    mov r10, rdx
    mov rsi, r8
    call pk_word
    test rdx, rdx
    jz .line
    mov eax, r15d
    lea rcx, [pk_al_from]
    mov [rcx+rax*8], r9
    lea rcx, [pk_al_flen]
    mov [rcx+rax*4], r10d
    lea rcx, [pk_al_to]
    mov [rcx+rax*8], rsi
    lea rcx, [pk_al_tlen]
    mov [rcx+rax*4], edx
    lea rcx, [pk_al_pkg]
    mov edx, [pk_cur]
    mov [rcx+rax*4], edx
    inc dword [pk_al_n]
    jmp .line
.cmd:
    mov eax, [pk_cmd_n]
    cmp eax, PK_CMD_MAX
    jae .line
    shl eax, 5
    lea r15, [pk_cmds]
    add r15, rax
    call pk_word                 ; ชื่อคำสั่ง
    test rdx, rdx
    jz .line
    mov r9, rsi
    mov r10, rdx
    mov rsi, r8
    call pk_word                 ; จำนวนอาร์ก
    test rdx, rdx
    jz .line
    movzx eax, byte [rsi]
    sub eax, '0'
    cmp eax, 4
    ja .line
    mov [r15+8], rax
    mov rsi, r8
    call pk_word                 ; needs
    xor eax, eax
    cmp rdx, 3
    jne .nd_a
    cmp word [rsi], 'cp'
    jne .nd_b
    mov eax, 1
    jmp .nd_set
.nd_b:
    cmp word [rsi], 'me'
    jne .nd_set
    mov eax, 3
    jmp .nd_set
.nd_a:
    cmp rdx, 4
    jne .nd_c
    cmp dword [rsi], 'time'
    jne .nd_set
    mov eax, 2
    jmp .nd_set
.nd_c:
    cmp rdx, 2
    jne .nd_set
    cmp word [rsi], 'os'
    jne .nd_set
    mov eax, 9
.nd_set:
    mov [r15+24], rax
    ; ชื่อคำสั่ง -> pk_text (ปิดท้าย 0)
    mov rax, [pk_text_n]
    lea rcx, [pk_text]
    add rax, rcx
    mov [r15], rax
    mov rsi, r9
.nm:
    test r10, r10
    jz .nm_e
    mov al, [rsi]
    pk_putc_al
    inc rsi
    dec r10
    jmp .nm
.nm_e:
    xor eax, eax
    pk_putc_al
    mov rax, [pk_text_n]
    lea rcx, [pk_text]
    add rax, rcx
    mov [r15+16], rax
    mov dword [pk_open], 1
    inc dword [pk_cmd_n]
    jmp .line
.eof:
    call pk_close
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; pk_use : เรียกตอนเจอ in:NAME (token ที่ tok_index+2) ; ไม่พบ -> status 3  need-inc:NAME
pk_use:
    push rbx
    push r12
    push r13
    mov eax, [tok_index]
    add eax, 2
    imul eax, eax, TOKEN_SIZE
    lea rbx, [tokens_buf]
    add rbx, rax
    mov r12, [rbx+8]
    mov r13d, [rbx+16]
    test r13d, r13d
    jz .bad
    cmp r13d, 24
    ja .bad
    xor ecx, ecx
.chk:
    movzx eax, byte [r12+rcx]
    cmp al, '_'
    je .ok
    cmp al, '0'
    jb .bad
    cmp al, '9'
    jbe .ok
    cmp al, 'a'
    jb .bad
    cmp al, 'z'
    ja .bad
.ok:
    inc ecx
    cmp ecx, r13d
    jb .chk
    xor ecx, ecx
.find:
    cmp ecx, [pk_n]
    jae .missing
    lea rax, [pk_name_len]
    cmp [rax+rcx*4], r13d
    jne .nx
    lea rax, [pk_name_ptr]
    mov rsi, [rax+rcx*8]
    mov rdi, r12
    push rcx
    mov ecx, r13d
    repe cmpsb
    pop rcx
    je .hit
.nx:
    inc ecx
    jmp .find
.hit:
    push rcx
    call pk_alias_apply
    pop rcx
    cmp r13d, 2
    jne .nohw
    cmp word [r12], 'hw'
    jne .nohw
    mov dword [cg_use_hw], 1
.nohw:
    lea rax, [pk_flags]
    test dword [rax+rcx*4], 1
    jz .ret
    mov dword [cg_use_lib], 1
.ret:
    pop r13
    pop r12
    pop rbx
    ret
.missing:
    lea rsi, [pk_need]
    call core_err_z
    mov rsi, r12
    mov edx, r13d
    mov edi, 2
    call core_write
    mov edi, 3
    jmp core_abort
.bad:
    call cur_line
    mov [cg_cur_line], eax
    lea rsi, [e_pk_name]
    xor r8d, r8d
    xor r9d, r9d
    jmp cg_fail


; pk_alias_apply(ecx = หมายเลขแพ็กเกจ) : แทนที่ token ที่อยู่หลังบรรทัด in:NAME นี้ด้วยชื่อจริง (ตามบรรทัด alias ของแพ็กเกจ)
;   ชื่อธีมที่ตรงกับ token (ข้อความเท่ากันทุกตัวอักษร) -> ใส่ชนิด/ข้อความของชื่อจริงแทน
pk_alias_apply:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r15d, ecx
    xor r12d, r12d
.al:
    cmp r12d, [pk_al_n]
    jae .done
    lea rax, [pk_al_pkg]
    cmp [rax+r12*4], r15d
    jne .nx
    ; ไล่ token หลัง in:NAME
    mov r13d, [tok_index]
    add r13d, 3
.tk:
    cmp r13d, [token_count]
    jae .nx
    mov eax, r13d
    imul eax, eax, TOKEN_SIZE
    lea rbx, [tokens_buf]
    add rbx, rax
    lea rax, [pk_al_flen]
    mov ecx, [rax+r12*4]
    cmp [rbx+16], ecx
    jne .tn
    mov rdi, [rbx+8]
    lea rax, [pk_al_from]
    mov rsi, [rax+r12*8]
    repe cmpsb
    jne .tn
    lea rax, [pk_al_to]
    mov rdx, [rax+r12*8]
    mov [rbx+8], rdx
    lea rax, [pk_al_tlen]
    mov ecx, [rax+r12*4]
    mov [rbx+16], ecx
    mov rsi, rdx
    call is_keyword
    mov ecx, T_IDENT
    test eax, eax
    jz .st
    mov ecx, T_KEYWORD
.st:
    mov [rbx], ecx
.tn:
    inc r13d
    jmp .tk
.nx:
    inc r12d
    jmp .al
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
