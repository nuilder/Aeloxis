; pk_crypto.inc - ChaCha20 (RFC 8439) + SipHash-2-4 : ใช้ร่วมกันระหว่าง core (ถอด/ตรวจ .bin) กับ axlib (สร้าง .bin)
;   ต้องมี pk_qr_tab (ตาราง quarter-round 32 ไบต์) ในข้อมูลของโปรแกรมที่ include ไฟล์นี้
; pk_chacha_xor(rsi = ข้อมูล, rdx = ความยาว, rdi = กุญแจ 32 ไบต์, r8 = nonce 12 ไบต์) : xor ด้วย ChaCha20 (RFC 8439, counter เริ่ม 1) ในที่เดิม
pk_chacha_xor:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 144
    mov r12, rsi
    mov r13, rdx
    mov dword [rsp+0], 0x61707865
    mov dword [rsp+4], 0x3320646E
    mov dword [rsp+8], 0x79622D32
    mov dword [rsp+12], 0x6B206574
    xor ecx, ecx
@@:
    mov eax, [rdi+rcx*4]
    mov [rsp+16+rcx*4], eax
    inc ecx
    cmp ecx, 8
    jb @b
    mov eax, [r8]
    mov [rsp+52], eax
    mov eax, [r8+4]
    mov [rsp+56], eax
    mov eax, [r8+8]
    mov [rsp+60], eax
    mov r14d, 1
.block:
    test r13, r13
    jz .done
    mov [rsp+48], r14d
    xor ecx, ecx
@@:
    mov eax, [rsp+rcx*4]
    mov [rsp+64+rcx*4], eax
    inc ecx
    cmp ecx, 16
    jb @b
    mov ebp, 10
.dr:
    lea r15, [pk_qr_tab]
    mov ecx, 8
.qr:
    movzx r8d, byte [r15]
    movzx r9d, byte [r15+1]
    movzx r10d, byte [r15+2]
    movzx r11d, byte [r15+3]
    mov eax, [rsp+64+r8*4]
    mov ebx, [rsp+64+r9*4]
    mov edx, [rsp+64+r10*4]
    mov esi, [rsp+64+r11*4]
    add eax, ebx
    xor esi, eax
    rol esi, 16
    add edx, esi
    xor ebx, edx
    rol ebx, 12
    add eax, ebx
    xor esi, eax
    rol esi, 8
    add edx, esi
    xor ebx, edx
    rol ebx, 7
    mov [rsp+64+r8*4], eax
    mov [rsp+64+r9*4], ebx
    mov [rsp+64+r10*4], edx
    mov [rsp+64+r11*4], esi
    add r15, 4
    dec ecx
    jnz .qr
    dec ebp
    jnz .dr
    xor ecx, ecx
@@:
    mov eax, [rsp+rcx*4]
    add [rsp+64+rcx*4], eax
    inc ecx
    cmp ecx, 16
    jb @b
    mov rdx, r13
    cmp rdx, 64
    jbe @f
    mov edx, 64
@@:
    xor ecx, ecx
@@:
    mov al, [rsp+64+rcx]
    xor [r12+rcx], al
    inc ecx
    cmp rcx, rdx
    jb @b
    add r12, rdx
    sub r13, rdx
    inc r14d
    jmp .block
.done:
    add rsp, 144
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

macro pk_sipround
    add r8, r9
    rol r9, 13
    xor r9, r8
    rol r8, 32
    add r10, r11
    rol r11, 16
    xor r11, r10
    add r8, r11
    rol r11, 21
    xor r11, r8
    add r10, r9
    rol r9, 17
    xor r9, r10
    rol r10, 32
end macro

; pk_sip(rsi = ข้อมูล, rdx = ความยาว, rdi = กุญแจ 16 ไบต์) -> rax = SipHash-2-4 64 บิต
pk_sip:
    push rbx
    mov rax, [rdi]
    mov rbx, [rdi+8]
    mov r8, 0x736f6d6570736575
    xor r8, rax
    mov r9, 0x646f72616e646f6d
    xor r9, rbx
    mov r10, 0x6c7967656e657261
    xor r10, rax
    mov r11, 0x7465646279746573
    xor r11, rbx
    mov rcx, rdx
    shr rcx, 3
    jz .tail
.w:
    mov rax, [rsi]
    xor r11, rax
    pk_sipround
    pk_sipround
    xor r8, rax
    add rsi, 8
    dec rcx
    jnz .w
.tail:
    mov rax, rdx
    shl rax, 56
    mov rcx, rdx
    and ecx, 7
    xor ebx, ebx
.t:
    test ecx, ecx
    jz .fin
    dec ecx
    shl rbx, 8
    movzx edi, byte [rsi+rcx]
    or rbx, rdi
    jmp .t
.fin:
    or rax, rbx
    xor r11, rax
    pk_sipround
    pk_sipround
    xor r8, rax
    xor r10, 0xFF
    pk_sipround
    pk_sipround
    pk_sipround
    pk_sipround
    mov rax, r8
    xor rax, r9
    xor rax, r10
    xor rax, r11
    pop rbx
    ret

