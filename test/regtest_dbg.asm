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

GENERIC_WRITE      = 0x40000000
GENERIC_READ       = 0x80000000
FILE_SHARE_READ    = 0x00000001
OPEN_EXISTING      = 3
CREATE_ALWAYS      = 2
FILE_ATTR_NORMAL   = 0x80
PAGE_READONLY      = 0x02
FILE_MAP_READ      = 0x0004
ZIP_LOCAL_SIG      = 0x04034b50

HKEY_CURRENT_USER  = 0x80000001
KEY_ALL_ACCESS     = 0xF003F
REG_SZ             = 1
REG_EXPAND_SZ      = 2

WM_SETTINGCHANGE   = 0x001A
HWND_BROADCAST     = 0xFFFF
SMTO_ABORTIFHUNG   = 0x0002
SHCNE_ASSOCCHANGED = 0x08000000
SHCNF_IDLIST       = 0x0000


segment readable writeable
ext_key           db 'Software\Classes\.axis',0
progid_name       db 'AeloxisSource',0
progid_cmd_key    db 'Software\Classes\AeloxisSource\shell\open\command',0
cmd_val           db '"C:\Aeloxis\aeloxiside\aeloxis_ide.exe" "%1"',0
ai_icon_key       db 'Software\Classes\AeloxisSource\DefaultIcon',0
prog_desc         db 'Aeloxis Source File',0
val_ctype         db 'Content Type',0
data_ctype        db 'text/plain',0
val_ptype         db 'PerceivedType',0
data_ptype        db 'text',0
legacy_ext2_key   db 'Software\Classes\.aeloxis',0
hExtKey           dq 0
hProgKey          dq 0
hIconKey          dq 0
hCmdKey           dq 0
disposition       dd 0
logo_ico_path     db 'C:\Aeloxis\aeloxis\logo.ico',0
legacy_uninst_key db 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\pasm',0
legacy_ext_key    db 'Software\Classes\.pasm',0
legacy_cmd_key    db 'Software\Classes\PasmSource\shell\open\command',0
legacy_open_key   db 'Software\Classes\PasmSource\shell\open',0
legacy_shell_key  db 'Software\Classes\PasmSource\shell',0
legacy_prog_key   db 'Software\Classes\PasmSource',0
legacy_lnk_name   db '\pasm IDE.lnk',0
uninstall_key     db 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Aeloxis',0
ai_open_key       db 'Software\Classes\AeloxisSource\shell\open',0
ai_shell_key      db 'Software\Classes\AeloxisSource\shell',0
ai_prog_key       db 'Software\Classes\AeloxisSource',0
desktop_lnk_name  db '\Aeloxis IDE.lnk',0
desktop_dir_buf   rb 300
desktop_lnk_path  rb 340
progid_name_len = 13
prog_desc_len = 19
logo_ico_len = 27
cmd_val_len = 46

RegCreateKeyEx dq s_create
RegSetValueEx dq s_set
RegDeleteKey dq s_del
RegCloseKey dq s_ret0
SHChangeNotify dq s_ret0
SHGetSpecialFolderPath dq s_ret0
DeleteFile dq s_ret0
hk_names rq 16
nl_c db 10
dbgp dq 0
segment readable executable
proc setup_file_association
    ; .axis -> ProgID AeloxisSource (+ ชนิดเนื้อหา = text เพื่อให้โปรแกรมอื่นอ่านเป็นข้อความได้)
    invoke RegCreateKeyEx, HKEY_CURRENT_USER, ext_key, 0, 0, \
           REG_OPTION_NON_VOLATILE, KEY_SET_VALUE, 0, hExtKey, disposition
    cmp eax, 0
    jne .skip1
    invoke RegSetValueEx, [hExtKey], 0, 0, REG_SZ, progid_name, progid_name_len+1
    invoke RegSetValueEx, [hExtKey], val_ctype, 0, REG_SZ, data_ctype, 11
    invoke RegSetValueEx, [hExtKey], val_ptype, 0, REG_SZ, data_ptype, 5
    invoke RegCloseKey, [hExtKey]
.skip1:

    ; ProgID: ชื่อที่โชว์ใน Explorer ("Aeloxis Source File")
    invoke RegCreateKeyEx, HKEY_CURRENT_USER, ai_prog_key, 0, 0, \
           REG_OPTION_NON_VOLATILE, KEY_SET_VALUE, 0, hProgKey, disposition
    cmp eax, 0
    jne .skip_prog
    invoke RegSetValueEx, [hProgKey], 0, 0, REG_SZ, prog_desc, prog_desc_len+1
    invoke RegCloseKey, [hProgKey]
.skip_prog:

    ; ไอคอนของไฟล์ .axis
    invoke RegCreateKeyEx, HKEY_CURRENT_USER, ai_icon_key, 0, 0, \
           REG_OPTION_NON_VOLATILE, KEY_SET_VALUE, 0, hIconKey, disposition
    cmp eax, 0
    jne .skip_icon
    invoke RegSetValueEx, [hIconKey], 0, 0, REG_SZ, logo_ico_path, logo_ico_len+1
    invoke RegCloseKey, [hIconKey]
.skip_icon:

    ; ดับเบิลคลิก = เปิดด้วย Aeloxis IDE
    invoke RegCreateKeyEx, HKEY_CURRENT_USER, progid_cmd_key, 0, 0, \
           REG_OPTION_NON_VOLATILE, KEY_SET_VALUE, 0, hCmdKey, disposition
    cmp eax, 0
    jne .skip2
    invoke RegSetValueEx, [hCmdKey], 0, 0, REG_SZ, cmd_val, cmd_val_len+1
    invoke RegCloseKey, [hCmdKey]
.skip2:
    invoke SHChangeNotify, SHCNE_ASSOCCHANGED, SHCNF_IDLIST, 0, 0
    ret
endp
; ---- ล้างของ pasm รุ่นเก่าใน registry + shortcut ----
def_aligned remove_legacy_registry
    push rbx
    invoke RegDeleteKey, HKEY_LOCAL_MACHINE, legacy_uninst_key
    invoke RegDeleteKey, HKEY_CURRENT_USER, legacy_cmd_key
    invoke RegDeleteKey, HKEY_CURRENT_USER, legacy_open_key
    invoke RegDeleteKey, HKEY_CURRENT_USER, legacy_shell_key
    invoke RegDeleteKey, HKEY_CURRENT_USER, legacy_prog_key
    invoke RegDeleteKey, HKEY_CURRENT_USER, legacy_ext_key
    invoke RegDeleteKey, HKEY_CURRENT_USER, legacy_ext2_key
    invoke SHGetSpecialFolderPath, 0, desktop_dir_buf, 0x10, 0
    test eax, eax
    jz .no_desk
    lea rsi, [legacy_lnk_name]
    call build_desktop_path
    invoke DeleteFile, desktop_lnk_path
.no_desk:
    pop rbx
    ret

; ---- ล้าง registry/shortcut ของ Aeloxis (ตอนถอนการติดตั้ง) ----
def_aligned remove_aeloxis_registry
    push rbx
    invoke RegDeleteKey, HKEY_LOCAL_MACHINE, uninstall_key
    invoke RegDeleteKey, HKEY_CURRENT_USER, progid_cmd_key
    invoke RegDeleteKey, HKEY_CURRENT_USER, ai_open_key
    invoke RegDeleteKey, HKEY_CURRENT_USER, ai_shell_key
    invoke RegDeleteKey, HKEY_CURRENT_USER, ai_icon_key
    invoke RegDeleteKey, HKEY_CURRENT_USER, ai_prog_key
    invoke RegDeleteKey, HKEY_CURRENT_USER, ext_key
    invoke SHGetSpecialFolderPath, 0, desktop_dir_buf, 0x10, 0
    test eax, eax
    jz .no_desk
    lea rsi, [desktop_lnk_name]
    call build_desktop_path
    invoke DeleteFile, desktop_lnk_path
.no_desk:
    pop rbx
    ret


build_desktop_path: ret
macro chk_align
    lea rax,[rsp+8]
    test al,15
    jz @f
    ud2
@@:
end macro
pstr:   ; rsi = zstr
    push rdi
    push rdx
    mov rdx,rsi
    xor ecx,ecx
.l: cmp byte [rdx+rcx],0
    je .w
    inc ecx
    jmp .l
.w: mov edi,1
    mov edx,ecx
    mov eax,1
    syscall
    pop rdx
    pop rdi
    ret
pnl: push rsi
    lea rsi,[nl_c]
    mov edx,1
    mov edi,1
    mov eax,1
    syscall
    pop rsi
    ret
s_ret0: chk_align
    xor eax,eax
    ret
s_create:
    chk_align
    push rsi
    push rdi
    push rdx
    mov rsi,rdx
    call pstr
    call pnl
    pop rdx
    mov rax,[rsp+8+8*3+64-8]   ; phkResult (8th arg), adjusted for 3 pushes
    mov [rax],rdx
    xor eax,eax
    pop rdi
    pop rsi
    ret
s_set:
    chk_align
    push rsi
    push rdi
    push rbx
    mov rbx,r8
    mov rsi,rcx          ; key = ptr to subkey string
    ; value name
    test rdx,rdx
    jz .def
    mov rsi,rdx
    call pstr
    jmp .eq
.def: mov rsi,[rsp]      ; dummy
    lea rsi,[defn]
    call pstr
.eq: lea rsi,[eqs]
    call pstr
    mov rsi,[rsp+8*3+8+32]   ; lpData (5th arg)
    mov rax,rsi
    mov [dbgp],rax
    call pstr
    call pnl
    pop rbx
    pop rdi
    pop rsi
    xor eax,eax
    ret
defn db '(default)',0
eqs db ' = ',0
s_del:
    chk_align
    push rsi
    push rdi
    lea rsi,[delp]
    call pstr
    mov rsi,rdx
    call pstr
    call pnl
    pop rdi
    pop rsi
    xor eax,eax
    ret
delp db 'DEL ',0
boot:
    and rsp,-16
    sub rsp,32
    call setup_file_association
    lea rsi,[sep]
    call pstr
    call remove_aeloxis_registry
    call remove_legacy_registry
    mov eax,60
    xor edi,edi
    syscall
sep db '--- uninstall ---',10,0
