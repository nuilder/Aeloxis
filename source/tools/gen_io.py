#!/usr/bin/env python3
# สร้าง inc_src/io/inc.txt  (รับ/ส่งข้อมูล, ไฟล์, สั่ง OS)  และ  inc_src/ui/inc.txt  (UI แบบข้อความ ANSI)
# ทุกคำสั่งต้องมี in:os  ;  Linux = syscall , Windows = kernel32 (ประกอบได้ แต่ไม่เคยรันบน Windows จริง)
import os
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
H={}; DEP={}
def helper(name,text,deps=()):
    H[name]=text.strip('\n'); DEP[name]=list(deps)

helper('_io_read',r'''
_io_read:
if TARGET = 1
  push rbx
  mov rbx, rsp
  and rsp, -16
  sub rsp, 64
  mov [rsp+48], rsi
  mov [rsp+56], rdx
  mov ecx, -10
  call [GetStdHandle]
  mov rcx, rax
  mov rdx, [rsp+48]
  mov r8d, [rsp+56]
  lea r9, [rsp+40]
  mov qword [rsp+32], 0
  call [ReadFile]
  test eax, eax
  jz .err
  mov eax, [rsp+40]
  jmp .out
.err:
  mov rax, -1
.out:
  mov rsp, rbx
  pop rbx
  ret
else
  mov edx, edx
  xor eax, eax
  xor edi, edi
  syscall
  ret
end if
''')
helper('_io_getc',r'''
_io_getc:
  sub rsp, 24
  lea rsi, [rsp]
  mov edx, 1
  call _io_read
  cmp rax, 1
  jne .e
  movzx eax, byte [rsp]
  add rsp, 24
  ret
.e:
  mov rax, -1
  add rsp, 24
  ret
''',['_io_read'])
helper('_io_line',r'''
_io_line:
  push rbx
  push r12
  push r13
  mov rbx, rsi
  lea r12, [rdx-1]
  xor r13d, r13d
.l:
  call _io_getc
  cmp rax, -1
  je .eof
  cmp al, 10
  je .done
  cmp al, 13
  je .l
  cmp r13, r12
  jae .l
  mov [rbx+r13], al
  inc r13
  jmp .l
.eof:
  test r13, r13
  jnz .done
  mov byte [rbx], 0
  mov rax, -1
  jmp .out
.done:
  mov byte [rbx+r13], 0
  mov rax, r13
.out:
  pop r13
  pop r12
  pop rbx
  ret
''',['_io_getc'])
helper('_io_num',r'''
_io_num:
  sub rsp, 56
  lea rsi, [rsp]
  mov edx, 40
  call _io_line
  test rax, rax
  js .z
  lea rsi, [rsp]
  xor eax, eax
  xor ecx, ecx
.sp:
  movzx edx, byte [rsi]
  cmp dl, 32
  je .skip
  cmp dl, 9
  jne .sg
.skip:
  inc rsi
  jmp .sp
.sg:
  cmp dl, 45
  jne .dg
  mov ecx, 1
  inc rsi
.dg:
  movzx edx, byte [rsi]
  sub edx, 48
  cmp edx, 9
  ja .end
  imul rax, rax, 10
  add rax, rdx
  inc rsi
  jmp .dg
.end:
  test ecx, ecx
  jz .ok
  neg rax
.ok:
  add rsp, 56
  ret
.z:
  xor eax, eax
  add rsp, 56
  ret
''',['_io_line'])
helper('_io_wfile',r'''
if TARGET = 1
_io_wfile:
  push rbx
  push rsi
  push rdi
  push r12
  mov rbx, rsp
  and rsp, -16
  sub rsp, 112
  mov [rsp+64], rdx
  mov [rsp+72], r8
  mov [rsp+80], r9
  mov edx, 80000000h
  mov r8d, 1
  mov eax, 3
  test r9d, r9d
  jz .a
  mov edx, 40000000h
  xor r8d, r8d
  mov eax, 2
  cmp r9d, 2
  jne .a
  mov edx, 4
  mov eax, 4
.a:
  xor r9d, r9d
  mov [rsp+32], rax
  mov qword [rsp+40], 80h
  mov qword [rsp+48], 0
  call [CreateFileA]
  cmp rax, -1
  je .fail
  mov r12, rax
  mov rcx, r12
  mov rdx, [rsp+64]
  mov r8, [rsp+72]
  lea r9, [rsp+88]
  mov qword [rsp+32], 0
  cmp qword [rsp+80], 0
  jne .w
  call [ReadFile]
  jmp .d
.w:
  call [WriteFile]
.d:
  mov esi, eax
  mov rcx, r12
  call [CloseHandle]
  test esi, esi
  jz .fail
  mov eax, [rsp+88]
  jmp .out
.fail:
  mov rax, -1
.out:
  mov rsp, rbx
  pop r12
  pop rdi
  pop rsi
  pop rbx
  ret
_io_wattr:
  push rbx
  mov rbx, rsp
  and rsp, -16
  sub rsp, 48
  call [GetFileAttributesA]
  mov rsp, rbx
  pop rbx
  ret
_io_wdel:
  push rbx
  mov rbx, rsp
  and rsp, -16
  sub rsp, 48
  call [DeleteFileA]
  mov rsp, rbx
  pop rbx
  ret
end if
''')
helper('_io_run',r'''
_io_run:
if TARGET = 2
  push rbx
  push r12
  mov rbx, rdi
  sub rsp, 160
  mov dword [rsp+32], 'sh'
  mov dword [rsp+36], '-c'
  mov rax, '/bin/sh'
  mov [rsp+40], rax
  mov rax, 'PATH=/us'
  mov [rsp+64], rax
  mov rax, 'r/local/'
  mov [rsp+72], rax
  mov rax, 'bin:/usr'
  mov [rsp+80], rax
  mov rax, '/bin:/bi'
  mov [rsp+88], rax
  mov word [rsp+96], 'n'
  lea rax, [rsp+32]
  mov [rsp], rax
  lea rax, [rsp+36]
  mov [rsp+8], rax
  mov [rsp+16], rbx
  mov qword [rsp+24], 0
  lea rax, [rsp+64]
  mov [rsp+104], rax
  mov qword [rsp+112], 0
  mov eax, 58
  syscall
  test eax, eax
  jnz .parent
  lea rdi, [rsp+40]
  mov rsi, rsp
  lea rdx, [rsp+104]
  mov eax, 59
  syscall
  mov eax, 231
  mov edi, 127
  syscall
.parent:
  js .fail
  mov edi, eax
  lea rsi, [rsp+120]
  xor edx, edx
  xor r10d, r10d
  mov eax, 61
  syscall
  test rax, rax
  js .fail
  mov eax, [rsp+120]
  mov ecx, eax
  and ecx, 7Fh
  jz .exit
  lea eax, [rcx+128]
  jmp .done
.exit:
  shr eax, 8
  and eax, 255
  jmp .done
.fail:
  mov rax, -1
.done:
  add rsp, 160
  pop r12
  pop rbx
  ret
else
  push rbx
  push rsi
  push rdi
  mov rbx, rsp
  and rsp, -16
  sub rsp, 1312
  mov rsi, rdi
  lea rdi, [rsp+224]
  mov rax, 'cmd.exe '
  mov [rdi], rax
  add rdi, 8
  mov dword [rdi], '/c '
  add rdi, 3
  mov ecx, 1000
.c:
  lodsb
  test al, al
  jz .cd
  stosb
  dec ecx
  jnz .c
.cd:
  mov byte [rdi], 0
  lea rdi, [rsp+80]
  xor eax, eax
  mov ecx, 13
  rep stosq
  mov dword [rsp+80], 104
  xor ecx, ecx
  lea rdx, [rsp+224]
  xor r8d, r8d
  xor r9d, r9d
  mov qword [rsp+32], 1
  mov qword [rsp+40], 0
  mov qword [rsp+48], 0
  mov qword [rsp+56], 0
  lea rax, [rsp+80]
  mov [rsp+64], rax
  lea rax, [rsp+192]
  mov [rsp+72], rax
  call [CreateProcessA]
  test eax, eax
  jz .fail
  mov rcx, [rsp+192]
  mov edx, -1
  call [WaitForSingleObject]
  mov rcx, [rsp+192]
  lea rdx, [rsp+1256]
  call [GetExitCodeProcess]
  mov rcx, [rsp+192]
  call [CloseHandle]
  mov rcx, [rsp+200]
  call [CloseHandle]
  mov eax, [rsp+1256]
  jmp .out
.fail:
  mov rax, -1
.out:
  mov rsp, rbx
  pop rdi
  pop rsi
  pop rbx
  ret
end if
''')
helper('_ui_num',r'''
_ui_num:
  push rbx
  sub rsp, 16
  lea rbx, [rsp+16]
  mov ecx, 10
.d:
  xor edx, edx
  div ecx
  add dl, 48
  dec rbx
  mov [rbx], dl
  test eax, eax
  jnz .d
.c:
  lea rdx, [rsp+16]
  cmp rbx, rdx
  jae .e
  mov al, [rbx]
  mov [rdi], al
  inc rdi
  inc rbx
  jmp .c
.e:
  add rsp, 16
  pop rbx
  ret
''')
helper('_ui_move',r'''
_ui_move:
  push rbx
  sub rsp, 48
  mov ebx, eax
  mov edx, ecx
  test ebx, ebx
  jns .x
  xor ebx, ebx
.x:
  test edx, edx
  jns .y
  xor edx, edx
.y:
  mov byte [rsp], 27
  mov byte [rsp+1], 91
  lea rdi, [rsp+2]
  lea eax, [rdx+1]
  call _ui_num
  mov byte [rdi], 59
  inc rdi
  lea eax, [rbx+1]
  call _ui_num
  mov byte [rdi], 72
  inc rdi
  mov rsi, rsp
  mov rdx, rdi
  sub rdx, rsi
  call _aeloxis_write
  add rsp, 48
  pop rbx
  ret
''',['_ui_num'])

import struct as _st
def _dq(v): return 'dq 0x%016X'%_st.unpack('<Q',_st.pack('<d',v))[0]
_XYZ_M=[3.2406,-1.5372,-0.4986,-0.9689,1.8758,0.0415,0.0557,-0.2040,1.0570]
_XYZ_K=_XYZ_M+[1/255.0,1/2.4,0.0031308,12.92,1.055,0.055,255.0,0.5,0.0,1.0]
helper('_ui_xyz',r"""
_ui_xyz:
  push rbx
  push r12
  push r13
  push r14
  sub rsp, 104
  jmp .code
.k:
"""+'\n'.join('  '+_dq(v) for v in _XYZ_K)+r"""
.code:
  lea rbx, [.k]
  mov r12d, esi
  cvtsi2sd xmm0, eax
  cvtsi2sd xmm1, ecx
  cvtsi2sd xmm2, edx
  movsd xmm3, [rbx+72]
  mulsd xmm0, xmm3
  mulsd xmm1, xmm3
  mulsd xmm2, xmm3
  xor r13d, r13d
.ch:
  lea rax, [r13+r13*2]
  lea r14, [rbx+rax*8]
  movsd xmm3, [r14]
  mulsd xmm3, xmm0
  movsd xmm4, [r14+8]
  mulsd xmm4, xmm1
  addsd xmm3, xmm4
  movsd xmm4, [r14+16]
  mulsd xmm4, xmm2
  addsd xmm3, xmm4
  movsd xmm4, [rbx+136]
  maxsd xmm3, xmm4
  movsd xmm4, [rbx+144]
  minsd xmm3, xmm4
  movsd xmm5, [rbx+88]
  comisd xmm5, xmm3
  jb .pw
  mulsd xmm3, [rbx+96]
  jmp .sc
.pw:
  movsd [rsp+64], xmm3
  fld qword [rbx+80]
  fld qword [rsp+64]
  fyl2x
  fld st0
  frndint
  fsub st1, st0
  fxch
  f2xm1
  fld1
  faddp
  fscale
  fstp st1
  fstp qword [rsp+72]
  movsd xmm3, [rsp+72]
  mulsd xmm3, [rbx+104]
  subsd xmm3, [rbx+112]
.sc:
  mulsd xmm3, [rbx+120]
  addsd xmm3, [rbx+128]
  cvttsd2si eax, xmm3
  test eax, eax
  jns .p
  xor eax, eax
.p:
  cmp eax, 255
  jbe .q
  mov eax, 255
.q:
  mov [rsp+r13*4], eax
  inc r13d
  cmp r13d, 3
  jb .ch
  mov byte [rsp+16], 27
  mov byte [rsp+17], 91
  lea rdi, [rsp+18]
  mov word [rdi], '38'
  test r12d, r12d
  jnz .f
  mov word [rdi], '48'
.f:
  mov byte [rdi+2], 59
  mov byte [rdi+3], 50
  mov byte [rdi+4], 59
  add rdi, 5
  mov eax, [rsp]
  call _ui_num
  mov byte [rdi], 59
  inc rdi
  mov eax, [rsp+4]
  call _ui_num
  mov byte [rdi], 59
  inc rdi
  mov eax, [rsp+8]
  call _ui_num
  mov byte [rdi], 109
  inc rdi
  lea rsi, [rsp+16]
  mov rdx, rdi
  sub rdx, rsi
  call _aeloxis_write
  add rsp, 104
  pop r14
  pop r13
  pop r12
  pop rbx
  ret
""",['_ui_num'])
helper('_ui_sgr',r'''
_ui_sgr:
  push rbx
  sub rsp, 32
  mov byte [rsp], 27
  mov byte [rsp+1], 91
  lea rdi, [rsp+2]
  mov ebx, ecx
  test eax, eax
  js .def
  mov word [rdi], '38'
  test ebx, ebx
  jnz .f
  mov word [rdi], '48'
.f:
  add rdi, 2
  mov byte [rdi], 59
  mov byte [rdi+1], 53
  mov byte [rdi+2], 59
  add rdi, 3
  and eax, 255
  call _ui_num
  jmp .end
.def:
  mov word [rdi], '39'
  test ebx, ebx
  jnz .d2
  mov word [rdi], '49'
.d2:
  add rdi, 2
.end:
  mov byte [rdi], 109
  inc rdi
  mov rsi, rsp
  mov rdx, rdi
  sub rdx, rsi
  call _aeloxis_write
  add rsp, 32
  pop rbx
  ret
''',['_ui_num'])
helper('_ui_rep',r'''
_ui_rep:
  push rbx
  sub rsp, 208
  test ecx, ecx
  jle .z
  cmp ecx, 200
  jbe .ok
  mov ecx, 200
.ok:
  mov rdi, rsp
  mov ebx, ecx
  rep stosb
  mov rsi, rsp
  mov edx, ebx
  call _aeloxis_write
.z:
  add rsp, 208
  pop rbx
  ret
''')
helper('_ui_box',r'''
_ui_box:
  push rbx
  push r12
  push r13
  push r14
  push r15
  mov ebx, eax
  mov r12d, ecx
  mov r13d, edx
  mov r14d, r8d
  cmp r13d, 2
  jl .out
  cmp r14d, 2
  jl .out
  mov eax, ebx
  mov ecx, r12d
  call _ui_move
  mov al, 43
  mov ecx, 1
  call _ui_rep
  mov al, 45
  lea ecx, [r13-2]
  call _ui_rep
  mov al, 43
  mov ecx, 1
  call _ui_rep
  mov r15d, 1
.rows:
  lea ecx, [r14-1]
  cmp r15d, ecx
  jae .bottom
  mov eax, ebx
  lea ecx, [r12+r15]
  call _ui_move
  mov al, 124
  mov ecx, 1
  call _ui_rep
  lea eax, [rbx+r13-1]
  lea ecx, [r12+r15]
  call _ui_move
  mov al, 124
  mov ecx, 1
  call _ui_rep
  inc r15d
  jmp .rows
.bottom:
  mov eax, ebx
  lea ecx, [r12+r14-1]
  call _ui_move
  mov al, 43
  mov ecx, 1
  call _ui_rep
  mov al, 45
  lea ecx, [r13-2]
  call _ui_rep
  mov al, 43
  mov ecx, 1
  call _ui_rep
.out:
  pop r15
  pop r14
  pop r13
  pop r12
  pop rbx
  xor eax, eax
  ret
''',['_ui_move','_ui_rep'])
helper('_ui_raw',r'''
_ui_raw:
if TARGET = 2
  push rbx
  mov ebx, eax
  sub rsp, 64
  mov eax, 16
  xor edi, edi
  mov esi, 5401h
  mov rdx, rsp
  syscall
  test eax, eax
  jnz .out
  test ebx, ebx
  jz .off
  and dword [rsp+12], not 10
  mov byte [rsp+22], 0
  mov byte [rsp+23], 1
  jmp .set
.off:
  or dword [rsp+12], 10
.set:
  mov eax, 16
  xor edi, edi
  mov esi, 5402h
  mov rdx, rsp
  syscall
.out:
  add rsp, 64
  pop rbx
  ret
else
  push rbx
  push rsi
  mov ebx, eax
  mov rsi, rsp
  and rsp, -16
  sub rsp, 64
  mov ecx, -10
  call [GetStdHandle]
  mov [rsp+48], rax
  mov rcx, rax
  lea rdx, [rsp+40]
  call [GetConsoleMode]
  test eax, eax
  jz .out
  mov eax, [rsp+40]
  test ebx, ebx
  jz .off
  and eax, not 7
  jmp .set
.off:
  or eax, 7
.set:
  mov rcx, [rsp+48]
  mov edx, eax
  call [SetConsoleMode]
.out:
  mov rsp, rsi
  pop rsi
  pop rbx
  ret
end if
''')
helper('_ui_vt',r'''
_ui_vt:
if TARGET = 1
  push rbx
  push rsi
  mov rsi, rsp
  and rsp, -16
  sub rsp, 64
  mov ecx, -11
  call [GetStdHandle]
  mov [rsp+48], rax
  mov rcx, rax
  lea rdx, [rsp+40]
  call [GetConsoleMode]
  test eax, eax
  jz .out
  mov edx, [rsp+40]
  or edx, 4
  mov rcx, [rsp+48]
  call [SetConsoleMode]
.out:
  mov rsp, rsi
  pop rsi
  pop rbx
  ret
else
  ret
end if
''')
helper('_ui_size',r'''
_ui_size:
if TARGET = 2
  sub rsp, 24
  mov eax, 16
  mov edi, 1
  mov esi, 5413h
  mov rdx, rsp
  syscall
  test eax, eax
  jnz .def
  movzx edx, word [rsp]
  movzx eax, word [rsp+2]
  test eax, eax
  jz .def
  test edx, edx
  jz .def
  add rsp, 24
  ret
.def:
  mov eax, 80
  mov edx, 24
  add rsp, 24
  ret
else
  push rbx
  push rsi
  mov rsi, rsp
  and rsp, -16
  sub rsp, 80
  mov ecx, -11
  call [GetStdHandle]
  mov rcx, rax
  lea rdx, [rsp+32]
  call [GetConsoleScreenBufferInfo]
  test eax, eax
  jz .def
  movsx eax, word [rsp+46]
  movsx ecx, word [rsp+42]
  sub eax, ecx
  inc eax
  movsx edx, word [rsp+48]
  movsx ecx, word [rsp+44]
  sub edx, ecx
  inc edx
  jmp .out
.def:
  mov eax, 80
  mov edx, 24
.out:
  mov rsp, rsi
  pop rsi
  pop rbx
  ret
end if
''')

def closure(names):
    out=[]
    def add(n):
        for d in DEP[n]: add(d)
        if n not in out: out.append(n)
    for n in names: add(n)
    return out

def cmd(name,nargs,helpers,body,needs='os'):
    t='cmd %s %d %s\n'%(name,nargs,needs)
    for h in closure(helpers):
        t+='  if ~ definite %s_end\n    jmp %s_skip\n'%(h,h)
        t+='\n'.join('    '+l if l.strip() else l for l in H[h].split('\n'))+'\n'
        t+='  %s_skip:\n    %s_end = 1\n  end if\n'%(h,h)
    t+='\n'.join('  '+l for l in body.split('\n') if l.strip())+'\n'
    return t

def strlit(label,bytes_):
    return '  jmp %s_a\n%s_s: db %s\n%s_a:\n'%(label,label,bytes_,label)

io=[]
docs_io=[
 ('read_in(buf, max)','read up to max raw bytes from the input (stdin) into the memory at buf; returns how many (0 = the input ended, negative = error)'),
 ('input_line(buf, max)','read one line of text into buf (max bytes including the 0 at the end; the newline is dropped); returns its length, or -1 when the input has ended'),
 ('input_num()','read one line and return it as a number (spaces and a leading - allowed; 0 when the input has ended)'),
 ('out_bytes(p, n)','write n raw bytes at p to the output (no newline added)'),
 ('put_char(c)','write one byte (a character code, e.g. 65 = A) to the output'),
 ('file_read(path, buf, max)','read up to max bytes of the file whose name is the zero-terminated text path into buf; returns the bytes read, or -1 (no such file / no access)'),
 ('file_write(path, p, n)','create (or empty) the file path and write n bytes from p into it; returns the bytes written, or -1'),
 ('file_append(path, p, n)','add n bytes from p to the END of the file path (created if it does not exist); returns the bytes written, or -1'),
 ('file_exists(path)','1 if the file path exists, else 0'),
 ('file_delete(path)','delete the file path; 0 = done, -1 = failed'),
 ('sys_run(cmd)','run an OS command line and wait for it (Linux: /bin/sh -c cmd ; Windows: cmd.exe /c cmd); returns its exit code, -1 = could not start'),
 ('sys_name()','which OS runs this program: 1 = Windows, 2 = Linux'),
]
io.append('read_in',) if False else None
cmds=[]
cmds.append(cmd('read_in',2,['_io_read'],'''
mov rsi, rax
mov rdx, rcx
call _io_read
'''))
cmds.append(cmd('input_line',2,['_io_line'],'''
mov rsi, rax
mov rdx, rcx
cmp rdx, 2
jb .bad
call _io_line
jmp .o
.bad:
mov rax, -1
.o:
'''))
cmds.append(cmd('input_num',0,['_io_num'],'''
call _io_num
'''))
cmds.append(cmd('out_bytes',2,[],'''
mov rsi, rax
mov rdx, rcx
call _aeloxis_write
xor eax, eax
'''))
cmds.append(cmd('put_char',1,[],'''
push rax
mov rsi, rsp
mov edx, 1
call _aeloxis_write
pop rax
'''))
LINUX_FILE=lambda flags,mode,sysrw: '''
push rbx
push r12
push r13
mov rdi, rax
mov r12, rcx
mov r13, rdx
mov esi, %s
mov edx, %s
mov eax, 2
syscall
test rax, rax
js .fail
mov rbx, rax
mov rdi, rbx
mov rsi, r12
mov rdx, r13
mov eax, %d
syscall
mov r12, rax
mov rdi, rbx
mov eax, 3
syscall
mov rax, r12
jmp .out
.fail:
mov rax, -1
.out:
pop r13
pop r12
pop rbx
''' % (flags,mode,sysrw)
cmds.append(cmd('file_read',3,['_io_wfile'],'''
if TARGET = 1
mov r8, rdx
mov rdx, rcx
mov rcx, rax
xor r9d, r9d
call _io_wfile
else
'''+LINUX_FILE('0','0',0)+'''
end if
'''))
cmds.append(cmd('file_write',3,['_io_wfile'],'''
if TARGET = 1
mov r8, rdx
mov rdx, rcx
mov rcx, rax
mov r9d, 1
call _io_wfile
else
'''+LINUX_FILE('241h','1A4h',1)+'''
end if
'''))
cmds.append(cmd('file_append',3,['_io_wfile'],'''
if TARGET = 1
mov r8, rdx
mov rdx, rcx
mov rcx, rax
mov r9d, 2
call _io_wfile
else
'''+LINUX_FILE('441h','1A4h',1)+'''
end if
'''))
cmds.append(cmd('file_exists',1,['_io_wfile'],'''
if TARGET = 1
mov rcx, rax
call _io_wattr
xor ecx, ecx
cmp eax, -1
setne cl
mov eax, ecx
else
mov rdi, rax
xor esi, esi
mov eax, 21
syscall
xor ecx, ecx
test rax, rax
sete cl
mov eax, ecx
end if
'''))
cmds.append(cmd('file_delete',1,['_io_wfile'],'''
if TARGET = 1
mov rcx, rax
call _io_wdel
test eax, eax
jz .f
xor eax, eax
jmp .o
.f:
mov rax, -1
.o:
else
mov rdi, rax
mov eax, 87
syscall
test rax, rax
jz .o
mov rax, -1
.o:
end if
'''))
cmds.append(cmd('sys_run',1,['_io_run'],'''
mov rdi, rax
mov rcx, rax
call _io_run
'''))
cmds.append(cmd('sys_name',0,[],'''
if TARGET = 1
mov eax, 1
else
mov eax, 2
end if
'''))
hdr_io='''name: io
desc: input and output, files, and running OS commands (stdin, stdout, files, the shell)
hint: memory works on raw addresses (alloc gives you one); text arguments are the zero-terminated texts you write in quotes. Linux and Windows. The Windows code is assembled but was never run on a real Windows machine
'''
open(R+'/inc_src/io/inc.txt','w').write(hdr_io+''.join('doc %-38s %s\n'%d for d in docs_io)+''.join(cmds))

# ------------------------------------------------------------------ ui
docs_ui=[
 ('ui_start()','start a text screen: raw keys (no echo, no Enter needed), cursor hidden, screen cleared (Windows: also turns on colour codes)'),
 ('ui_stop()','give the terminal back: normal keys, cursor shown, colours reset'),
 ('ui_clear()','clear the screen and put the cursor at the top left'),
 ('ui_move(x, y)','move the cursor to column x, row y (0 = top left)'),
 ('ui_text(x, y, s)','write the text s at column x, row y'),
 ('ui_xyz(x, y, z)','set the text colour from CIE XYZ (D65): each value 0..255 means 0.0..1.0 (Y = brightness), converted to sRGB and sent as true colour. Out-of-gamut colours are clamped. Also: ui_xyz(\'x:120\', \'y:200\', \'z:80\')'),
 ('ui_bgxyz(x, y, z)','same as ui_xyz but for the background'),
 ('ui_color(fg, bg)','set text colour and background: 0..255 (the 256-colour palette: 0-7 normal, 8-15 bright, 16-231 cube, 232-255 greys), or -1 = the default'),
 ('ui_reset()','back to the default colours'),
 ('ui_cursor(on)','show (1) or hide (0) the cursor'),
 ('ui_box(x, y, w, h)','draw a frame with + - | characters; its top left corner is at x, y; w and h are the outside size'),
 ('ui_key()','wait for one key and return its code (-1 = the input ended). Arrow keys arrive as three codes: 27, 91, then 65 up / 66 down / 67 right / 68 left'),
 ('ui_cols()','width of the screen in characters (80 when unknown)'),
 ('ui_rows()','height of the screen in lines (24 when unknown)'),
]
ui=[]
ui.append(cmd('ui_start',0,['_ui_vt','_ui_raw','_ui_move'],'''
call _ui_vt
mov eax, 1
call _ui_raw
'''+strlit('.hs','27,"[?25l",27,"[2J",27,"[H"')+'''
lea rsi, [.hs_s]
mov edx, .hs_a - .hs_s
call _aeloxis_write
xor eax, eax
'''))
ui.append(cmd('ui_stop',0,['_ui_raw'],'''
xor eax, eax
call _ui_raw
'''+strlit('.st','27,"[0m",27,"[?25h",27,"[2J",27,"[H"')+'''
lea rsi, [.st_s]
mov edx, .st_a - .st_s
call _aeloxis_write
xor eax, eax
'''))
ui.append(cmd('ui_clear',0,[],strlit('.cl','27,"[2J",27,"[H"')+'''
lea rsi, [.cl_s]
mov edx, .cl_a - .cl_s
call _aeloxis_write
xor eax, eax
'''))
ui.append(cmd('ui_move',2,['_ui_move'],'''
call _ui_move
xor eax, eax
'''))
ui.append(cmd('ui_text',3,['_ui_move'],'''
push rdx
call _ui_move
pop rsi
mov rdx, rsi
.l:
cmp byte [rdx], 0
je .e
inc rdx
jmp .l
.e:
sub rdx, rsi
call _aeloxis_write
xor eax, eax
'''))
ui.append(cmd('ui_color',2,['_ui_sgr'],'''
push rcx
mov ecx, 1
call _ui_sgr
pop rax
xor ecx, ecx
call _ui_sgr
xor eax, eax
'''))
ui.append(cmd('ui_xyz',3,['_ui_xyz'],'''
mov esi, 1
call _ui_xyz
xor eax, eax
'''))
ui.append(cmd('ui_bgxyz',3,['_ui_xyz'],'''
xor esi, esi
call _ui_xyz
xor eax, eax
'''))
ui.append(cmd('ui_reset',0,[],strlit('.rs','27,"[0m"')+'''
lea rsi, [.rs_s]
mov edx, .rs_a - .rs_s
call _aeloxis_write
xor eax, eax
'''))
ui.append(cmd('ui_cursor',1,[],'''
jmp .a
.on: db 27,"[?25h"
.off: db 27,"[?25l"
.a:
lea rsi, [.off]
test rax, rax
jz .w
lea rsi, [.on]
.w:
mov edx, 6
call _aeloxis_write
xor eax, eax
'''))
ui.append(cmd('ui_box',4,['_ui_box'],'''
call _ui_box
'''))
ui.append(cmd('ui_key',0,['_io_getc'],'''
call _io_getc
'''))
ui.append(cmd('ui_cols',0,['_ui_size'],'''
call _ui_size
'''))
ui.append(cmd('ui_rows',0,['_ui_size'],'''
call _ui_size
mov eax, edx
'''))
hdr_ui='''name: ui
desc: text-mode screens: move the cursor, colours, boxes, text at a position, single key presses (ANSI terminal)
hint: works in a terminal / console window. Use ui_start() first and ui_stop() at the end. Needs in:os. Windows console colours need Windows 10 or newer. The Windows code is assembled but was never run on a real Windows machine
'''
opts_ui=''.join('opt ui_color %s %d\n'%(w,v) for w,v in [('black',0),('red',1),('green',2),('yellow',3),('blue',4),('magenta',5),('cyan',6),('white',7),('gray',8),('bright_red',9),('bright_green',10),('bright_yellow',11),('bright_blue',12),('bright_magenta',13),('bright_cyan',14),('bright_white',15)])+'opt ui_cursor on 1\nopt ui_cursor off 0\n'+''.join('optn %s %s 0 255\n'%(c,a) for c in ('ui_xyz','ui_bgxyz') for a in ('x:','y:','z:'))
open(R+'/inc_src/ui/inc.txt','w').write(hdr_ui+''.join('doc %-38s %s\n'%d for d in docs_ui)+opts_ui+''.join(ui))
print('io:',len(cmds),'commands  ui:',len(ui),'commands')
