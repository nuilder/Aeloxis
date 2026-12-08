; core_load - in:file : บรรทัด  pub NAME = load("path/file.axis")  ถูกแทนด้วย  pub NAME = { <เนื้อไฟล์> }
;   (กลุ่มแบบ Java: ในไฟล์ที่โหลดมี pub / scr / con / function ได้ -> NAME.x , NAME|f() )  ทำก่อน tokenize ; ซ้อนกันได้
;   core ไม่เปิดไฟล์เอง: ถ้ายังไม่มีไฟล์ใน BLK_FILES -> status 4 ข้อความ  need-src:PATH  host อ่านไฟล์แล้วเรียกใหม่
;   BLK_FILES = ก้อนละ [ความยาว path 8][path][ความยาวข้อมูล 8][ข้อมูล]
;   บรรทัด in:... ในไฟล์ที่โหลดถูกทำเป็นคอมเมนต์ (โปรแกรมหลักเป็นผู้ประกาศ in: เอง)
LD_MAX_EXP = 64

; src_expand : ใช้ [ld_len] เป็นความยาวซอร์สใน src_copy (ลงท้าย 0) ; ปรับ [ld_len] เมื่อขยาย
src_expand:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov dword [ld_n], 0
    mov dword [ld_ex_n], 0
    mov dword [ld_has], 0
    mov qword [ld_zend], 0
    ; มี "in:file" (หรือ in.file) ในซอร์สไหม
    lea rsi, [src_copy]
    mov rcx, [ld_len]
    sub rcx, 6
    jbe .scan_done
.fs:
    cmp word [rsi], 'in'
    jne .fs_n
    cmp byte [rsi+2], ':'
    je .fs_c
    cmp byte [rsi+2], '.'
    jne .fs_n
.fs_c:
    cmp dword [rsi+3], 'file'
    jne .fs_n
    mov dword [ld_has], 1
    jmp .scan_done
.fs_n:
    inc rsi
    dec rcx
    jnz .fs
.scan_done:
    xor r12d, r12d                      ; r12 = ตำแหน่งเริ่มบรรทัด (offset ใน src_copy)
.line:
    cmp r12, [ld_len]
    jae .done
    lea rsi, [src_copy]
    add rsi, r12                        ; rsi = ls
    mov r13, rsi
    lea r14, [src_copy]
    add r14, [ld_len]                   ; r14 = จบซอร์ส
.le:
    cmp r13, r14
    jae .le_e
    cmp byte [r13], 10
    je .le_e
    inc r13
    jmp .le
.le_e:                                  ; r13 = le
    call ld_match                       ; rsi=ls, r13=le -> eax=1 ตรง
    test eax, eax
    jnz .hit
    mov r12, r13
    sub r12, 0
    lea rax, [src_copy]
    sub r12, rax
    inc r12
    jmp .line
.hit:
    cmp dword [ld_has], 0
    jne .has
    lea rsi, [e_load_nofile]
    call core_err_z
    mov edi, 1
    jmp core_abort
.has:
    cmp dword [ld_n], LD_MAX_EXP
    jb .cnt_ok
    lea rsi, [e_load_many]
    call core_err_z
    mov edi, 1
    jmp core_abort
.cnt_ok:
    cmp r12, [ld_zend]                  ; อยู่ในไฟล์ที่เพิ่งแทรก = load ซ้อน (กลุ่มซ้อนกลุ่มยังไม่รองรับ)
    jae .not_nested
    lea rsi, [e_load_nested]
    call core_err_z
    mov edi, 1
    jmp core_abort
.not_nested:
    ; หาไฟล์ใน BLK_FILES
    mov rbx, [core_blk]
    mov r8, [rbx+BLK_FILES]
    mov r9, [rbx+BLK_FILESLEN]
    mov r10, r8
    add r9, r8                          ; r9 = จบก้อนไฟล์
.ff:
    lea rax, [r10+16]
    cmp rax, r9
    ja .miss
    mov rcx, [r10]                      ; ความยาว path
    lea rdx, [r10+8+rcx]
    lea rax, [rdx+8]
    cmp rax, r9
    ja .miss
    cmp rcx, [ld_path_l]
    jne .ff_n
    lea rdi, [r10+8]
    mov rsi, [ld_path_p]
    push rcx
    repe cmpsb
    pop rcx
    jne .ff_n
    mov r15, [rdx]                      ; ความยาวข้อมูล
    lea r8, [rdx+8]                     ; ชี้ข้อมูล
    lea rax, [r8+r15]
    cmp rax, r9
    ja .miss
    jmp .found
.ff_n:
    mov rcx, [r10]
    lea rdx, [r10+8+rcx]
    mov rax, [rdx]
    lea r10, [rdx+8+rax]
    jmp .ff
.miss:
    lea rsi, [ld_need]
    call core_err_z
    mov rsi, [ld_path_p]
    mov rdx, [ld_path_l]
    mov edi, 2
    call core_write
    lea rsi, [ld_nl]
    mov edx, 1
    mov edi, 2
    call core_write
    mov edi, 4
    jmp core_abort
.found:                                 ; r8 = ข้อมูล , r15 = ความยาว
    ; บันทึกตำแหน่งไฟล์ที่แทรก (ไว้แปลงเลขบรรทัดของ error กลับเป็น ไฟล์:บรรทัด)
    mov eax, [ld_ex_n]
    cmp eax, LD_MAX_EXP
    jae .rec_done
    push r8
    push r15
    lea rsi, [src_copy]
    mov rdx, r12
    xor ecx, ecx
.rc_l:
    test rdx, rdx
    jz .rc_e
    cmp byte [rsi], 10
    jne .rc_n
    inc ecx
.rc_n:
    inc rsi
    dec rdx
    jmp .rc_l
.rc_e:
    inc ecx                             ; ecx = เลขบรรทัดของบรรทัด load (ในข้อความรวมตอนนี้)
    mov r10d, ecx
    xor edx, edx                        ; edx = ผลรวม (nl+1) ของที่แทรกก่อนหน้า
    xor edi, edi
.rc_s:
    cmp edi, eax
    jae .rc_sd
    lea rsi, [ld_ex_nl]
    add edx, [rsi+rdi*4]
    inc edx
    inc edi
    jmp .rc_s
.rc_sd:
    lea rsi, [ld_ex_hdr]
    mov [rsi+rax*4], r10d
    sub r10d, edx
    lea rsi, [ld_ex_orig]
    mov [rsi+rax*4], r10d
    ; nl = จำนวน \n ในข้อมูล + 1
    mov rsi, r8
    mov rcx, r15
    xor edx, edx
.rc_c:
    test rcx, rcx
    jz .rc_cd
    cmp byte [rsi], 10
    jne .rc_cn
    inc edx
.rc_cn:
    inc rsi
    dec rcx
    jmp .rc_c
.rc_cd:
    inc edx
    lea rsi, [ld_ex_nl]
    mov [rsi+rax*4], edx
    ; path (ตัดที่ 63 ตัว)
    mov rsi, [ld_path_p]
    mov rcx, [ld_path_l]
    cmp rcx, 63
    jbe .rc_pl
    mov ecx, 63
.rc_pl:
    mov edx, eax
    shl edx, 6
    lea rdi, [ld_ex_path]
    add rdi, rdx
    rep movsb
    mov byte [rdi], 0
    inc dword [ld_ex_n]
    pop r15
    pop r8
.rec_done:
    cmp qword [ld_id_l], 0              ; plain include: header  "# inc\n"  and trailer  "\n#"  (same line count as the group form)
    jne .named_hdr
    lea rdi, [ld_tmp]
    mov dword [rdi], '# in'
    mov word [rdi+4], 'c' + (10 shl 8)
    add rdi, 6
    jmp .hdr_done
.named_hdr:
    ; เก็บ kw/id ลง ld_tmp (บริเวณเดิมจะถูกเขียนทับ)
    lea rdi, [ld_tmp]
    mov rcx, [ld_kw_l]
    mov rsi, [ld_kw_p]
    test rcx, rcx
    jnz .kw_set
    lea rsi, [ld_pubw]
    mov ecx, 3
.kw_set:
    mov r10, rcx                        ; r10 = ความยาว kw
    rep movsb
    mov byte [rdi], 32
    inc rdi
    mov rcx, [ld_id_l]
    mov rsi, [ld_id_p]
    rep movsb
    mov dword [rdi], ' = {'
    mov byte [rdi+4], 10
    add rdi, 5
.hdr_done:
    lea rax, [ld_tmp]
    sub rdi, rax                        ; rdi = ความยาวหัว
    mov r11, rdi                        ; r11 = hdr
    ; delta = hdr + datalen + 2 - (le - ls)
    lea rax, [src_copy]
    mov rcx, r13
    sub rcx, rax                        ; rcx = le offset
    mov rdx, r12                        ; rdx = ls offset
    mov rax, rcx
    sub rax, rdx                        ; (le-ls)
    lea rbx, [r11+r15+2]
    sub rbx, rax                        ; rbx = delta (signed)
    mov rax, [ld_len]
    add rax, rbx
    cmp rax, SRC_MAX - 1
    jb .size_ok
    lea rsi, [e_core_srcbig]
    call core_err_z
    mov edi, 2
    jmp core_abort
.size_ok:
    push r8
    push rax                            ; ความยาวใหม่
    ; เลื่อนส่วนท้าย [le .. len] (รวม 0) ไป le+delta
    lea rsi, [src_copy]
    add rsi, rcx
    mov rdx, [ld_len]
    sub rdx, rcx
    inc rdx                             ; รวม 0
    test rbx, rbx
    jz .moved
    js .fwd
    lea rsi, [rsi+rdx-1]
    lea rdi, [rsi+rbx]
    mov rcx, rdx
    std
    rep movsb
    cld
    jmp .moved
.fwd:
    lea rdi, [rsi+rbx]
    mov rcx, rdx
    rep movsb
.moved:
    pop rax
    pop r8
    mov [ld_len], rax
    ; เขียนหัว + ข้อมูล + "\n}"
    lea rdi, [src_copy]
    add rdi, r12
    lea rsi, [ld_tmp]
    mov rcx, r11
    rep movsb
    mov r14, rdi                        ; r14 = เริ่มข้อมูลที่แทรก
    mov rsi, r8
    mov rcx, r15
    rep movsb
    mov byte [rdi], 10
    mov al, '}'
    cmp qword [ld_id_l], 0
    jne .tr_set
    mov al, '#'
.tr_set:
    mov [rdi+1], al
    ; บรรทัด in:... ในข้อมูลที่แทรก -> คอมเมนต์ (#)
    mov rsi, r14
    lea rdx, [r14+r15]                  ; จบข้อมูล
.nl:
    cmp rsi, rdx
    jae .nl_done
    mov rdi, rsi
.nl_ws:
    cmp rdi, rdx
    jae .nl_done
    cmp byte [rdi], 32
    je .nl_w
    cmp byte [rdi], 9
    jne .nl_t
.nl_w:
    inc rdi
    jmp .nl_ws
.nl_t:
    lea rax, [rdi+3]
    cmp rax, rdx
    ja .nl_skip
    cmp word [rdi], 'in'
    jne .nl_skip
    cmp byte [rdi+2], ':'
    je .nl_c
    cmp byte [rdi+2], '.'
    jne .nl_skip
.nl_c:
    mov byte [rdi], '#'
.nl_skip:
    cmp rsi, rdx
    jae .nl_done
    cmp byte [rsi], 10
    je .nl_nx
    inc rsi
    jmp .nl_skip
.nl_nx:
    inc rsi
    jmp .nl
.nl_done:
    inc dword [ld_n]
    lea rax, [r11+r15+2]
    add rax, r12
    mov [ld_zend], rax
    jmp .line                           ; r12 ไม่เปลี่ยน: อ่านหัวบรรทัดใหม่ แล้วไล่ต่อเข้าไปในไฟล์ที่แทรก (โหลดซ้อน)
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ld_match(rsi = ต้นบรรทัด, r13 = จบบรรทัด) -> eax = 1 ถ้าบรรทัดเป็น  [kw] NAME = load("path") [# ...]
;   ตั้ง ld_kw_p/l (ว่างได้) ld_id_p/l ld_path_p/l  ; รักษา rsi r13
ld_match:
    push rsi
    push rbx
    push r8
    mov qword [ld_kw_l], 0
    call ld_ws
    call ld_word
    test ecx, ecx
    jz .no
    mov r8, rdx                         ; r8 = word1 ptr
    mov ebx, ecx                        ; ebx = len1
    call ld_ws
    cmp rsi, r13
    jae .no
    cmp byte [rsi], '='
    je .one
    mov [ld_kw_p], r8
    movsxd rax, ebx
    mov [ld_kw_l], rax
    cmp ebx, 3
    jne .no
    call ld_word
    test ecx, ecx
    jz .no
    mov r8, rdx
    mov ebx, ecx
    call ld_ws
    cmp rsi, r13
    jae .no
    cmp byte [rsi], '='
    jne .no
.one:
    cmp ebx, 60
    ja .no
    mov [ld_id_p], r8
    movsxd rax, ebx
    mov [ld_id_l], rax
    inc rsi                             ; '='
    call ld_ws
    lea rax, [rsi+4]
    cmp rax, r13
    jae .no
    cmp dword [rsi], 'main'
    je .main_path
    cmp dword [rsi], 'load'
    jne .no
    add rsi, 4
.after_load:
    call ld_ws
    cmp rsi, r13
    jae .no
    cmp byte [rsi], '('
    jne .no
    inc rsi
    call ld_ws
    cmp rsi, r13
    jae .no
    cmp byte [rsi], '"'
    jne .no
    inc rsi
    mov [ld_path_p], rsi
.pl:
    cmp rsi, r13
    jae .no
    cmp byte [rsi], '"'
    je .pe
    inc rsi
    jmp .pl
.pe:
    mov rax, rsi
    sub rax, [ld_path_p]
    jz .no
    mov [ld_path_l], rax
    inc rsi
    call ld_ws
    cmp rsi, r13
    jae .no
    cmp byte [rsi], ')'
    jne .no
    inc rsi
    call ld_ws
    cmp rsi, r13
    jae .yes
    cmp byte [rsi], '#'
    jne .no
    jmp .yes
.main_path:                           ; main:pre:folder:file('axis')  ->  ../folder/file.axis  (main = โฟลเดอร์ของไฟล์นี้ , pre = ถอยหนึ่งโฟลเดอร์)
    add rsi, 4
    lea rdi, [ld_pbuf]
.mp_next:
    cmp rsi, r13
    jae .no
    cmp byte [rsi], ':'
    jne .no
    inc rsi
    call ld_word
    test ecx, ecx
    jz .no
    cmp ecx, 60
    ja .no
    lea rax, [ld_pbuf+900]
    cmp rdi, rax
    ja .no
    cmp rsi, r13
    jae .mp_last
    cmp byte [rsi], ':'
    jne .mp_last
    cmp ecx, 3                          ; โฟลเดอร์ : pre = ..
    jne .mp_dir
    cmp word [rdx], 'pr'
    jne .mp_dir
    cmp byte [rdx+2], 'e'
    jne .mp_dir
    mov word [rdi], '..'
    mov byte [rdi+2], '/'
    add rdi, 3
    jmp .mp_next
.mp_dir:
    mov rax, rsi
    mov rsi, rdx
    rep movsb
    mov byte [rdi], '/'
    inc rdi
    mov rsi, rax
    jmp .mp_next
.mp_last:                               ; ชื่อไฟล์ (ตัวสุดท้าย) ; pre เป็นชื่อไฟล์ไม่ได้
    cmp ecx, 3
    jne .mp_file
    cmp word [rdx], 'pr'
    jne .mp_file
    cmp byte [rdx+2], 'e'
    je .no
.mp_file:
    mov rax, rsi
    mov rsi, rdx
    rep movsb
    mov rsi, rax
    mov byte [rdi], '.'
    inc rdi
    call ld_ws
    cmp rsi, r13
    jae .mp_defext
    cmp byte [rsi], '('
    jne .mp_defext
    inc rsi
    call ld_ws
    cmp rsi, r13
    jae .no
    cmp byte [rsi], 39
    jne .no
    inc rsi
    call ld_word
    test ecx, ecx
    jz .no
    cmp ecx, 12
    ja .no
    mov rax, rsi
    mov rsi, rdx
    rep movsb
    mov rsi, rax
    cmp rsi, r13
    jae .no
    cmp byte [rsi], 39
    jne .no
    inc rsi
    call ld_ws
    cmp rsi, r13
    jae .no
    cmp byte [rsi], ')'
    jne .no
    inc rsi
    jmp .mp_done
.mp_defext:
    mov dword [rdi], 'axis'
    add rdi, 4
.mp_done:
    lea rax, [ld_pbuf]
    sub rdi, rax
    mov [ld_path_l], rdi
    mov [ld_path_p], rax
    call ld_ws
    cmp rsi, r13
    jae .yes
    cmp byte [rsi], '#'
    jne .no
    jmp .yes
.yes:
    mov eax, 1
    jmp .out
.no:
    cmp dword [ld_inc_tried], 0         ; not the  NAME = load(..)  form: try the plain include  load("file")  /  main:dir:file('axis')
    jne .no_final
    mov dword [ld_inc_tried], 1
    mov rsi, [rsp+16]                   ; the line start again
    mov qword [ld_kw_l], 0
    mov qword [ld_id_l], 0
    call ld_ws
    lea rax, [rsi+5]
    cmp rax, r13
    jae .no_final
    cmp dword [rsi], 'main'
    jne .inc_load
    cmp byte [rsi+4], ':'
    jne .no_final
    jmp .main_path
.inc_load:
    cmp dword [rsi], 'load'
    jne .no_final
    add rsi, 4
    jmp .after_load
.no_final:
    xor eax, eax
.out:
    mov dword [ld_inc_tried], 0
    pop r8
    pop rbx
    pop rsi
    ret

; ld_ws : ข้ามช่องว่าง/แท็บ (rsi ขยับ ไม่เกิน r13)
ld_ws:
.l:
    cmp rsi, r13
    jae .r
    cmp byte [rsi], 32
    je .n
    cmp byte [rsi], 9
    jne .r
.n:
    inc rsi
    jmp .l
.r:
    ret

; ld_word : อ่าน [A-Za-z0-9_]+ -> rdx = ต้น , ecx = ความยาว , rsi ขยับ
ld_word:
    mov rdx, rsi
.l:
    cmp rsi, r13
    jae .r
    movzx eax, byte [rsi]
    cmp al, '_'
    je .n
    cmp al, '0'
    jb .r
    cmp al, '9'
    jbe .n
    or al, 32
    cmp al, 'a'
    jb .r
    cmp al, 'z'
    ja .r
.n:
    inc rsi
    jmp .l
.r:
    mov rcx, rsi
    sub rcx, rdx
    ret

; ld_map(eax = เลขบรรทัดในข้อความรวม) -> eax = เลขบรรทัดในไฟล์ที่เกี่ยวข้อง ; [ld_map_k] = index ของไฟล์ที่ load (หรือ -1 = ไฟล์หลัก)
;   รักษา register ทุกตัวยกเว้น eax
ld_map:
    push rcx
    push rdx
    push rsi
    push rdi
    mov dword [ld_map_k], -1
    xor edx, edx                        ; edx = shift
    xor ecx, ecx
.l:
    cmp ecx, [ld_ex_n]
    jae .main
    lea rsi, [ld_ex_hdr]
    mov edi, [rsi+rcx*4]
    cmp eax, edi
    jb .main
    lea rsi, [ld_ex_orig]
    je .hdr
    lea rsi, [ld_ex_nl]
    mov esi, [rsi+rcx*4]
    lea esi, [rdi+rsi]                  ; hdr + nl
    cmp eax, esi
    jbe .file
    inc esi
    cmp eax, esi
    je .hdr
    lea rsi, [ld_ex_nl]
    add edx, [rsi+rcx*4]
    inc edx
    inc ecx
    jmp .l
.hdr:
    lea rsi, [ld_ex_orig]
    mov eax, [rsi+rcx*4]
    jmp .out
.file:
    sub eax, edi
    mov [ld_map_k], ecx
    jmp .out
.main:
    sub eax, edx
.out:
    pop rdi
    pop rsi
    pop rdx
    pop rcx
    ret

; ld_err_file : ถ้าบรรทัด error อยู่ในไฟล์ที่ load -> เขียน " (path)" ต่อท้ายเลขบรรทัด (stderr)
ld_err_file:
    mov eax, [ld_map_k]
    test eax, eax
    js .r
    push rsi
    push rdi
    push rdx
    lea rsi, [ld_sp_open]
    call core_err_z
    mov eax, [ld_map_k]
    shl eax, 6
    lea rsi, [ld_ex_path]
    add rsi, rax
    call core_err_z
    lea rsi, [ld_sp_close]
    call core_err_z
    pop rdx
    pop rdi
    pop rsi
.r:
    ret
