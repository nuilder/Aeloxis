include 'fasm2.inc'
include 'win64a.inc'

; def_aligned: ทางเข้าที่จัด stack ให้ลงตัว 16 ไบต์ (กติกา Win64) ไม่ว่าผู้เรียกจะเป็นใคร
; แล้วค่อยเรียกตัวจริง (.body) ด้วยสถานะเหมือนถูก call จากจุดที่จัดแนวแล้ว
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

format ELF64 executable 3
entry start

; ---------------------------------------------------------------
; aeloxis-setup.exe : แกะ payload.zip (ที่วางอยู่ข้าง exe ตัวนี้) ไปที่ C:\Aeloxis
;   - aeloxis\fasmg.exe        (FASM2 assembler engine)
;   - include\...          (fasm2 compat layer + WinAPI headers)
;   - aeloxiside\aeloxis_ide.exe     (Aeloxis IDE เขียนด้วย fasm ล้วน)
;   - aeloxis\aeloxisc.exe  (Aeloxis engine)
;
; เปลี่ยนจากรุ่นก่อน (ที่ฝัง payload.bin แบบ format เองไว้ในตัว exe เลย) มาเป็น
; ไฟล์ .zip มาตรฐานแยกอยู่ข้างนอก เพราะ exe เดี่ยวที่ฝัง exe อื่นซ้อนข้างในโดน
; Windows Defender ตีเป็น dropper/trojan (heuristic) ทุกรอบที่ build ใหม่
; -> ใช้ zip จริง (STORED ไม่บีบอัด กัน implement DEFLATE เอง) ให้ดูเป็นมาตรฐาน
;    แล้วให้ตัว exe (เล็กลงมาก ไม่มี payload ฝังในตัวเองแล้ว) อ่าน zip นั้นแทน
;
; zip local file header (ยืนยัน byte layout จริงแล้วว่าทุก entry method=0,
; extra_len=0 เพราะ zip นี้สร้างด้วย python zipfile ZIP_STORED เอง):
;   offset 0  : signature 0x04034b50 (4 bytes)
;   offset 8  : compression method (2 bytes) - ต้องเป็น 0 (stored)
;   offset 18 : compressed size (4 bytes) - เท่ากับ uncompressed เพราะ stored
;   offset 26 : filename length (2 bytes)
;   offset 28 : extra field length (2 bytes)
;   offset 30 : filename (n bytes, ใช้ '/' คั่น -> แปลงเป็น '\' ตอนคัดลอก)
;   offset 30+n+m : file data (compressed_size bytes)
; วนอ่านไปเรื่อย ๆ จนกว่า signature จะไม่ใช่ 0x04034b50 (แปลว่าเจอ central
; directory แล้ว = จบไฟล์)
; ---------------------------------------------------------------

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

install_root      db 'C:\Aeloxis',0
install_root_len  = $ - install_root - 1

path_buf          rb 1024
name_buf          rb 512

msg_title         db 'aeloxis-setup',0
msg_confirm       db 'This will install Aeloxis to C:\Aeloxis', 13,10, \
                     '(Aeloxis engine, FASM2, headers, native IDE)', 13,10, 13,10, \
                     'It will also modify:', 13,10, \
                     '  - Registry: INCLUDE / Path env vars (HKCU\Environment)', 13,10, \
                     '  - Registry: .aeloxis file association (HKCU\Software\Classes)', 13,10, 13,10, \
                     'If C:\Aeloxis (or an old C:\Pasm install) exists, it will be', 13,10, \
                     'DELETED and replaced - never installed twice.', 13,10, \
                     'Path is edited safely (original saved as AeloxisPathBackup).', 13,10, 13,10, \
                     'Continue with install?', 0
msg_done          db 'Installed to C:\Aeloxis', 13,10, \
                     '  aeloxis\fasmg.exe       - FASM2 engine', 13,10, \
                     '  aeloxis\include\        - headers', 13,10, \
                     '  aeloxiside\aeloxis_ide.exe - native IDE', 13,10, \
                     '  aeloxis\aeloxisc.exe  - Aeloxis engine', 13,10, 13,10, \
                     'Environment (INCLUDE, Path) and .aeloxis file', 13,10, \
                     'association updated. Open a new terminal', 13,10, \
                     '(or log off/on) for it to fully take effect.', 13,10, 13,10, \
                     'Full log written to: %TEMP%\aeloxis-setup.log', 0
msg_fail          db 'Install failed (could not create a file or folder)', 0

bytes_written     dq 0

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
msg_stuck         db 'Could not remove the old installation (files in use).', 13,10, \
                     'Close every Aeloxis program / terminal in C:\Aeloxis and run setup again.', 13,10, \
                     'Nothing was changed.', 0
msg_log_stuck     db 'Old install could not be fully removed -> aborting (nothing changed)',0
msg_log_removing  db 'Removing: ',0
msg_uninst_confirm db 'Remove Aeloxis completely?', 13,10, 13,10, \
                     '  - delete C:\Aeloxis', 13,10, \
                     '  - remove its Path entries, AELOXIS_HOME, .aeloxis association,', 13,10, \
                     '    Apps list entry and desktop shortcut', 13,10, 13,10, \
                     'Other programs and your own files are not touched.', 0
msg_uninst_done   db 'Aeloxis was removed.', 13,10, \
                     'Open a new terminal for the Path change to take effect.', 0

; ---- file association ----
ext_key           db 'Software\Classes\.aeloxis',0
progid_name       db 'AeloxisSource',0
progid_name_len   = $ - progid_name - 1
progid_cmd_key    db 'Software\Classes\AeloxisSource\shell\open\command',0
cmd_val           db '"C:\Aeloxis\aeloxiside\aeloxis_ide.exe" "%1"',0
cmd_val_len       = $ - cmd_val - 1
hExtKey           dq 0
hCmdKey           dq 0

; ---- clean reinstall: ลบ C:\Aeloxis เก่าทิ้งก่อน (ถ้ามี) ----
star_suffix       db '\*',0
dot_name          db '.',0
dotdot_name       db '..',0

; ---- ข้อความสรุปคำสั่งที่ติดตั้งให้ (โชว์ตอนจบ) ----
msg_commands      db 'Available commands / tools after install:', 13,10, 13,10, \
                     '  C:\Aeloxis\aeloxis\fasmg.exe <file.asm> <out.exe>', 13,10, \
                     '        - compile fasm2 source to a Windows exe', 13,10, 13,10, \
                     '  C:\Aeloxis\aeloxiside\aeloxis_ide.exe', 13,10, \
                     '        - open the native Aeloxis IDE', 13,10, 13,10, \
                     '  C:\Aeloxis\aeloxis\build-bin.bat <file.aeloxis>', 13,10, \
                     '        - compile an .aeloxis source file to a raw .bin', 13,10, 13,10, \
                     '  C:\Aeloxis\aeloxis\aeloxisc.exe -S <file.aeloxis>', 13,10, \
                     '        - print the generated assembly', 13,10, 13,10, \
                     '  double-click a .aeloxis file -> opens in Aeloxis IDE', 13,10, 13,10, \
                     '  Full install log: %TEMP%\aeloxis-setup.log', 0

; ---- log file (%TEMP%\aeloxis-setup.log) - เพราะ GUI app ไม่มี console ให้ดู ----
temp_path_buf     rb 300
log_path_buf      rb 340
log_name          db 'aeloxis-setup.log',0
hLog              dq 0
hConsole          dq 0
crlf              db 13,10,0
msg_dir_prefix    db 'DIR : ',0
msg_file_prefix   db 'FILE: ',0
msg_ok            db ' : OK',0
msg_fail_txt      db ' : FAILED',0
msg_log_start     db '=== aeloxis-setup starting ===',0
msg_log_oldfound  db 'Existing C:\Aeloxis found -> deleting for clean reinstall...',0
msg_log_oldnone   db 'No existing C:\Aeloxis -> fresh install',0
msg_log_rootmade  db 'Root folder C:\Aeloxis created (or already existed)',0
msg_log_extdone   db '=== extraction finished ===',0
msg_log_envstart  db 'Setting up environment (INCLUDE / Path)...',0
msg_log_envdone   db 'Environment setup done',0
msg_log_assocstart db 'Setting up .aeloxis file association...',0
msg_log_assocdone db 'File association setup done',0
msg_log_alldone   db '=== ALL DONE ===',0

; ---- ถาม Y/N เรื่อง shortcut ผ่าน console ----
msg_ask_shortcut  db 13,10,'Create a desktop shortcut for Aeloxis IDE? (Y/N): ',0
answer_buf        rb 8
chars_read        dd 0
msg_shortcut_yes  db 13,10,'Creating desktop shortcut...',13,10,0
msg_shortcut_no   db 13,10,'Skipping shortcut.',13,10,0
msg_shortcut_done db 'Shortcut created on Desktop.',13,10,0
msg_shortcut_fail db 'Could not create shortcut (non-fatal, continuing).',13,10,0

; ---- path ที่ใช้ตอนสร้าง shortcut ----
userprofile_buf   rb 300
desktop_lnk_path  rb 340
desktop_lnk_name  db '\Aeloxis IDE.lnk',0
target_exe_path   db 'C:\Aeloxis\aeloxiside\aeloxis_ide.exe',0
logo_ico_path     db 'C:\Aeloxis\aeloxis\logo.ico',0
wide_lnk_path     rb 680          ; UTF-16 version ของ desktop_lnk_path (IPersistFile::Save ต้องการ wide string)

; ---- COM: CLSID_ShellLink / IID_IShellLinkA / IID_IPersistFile ----
; GUID มาตรฐานของ Windows Shell (เช็คตัวเลขจาก shobjidl.h ก่อนเขียนแล้ว)
CLSID_ShellLink:
    dd 0x00021401
    dw 0x0000
    dw 0x0000
    db 0xC0,0x00,0x00,0x00,0x00,0x00,0x00,0x46

IID_IShellLinkA:
    dd 0x000214EE
    dw 0x0000
    dw 0x0000
    db 0xC0,0x00,0x00,0x00,0x00,0x00,0x00,0x46

IID_IPersistFile:
    dd 0x0000010B
    dw 0x0000
    dw 0x0000
    db 0xC0,0x00,0x00,0x00,0x00,0x00,0x00,0x46

CLSCTX_INPROC_SERVER = 1

pShellLink        dq 0
pPersistFile      dq 0

; ---- ลงทะเบียนใน Add/Remove Programs (HKLM ...\Uninstall\Aeloxis) ----
uninstall_key     db 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Aeloxis',0
val_displayname   db 'DisplayName',0
data_displayname  db 'Aeloxis toolchain',0
data_displayname_len = $ - data_displayname
val_displayver    db 'DisplayVersion',0
data_displayver   db '1.0',0
data_displayver_len = $ - data_displayver
val_publisher     db 'Publisher',0
data_publisher    db 'Aeloxis project',0
data_publisher_len = $ - data_publisher
val_installloc    db 'InstallLocation',0
data_installloc   db 'C:\Aeloxis',0
data_installloc_len = $ - data_installloc
val_uninstallstr  db 'UninstallString',0
data_uninstallstr db '"C:\Aeloxis\uninstall.exe" /uninstall',0
data_uninstallstr_len = $ - data_uninstallstr
val_displayicon   db 'DisplayIcon',0
data_displayicon  db 'C:\Aeloxis\aeloxiside\aeloxis_ide.exe',0
data_displayicon_len = $ - data_displayicon
data_displayicon_logo     db 'C:\Aeloxis\aeloxis\logo.ico',0
data_displayicon_logo_len = $ - data_displayicon_logo
val_nomodify      db 'NoModify',0
val_norepair      db 'NoRepair',0
reg_dword_one     dd 0
hUninstallKey     dq 0
hConsoleIn        dq 0
userprofile_str   db 'USERPROFILE',0

; ---- หาตำแหน่ง payload.zip (อยู่โฟลเดอร์เดียวกับ exe ตัวนี้เอง) ----
exe_path_buf      rb 300
zip_name          db 'payload.zip',0
msg_nozip         db 'payload.zip not found next to aeloxis-setup.exe', 0
hZipFile          dq 0
hZipMap           dq 0
pZipData          dq 0

segment readable executable

start:
    and rsp, -16               ; entry ของ process ไม่ตรงแนว 16 ไบต์ - จัดก่อนเรียก API ทุกตัว
    sub rsp, 32

    ; ---- โหมดถอนการติดตั้ง: aeloxis-setup.exe /uninstall ----
    invoke GetCommandLine
    mov rsi, rax
    lea rdi, [arg_uninstall]
    call str_contains
    cmp eax, 1
    je do_uninstall

    invoke GetModuleFileName, 0, self_path_buf, 300

    ; กัน: รัน setup จากในโฟลเดอร์ C:\Aeloxis เอง (จะลบ payload.zip ของตัวเองทิ้งกลางทาง)
    lea rbx, [self_path_buf]
    lea rsi, [install_root]
    call prefix_ci
    test eax, eax
    jz .not_inside
    invoke MessageBox, 0, msg_inside, msg_title, 0x10
    invoke ExitProcess, 1
.not_inside:

    ; ---- ถามยืนยันก่อนเริ่มทำอะไรทั้งสิ้น ----
    invoke MessageBox, 0, msg_confirm, msg_title, MB_YESNO or MB_ICONQUESTION
    cmp eax, IDYES
    jne .user_cancelled
    invoke AllocConsole
    invoke GetStdHandle, STD_OUTPUT_HANDLE
    mov [hConsole], rax

    ; ---- เปิด log file ที่ %TEMP%\aeloxis-setup.log ----
    invoke GetTempPath, 300, temp_path_buf
    lea rdi, [log_path_buf]
    lea rsi, [temp_path_buf]
.copy_temp:
    lodsb
    stosb
    test al, al
    jnz .copy_temp
    dec rdi
    lea rsi, [log_name]
.copy_logname:
    lodsb
    stosb
    test al, al
    jnz .copy_logname

    invoke CreateFile, log_path_buf, GENERIC_WRITE, 0, 0, CREATE_ALWAYS, FILE_ATTR_NORMAL, 0
    mov [hLog], rax

    lea rcx, [msg_log_start]
    call write_log_line

    ; ---- ปิด IDE ที่เปิดค้างอยู่ (ไม่งั้นไฟล์ล็อก ลบไม่ออก) ----
    call close_running_ide

    ; ---- ลบของเก่าให้หมดก่อน: C:\Aeloxis เดิม + ของ pasm รุ่นเก่า + registry เก่า ----
    call remove_old_install
    invoke GetFileAttributes, install_root
    cmp eax, -1
    je .old_gone
    lea rcx, [msg_log_stuck]
    call write_log_line
    invoke MessageBox, 0, msg_stuck, msg_title, 0x10
    invoke ExitProcess, 1
.old_gone:
.old_install_checked:

    ; ---- สร้างโฟลเดอร์รากก่อนเสมอ ----
    invoke CreateDirectory, install_root, 0
    lea rcx, [msg_log_rootmade]
    call write_log_line

    ; ---- หา payload.zip ที่อยู่โฟลเดอร์เดียวกับตัว exe เอง ----
    invoke GetModuleFileName, 0, exe_path_buf, 300
    ; หา backslash ตัวสุดท้ายใน exe_path_buf แล้วตัดทิ้ง (เหลือแค่โฟลเดอร์)
    lea rdi, [exe_path_buf]
    xor rcx, rcx
    xor rdx, rdx           ; rdx = ตำแหน่ง backslash ตัวสุดท้ายที่เจอ
.find_last_bs:
    mov al, [rdi+rcx]
    test al, al
    jz .found_last_bs
    cmp al, '\'
    jne .fls_next
    mov rdx, rcx
.fls_next:
    inc rcx
    jmp .find_last_bs
.found_last_bs:
    mov byte [rdi+rdx], 0     ; ตัดที่ backslash ตัวสุดท้าย -> เหลือแค่ path โฟลเดอร์
    lea rdi, [exe_path_buf+rdx]
    mov byte [rdi], '\'
    inc rdi
    lea rsi, [zip_name]
.copy_zipname:
    lodsb
    stosb
    test al, al
    jnz .copy_zipname
    ; ตอนนี้ exe_path_buf = "<โฟลเดอร์ของ exe>\payload.zip"

    invoke CreateFile, exe_path_buf, GENERIC_READ, FILE_SHARE_READ, 0, OPEN_EXISTING, 0, 0
    cmp rax, -1
    je .no_zip_found
    mov [hZipFile], rax

    invoke CreateFileMapping, [hZipFile], 0, PAGE_READONLY, 0, 0, 0
    mov [hZipMap], rax

    invoke MapViewOfFile, [hZipMap], FILE_MAP_READ, 0, 0, 0
    mov [pZipData], rax
    jmp .zip_ready

.no_zip_found:
    lea rcx, [msg_nozip]
    call write_log_line
    invoke MessageBox, 0, msg_nozip, msg_title, 0x10
    invoke ExitProcess, 1

.zip_ready:
    mov r13, [pZipData]       ; r13 = ตัวชี้เดินหน้าอ่าน zip entries

.loop_entries:
    mov eax, [r13]
    cmp eax, ZIP_LOCAL_SIG
    jne .all_done              ; หมด local file header แล้ว (เจอ central directory) -> จบ

    ; --- อ่าน field ต่าง ๆ จาก local file header ---
    movzx r12d, word [r13+26]  ; r12d = filename length
    movzx edx, word [r13+28]   ; edx  = extra field length
    mov r14d, [r13+18]         ; compressed size (= จริงเพราะ stored)
                                ; ** ใช้ r14 ไม่ใช้ r11 เพราะ r11 เป็น volatile register
                                ;    ที่ WinAPI มีสิทธิ์ทับได้ทุกเมื่อ (แม้แต่ตอนเรียก
                                ;    ensure_parent_dirs ข้างล่างที่เรียก CreateDirectory
                                ;    อยู่ข้างใน) - บั๊กนี้เจอจริงตอนทดสอบบน Linux ก่อน
                                ;    ยืนยันด้วย diff ว่าถ้าใช้ r11 จะพังตั้งแต่ entry 2

    ; --- คัดลอกชื่อไฟล์ (แปลง '/' -> '\' ระหว่างทาง) แล้วปิดท้ายด้วย 0 ---
    lea rsi, [r13+30]
    lea rdi, [name_buf]
    mov rcx, r12
.copy_zip_name:
    test rcx, rcx
    jz .copy_zip_name_done
    lodsb
    cmp al, '/'
    jne .zn_not_slash
    mov al, '\'
.zn_not_slash:
    stosb
    dec rcx
    jmp .copy_zip_name
.copy_zip_name_done:
    mov byte [rdi], 0

    ; --- สร้าง full path: install_root + '\' + name_buf -> path_buf ---
    lea rdi, [path_buf]
    lea rsi, [install_root]
    mov rcx, install_root_len
    rep movsb
    mov byte [rdi], '\'
    inc rdi
    lea rsi, [name_buf]
.copy_name:
    lodsb
    stosb
    test al, al
    jnz .copy_name

    ; --- สร้าง parent folder ให้ครบก่อนเขียนไฟล์ (เดินหา '\' ทีละตัว) ---
    lea rcx, [path_buf]
    call ensure_parent_dirs

    ; --- ตำแหน่งข้อมูลไฟล์จริง = r13 + 30 + filename_len + extra_len ---
    lea rbx, [r13+30]
    add rbx, r12
    add rbx, rdx

    invoke CreateFile, path_buf, GENERIC_WRITE, 0, 0, CREATE_ALWAYS, FILE_ATTR_NORMAL, 0
    mov r15, rax
    cmp rax, -1
    je .file_failed

    invoke WriteFile, r15, rbx, r14d, bytes_written, 0
    invoke CloseHandle, r15

    lea rcx, [msg_file_prefix]
    call write_log_str
    lea rcx, [name_buf]
    call write_log_str
    lea rcx, [msg_ok]
    call write_log_line
    jmp .zip_next_entry

.file_failed:
    lea rcx, [msg_file_prefix]
    call write_log_str
    lea rcx, [name_buf]
    call write_log_str
    lea rcx, [msg_fail_txt]
    call write_log_line

.zip_next_entry:
    ; entry ถัดไปเริ่มที่ data pointer + compressed size
    lea r13, [rbx+r14]
    jmp .loop_entries

.all_done:
    ; ตัวถอนการติดตั้ง = สำเนาของ setup นี้เอง (รันด้วย /uninstall)
    invoke CopyFile, self_path_buf, uninstall_exe_path, 0
    lea rcx, [msg_log_extdone]
    call write_log_line

    lea rcx, [msg_log_envstart]
    call write_log_line
    call setup_environment
    lea rcx, [msg_log_envdone]
    call write_log_line

    lea rcx, [msg_log_assocstart]
    call write_log_line
    call setup_file_association
    lea rcx, [msg_log_assocdone]
    call write_log_line

    call register_app

    call ask_shortcut

    lea rcx, [msg_log_alldone]
    call write_log_line
    invoke CloseHandle, [hLog]

    invoke MessageBox, 0, msg_done, msg_title, 0
    invoke MessageBox, 0, msg_commands, msg_title, 0
    invoke ExitProcess, 0

.user_cancelled:
    invoke ExitProcess, 0

; write_log_str(rcx = ptr to null-terminated ASCII string) : เขียนลง hLog + hConsole (เห็นสด ๆ ทาง cmd ด้วย)
def_aligned write_log_str
    push rbx
    push rsi
    push rdi
    mov rsi, rcx
    xor rbx, rbx
.wls_len:
    cmp byte [rsi+rbx], 0
    je .wls_go
    inc rbx
    jmp .wls_len
.wls_go:
    invoke WriteFile, [hLog], rsi, ebx, bytes_written, 0
    invoke WriteFile, [hConsole], rsi, ebx, bytes_written, 0
    pop rdi
    pop rsi
    pop rbx
    ret

; write_log_line(rcx = ptr) : เหมือน write_log_str แต่เติม CRLF ต่อท้ายให้ด้วย
def_aligned write_log_line
    call write_log_str
    lea rcx, [crlf]
    jmp write_log_str   ; tail-call: ret ของมันจะกลับไปหาคนเรียก write_log_line ให้เอง

; -----------------------------------------------------------------
; setup_environment: ตั้ง INCLUDE + เติม Path ใน HKCU\Environment
; แล้วประกาศ WM_SETTINGCHANGE ให้โปรแกรมอื่นรู้ (เต็มผลจริงต้อง
; login ใหม่/เปิด shell ใหม่ - ข้อจำกัดของ Windows เอง ไม่ใช่บั๊กเรา)
; -----------------------------------------------------------------
proc setup_environment
    invoke RegCreateKeyEx, HKEY_CURRENT_USER, env_key, 0, 0, \
           REG_OPTION_NON_VOLATILE, KEY_SET_VALUE or KEY_QUERY_VALUE, 0, \
           hEnvKey, disposition
    test eax, eax
    jnz .done

    ; --- INCLUDE: ไม่แตะของโปรแกรมอื่น ลบเฉพาะค่าที่ตัวติดตั้งรุ่นก่อนเคยตั้งไว้เอง ---
    mov dword [cbData], 16000
    invoke RegQueryValueEx, [hEnvKey], key_include, 0, vtype, path_read_buf, cbData
    test eax, eax
    jnz .no_inc
    lea rsi, [path_read_buf]
    lea rdi, [legacy_include]
    call str_eq
    test eax, eax
    jnz .del_inc
    lea rsi, [path_read_buf]
    lea rdi, [val_include_old]
    call str_eq
    test eax, eax
    jz .no_inc
.del_inc:
    invoke RegDeleteValue, [hEnvKey], key_include
.no_inc:

    ; --- AELOXIS_HOME (ตัวแปรของเราเอง ไม่ชนกับใคร) ---
    cmp dword [env_mode], 0
    jne .home_del
    invoke RegSetValueEx, [hEnvKey], key_home, 0, REG_SZ, val_home, val_home_len+1
    jmp .home_done
.home_del:
    invoke RegDeleteValue, [hEnvKey], key_home
.home_done:

    ; --- Path: อ่าน (รู้ชนิดเดิม) -> ตัดของเรา/ของ pasm เก่าออก -> เติมชุดเดียว -> เขียนกลับชนิดเดิม ---
    ; ถ้าอ่านไม่ได้/ใหญ่เกิน/ชนิดแปลก = ไม่แตะ Path เด็ดขาด (กันระบบพัง)
    mov dword [cbData], 16000
    invoke RegQueryValueEx, [hEnvKey], key_path, 0, vtype, path_read_buf, cbData
    test eax, eax
    jz .have_path
    cmp eax, 2                      ; ERROR_FILE_NOT_FOUND
    jne .path_skip
    cmp dword [env_mode], 0
    jne .path_skip
    mov byte [path_read_buf], 0
    mov dword [vtype], REG_EXPAND_SZ
    mov dword [cbData], 1
    jmp .path_ready
.have_path:
    mov eax, [vtype]
    cmp eax, REG_SZ
    je .type_ok
    cmp eax, REG_EXPAND_SZ
    jne .path_skip
.type_ok:
    mov eax, [cbData]
    mov byte [path_read_buf+rax], 0
.path_ready:
    mov eax, [cbData]
    mov [orig_cb], eax

    ; สำรอง Path เดิมไว้ครั้งแรกครั้งเดียว (AeloxisPathBackup) เผื่อต้องกู้คืน
    cmp dword [env_mode], 0
    jne .no_backup
    mov dword [cbData], 16000
    invoke RegQueryValueEx, [hEnvKey], key_path_backup, 0, 0, path_new_buf, cbData
    test eax, eax
    jz .no_backup
    invoke RegSetValueEx, [hEnvKey], key_path_backup, 0, [vtype], path_read_buf, [orig_cb]
.no_backup:

    call path_rebuild
    invoke RegSetValueEx, [hEnvKey], key_path, 0, [vtype], path_new_buf, [path_new_len]
    cmp dword [env_mode], 0
    je .path_skip
    invoke RegDeleteValue, [hEnvKey], key_path_backup
.path_skip:
    invoke RegCloseKey, [hEnvKey]

    ; แจ้งระบบว่า environment เปลี่ยน (best-effort)
    invoke SendMessageTimeout, HWND_BROADCAST, WM_SETTINGCHANGE, 0, env_key, SMTO_ABORTIFHUNG, 5000, sm_result

.done:
    ret
endp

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

; ---- ปิด IDE ที่ค้างอยู่ ----
def_aligned close_running_ide
    push rbx
    invoke FindWindow, ide_class, 0
    test rax, rax
    jz .none
    invoke PostMessage, rax, WM_CLOSE, 0, 0
    invoke Sleep, 1500
.none:
    pop rbx
    ret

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

; ---- build_desktop_path(rsi = suffix) : desktop_dir_buf + suffix -> desktop_lnk_path ----
build_desktop_path:
    lea rdi, [desktop_lnk_path]
    push rsi
    lea rsi, [desktop_dir_buf]
.a:
    lodsb
    stosb
    test al, al
    jnz .a
    dec rdi
    pop rsi
.b:
    lodsb
    stosb
    test al, al
    jnz .b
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

; ---- ล้าง registry/shortcut ของ Aeloxis (ตอนถอนการติดตั้ง) ----
def_aligned remove_aeloxis_registry
    push rbx
    invoke RegDeleteKey, HKEY_LOCAL_MACHINE, uninstall_key
    invoke RegDeleteKey, HKEY_CURRENT_USER, progid_cmd_key
    invoke RegDeleteKey, HKEY_CURRENT_USER, ai_open_key
    invoke RegDeleteKey, HKEY_CURRENT_USER, ai_shell_key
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

; ---- โหมดถอนการติดตั้ง (jmp มาจาก start) ----
do_uninstall:
    invoke MessageBox, 0, msg_uninst_confirm, msg_title, MB_YESNO or MB_ICONQUESTION
    cmp eax, IDYES
    jne .un_cancel
    call close_running_ide
    mov dword [env_mode], 1
    call setup_environment
    call remove_aeloxis_registry
    lea rcx, [install_root]
    call delete_dir_recursive          ; ตัวเอง (uninstall.exe) ลบไม่ได้ขณะรัน - cmd ด้านล่างจะเก็บกวาดต่อ
    invoke MessageBox, 0, msg_uninst_done, msg_title, 0
    invoke WinExec, cmd_rmdir, SW_HIDE
.un_cancel:
    invoke ExitProcess, 0

; ensure_parent_dirs(rcx = path ptr, null-terminated) : สร้างทุกโฟลเดอร์ parent
; ที่จำเป็นสำหรับ path นี้ (เดินหา '\' ทีละตัว สร้างทีละระดับ) เหมือน mkdir -p
; ลอง CreateDirectory("C:") ตัวแรกด้วยซึ่งจะ fail เฉย ๆ (ไม่เป็นไร ปล่อยผ่าน)
def_aligned ensure_parent_dirs
    push rbx
    push rsi
    push rdi
    mov rdi, rcx              ; rdi = path ตัวเต็ม (คงที่ ใช้เป็น arg ของ invoke)
    mov rsi, rcx               ; rsi = ตัวเดินสแกนหา '\'
.epd_loop:
    mov al, [rsi]
    test al, al
    jz .epd_done
    cmp al, '\'
    jne .epd_next
    mov byte [rsi], 0
    invoke CreateDirectory, rdi, 0
    mov byte [rsi], '\'
.epd_next:
    inc rsi
    jmp .epd_loop
.epd_done:
    pop rdi
    pop rsi
    pop rbx
    ret

; -----------------------------------------------------------------
; delete_dir_recursive(rcx = dirpath ptr, null-terminated)
; ลบไฟล์/โฟลเดอร์ข้างใน dirpath ทั้งหมดแบบ recursive (ไม่ลบตัว dirpath เอง
; - ผู้เรียกเป็นคน RemoveDirectory ตัว root เองทีหลัง)
; locals ทั้งหมด (search pattern / child path / find-data) อยู่บน stack
; ของแต่ละชั้นการเรียก กันไม่ให้ recursive call ทับข้อมูลกันเอง
; -----------------------------------------------------------------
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

; -----------------------------------------------------------------
; setup_file_association: ผูก .aeloxis ให้เปิดด้วย aeloxis_ide.exe
; -----------------------------------------------------------------
proc setup_file_association
    invoke RegCreateKeyEx, HKEY_CURRENT_USER, ext_key, 0, 0, \
           REG_OPTION_NON_VOLATILE, KEY_SET_VALUE, 0, hExtKey, disposition
    cmp eax, 0
    jne .skip1
    invoke RegSetValueEx, [hExtKey], 0, 0, REG_SZ, progid_name, progid_name_len+1
    invoke RegCloseKey, [hExtKey]
.skip1:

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

; -----------------------------------------------------------------
; register_app: ลงทะเบียนใน Add/Remove Programs (Settings > Apps)
; ใช้ HKLM เพราะตอนนี้รันด้วยสิทธิ์ admin (manifest requireAdministrator) อยู่แล้ว
; -----------------------------------------------------------------
proc register_app
    invoke RegCreateKeyEx, HKEY_LOCAL_MACHINE, uninstall_key, 0, 0, \
           REG_OPTION_NON_VOLATILE, KEY_SET_VALUE, 0, hUninstallKey, disposition
    cmp eax, 0
    jne .reg_done

    invoke RegSetValueEx, [hUninstallKey], val_displayname, 0, REG_SZ, \
           data_displayname, data_displayname_len
    invoke RegSetValueEx, [hUninstallKey], val_displayver, 0, REG_SZ, \
           data_displayver, data_displayver_len
    invoke RegSetValueEx, [hUninstallKey], val_publisher, 0, REG_SZ, \
           data_publisher, data_publisher_len
    invoke RegSetValueEx, [hUninstallKey], val_installloc, 0, REG_SZ, \
           data_installloc, data_installloc_len
    invoke RegSetValueEx, [hUninstallKey], val_uninstallstr, 0, REG_SZ, \
           data_uninstallstr, data_uninstallstr_len

    ; ใช้ logo.ico เป็นไอคอนถ้ามีไฟล์จริง ไม่งั้น fallback ไปใช้ไอคอนของตัว exe
    invoke GetFileAttributes, logo_ico_path
    cmp eax, -1
    je .use_exe_icon
    invoke RegSetValueEx, [hUninstallKey], val_displayicon, 0, REG_SZ, \
           data_displayicon_logo, data_displayicon_logo_len
    jmp .icon_set
.use_exe_icon:
    invoke RegSetValueEx, [hUninstallKey], val_displayicon, 0, REG_SZ, \
           data_displayicon, data_displayicon_len
.icon_set:

    mov dword [reg_dword_one], 1
    invoke RegSetValueEx, [hUninstallKey], val_nomodify, 0, REG_DWORD, reg_dword_one, 4
    invoke RegSetValueEx, [hUninstallKey], val_norepair, 0, REG_DWORD, reg_dword_one, 4

    invoke RegCloseKey, [hUninstallKey]
.reg_done:
    ret
endp

; -----------------------------------------------------------------
; ask_shortcut: ถาม Y/N ผ่าน console (hConsole) ว่าจะลง desktop shortcut ไหม
; อ่าน keyboard input จริงจาก console (ตัวรับ input ตามที่ขอ)
; -----------------------------------------------------------------
proc ask_shortcut
    lea rcx, [msg_ask_shortcut]
    call write_log_str          ; เขียนคำถามออก console (ไม่ใส่ CRLF ท้าย จะได้พิมพ์ต่อท้ายบรรทัดเดียวกัน)

    invoke GetStdHandle, STD_INPUT_HANDLE
    mov [hConsoleIn], rax
    invoke ReadConsole, [hConsoleIn], answer_buf, 4, chars_read, 0

    movzx eax, byte [answer_buf]
    cmp al, 'y'
    je .do_yes
    cmp al, 'Y'
    je .do_yes

    lea rcx, [msg_shortcut_no]
    call write_log_str
    jmp .ask_done

.do_yes:
    lea rcx, [msg_shortcut_yes]
    call write_log_str
    call create_shortcut

.ask_done:
    ret
endp

; -----------------------------------------------------------------
; create_shortcut: สร้าง .lnk บน Desktop ผ่าน COM (IShellLink + IPersistFile)
; ทำ non-fatal เสมอ - ถ้าพังตรงไหนแค่ log ไว้แล้วไปต่อ ไม่ทำให้ install ทั้งหมดพัง
; -----------------------------------------------------------------
proc create_shortcut
    invoke CoInitialize, 0

    invoke CoCreateInstance, CLSID_ShellLink, 0, CLSCTX_INPROC_SERVER, \
           IID_IShellLinkA, pShellLink
    test eax, eax
    jl .sc_fail                  ; HRESULT < 0 = fail (FAILED macro)

    ; pShellLink->SetPath(target_exe_path)  -- vtable index 20 (offset 160)
    mov rax, [pShellLink]
    mov rax, [rax]                ; rax = vtable
    sub rsp, 32
    mov rcx, [pShellLink]
    lea rdx, [target_exe_path]
    call qword [rax+160]
    add rsp, 32

    ; ตั้งไอคอนให้ shortcut ถ้ามี logo.ico อยู่จริงเท่านั้น (ถ้าไม่มีก็ข้ามไปเฉยๆ
    ; ตามที่สั่ง - ไม่บังคับต้องมี ใช้ไอคอนของ exe เองแทนได้)
    invoke GetFileAttributes, logo_ico_path
    cmp eax, -1
    je .sc_no_icon

    ; pShellLink->SetIconLocation(logo_ico_path, 0) -- vtable index 17 (offset 136)
    mov rax, [pShellLink]
    mov rax, [rax]
    sub rsp, 32
    mov rcx, [pShellLink]
    lea rdx, [logo_ico_path]
    xor r8, r8
    call qword [rax+136]
    add rsp, 32
.sc_no_icon:

    ; pShellLink->QueryInterface(&IID_IPersistFile, &pPersistFile) -- vtable index 0
    mov rax, [pShellLink]
    mov rax, [rax]
    sub rsp, 32
    mov rcx, [pShellLink]
    lea rdx, [IID_IPersistFile]
    lea r8, [pPersistFile]
    call qword [rax]
    add rsp, 32
    test eax, eax
    jl .sc_release_link

    ; หา path ปลายทาง: Desktop จริงของผู้ใช้ (รองรับ OneDrive/ย้ายโฟลเดอร์) + \Aeloxis IDE.lnk
    invoke SHGetSpecialFolderPath, 0, desktop_dir_buf, 0x10, 0
    test eax, eax
    jz .sc_release_link
    lea rsi, [desktop_lnk_name]
    call build_desktop_path

    ; แปลง desktop_lnk_path (ASCII) -> wide_lnk_path (UTF-16) แบบง่าย ๆ
    ; (ใช้ได้เพราะเป็นแค่ path ภาษาอังกฤษ/ตัวเลข ไม่มีอักขระนอก ASCII)
    lea rsi, [desktop_lnk_path]
    lea rdi, [wide_lnk_path]
.to_wide:
    lodsb
    mov ah, 0
    stosw
    test al, al
    jnz .to_wide

    ; pPersistFile->Save(wide_lnk_path, TRUE) -- vtable index 6 (offset 48)
    mov rax, [pPersistFile]
    mov rax, [rax]
    sub rsp, 32
    mov rcx, [pPersistFile]
    lea rdx, [wide_lnk_path]
    mov r8, 1
    call qword [rax+48]
    add rsp, 32
    test eax, eax
    jl .sc_release_both

    lea rcx, [msg_shortcut_done]
    call write_log_str
    jmp .sc_release_both

.sc_fail:
    lea rcx, [msg_shortcut_fail]
    call write_log_str
    jmp .sc_uninit

.sc_release_both:
    ; pPersistFile->Release() -- vtable index 2
    mov rax, [pPersistFile]
    mov rax, [rax]
    sub rsp, 32
    mov rcx, [pPersistFile]
    call qword [rax+16]
    add rsp, 32

.sc_release_link:
    ; pShellLink->Release() -- vtable index 2
    mov rax, [pShellLink]
    mov rax, [rax]
    sub rsp, 32
    mov rcx, [pShellLink]
    call qword [rax+16]
    add rsp, 32

.sc_uninit:
    invoke CoUninitialize
    ret
endp


; ================== harness ==================
macro chk_align
    local ok
    lea rax,[rsp+8]
    test al,15
    jz ok
    ud2
ok:
end macro
PATHLEN = 96
stub_AllocConsole:
    chk_align
    lea rsi,[nm_AllocConsole]
    call say_call
    jmp h_AllocConsole
stub_CloseHandle:
    chk_align
    lea rsi,[nm_CloseHandle]
    call say_call
    jmp h_CloseHandle
stub_CoCreateInstance:
    chk_align
    lea rsi,[nm_CoCreateInstance]
    call say_call
    jmp h_CoCreateInstance
stub_CoInitialize:
    chk_align
    lea rsi,[nm_CoInitialize]
    call say_call
    jmp h_CoInitialize
stub_CoUninitialize:
    chk_align
    lea rsi,[nm_CoUninitialize]
    call say_call
    jmp h_CoUninitialize
stub_CopyFile:
    chk_align
    lea rsi,[nm_CopyFile]
    call say_call
    jmp h_CopyFile
stub_CreateDirectory:
    chk_align
    lea rsi,[nm_CreateDirectory]
    call say_call
    jmp h_CreateDirectory
stub_CreateFile:
    chk_align
    lea rsi,[nm_CreateFile]
    call say_call
    jmp h_CreateFile
stub_CreateFileMapping:
    chk_align
    lea rsi,[nm_CreateFileMapping]
    call say_call
    jmp h_CreateFileMapping
stub_DeleteFile:
    chk_align
    lea rsi,[nm_DeleteFile]
    call say_call
    jmp h_DeleteFile
stub_ExitProcess:
    chk_align
    lea rsi,[nm_ExitProcess]
    call say_call
    jmp h_ExitProcess
stub_FindClose:
    chk_align
    lea rsi,[nm_FindClose]
    call say_call
    jmp h_FindClose
stub_FindFirstFile:
    chk_align
    lea rsi,[nm_FindFirstFile]
    call say_call
    jmp h_FindFirstFile
stub_FindNextFile:
    chk_align
    lea rsi,[nm_FindNextFile]
    call say_call
    jmp h_FindNextFile
stub_FindWindow:
    chk_align
    lea rsi,[nm_FindWindow]
    call say_call
    jmp h_FindWindow
stub_GetCommandLine:
    chk_align
    lea rsi,[nm_GetCommandLine]
    call say_call
    jmp h_GetCommandLine
stub_GetFileAttributes:
    chk_align
    lea rsi,[nm_GetFileAttributes]
    call say_call
    jmp h_GetFileAttributes
stub_GetModuleFileName:
    chk_align
    lea rsi,[nm_GetModuleFileName]
    call say_call
    jmp h_GetModuleFileName
stub_GetStdHandle:
    chk_align
    lea rsi,[nm_GetStdHandle]
    call say_call
    jmp h_GetStdHandle
stub_GetTempPath:
    chk_align
    lea rsi,[nm_GetTempPath]
    call say_call
    jmp h_GetTempPath
stub_MapViewOfFile:
    chk_align
    lea rsi,[nm_MapViewOfFile]
    call say_call
    jmp h_MapViewOfFile
stub_MessageBox:
    chk_align
    lea rsi,[nm_MessageBox]
    call say_call
    jmp h_MessageBox
stub_PostMessage:
    chk_align
    lea rsi,[nm_PostMessage]
    call say_call
    jmp h_PostMessage
stub_ReadConsole:
    chk_align
    lea rsi,[nm_ReadConsole]
    call say_call
    jmp h_ReadConsole
stub_RegCloseKey:
    chk_align
    lea rsi,[nm_RegCloseKey]
    call say_call
    jmp h_RegCloseKey
stub_RegCreateKeyEx:
    chk_align
    lea rsi,[nm_RegCreateKeyEx]
    call say_call
    jmp h_RegCreateKeyEx
stub_RegDeleteKey:
    chk_align
    lea rsi,[nm_RegDeleteKey]
    call say_call
    jmp h_RegDeleteKey
stub_RegDeleteValue:
    chk_align
    lea rsi,[nm_RegDeleteValue]
    call say_call
    jmp h_RegDeleteValue
stub_RegQueryValueEx:
    chk_align
    lea rsi,[nm_RegQueryValueEx]
    call say_call
    jmp h_RegQueryValueEx
stub_RegSetValueEx:
    chk_align
    lea rsi,[nm_RegSetValueEx]
    call say_call
    jmp h_RegSetValueEx
stub_RemoveDirectory:
    chk_align
    lea rsi,[nm_RemoveDirectory]
    call say_call
    jmp h_RemoveDirectory
stub_SHChangeNotify:
    chk_align
    lea rsi,[nm_SHChangeNotify]
    call say_call
    jmp h_SHChangeNotify
stub_SHGetSpecialFolderPath:
    chk_align
    lea rsi,[nm_SHGetSpecialFolderPath]
    call say_call
    jmp h_SHGetSpecialFolderPath
stub_SendMessageTimeout:
    chk_align
    lea rsi,[nm_SendMessageTimeout]
    call say_call
    jmp h_SendMessageTimeout
stub_SetFileAttributes:
    chk_align
    lea rsi,[nm_SetFileAttributes]
    call say_call
    jmp h_SetFileAttributes
stub_Sleep:
    chk_align
    lea rsi,[nm_Sleep]
    call say_call
    jmp h_Sleep
stub_WinExec:
    chk_align
    lea rsi,[nm_WinExec]
    call say_call
    jmp h_WinExec
stub_WriteFile:
    chk_align
    lea rsi,[nm_WriteFile]
    call say_call
    jmp h_WriteFile
h_AllocConsole:
    mov eax,1
    ret
h_CloseHandle:
    mov eax,1
    ret
h_CoCreateInstance:
    mov eax,0x80004005
    ret
h_CoInitialize:
    mov eax,1
    ret
h_CoUninitialize:
    mov eax,1
    ret
h_CopyFile:
    mov rsi,rcx
    call say_arg
    mov rsi,rdx
    call say_arg
    mov eax,1
    ret
h_CreateDirectory:
    mov eax,1
    ret
h_CreateFile:
    mov rsi,rcx
    call say_arg
    mov eax,0x100
    lea rdi,[nm_payload]
    mov rsi,rcx
    call hasstr
    test eax,eax
    mov eax,0x100
    jz .r
    mov eax,0x200
.r: ret
h_CreateFileMapping:
    mov eax,0x300
    ret
h_DeleteFile:
    mov rsi,rcx
    call say_arg
    mov eax,1
    ret
h_ExitProcess:
    lea rsi,[s_exit]
    call say
    mov edi,ecx
    mov eax,60
    syscall
h_FindClose:
    mov eax,1
    ret
h_FindFirstFile:
    cmp dword [ff_calls],0
    jne .none
    inc dword [ff_calls]
    mov dword [ff_idx],0
    call fill_entry
    mov eax,0x555
    ret
.none:
    mov rax,-1
    ret
h_FindNextFile:
    inc dword [ff_idx]
    cmp dword [ff_idx],4
    jae .end
    call fill_entry
    mov eax,1
    ret
.end:
    xor eax,eax
    ret
h_FindWindow:
    xor eax,eax
    ret
h_GetCommandLine:
    lea rax,[cmdline]
    ret
h_GetFileAttributes:
    mov rsi,rcx
    call say_arg
    mov rsi,rcx
    lea rdi,[s_aeloxis]
    call streq
    test eax,eax
    jz .n1
    cmp dword [aeloxis_exists],0
    je .none
    mov eax,0x10
    ret
.n1:
    mov rsi,rcx
    lea rdi,[s_legacy]
    call streq
    test eax,eax
    jz .n2
    cmp dword [legacy_exists],0
    je .none
    mov eax,0x10
    ret
.n2:
    mov rsi,rcx
    lea rdi,[s_legacy_marker]
    call streq
    test eax,eax
    jz .none
    cmp dword [legacy_exists],0
    je .none
    mov eax,0x20
    ret
.none:
    mov eax,-1
    ret
h_GetModuleFileName:
    mov rdi,rdx
    lea rsi,[fake_self]
    call copystr
    mov eax,10
    ret
h_GetStdHandle:
    mov eax,7
    ret
h_GetTempPath:
    mov rdi,rdx
    lea rsi,[fake_temp]
    call copystr
    mov eax,8
    ret
h_MapViewOfFile:
    lea rax,[payload_zip]
    ret
h_MessageBox:
    mov rsi,rdx
    call say_arg
    mov eax,6
    ret
h_PostMessage:
    mov eax,1
    ret
h_ReadConsole:
    mov byte [rdx],'n'
    mov eax,1
    ret
h_RegCloseKey:
    xor eax,eax
    ret
h_RegCreateKeyEx:
    mov rsi,rdx
    call say_arg
    mov rax,[rsp+64]
    mov qword [rax],0x400
    xor eax,eax
    ret
h_RegDeleteKey:
    mov rsi,rdx
    call say_arg
    xor eax,eax
    ret
h_RegDeleteValue:
    mov rsi,rdx
    call say_arg
    xor eax,eax
    ret
h_RegQueryValueEx:
    mov rsi,rdx
    call say_arg
    mov rsi,rdx
    lea rdi,[s_Path]
    call streq
    test eax,eax
    jz .not_path
    mov dword [r9],2
    mov rdi,[rsp+40]
    lea rsi,[fake_path]
    call copystr
    mov rax,[rsp+48]
    mov dword [rax],PATHLEN
    xor eax,eax
    ret
.not_path:
    mov rsi,rdx
    lea rdi,[s_INCLUDE]
    call streq
    test eax,eax
    jz .nf
    mov dword [r9],1
    mov rdi,[rsp+40]
    lea rsi,[fake_include]
    call copystr
    mov rax,[rsp+48]
    mov dword [rax],22
    xor eax,eax
    ret
.nf:
    mov eax,2
    ret
h_RegSetValueEx:
    test rdx,rdx
    jnz .nm
    lea rdx,[s_default]
.nm:
    mov rsi,rdx
    call say_arg
    mov rax,[rsp+40]
    mov rsi,rax
    cmp r9d,1
    je .str
    cmp r9d,2
    jne .done
.str:
    lea rsi,[s_indent]
    call say
    mov rsi,[rsp+40]
    call say_type
    mov rsi,[rsp+40]
    call say_arg
.done:
    xor eax,eax
    ret
h_RemoveDirectory:
    mov rsi,rcx
    call say_arg
    cmp dword [stuck],0
    jne .r
    mov rsi,rcx
    lea rdi,[s_aeloxis]
    call streq
    test eax,eax
    jz .a
    mov dword [aeloxis_exists],0
.a: mov rsi,rcx
    lea rdi,[s_legacy]
    call streq
    test eax,eax
    jz .r
    mov dword [legacy_exists],0
.r: mov eax,1
    ret
h_SHChangeNotify:
    mov eax,1
    ret
h_SHGetSpecialFolderPath:
    mov rdi,rdx
    lea rsi,[fake_desktop]
    call copystr
    mov eax,1
    ret
h_SendMessageTimeout:
    mov eax,1
    ret
h_SetFileAttributes:
    mov eax,1
    ret
h_Sleep:
    mov eax,1
    ret
h_WinExec:
    mov rsi,rcx
    call say_arg
    mov eax,33
    ret
h_WriteFile:
    mov eax,1
    ret

say:
    push rsi
    push rdx
    push rcx
    push r11
    push rax
    push rdi
    xor edx,edx
.l: cmp byte [rsi+rdx],0
    je .w
    inc rdx
    jmp .l
.w: mov eax,1
    mov edi,2
    syscall
    pop rdi
    pop rax
    pop r11
    pop rcx
    pop rdx
    pop rsi
    ret
say_nl:
    lea rsi,[s_nl]
    jmp say
say_call:
    push rsi
    lea rsi,[s_call]
    call say
    pop rsi
    call say
    jmp say_nl
say_arg:
    push rsi
    lea rsi,[s_arg]
    call say
    pop rsi
    call say
    jmp say_nl
say_type:
    ret
copystr:
.a: lodsb
    stosb
    test al,al
    jnz .a
    ret
streq:
.l: mov al,[rsi]
    cmp al,[rdi]
    jne .n
    test al,al
    jz .y
    inc rsi
    inc rdi
    jmp .l
.y: mov eax,1
    ret
.n: xor eax,eax
    ret
hasstr:                        ; rsi=haystack, rdi=needle -> eax
    push rbx
    push rsi
    push rdi
    mov r10,rdi
.o: cmp byte [rsi],0
    je .no
    mov rbx,rsi
    mov rdi,r10
.i: mov cl,[rdi]
    test cl,cl
    jz .yes
    cmp cl,[rbx]
    jne .adv
    inc rbx
    inc rdi
    jmp .i
.adv: inc rsi
    jmp .o
.yes: pop rdi
    pop rsi
    pop rbx
    mov eax,1
    ret
.no: pop rdi
    pop rsi
    pop rbx
    xor eax,eax
    ret
fill_entry:                     ; rdx = WIN32_FIND_DATA
    mov eax,[ff_idx]
    lea rsi,[ff_names]
    imul eax,eax,16
    add rsi,rax
    lea rdi,[rdx+44]
    push rsi
    call copystr
    pop rsi
    mov eax,[ff_idx]
    lea rcx,[ff_attrs]
    mov eax,[rcx+rax*4]
    mov [rdx],eax
    ret

segment readable writeable
cmdline db 'setup.exe /uninstall',0
fake_self db 'C:\Users\u\Downloads\aeloxis-setup.exe',0
fake_temp db 'C:\Temp\',0
fake_desktop db 'C:\Users\u\Desktop',0
fake_path db 'C:\Windows;C:\Aeloxis\aeloxis;%SystemRoot%\system32;C:\Pasm\pasm;C:\Aeloxis\aeloxiside;C:\Tools',0
fake_include db 'C:\Pasm\pasm\include',0
nm_payload db 'payload.zip',0
s_aeloxis db 'C:\Aeloxis',0
s_legacy db 'C:\Pasm',0
s_legacy_marker db 'C:\Pasm\pasm\fasmg.exe',0
s_Path db 'Path',0
s_INCLUDE db 'INCLUDE',0
s_call db '[api] ',0
s_arg db '       ',0
s_indent db '       = ',0
s_nl db 10,0
s_default db '(default)',0
s_exit db '[exit]',10,0
aeloxis_exists dd 1
legacy_exists dd 1
stuck dd 0
ff_calls dd 0
ff_idx dd 0
ff_names db '.',0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
         db 'a.txt',0,0,0,0,0,0,0,0,0,0,0
         db 'sub',0,0,0,0,0,0,0,0,0,0,0,0,0
         db 'link',0,0,0,0,0,0,0,0,0,0,0,0
ff_attrs dd 0x10,0x20,0x10,0x410
AllocConsole dq stub_AllocConsole
nm_AllocConsole db 'AllocConsole',0
CloseHandle dq stub_CloseHandle
nm_CloseHandle db 'CloseHandle',0
CoCreateInstance dq stub_CoCreateInstance
nm_CoCreateInstance db 'CoCreateInstance',0
CoInitialize dq stub_CoInitialize
nm_CoInitialize db 'CoInitialize',0
CoUninitialize dq stub_CoUninitialize
nm_CoUninitialize db 'CoUninitialize',0
CopyFile dq stub_CopyFile
nm_CopyFile db 'CopyFile',0
CreateDirectory dq stub_CreateDirectory
nm_CreateDirectory db 'CreateDirectory',0
CreateFile dq stub_CreateFile
nm_CreateFile db 'CreateFile',0
CreateFileMapping dq stub_CreateFileMapping
nm_CreateFileMapping db 'CreateFileMapping',0
DeleteFile dq stub_DeleteFile
nm_DeleteFile db 'DeleteFile',0
ExitProcess dq stub_ExitProcess
nm_ExitProcess db 'ExitProcess',0
FindClose dq stub_FindClose
nm_FindClose db 'FindClose',0
FindFirstFile dq stub_FindFirstFile
nm_FindFirstFile db 'FindFirstFile',0
FindNextFile dq stub_FindNextFile
nm_FindNextFile db 'FindNextFile',0
FindWindow dq stub_FindWindow
nm_FindWindow db 'FindWindow',0
GetCommandLine dq stub_GetCommandLine
nm_GetCommandLine db 'GetCommandLine',0
GetFileAttributes dq stub_GetFileAttributes
nm_GetFileAttributes db 'GetFileAttributes',0
GetModuleFileName dq stub_GetModuleFileName
nm_GetModuleFileName db 'GetModuleFileName',0
GetStdHandle dq stub_GetStdHandle
nm_GetStdHandle db 'GetStdHandle',0
GetTempPath dq stub_GetTempPath
nm_GetTempPath db 'GetTempPath',0
MapViewOfFile dq stub_MapViewOfFile
nm_MapViewOfFile db 'MapViewOfFile',0
MessageBox dq stub_MessageBox
nm_MessageBox db 'MessageBox',0
PostMessage dq stub_PostMessage
nm_PostMessage db 'PostMessage',0
ReadConsole dq stub_ReadConsole
nm_ReadConsole db 'ReadConsole',0
RegCloseKey dq stub_RegCloseKey
nm_RegCloseKey db 'RegCloseKey',0
RegCreateKeyEx dq stub_RegCreateKeyEx
nm_RegCreateKeyEx db 'RegCreateKeyEx',0
RegDeleteKey dq stub_RegDeleteKey
nm_RegDeleteKey db 'RegDeleteKey',0
RegDeleteValue dq stub_RegDeleteValue
nm_RegDeleteValue db 'RegDeleteValue',0
RegQueryValueEx dq stub_RegQueryValueEx
nm_RegQueryValueEx db 'RegQueryValueEx',0
RegSetValueEx dq stub_RegSetValueEx
nm_RegSetValueEx db 'RegSetValueEx',0
RemoveDirectory dq stub_RemoveDirectory
nm_RemoveDirectory db 'RemoveDirectory',0
SHChangeNotify dq stub_SHChangeNotify
nm_SHChangeNotify db 'SHChangeNotify',0
SHGetSpecialFolderPath dq stub_SHGetSpecialFolderPath
nm_SHGetSpecialFolderPath db 'SHGetSpecialFolderPath',0
SendMessageTimeout dq stub_SendMessageTimeout
nm_SendMessageTimeout db 'SendMessageTimeout',0
SetFileAttributes dq stub_SetFileAttributes
nm_SetFileAttributes db 'SetFileAttributes',0
Sleep dq stub_Sleep
nm_Sleep db 'Sleep',0
WinExec dq stub_WinExec
nm_WinExec db 'WinExec',0
WriteFile dq stub_WriteFile
nm_WriteFile db 'WriteFile',0

payload_zip:
file '/home/claude/aeloxis/payload.zip'
