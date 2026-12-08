; debug_dump - CODE ----
dump_ast:
    mov rdi, [ast_root]
    xor esi, esi
    call dump_stmt_list
    ret

dump_stmt_list:
    core_stack_check
    push rbx
    push r12
    mov rbx, rdi
    mov r12d, esi
.loop:
    test rbx, rbx
    jz .done
    mov rdi, rbx
    mov esi, r12d
    call dump_node
    mov rbx, [rbx+56]
    jmp .loop
.done:
    pop r12
    pop rbx
    ret

print_indent:
    push rbx
    push r12
    mov r12d, esi              ; เก็บ depth ไว้ใน r12d (print_str ทับ rsi)
    xor ebx, ebx
.loop:
    cmp ebx, r12d
    jae .done
    lea rsi, [dbg_indent_unit]
    call print_str
    inc ebx
    jmp .loop
.done:
    pop r12
    pop rbx
    ret

dump_node:
    core_stack_check
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12d, esi
    test rbx, rbx
    jnz .go
    pop r13
    pop r12
    pop rbx
    ret
.go:
    mov esi, r12d
    call print_indent
    mov eax, [rbx]

    cmp eax, N_NUM
    jne .c1
    lea rsi, [d_NUM]
    call print_str
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_slice
    call print_nl
    jmp .done
.c1:
    cmp eax, N_STR
    jne .c1m
    lea rsi, [d_STR]
    call print_str
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_slice
    call print_nl
    jmp .done
.c1m:
    cmp eax, N_CMDLIT
    jne .c1n
    lea rsi, [d_CMDLIT]
    call print_str
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_slice
    call print_nl
    jmp .done
.c1n:
    cmp eax, N_EMPTY
    jne .c1p
    lea rsi, [d_EMPTY]
    call print_str
    call print_nl
    jmp .done
.c1p:
    cmp eax, N_PROTECT
    jne .c1o
    lea rsi, [d_PROTECT]
    call print_str
    call print_nl
    mov rdi, [rbx+48]
    mov esi, r12d
    inc esi
    call dump_stmt_list
    jmp .done
.c1o:
    cmp eax, N_MCODE
    jne .c2
    lea rsi, [d_MCODE]
    call print_str
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_slice
    call print_nl
    jmp .done
.c2:
    cmp eax, N_IDENT
    jne .c3
    lea rsi, [d_IDENT]
    call print_str
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_slice
    call print_nl
    jmp .done
.c3:
    cmp eax, N_BINOP
    jne .c4
    lea rsi, [d_BINOP]
    call print_str
    call print_nl
    mov rdi, [rbx+16]
    mov esi, r12d
    inc esi
    call dump_node
    mov rdi, [rbx+24]
    mov esi, r12d
    inc esi
    call dump_node
    jmp .done
.c4:
    cmp eax, N_UNARY
    jne .c5
    lea rsi, [d_UNARY]
    call print_str
    call print_nl
    mov rdi, [rbx+16]
    mov esi, r12d
    inc esi
    call dump_node
    jmp .done
.c5:
    cmp eax, N_MEMREF
    jne .c6
    lea rsi, [d_MEMREF]
    call print_str
    call print_nl
    mov rdi, [rbx+8]
    mov esi, r12d
    inc esi
    call dump_node
    jmp .done
.c6:
    cmp eax, N_INDEX
    jne .c7
    lea rsi, [d_INDEX]
    call print_str
    call print_nl
    mov rdi, [rbx+8]
    mov esi, r12d
    inc esi
    call dump_node
    mov rdi, [rbx+16]
    mov esi, r12d
    inc esi
    call dump_node
    jmp .done
.c7:
    cmp eax, N_CALL
    jne .c8
    lea rsi, [d_CALL]
    call print_str
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_slice
    call print_nl
    mov r13, [rbx+24]
.call_args:
    test r13, r13
    jz .done
    mov rdi, r13
    mov esi, r12d
    inc esi
    call dump_node
    mov r13, [r13+56]
    jmp .call_args
.c8:
    cmp eax, N_VARDECL
    jne .c9
    lea rsi, [d_VARDECL]
    call print_str
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_slice
    mov rax, [rbx+40]
    test rax, rax
    jz .vd_notype
    lea rsi, [d_colon_type]
    call print_str
    mov rax, [rbx+40]
    lea rcx, [type_kw_table]
    mov rsi, [rcx+rax*8-8]
    call print_str
.vd_notype:
    call print_nl
    mov r13, [rbx+48]
.vd_extra:
    test r13, r13
    jz .vd_extra_done
    mov esi, r12d
    inc esi
    call print_indent
    lea rsi, [d_ALSO]
    call print_str
    mov rsi, [r13+8]
    mov edx, [r13+16]
    call print_slice
    call print_nl
    mov r13, [r13+56]
    jmp .vd_extra
.vd_extra_done:
    mov rdi, [rbx+24]
    mov esi, r12d
    inc esi
    call dump_node
    jmp .done
.c9:
    cmp eax, N_INCDEC
    jne .c10
    lea rsi, [d_INCDEC]
    call print_str
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_slice
    call print_nl
    jmp .done
.c10:
    cmp eax, N_IF
    jne .c11
    lea rsi, [d_IF]
    call print_str
    call print_nl
    mov rdi, [rbx+8]
    mov esi, r12d
    inc esi
    call dump_node
    mov rdi, [rbx+48]
    mov esi, r12d
    inc esi
    call dump_stmt_list
    mov r13, [rbx+32]
.if_elifs:
    test r13, r13
    jz .if_else
    mov rdi, r13
    mov esi, r12d
    inc esi
    call dump_node
    mov r13, [r13+56]
    jmp .if_elifs
.if_else:
    mov r13, [rbx+40]
    test r13, r13
    jz .done
    mov rdi, r13
    mov esi, r12d
    inc esi
    call dump_stmt_list
    jmp .done
.c11:
    cmp eax, N_ELIF
    jne .c12
    lea rsi, [d_ELIF]
    call print_str
    call print_nl
    mov rdi, [rbx+8]
    mov esi, r12d
    inc esi
    call dump_node
    mov rdi, [rbx+48]
    mov esi, r12d
    inc esi
    call dump_stmt_list
    jmp .done
.c12:
    cmp eax, N_WHILE
    jne .c13
    lea rsi, [d_WHILE]
    call print_str
    call print_nl
    mov rdi, [rbx+8]
    mov esi, r12d
    inc esi
    call dump_node
    mov rdi, [rbx+48]
    mov esi, r12d
    inc esi
    call dump_stmt_list
    jmp .done
.c13:
    cmp eax, N_FOR
    jne .c14
    lea rsi, [d_FOR]
    call print_str
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_slice
    call print_nl
    mov rdi, [rbx+24]
    mov esi, r12d
    inc esi
    call dump_node
    mov rdi, [rbx+32]
    mov esi, r12d
    inc esi
    call dump_node
    mov rdi, [rbx+48]
    mov esi, r12d
    inc esi
    call dump_stmt_list
    jmp .done
.c14:
    cmp eax, N_FUNCDECL
    jne .c15
    lea rsi, [d_FUNCDECL]
    call print_str
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_slice
    call print_nl
    mov r13, [rbx+24]
.func_params:
    test r13, r13
    jz .func_body
    mov rdi, r13
    mov esi, r12d
    inc esi
    call dump_node
    mov r13, [r13+56]
    jmp .func_params
.func_body:
    mov rdi, [rbx+48]
    mov esi, r12d
    inc esi
    call dump_stmt_list
    jmp .done
.c15:
    cmp eax, N_PARAM
    jne .c16
    lea rsi, [d_PARAM]
    call print_str
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_slice
    call print_nl
    jmp .done
.c16:
    cmp eax, N_RETURN
    jne .c17
    lea rsi, [d_RETURN]
    call print_str
    call print_nl
    mov rdi, [rbx+8]
    test rdi, rdi
    jz .done
    mov esi, r12d
    inc esi
    call dump_node
    jmp .done
.c17:
    cmp eax, N_BREAK
    jne .c18
    lea rsi, [d_BREAK]
    call print_str
    call print_nl
    jmp .done
.c18:
    cmp eax, N_CONTINUE
    jne .c19
    lea rsi, [d_CONTINUE]
    call print_str
    call print_nl
    jmp .done
.c19:
    cmp eax, N_MNEMONIC
    jne .c20
    lea rsi, [d_MNEMONIC]
    call print_str
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_slice
    call print_nl
    mov r13, [rbx+24]
.mn_operands:
    test r13, r13
    jz .done
    mov rdi, r13
    mov esi, r12d
    inc esi
    call dump_node
    mov r13, [r13+56]
    jmp .mn_operands
.c20:
    cmp eax, N_ASMBLOCK
    jne .c21
    lea rsi, [d_ASMBLOCK]
    call print_str
    mov rsi, [rbx+8]
    mov edx, [rbx+16]
    call print_slice
    call print_nl
    jmp .done
.c21:
    cmp eax, N_EXPRSTMT
    jne .c22
    lea rsi, [d_EXPRSTMT]
    call print_str
    call print_nl
    mov rdi, [rbx+8]
    mov esi, r12d
    inc esi
    call dump_node
    jmp .done
.c22:
    lea rsi, [d_UNKNOWN]
    call print_str
    call print_nl
.done:
    pop r13
    pop r12
    pop rbx
    ret

print_nl:
    lea rsi, [str_nl]
    call print_str
    ret

mnemonic_table:
    dq mtxt_mov, mtxt_add, mtxt_sub, mtxt_cmp, mtxt_test
    dq mtxt_and, mtxt_or, mtxt_xor, mtxt_shl, mtxt_shr
    dq mtxt_lea, mtxt_inc, mtxt_dec, mtxt_push, mtxt_pop
    dq mtxt_jmp, mtxt_je, mtxt_jne, mtxt_jz, mtxt_jnz
    dq mtxt_call, mtxt_ret
    dq 0

mtxt_mov db 'mov',0
mtxt_add db 'add',0
mtxt_sub db 'sub',0
mtxt_cmp db 'cmp',0
mtxt_test db 'test',0
mtxt_and db 'and',0
mtxt_or db 'or',0
mtxt_xor db 'xor',0
mtxt_shl db 'shl',0
mtxt_shr db 'shr',0
mtxt_lea db 'lea',0
mtxt_inc db 'inc',0
mtxt_dec db 'dec',0
mtxt_push db 'push',0
mtxt_pop db 'pop',0
mtxt_jmp db 'jmp',0
mtxt_je db 'je',0
mtxt_jne db 'jne',0
mtxt_jz db 'jz',0
mtxt_jnz db 'jnz',0
mtxt_call db 'call',0
mtxt_ret db 'ret',0

