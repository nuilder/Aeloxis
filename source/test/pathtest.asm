include 'fasm2.inc'
format ELF64 executable 3
entry go
segment readable writeable
; ---- environment setup ----
env_key           db 'Environment',0
key_include       db 'INCLUDE',0
key_home          db 'AELOXIS_HOME',0
val_home          db 'C:\Aeloxis',0
val_home_len      = $ - val_home - 1
key_path          db 'Path',0
key_path_backup   db 'AeloxisPathBackup',0
add_str           db 'C:\Aeloxis\aeloxis;C:\Aeloxis\aeloxiside',0
our_prefix        db 'C:\Aeloxis',0
val_include_old   db 'C:\Aeloxis\aeloxis\include',0
path_read_buf     rb 16384
path_new_buf      rb 16384
hEnvKey           dq 0
disposition       dd 0
vtype             dd 0
cbData            dd 0
orig_cb           dd 0
env_mode          dd 0            ; 0 = install, 1 = uninstall
sm_result         dq 0
path_new_len      dd 0

; ---- ของ pasm รุ่นเก่า (ก่อนเปลี่ยนชื่อเป็น Aeloxis) - ล้างให้หมดตอนติดตั้ง ----
legacy_root       db 'C:\Pasm',0
legacy_marker1    db 'C:\Pasm\pasm\fasmg.exe',0
legacy_marker2    db 'C:\Pasm\pasmide\pasm_ide.exe',0
legacy_include    db 'C:\Pasm\pasm\include',0
legacy_uninst_key db 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\pasm',0
legacy_ext_key    db 'Software\Classes\.pasm',0
legacy_cmd_key    db 'Software\Classes\PasmSource\shell\open\command',0
legacy_open_key   db 'Software\Classes\PasmSource\shell\open',0
legacy_shell_key  db 'Software\Classes\PasmSource\shell',0
legacy_prog_key   db 'Software\Classes\PasmSource',0
legacy_lnk_name   db '\pasm IDE.lnk',0

; ---- key ของ Aeloxis เอง (ใช้ตอนถอนการติดตั้ง) ----
ai_open_key       db 'Software\Classes\AeloxisSource\shell\open',0
ai_shell_key      db 'Software\Classes\AeloxisSource\shell',0
ai_prog_key       db 'Software\Classes\AeloxisSource',0

ide_class         db 'AeloxisIdeWindowClass',0
arg_uninstall     db '/uninstall',0
uninstall_exe_path db 'C:\Aeloxis\uninstall.exe',0
cmd_rmdir         db 'cmd.exe /c ping 127.0.0.1 -n 3 >nul & rmdir /s /q C:\Aeloxis',0
self_path_buf     rb 300
desktop_dir_buf   rb 300

msg_inside        db 'Run setup from a folder OUTSIDE C:\Aeloxis', 13,10, \
                     '(it would delete its own payload.zip).', 13,10, \
                     'Copy both files to e.g. your Downloads folder and retry.', 0
msg_stuck         db 'Could not fully remove the old installation (files in use).', 13,10, \
                     'Close every Aeloxis program / terminal in C:\Aeloxis and run setup again.', 13,10, \
                     'The new version was NOT installed (Path/registry were not touched).', 0
msg_log_stuck     db 'Old install could not be fully removed -> aborting before install (Path/registry untouched)',0
msg_log_removing  db 'Removing: ',0
msg_uninst_confirm db 'Remove Aeloxis completely?', 13,10, 13,10, \
                     '  - delete C:\Aeloxis', 13,10, \
                     '  - remove its Path entries, AELOXIS_HOME, .aeloxis association,', 13,10, \
                     '    Apps list entry and desktop shortcut', 13,10, 13,10, \
                     'Other programs and your own files are not touched.', 0
msg_uninst_done   db 'Aeloxis was removed.', 13,10, \
                     'Open a new terminal for the Path change to take effect.', 0


inbuf rb 32
segment readable executable
; prefix_ci(rbx = string, rsi = prefix) -> eax = 1 ถ้า string ขึ้นต้นด้วย prefix (ไม่สนตัวพิมพ์)
; และตามด้วย '\' / ';' / จบ string  (กัน C:\AeloxisXYZ ถูกนับว่าเป็นของเรา)
prefix_ci:
    xor r8d, r8d
.l:
    mov al, [rsi+r8]
    test al, al
    jz .end_prefix
    mov cl, [rbx+r8]
    or al, 0x20
    or cl, 0x20
    cmp al, cl
    jne .no
    inc r8d
    jmp .l
.end_prefix:
    mov al, [rbx+r8]
    test al, al
    jz .yes
    cmp al, '\'
    je .yes
    cmp al, ';'
    je .yes
.no:
    xor eax, eax
    ret
.yes:
    mov eax, 1
    ret

; path_rebuild: path_read_buf -> path_new_buf
;   ตัด entry ของ Aeloxis/Pasm เดิมออกทุกอัน (รวมที่ซ้ำ) แล้วถ้า env_mode=0 เติมชุดใหม่ 1 ชุด
;   -> ติดตั้งกี่รอบ Path ก็มีของเราแค่ชุดเดียว
path_rebuild:
    push rbx
    push rsi
    push rdi
    lea rsi, [path_read_buf]
    lea rdi, [path_new_buf]
.next_tok:
    mov rbx, rsi
.find_end:
    mov al, [rsi]
    test al, al
    jz .tok_end
    cmp al, ';'
    je .tok_end
    inc rsi
    jmp .find_end
.tok_end:
    cmp rsi, rbx
    je .after_tok
    push rsi
    lea rsi, [our_prefix]
    call prefix_ci
    pop rsi
    test eax, eax
    jnz .after_tok
    push rsi
    lea rsi, [legacy_root]
    call prefix_ci
    pop rsi
    test eax, eax
    jnz .after_tok
    lea rax, [path_new_buf]
    cmp rdi, rax
    je .nosemi
    mov byte [rdi], ';'
    inc rdi
.nosemi:
    mov rcx, rsi
    sub rcx, rbx
    push rsi
    mov rsi, rbx
    rep movsb
    pop rsi
.after_tok:
    cmp byte [rsi], 0
    je .done_tokens
    inc rsi
    jmp .next_tok
.done_tokens:
    cmp dword [env_mode], 0
    jne .finish
    lea rax, [path_new_buf]
    cmp rdi, rax
    je .nosemi2
    mov byte [rdi], ';'
    inc rdi
.nosemi2:
    lea rsi, [add_str]
.add:
    mov al, [rsi]
    test al, al
    jz .finish
    mov [rdi], al
    inc rsi
    inc rdi
    jmp .add
.finish:
    mov byte [rdi], 0
    lea rax, [path_new_buf]
    mov rcx, rdi
    sub rcx, rax
    inc ecx
    mov [path_new_len], ecx
    pop rdi
    pop rsi
    pop rbx
    ret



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

; str_contains(rsi=haystack, rdi=needle) -> eax = 1 ถ้าเจอ needle ใน haystack
str_contains:
    push rbx
    push rsi
    push rdi
    mov r10, rdi              ; เก็บจุดเริ่มของ needle ไว้ตั้งต้นใหม่ทุกรอบ outer
.outer:
    mov al, [rsi]
    test al, al
    jz .not_found
    mov rbx, rsi
    mov rdi, r10
.inner:
    mov cl, [rdi]
    test cl, cl
    jz .found
    mov ch, [rbx]
    cmp cl, ch
    jne .advance_outer
    inc rbx
    inc rdi
    jmp .inner
.advance_outer:
    inc rsi
    jmp .outer
.found:
    pop rdi
    pop rsi
    pop rbx
    mov eax, 1
    ret
.not_found:
    pop rdi
    pop rsi
    pop rbx
    xor eax, eax
    ret


go:
    mov rax,[rsp+16]        ; argv[1] = file
    mov rdi,rax
    mov eax,2
    xor esi,esi
    xor edx,edx
    syscall
    mov r15,rax
    xor eax,eax
    mov rdi,r15
    lea rsi,[path_read_buf]
    mov edx,16000
    syscall
    mov byte [path_read_buf+rax],0
    mov rax,[rsp+24]        ; argv[2] = mode digit
    movzx eax, byte [rax]
    sub eax,'0'
    mov [env_mode],eax
    call path_rebuild
    mov eax,1
    mov edi,1
    lea rsi,[path_new_buf]
    mov edx,[path_new_len]
    dec edx
    syscall
    mov eax,60
    xor edi,edi
    syscall
