; parser - CODE ----
dbg_print:
    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push rsi
    xor ebx, ebx
.len:
    cmp byte [rsi+rbx], 0
    je .go
    inc ebx
    jmp .len
.go:
    mov rdi, 1
    pop rsi
    mov edx, ebx
    call core_write
    pop rdi
    pop rsi
    pop rdx
    pop rcx
    pop rbx
    pop rax
    ret

alloc_node:
    mov rax, [node_arena_next]
    lea r11, [node_arena + NODE_SIZE * (MAX_NODES - 1)]
    cmp rax, r11
    jb .room
    lea rsi, [e_lim_node]
    mov eax, edx
    jmp cg_limit_fail
.room:
    mov [rax], ecx
    mov [rax+4], edx
    push rax
    add rax, NODE_SIZE
    mov [node_arena_next], rax
    pop rax
    ret

cur_tok_ptr:
    mov eax, [tok_index]
    imul eax, TOKEN_SIZE
    push rcx
    lea rcx, [tokens_buf]              ; อิงตำแหน่งปัจจุบัน (ไม่ใช้ที่อยู่ตายตัว) -> ลิงก์ในโปรแกรมอื่นได้
    add rax, rcx
    pop rcx
    ret

cur_type:
    call cur_tok_ptr
    mov eax, [rax]
    ret

cur_line:
    call cur_tok_ptr
    mov eax, [rax+4]
    ret

advance_tok:
    inc dword [tok_index]      ; ห้ามแตะ eax/rax - ผู้เรียกบางที่ถือค่า return ไว้ใน rax
    ret

is_cur_type:
    push rcx
    call cur_type
    pop rcx
    cmp eax, ecx
    jne .no
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

is_cur_kw:
    push rbx
    mov rbx, rsi
    mov ecx, T_KEYWORD
    call is_cur_type
    test eax, eax
    jz .no
    call cur_tok_ptr
    mov rsi, [rax+8]
    mov ecx, [rax+16]
    mov rdx, rbx
    call str_eq_slice
    pop rbx
    ret
.no:
    xor eax, eax
    pop rbx
    ret

; is_in_os -> eax=1/2/3 ถ้า token ตอนนี้คือ  in : os / linux / windows  (ident ':' ident) ; ไม่ขยับ tok_index
; rewrite_self(rsi = ชื่อกลุ่ม, edx = ยาว) : จาก token ปัจจุบัน (':' หรือ '{') ถึง '}' ที่ปิดบล็อก  แก้ ident  self.xxx  ให้เป็น  กลุ่ม.xxx
rewrite_self:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rsi
    mov r13d, edx
    mov ebx, [tok_index]
    xor r14d, r14d
.lp:
    cmp ebx, [token_count]
    jae .done
    imul eax, ebx, TOKEN_SIZE
    lea r15, [tokens_buf]
    add r15, rax
    mov eax, [r15]
    cmp eax, T_LBRACE
    jne .nl
    inc r14d
    jmp .nx
.nl:
    cmp eax, T_RBRACE
    jne .ni
    dec r14d
    jz .done
    jmp .nx
.ni:
    cmp eax, T_IDENT
    jne .nx
    mov ecx, [r15+16]
    cmp ecx, 6
    jb .nx
    mov rdi, [r15+8]
    cmp dword [rdi], 'self'
    jne .nx
    cmp byte [rdi+4], '.'
    jne .nx
    lea eax, [r13+rcx-4]
    cmp eax, 60
    ja .nx
    push rcx
    push rdi
    mov ecx, N_NUM
    mov edx, [r15+4]
    call alloc_node
    mov r8, rax
    mov rdi, rax
    mov rsi, r12
    mov ecx, r13d
    rep movsb
    pop rsi
    add rsi, 4
    pop rcx
    sub ecx, 4
    rep movsb
    mov rax, rdi
    sub rax, r8
    mov [r15+8], r8
    mov [r15+16], eax
.nx:
    inc ebx
    jmp .lp
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; eat_colon_opt : ก่อนบล็อก { } จะมี ":" หรือไม่มีก็ได้ (function f(x): { }  =  function f(x) { }) ; eax=1 ถ้าตามด้วย : หรือ {
; is_float_kw -> eax=1 if the current token is the word  float  (does not move)
is_float_kw:
    call cur_tok_ptr
    cmp dword [rax], T_KEYWORD
    jne .no
    cmp dword [rax+16], 5
    jne .no
    mov rsi, [rax+8]
    cmp dword [rsi], 'floa'
    jne .no
    cmp byte [rsi+4], 't'
    jne .no
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

eat_colon_opt:
    mov ecx, T_COLON
    call is_cur_type
    test eax, eax
    jz .nocolon
    call advance_tok
    mov eax, 1
    ret
.nocolon:
    mov ecx, T_LBRACE
    call is_cur_type
    ret

; is_thread_def -> eax=1 if the tokens are   thread : NAME : {   (or  thread : NAME {)   (tok_index does not move)
is_thread_def:
    push rbx
    mov ebx, [tok_index]
    lea eax, [rbx+4]
    cmp eax, [token_count]
    jae .no
    imul eax, ebx, TOKEN_SIZE
    lea rsi, [tokens_buf]
    add rsi, rax
    cmp dword [rsi], T_IDENT
    jne .no
    cmp dword [rsi+16], 6
    jne .no
    mov rax, [rsi+8]
    cmp dword [rax], 'thre'
    jne .no
    cmp word [rax+4], 'ad'
    jne .no
    cmp dword [rsi+TOKEN_SIZE], T_COLON
    jne .no
    cmp dword [rsi+2*TOKEN_SIZE], T_IDENT
    jne .no
    cmp dword [rsi+3*TOKEN_SIZE], T_COLON
    je .yes
    cmp dword [rsi+3*TOKEN_SIZE], T_LBRACE
    jne .no
.yes:
    mov eax, 1
    pop rbx
    ret
.no:
    xor eax, eax
    pop rbx
    ret

; is_par_stmt -> eax=1 ถ้า token ตอนนี้คือ  hardware : cpu : core : do.all :   (ไม่ขยับ tok_index)
is_par_stmt:
    push rbx
    push r12
    mov ebx, [tok_index]
    lea eax, [rbx+8]
    cmp eax, [token_count]
    jae .no
    xor r12d, r12d
.lp:
    cmp r12d, 4
    jae .yes
    lea eax, [rbx+r12*2]
    imul eax, eax, TOKEN_SIZE
    lea rsi, [tokens_buf]
    add rsi, rax
    cmp dword [rsi], T_IDENT
    je .tk_ok
    cmp r12d, 3                              ; hardware:cpu:core:2:  (เลข core แทน do.all)
    jne .no
    cmp dword [rsi], T_NUMBER
    jne .no
    mov rax, [rsi+8]
    cmp word [rax], '0x'
    je .no
    lea rax, [rbx+r12*2]
    imul eax, eax, TOKEN_SIZE
    lea rcx, [tokens_buf]
    cmp dword [rcx+rax+TOKEN_SIZE], T_COLON
    je .num_ok
    cmp dword [rcx+rax+TOKEN_SIZE], T_LBRACE
    jne .no
.num_ok:
    inc r12d
    jmp .lp
.tk_ok:
    cmp dword [rsi+TOKEN_SIZE], T_COLON
    je .sep_ok
    cmp r12d, 3                              ; do.all : { }  หรือ  do.all { }
    jne .no
    cmp dword [rsi+TOKEN_SIZE], T_LBRACE
    jne .no
.sep_ok:
    mov ecx, [rsi+16]
    mov rsi, [rsi+8]
    lea rdx, [par_kw]
    mov rax, r12
    imul eax, eax, 12
    add rdx, rax
    lea rax, [par_kl]
    movzx eax, byte [rax+r12]
    cmp ecx, eax
    jne .no
    call str_eq_slice
    test eax, eax
    jz .no
    inc r12d
    jmp .lp
.yes:
    mov eax, 1
    pop r12
    pop rbx
    ret
.no:
    xor eax, eax
    pop r12
    pop rbx
    ret

is_in_os:
    push rbx
    push rsi
    mov ebx, [tok_index]
    lea eax, [rbx+2]
    cmp eax, [token_count]
    jae .no
    lea rsi, [tokens_buf]
    imul eax, ebx, TOKEN_SIZE
    add rsi, rax
    cmp dword [rsi], T_IDENT
    jne .no
    cmp dword [rsi+16], 2
    jne .no
    mov rax, [rsi+8]
    cmp word [rax], 'in'
    jne .no
    cmp dword [rsi+TOKEN_SIZE], T_COLON     ; in:os  หรือ  in.os  (ใช้ : หรือ . ก็ได้)
    je .sep_ok
    cmp dword [rsi+TOKEN_SIZE], T_DOT
    jne .no
.sep_ok:
    cmp dword [rsi+2*TOKEN_SIZE], T_IDENT
    jne .no
    mov rax, [rsi+2*TOKEN_SIZE+8]
    cmp dword [rsi+2*TOKEN_SIZE+16], 2
    jne .not_os
    cmp word [rax], 'os'
    jne .pk
    mov eax, 1
    jmp .out
.not_os:
    cmp dword [rsi+2*TOKEN_SIZE+16], 3
    jne .not_cpu
    cmp word [rax], 'cp'
    jne .not_cpu2
    cmp byte [rax+2], 'u'
    jne .pk
    mov eax, 4
    jmp .out
.not_cpu2:
    cmp word [rax], 'me'
    jne .pk
    cmp byte [rax+2], 'm'
    jne .pk
    mov eax, 7
    jmp .out
.not_cpu:
    cmp dword [rsi+2*TOKEN_SIZE+16], 4
    jne .not_time
    cmp dword [rax], 'time'
    jne .not_time2
    mov eax, 5
    jmp .out
.not_time2:
    cmp dword [rax], 'file'
    jne .pk
    mov eax, 10                             ; in:file (load("...") ถูกขยายก่อน parse แล้ว)
    jmp .out
.not_time:
    cmp dword [rsi+2*TOKEN_SIZE+16], 5
    jne .not_linux
    cmp dword [rax], 'linu'
    jne .not_linux2
    cmp byte [rax+4], 'x'
    jne .pk
    mov eax, 2
    jmp .out
.not_linux2:
    cmp dword [rax], 'noop'
    jne .pk
    cmp byte [rax+4], 't'
    jne .pk
    mov eax, 6
    jmp .out
.not_linux:
    cmp dword [rsi+2*TOKEN_SIZE+16], 6
    jne .not_six
    cmp dword [rax], 'noex'
    jne .pk
    cmp word [rax+4], 'am'
    jne .pk
    mov eax, 12                             ; in:noexam : no examine pass (hot loop inversion)
    jmp .out
.not_six:
    cmp dword [rsi+2*TOKEN_SIZE+16], 7
    jne .pk
    cmp dword [rax], 'exam'
    jne .not_exam
    cmp word [rax+4], 'in'
    jne .pk
    cmp byte [rax+6], 'e'
    jne .pk
    mov eax, 13                             ; in:examine : print the hot-spot report
    jmp .out
.not_exam:
    cmp dword [rax], 'wind'
    jne .not_wind
    cmp dword [rax+3], 'dows'
    jne .pk
    mov eax, 3
    jmp .out
.not_wind:
    cmp dword [rax], 'chec'
    jne .pk
    cmp dword [rax+3], 'cked'
    jne .pk
    mov eax, 11                             ; in:checked : + - * stop the program on overflow
    jmp .out
.pk:
    push rsi                                ; in:nofx / in:noinline ... : one optimisation off
    mov rdx, [rsi+2*TOKEN_SIZE+8]
    mov ecx, [rsi+2*TOKEN_SIZE+16]
    call knob_unroll
    test eax, eax
    jnz .kn_hit2
    lea r8, [knob_table]
.kn:
    cmp qword [r8], 0
    je .kn_none
    push rcx
    push rdx
    push r8
    mov rsi, rdx
    mov rdx, [r8]
    call str_eq_slice
    pop r8
    pop rdx
    pop rcx
    test eax, eax
    jnz .kn_hit
    add r8, 16
    jmp .kn
.kn_hit2:
    pop rsi
    mov eax, 14
    jmp .out
.kn_hit:
    mov eax, [r8+8]
    or [cg_off], eax
    pop rsi
    mov eax, 14
    jmp .out
.kn_none:
    pop rsi
    mov eax, 9                              ; ชื่ออื่น = แพ็กเกจ inc/NAME.inc
    jmp .out
.no:
    xor eax, eax
.out:
    pop rsi
    pop rbx
    ret

parse_error:
    mov rdi, 2
    lea rsi, [msg_parse_err]
    mov edx, 22
    call core_write
    call cur_line
    call ld_map
    call itoa_into_buf
    mov rdi, 2
    call core_write
    call ld_err_file
    cmp qword [parse_hint], 0
    jne .have_hint
    cmp dword [ld_map_k], 0                 ; the error is inside a loaded file with no better hint : say what a loaded file may hold
    jl .have_hint
    lea rax, [hint_loadfile]
    mov [parse_hint], rax
.have_hint:
    cmp qword [parse_hint], 0
    je .nohint
    lea rsi, [hint_sep]
    call core_err_z
    mov rsi, [parse_hint]
    call core_err_z
.nohint:
    lea rsi, [str_nl]
    mov rdi, 2
    mov edx, 1
    call core_write
    mov edi, 1
    call core_abort

itoa_into_buf:
    push rbx
    push rdi
    lea rdi, [err_line_buf+23]
    mov byte [rdi], 0
    mov ebx, 10
    test eax, eax
    jnz .conv
    dec rdi
    mov byte [rdi], '0'
    jmp .fin
.conv:
    test eax, eax
    jz .fin
    xor edx, edx
    div ebx
    add dl, '0'
    dec rdi
    mov [rdi], dl
    jmp .conv
.fin:
    lea rax, [err_line_buf+23]
    sub rax, rdi
    mov rsi, rdi
    mov edx, eax
    pop rdi
    pop rbx
    ret

parse_primary:
    core_stack_check
    push rbx
    push r12
    push r13
    push r14
    push r15
    call cur_type
    cmp eax, T_NUMBER
    jne .try_string
    mov ecx, N_NUM
    call cur_line
    mov edx, eax
    call alloc_node
    push rax
    call cur_tok_ptr
    mov rcx, [rax+8]
    mov r8d, [rax+16]
    pop rax
    mov [rax+8], rcx
    mov [rax+16], r8
    call advance_tok
    jmp .ret_ok

.try_string:
    call cur_type
    cmp eax, T_STRING
    jne .try_cmdlit
    mov ecx, N_STR
    call cur_line
    mov edx, eax
    call alloc_node
    push rax
    call cur_tok_ptr
    mov rcx, [rax+8]
    mov r8d, [rax+16]
    pop rax
    mov [rax+8], rcx
    mov [rax+16], r8
    call advance_tok
    jmp .ret_ok

.try_cmdlit:
    call cur_type
    cmp eax, T_CMDLIT
    jne .try_mcode
    call cur_tok_ptr                 ; 'green' / 'Color.green' : the number of an enum name (any other 'text' stays a command literal)
    mov rsi, [rax+8]
    mov ecx, [rax+16]
    call enum_find
    cmp eax, 1
    jne .cl_chk2
    mov eax, r8d
    push rax
    call advance_tok
    pop rax
    call enum_mk
    jmp .ret_ok
.cl_chk2:
    cmp eax, 2
    jne .cl_plain
    lea rax, [hint_enum_amb]
    mov [parse_hint], rax
    jmp .err
.cl_plain:
    mov ecx, N_CMDLIT
    call cur_line
    mov edx, eax
    call alloc_node
    push rax
    call cur_tok_ptr
    mov rcx, [rax+8]
    mov r8d, [rax+16]
    pop rax
    mov [rax+8], rcx
    mov [rax+16], r8
    call advance_tok
    jmp .ret_ok

.try_mcode:
    call cur_type
    cmp eax, T_MCODE
    jne .try_lparen
    mov ecx, N_MCODE
    call cur_line
    mov edx, eax
    call alloc_node
    push rax
    call cur_tok_ptr
    mov rcx, [rax+8]
    mov r8d, [rax+16]
    pop rax
    mov [rax+8], rcx
    mov [rax+16], r8
    call advance_tok
    jmp .ret_ok

.try_lparen:
    call cur_type
    cmp eax, T_LPAREN
    jne .try_boolkw
    call advance_tok
    call parse_expr
    push rax
    mov ecx, T_RPAREN
    call is_cur_type
    test eax, eax
    jz .err
    call advance_tok
    pop rax
    jmp .ret_ok

.try_boolkw:
    lea rsi, [kwtxt_true]
    call is_cur_kw
    test eax, eax
    jz .bk2
    lea r12, [str_digit1]
    jmp .bk_make
.bk2:
    lea rsi, [kwtxt_false]
    call is_cur_kw
    test eax, eax
    jz .bk3
    lea r12, [str_digit0]
    jmp .bk_make
.bk3:
    lea rsi, [kwtxt_nl]
    call is_cur_kw
    test eax, eax
    jz .try_nldel
    lea r12, [str_digit0]
.bk_make:
    mov ecx, N_NUM
    call cur_line
    mov edx, eax
    call alloc_node
    mov [rax+8], r12
    mov qword [rax+16], 1
    push rax
    call advance_tok
    pop rax
    jmp .ret_ok

.try_nldel:
    lea rsi, [kwtxt_nldel]
    call is_cur_kw
    test eax, eax
    jz .try_protect
    mov ecx, N_NLDEL
    call cur_line
    mov edx, eax
    call alloc_node
    push rax
    call advance_tok
    pop rax
    jmp .ret_ok

.try_protect:
    lea rsi, [kwtxt_protect2]
    call is_cur_kw
    test eax, eax
    jz .try_ident2
    call cur_line
    mov r13d, eax
    call advance_tok
    mov ecx, T_LPAREN
    call is_cur_type
    test eax, eax
    jz .err
    call advance_tok
    call parse_block
    mov r12, rax
    mov ecx, T_RPAREN
    call is_cur_type
    test eax, eax
    jz .err
    call advance_tok
    mov ecx, N_PROTECT
    mov edx, r13d
    call alloc_node
    mov dword [cg_use_protect], 1
    mov [rax+48], r12
    jmp .ret_ok

.try_ident:
.try_ident2:
    call cur_type
    cmp eax, T_IDENT
    je .do_ident
    jmp .err

.do_ident:
    call cur_tok_ptr
    mov rbx, [rax+8]
    mov r12d, [rax+16]
    call cur_line
    mov r13d, eax
    call advance_tok

    mov ecx, T_LPAREN
    call is_cur_type
    test eax, eax
    jz .plain_ident

    call advance_tok
    mov ecx, N_CALL
    mov edx, r13d
    call alloc_node
    mov r14, rax
    mov [r14+8], rbx
    mov [r14+16], r12

    mov ecx, T_RPAREN
    call is_cur_type
    test eax, eax
    jnz .call_no_args

    mov r15, 0
.arg_loop:
    mov ecx, T_COMMA
    call is_cur_type
    test eax, eax
    jz .arg_expr
    mov ecx, N_EMPTY
    call cur_line
    mov edx, eax
    call alloc_node
    jmp .arg_have
.arg_expr:
    call parse_expr
.arg_have:
    cmp dword [rax], N_CMDLIT              ; 'word' argument: remember which command it belongs to (its options)
    jne .ah_nc
    mov [rax+32], r14
.ah_nc:
    test r15, r15
    jnz .arg_link
    mov [r14+24], rax
    jmp .arg_next
.arg_link:
    mov [r15+56], rax
.arg_next:
    mov r15, rax
    mov ecx, T_COMMA
    call is_cur_type
    test eax, eax
    jz .call_no_args
    call advance_tok
    jmp .arg_loop

.call_no_args:
    mov ecx, T_RPAREN
    call is_cur_type
    test eax, eax
    jz .err
    call advance_tok
    mov rax, r14
    cmp r12d, 4                            ; send(name:[i], v) -> list_put(name, i, v)
    jne .ret_ok
    mov rcx, [r14+8]
    cmp dword [rcx], 'send'
    jne .ret_ok
    mov rdx, [r14+24]
    test rdx, rdx
    jz .ret_ok
    cmp dword [rdx], N_CALL
    jne .ret_ok
    cmp dword [rdx+32], 2
    jne .ret_ok
    mov rcx, [rdx+56]                      ; the value (second argument of send)
    test rcx, rcx
    jz .ret_ok
    mov rsi, [rdx+24]
    mov rsi, [rsi+56]                      ; the index
    mov [rsi+56], rcx
    mov qword [rdx+56], 0
    mov rax, rdx
    jmp .ret_ok

.plain_ident:
    mov ecx, N_IDENT
    mov edx, r13d
    call alloc_node
    mov [rax+8], rbx
    mov [rax+16], r12
    jmp .ret_ok

.ret_ok:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.err:
    call parse_error

parse_postfix:
    push rbx
    push r12
    push r13
    call parse_primary
    mov rbx, rax
.loop:
    xor r13d, r13d
    cmp dword [rbx], N_CALL
    jne .nodot
    mov ecx, T_DOT
    call is_cur_type
    test eax, eax
    jnz .dotcall
.nodot:
    mov ecx, T_LBRACKET
    call is_cur_type
    test eax, eax
    jnz .br
    cmp dword [rbx], N_IDENT              ; name:[i]  = "create / overwrite element i"
    jne .done
    mov ecx, T_COLON
    call is_cur_type
    test eax, eax
    jz .done
    mov eax, [tok_index]
    inc eax
    imul eax, TOKEN_SIZE
    lea rdx, [tokens_buf]
    mov eax, [rdx+rax]
    cmp eax, T_LBRACKET
    jne .done
    call advance_tok
    mov r13d, 2
    jmp .br2
.br:
    mov r13d, 1
.br2:
    call advance_tok
    call parse_expr
    mov r12, rax
    mov ecx, T_RBRACKET
    call is_cur_type
    test eax, eax
    jz .err
    call advance_tok
    mov ecx, N_CALL                       ; x[i] -> list_get(x, i) ; x:[i] -> list_put(x, i, ...) (the value is added by the statement / send)
    call cur_line
    mov edx, eax
    call alloc_node
    lea rcx, [ls_get]
    cmp r13d, 2
    jne .nm
    lea rcx, [ls_put]
.nm:
    mov [rax+8], rcx
    mov qword [rax+16], 8
    mov [rax+24], rbx
    mov [rbx+56], r12
    mov [rax+32], r13d
    cmp dword [rbx], N_IDENT              ; remember "this name is used as a list" (so  pub x = {}  becomes a list)
    jne .nrec
    mov ecx, [ls_nn]
    cmp ecx, 64
    jae .nrec
    shl ecx, 4
    lea rdx, [ls_names]
    mov rsi, [rbx+8]
    mov [rdx+rcx], rsi
    mov rsi, [rbx+16]
    mov [rdx+rcx+8], rsi
    inc dword [ls_nn]
.nrec:
    mov rbx, rax
    jmp .loop
.done:
    mov rax, rbx
    pop r13
    pop r12
    pop rbx
    ret
.dotcall:                                 ; thread.NAME().done()  ->  thread.done(NAME)
    mov rsi, [rbx+8]
    cmp dword [rbx+16], 8
    jb .err
    cmp dword [rsi], 'thre'
    jne .err
    cmp word [rsi+4], 'ad'
    jne .err
    cmp byte [rsi+6], '.'
    jne .err
    cmp qword [rbx+24], 0
    jne .err
    mov r12, rbx
    call advance_tok                      ; the dot
    mov ecx, T_IDENT
    call is_cur_type
    test eax, eax
    jz .err
    call cur_tok_ptr
    cmp dword [rax+16], 4
    jne .err
    mov rcx, [rax+8]
    cmp dword [rcx], 'done'
    jne .err
    call advance_tok
    mov ecx, T_LPAREN
    call is_cur_type
    test eax, eax
    jz .err
    call advance_tok
    mov ecx, T_RPAREN
    call is_cur_type
    test eax, eax
    jz .err
    call advance_tok
    mov ecx, N_IDENT
    mov edx, [r12+4]
    call alloc_node
    mov rsi, [r12+8]
    add rsi, 7
    mov [rax+8], rsi
    mov ecx, [r12+16]
    sub ecx, 7
    mov [rax+16], rcx
    mov r13, rax
    mov ecx, N_CALL
    mov edx, [r12+4]
    call alloc_node
    lea rsi, [str_thread_done]
    mov [rax+8], rsi
    mov qword [rax+16], 11
    mov [rax+24], r13
    mov rbx, rax
    jmp .loop

.err:
    call parse_error

parse_unary:
    core_stack_check
    push rbx
    mov ecx, T_MINUS
    call is_cur_type
    test eax, eax
    jz .not_minus
    call cur_line
    push rax
    call advance_tok
    call parse_unary
    mov rbx, rax
    mov ecx, N_UNARY
    pop rdx
    call alloc_node
    mov qword [rax+8], OP_NEG
    mov [rax+16], rbx
    pop rbx
    ret
.not_minus:
    lea rsi, [kwtxt_not]
    call is_cur_kw
    test eax, eax
    jz .not_not
    call cur_line
    push rax
    call advance_tok
    call parse_unary
    mov rbx, rax
    mov ecx, N_UNARY
    pop rdx
    call alloc_node
    mov qword [rax+8], OP_NOT
    mov [rax+16], rbx
    pop rbx
    ret
.not_not:
    mov ecx, T_LBRACKET
    call is_cur_type
    test eax, eax
    jz .not_memref
    call cur_line
    push rax
    call advance_tok
    call parse_expr
    mov rbx, rax
    mov ecx, T_RBRACKET
    call is_cur_type
    test eax, eax
    jz .err
    call advance_tok
    mov ecx, N_MEMREF
    pop rdx
    call alloc_node
    mov [rax+8], rbx
    pop rbx
    ret
.not_memref:
    pop rbx
    jmp parse_postfix
.err:
    call parse_error

peek_binop_code:
    call cur_type
    cmp eax, T_PLUS
    jne .c1
    mov eax, OP_ADD
    ret
.c1:
    cmp eax, T_MINUS
    jne .c2
    mov eax, OP_SUB
    ret
.c2:
    cmp eax, T_EQEQ
    jne .c3
    mov eax, OP_EQEQ
    ret
.c3:
    cmp eax, T_NEQ
    jne .c4
    mov eax, OP_NEQ
    ret
.c4:
    cmp eax, T_GT
    jne .c5
    mov eax, OP_GT
    ret
.c5:
    cmp eax, T_LT
    jne .c6
    mov eax, OP_LT
    ret
.c6:
    cmp eax, T_GE
    jne .c7
    mov eax, OP_GE
    ret
.c7:
    cmp eax, T_LE
    jne .c8
    mov eax, OP_LE
    ret
.c8:
    cmp eax, T_STAR
    jne .c9
    mov eax, OP_MUL
    ret
.c9:
    cmp eax, T_SLASH
    jne .c10
    mov eax, OP_DIV
    ret
.c10:
    cmp eax, T_PERCENT
    jne .c10a
    mov eax, OP_MOD
    ret
.c10a:
    cmp eax, T_ARROW
    jne .c10b
    mov eax, OP_RANGE
    ret
.c10b:
    cmp eax, T_IDENT              ; `to` on the same line as the number before it :  1 to 3
    jne .c11
    push rsi
    call cur_tok_ptr
    mov rsi, rax
    cmp dword [rsi+16], 2
    jne .c10c
    mov rax, [rsi+8]
    cmp word [rax], 'to'
    jne .c10c
    mov eax, [rsi+4]
    cmp eax, [rsi-TOKEN_SIZE+4]   ; a name `to` that starts the next line is not the operator
    jne .c10c
    pop rsi
    mov eax, OP_RANGE
    ret
.c10c:
    pop rsi
    xor eax, eax
    ret
.c11:
    cmp eax, T_KEYWORD
    jne .no
    lea rsi, [kwtxt_and]
    call is_cur_kw
    test eax, eax
    jz .k2
    mov eax, OP_AND
    ret
.k2:
    lea rsi, [kwtxt_or]
    call is_cur_kw
    test eax, eax
    jz .k3
    mov eax, OP_OR
    ret
.k3:
    lea rsi, [kwtxt_xor]
    call is_cur_kw
    test eax, eax
    jz .no
    mov eax, OP_XOR
    ret
.no:
    xor eax, eax
    ret

parse_expr:
    push rbx
    push r12
    push r13
    push r14
    call parse_unary
    mov rbx, rax
.loop:
    call peek_binop_code
    test eax, eax
    jz .done
    mov r12d, eax
    call cur_line
    mov r13d, eax
    call advance_tok
    call parse_unary
    mov r14, rax
    mov ecx, N_BINOP
    mov edx, r13d
    call alloc_node
    mov [rax+8], r12
    mov [rax+16], rbx
    mov [rax+24], r14
    mov rbx, rax
    jmp .loop
.done:
    mov rax, rbx
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

parse_block:
    core_stack_check
    push rbx
    push r12
    mov ecx, T_LBRACE
    call is_cur_type
    test eax, eax
    jz .err
    call advance_tok

    mov rbx, 0
    mov r12, 0
.loop:
    mov ecx, T_RBRACE
    call is_cur_type
    test eax, eax
    jnz .done
    call parse_statement
    test rbx, rbx
    jnz .link
    mov rbx, rax
    jmp .next
.link:
    mov [r12+56], rax
.next:
    mov r12, rax
.tw:
    cmp qword [r12+56], 0
    je .tw_done
    mov r12, [r12+56]
    jmp .tw
.tw_done:
    jmp .loop
.done:
    call advance_tok
    mov rax, rbx
    pop r12
    pop rbx
    ret
.err:
    call parse_error

; wrapper: เก็บ/คืน rbx,r12-r15 ให้ผู้เรียก (parse_block/parse_program) ไม่ให้โดนทับ
parse_statement:
    core_stack_check
    push rbx
    push r12
    push r13
    push r14
    push r15
    call cur_line                ; บรรทัดที่เริ่มคำสั่ง (node ได้บรรทัดนี้ ไม่ใช่บรรทัดของ token ถัดไป -> error ชี้บรรทัดถูก)
    push rax
    call parse_statement_inner
    pop rcx
    test rax, rax
    jz .nol
    test ecx, ecx
    jz .nl0
    mov [rax+4], ecx
.nl0:
    mov rcx, [grp_pend_head]         ; methods written inside a group { } follow the group's declaration
    test rcx, rcx
    jz .nol
    mov [rax+56], rcx
    mov qword [grp_pend_head], 0
    mov qword [grp_pend_tail], 0
.nol:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

parse_statement_inner:
    cmp dword [dbg_on], 0
    je .nodbg1
    lea rsi, [dbg2]
    call dbg_print
.nodbg1:

    lea rsi, [kwtxt_If]
    call is_cur_kw
    test eax, eax
    jnz .p_if
    lea rsi, [kwtxt_if2]
    call is_cur_kw
    test eax, eax
    jnz .p_if

    lea rsi, [kwtxt_while]
    call is_cur_kw
    test eax, eax
    jnz .p_while

    lea rsi, [kwtxt_for]
    call is_cur_kw
    test eax, eax
    jnz .p_for

    lea rsi, [kwtxt_function]
    call is_cur_kw
    test eax, eax
    jnz .p_func

    lea rsi, [kwtxt_return]
    call is_cur_kw
    test eax, eax
    jnz .p_return

    lea rsi, [kwtxt_break]
    call is_cur_kw
    test eax, eax
    jnz .p_break

    lea rsi, [kwtxt_continue]
    call is_cur_kw
    test eax, eax
    jnz .p_continue

    call is_in_os
    test eax, eax
    jnz .p_inos

    call is_par_stmt
    test eax, eax
    jnz .p_par

    call is_thread_def
    test eax, eax
    jnz .p_thread


    lea rsi, [kwtxt_purge]
    call is_cur_kw
    test eax, eax
    jnz .p_purge

    lea rsi, [kwtxt_scr]
    call is_cur_kw
    test eax, eax
    jnz .p_vardecl
    lea rsi, [kwtxt_pub]
    call is_cur_kw
    test eax, eax
    jnz .p_vardecl
    lea rsi, [kwtxt_con]
    call is_cur_kw
    test eax, eax
    jnz .p_vardecl
    lea rsi, [kwtxt_ghost]
    call is_cur_kw
    test eax, eax
    jnz .p_vardecl

    lea rsi, [kwtxt_asm64x]
    call is_cur_kw
    test eax, eax
    jnz .p_asmblock
    lea rsi, [kwtxt_asm86x]
    call is_cur_kw
    test eax, eax
    jnz .p_asmblock

    mov ecx, T_IDENT
    call is_cur_type
    test eax, eax
    jnz .ident_stmt

.expr_stmt:
    call parse_expr
    mov rbx, rax
    cmp dword [rbx], N_CALL                ; x[i] = v   x[i]: v   x:[i] = v
    jne .es_plain
    mov eax, [rbx+32]
    test eax, eax
    jz .es_plain
    mov ecx, T_EQ
    call is_cur_type
    test eax, eax
    jnz .es_asg
    mov ecx, T_COLON
    call is_cur_type
    test eax, eax
    jz .es_plain
.es_asg:
    call advance_tok
    call parse_expr
    mov rcx, [rbx+24]
    mov rcx, [rcx+56]
    mov [rcx+56], rax                      ; value = third argument
    cmp dword [rbx+32], 1
    jne .es_plain
    lea rax, [ls_set]
    mov [rbx+8], rax
.es_plain:
    mov ecx, N_EXPRSTMT
    call cur_line
    mov edx, eax
    call alloc_node
    mov [rax+8], rbx
    ret

.p_if:
    call cur_line
    push rax
    call advance_tok
    call parse_expr
    mov rbx, rax
    call eat_colon_opt
    test eax, eax
    jz .err
    call parse_block
    mov r12, rax
    mov ecx, N_IF
    pop rdx
    call alloc_node
    mov r13, rax
    mov [r13+8], rbx
    mov [r13+48], r12

    mov r14, 0
.elif_loop:
    lea rsi, [kwtxt_elif]
    call is_cur_kw
    test eax, eax
    jz .check_else
    call advance_tok
    call parse_expr
    mov rbx, rax
    call eat_colon_opt
    test eax, eax
    jz .err
    call parse_block
    mov r12, rax
    mov ecx, N_ELIF
    call cur_line
    mov edx, eax
    call alloc_node
    mov [rax+8], rbx
    mov [rax+48], r12
    test r14, r14
    jnz .elif_link
    mov [r13+32], rax
    jmp .elif_next
.elif_link:
    mov [r14+56], rax
.elif_next:
    mov r14, rax
    jmp .elif_loop

.check_else:
    lea rsi, [kwtxt_else]
    call is_cur_kw
    test eax, eax
    jz .if_done
    call advance_tok
    call eat_colon_opt
    test eax, eax
    jz .err
    call parse_block
    mov [r13+40], rax
.if_done:
    mov rax, r13
    ret

.p_thread:                               ; thread:name: { ... }   the body of a named thread (run it with cpu(thread.run(name), ...))
    mov dword [cg_par_prog], 1
    call .thread_flags
    call cur_line
    push rax
    mov eax, [tok_index]
    add eax, 2
    imul eax, eax, TOKEN_SIZE
    lea rcx, [tokens_buf]
    add rcx, rax
    mov r13, [rcx+8]
    mov r14d, [rcx+16]
    mov ecx, 3
.tskip:
    push rcx
    call advance_tok
    pop rcx
    dec ecx
    jnz .tskip
    call eat_colon_opt
    test eax, eax
    jz .err
    call parse_block
    mov r12, rax
    mov ecx, N_THREAD
    pop rdx
    call alloc_node
    mov [rax+48], r12
    mov [rax+8], r13
    mov [rax+16], r14
    ret

.p_wait:                                 ; wait(expression) : spin (yielding the core) until the expression is not 0
    call cur_line
    push rax
    call advance_tok
    mov ecx, T_LPAREN
    call is_cur_type
    test eax, eax
    jz .err
    call advance_tok
    call parse_expr
    mov rbx, rax
    mov ecx, T_RPAREN
    call is_cur_type
    test eax, eax
    jz .err
    call advance_tok
    call .thread_flags
    pop r12                               ; line
    mov edx, r12d                         ; yield statement : thread.yield()
    mov ecx, N_CALL
    call alloc_node
    lea rcx, [str_thread_yield]
    mov [rax+8], rcx
    mov qword [rax+16], 12
    mov r13, rax
    mov edx, r12d
    mov ecx, N_EXPRSTMT
    call alloc_node
    mov [rax+8], r13
    mov r13, rax                          ; body
    mov edx, r12d
    mov ecx, N_NUM
    call alloc_node
    lea rcx, [str_zero1]
    mov [rax+8], rcx
    mov qword [rax+16], 1
    mov r14, rax
    mov edx, r12d
    mov ecx, N_BINOP
    call alloc_node
    mov qword [rax+8], OP_EQEQ
    mov [rax+16], rbx
    mov [rax+24], r14
    mov rbx, rax
    mov edx, r12d
    mov ecx, N_WHILE
    call alloc_node
    mov [rax+8], rbx
    mov [rax+48], r13
    ret

; thread syntax needs no  in:  lines : it turns on os / cpu / hw by itself

.thread_flags:
    mov dword [cg_use_thread], 1
    cmp dword [cg_use_os], 0
    jne .tf_o
    mov dword [cg_use_os], 1
.tf_o:
    mov dword [cg_use_cpu], 1
    mov dword [cg_use_hw], 1
    ret

.p_par:
    mov dword [cg_par_prog], 1
    ; hardware:cpu:core:do.all: { ... }  -> ทุก core รันบล็อกนี้พร้อมกัน (ต้องมี in:os + in:cpu + in:hw)
    ; hardware:cpu:core:N: { ... }       -> เฉพาะ core หมายเลข N
    call cur_line
    push rax
    xor r13d, r13d
    xor r14d, r14d
    mov eax, [tok_index]
    add eax, 6
    imul eax, eax, TOKEN_SIZE
    lea rcx, [tokens_buf]
    add rcx, rax
    cmp dword [rcx], T_NUMBER
    jne .pnum_no
    mov r13, [rcx+8]
    mov r14d, [rcx+16]
.pnum_no:    mov ecx, 7
.pskip:
    push rcx
    call advance_tok
    pop rcx
    dec ecx
    jnz .pskip
    call eat_colon_opt
    test eax, eax
    jz .err
    call parse_block
    mov r12, rax
    mov ecx, N_PAR
    pop rdx
    call alloc_node
    mov [rax+48], r12
    mov [rax+8], r13                ; ชื่อ/เลข core (0 = ทุก core)
    mov [rax+16], r14
    ret

.p_while:
    call cur_line
    push rax
    call advance_tok
    call parse_expr
    mov rbx, rax
    call eat_colon_opt
    test eax, eax
    jz .err
    call parse_block
    mov r12, rax
    mov ecx, N_WHILE
    pop rdx
    call alloc_node
    mov [rax+8], rbx
    mov [rax+48], r12
    ret

.p_for:
    call cur_line
    push rax
    call advance_tok
    mov ecx, T_LPAREN
    call is_cur_type
    test eax, eax
    jz .err
    call advance_tok

    mov ecx, T_IDENT
    call is_cur_type
    test eax, eax
    jz .err
    call cur_tok_ptr
    mov rbx, [rax+8]
    mov r12d, [rax+16]
    call advance_tok

    mov ecx, T_COLON
    call is_cur_type
    test eax, eax
    jz .err
    call advance_tok
    call parse_expr
    mov r13, rax
    mov ecx, T_COMMA
    call is_cur_type
    test eax, eax
    jz .err
    call advance_tok
    call parse_expr
    mov r14, rax
    mov ecx, T_COMMA
    call is_cur_type
    test eax, eax
    jz .err
    call advance_tok

    mov ecx, T_IDENT
    call is_cur_type
    test eax, eax
    jz .err
    call advance_tok
    mov r15d, OP_ADD
    mov ecx, T_PLUSPLUS
    call is_cur_type
    test eax, eax
    jnz .step_pp
    mov ecx, T_MINUSMINUS
    call is_cur_type
    test eax, eax
    jz .err
    mov r15d, 2
    jmp .step_done
.step_pp:
    mov r15d, 1
.step_done:
    call advance_tok

    mov ecx, T_RPAREN
    call is_cur_type
    test eax, eax
    jz .err
    call advance_tok
    call eat_colon_opt
    test eax, eax
    jz .err
    call parse_block
    mov rsi, rax

    mov ecx, N_FOR
    pop rdx
    call alloc_node
    mov [rax+8], rbx
    mov [rax+16], r12
    mov [rax+24], r13
    mov [rax+32], r14
    mov [rax+40], r15
    mov [rax+48], rsi
    ret

.p_func:
    mov dword [cg_has_func], 1     ; มีฟังก์ชัน -> ต้องมีตัวตรวจ stack
    call cur_line
    push rax
    call advance_tok
    mov ecx, T_IDENT
    call is_cur_type
    test eax, eax
    jz .err
    call cur_tok_ptr
    mov rbx, [rax+8]
    mov r12d, [rax+16]
    call advance_tok

    mov ecx, T_LPAREN
    call is_cur_type
    test eax, eax
    jz .err
    call advance_tok

    mov r13, 0
    mov r14, 0
    mov ecx, T_RPAREN
    call is_cur_type
    test eax, eax
    jnz .no_params
.param_loop:
    mov ecx, T_IDENT
    call is_cur_type
    test eax, eax
    jz .err
    call cur_tok_ptr
    mov rsi, [rax+8]
    mov edx, [rax+16]
    push rsi
    push rdx
    call cur_line
    mov ecx, N_PARAM
    mov edx, eax
    call alloc_node
    pop rdx
    pop rsi
    mov [rax+8], rsi
    mov [rax+16], rdx
    test r14, r14
    jnz .param_link
    mov r13, rax
    jmp .param_next
.param_link:
    mov [r14+56], rax
.param_next:
    mov r14, rax
    mov qword [r14+24], 0
    call advance_tok
    call is_float_kw                ; name float  : a float parameter
    test eax, eax
    jz .pnf
    mov qword [r14+24], 1
    call advance_tok
.pnf:
    mov ecx, T_COMMA
    call is_cur_type
    test eax, eax
    jz .no_params
    call advance_tok
    jmp .param_loop
.no_params:
    mov ecx, T_RPAREN
    call is_cur_type
    test eax, eax
    jz .err
    call advance_tok
    xor r14d, r14d
    call is_float_kw                ; ) float :  the function gives a float back
    test eax, eax
    jz .rnf
    mov r14d, 1
    call advance_tok
.rnf:
    call eat_colon_opt
    test eax, eax
    jz .err
    xor ecx, ecx                    ; function กลุ่ม|วิธี(...)  /  กลุ่ม.วิธี(...) : ใน body  self.x  คือ  กลุ่ม.x
.mk:
    cmp ecx, r12d
    jae .nomethod
    movzx eax, byte [rbx+rcx]
    cmp al, '|'                     ; กลุ่ม|วิธี = เมธอดของตัวแปรเอง (มี self) ; กลุ่ม.ชื่อ = ฟังก์ชันที่เก็บไว้ใต้ชื่อ (ไม่มี self)
    je .ismethod
    inc ecx
    jmp .mk
.ismethod:
    test ecx, ecx
    jz .nomethod
    mov rsi, rbx
    mov edx, ecx
    call rewrite_self
.nomethod:
    call parse_block
    mov rsi, rax

    mov ecx, N_FUNCDECL
    pop rdx
    call alloc_node
    mov [rax+8], rbx
    mov [rax+16], r12
    mov [rax+24], r13
    mov [rax+32], r14
    mov [rax+48], rsi
    ret

.p_return:
    call cur_line
    push rax
    call advance_tok
    mov ecx, T_RBRACE
    call is_cur_type
    test eax, eax
    jnz .ret_noval
    mov ecx, N_RETURN
    pop rdx
    call alloc_node
    push rax
    call parse_expr
    pop rcx
    mov [rcx+8], rax
    push rcx
    mov ecx, T_COMMA                 ; return a, b  : return ให้ค่าเดียวเท่านั้น
    call is_cur_type
    test eax, eax
    jz .ret_one
    call cur_line
    mov [cg_cur_line], eax
    lea rsi, [e_ret_one]
    xor r8d, r8d
    xor r9d, r9d
    jmp cg_fail
.ret_one:
    pop rax
    ret
.ret_noval:
    mov ecx, N_RETURN
    pop rdx
    call alloc_node
    ret

.p_break:
    mov ecx, N_BREAK
    call cur_line
    mov edx, eax
    call alloc_node
    push rax
    call advance_tok
    pop rax
    ret

.p_continue:
    mov ecx, N_CONTINUE
    call cur_line
    mov edx, eax
    call alloc_node
    push rax
    call advance_tok
    pop rax
    ret

.p_inos:
    ; in:os  -> โปรแกรมนี้ใช้ OS (ออกโปรแกรม / พิมพ์ข้อความ / สร้าง .exe .elf ได้) ; ไม่มีบรรทัดนี้ = โค้ดที่ได้ไม่พึ่ง OS เลย
    call cur_line
    mov edx, eax
    mov ecx, N_INOS
    call alloc_node
    push rax
    call is_in_os                  ; 1 = in:os  2 = in:linux  3 = in:windows  4 = in:cpu  5 = in:time
    cmp eax, 4
    je .in_cpu
    cmp eax, 14
    je .inos_any                   ; in:nofx ... : the flag was set while reading the line
    cmp eax, 9
    jne .not_pkg
    call pk_use                    ; in:ชื่ออื่น : แพ็กเกจ inc/ชื่อ.inc (kind: lib = ไลบรารีให้ภาษาอื่นเรียก)
    jmp .inos_any
.not_pkg:
    cmp eax, 10
    je .inos_any
    cmp eax, 11
    jne .not_chk
    mov dword [cg_checked], 1      ; in:checked : + - * และ ++ -- หยุดโปรแกรมเมื่อล้น (jo) ; ไม่มี in:os = hlt
    jmp .inos_any
.not_chk:
    cmp eax, 12
    jne .not_noexam
    mov dword [cg_noexam], 1       ; in:noexam : ปิดตัวสแกนจุดร้อน (examine)
    jmp .inos_any
.not_noexam:
    cmp eax, 13
    jne .not_exrep
    mov dword [cg_exam_rep], 1     ; in:examine : แสดงรายงานจุดร้อนทาง stderr
    jmp .inos_any
.not_exrep:
    cmp eax, 6
    jne .not_noopt
    mov dword [cg_noopt], 1        ; in:noopt : ปิดตัวเพิ่มประสิทธิภาพ (ไว้ดีบัก / เทียบผล)
    jmp .inos_any
.not_noopt:
    cmp eax, 7
    jne .not_mem
    mov dword [cg_use_mem], 1      ; in:mem : เปิด arena ในตัว (alloc / load / store) ไม่พึ่ง OS
    jmp .inos_any
.not_mem:
    mov dword [cg_use_os], 1       ; os / linux / windows / time : ใช้ OS
    cmp eax, 5
    jne .not_in_time
    mov dword [cg_use_time], 1
    jmp .inos_any
.not_in_time:
    cmp eax, 1
    jbe .inos_any
    mov [cg_os_only], eax
    jmp .inos_any
.in_cpu:
    mov dword [cg_use_cpu], 1      ; in:cpu : เปิดคำสั่งระดับ CPU (asm64x, cycles, cpuid, pause) ไม่ต้องพึ่ง OS
.inos_any:
    call advance_tok
    call advance_tok
    call advance_tok
    pop rax
    ret

.p_purge:
    ; purge            -> ลบทุกตัวแปรที่ถือค่า nldel
    ; purge a, b       -> ลบเฉพาะชื่อที่ระบุ (ต้องอยู่บรรทัดเดียวกับ purge)
    call cur_line
    mov r13d, eax
    call advance_tok
    mov ecx, N_PURGE
    mov edx, r13d
    call alloc_node
    mov r14, rax
    xor r15d, r15d
.pg_loop:
    mov ecx, T_IDENT
    call is_cur_type
    test eax, eax
    jz .pg_done
    call cur_line
    cmp eax, r13d
    jne .pg_done
    mov edx, eax
    mov ecx, N_IDENT
    call alloc_node
    push rax
    call cur_tok_ptr
    mov rcx, [rax+8]
    mov r8d, [rax+16]
    pop rax
    mov [rax+8], rcx
    mov [rax+16], r8
    test r15, r15
    jnz .pg_link
    mov [r14+24], rax
    jmp .pg_set
.pg_link:
    mov [r15+56], rax
.pg_set:
    mov r15, rax
    call advance_tok
    mov ecx, T_COMMA
    call is_cur_type
    test eax, eax
    jz .pg_done
    call advance_tok
    jmp .pg_loop
.pg_done:
    mov rax, r14
    ret

.p_vardecl:
    cmp dword [dbg_on], 0
    je .nodbg3
    lea rsi, [dbg3]
    call dbg_print
.nodbg3:
    xor r15d, r15d
.flag_loop:
    lea rsi, [kwtxt_scr]
    call is_cur_kw
    test eax, eax
    jz .fchk2
    or r15d, 4
    call advance_tok
    jmp .flag_loop
.fchk2:
    lea rsi, [kwtxt_pub]
    call is_cur_kw
    test eax, eax
    jz .fchk3
    or r15d, 8
    call advance_tok
    jmp .flag_loop
.fchk3:
    lea rsi, [kwtxt_con]
    call is_cur_kw
    test eax, eax
    jz .fchk4
    or r15d, 1
    call advance_tok
    jmp .flag_loop
.fchk4:
    lea rsi, [kwtxt_ghost]
    call is_cur_kw
    test eax, eax
    jz .flags_done
    or r15d, 2
    call advance_tok
    jmp .flag_loop
.flags_done:
    cmp dword [dbg_on], 0
    je .nodbg4
    lea rsi, [dbg4]
    call dbg_print
.nodbg4:
    mov ecx, T_IDENT
    call is_cur_type
    test eax, eax
    jz .err
    call cur_tok_ptr
    mov rbx, [rax+8]
    mov r12d, [rax+16]
    call cur_line
    mov r13d, eax
    call advance_tok
    mov qword [extra_head], 0
    mov qword [extra_tail], 0
.more_names:
    mov ecx, T_COMMA
    call is_cur_type
    test eax, eax
    jz .names_done
    call advance_tok
    mov ecx, T_IDENT
    call is_cur_type
    test eax, eax
    jz .err
    mov ecx, N_IDENT
    call cur_line
    mov edx, eax
    call alloc_node
    push rax
    call cur_tok_ptr
    mov rcx, [rax+8]
    mov r8d, [rax+16]
    pop rax
    mov [rax+8], rcx
    mov [rax+16], r8
    cmp qword [extra_head], 0
    jne .extra_link
    mov [extra_head], rax
    jmp .extra_set
.extra_link:
    mov rcx, [extra_tail]
    mov [rcx+56], rax
.extra_set:
    mov [extra_tail], rax
    call advance_tok
    jmp .more_names
.names_done:
    call match_type_kw
    mov [pending_type], eax

    cmp dword [dbg_on], 0
    je .nodbg5
    lea rsi, [dbg5]
    call dbg_print
.nodbg5:

    mov ecx, T_EQ
    call is_cur_type
    test eax, eax
    jnz .have_eq
    mov ecx, T_COLON
    call is_cur_type
    test eax, eax
    jz .noval
.have_eq:
    call advance_tok
    mov ecx, T_LBRACE                ; pub g = {a, b, c}  /  pub g: {a, b, c}  : กลุ่มตัวแปร g.a g.b g.c (เริ่มที่ 0)
    call is_cur_type
    test eax, eax
    jnz .group

    cmp dword [dbg_on], 0
    je .nodbg6
    lea rsi, [dbg6]
    call dbg_print
.nodbg6:
    call parse_expr
    cmp dword [dbg_on], 0
    je .nodbg7
    lea rsi, [dbg7]
    call dbg_print
.nodbg7:
    mov r14, rax

    cmp dword [dbg_on], 0
    je .nodbg8
    lea rsi, [dbg8]
    call dbg_print
.nodbg8:
    mov ecx, N_VARDECL
    mov edx, r13d
    call alloc_node
    mov [rax+8], rbx
    mov [rax+16], r12
    mov [rax+24], r14
    mov [rax+32], r15
    mov ecx, [pending_type]
    mov [rax+40], rcx
    mov rcx, [extra_head]
    mov [rax+48], rcx
    mov qword [extra_head], 0
    mov dword [pending_type], 0
    cmp dword [dbg_on], 0
    je .nodbg9
    push rax
    lea rsi, [dbg9]
    call dbg_print
    pop rax
.nodbg9:
    ret

.noval:                              ; pub i2   /   pub a, b   /   pub x int   : ไม่มีค่า = เริ่มที่ 0
    mov ecx, N_NUM
    mov edx, r13d
    call alloc_node
    lea rcx, [grp_zero]
    mov [rax+8], rcx
    mov qword [rax+16], 1
    mov r14, rax
    jmp .nodbg8
.group:
    cmp r12d, 24
    ja .grp_long
    call advance_tok
    mov qword [extra_head], 0
    mov qword [extra_tail], 0
    mov qword [grp_first_init], 0
    mov dword [grp_enum_next], 0
    mov ecx, T_RBRACE                ; pub g = {}  : กลุ่มว่าง (เพิ่มภายหลังได้  pub g.x = 1  / function g|f() / function g.f())
    call is_cur_type
    test eax, eax
    jz .grp_nonempty
    call advance_tok
    mov ecx, N_NUM
    mov edx, r13d
    call alloc_node
    lea rcx, [grp_zero]
    mov [rax+8], rcx
    mov qword [rax+16], 1
    mov dword [rax+32], 1            ; ธง: {} ว่าง (ถ้าชื่อนี้ถูกใช้เป็น name[i] จะกลายเป็น list)
    mov r14, rax
    jmp .nodbg8                      ; ประกาศชื่อกลุ่มเองเป็นตัวแปร = 0
.grp_nonempty:
    xor r14d, r14d                   ; r14 = ตัวแรกทำเสร็จแล้วหรือยัง
    push rbx
    push r12
.grp_next:
    lea rsi, [kwtxt_function]        ; Java style: pub / scr / con fields and  function  methods written inside the { }
    call is_cur_kw
    test eax, eax
    jnz .gk_func
    call grp_skip_kw
.grp_member:
    mov ecx, T_IDENT
    call is_cur_type
    test eax, eax
    jz .grp_err
    call cur_tok_ptr
    mov rsi, [rax+8]                 ; ชื่อสมาชิก
    mov edx, [rax+16]
    cmp edx, 24
    ja .grp_err
    mov r8, [rsp+8]                  ; ชื่อกลุ่ม
    mov r9d, [rsp]
    mov ecx, N_IDENT
    push rsi
    push rdx
    push r8
    push r9
    call cur_line
    mov edx, eax
    call alloc_node                  ; node ชื่อ
    push rax
    mov ecx, N_NUM
    call cur_line
    mov edx, eax
    call alloc_node                  ; node ที่สอง ใช้เป็นที่เก็บข้อความ "กลุ่ม.สมาชิก" (64 ไบต์)
    mov rdi, rax
    mov r10, rax
    pop rax
    pop r9
    pop r8
    pop rdx
    pop rsi
    mov rcx, r9
    push rsi
    mov rsi, r8
    rep movsb                        ; ชื่อกลุ่ม
    mov byte [rdi], '.'
    inc rdi
    pop rsi
    mov ecx, edx
    rep movsb                        ; ชื่อสมาชิก
    mov rcx, rdi
    sub rcx, r10
    mov [rax+8], r10
    mov [rax+16], rcx
    test r14d, r14d
    jnz .grp_extra
    mov r14d, 1
    mov rcx, [rax+8]
    mov [grp_first_ptr], rcx
    mov rcx, [rax+16]
    mov [grp_first_len], rcx
    mov dword [grp_is_first], 1
    jmp .grp_after
.grp_extra:
    mov dword [grp_is_first], 0
    mov qword [rax+24], 0
    cmp qword [extra_head], 0
    jne .grp_link
    mov [extra_head], rax
    jmp .grp_set
.grp_link:
    mov rcx, [extra_tail]
    mov [rcx+56], rax
.grp_set:
    mov [extra_tail], rax
.grp_after:
    push rax                         ; node ของสมาชิกนี้ (ไว้ใส่ค่าเริ่มต้น  ชื่อ = ค่า)
    call advance_tok
    mov ecx, T_EQ
    call is_cur_type
    test eax, eax
    jz .grp_noinit
    call advance_tok
    mov ecx, T_LBRACE                ; member = {}  -> an empty list slot (when the member is used as name[i])
    call is_cur_type
    test eax, eax
    jz .gm_expr
    mov eax, [tok_index]
    inc eax
    imul eax, TOKEN_SIZE
    lea rdx, [tokens_buf]
    cmp dword [rdx+rax], T_RBRACE
    jne .gm_expr
    call advance_tok
    call advance_tok
    mov ecx, N_NUM
    call cur_line
    mov edx, eax
    call alloc_node
    lea rcx, [grp_zero]
    mov [rax+8], rcx
    mov qword [rax+16], 1
    mov dword [rax+32], 1
    jmp .gm_have
.gm_expr:
    call parse_expr
.gm_have:
    pop rcx
    test r15d, 1                     ; pub con Color = {red, green = 5, blue}: names without a value count up (an enum)
    jz .gm_nt
    push rax
    push rcx
    mov rdi, rax
    call enum_track
    pop rcx
    test eax, eax
    jz .gm_pr
    push rcx
    mov rdi, rcx
    call enum_rec
    pop rcx
.gm_pr:
    pop rax
.gm_nt:
    cmp dword [grp_is_first], 0
    je .grp_xinit
    mov [grp_first_init], rax
    jmp .grp_sep
.grp_xinit:
    mov [rcx+24], rax
    jmp .grp_sep
.grp_noinit:
    pop rcx
    test r15d, 1
    jz .grp_sep
    push rcx
    call enum_node
    pop rcx
    push rax
    push rcx
    mov rdi, rcx
    call enum_rec
    pop rcx
    pop rax
    cmp dword [grp_is_first], 0
    je .ge_x
    mov [grp_first_init], rax
    jmp .grp_sep
.ge_x:
    mov [rcx+24], rax
.grp_sep:
    mov ecx, T_COMMA
    call is_cur_type
    test eax, eax
    jz .grp_nl
    call advance_tok
    mov ecx, T_RBRACE                ; จุลภาคท้ายสุดได้
    call is_cur_type
    test eax, eax
    jnz .grp_end
    jmp .grp_next
.grp_nl:                             ; ขึ้นบรรทัดใหม่ + ชื่อต่อไป = สมาชิกถัดไป (เหมือนตาราง Lua)
    call grp_at_kw
    test eax, eax
    jnz .grp_nl_kw
    mov ecx, T_IDENT
    call is_cur_type
    test eax, eax
    jz .grp_end
    call cur_line
    mov r10d, eax
    mov eax, [tok_index]
    dec eax
    imul eax, eax, TOKEN_SIZE
    lea rcx, [tokens_buf]
    add rcx, rax
    cmp [rcx+4], r10d
    jb .grp_next
.grp_nl_kw:                          ; a pub / scr / con / function on a new line starts the next entry
    call cur_line
    mov r10d, eax
    mov eax, [tok_index]
    dec eax
    imul eax, eax, TOKEN_SIZE
    lea rcx, [tokens_buf]
    add rcx, rax
    cmp [rcx+4], r10d
    jb .grp_next
.grp_end:
    mov ecx, T_RBRACE
    call is_cur_type
    test eax, eax
    jz .grp_err
    call advance_tok
    pop r12
    pop rbx
    test r14d, r14d                  ; no data member (only methods): the group name itself is the variable (= 0)
    jz .grp_nomember
    mov rbx, [grp_first_ptr]
    mov r12, [grp_first_len]
.grp_nomember:
    mov ecx, N_NUM
    mov edx, r13d
    call alloc_node
    lea rcx, [grp_zero]
    mov [rax+8], rcx
    mov qword [rax+16], 1
    mov r14, rax
    mov rax, [grp_first_init]
    test rax, rax
    jz .grp_z
    mov r14, rax
.grp_z:
    jmp .nodbg8
.gk_func:                            ; function name(params) { ... } inside a group = the method  group|name  (self works)
    mov eax, [tok_index]
    inc eax
    imul eax, TOKEN_SIZE
    lea rdx, [tokens_buf]
    add rdx, rax
    cmp dword [rdx], T_IDENT
    jne .grp_err
    mov ecx, [rdx+16]
    cmp ecx, 38
    ja .grp_err
    push rdx
    push rcx
    mov ecx, N_NUM
    call cur_line
    mov edx, eax
    call alloc_node                  ; throw-away node = 64 bytes of text storage for  group|name
    mov rdi, rax
    mov r10, rax
    pop rcx
    pop rdx
    mov rsi, [rsp+8]                 ; group name
    mov r8d, [rsp]
    push rcx
    push rdx
    mov ecx, r8d
    rep movsb
    mov byte [rdi], '|'
    inc rdi
    pop rdx
    pop rcx
    mov rsi, [rdx+8]
    rep movsb
    mov rcx, rdi
    sub rcx, r10
    mov [rdx+8], r10
    mov [rdx+16], rcx
    mov rax, [extra_head]            ; the method body is parsed like any statement: keep this group's state safe
    push rax
    mov rax, [extra_tail]
    push rax
    mov rax, [grp_first_ptr]
    push rax
    mov rax, [grp_first_len]
    push rax
    mov rax, [grp_first_init]
    push rax
    mov eax, [grp_is_first]
    push rax
    mov eax, [grp_enum_next]
    push rax
    mov eax, [pending_type]
    push rax
    mov rax, [grp_pend_head]
    push rax
    mov rax, [grp_pend_tail]
    push rax
    mov qword [grp_pend_head], 0
    mov qword [grp_pend_tail], 0
    call parse_statement
    mov rcx, rax
    pop rax
    mov [grp_pend_tail], rax
    pop rax
    mov [grp_pend_head], rax
    pop rax
    mov [pending_type], eax
    pop rax
    mov [grp_enum_next], eax
    pop rax
    mov [grp_is_first], eax
    pop rax
    mov [grp_first_init], rax
    pop rax
    mov [grp_first_len], rax
    pop rax
    mov [grp_first_ptr], rax
    pop rax
    mov [extra_tail], rax
    pop rax
    mov [extra_head], rax
    cmp qword [grp_pend_head], 0
    jne .gk_app
    mov [grp_pend_head], rcx
    mov [grp_pend_tail], rcx
    jmp .gk_after
.gk_app:
    mov rax, [grp_pend_tail]
    mov [rax+56], rcx
    mov [grp_pend_tail], rcx
.gk_after:
    mov ecx, T_COMMA
    call is_cur_type
    test eax, eax
    jz .gk_nc
    call advance_tok
.gk_nc:
    mov ecx, T_RBRACE
    call is_cur_type
    test eax, eax
    jnz .grp_end
    call grp_at_kw
    test eax, eax
    jnz .grp_next
    mov ecx, T_IDENT
    call is_cur_type
    test eax, eax
    jnz .grp_next
    jmp .grp_end
.grp_long:
.grp_err:
    call parse_error

.p_asmblock:
    mov edx, 0
    lea rsi, [kwtxt_asm64x]
    call is_cur_kw
    test eax, eax
    jz .is86
    mov edx, 0
    jmp .variant_set
.is86:
    mov edx, 1
.variant_set:
    push rdx
    call cur_line
    mov r15d, eax
    call advance_tok
    mov ecx, T_COLON
    call is_cur_type
    test eax, eax
    jz .err
    call advance_tok
    mov ecx, T_LBRACE
    call is_cur_type
    test eax, eax
    jz .err
    call advance_tok
    call cur_tok_ptr
    mov rbx, [rax+8]
    mov r12, 1
.asm_loop:
    mov ecx, T_LBRACE
    call is_cur_type
    test eax, eax
    jz .asm_chkrb
    inc r12d
    jmp .asm_adv
.asm_chkrb:
    mov ecx, T_RBRACE
    call is_cur_type
    test eax, eax
    jz .asm_adv
    dec r12d
    test r12d, r12d
    jz .asm_end
.asm_adv:
    call advance_tok
    jmp .asm_loop
.asm_end:
    call cur_tok_ptr
    mov r13, [rax+8]
    call advance_tok

    mov r14d, r13d
    sub r14d, ebx
    pop rdx
    push rdx
    mov ecx, N_ASMBLOCK
    call alloc_node
    mov [rax+4], r15d
    mov [rax+8], rbx
    mov [rax+16], r14
    pop rdx
    mov [rax+24], rdx
    ret

.ident_stmt:
    call cur_tok_ptr
    mov rbx, [rax+8]
    mov r12d, [rax+16]
    call cur_line
    mov r13d, eax

    lea rdx, [kwtxt_goto]         ; goto ชื่อ
    mov rsi, rbx
    mov ecx, r12d
    call str_eq_slice
    test eax, eax
    jz .not_goto
    mov eax, [tok_index]
    inc eax
    imul eax, TOKEN_SIZE
    lea rdx, [tokens_buf]
    cmp dword [rdx+rax], T_IDENT
    jne .not_goto
    mov r14, [rdx+rax+8]
    mov r15d, [rdx+rax+16]
    call advance_tok
    call advance_tok
    mov ecx, N_GOTO
    mov edx, r13d
    call alloc_node
    mov [rax+8], r14
    mov [rax+16], r15
    ret
.not_goto:
    lea rdx, [kwtxt_label]        ; label ชื่อ:
    mov rsi, rbx
    mov ecx, r12d
    call str_eq_slice
    test eax, eax
    jz .not_label
    mov eax, [tok_index]
    inc eax
    imul eax, TOKEN_SIZE
    lea rdx, [tokens_buf]
    cmp dword [rdx+rax], T_IDENT
    jne .not_label
    cmp dword [rdx+rax+TOKEN_SIZE], T_COLON
    jne .not_label
    mov r14, [rdx+rax+8]
    mov r15d, [rdx+rax+16]
    call advance_tok
    call advance_tok
    call advance_tok
    mov ecx, N_LABEL
    mov edx, r13d
    call alloc_node
    mov [rax+8], r14
    mov [rax+16], r15
    ret
.not_label:

    mov rsi, rbx
    mov ecx, r12d
    call is_plain_mnemonic
    test eax, eax
    jnz .do_mnemonic

    ; ดู token ถัดไป: ( [ . -> เป็น expression statement (เช่น print(x))
    mov eax, [tok_index]
    inc eax
    imul eax, TOKEN_SIZE
    lea rdx, [tokens_buf]
    mov eax, [rdx+rax]
    cmp eax, T_LPAREN
    je .expr_stmt
    cmp eax, T_LBRACKET
    je .expr_stmt
    cmp eax, T_DOT
    je .expr_stmt
    cmp eax, T_COLON                        ; name:[i] = v
    jne .no_cb
    mov eax, [tok_index]
    add eax, 2
    imul eax, TOKEN_SIZE
    lea rdx, [tokens_buf]
    cmp dword [rdx+rax], T_LBRACKET
    je .expr_stmt
.no_cb:

    call advance_tok
    mov ecx, T_PLUSPLUS
    call is_cur_type
    test eax, eax
    jnz .do_incdec_pp
    mov ecx, T_MINUSMINUS
    call is_cur_type
    test eax, eax
    jnz .do_incdec_mm

    mov ecx, T_EQ
    call is_cur_type
    test eax, eax
    jnz .impl_assign
    mov ecx, T_COLON
    call is_cur_type
    test eax, eax
    jz .err
.impl_assign:
    call advance_tok
    mov ecx, T_LBRACE
    call is_cur_type
    test eax, eax
    jz .ia_expr
    lea rax, [hint_group_decl]
    mov [parse_hint], rax
    jmp .err
.ia_expr:
    call parse_expr
    mov r14, rax
    mov ecx, N_VARDECL
    mov edx, r13d
    call alloc_node
    mov [rax+8], rbx
    mov [rax+16], r12
    mov [rax+24], r14
    ret

.do_incdec_pp:
    call advance_tok
    mov ecx, N_INCDEC
    mov edx, r13d
    call alloc_node
    mov [rax+8], rbx
    mov [rax+16], r12
    mov qword [rax+24], 1
    ret
.do_incdec_mm:
    call advance_tok
    mov ecx, N_INCDEC
    mov edx, r13d
    call alloc_node
    mov [rax+8], rbx
    mov [rax+16], r12
    mov qword [rax+24], 2
    ret

.do_mnemonic:
    call advance_tok
    mov ecx, N_MNEMONIC
    mov edx, r13d
    call alloc_node
    mov r14, rax
    mov [r14+8], rbx
    mov [r14+16], r12

    mov r15, 0
.mn_loop:
    call parse_expr
    test r15, r15
    jnz .mn_link
    mov [r14+24], rax
    jmp .mn_next
.mn_link:
    mov [r15+56], rax
.mn_next:
    mov r15, rax
    mov ecx, T_COMMA
    call is_cur_type
    test eax, eax
    jz .mn_done
    call advance_tok
    jmp .mn_loop
.mn_done:
    mov rax, r14
    ret

.err:
    call parse_error

is_plain_mnemonic:
    push rbx
    push r12
    push r13
    mov r12, rsi
    mov r13d, ecx
    lea rbx, [mnemonic_table]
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
    pop r13
    pop r12
    pop rbx
    ret

parse_program:
    cmp dword [dbg_on], 0
    je .nodbg1
    lea rsi, [dbg1]
    call dbg_print
.nodbg1:
    mov rbx, 0
    mov r12, 0
.loop:
    mov ecx, T_EOF
    call is_cur_type
    test eax, eax
    jnz .done
    call parse_statement
    test rbx, rbx
    jnz .link
    mov rbx, rax
    jmp .next
.link:
    mov [r12+56], rax
.next:
    mov r12, rax
.tw:
    cmp qword [r12+56], 0
    je .tw_done
    mov r12, [r12+56]
    jmp .tw
.tw_done:
    jmp .loop
.done:
    mov rax, rbx
    ret



; match_type_kw: ถ้า token ปัจจุบันเป็นคีย์เวิร์ดชนิดข้อมูล -> advance แล้วคืน eax = รหัสชนิด (1..11), ไม่ใช่ -> 0
match_type_kw:
    push rbx
    push r12
    xor r12d, r12d
    lea rbx, [type_kw_table]
.mt_loop:
    mov rsi, [rbx]
    test rsi, rsi
    jz .mt_none
    inc r12d
    call is_cur_kw
    test eax, eax
    jnz .mt_hit
    add rbx, 8
    jmp .mt_loop
.mt_hit:
    call advance_tok
    mov eax, r12d
    pop r12
    pop rbx
    ret
.mt_none:
    xor eax, eax
    pop r12
    pop rbx
    ret


; enum_node -> rax = N_NUM with the next enum number (0, 1, 2 ...) ; enum_track(rdi = init node) keeps the counter in step with explicit values
enum_node:
    mov eax, [grp_enum_next]
    inc dword [grp_enum_next]
enum_mk:                          ; eax = value -> rax = N_NUM node
    push rbx
    push rax
    mov ecx, N_NUM
    call cur_line
    mov edx, eax
    call alloc_node
    mov rbx, rax
    lea rdi, [rax+24]
    pop rax
    xor ecx, ecx
    mov r8d, 10
.d:
    xor edx, edx
    div r8d
    add dl, '0'
    push rdx
    inc ecx
    test eax, eax
    jnz .d
    mov [rbx+16], rcx
.w:
    pop rdx
    mov [rdi], dl
    inc rdi
    dec ecx
    jnz .w
    lea rcx, [rbx+24]
    mov [rbx+8], rcx
    mov rax, rbx
    pop rbx
    ret

enum_track:
    cmp dword [rdi], N_NUM
    jne .inc
    mov rsi, [rdi+8]
    mov ecx, [rdi+16]
    test ecx, ecx
    jz .inc
    cmp ecx, 9
    ja .inc
    xor eax, eax
.l:
    movzx edx, byte [rsi]
    sub edx, '0'
    cmp edx, 9
    ja .inc
    imul eax, eax, 10
    add eax, edx
    inc rsi
    dec ecx
    jnz .l
    inc eax
    mov [grp_enum_next], eax
    ret
.inc:
    inc dword [grp_enum_next]
    xor eax, eax
    ret

; enum_rec(rdi = member node "Group.name") : remember the name and its number (value = counter - 1)
enum_rec:
    mov ecx, [en_n]
    cmp ecx, 128
    jae .r
    imul eax, ecx, 24
    lea rdx, [en_tab]
    add rdx, rax
    mov rax, [rdi+8]
    mov [rdx], rax
    mov rax, [rdi+16]
    mov [rdx+8], rax
    mov eax, [grp_enum_next]
    dec eax
    mov [rdx+16], rax
    inc dword [en_n]
.r:
    ret

; enum_find(rsi = text, ecx = length) -> eax = 0 not an enum name, 1 found (r8d = value), 2 more than one group has this name
;   matches  Group.name  exactly, or just  name  (when only one group has it)
enum_find:
    push rbx
    xor ebx, ebx                  ; matches
    xor r8d, r8d
    xor r9d, r9d                  ; index
.l:
    cmp r9d, [en_n]
    jae .end
    imul eax, r9d, 24
    lea rdx, [en_tab]
    add rdx, rax
    mov r10, [rdx]
    mov r11, [rdx+8]
    cmp r11, rcx
    jne .bare
    xor eax, eax
.ex:
    cmp rax, r11
    jae .exact
    mov dil, [r10+rax]
    cmp dil, [rsi+rax]
    jne .bare
    inc rax
    jmp .ex
.exact:
    mov r8d, [rdx+16]
    mov eax, 1
    pop rbx
    ret
.bare:
    mov rax, r11                  ; suffix after the last '.'
.sf:
    test rax, rax
    jz .nx
    cmp byte [r10+rax-1], '.'
    je .sfound
    dec rax
    jmp .sf
.sfound:
    mov rdi, r11
    sub rdi, rax                  ; suffix length
    cmp rdi, rcx
    jne .nx
    xor eax, eax
    push rdx
    mov rdx, rcx
    mov rax, r11
    sub rax, rdx
    pop rdx
    xor edi, edi
.sc:
    cmp rdi, rcx
    jae .smatch
    lea rax, [r10+r11]
    sub rax, rcx
    mov al, [rax+rdi]
    cmp al, [rsi+rdi]
    jne .nx
    inc rdi
    jmp .sc
.smatch:
    inc ebx
    mov r8d, [rdx+16]
.nx:
    inc r9d
    jmp .l
.end:
    mov eax, ebx
    cmp eax, 2
    jbe .out
    mov eax, 2
.out:
    pop rbx
    ret

; grp_at_kw -> eax = 1 if the current token is pub / scr / con / function (inside a group { })
grp_at_kw:
    lea rsi, [kwtxt_pub]
    call is_cur_kw
    test eax, eax
    jnz .y
    lea rsi, [kwtxt_scr]
    call is_cur_kw
    test eax, eax
    jnz .y
    lea rsi, [kwtxt_con]
    call is_cur_kw
    test eax, eax
    jnz .y
    lea rsi, [kwtxt_function]
    call is_cur_kw
    ret
.y:
    mov eax, 1
    ret

; grp_skip_kw : step over one pub / scr / con in front of a member name
grp_skip_kw:
    lea rsi, [kwtxt_pub]
    call is_cur_kw
    test eax, eax
    jnz .s
    lea rsi, [kwtxt_scr]
    call is_cur_kw
    test eax, eax
    jnz .s
    lea rsi, [kwtxt_con]
    call is_cur_kw
    test eax, eax
    jz .r
.s:
    call advance_tok
.r:
    ret


; knob_unroll(rdx = name, ecx = length) -> eax = 1 when the name is  unrollN  or  u<line>x<factor>  (sets cg_unroll / cg_uloops)
knob_unroll:
    cmp ecx, 7
    jb .loop
    cmp dword [rdx], 'unro'
    jne .loop
    cmp word [rdx+4], 'll'
    jne .loop
    lea rsi, [rdx+6]
    lea r9d, [rcx-6]
    call .num
    test eax, eax
    jle .no
    mov [cg_unroll], eax
    mov eax, 1
    ret
.loop:
    cmp byte [rdx], 'u'
    jne .no
    lea rsi, [rdx+1]
    lea r9d, [rcx-1]
    call .num                       ; digits up to 'x'
    test eax, eax
    jle .no
    cmp r10, rsi
    jne .go1
    jmp .no
.go1:
    mov r11d, eax                   ; line
    cmp byte [rsi], 'x'
    jne .no
    inc rsi
    dec r9d
    jle .no
    call .num
    test eax, eax
    jle .no
    test r9d, r9d
    jnz .no                         ; something left over
    mov ecx, [cg_unl]
    cmp ecx, 32
    jae .no
    lea rdx, [cg_uloops]
    mov [rdx+rcx*8], r11d
    mov [rdx+rcx*8+4], eax
    inc dword [cg_unl]
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret
.num:                               ; rsi = text, r9d = chars left -> eax = decimal number (0 if none) ; rsi / r9d advance ; r10 = start
    xor eax, eax
    mov r10, rsi
.nl:
    test r9d, r9d
    jz .nd
    movzx r8d, byte [rsi]
    sub r8d, '0'
    cmp r8d, 9
    ja .nd
    imul eax, eax, 10
    add eax, r8d
    inc rsi
    dec r9d
    cmp eax, 100000000
    jb .nl
.nd:
    ret
