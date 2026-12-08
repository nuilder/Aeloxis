#!/usr/bin/env python3
# สร้าง inc_src/opencl/inc.txt  (แพ็กเกจ in:opencl : ส่งงานให้ภาษา GPU = OpenCL C)
import os
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FN=['clGetPlatformIDs','clGetDeviceIDs','clCreateContext','clCreateCommandQueue','clCreateProgramWithSource','clBuildProgram',
    'clCreateKernel','clCreateBuffer','clEnqueueWriteBuffer','clEnqueueReadBuffer','clSetKernelArg','clEnqueueNDRangeKernel','clFinish']
I={n:i for i,n in enumerate(FN)}
PLAT,DEV,CTX,QUE,PROG,LASTERR=16,17,18,19,20,21
G=lambda s:'[rbx+%d]'%(s*8)
out=[]
def cmd(name,n,body):
    out.append('cmd %s %d none'%(name,n)); out.extend(('  '+l if l else '') for l in body.strip('\n').split('\n'))
HELPER='''
if ~ definite _cl_invoke
  jmp _cl_invoke_skip
_cl_invoke:
  if TARGET = 1 | definite FFI_MS
    push rbp
    mov rbp, rsp
    push rbx
    mov r10, rax
    mov rbx, rsi
    mov r11d, ecx
    and rsp, -16
    xor eax, eax
    cmp r11d, 4
    jbe _cl_inv_a
    lea eax, [r11*8-32+15]
    and eax, -16
  _cl_inv_a:
    add eax, 32
    sub rsp, rax
    mov ecx, 4
  _cl_inv_b:
    cmp ecx, r11d
    jae _cl_inv_c
    mov rax, [rbx+rcx*8]
    mov [rsp+rcx*8], rax
    inc ecx
    jmp _cl_inv_b
  _cl_inv_c:
    mov rcx, [rbx]
    mov rdx, [rbx+8]
    mov r8, [rbx+16]
    mov r9, [rbx+24]
    call r10
    lea rsp, [rbp-8]
    pop rbx
    pop rbp
    ret
  else
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    mov r10, rax
    mov rbx, rsi
    mov r12d, ecx
    and rsp, -16
    cmp r12d, 6
    jbe _cl_inv_e
    mov ecx, r12d
    sub ecx, 6
    test cl, 1
    jz _cl_inv_d
    sub rsp, 8
  _cl_inv_d:
    mov ecx, r12d
  _cl_inv_l:
    dec ecx
    push qword [rbx+rcx*8]
    cmp ecx, 6
    ja _cl_inv_l
  _cl_inv_e:
    mov rdi, [rbx]
    mov rsi, [rbx+8]
    mov rdx, [rbx+16]
    mov rcx, [rbx+24]
    mov r8, [rbx+32]
    mov r9, [rbx+40]
    xor eax, eax
    call r10
    lea rsp, [rbp-16]
    pop r12
    pop rbx
    pop rbp
    ret
  end if
_cl_invoke_skip:
end if
'''
PRO='''push rbx
push r12
sub rsp, 128
mov rbx, rax
mov [rsp+96], rcx
mov [rsp+104], rdx
mov [rsp+112], r8
'''
EPI='''add rsp, 128
pop r12
pop rbx
'''
def arg(i,a):
    k,v=a[0],a[1:]
    if k=='i': return 'mov qword [rsp+%d], %s'%(i*8,v)
    if k=='r': return 'mov [rsp+%d], %s'%(i*8,v)
    if k=='m': return 'mov rax, %s\nmov [rsp+%d], rax'%(v,i*8)
    if k=='l': return 'lea rax, %s\nmov [rsp+%d], rax'%(v,i*8)
    raise SystemExit('bad arg '+a)
def call(fn,args,ptr=False):
    s='\n'.join(arg(i,a) for i,a in enumerate(args))
    s+='\nmov rax, [rbx+%d]\nmov rsi, rsp\nmov ecx, %d\ncall _cl_invoke'%(I[fn]*8,len(args))
    if not ptr: s+='\nmovsxd rax, eax'
    return s+'\n'
def fail_if_null(done,store=None):                    # rax = handle ; 0 -> return err (or -1)
    s=''
    if store is not None: s+='mov [rbx+%d], rax\n'%(store*8)
    s+='test rax, rax\njnz @f\nmovsxd rax, dword [rsp+64]\ntest rax, rax\njnz %s\nmov rax, -1\njmp %s\n@@:\n'%(done,done)
    return s
HEAD='''name: opencl
desc: send work to the GPU in its own language (OpenCL C): compile a kernel from text, copy data, run it
hint: the program contains OpenCL C kernel source as text; cl_* commands hand it to the graphics driver (OpenCL). Windows .exe: cl_open loads OpenCL.dll. Elsewhere: Python (ctypes) loads libOpenCL and gives the function addresses to cl_bind
doc cl_open(g)                        [Windows .exe] load OpenCL.dll and find its functions. g = 256 bytes of memory (alloc(256)). 0 = ok, -1 = no OpenCL.dll, -2 = a function is missing
doc cl_bind(g, table)                 use your own function addresses: table = raw address of 13 qwords (clGetPlatformIDs clGetDeviceIDs clCreateContext clCreateCommandQueue clCreateProgramWithSource clBuildProgram clCreateKernel clCreateBuffer clEnqueueWriteBuffer clEnqueueReadBuffer clSetKernelArg clEnqueueNDRangeKernel clFinish)
doc cl_start(g)                       pick the first GPU (else any device), make a context and a command queue. 0 = ok, else the OpenCL error (-1001 = no OpenCL platform installed)
doc cl_program(g, src)                compile OpenCL C source text src. 0 = ok, else the OpenCL error (-11 = build failed)
doc cl_kernel(g, name)                kernel handle for the function  name  in the program (0 = not found)
doc cl_buffer(g, size)                GPU memory block of size bytes: handle (0 = failed)
doc cl_write(g, buf, host, n)         copy n bytes from the raw address host into the GPU buffer buf. 0 = ok
doc cl_read(g, buf, host, n)          copy n bytes from the GPU buffer buf to the raw address host. 0 = ok
doc cl_arg(g, k, i, v)                kernel k, argument i = v (an 8-byte value: a buffer handle or a long)
doc cl_arg32(g, k, i, v)              kernel k, argument i = v (a 4-byte int / float bits)
doc cl_run(g, k, n)                   run kernel k on n work-items and wait until it finishes. 0 = ok
'''
cmd('cl_bind',2,'cld\nmov rdi, rax\nmov rsi, rcx\nmov ecx, %d\nrep movsq\nxor eax, eax'%len(FN))
names=['OpenCL.dll']+FN
db=",0,".join("'%s'"%x for x in names)+",0"
cmd('cl_open',1,HELPER+'''if TARGET <> 1 & ~ definite FFI_TESTOPEN
  err 'cl_open loads OpenCL.dll, so it only works in a Windows .exe (use cl_bind with function addresses on other systems)'
end if
push rbx
push r12
sub rsp, 128
mov rbx, rax
call @f
db %s
@@:
pop rax
mov [rsp+96], rax
mov [rsp+0], rax
mov rax, [LoadLibraryA]
mov rsi, rsp
mov ecx, 1
call _cl_invoke
test rax, rax
jnz @f
mov rax, -1
jmp _cl_open_done
@@:
mov r12, rax
mov qword [rsp+104], 0
_cl_open_next:
mov rsi, [rsp+96]
@@:
cmp byte [rsi], 0
je @f
inc rsi
jmp @b
@@:
inc rsi
mov [rsp+96], rsi
mov [rsp+0], r12
mov [rsp+8], rsi
mov rax, [GetProcAddress]
mov rsi, rsp
mov ecx, 2
call _cl_invoke
test rax, rax
jnz @f
mov rax, -2
jmp _cl_open_done
@@:
mov rcx, [rsp+104]
mov [rbx+rcx*8], rax
inc rcx
mov [rsp+104], rcx
cmp rcx, %d
jb _cl_open_next
xor eax, eax
_cl_open_done:
add rsp, 128
pop r12
pop rbx'''%(db,len(FN)))
body=HELPER+PRO
body+='mov qword [rbx+%d], 0\nmov qword [rbx+%d], 0\nmov qword [rsp+64], 0\n'%(PLAT*8,DEV*8)
body+=call('clGetPlatformIDs',['i1','l'+G(PLAT),'i0'])
body+='test rax, rax\njnz _cl_start_done\ncmp qword [rbx+%d], 0\njne @f\nmov rax, -1001\njmp _cl_start_done\n@@:\n'%(PLAT*8)
body+=call('clGetDeviceIDs',['m'+G(PLAT),'i4','i1','l'+G(DEV),'i0'])
body+='test rax, rax\njz @f\n'
body+=call('clGetDeviceIDs',['m'+G(PLAT),'m0FFFFFFFFh','i1','l'+G(DEV),'i0'])
body+='test rax, rax\njnz _cl_start_done\n@@:\ncmp qword [rbx+%d], 0\njne @f\nmov rax, -1\njmp _cl_start_done\n@@:\n'%(DEV*8)
body+=call('clCreateContext',['i0','i1','l'+G(DEV),'i0','i0','l[rsp+64]'],ptr=True)+fail_if_null('_cl_start_done',CTX)
body+=call('clCreateCommandQueue',['m'+G(CTX),'m'+G(DEV),'i0','l[rsp+64]'],ptr=True)+fail_if_null('_cl_start_done',QUE)
body+='xor eax, eax\n_cl_start_done:\n'+EPI
cmd('cl_start',1,body.rstrip('\n'))
b=HELPER+PRO+'mov qword [rsp+64], 0\n'+call('clCreateProgramWithSource',['m'+G(CTX),'i1','l[rsp+96]','i0','l[rsp+64]'],ptr=True)
b+=fail_if_null('_cl_prog_done',PROG)
b+=call('clBuildProgram',['m'+G(PROG),'i1','l'+G(DEV),'i0','i0','i0'])+'_cl_prog_done:\n'+EPI
cmd('cl_program',2,b.rstrip('\n'))
b=HELPER+PRO+'mov qword [rsp+64], 0\n'+call('clCreateKernel',['m'+G(PROG),'m[rsp+96]','l[rsp+64]'],ptr=True)+EPI
cmd('cl_kernel',2,b.rstrip('\n'))
b=HELPER+PRO+'mov qword [rsp+64], 0\n'+call('clCreateBuffer',['m'+G(CTX),'i1','m[rsp+96]','i0','l[rsp+64]'],ptr=True)+EPI
cmd('cl_buffer',2,b.rstrip('\n'))
for nm,fn in (('cl_write','clEnqueueWriteBuffer'),('cl_read','clEnqueueReadBuffer')):
    b=HELPER+PRO+call(fn,['m'+G(QUE),'m[rsp+96]','i1','i0','m[rsp+112]','m[rsp+104]','i0','i0','i0'])+EPI
    cmd(nm,4,b.rstrip('\n'))
for nm,sz in (('cl_arg',8),('cl_arg32',4)):
    b=HELPER+PRO+call('clSetKernelArg',['m[rsp+96]','m[rsp+104]','i%d'%sz,'l[rsp+112]'])+EPI
    cmd(nm,4,b.rstrip('\n'))
b=HELPER+PRO+call('clEnqueueNDRangeKernel',['m'+G(QUE),'m[rsp+96]','i1','i0','l[rsp+104]','i0','i0','i0','i0'])
b+='test rax, rax\njnz @f\n'+call('clFinish',['m'+G(QUE)])+'@@:\n'+EPI
cmd('cl_run',3,b.rstrip('\n'))
os.makedirs(R+'/inc_src/opencl',exist_ok=True)
open(R+'/inc_src/opencl/inc.txt','w').write(HEAD+'\n'.join(out)+'\n')
print('inc_src/opencl/inc.txt', len(out),'lines')
