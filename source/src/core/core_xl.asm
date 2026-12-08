; core_xl - โหมด -X : ขยายแมโคร IR (x86-64) เป็นคำสั่ง x86 ตรง ๆ ตอนปล่อยข้อความ  (fasmg ไม่ต้องขยายแมโครเอง -> ประกอบเร็วขึ้นราว 2 เท่า)
;   ข้อความที่ core ปล่อย (fd 1) ผ่าน xl_feed เมื่อ cg_mode = 2 : เก็บทีละบรรทัด ; บรรทัดที่ขึ้นต้นด้วย  ir_ชื่อ args
;   และชื่ออยู่ในตาราง xl_table (สร้างจาก src/ir/ir.inc โดย tools/gen_xl.py) ถูกแทนด้วยแม่แบบ ; อย่างอื่นผ่านตามเดิม
;   ผลที่ fasmg ประกอบได้ไบนารีเหมือนเดิมทุกไบต์ (เฉพาะ ARCH=0 : ไฟล์ asm ที่ได้ใช้กับ ARCH อื่นไม่ได้)
XL_BUF = 8192

; xl_feed(rsi=ptr, rdx=len) : รักษา register ทุกตัวยกเว้น rax rcx r11
xl_feed:
    push rbx
    push rsi
    push rdi
    push rdx
    mov dword [xl_bypass], 1
.b:
    test rdx, rdx
    jz .out
    movzx eax, byte [rsi]
    inc rsi
    dec rdx
    cmp al, 10
    je .nl
    mov ecx, [xl_n]
    cmp ecx, XL_BUF - 2
    jb .st
    push rax
    push rsi
    push rdx
    call xl_raw_buf                    ; บรรทัดยาวผิดปกติ : ส่งตามเดิมไม่ขยาย
    mov dword [xl_raw], 1
    pop rdx
    pop rsi
    pop rax
    xor ecx, ecx
.st:
    lea rdi, [xl_buf]
    mov [rdi+rcx], al
    inc ecx
    mov [xl_n], ecx
    jmp .b
.nl:
    cmp dword [xl_raw], 0
    jne .rawl
    push rsi
    push rdx
    call xl_line
    pop rdx
    pop rsi
    jmp .b
.rawl:
    push rsi
    push rdx
    call xl_raw_buf
    lea rsi, [xl_nlc]
    mov edx, 1
    mov edi, 1
    call core_write
    mov dword [xl_raw], 0
    pop rdx
    pop rsi
    jmp .b
.out:
    mov dword [xl_bypass], 0
    pop rdx
    pop rdi
    pop rsi
    pop rbx
    ret

; xl_raw_buf : เขียน xl_buf[0..xl_n) ออกตามเดิม แล้วเคลียร์ xl_n
xl_raw_buf:
    mov edx, [xl_n]
    mov dword [xl_n], 0
    test edx, edx
    jz .r
    lea rsi, [xl_buf]
    mov edi, 1
    call core_write
.r:
    ret

; xl_flush : ก่อนจบ (ถ้ามีบรรทัดค้างโดยไม่มี newline)
xl_flush:
    cmp dword [cg_mode], 2
    jne .r
    mov dword [xl_bypass], 1
    call xl_raw_buf
    mov dword [xl_bypass], 0
.r:
    ret

; xl_line : ประมวลผลบรรทัดใน xl_buf (ยาว xl_n)
xl_line:
    push rbx
    push r12
    push r13
    push r14
    push r15
    lea r12, [xl_buf]
    mov ecx, [xl_n]
    lea r13, [r12+rcx]                 ; r13 = จบบรรทัด
    mov rsi, r12
.sk:
    cmp rsi, r13
    jae .raw
    cmp byte [rsi], 32
    je .sk1
    cmp byte [rsi], 9
    jne .sk2
.sk1:
    inc rsi
    jmp .sk
.sk2:
    lea rax, [rsi+3]
    cmp rax, r13
    ja .raw
    cmp byte [rsi], 'i'
    jne .raw
    cmp byte [rsi+1], 'r'
    jne .raw
    cmp byte [rsi+2], '_'
    jne .raw
    mov r14, rsi                       ; r14 = ต้นชื่อ
.nm:
    cmp rsi, r13
    jae .nme
    cmp byte [rsi], 32
    je .nme
    cmp byte [rsi], 9
    je .nme
    inc rsi
    jmp .nm
.nme:
    mov r15, rsi
    sub r15, r14                       ; r15 = ความยาวชื่อ
    lea rbx, [xl_table]
.find:
    mov rdi, [rbx]
    test rdi, rdi
    jz .raw
    add rbx, 8
    xor ecx, ecx
.cmpn:
    cmp ecx, r15d
    jae .cmpe
    mov al, [rdi+rcx]
    cmp al, [r14+rcx]
    jne .find
    inc ecx
    jmp .cmpn
.cmpe:
    cmp byte [rdi+rcx], 0
    jne .find
    lea rbx, [rdi+rcx+1]               ; rbx -> nargs , แม่แบบ
    ; ---- แยก args (คั่นด้วย ',' ตัดช่องว่างหัวท้าย) ----
    xor r14d, r14d                     ; r14 = จำนวน args
.ar:
    cmp rsi, r13
    jae .ard
.ws:
    cmp rsi, r13
    jae .ard
    cmp byte [rsi], 32
    je .ws1
    cmp byte [rsi], 9
    jne .as
.ws1:
    inc rsi
    jmp .ws
.as:
    cmp r14d, 4
    jae .raw                           ; มากเกินที่รู้จัก -> ส่งตามเดิม
    mov rdi, rsi                       ; ต้น arg
.ae:
    cmp rsi, r13
    jae .ae2
    cmp byte [rsi], ','
    je .ae2
    inc rsi
    jmp .ae
.ae2:
    mov rcx, rsi                       ; จบ arg (ยังไม่ตัดท้าย)
.tr:
    cmp rcx, rdi
    jbe .trd
    cmp byte [rcx-1], 32
    je .tr1
    cmp byte [rcx-1], 9
    jne .trd
.tr1:
    dec rcx
    jmp .tr
.trd:
    sub rcx, rdi
    lea rax, [xl_ap]
    mov [rax+r14*8], rdi
    lea rax, [xl_al]
    mov [rax+r14*8], rcx
    inc r14d
    cmp rsi, r13
    jae .ard
    inc rsi                            ; ข้าม ','
    jmp .ar
.ard:
    movzx eax, byte [rbx]
    cmp eax, r14d
    jne .raw                           ; จำนวน args ไม่ตรง -> ส่งตามเดิม
    inc rbx
    ; ---- ขยายแม่แบบลง xl_obuf ----
    inc dword [xl_cnt]
    lea rdi, [xl_obuf]
    lea r12, [xl_obuf + XL_BUF - 600]  ; ขอบเขต (เหลือที่ให้เลขป้ายและตัวอักษรท้าย)
.tp:
    movzx eax, byte [rbx]
    inc rbx
    test eax, eax
    jz .tpd
    cmp rdi, r12
    jae .raw
    cmp eax, 1
    je .arg
    cmp eax, 5
    je .lab
    mov [rdi], al
    inc rdi
    jmp .tp
.arg:
    movzx eax, byte [rbx]
    sub eax, '0'
    add rbx, 2                         ; ข้ามดัชนี + ตัวปิด (2)
    lea rcx, [xl_al]
    mov rcx, [rcx+rax*8]
    lea rdx, [xl_ap]
    mov rsi, [rdx+rax*8]
    lea rax, [rdi+rcx+8]
    cmp rax, r12
    jae .raw
    rep movsb
    jmp .tp
.lab:
    movzx eax, byte [rbx]
    inc rbx
    mov byte [rdi], '_'
    mov byte [rdi+1], 'x'
    mov byte [rdi+2], 'l'
    add rdi, 3
    push rax
    mov eax, [xl_cnt]
    mov ecx, 10
    sub rsp, 16
    lea rsi, [rsp+16]
.d:
    xor edx, edx
    div ecx
    add dl, '0'
    dec rsi
    mov [rsi], dl
    test eax, eax
    jnz .d
    lea rcx, [rsp+16]
    sub rcx, rsi
    rep movsb
    add rsp, 16
    pop rax
    mov byte [rdi], '_'
    mov [rdi+1], al
    add rdi, 2
    jmp .tp
.tpd:
    mov dword [xl_n], 0
    lea rsi, [xl_obuf]
    mov rdx, rdi
    sub rdx, rsi
    jz .done
    mov edi, 1
    call core_write
    jmp .done
.raw:
    mov edx, [xl_n]                    ; ผ่านตามเดิม + newline
    mov dword [xl_n], 0
    lea rsi, [xl_buf]
    mov edi, 1
    test edx, edx
    jz .rnl
    call core_write
.rnl:
    lea rsi, [xl_nlc]
    mov edx, 1
    mov edi, 1
    call core_write
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
xl_nlc db 10

; xl_expand_all : -X mode.  The compiler wrote plain IR (core_write never expands); after ir_peep the IR is final:
; move it to the end of the output buffer, feed it through xl_feed (which writes the expanded text from the start).
; If the expansion does not fit, the plain IR is put back (fasmg expands it itself, same bytes).
xl_expand_all:
    push rbx
    push r12
    push r13
    push r14
    mov rax, [core_blk]
    mov rbx, [rax+BLK_OUT]
    mov r12, [core_out_len]             ; L
    mov r13, [rax+BLK_OUTCAP]           ; cap
    mov rcx, r12
    shl rcx, 1
    cmp rcx, r13
    ja .skip
    lea r14, [rbx+r13]
    sub r14, r12                        ; tail = BLK_OUT + cap - L
    mov rsi, rbx
    mov rdi, r14
    mov rcx, r12
    rep movsb
    mov rax, [core_blk]
    mov rcx, r13
    sub rcx, r12
    mov [rax+BLK_OUTCAP], rcx           ; the expansion may only use the part before the tail
    mov qword [core_out_len], 0
    mov dword [xl_over], 0
    mov dword [xl_expanding], 1
    mov rsi, r14
    mov rdx, r12
    call xl_feed
    mov dword [xl_bypass], 1
    call xl_raw_buf
    mov dword [xl_bypass], 0
    mov dword [xl_expanding], 0
    mov rax, [core_blk]
    mov [rax+BLK_OUTCAP], r13
    cmp dword [xl_over], 0
    je .skip
    mov rsi, r14                        ; did not fit: put the plain IR back
    mov rdi, rbx
    mov rcx, r12
    rep movsb
    mov [core_out_len], r12
.skip:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
