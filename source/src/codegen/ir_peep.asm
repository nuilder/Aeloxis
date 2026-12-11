; ============================================================================
;  ir_peep : IR peephole pass - makes the CPU do less work for the same result.
;  It runs over the IR text in the output buffer when the program is finished (in-place, the text only gets shorter).
;  The result is still plain IR, so every CPU backend (x86-64, x86-32, ARM64) gets it.  in:noopt switches it off.
;
;  pass 1                                              pass 2
;   ir_constb K ; ir_add|sub|mul   -> ir_addk|subk|mulk K     ir_rld N ; ir_addk K ; ir_rst N   -> ir_radd N, K   (add reg, K)
;   ir_constb K ; ir_jf_xx L       -> ir_jfk_xx K, L          ir_rld N ; ir_jfk_xx K, L         -> ir_rjfk_xx N, K, L (cmp reg, K)
;   ir_rst N ; ir_rld N            -> ir_rst N                ir_rld N ; ir_mulk K              -> ir_rmulk N, K  (imul rax, reg, K)
;                                                             ir_rld N ; ir_addk|subk K         -> ir_rlea N, +-K (lea rax, [reg+-K])
;  K must fit in 32 bits signed.   Registers while sweeping: r12 = read, r13 = end, r14 = write, r15d = pass.
; ============================================================================

; pp_pfx(rsi = text, rdx = zero-terminated literal) -> rax = text after the literal, or 0   (keeps everything but rax, rcx)
pp_pfx:
    push rsi
    push rdx
.l:
    mov cl, [rdx]
    test cl, cl
    jz .ok
    cmp rsi, r13
    jae .no
    cmp [rsi], cl
    jne .no
    inc rsi
    inc rdx
    jmp .l
.ok:
    mov rax, rsi
    jmp .out
.no:
    xor eax, eax
.out:
    pop rdx
    pop rsi
    ret

; pp_eol(rsi = somewhere in a line) -> rax = the '\n' of that line (r13 if none)
pp_eol:
    mov rax, rsi
.l:
    cmp rax, r13
    jae .r
    cmp byte [rax], 10
    je .r
    inc rax
    jmp .l
.r:
    ret

; pp_fits(rsi = start, rdx = end) -> eax = 1 if the slice is a decimal number that fits in 32 bits signed
pp_fits:
    push rbx
    push r8
    mov rbx, rsi
    xor eax, eax
    xor ecx, ecx
    cmp rbx, rdx
    jae .no
    cmp byte [rbx], '-'
    jne .d
    inc rbx
.d:
    cmp rbx, rdx
    jae .end
    movzx r8d, byte [rbx]
    sub r8d, '0'
    cmp r8d, 9
    ja .no
    imul rax, rax, 10
    add rax, r8
    inc ecx
    cmp ecx, 11
    ja .no
    inc rbx
    jmp .d
.end:
    test ecx, ecx
    jz .no
    mov r8d, 2147483647
    cmp rax, r8
    ja .no
    mov eax, 1
    jmp .out
.no:
    xor eax, eax
.out:
    pop r8
    pop rbx
    ret

; pp_same(rsi = a, rdx = a_end, rdi = b, rcx = b_end) -> eax = 1 if the two (non-empty) slices are equal
pp_same:
    push rsi
    push rdi
    push r8
    mov rax, rdx
    sub rax, rsi
    mov r8, rcx
    sub r8, rdi
    cmp rax, r8
    jne .no
    test rax, rax
    jz .no
    mov rcx, rax
    repe cmpsb
    jne .no
    mov eax, 1
    jmp .out
.no:
    xor eax, eax
.out:
    pop r8
    pop rdi
    pop rsi
    ret

; pp_put(rsi = text, rdx = length) : append to the output
pp_put:
    push rdi
    push rcx
    push rsi
    mov rdi, r14
    mov rcx, rdx
    rep movsb
    mov r14, rdi
    pop rsi
    pop rcx
    pop rdi
    ret

; pp_putz(rsi = zero-terminated text) : append to the output
pp_putz:
    push rdi
    push rsi
    push rax
    mov rdi, r14
.l:
    mov al, [rsi]
    test al, al
    jz .r
    mov [rdi], al
    inc rdi
    inc rsi
    jmp .l
.r:
    mov r14, rdi
    pop rax
    pop rsi
    pop rdi
    ret

; pp_range(rsi = start, rdx = end) : append the slice
pp_range:
    push rdx
    sub rdx, rsi
    call pp_put
    pop rdx
    ret

; pp_ch(al) : append one byte
pp_ch:
    mov [r14], al
    inc r14
    ret

; pp_safe(rsi = line) -> eax = 1 if that line does not read rax before it writes it (so a removed store of rax cannot be seen)
pp_safe:
    lea rdx, [pp_s_rld]
    call pp_pfx
    test rax, rax
    jnz .y
    lea rdx, [pp_s_jmp]
    call pp_pfx
    test rax, rax
    jnz .y
    lea rdx, [pp_s_const]
    call pp_pfx
    test rax, rax
    jnz .y
    lea rdx, [pp_s_load]
    call pp_pfx
    test rax, rax
    jnz .y
    xor eax, eax
    ret
.y:
    mov eax, 1
    ret

; ir_peep : entry point (called when the compile finished without errors)
ir_peep:
    cmp dword [cg_noopt], 0
    jne .r
    test dword [cg_off], 64
    jnz .r
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rax, [core_blk]
    mov rbx, [rax+BLK_OUT]
    mov r13, [core_out_len]
    add r13, rbx
    mov r15d, 1
    call pp_sweep
    mov r13, r14
    mov r15d, 2
    call pp_sweep
    sub r14, rbx
    mov [core_out_len], r14
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
.r:
    ret

; scratch slots (pp_v in core_data):  0 = N start   1 = N end   2 = line 2   3 = K start   4 = K end   5 = line 3
; pp_sweep : one pass over rbx .. r13, compacting into rbx .. r14
pp_sweep:
    mov r12, rbx
    mov r14, rbx
    jmp .next2
.next:
    call pp_end                       ; the rule wrote its line into pp_tmp (the source may overlap the output): move it now
.next2:
    call pp_begin
    cmp r12, r13
    jae .done
    cmp r15d, 2
    je .pass2

    ; ---------------- pass 1 : ir_constb K ; op ----------------
    mov rsi, r12
    lea rdx, [pp_s_constb]
    call pp_pfx
    test rax, rax
    jz .p1_rldb
    mov [pp_v+24], rax                ; K start
    mov rsi, rax
    call pp_eol
    mov [pp_v+32], rax                ; K end
    lea rax, [rax+1]
    mov [pp_v+16], rax                ; line 2
    cmp rax, r13
    jae .copy
    mov rsi, [pp_v+24]
    mov rdx, [pp_v+32]
    call pp_fits
    test eax, eax
    jz .copy
    mov rsi, [pp_v+16]
    lea rdx, [pp_s_add]
    call pp_pfx
    lea r8, [pp_s_addk]
    test rax, rax
    jnz .fuse_op
    mov rsi, [pp_v+16]
    lea rdx, [pp_s_sub]
    call pp_pfx
    lea r8, [pp_s_subk]
    test rax, rax
    jnz .fuse_op
    mov rsi, [pp_v+16]
    lea rdx, [pp_s_mul]
    call pp_pfx
    lea r8, [pp_s_mulk]
    test rax, rax
    jnz .fuse_op
    ; constb ; ir_jf_xx L
    mov rsi, [pp_v+16]
    lea rdx, [pp_s_jf]
    call pp_pfx
    test rax, rax
    jz .copy
    mov r9, rax                       ; "xx L\n"
    cmp byte [r9+2], ' '
    jne .copy
    mov rsi, r9
    call pp_eol
    mov [pp_v+40], rax                ; end of the jump line
    lea rsi, [pp_s_jfk]
    call pp_putz
    mov al, [r9]
    call pp_ch
    mov al, [r9+1]
    call pp_ch
    mov al, ' '
    call pp_ch
    mov rsi, [pp_v+24]
    mov rdx, [pp_v+32]
    call pp_range
    mov al, ','
    call pp_ch
    mov al, ' '
    call pp_ch
    lea rsi, [r9+3]
    mov rdx, [pp_v+40]
    call pp_range
    mov al, 10
    call pp_ch
    mov rax, [pp_v+40]
    lea r12, [rax+1]
    jmp .next
.fuse_op:                             ; rax = after "  ir_add\n", r8 = new text
    mov [pp_v+40], rax
    mov rsi, r8
    call pp_putz
    mov rsi, [pp_v+24]
    mov rdx, [pp_v+32]
    call pp_range
    mov al, 10
    call pp_ch
    mov r12, [pp_v+40]
    jmp .next

.p1_rldb:                             ; ir_rldb N ; ir_add|sub|mul  ->  ir_raddn|rsubn|rmuln N   (op rax, reg)
    mov rsi, r12
    lea rdx, [pp_s_rldb]
    call pp_pfx
    test rax, rax
    jz .p1_rst
    mov [pp_v+0], rax
    mov rsi, rax
    call pp_eol
    mov [pp_v+8], rax
    lea rax, [rax+1]
    mov [pp_v+16], rax
    cmp rax, r13
    jae .copy
    mov rsi, rax
    lea rdx, [pp_s_add]
    call pp_pfx
    lea r8, [pp_s_raddn]
    test rax, rax
    jnz .rn_ok
    mov rsi, [pp_v+16]
    lea rdx, [pp_s_sub]
    call pp_pfx
    lea r8, [pp_s_rsubn]
    test rax, rax
    jnz .rn_ok
    mov rsi, [pp_v+16]
    lea rdx, [pp_s_mul]
    call pp_pfx
    lea r8, [pp_s_rmuln]
    test rax, rax
    jz .copy
.rn_ok:
    mov [pp_v+40], rax
    mov rsi, r8
    call pp_putz
    mov rsi, [pp_v+0]
    mov rdx, [pp_v+8]
    call pp_range
    mov al, 10
    call pp_ch
    mov r12, [pp_v+40]
    jmp .next

.p1_rst:                              ; ir_rst N ; ir_rld N  -> ir_rst N
    mov rsi, r12
    lea rdx, [pp_s_rst]
    call pp_pfx
    test rax, rax
    jz .copy
    mov [pp_v+0], rax
    mov rsi, rax
    call pp_eol
    mov [pp_v+8], rax
    lea rax, [rax+1]
    mov [pp_v+16], rax
    cmp rax, r13
    jae .copy
    mov rsi, rax
    lea rdx, [pp_s_rld]
    call pp_pfx
    test rax, rax
    jz .copy
    mov [pp_v+24], rax                ; N2 start
    mov rsi, rax
    call pp_eol
    mov [pp_v+32], rax                ; N2 end
    mov rsi, [pp_v+0]
    mov rdx, [pp_v+8]
    mov rdi, [pp_v+24]
    mov rcx, [pp_v+32]
    call pp_same
    test eax, eax
    jz .copy
    mov rsi, r12                      ; keep the ir_rst line only
    mov rdx, [pp_v+8]
    inc rdx
    call pp_range
    mov rax, [pp_v+32]
    lea r12, [rax+1]
    jmp .next

    ; ---------------- pass 2 : ir_rld N ; ... ----------------
.pass2:
    mov rsi, r12
    lea rdx, [pp_s_rld]
    call pp_pfx
    test rax, rax
    jz .copy
    mov [pp_v+0], rax                 ; N start
    mov rsi, rax
    call pp_eol
    mov [pp_v+8], rax                 ; N end
    lea rax, [rax+1]
    mov [pp_v+16], rax                ; line 2
    cmp rax, r13
    jae .copy
    ; --- shr|shl|sar rax, K ; ir_rst N (same N) ; safe line  ->  ir_rshr|rshl|rsar N, K
    lea r10, [pp_shift_tab]
.p2_sh:
    mov rdx, [r10]
    test rdx, rdx
    jz .p2_noshift
    mov rsi, [pp_v+16]
    call pp_pfx
    test rax, rax
    jnz .p2_shhit
    add r10, 16
    jmp .p2_sh
.p2_shhit:
    mov [pp_v+24], rax                ; K start
    mov rsi, rax
    call pp_eol
    mov [pp_v+32], rax                ; K end
    lea rax, [rax+1]
    mov [pp_v+40], rax                ; line 3
    cmp rax, r13
    jae .copy
    mov rsi, rax
    lea rdx, [pp_s_rst]
    call pp_pfx
    test rax, rax
    jz .copy
    mov [pp_v+48], rax
    mov rsi, rax
    call pp_eol
    mov [pp_v+56], rax
    mov rsi, [pp_v+0]
    mov rdx, [pp_v+8]
    mov rdi, [pp_v+48]
    mov rcx, [pp_v+56]
    call pp_same
    test eax, eax
    jz .copy
    mov rax, [pp_v+56]
    lea rsi, [rax+1]
    cmp rsi, r13
    jae .copy
    push r10
    call pp_safe
    pop r10
    test eax, eax
    jz .copy
    mov rsi, [r10+8]
    call pp_putz
    mov rsi, [pp_v+0]
    mov rdx, [pp_v+8]
    call pp_range
    mov al, ','
    call pp_ch
    mov al, ' '
    call pp_ch
    mov rsi, [pp_v+24]
    mov rdx, [pp_v+32]
    call pp_range
    mov al, 10
    call pp_ch
    mov rax, [pp_v+56]
    lea r12, [rax+1]
    jmp .next
.p2_noshift:
    mov rax, [pp_v+16]
    ; --- ir_jfk_xx K, L  ->  ir_rjfk_xx N, K, L
    mov rsi, rax
    lea rdx, [pp_s_jfk]
    call pp_pfx
    test rax, rax
    jz .p2_k
    mov r9, rax                       ; "xx K, L\n"
    cmp byte [r9+2], ' '
    jne .copy
    mov rsi, r9
    call pp_eol
    mov [pp_v+40], rax
    lea rsi, [pp_s_rjfk]
    call pp_putz
    mov al, [r9]
    call pp_ch
    mov al, [r9+1]
    call pp_ch
    mov al, ' '
    call pp_ch
    mov rsi, [pp_v+0]
    mov rdx, [pp_v+8]
    call pp_range
    mov al, ','
    call pp_ch
    mov al, ' '
    call pp_ch
    lea rsi, [r9+3]
    mov rdx, [pp_v+40]
    call pp_range
    mov al, 10
    call pp_ch
    mov rax, [pp_v+40]
    lea r12, [rax+1]
    jmp .next
.p2_k:
    ; --- ir_mulk K  ->  ir_rmulk N, K
    mov rsi, [pp_v+16]
    lea rdx, [pp_s_mulk]
    call pp_pfx
    test rax, rax
    jz .p2_add
    mov [pp_v+24], rax
    mov rsi, rax
    call pp_eol
    mov [pp_v+32], rax
    mov rsi, [pp_v+24]
    cmp byte [rsi+1], 10              ; one-digit K = 3 / 5 / 9 -> lea rax,[reg+reg*(K-1)]
    jne .p2_mk
    lea rdx, [pp_s_rmul3]
    cmp byte [rsi], '3'
    je .p2_mkl
    lea rdx, [pp_s_rmul5]
    cmp byte [rsi], '5'
    je .p2_mkl
    lea rdx, [pp_s_rmul9]
    cmp byte [rsi], '9'
    jne .p2_mk
.p2_mkl:
    mov rsi, rdx
    call pp_putz
    mov rsi, [pp_v+0]
    mov rdx, [pp_v+8]
    call pp_range
    mov al, 10
    call pp_ch
    mov rax, [pp_v+32]
    lea r12, [rax+1]
    jmp .next
.p2_mk:
    lea rsi, [pp_s_rmulk]
    call pp_putz
    mov rsi, [pp_v+0]
    mov rdx, [pp_v+8]
    call pp_range
    mov al, ','
    call pp_ch
    mov al, ' '
    call pp_ch
    mov rsi, [pp_v+24]
    mov rdx, [pp_v+32]
    call pp_range
    mov al, 10
    call pp_ch
    mov rax, [pp_v+32]
    lea r12, [rax+1]
    jmp .next
.p2_add:
    ; --- ir_addk|subk K ...
    mov rsi, [pp_v+16]
    lea rdx, [pp_s_addk]
    call pp_pfx
    mov r10d, 0                       ; 0 = add
    test rax, rax
    jnz .p2_have
    mov rsi, [pp_v+16]
    lea rdx, [pp_s_subk]
    call pp_pfx
    mov r10d, 1                       ; 1 = sub
    test rax, rax
    jz .copy
.p2_have:
    mov [pp_v+24], rax
    mov rsi, rax
    call pp_eol
    mov [pp_v+32], rax
    lea rax, [rax+1]
    mov [pp_v+40], rax                ; line 3
    ; ir_rst N (same N) on line 3, and a safe line 4 ?
    cmp rax, r13
    jae .p2_lea
    mov rsi, rax
    lea rdx, [pp_s_rst]
    call pp_pfx
    test rax, rax
    jz .p2_lea
    mov [pp_v+48], rax                ; N' start
    mov rsi, rax
    call pp_eol
    mov [pp_v+56], rax                ; N' end
    mov rsi, [pp_v+0]
    mov rdx, [pp_v+8]
    mov rdi, [pp_v+48]
    mov rcx, [pp_v+56]
    call pp_same
    test eax, eax
    jz .p2_lea
    mov rax, [pp_v+56]
    lea rsi, [rax+1]                  ; line 4
    cmp rsi, r13
    jae .p2_lea
    push rsi
    call pp_safe
    pop rsi
    test eax, eax
    jz .p2_lea
    ; ---- radd / rsub N, K ; the ir_rst line is consumed
    lea rsi, [pp_s_radd]
    test r10d, r10d
    jz .p2_put1
    lea rsi, [pp_s_rsub]
.p2_put1:
    call pp_putz
    mov rsi, [pp_v+0]
    mov rdx, [pp_v+8]
    call pp_range
    mov al, ','
    call pp_ch
    mov al, ' '
    call pp_ch
    mov rsi, [pp_v+24]
    mov rdx, [pp_v+32]
    call pp_range
    mov al, 10
    call pp_ch
    mov rax, [pp_v+56]
    lea r12, [rax+1]
    jmp .next
.p2_lea:                              ; ir_rlea N, +-K   (lea rax, [reg + K])
    lea rsi, [pp_s_rlea]
    call pp_putz
    mov rsi, [pp_v+0]
    mov rdx, [pp_v+8]
    call pp_range
    mov al, ','
    call pp_ch
    mov al, ' '
    call pp_ch
    mov rsi, [pp_v+24]
    mov rdx, [pp_v+32]
    ; sign: add keeps K as written; sub flips it
    test r10d, r10d
    jz .p2_lea_put
    cmp byte [rsi], '-'
    jne .p2_neg
    inc rsi                           ; -K -> K
    jmp .p2_lea_put
.p2_neg:
    mov al, '-'
    call pp_ch
.p2_lea_put:
    call pp_range
    mov al, 10
    call pp_ch
    mov rax, [pp_v+32]
    lea r12, [rax+1]
    jmp .next

.copy:                                ; copy one line unchanged (straight to the output)
    call pp_abort
    mov rsi, r12
    call pp_eol
    lea rdx, [rax+1]
    cmp rdx, r13
    jbe .cp
    mov rdx, r13
.cp:
    sub rdx, r12
    mov rsi, r12
    add r12, rdx
    call pp_put
    jmp .next2
.done:
    call pp_abort
    ret

; the rules build their line in pp_tmp first: the output may overlap the lines they still read
pp_begin:
    mov [pp_v+72], r14
    lea r14, [pp_tmp]
    ret
pp_abort:
    mov r14, [pp_v+72]
    ret
pp_end:
    push rsi
    push rdx
    lea rsi, [pp_tmp]
    mov rdx, r14
    sub rdx, rsi
    mov r14, [pp_v+72]
    call pp_put
    pop rdx
    pop rsi
    ret

pp_s_shr    db '  shr rax, ', 0
pp_s_shl    db '  shl rax, ', 0
pp_s_sar    db '  sar rax, ', 0
pp_o_shr    db '  ir_rshr ', 0
pp_o_shl    db '  ir_rshl ', 0
pp_o_sar    db '  ir_rsar ', 0
align 8
pp_shift_tab dq pp_s_shr, pp_o_shr, pp_s_shl, pp_o_shl, pp_s_sar, pp_o_sar, 0, 0
pp_s_rmul3  db '  ir_rmul3 ', 0
pp_s_rmul5  db '  ir_rmul5 ', 0
pp_s_rmul9  db '  ir_rmul9 ', 0
pp_s_constb db '  ir_constb ', 0
pp_s_add    db '  ir_add', 10, 0
pp_s_sub    db '  ir_sub', 10, 0
pp_s_mul    db '  ir_mul', 10, 0
pp_s_addk   db '  ir_addk ', 0
pp_s_subk   db '  ir_subk ', 0
pp_s_mulk   db '  ir_mulk ', 0
pp_s_jf     db '  ir_jf_', 0
pp_s_jfk    db '  ir_jfk_', 0
pp_s_rst    db '  ir_rst ', 0
pp_s_rldb   db '  ir_rldb ', 0
pp_s_raddn  db '  ir_raddn ', 0
pp_s_rsubn  db '  ir_rsubn ', 0
pp_s_rmuln  db '  ir_rmuln ', 0
pp_s_rld    db '  ir_rld ', 0
pp_s_radd   db '  ir_radd ', 0
pp_s_rsub   db '  ir_rsub ', 0
pp_s_rjfk   db '  ir_rjfk_', 0
pp_s_rmulk  db '  ir_rmulk ', 0
pp_s_rlea   db '  ir_rlea ', 0
pp_s_jmp    db '  ir_jmp ', 0
pp_s_const  db '  ir_const ', 0
pp_s_load   db '  ir_load ', 0
