; lexer - CODE ----
tokenize:
    mov r12, rdi
    mov r13d, 1
    lea r14, [tokens_buf]
.next_char:
    movzx eax, byte [r12]
    test al, al
    jz .emit_eof

    cmp al, 10
    jne .not_newline
    inc r13d
    inc r12
    jmp .next_char
.not_newline:

    cmp al, ' '
    je .skip1
    cmp al, 9
    je .skip1
    cmp al, 13
    je .skip1
    jmp .not_ws
.skip1:
    inc r12
    jmp .next_char
.not_ws:

    ; #[ ... ]  block comment
    cmp al, '#'
    jne .not_blockcomment
    cmp byte [r12+1], '['
    jne .linecomment
    add r12, 2
.bc_loop:
    movzx eax, byte [r12]
    test al, al
    jz .next_char
    cmp al, 10
    jne .bc_notnl
    inc r13d
.bc_notnl:
    cmp al, ']'
    je .bc_end
    inc r12
    jmp .bc_loop
.bc_end:
    inc r12
    jmp .next_char
.linecomment:
    ; # ... จนจบบรรทัด
.lc_loop:
    movzx eax, byte [r12]
    test al, al
    jz .next_char
    cmp al, 10
    je .next_char
    inc r12
    jmp .lc_loop
.not_blockcomment:

    ; |ข้อมูล|  machine-code literal (1 หลักไบนารี = 1 bit เก็บเป็นข้อความดิบ)
    cmp al, '|'
    jne .not_mcode
    inc r12
    mov rdx, r12
.mc_loop:
    movzx eax, byte [r12]
    test al, al
    jz .mc_end
    cmp al, '|'
    je .mc_end
    cmp al, 10
    jne .mc_next
    inc r13d
.mc_next:
    inc r12
    jmp .mc_loop
.mc_end:
    mov r8d, r12d
    sub r8d, edx
    mov rcx, T_MCODE
    call add_token
    cmp byte [r12], '|'
    jne .mc_noclose
    inc r12
.mc_noclose:
    jmp .next_char
.not_mcode:

    ; [{ ... }]  raw multi-line string
    cmp al, '['
    jne .not_rawstring
    cmp byte [r12+1], '{'
    jne .is_lbracket
    add r12, 2
    mov rdx, r12                 ; rdx = จุดเริ่มเนื้อหา
.rs_loop:
    movzx eax, byte [r12]
    test al, al
    jz .rs_end                   ; ไม่ปิด - ตัดจบเงียบ ๆ (TODO: error message)
    cmp al, 10
    jne .rs_notnl
    inc r13d
.rs_notnl:
    cmp al, '}'
    jne .rs_next
    cmp byte [r12+1], ']'
    jne .rs_next
    jmp .rs_end
.rs_next:
    inc r12
    jmp .rs_loop
.rs_end:
    mov r8d, r12d
    sub r8d, edx                 ; r8d = ความยาวเนื้อหา (32-bit พอสำหรับซอร์สทั่วไป)
    mov rcx, T_RAWSTRING
    call add_token
    add r12, 2                   ; ข้าม }]
    jmp .next_char
.is_lbracket:
    mov rcx, T_LBRACKET
    lea rdx, [r12]
    mov r8d, 1
    call add_token
    inc r12
    jmp .next_char
.not_rawstring:

    ; "..."  string (escape \n \t \" \\)
    cmp al, '"'
    jne .not_string
    inc r12
    mov rdx, r12
.str_loop:
    movzx eax, byte [r12]
    test al, al
    jz .str_unterm
    cmp al, 10
    je .str_unterm                ; ข้อความไม่ปิดก่อนจบบรรทัด -> ใส่ token เสีย (parser รายงาน parse error ที่บรรทัดนั้น)
    cmp al, '"'
    je .str_end
    cmp al, '\'
    jne .str_next
    inc r12                       ; ข้าม escape char ตัวถัดไปไปเลย (ไม่ decode ตอนนี้ -
    movzx eax, byte [r12]          ; เก็บ raw ไว้ก่อน parser/semantic ค่อย unescape)
    test al, al
    jz .str_end
.str_next:
    inc r12
    jmp .str_loop
.str_end:
    mov r8d, r12d
    sub r8d, edx
    mov rcx, T_STRING
    call add_token
    cmp byte [r12], '"'
    jne .no_closing_quote
    inc r12
.no_closing_quote:
    jmp .next_char
.str_unterm:
    mov r8d, r12d
    sub r8d, edx
    mov rcx, T_STRING
    call add_token
    mov rcx, T_BAD
    lea rdx, [r12]
    xor r8d, r8d
    call add_token
    jmp .next_char
.not_string:

    ; '...'  command literal
    cmp al, 39
    jne .not_cmdlit
    inc r12
    mov rdx, r12
.cl_loop:
    movzx eax, byte [r12]
    test al, al
    jz .cl_end
    cmp al, 39
    je .cl_end
    inc r12
    jmp .cl_loop
.cl_end:
    mov r8d, r12d
    sub r8d, edx
    mov rcx, T_CMDLIT
    call add_token
    cmp byte [r12], 39
    jne .no_closing_cl
    inc r12
.no_closing_cl:
    jmp .next_char
.not_cmdlit:

    ; ตัวเลข (digit+ พร้อม . เดียวได้)
    cmp al, '0'
    jb .not_number
    cmp al, '9'
    ja .not_number
    mov rdx, r12
    xor r9d, r9d                   ; r9d = flag เจอจุดแล้วหรือยัง
    cmp al, '0'
    jne .num_loop
    movzx eax, byte [r12+1]
    or al, 20h
    cmp al, 'x'
    jne .num_loop
    add r12, 2                     ; เลขฐาน 16: 0x1F
.hx:
    movzx eax, byte [r12]
    call mc_hexval
    cmp eax, -1
    je .num_end
    inc r12
    jmp .hx
.num_loop:
    movzx eax, byte [r12]
    cmp al, '.'
    je .num_dot
    cmp al, '0'
    jb .num_end
    cmp al, '9'
    ja .num_exp
    jmp .num_continue
.num_exp:                          ; 1.5e-3  /  2e10 : เลขยกกำลังสิบ (ต้องมีตัวเลขตามหลัง e)
    or al, 20h
    cmp al, 'e'
    jne .num_end
    lea rcx, [r12+1]
    movzx eax, byte [rcx]
    cmp al, '+'
    je .ex_s
    cmp al, '-'
    jne .ex_d
.ex_s:
    inc rcx
    movzx eax, byte [rcx]
.ex_d:
    sub eax, '0'
    cmp eax, 9
    ja .num_end
    mov r12, rcx
.ex_l:
    inc r12
    movzx eax, byte [r12]
    sub eax, '0'
    cmp eax, 9
    jbe .ex_l
    jmp .num_end
.num_dot:
    test r9d, r9d
    jnz .num_end
    mov r9d, 1
.num_continue:
    inc r12
    jmp .num_loop
.num_end:
    mov r8d, r12d
    sub r8d, edx
    mov rcx, T_NUMBER
    call add_token
    jmp .next_char
.not_number:

    ; identifier / keyword (alpha/_ แล้วตามด้วย alnum/_)
    cmp al, 'a'
    jb .check_upper_or_us
    cmp al, 'z'
    jbe .is_alpha
.check_upper_or_us:
    cmp al, 'A'
    jb .check_us
    cmp al, 'Z'
    jbe .is_alpha
    jmp .not_ident
.check_us:
    cmp al, '_'
    jne .not_ident
.is_alpha:
    mov rdx, r12
.id_loop:
    movzx eax, byte [r12]
    cmp al, 'a'
    jb .id_check_upper
    cmp al, 'z'
    jbe .id_continue
.id_check_upper:
    cmp al, 'A'
    jb .id_check_digit
    cmp al, 'Z'
    jbe .id_continue
.id_check_digit:
    cmp al, '0'
    jb .id_check_us
    cmp al, '9'
    jbe .id_continue
.id_check_us:
    cmp al, '_'
    jne .id_end
.id_continue:
    inc r12
    jmp .id_loop
.id_end:
    cmp al, '|'                     ; วิธีของกลุ่ม (แบบ Lua  you:method)  you|method = ชื่อเดียว (ติดกัน ตัวถัดไปต้องเป็นตัวอักษร / _ ; |0101| และ |0x..| ไม่โดน)
    jne .id_dot
    movzx ecx, byte [r12+1]
    cmp cl, '_'
    je .bar_ok
    or cl, 20h
    cmp cl, 'a'
    jb .id_fin
    cmp cl, 'z'
    ja .id_fin
.bar_ok:
    mov rsi, rdx
.bchk:
    cmp rsi, r12
    jae .id_continue
    cmp byte [rsi], '|'
    je .id_fin
    inc rsi
    jmp .bchk
.id_dot:
    cmp al, '.'                     ; กลุ่มตัวแปร  group.field  = ชื่อเดียว (ติดกัน ไม่มีช่องว่าง) ; ยกเว้น in.os / in.py ...
    jne .id_fin
    mov r8d, r12d
    sub r8d, edx
    cmp r8d, 2
    jne .dot_ok
    cmp word [rdx], 'in'
    je .id_fin
.dot_ok:
    movzx ecx, byte [r12+1]
    cmp cl, '_'
    je .id_continue
    or cl, 20h
    cmp cl, 'a'
    jb .id_fin
    cmp cl, 'z'
    jbe .id_continue
.id_fin:
    mov r8d, r12d
    sub r8d, edx                    ; r8d = ความยาว identifier
    ; เช็คว่าเป็น keyword ไหม
    push rdx
    push r8
    mov rsi, rdx
    mov ecx, r8d
    call is_keyword
    pop r8
    pop rdx
    test eax, eax
    jnz .id_is_kw
    mov rcx, T_IDENT
    jmp .id_add
.id_is_kw:
    mov rcx, T_KEYWORD
.id_add:
    call add_token
    jmp .next_char
.not_ident:

    ; == != >= <= ++ --  (สองตัวอักษร)
    cmp al, '='
    jne .try2_neq
    cmp byte [r12+1], '='
    jne .not2
    mov rcx, T_EQEQ
    jmp .emit2
.try2_neq:
    cmp al, '!'
    jne .try2_ge
    cmp byte [r12+1], '='
    jne .not2
    mov rcx, T_NEQ
    jmp .emit2
.try2_ge:
    cmp al, '>'
    jne .try2_le
    cmp byte [r12+1], '='
    jne .not2
    mov rcx, T_GE
    jmp .emit2
.try2_le:
    cmp al, '<'
    jne .try2_pp
    cmp byte [r12+1], '='
    jne .not2
    mov rcx, T_LE
    jmp .emit2
.try2_pp:
    cmp al, '+'
    jne .try2_mm
    cmp byte [r12+1], '+'
    jne .not2
    mov rcx, T_PLUSPLUS
    jmp .emit2
.try2_mm:
    cmp al, '-'
    jne .not2
    cmp byte [r12+1], '>'
    jne .try2_mm2
    mov rcx, T_ARROW              ; ->  (a range of cores in cpu(...) : 1 -> 3)
    jmp .emit2
.try2_mm2:
    cmp byte [r12+1], '-'
    jne .not2
    mov rcx, T_MINUSMINUS
.emit2:
    lea rdx, [r12]
    mov r8d, 2
    call add_token
    add r12, 2
    jmp .next_char
.not2:

    ; ตัวอักษรเดี่ยว
    lea rdx, [r12]
    mov r8d, 1
    cmp al, '='
    jne .c1
    mov rcx, T_EQ
    jmp .emit1
.c1:
    cmp al, ':'
    jne .c2
    mov rcx, T_COLON
    jmp .emit1
.c2:
    cmp al, '.'
    jne .c3
    mov rcx, T_DOT
    jmp .emit1
.c3:
    cmp al, ','
    jne .c4
    mov rcx, T_COMMA
    jmp .emit1
.c4:
    cmp al, ';'
    jne .c5
    mov rcx, T_SEMI
    jmp .emit1
.c5:
    cmp al, '{'
    jne .c6
    mov rcx, T_LBRACE
    jmp .emit1
.c6:
    cmp al, '}'
    jne .c7
    mov rcx, T_RBRACE
    jmp .emit1
.c7:
    cmp al, '('
    jne .c8
    mov rcx, T_LPAREN
    jmp .emit1
.c8:
    cmp al, ')'
    jne .c9
    mov rcx, T_RPAREN
    jmp .emit1
.c9:
    cmp al, ']'
    jne .c10
    mov rcx, T_RBRACKET
    jmp .emit1
.c10:
    cmp al, '+'
    jne .c11
    mov rcx, T_PLUS
    jmp .emit1
.c11:
    cmp al, '-'
    jne .c12
    mov rcx, T_MINUS
    jmp .emit1
.c12:
    cmp al, '*'
    jne .c13
    mov rcx, T_STAR
    jmp .emit1
.c13:
    cmp al, '/'
    jne .c14
    mov rcx, T_SLASH
    jmp .emit1
.c14:
    cmp al, '%'
    jne .c15
    mov rcx, T_PERCENT
    jmp .emit1
.c15:
    cmp al, '>'
    jne .c16
    mov rcx, T_GT
    jmp .emit1
.c16:
    cmp al, '<'
    jne .unknown_char
    mov rcx, T_LT
.emit1:
    call add_token
    inc r12
    jmp .next_char

.unknown_char:
    ; อักขระที่ไม่รู้จัก - ข้ามไปเฉย ๆ ก่อน (TODO: รายงาน error พร้อมบรรทัด)
    inc r12
    jmp .next_char

.emit_eof:
    mov rcx, T_EOF
    lea rdx, [r12]
    xor r8d, r8d
    call add_token
    ret

; ---------------------------------------------------------------
; add_token(rcx=type, rdx=text_ptr, r8d=text_len) - ใช้ r13d(line) และ
; r14(write pointer) ที่เป็น persistent state อยู่แล้ว ไม่รับเป็น parameter

add_token:
    cmp dword [token_count], MAX_TOKENS - 2
    jb .room
    lea rsi, [e_lim_tok]
    mov eax, r13d
    jmp cg_limit_fail
.room:
    mov [r14], ecx
    mov [r14+4], r13d
    mov [r14+8], rdx
    mov [r14+16], r8d
    add r14, TOKEN_SIZE
    inc dword [token_count]
    ret

; ---------------------------------------------------------------
; is_keyword(rsi=text_ptr, ecx=text_len) -> eax=1/0
; ---------------------------------------------------------------
is_keyword:
    push rbx
    push r12
    push r13
    push r14
    mov r12, rsi
    mov r13d, ecx
    lea rbx, [kw_table]
.loop:
    mov rdx, [rbx]
    test rdx, rdx
    jz .no
    mov rsi, r12
    mov ecx, r13d
    call str_eq_slice
    test eax, eax
    jnz .yes
    add rbx, 8
    jmp .loop
.yes:
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ---------------------------------------------------------------
; str_eq_slice(rsi=text_ptr, ecx=text_len, rdx=null_terminated_keyword) -> eax=1/0
; ---------------------------------------------------------------
str_eq_slice:
    push rbx
    xor ebx, ebx
.loop:
    cmp ebx, ecx
    je .check_kw_end
    movzx eax, byte [rsi+rbx]
    movzx r8d, byte [rdx+rbx]
    cmp eax, r8d
    jne .not_eq
    test r8d, r8d
    jz .not_eq
    inc ebx
    jmp .loop
.check_kw_end:
    cmp byte [rdx+rbx], 0
    jne .not_eq
    mov eax, 1
    pop rbx
    ret
.not_eq:
    xor eax, eax
    pop rbx
    ret

; ---------------------------------------------------------------
; print_all_tokens: ไล่พิมพ์ token ทั้งหมดใน tokens_buf ออก stdout
; ---------------------------------------------------------------
print_all_tokens:
    push rbx
    push r12
    push r13
    xor ebx, ebx                    ; ebx = ตัวนับ index
    lea r12, [tokens_buf]            ; r12 = ตัวชี้ token ปัจจุบัน
    mov r13d, [token_count]
.loop:
    cmp ebx, r13d
    jae .done

    ; พิมพ์ "  L<line> <TYPENAME> "
    lea rsi, [str_line_prefix]
    call print_str

    mov eax, [r12+4]                 ; line
    call print_num

    lea rsi, [str_space]
    call print_str

    mov eax, [r12]                   ; type id
    lea rdx, [type_names]
    mov rax, [rdx+rax*8]
    mov rsi, rax
    call print_str

    lea rsi, [str_space]
    call print_str

    ; พิมพ์ '<text>'
    lea rsi, [str_quote]
    call print_str

    mov rsi, [r12+8]                  ; text_ptr
    mov edx, [r12+16]                 ; text_len
    call print_slice

    lea rsi, [str_quote]
    call print_str

    lea rsi, [str_nl]
    call print_str

    add r12, TOKEN_SIZE
    inc ebx
    jmp .loop
.done:
    pop r13
    pop r12
    pop rbx
    ret

; print_str(rsi = null-terminated string) : เขียนออก stdout
print_str:
    push rbx
    push rsi
    xor ebx, ebx
.len_loop:
    cmp byte [rsi+rbx], 0
    je .go
    inc ebx
    jmp .len_loop
.go:
    mov rdi, 1
    pop rsi
    push rsi
    mov edx, ebx
    call core_write
    pop rsi
    pop rbx
    ret

; print_slice(rsi=ptr, edx=len) : เขียนออก stdout (ไม่ต้อง null-terminated)
print_slice:
    push rax
    push rdi
    mov rdi, 1
    call core_write
    pop rdi
    pop rax
    ret

; print_num(eax = ค่าไม่ติดลบ) : พิมพ์เป็นเลขฐานสิบ
print_num:
    push rbx
    push rsi
    push rdi
    push rdx
    lea rdi, [num_out_buf+23]
    mov byte [rdi], 0
    mov ebx, 10
    test eax, eax
    jnz .conv
    dec rdi
    mov byte [rdi], '0'
    jmp .out
.conv:
    test eax, eax
    jz .out
    xor edx, edx
    div ebx
    add dl, '0'
    dec rdi
    mov [rdi], dl
    jmp .conv
.out:
    lea rax, [num_out_buf+23]
    sub rax, rdi
    mov rsi, rdi
    mov edx, eax
    call print_slice
    pop rdx
    pop rdi
    pop rsi
    pop rbx
    ret

; dbg_print(rsi = message ptr, null-terminated) : เขียนออก stdout ทันที (debug only)

