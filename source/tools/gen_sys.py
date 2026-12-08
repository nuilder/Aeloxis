#!/usr/bin/env python3
# generates inc_src/sys/inc.txt : OS commands (process, arguments, environment, folders, file size / append / rename, time)
# Linux = system calls (TARGET = 2), Windows = kernel32 (TARGET = 1; assembled, never run on a real Windows machine)
import os
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WSAVE='''  push rbx
  mov rbx, rsp
  and rsp, -16
  sub rsp, 96
'''
WREST='''  mov rsp, rbx
  pop rbx
'''
def ind(t): return ''.join('  '+l+'\n' if l.strip() else '' for l in t.strip('\n').split('\n'))
def cmd(name,n,lin,win):
    t='cmd %s %d os\n'%(name,n)
    t+='  if TARGET = 1\n'+ind(win)+'  else\n'+ind(lin)+'  end if\n'
    return t
docs=[]; out=[]
def add(sig,doc,name,n,lin,win):
    docs.append('doc %-34s%s'%(sig,doc)); out.append(cmd(name,n,lin,win))
LSAVE='push rdi\npush rsi\n'; LREST='pop rsi\npop rdi\n'
add('sys_pid()','process id of this program','sys_pid',0,'mov eax, 39\nsyscall','''
call_pid:
'''.replace('call_pid:\n','')+WSAVE+'call [GetCurrentProcessId]\n'+WREST)
add('unix_time()','seconds since 1970-01-01 (UTC wall clock)','unix_time',0,
'''sub rsp, 16
xor edi, edi
mov rsi, rsp
mov eax, 228
syscall
mov rax, [rsp]
add rsp, 16''',WSAVE+'''lea rcx, [rsp+32]
call [GetSystemTimeAsFileTime]
mov rax, [rsp+32]
'''+WREST+'''xor edx, edx
mov ecx, 10000000
div rcx
mov rcx, 11644473600
sub rax, rcx''')
add('sys_yield()','let another thread / process run now; returns 0','sys_yield',0,'mov eax, 24\nsyscall\nxor eax, eax',WSAVE+'call [SwitchToThread]\n'+WREST+'xor eax, eax')
add('file_size(path)','size in bytes of the file path (Windows: up to 4 GB), or -1','file_size',1,
LSAVE+'''mov rdi, rax
xor esi, esi
xor edx, edx
mov eax, 2
syscall
test rax, rax
js .f
mov r8, rax
mov rdi, r8
xor esi, esi
mov edx, 2
mov eax, 8
syscall
mov r9, rax
mov rdi, r8
mov eax, 3
syscall
mov rax, r9
jmp .o
.f:
mov rax, -1
.o:
'''+LREST,
WSAVE+'''mov rcx, rax
mov edx, 80000000h
mov r8d, 1
xor r9d, r9d
mov qword [rsp+32], 3
mov qword [rsp+40], 80h
mov qword [rsp+48], 0
call [CreateFileA]
cmp rax, -1
je .f
mov [rsp+56], rax
mov rcx, rax
xor edx, edx
call [GetFileSize]
mov [rsp+64], rax
mov rcx, [rsp+56]
call [CloseHandle]
mov eax, [rsp+64]
cmp eax, -1
jne .o
.f:
mov rax, -1
.o:
'''+WREST)
add('file_append(path, p, n)','add n bytes from p to the end of the file path (created if missing); returns the bytes written, or -1','file_append',3,
LSAVE+'''mov r8, rcx
mov r9, rdx
mov rdi, rax
mov esi, 441h
mov edx, 1A4h
mov eax, 2
syscall
test rax, rax
js .f
mov r10, rax
mov rdi, r10
mov rsi, r8
mov rdx, r9
mov eax, 1
syscall
mov r9, rax
mov rdi, r10
mov eax, 3
syscall
mov rax, r9
jmp .o
.f:
mov rax, -1
.o:
'''+LREST,
WSAVE+'''mov [rsp+64], rcx
mov [rsp+72], rdx
mov rcx, rax
mov edx, 4
xor r8d, r8d
xor r9d, r9d
mov qword [rsp+32], 4
mov qword [rsp+40], 80h
mov qword [rsp+48], 0
call [CreateFileA]
cmp rax, -1
je .f
mov [rsp+56], rax
mov rcx, rax
mov rdx, [rsp+64]
mov r8, [rsp+72]
lea r9, [rsp+80]
mov qword [rsp+32], 0
call [WriteFile]
mov [rsp+88], rax
mov rcx, [rsp+56]
call [CloseHandle]
cmp qword [rsp+88], 0
je .f
mov eax, [rsp+80]
jmp .o
.f:
mov rax, -1
.o:
'''+WREST)
add('dir_make(path)','create the folder path; 0 = done, -1 = failed (it exists, or no access)','dir_make',1,
LSAVE+'''mov rdi, rax
mov esi, 1EDh
mov eax, 83
syscall
test rax, rax
mov rax, 0
jz .o
mov rax, -1
.o:
'''+LREST,
WSAVE+'''mov rcx, rax
xor edx, edx
call [CreateDirectoryA]
test eax, eax
mov rax, -1
jz .o
xor eax, eax
.o:
'''+WREST)
add('file_rename(from, to)','rename / move a file or folder; 0 = done, -1 = failed','file_rename',2,
LSAVE+'''mov rdi, rax
mov rsi, rcx
mov eax, 82
syscall
test rax, rax
mov rax, 0
jz .o
mov rax, -1
.o:
'''+LREST,
WSAVE+'''mov rdx, rcx
mov rcx, rax
call [MoveFileA]
test eax, eax
mov rax, -1
jz .o
xor eax, eax
.o:
'''+WREST)
add('cwd_get(buf, max)','write the current folder (as text) into buf; returns its length, or -1','cwd_get',2,
LSAVE+'''mov rdi, rax
mov rsi, rcx
mov eax, 79
syscall
test rax, rax
jle .f
dec rax
jmp .o
.f:
mov rax, -1
.o:
'''+LREST,
WSAVE+'''mov [rsp+64], rcx
mov rdx, rax
call [GetCurrentDirectoryA]
test eax, eax
jz .f
cmp rax, [rsp+64]
jb .o
.f:
mov rax, -1
.o:
'''+WREST)
add('env_get(name, buf, max)','write the value of the environment variable name (text) into buf (zero-terminated, at most max bytes); returns its length, or -1','env_get',3,
'''push rdi
push rsi
push r12
push r13
push r14
push rbx
mov r12, rax
mov r13, rcx
mov r14, rdx
sub rsp, 32768
jmp .go
.path: db '/proc/self/environ', 0
.go:
lea rdi, [.path]
xor esi, esi
xor edx, edx
mov eax, 2
syscall
test rax, rax
js .none
mov rbx, rax
mov rdi, rbx
mov rsi, rsp
mov edx, 32768
xor eax, eax
syscall
mov r8, rax
mov rdi, rbx
mov eax, 3
syscall
test r8, r8
jle .none
mov rsi, rsp
lea rbx, [rsp+r8]
.ent:
cmp rsi, rbx
jae .none
mov r9, r12
mov r10, rsi
.cmp:
mov al, [r9]
test al, al
jz .nameend
cmp al, [r10]
jne .skip
inc r9
inc r10
jmp .cmp
.nameend:
cmp byte [r10], '='
je .found
.skip:
cmp rsi, rbx
jae .none
cmp byte [rsi], 0
je .skipd
inc rsi
jmp .skip
.skipd:
inc rsi
jmp .ent
.found:
inc r10
xor eax, eax
test r14, r14
jle .none
.cp:
mov dl, [r10+rax]
test dl, dl
jz .cpe
lea rcx, [r14-1]
cmp rax, rcx
jae .cpe
mov [r13+rax], dl
inc rax
jmp .cp
.cpe:
mov byte [r13+rax], 0
jmp .out
.none:
mov rax, -1
.out:
add rsp, 32768
pop rbx
pop r14
pop r13
pop r12
pop rsi
pop rdi''',
WSAVE+'''mov r8, rdx
mov [rsp+64], rdx
mov rdx, rcx
mov rcx, rax
call [GetEnvironmentVariableA]
test eax, eax
jz .f
cmp rax, [rsp+64]
jb .o
.f:
mov rax, -1
.o:
'''+WREST)
# arguments : Linux reads /proc/self/cmdline (arguments separated by 0) ; Windows parses GetCommandLineA
ARGLIN_READ='''push rdi
push rsi
push r12
push r13
push r14
push rbx
sub rsp, 32768
jmp .go
.path: db '/proc/self/cmdline', 0
.go:
lea rdi, [.path]
xor esi, esi
xor edx, edx
mov eax, 2
syscall
test rax, rax
js .none
mov rbx, rax
mov rdi, rbx
mov rsi, rsp
mov edx, 32768
xor eax, eax
syscall
mov r8, rax
mov rdi, rbx
mov eax, 3
syscall
test r8, r8
jle .none
mov rsi, rsp
lea rbx, [rsp+r8]
'''
add('arg_count()','number of command-line arguments, the program itself included (like argc)','arg_count',0,
ARGLIN_READ+'''xor eax, eax
.c:
cmp rsi, rbx
jae .out
cmp byte [rsi], 0
jne @f
inc eax
@@:
inc rsi
jmp .c
.none:
xor eax, eax
.out:
add rsp, 32768
pop rbx
pop r14
pop r13
pop r12
pop rsi
pop rdi''',
WSAVE+'''call [GetCommandLineA]
mov rsi, rax
xor eax, eax
.n:
.sp:
cmp byte [rsi], ' '
jne @f
inc rsi
jmp .sp
@@:
cmp byte [rsi], 0
je .o
inc eax
cmp byte [rsi], '"'
jne .plain
inc rsi
.q:
cmp byte [rsi], 0
je .o
cmp byte [rsi], '"'
je .qe
inc rsi
jmp .q
.qe:
inc rsi
jmp .n
.plain:
cmp byte [rsi], 0
je .o
cmp byte [rsi], ' '
je .n
inc rsi
jmp .plain
.o:
'''+WREST)
add('arg_get(i, buf, max)','write command-line argument i (0 = the program itself) into buf as zero-terminated text (at most max bytes); returns its length, or -1','arg_get',3,
ARGLIN_READ.replace('push rbx\nsub rsp, 32768','push rbx\nmov r12, rax\nmov r13, rcx\nmov r14, rdx\nsub rsp, 32768')+'''test r12, r12
js .none
.find:
test r12, r12
jz .copy
cmp rsi, rbx
jae .none
cmp byte [rsi], 0
jne @f
dec r12
@@:
inc rsi
jmp .find
.copy:
cmp rsi, rbx
jae .none
xor eax, eax
test r14, r14
jle .none
.cp:
mov dl, [rsi+rax]
test dl, dl
jz .cpe
lea rcx, [r14-1]
cmp rax, rcx
jae .cpe
mov [r13+rax], dl
inc rax
jmp .cp
.cpe:
mov byte [r13+rax], 0
jmp .out
.none:
mov rax, -1
.out:
add rsp, 32768
pop rbx
pop r14
pop r13
pop r12
pop rsi
pop rdi''',
WSAVE+'''mov [rsp+64], rax
mov [rsp+72], rcx
mov [rsp+80], rdx
call [GetCommandLineA]
mov rsi, rax
mov r8, [rsp+64]
test r8, r8
js .f
.n:
.sp:
cmp byte [rsi], ' '
jne @f
inc rsi
jmp .sp
@@:
cmp byte [rsi], 0
je .f
xor r9d, r9d
mov r10, rsi
cmp byte [rsi], '"'
jne .plain
inc rsi
mov r10, rsi
.q:
cmp byte [rsi], 0
je .got
cmp byte [rsi], '"'
je .got
inc rsi
jmp .q
.plain:
cmp byte [rsi], 0
je .got
cmp byte [rsi], ' '
je .got
inc rsi
jmp .plain
.got:
test r8, r8
jz .copy
dec r8
cmp byte [rsi], 0
je .f
inc rsi
jmp .n
.copy:
mov rcx, rsi
sub rcx, r10
mov rdx, [rsp+80]
test rdx, rdx
jle .f
dec rdx
cmp rcx, rdx
jbe @f
mov rcx, rdx
@@:
mov rdi, [rsp+72]
mov r11, rcx
xor eax, eax
.cp:
cmp rax, r11
jae .cpe
mov dl, [r10+rax]
mov [rdi+rax], dl
inc rax
jmp .cp
.cpe:
mov byte [rdi+rax], 0
jmp .o
.f:
mov rax, -1
.o:
'''+WREST)
hdr='''name: sys
desc: more OS commands: process id, command-line arguments, environment variables, folders, file size / append / rename, wall-clock time
hint: needs in:os. Text arguments are zero-terminated texts; buffers come from alloc(n). Linux uses system calls (arguments and environment are read from /proc/self), Windows uses kernel32 (assembled, never run on a real Windows machine)
'''
open(R+'/inc_src/sys/inc.txt','w').write(hdr+'\n'.join(docs)+'\n'+''.join(out))
print('sys: %d commands'%len(docs))
