import re, sys
mode = sys.argv[1]            # install | reinstall_stuck | uninstall
out  = sys.argv[2]
src=open('/home/claude/aeloxis/installer/aeloxis_setup.asm').read()
# --- transform to ELF ---
src=src.replace("format PE64 GUI 5.0","format ELF64 executable 3")
src=src.replace("section '.data' data readable writeable","segment readable writeable")
src=src.replace("section '.text' code readable executable","segment readable executable")
src=src[:src.index("section '.idata'")]
names=sorted(set(re.findall(r'invoke\s+(\w+)',src)))
cmdline={'install':'setup.exe','reinstall_stuck':'setup.exe','uninstall':'setup.exe /uninstall'}[mode]
stuck=1 if mode=='reinstall_stuck' else 0
def stubs():
    t=""
    for n in names:
        t+=f"{n} dq stub_{n}\nnm_{n} db '{n}',0\n"
    return t
code=""
for n in names:
    code+=f"stub_{n}:\n    chk_align\n    lea rsi,[nm_{n}]\n    call say_call\n    jmp h_{n}\n"
# default handler sets
H={}
H['default']="    mov eax,1\n    ret\n"
reg0="    xor eax,eax\n    ret\n"
for n in names:
    if n.startswith('Reg') and n not in ('RegCreateKeyEx','RegQueryValueEx','RegSetValueEx','RegDeleteValue','RegDeleteKey'): H[n]=reg0
H['RegCloseKey']=reg0
H['MessageBox']="    mov rsi,rdx\n    call say_arg\n    mov eax,6\n    ret\n"
H['GetCommandLine']="    lea rax,[cmdline]\n    ret\n"
H['GetModuleFileName']="    mov rdi,rdx\n    lea rsi,[fake_self]\n    call copystr\n    mov eax,10\n    ret\n"
H['GetTempPath']="    mov rdi,rdx\n    lea rsi,[fake_temp]\n    call copystr\n    mov eax,8\n    ret\n"
H['CreateFile']="    mov rsi,rcx\n    call say_arg\n    mov eax,0x100\n    lea rdi,[nm_payload]\n    mov rsi,rcx\n    call hasstr\n    test eax,eax\n    mov eax,0x100\n    jz .r\n    mov eax,0x200\n.r: ret\n"
H['CreateFileMapping']="    mov eax,0x300\n    ret\n"
H['MapViewOfFile']="    lea rax,[payload_zip]\n    ret\n"
H['WriteFile']="    mov eax,1\n    ret\n"
H['GetFileAttributes']="""    mov rsi,rcx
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
"""
H['RemoveDirectory']="""    mov rsi,rcx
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
"""
H['DeleteFile']="    mov rsi,rcx\n    call say_arg\n    mov eax,1\n    ret\n"
H['FindFirstFile']="""    cmp dword [ff_calls],0
    jne .none
    inc dword [ff_calls]
    mov dword [ff_idx],0
    call fill_entry
    mov eax,0x555
    ret
.none:
    mov rax,-1
    ret
"""
H['FindNextFile']="""    inc dword [ff_idx]
    cmp dword [ff_idx],4
    jae .end
    call fill_entry
    mov eax,1
    ret
.end:
    xor eax,eax
    ret
"""
H['RegCreateKeyEx']="    mov rsi,rdx\n    call say_arg\n    mov rax,[rsp+64]\n    mov qword [rax],0x400\n    xor eax,eax\n    ret\n"
H['RegQueryValueEx']="""    mov rsi,rdx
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
"""
H['RegSetValueEx']="""    test rdx,rdx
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
"""
H['RegDeleteValue']="    mov rsi,rdx\n    call say_arg\n    xor eax,eax\n    ret\n"
H['RegDeleteKey']="    mov rsi,rdx\n    call say_arg\n    xor eax,eax\n    ret\n"
H['FindWindow']="    xor eax,eax\n    ret\n"
H['CopyFile']="    mov rsi,rcx\n    call say_arg\n    mov rsi,rdx\n    call say_arg\n    mov eax,1\n    ret\n"
H['SHGetSpecialFolderPath']="    mov rdi,rdx\n    lea rsi,[fake_desktop]\n    call copystr\n    mov eax,1\n    ret\n"
H['CoCreateInstance']="    mov eax,0x80004005\n    ret\n"
H['ReadConsole']="    mov byte [rdx],'n'\n    mov eax,1\n    ret\n"
H['GetStdHandle']="    mov eax,7\n    ret\n"
H['WinExec']="    mov rsi,rcx\n    call say_arg\n    mov eax,33\n    ret\n"
H['ExitProcess']="    lea rsi,[s_exit]\n    call say\n    mov edi,ecx\n    mov eax,60\n    syscall\n"
H['SetFileAttributes']="    mov eax,1\n    ret\n"
for n in names:
    code+=f"h_{n}:\n"+H.get(n,H['default'])
fake_path=r"C:\Windows;C:\Aeloxis\aeloxis;%SystemRoot%\system32;C:\Pasm\pasm;C:\Aeloxis\aeloxiside;C:\Tools"
h=f"""include 'fasm2.inc'
{src.split("include 'win64a.inc'",1)[0].split("include 'fasm2.inc'")[1] if False else ''}
"""
# assemble: install source first (it includes fasm2.inc, win64a.inc itself) then harness part
harness_code=f"""
; ================== harness ==================
macro chk_align
    local ok
    lea rax,[rsp+8]
    test al,15
    jz ok
    ud2
ok:
end macro
PATHLEN = {len(fake_path)+1}
{code}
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
cmdline db '{cmdline}',0
fake_self db 'C:\\Users\\u\\Downloads\\aeloxis-setup.exe',0
fake_temp db 'C:\\Temp\\',0
fake_desktop db 'C:\\Users\\u\\Desktop',0
fake_path db '{fake_path}',0
fake_include db 'C:\\Pasm\\pasm\\include',0
nm_payload db 'payload.zip',0
s_aeloxis db 'C:\\Aeloxis',0
s_legacy db 'C:\\Pasm',0
s_legacy_marker db 'C:\\Pasm\\pasm\\fasmg.exe',0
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
stuck dd {stuck}
ff_calls dd 0
ff_idx dd 0
ff_names db '.',0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
         db 'a.txt',0,0,0,0,0,0,0,0,0,0,0
         db 'sub',0,0,0,0,0,0,0,0,0,0,0,0,0
         db 'link',0,0,0,0,0,0,0,0,0,0,0,0
ff_attrs dd 0x10,0x20,0x10,0x410
{stubs()}
payload_zip:
file '/home/claude/aeloxis/payload.zip'
"""
open(out,'w').write(src+harness_code)
