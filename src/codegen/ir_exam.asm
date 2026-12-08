; ============================================================================
;  ir_exam : "examine" pass - runs on the finished IR text, after ir_peep.
;  1. scans the IR for loops (a backward  ir_jmp Lk ) and works out how deep each one sits and how many IR lines it holds
;     (weight = lines * 10^(depth-1) : a rough "how often does the CPU run this").
;  2. makes the hot loops cheaper : loop inversion.  The test of a loop that sits at the top
;         Lh:  <test>  jump-to-exit-if-false ; body ; ir_jmp Lh ; Lexit:
;     is copied to the bottom with the opposite jump, so every round costs one branch instead of two:
;         Lh:  <test>  jump-to-exit-if-false ; Lhb: body ; <test> jump-to-Lhb-if-true ; Lexit:
;  in:noexam switches it off (in:noopt switches off everything).  in:examine prints the report to the error stream.
;  The result is still plain IR : every backend gets it.  If the output buffer is too small the pass changes nothing.
; ============================================================================
EX_MAXL  = 8192
EX_MAXR  = 128
EX_MAXLP = 256

ir_exam:
    cmp dword [cg_noopt], 0
    jne .r
    cmp dword [cg_noexam], 0
    jne .r
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp
    call ex_run
    pop rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
.r:
    ret

; ex_num(rsi = digits) -> rax = value, rdx = end, ecx = digit count (0 = none / too long)
ex_num:
    xor eax, eax
    xor ecx, ecx
.d:
    movzx edx, byte [rsi]
    sub edx, '0'
    cmp edx, 9
    ja .e
    cmp ecx, 7
    jae .bad
    imul rax, rax, 10
    add rax, rdx
    inc ecx
    inc rsi
    jmp .d
.e:
    mov rdx, rsi
    ret
.bad:
    xor ecx, ecx
    mov rdx, rsi
    ret

; ex_put(rsi = text, rdx = length) : append to the scratch output (r14), sets ex_fail when it would not fit (limit r15)
ex_put:
    lea rax, [r14+rdx+64]
    cmp rax, r15
    ja .fail
    mov rdi, r14
    mov rcx, rdx
    rep movsb
    mov r14, rdi
    ret
.fail:
    mov dword [ex_fail], 1
    ret

; ex_putz(rsi = zero-terminated text)
ex_putz:
    mov rdx, rsi
.l:
    cmp byte [rdx], 0
    je .e
    inc rdx
    jmp .l
.e:
    sub rdx, rsi
    jmp ex_put

; ex_lab(rax = n) -> rsi = "L<n>b" (in ex_nb), rdx = its length
ex_lab:
    lea rdi, [ex_nb+30]
    mov ecx, 10
    mov byte [rdi-1], 'b'
    dec rdi
.cv:
    xor edx, edx
    div rcx
    add dl, '0'
    dec rdi
    mov [rdi], dl
    test rax, rax
    jnz .cv
    dec rdi
    mov byte [rdi], 'L'
    lea rdx, [ex_nb+30]
    sub rdx, rdi
    mov rsi, rdi
    ret

; ex_enum(rax = number) : append the number to the error stream (report)
ex_enum:
    lea rdi, [ex_nb+30]
    mov ecx, 10
.cv:
    xor edx, edx
    div rcx
    add dl, '0'
    dec rdi
    mov [rdi], dl
    test rax, rax
    jnz .cv
    lea rdx, [ex_nb+30]
    sub rdx, rdi
    mov rsi, rdi
    mov edi, 2
    jmp core_write

; ex_ez(rsi = zero-terminated text) : append to the error stream
ex_ez:
    jmp core_err_z

; ex_note(rdi = label number n, r12 = the backward ir_jmp line) : a loop was found
ex_note:
    mov r8, rdi
    mov eax, [ex_nlp]
    cmp eax, EX_MAXLP
    jae .norec
    lea rsi, [ex_pos]
    mov rcx, [rsi+r8*8]
    lea rdx, [ex_lh]
    mov [rdx+rax*8], rcx
    lea rdx, [ex_lt]
    mov [rdx+rax*8], r12
    lea rdx, [ex_ln]
    mov [rdx+rax*8], r8
    inc dword [ex_nlp]
.norec:
    lea rsi, [ex_rec]
    movzx eax, word [rsi+r8*2]
    test eax, eax
    jnz .ret                          ; this head was looked at already
    lea rsi, [ex_pos]
    mov rsi, [rsi+r8*8]
    call pp_eol
    lea r9, [rax+1]                   ; r9 = first line after the head label
    mov [ex_hb0], r9
    xor r10d, r10d                    ; number of pure lines so far
.hl:
    cmp r9, r13
    jae .bad
    cmp r10d, 4
    jae .bad
    lea r11, [ex_cptab]
.cp:
    mov rdx, [r11]
    test rdx, rdx
    jz .pure
    mov rsi, r9
    call pp_pfx
    test rax, rax
    jnz .iscond
    add r11, 8
    jmp .cp
.iscond:                              ; rax -> the two letters of the condition
    mov r11, rax
    movzx edx, word [r11]
    cmp byte [r11+2], ' '
    jne .bad
    cmp dx, 'eq'
    je .o_ne
    cmp dx, 'ne'
    je .o_eq
    cmp dx, 'lt'
    je .o_ge
    cmp dx, 'ge'
    je .o_lt
    cmp dx, 'gt'
    je .o_le
    cmp dx, 'le'
    je .o_gt
    jmp .bad
.o_ne:
    mov edx, 'ne'
    jmp .have
.o_eq:
    mov edx, 'eq'
    jmp .have
.o_ge:
    mov edx, 'ge'
    jmp .have
.o_lt:
    mov edx, 'lt'
    jmp .have
.o_le:
    mov edx, 'le'
    jmp .have
.o_gt:
    mov edx, 'gt'
.have:
    mov eax, [ex_nrec]
    cmp eax, EX_MAXR
    jae .bad
    lea rsi, [ex_ro]
    mov [rsi+rax*8], rdx              ; opposite letters
    lea rsi, [ex_xp]
    mov [rsi+rax*8], r11              ; where the letters are
    lea rsi, [ex_hc]
    mov [rsi+rax*8], r9               ; cond line
    mov rcx, [ex_hb0]
    lea rsi, [ex_hb]
    mov [rsi+rax*8], rcx              ; first header line
    mov rsi, r9
    call pp_eol                       ; rax = '\n' of the cond line
    mov rcx, rax
.back:                                ; the exit label = the last word of the line
    dec rcx
    cmp rcx, r9
    jbe .bad
    cmp byte [rcx], ' '
    jne .back
    inc rcx
    mov rdx, rax
    sub rdx, rcx                      ; length of the label
    jz .bad
    cmp rdx, 14
    ja .bad
    mov eax, [ex_nrec]
    lea rsi, [ex_xs]
    mov [rsi+rax*8], rcx
    lea rsi, [ex_xl]
    mov [rsi+rax*8], rdx
    inc eax
    mov [ex_nrec], eax
    lea rsi, [ex_rec]
    mov [rsi+r8*2], ax                ; record index + 1
    ret
.pure:                                ; a harmless line that only loads a value
    lea r11, [ex_pttab]
.pp:
    mov rdx, [r11]
    test rdx, rdx
    jz .bad
    mov rsi, r9
    call pp_pfx
    test rax, rax
    jnz .pok
    add r11, 8
    jmp .pp
.pok:
    mov rsi, r9
    call pp_eol
    lea r9, [rax+1]
    inc r10d
    jmp .hl
.bad:
    lea rsi, [ex_rec]
    mov word [rsi+r8*2], 0FFFFh       ; looked at, cannot be inverted
.ret:
    ret

ex_run:
    lea rdi, [ex_pos]
    mov ecx, EX_MAXL
    xor eax, eax
    rep stosq
    lea rdi, [ex_rec]
    mov ecx, EX_MAXL / 4
    rep stosq
    mov dword [ex_nrec], 0
    mov dword [ex_nlp], 0
    mov dword [ex_fail], 0
    mov qword [ex_wait], 0
    mov rax, [core_blk]
    mov rbx, [rax+BLK_OUT]            ; rbx = start of the IR text
    mov r13, [core_out_len]
    add r13, rbx                      ; r13 = its end
    mov r15, [rax+BLK_OUTCAP]
    add r15, rbx                      ; r15 = end of the buffer
    ; ---------------- scan ----------------
    mov r12, rbx
.scan:
    cmp r12, r13
    jae .scan_done
    mov rsi, r12
    call pp_eol
    mov r14, rax                      ; r14 = '\n' of this line
    cmp byte [r12], 'L'
    jne .notlab
    lea rsi, [r12+1]
    call ex_num
    test ecx, ecx
    jz .nextline
    cmp byte [rdx], ':'
    jne .nextline
    lea rcx, [rdx+1]
    cmp rcx, r14
    jne .nextline
    cmp rax, EX_MAXL
    jae .nextline
    lea rcx, [ex_pos]
    mov [rcx+rax*8], r12
    jmp .nextline
.notlab:
    mov rsi, r12
    lea rdx, [ex_s_jmp]
    call pp_pfx
    test rax, rax
    jz .nextline
    mov rsi, rax
    call ex_num
    test ecx, ecx
    jz .nextline
    cmp rdx, r14
    jne .nextline
    cmp rax, EX_MAXL
    jae .nextline
    lea rcx, [ex_pos]
    cmp qword [rcx+rax*8], 0
    je .nextline                      ; forward jump
    mov rdi, rax
    call ex_note
.nextline:
    lea r12, [r14+1]
    jmp .scan
.scan_done:
    ; ---------------- how hard does the CPU work in each loop ? ----------------
    mov dword [ex_done], 0
    call ex_weights                   ; fills ex_ld / ex_ll / ex_lw, marks the hot loops in ex_hotn, switches the cold heads off
    cmp dword [ex_nrec], 0
    je .report
    cmp dword [ex_nhot], 0
    je .report
    ; ---------------- invert the hot loops ----------------
    lea r14, [r13+15]
    and r14, -16                      ; r14 = scratch output
    mov [ex_obase], r14
    mov r12, rbx
.emit:
    cmp r12, r13
    jae .emit_done
    cmp dword [ex_fail], 0
    jne .report
    mov rsi, r12
    call pp_eol
    mov rbp, rax                      ; rbp = '\n' of this line
    cmp r12, [ex_wait]
    jne .nw
    lea rdx, [rbp+1]                  ; the cond line of a head : copy it, then the new body label
    sub rdx, r12
    mov rsi, r12
    call ex_put
    mov rax, [ex_waitn]
    call ex_lab
    call ex_put
    lea rsi, [ex_s_colon]
    call ex_putz
    mov qword [ex_wait], 0
    jmp .adv
.nw:
    cmp byte [r12], 'L'
    jne .nl
    lea rsi, [r12+1]
    call ex_num
    test ecx, ecx
    jz .nl
    cmp byte [rdx], ':'
    jne .nl
    lea rcx, [rdx+1]
    cmp rcx, rbp
    jne .nl
    cmp rax, EX_MAXL
    jae .nl
    lea rsi, [ex_rec]
    movzx ecx, word [rsi+rax*2]
    test ecx, ecx
    jz .nl
    cmp ecx, 0FFFFh
    je .nl
    dec ecx
    lea rsi, [ex_hc]
    mov rcx, [rsi+rcx*8]
    mov [ex_wait], rcx
    mov [ex_waitn], rax
.nl:
    mov rsi, r12
    lea rdx, [ex_s_jmp]
    call pp_pfx
    test rax, rax
    jz .plain
    mov rsi, rax
    call ex_num
    test ecx, ecx
    jz .plain
    cmp rdx, rbp
    jne .plain
    cmp rax, EX_MAXL
    jae .plain
    mov r8, rax                       ; r8 = n
    lea rsi, [ex_rec]
    movzx r9d, word [rsi+r8*2]
    test r9d, r9d
    jz .plain
    cmp r9d, 0FFFFh
    je .plain
    lea rsi, [ex_pos]
    mov rsi, [rsi+r8*8]
    cmp rsi, r12
    jae .plain
    dec r9d                           ; r9 = record
    ; header test, copied here with the opposite jump
    lea r11, [ex_hb]
    mov rsi, [r11+r9*8]
    lea r11, [ex_hc]
    mov rdx, [r11+r9*8]
    sub rdx, rsi
    call ex_put
    lea r11, [ex_hc]
    mov rsi, [r11+r9*8]
    lea r11, [ex_xp]
    mov rdx, [r11+r9*8]
    sub rdx, rsi
    call ex_put                       ; "  ir_jfk_"
    lea r11, [ex_ro]
    mov eax, [r11+r9*8]
    mov word [ex_nb], ax
    lea rsi, [ex_nb]
    mov edx, 2
    call ex_put                       ; the opposite letters
    lea r11, [ex_xp]
    mov rsi, [r11+r9*8]
    add rsi, 2
    lea r11, [ex_xs]
    mov rdx, [r11+r9*8]
    sub rdx, rsi
    call ex_put                       ; " 3000000, "
    mov rax, r8
    call ex_lab
    call ex_put                       ; the new body label
    lea rsi, [ex_s_nl]
    call ex_putz
    ; the next line is the exit label ? then no jump is needed
    lea r11, [ex_xs]
    mov rsi, [r11+r9*8]
    lea r11, [ex_xl]
    mov rcx, [r11+r9*8]
    lea rdi, [rbp+1]
    lea rax, [rdi+rcx+2]
    cmp rax, r13
    ja .needjmp
    repe cmpsb
    jne .needjmp
    cmp byte [rdi], ':'
    jne .needjmp
    cmp byte [rdi+1], 10
    je .jmpdone
.needjmp:
    lea rsi, [ex_s_jmp2]
    call ex_putz
    lea r11, [ex_xs]
    mov rsi, [r11+r9*8]
    lea r11, [ex_xl]
    mov rdx, [r11+r9*8]
    call ex_put
    lea rsi, [ex_s_nl]
    call ex_putz
.jmpdone:
    inc dword [ex_done]
    jmp .adv
.plain:
    lea rdx, [rbp+1]
    sub rdx, r12
    mov rsi, r12
    call ex_put
.adv:
    lea r12, [rbp+1]
    jmp .emit
.emit_done:
    cmp dword [ex_fail], 0
    jne .report
    mov rsi, [ex_obase]
    mov rcx, r14
    sub rcx, rsi
    mov [ex_newlen], rcx
    mov rdi, rbx
    rep movsb                         ; the new text replaces the old one
    mov rcx, [ex_newlen]
    mov [core_out_len], rcx
.report:
    cmp dword [cg_exam_rep], 0
    je .ret
    lea rsi, [ex_t_head]
    call ex_ez
    mov eax, [ex_nlp]
    call ex_enum
    lea rsi, [ex_t_loops]
    call ex_ez
    mov eax, [ex_done]
    call ex_enum
    lea rsi, [ex_t_inv]
    call ex_ez
    xor r12d, r12d                    ; r12 = loop index
.rl:
    cmp r12d, [ex_nlp]
    jae .ret
    lea rsi, [ex_t_loop]
    call ex_ez
    lea r11, [ex_ln]
    mov rax, [r11+r12*8]
    mov rdi, rax
    call ex_enum
    lea r11, [ex_ld]
    mov r10d, [r11+r12*8]
    lea r11, [ex_ll]
    mov edx, [r11+r12*8]
    mov r15d, edx
    mov ebp, r10d
    lea rsi, [ex_t_depth]
    call ex_ez
    mov eax, ebp
    call ex_enum
    lea rsi, [ex_t_lines]
    call ex_ez
    mov eax, r15d
    call ex_enum
    lea rsi, [ex_t_weight]
    call ex_ez
    lea r11, [ex_lw]
    mov rax, [r11+r12*8]
    call ex_enum
    lea r11, [ex_ln]
    mov rax, [r11+r12*8]
    lea r11, [ex_hotn]
    cmp byte [r11+rax], 0
    je .cold
    lea rsi, [ex_t_hot]
    call ex_ez
.cold:
    lea rsi, [ex_s_nl]
    call ex_ez
    inc r12d
    jmp .rl
.ret:
    ret

; ex_weights : depth / lines / weight of every loop; a loop is HOT when its weight is at least a quarter of the largest one.
;   A head whose loops are all cold is switched off (ex_rec = 0FFFFh).  -> ex_nhot = number of hot loops
ex_weights:
    mov dword [ex_nhot], 0
    lea rdi, [ex_hotn]
    mov ecx, EX_MAXL / 8
    xor eax, eax
    rep stosq
    xor r12d, r12d
    xor r9d, r9d                      ; r9 = largest weight
.w1:
    cmp r12d, [ex_nlp]
    jae .w2
    lea r11, [ex_lh]
    mov r8, [r11+r12*8]
    lea r11, [ex_lt]
    mov rdi, [r11+r12*8]
    xor r10d, r10d                    ; depth = loops that contain this one
    xor ecx, ecx
.dl:
    cmp ecx, [ex_nlp]
    jae .dd
    lea r11, [ex_lh]
    cmp [r11+rcx*8], r8
    ja .dn
    lea r11, [ex_lt]
    cmp [r11+rcx*8], rdi
    jb .dn
    inc r10d
.dn:
    inc ecx
    jmp .dl
.dd:
    xor edx, edx                      ; lines inside
    mov rsi, r8
.ll:
    cmp rsi, rdi
    jae .ld
    cmp byte [rsi], 10
    jne .ln
    inc edx
.ln:
    inc rsi
    jmp .ll
.ld:
    lea r11, [ex_ld]
    mov [r11+r12*8], r10
    lea r11, [ex_ll]
    mov [r11+r12*8], rdx
    mov rax, rdx
    mov ecx, r10d
    dec ecx
.wl:
    jle .wd
    cmp rax, 100000000
    ja .wd
    imul rax, rax, 10
    dec ecx
    jmp .wl
.wd:
    lea r11, [ex_lw]
    mov [r11+r12*8], rax
    cmp rax, r9
    jbe .wn
    mov r9, rax
.wn:
    inc r12d
    jmp .w1
.w2:                                  ; hot = weight * 4 >= largest
    xor r12d, r12d
.h1:
    cmp r12d, [ex_nlp]
    jae .h2
    lea r11, [ex_lw]
    mov rax, [r11+r12*8]
    shl rax, 2
    cmp rax, r9
    jb .hn
    lea r11, [ex_ln]
    mov rax, [r11+r12*8]
    lea r11, [ex_hotn]
    cmp byte [r11+rax], 0
    jne .hn
    mov byte [r11+rax], 1
    inc dword [ex_nhot]
.hn:
    inc r12d
    jmp .h1
.h2:                                  ; cold heads : never inverted
    xor r12d, r12d
.c1:
    cmp r12d, [ex_nlp]
    jae .cd
    lea r11, [ex_ln]
    mov rax, [r11+r12*8]
    lea r11, [ex_hotn]
    cmp byte [r11+rax], 0
    jne .cn
    lea r11, [ex_rec]
    mov word [r11+rax*2], 0FFFFh
.cn:
    inc r12d
    jmp .c1
.cd:
    ret

ex_s_jmp   db '  ir_jmp L', 0
ex_s_jmp2  db '  ir_jmp ', 0
ex_s_colon db ':', 10, 0
ex_s_nl    db 10, 0
ex_c1 db '  ir_jf_', 0
ex_c2 db '  ir_jfk_', 0
ex_c3 db '  ir_rjfk_', 0
ex_p1 db '  ir_load ', 0
ex_p2 db '  ir_loadb ', 0
ex_p3 db '  ir_rld ', 0
ex_p4 db '  ir_rldb ', 0
ex_p5 db '  ir_const ', 0
ex_p6 db '  ir_constb ', 0
ex_t_head  db 'examine: ', 0
ex_t_loops db ' loop(s), ', 0
ex_t_inv   db ' inverted (test moved to the bottom)', 10, 0
ex_t_loop  db '  loop L', 0
ex_t_depth db ' depth ', 0
ex_t_lines db ' lines ', 0
ex_t_weight db ' weight ', 0
ex_t_hot db '  <- hot : test moved to the bottom', 0
align 8
ex_cptab dq ex_c1, ex_c2, ex_c3, 0
ex_pttab dq ex_p1, ex_p2, ex_p3, ex_p4, ex_p5, ex_p6, 0
