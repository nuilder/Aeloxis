include 'fasm2.inc'
include 'win64a.inc'
format ELF64 executable 3
entry boot
macro def_aligned? name
    name:
        push rbp
        mov rbp, rsp
        and rsp, -16
        call .body
        leave
        ret
    .body:
end macro

segment readable writeable
sandbox rb 512
sandbox_len dd 0
tmp_host rb 1024
slots rb 64*10000
slot_used rb 64
stat_buf rb 256
install_root      db 'C:\Aeloxis',0
star_suffix       db '\*',0
dot_name          db '.',0
dotdot_name       db '..',0
msg_log_removing  db 'Removing: ',0
legacy_root       db 'C:\Pasm',0
legacy_marker1    db 'C:\Pasm\pasm\fasmg.exe',0
legacy_marker2    db 'C:\Pasm\pasmide\pasm_ide.exe',0
legacy_uninst_key db 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\pasm',0
legacy_ext_key    db 'Software\Classes\.pasm',0
legacy_cmd_key    db 'Software\Classes\PasmSource\shell\open\command',0
legacy_open_key   db 'Software\Classes\PasmSource\shell\open',0
legacy_shell_key  db 'Software\Classes\PasmSource\shell',0
legacy_prog_key   db 'Software\Classes\PasmSource',0
legacy_lnk_name   db '\pasm IDE.lnk',0
uninstall_key     db 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Aeloxis',0
desktop_dir_buf   rb 300
desktop_lnk_path  rb 340

GetFileAttributes dq s_GetFileAttributes
FindFirstFile dq s_FindFirst
FindNextFile dq s_FindNext
FindClose dq s_FindClose
DeleteFile dq s_DeleteFile
RemoveDirectory dq s_RemoveDirectory
SetFileAttributes dq s_SetFileAttributes
RegDeleteKey dq s_Ret1
SHGetSpecialFolderPath dq s_Ret0
; install_root_len for delete_dir (unused)
segment readable executable
; ---- remove_tree_if_exists(rcx = path) ----
def_aligned remove_tree_if_exists
    push rbx
    mov rbx, rcx
    invoke GetFileAttributes, rbx
    cmp eax, -1
    je .none
    test eax, FILE_ATTRIBUTE_DIRECTORY
    jz .none
    test eax, 0x400
    jnz .reparse
    lea rcx, [msg_log_removing]
    call write_log_str
    mov rcx, rbx
    call write_log_line
    mov rcx, rbx
    call delete_dir_recursive
.reparse:
    invoke RemoveDirectory, rbx
.none:
    pop rbx
    ret

; ---- ล้างของ pasm รุ่นเก่าใน registry + shortcut ----
def_aligned remove_legacy_registry
    push rbx
    invoke RegDeleteKey, HKEY_LOCAL_MACHINE, legacy_uninst_key
    invoke RegDeleteKey, HKEY_CURRENT_USER, legacy_cmd_key
    invoke RegDeleteKey, HKEY_CURRENT_USER, legacy_open_key
    invoke RegDeleteKey, HKEY_CURRENT_USER, legacy_shell_key
    invoke RegDeleteKey, HKEY_CURRENT_USER, legacy_prog_key
    invoke RegDeleteKey, HKEY_CURRENT_USER, legacy_ext_key
    invoke SHGetSpecialFolderPath, 0, desktop_dir_buf, 0x10, 0
    test eax, eax
    jz .no_desk
    lea rsi, [legacy_lnk_name]
    call build_desktop_path
    invoke DeleteFile, desktop_lnk_path
.no_desk:
    pop rbx
    ret

; ---- ลบ C:\Aeloxis เดิม + pasm รุ่นเก่า (เฉพาะถ้าเจอไฟล์ของเราจริง) ----
def_aligned remove_old_install
    push rbx
    lea rcx, [install_root]
    call remove_tree_if_exists
    invoke GetFileAttributes, legacy_marker1
    cmp eax, -1
    jne .legacy_yes
    invoke GetFileAttributes, legacy_marker2
    cmp eax, -1
    je .legacy_no
.legacy_yes:
    lea rcx, [legacy_root]
    call remove_tree_if_exists
.legacy_no:
    call remove_legacy_registry
    pop rbx
    ret

build_desktop_path:
    ret
def_aligned delete_dir_recursive
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 1024

    mov rbx, rcx              ; rbx = dirpath (ชั้นนี้)
    lea r12, [rsp+0]          ; r12 = search_pattern buffer (300 bytes)
    lea r13, [rsp+300]        ; r13 = child_path buffer (300 bytes)
    lea r15, [rsp+600]        ; r15 = WIN32_FIND_DATA struct (364 bytes)

    ; search_pattern = dirpath + '\*' + 0
    mov rdi, r12
    mov rsi, rbx
.build_pattern:
    lodsb
    stosb
    test al, al
    jnz .build_pattern
    dec rdi
    lea rsi, [star_suffix]
.append_star:
    lodsb
    stosb
    test al, al
    jnz .append_star

    invoke FindFirstFile, r12, r15
    cmp rax, INVALID_HANDLE_VALUE
    je .rd_done
    mov r14, rax               ; r14 = find handle

.rd_loop:
    lea rsi, [r15+44]          ; cFileName
    lea rdi, [dot_name]
    call str_eq
    cmp eax, 1
    je .rd_next

    lea rsi, [r15+44]
    lea rdi, [dotdot_name]
    call str_eq
    cmp eax, 1
    je .rd_next

    ; child_path = dirpath + '\' + filename
    mov rdi, r13
    mov rsi, rbx
.cp_copy_dir:
    lodsb
    stosb
    test al, al
    jnz .cp_copy_dir
    dec rdi
    mov byte [rdi], '\'
    inc rdi
    lea rsi, [r15+44]
.cp_copy_name:
    lodsb
    stosb
    test al, al
    jnz .cp_copy_name

    mov eax, [r15]             ; dwFileAttributes
    test eax, 0x400            ; REPARSE_POINT (junction/symlink) -> ลบตัวลิงก์เอง ห้ามตามเข้าไป
    jz .rd_not_link
    test eax, FILE_ATTRIBUTE_DIRECTORY
    jz .rd_is_file
    invoke RemoveDirectory, r13
    jmp .rd_next
.rd_not_link:
    test eax, FILE_ATTRIBUTE_DIRECTORY
    jz .rd_is_file

    invoke SetFileAttributes, r13, FILE_ATTRIBUTE_NORMAL
    mov rcx, r13
    call delete_dir_recursive
    invoke RemoveDirectory, r13
    jmp .rd_next

.rd_is_file:
    invoke SetFileAttributes, r13, FILE_ATTRIBUTE_NORMAL
    invoke DeleteFile, r13

.rd_next:
    invoke FindNextFile, r14, r15
    test eax, eax
    jnz .rd_loop

    invoke FindClose, r14

.rd_done:
    add rsp, 1024
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret

; str_eq(rsi=str1, rdi=str2) -> eax = 1 ถ้าเท่ากัน, 0 ถ้าไม่
str_eq:
.loop:
    mov al, [rsi]
    mov ah, [rdi]
    cmp al, ah
    jne .not_equal
    test al, al
    jz .equal
    inc rsi
    inc rdi
    jmp .loop
.equal:
    mov eax, 1
    ret
.not_equal:
    xor eax, eax
    ret


macro chk_align
    lea rax,[rsp+8]
    test al,15
    jz @f
    ud2
@@:
end macro

; tr_path(rcx=winpath) -> rax = tmp_host  ("C:\a\b" -> "<sandbox>/a/b")
tr_path:
    push rsi
    push rdi
    lea rdi,[tmp_host]
    lea rsi,[sandbox]
.c: lodsb
    test al,al
    jz .d
    stosb
    jmp .c
.d: mov rsi,rcx
    cmp byte [rsi+1],':'
    jne .p
    add rsi,2
.p: lodsb
    cmp al,'\'
    jne .q
    mov al,'/'
.q: stosb
    test al,al
    jnz .p
    lea rax,[tmp_host]
    pop rdi
    pop rsi
    ret

lstat_path:     ; rcx=winpath -> rax = st_mode or -1
    chk_align_noop:
    push rsi
    push rdi
    call tr_path
    mov rdi,rax
    lea rsi,[stat_buf]
    mov eax,6              ; lstat
    syscall
    test rax,rax
    js .bad
    mov eax, dword [stat_buf+24]
    and eax,0xF000
    jmp .o
.bad: mov rax,-1
.o: pop rdi
    pop rsi
    ret

s_Ret0: chk_align
    xor eax,eax
    ret
s_Ret1: chk_align
    mov eax,1
    ret
s_SetFileAttributes: chk_align
    mov eax,1
    ret
s_GetFileAttributes:
    chk_align
    call lstat_path
    cmp rax,-1
    je .r
    cmp eax,0x4000
    jne .nd
    mov eax,0x10
    ret
.nd: cmp eax,0xA000
    jne .f
    mov eax,0x410
    ret
.f: mov eax,0x20
    ret
.r: mov eax,-1
    ret
s_DeleteFile:
    chk_align
    push rsi
    push rdi
    call tr_path
    mov rdi,rax
    mov eax,87
    syscall
    pop rdi
    pop rsi
    test rax,rax
    setz al
    movzx eax,al
    ret
s_RemoveDirectory:
    chk_align
    push rsi
    push rdi
    push rbx
    mov rbx,rcx
    call lstat_path
    cmp eax,0xA000
    je .link
    mov rcx,rbx
    call tr_path
    mov rdi,rax
    mov eax,84            ; rmdir
    syscall
    jmp .e
.link:
    mov rcx,rbx
    call tr_path
    mov rdi,rax
    mov eax,87            ; unlink symlink (never follow)
    syscall
.e: pop rbx
    pop rdi
    pop rsi
    test rax,rax
    setz al
    movzx eax,al
    ret

; ---- directory enumeration: slot = 10000 bytes: [0]=fd(8) [8]=len(8) [16]=pos(8) [24..]=buf(9900)
s_FindFirst:
    chk_align
    push rbx
    push rsi
    push rdi
    push r12
    mov r12,rdx            ; find_data
    ; strip trailing "\*" : copy to tmp then cut
    mov rbx,rcx
    call tr_path
    ; cut last 2 chars (/*)
    mov rdi,rax
    xor ecx,ecx
.l: cmp byte [rdi+rcx],0
    je .le
    inc ecx
    jmp .l
.le: mov byte [rdi+rcx-2],0
    mov eax,2              ; open O_RDONLY|O_DIRECTORY
    mov esi,0x10000
    xor edx,edx
    syscall
    test rax,rax
    js .fail
    ; find a free slot
    xor ecx,ecx
.s: lea rdx,[slot_used]
    cmp byte [rdx+rcx],0
    je .got
    inc ecx
    cmp ecx,64
    jb .s
    ud2
.got: mov byte [rdx+rcx],1
    imul rbx,rcx,10000
    lea rdx,[slots]
    add rbx,rdx
    mov [rbx],rax
    mov rdi,rax
    lea rsi,[rbx+24]
    mov edx,9900
    mov eax,217            ; getdents64
    syscall
    test rax,rax
    js .fail
    mov [rbx+8],rax
    mov qword [rbx+16],0
    ; handle = slot ptr
    mov rcx,rbx
    mov rdx,r12
    call fill_entry
    test eax,eax
    jz .fail
    mov rax,rbx
    jmp .out
.fail: mov rax,-1
.out: pop r12
    pop rdi
    pop rsi
    pop rbx
    ret

; fill_entry(rcx=slot, rdx=find_data) -> eax=1 if filled, 0 if no more
fill_entry:
    push rbx
    push rsi
    push rdi
    mov rbx,rcx
    mov rax,[rbx+16]
    cmp rax,[rbx+8]
    jae .none
    lea rsi,[rbx+24+rax]
    movzx ecx,word [rsi+16]       ; d_reclen
    add qword [rbx+16],rcx
    lea rsi,[rsi+19]              ; d_name
    ; name -> find_data+44
    lea rdi,[rdx+44]
    push rsi
.cp: lodsb
    stosb
    test al,al
    jnz .cp
    pop rsi
    ; attrs via fstatat(dirfd, name, &st, AT_SYMLINK_NOFOLLOW=0x100)
    push rdx
    mov rdi,[rbx]
    lea rdx,[stat_buf]
    mov r10d,0x100
    mov eax,262
    syscall
    pop rdx
    mov ecx,0x20
    mov eax, dword [stat_buf+24]
    and eax,0xF000
    cmp eax,0x4000
    jne .nd
    mov ecx,0x10
.nd: cmp eax,0xA000
    jne .st
    mov ecx,0x410
.st: mov [rdx],ecx
    mov eax,1
    jmp .o
.none: xor eax,eax
.o: pop rdi
    pop rsi
    pop rbx
    ret
s_FindNext:
    chk_align
    mov rax,rcx
    call fill_entry_wrap
    ret
fill_entry_wrap:
    ; rcx=slot rdx=find_data already
    jmp fill_entry
s_FindClose:
    chk_align
    push rsi
    push rdi
    mov rdi,[rcx]
    mov eax,3
    push rcx
    syscall
    pop rcx
    lea rdx,[slots]
    mov rax,rcx
    sub rax,rdx
    xor edx,edx
    mov ecx,10000
    div rcx
    lea rdx,[slot_used]
    mov byte [rdx+rax],0
    pop rdi
    pop rsi
    mov eax,1
    ret

; log stubs
def_aligned write_log_str
    mov rsi,rcx
    xor edx,edx
.l: cmp byte [rsi+rdx],0
    je .w
    inc edx
    jmp .l
.w: mov edi,1
    mov eax,1
    syscall
    ret
def_aligned write_log_line
    call write_log_str
    lea rcx,[nlz]
    jmp write_log_str
nlz db 10,0

boot:
    mov rax,[rsp+16]            ; argv[1] sandbox root
    lea rdi,[sandbox]
    mov rsi,rax
.c: lodsb
    stosb
    test al,al
    jnz .c
    and rsp,-16
    sub rsp,8
    call remove_old_install
    mov eax,60
    xor edi,edi
    syscall
