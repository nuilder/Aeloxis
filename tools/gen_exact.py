#!/usr/bin/env python3
# Generates inc_src/exact/inc.txt : exact integer maths: 128-bit intermediate results (muldiv, mulmod, powmod ...) and big numbers of any size
# Big number layout (you allocate it):  [p] = limbs used, [p+8] = limbs that fit, then the limbs, 8 bytes each, lowest first.  alloc(16 + 8*limbs)
import os
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def ind(t): return '\n'.join(('  '+l if l.strip() else l) for l in t.strip('\n').split('\n'))
BIG=ind('''
if ~ definite _ex_big
  jmp _ex_big_skip
_ex_trim:
  mov rcx, [rdi]
.t:
  test rcx, rcx
  jz .d
  cmp qword [rdi+8+rcx*8], 0
  jne .d
  dec rcx
  jmp .t
.d:
  mov [rdi], rcx
  ret
_ex_cmp:
  mov rax, [rsi]
  mov rcx, [rdx]
  cmp rax, rcx
  ja .g
  jb .l
  test rcx, rcx
  jz .z
.w:
  mov r8, [rsi+8+rcx*8]
  mov r9, [rdx+8+rcx*8]
  cmp r8, r9
  ja .g
  jb .l
  dec rcx
  jnz .w
.z:
  xor eax, eax
  ret
.g:
  mov eax, 1
  ret
.l:
  mov eax, -1
  ret
_ex_add:
  mov rax, [rsi]
  mov rcx, [rdx]
  cmp rax, rcx
  jae .o
  xchg rsi, rdx
  xchg rax, rcx
.o:
  cmp [rdi+8], rax
  jb .ovf
  xor r8d, r8d
  xor r10d, r10d
  test rcx, rcx
  jz .l2
  clc
.l1:
  mov r9, [rsi+16+r8*8]
  adc r9, [rdx+16+r8*8]
  mov [rdi+16+r8*8], r9
  lea r8, [r8+1]
  dec rcx
  jnz .l1
  setc r10b
.l2:
  cmp r8, rax
  jae .l3
  mov r9, [rsi+16+r8*8]
  add r9, r10
  mov r10d, 0
  adc r10d, 0
  mov [rdi+16+r8*8], r9
  inc r8
  jmp .l2
.l3:
  test r10, r10
  jz .ok
  cmp [rdi+8], rax
  jbe .ovf
  mov [rdi+16+rax*8], r10
  inc rax
.ok:
  mov [rdi], rax
  xor eax, eax
  ret
.ovf:
  mov rax, -1
  ret
_ex_sub:
  push rdx
  call _ex_cmp
  pop rdx
  cmp eax, -1
  je .neg
  mov rax, [rsi]
  mov rcx, [rdx]
  cmp [rdi+8], rax
  jb .ovf
  xor r8d, r8d
  xor r10d, r10d
  test rcx, rcx
  jz .l2
  clc
.l1:
  mov r9, [rsi+16+r8*8]
  sbb r9, [rdx+16+r8*8]
  mov [rdi+16+r8*8], r9
  lea r8, [r8+1]
  dec rcx
  jnz .l1
  setc r10b
.l2:
  cmp r8, rax
  jae .l3
  mov r9, [rsi+16+r8*8]
  sub r9, r10
  mov r10d, 0
  adc r10d, 0
  mov [rdi+16+r8*8], r9
  inc r8
  jmp .l2
.l3:
  mov [rdi], rax
  call _ex_trim
  xor eax, eax
  ret
.neg:
  mov rax, -2
  ret
.ovf:
  mov rax, -1
  ret
_ex_mul:
  push rbx
  push rbp
  push r12
  mov rax, [rsi]
  mov rcx, [rdx]
  test rax, rax
  jz .zero
  test rcx, rcx
  jz .zero
  cmp rdi, rsi
  je .alias
  cmp rdi, rdx
  je .alias
  lea r8, [rax+rcx]
  cmp [rdi+8], r8
  jb .ovf
  mov r12, rdi
  mov rbp, rcx
  mov r11, rdx
  lea rdi, [rdi+16]
  push rax
  mov rcx, r8
  xor eax, eax
  rep stosq
  pop rax
  mov rdi, r12
  xor r8d, r8d
.i:
  xor r10d, r10d
  xor r9d, r9d
.j:
  mov rbx, rax
  mov rax, [rsi+16+r8*8]
  mul qword [r11+16+r9*8]
  lea rcx, [r8+r9]
  add rax, [rdi+16+rcx*8]
  adc rdx, 0
  add rax, r10
  adc rdx, 0
  mov [rdi+16+rcx*8], rax
  mov r10, rdx
  mov rax, rbx
  inc r9
  cmp r9, rbp
  jb .j
  lea rcx, [r8+rbp]
  mov [rdi+16+rcx*8], r10
  inc r8
  cmp r8, rax
  jb .i
  add rax, rbp
  mov [rdi], rax
  call _ex_trim
  xor eax, eax
  jmp .out
.zero:
  mov qword [rdi], 0
  xor eax, eax
  jmp .out
.alias:
  mov rax, -3
  jmp .out
.ovf:
  mov rax, -1
.out:
  pop r12
  pop rbp
  pop rbx
  ret
_ex_muladd:
  mov rcx, [rdi]
  mov r10, rdx
  mov r11, r8
  xor r8d, r8d
  test rcx, rcx
  jz .c
.l:
  mov rax, [rdi+16+r8*8]
  mul r10
  add rax, r11
  adc rdx, 0
  mov [rdi+16+r8*8], rax
  mov r11, rdx
  inc r8
  cmp r8, rcx
  jb .l
.c:
  test r11, r11
  jz .ok
  cmp [rdi+8], rcx
  jbe .ovf
  mov [rdi+16+rcx*8], r11
  inc rcx
.ok:
  mov [rdi], rcx
  call _ex_trim
  xor eax, eax
  ret
.ovf:
  mov rax, -1
  ret
_ex_muls:
  mov rcx, [rsi]
  cmp [rdi+8], rcx
  jb .ovf
  mov r10, rdx
  xor r11d, r11d
  xor r8d, r8d
  test rcx, rcx
  jz .c
.l:
  mov rax, [rsi+16+r8*8]
  mul r10
  add rax, r11
  adc rdx, 0
  mov [rdi+16+r8*8], rax
  mov r11, rdx
  inc r8
  cmp r8, rcx
  jb .l
.c:
  test r11, r11
  jz .ok
  cmp [rdi+8], rcx
  jbe .ovf
  mov [rdi+16+rcx*8], r11
  inc rcx
.ok:
  mov [rdi], rcx
  call _ex_trim
  xor eax, eax
  ret
.ovf:
  mov rax, -1
  ret
_ex_divs:
  test rdx, rdx
  jz .dz
  mov rcx, [rsi]
  cmp [rdi+8], rcx
  jb .dz
  mov r10, rdx
  xor edx, edx
  mov r8, rcx
.l:
  test r8, r8
  jz .d
  dec r8
  mov rax, [rsi+16+r8*8]
  div r10
  mov [rdi+16+r8*8], rax
  jmp .l
.d:
  mov [rdi], rcx
  push rdx
  call _ex_trim
  pop rax
  ret
.dz:
  mov rax, -1
  ret
_ex_shl:
  mov r8, rdx
  shr r8, 6
  mov r9d, edx
  and r9d, 63
  mov r10, [rsi]
  test r10, r10
  jz .zero
  lea r11, [r10+r8]
  test r9d, r9d
  jz .nb
  inc r11
.nb:
  cmp [rdi+8], r11
  jb .ovf
  mov ecx, r9d
  mov rdx, r11
.l:
  test rdx, rdx
  jz .d
  dec rdx
  mov rax, rdx
  sub rax, r8
  js .lo
  cmp rax, r10
  jae .a0
  push rdx
  mov rdx, [rsi+16+rax*8]
  jmp .a1
.a0:
  push rdx
  xor edx, edx
.a1:
  dec rax
  js .b0
  cmp rax, r10
  jae .b0
  push r9
  mov r9, [rsi+16+rax*8]
  jmp .b1
.b0:
  push r9
  xor r9d, r9d
.b1:
  shld rdx, r9, cl
  pop r9
  mov rax, rdx
  pop rdx
  mov [rdi+16+rdx*8], rax
  jmp .l
.lo:
  mov qword [rdi+16+rdx*8], 0
  jmp .l
.d:
  mov [rdi], r11
  call _ex_trim
  xor eax, eax
  ret
.zero:
  mov qword [rdi], 0
  xor eax, eax
  ret
.ovf:
  mov rax, -1
  ret
_ex_shr:
  mov r8, rdx
  shr r8, 6
  mov ecx, edx
  and ecx, 63
  mov r10, [rsi]
  cmp r8, r10
  jae .zero
  mov r11, r10
  sub r11, r8
  cmp [rdi+8], r11
  jb .ovf
  xor edx, edx
.l:
  cmp rdx, r11
  jae .d
  lea rax, [rdx+r8]
  push rdx
  mov r9, [rsi+16+rax*8]
  inc rax
  xor edx, edx
  cmp rax, r10
  jae .n
  mov rdx, [rsi+16+rax*8]
.n:
  shrd r9, rdx, cl
  pop rdx
  mov [rdi+16+rdx*8], r9
  inc rdx
  jmp .l
.d:
  mov [rdi], r11
  call _ex_trim
  xor eax, eax
  ret
.zero:
  mov qword [rdi], 0
  xor eax, eax
  ret
.ovf:
  mov rax, -1
  ret
_ex_divmod:
  push rbx
  push r12
  push r13
  push r14
  push r15
  mov r12, rdi
  mov r13, rsi
  mov r14, rdx
  mov r15, r8
  cmp qword [r15], 0
  je .dz
  mov rax, [r14]
  cmp [r12+8], rax
  jb .cap
  mov rax, [r15]
  inc rax
  cmp [r13+8], rax
  jb .cap
  mov rcx, [r14]
  mov [r12], rcx
  xor eax, eax
  lea rdi, [r12+16]
  rep stosq
  mov qword [r13], 0
  mov rbx, [r14]
  test rbx, rbx
  jz .done
  mov rax, [r14+8+rbx*8]
  bsr rax, rax
  shl rbx, 6
  lea rbx, [rbx+rax-63]
.loop:
  test rbx, rbx
  jz .done
  dec rbx
  mov rcx, [r13]
  xor edx, edx
  xor r8d, r8d
.s:
  cmp r8, rcx
  jae .sd
  mov rax, [r13+16+r8*8]
  mov r9, rax
  shl rax, 1
  or rax, rdx
  mov rdx, r9
  shr rdx, 63
  mov [r13+16+r8*8], rax
  inc r8
  jmp .s
.sd:
  test rdx, rdx
  jz .nb
  mov [r13+16+rcx*8], rdx
  inc qword [r13]
.nb:
  mov rax, rbx
  shr rax, 6
  mov ecx, ebx
  and ecx, 63
  mov rax, [r14+16+rax*8]
  shr rax, cl
  and eax, 1
  jz .cmp
  cmp qword [r13], 0
  jne .o
  mov qword [r13], 1
  mov qword [r13+16], 0
.o:
  or qword [r13+16], 1
.cmp:
  mov rsi, r13
  mov rdx, r15
  call _ex_cmp
  test eax, eax
  js .loop
  mov rdi, r13
  mov rsi, r13
  mov rdx, r15
  call _ex_sub
  mov rax, rbx
  shr rax, 6
  mov ecx, ebx
  and ecx, 63
  mov edx, 1
  shl rdx, cl
  or [r12+16+rax*8], rdx
  jmp .loop
.done:
  mov rdi, r12
  call _ex_trim
  xor eax, eax
  jmp .out
.dz:
  mov rax, -2
  jmp .out
.cap:
  mov rax, -1
.out:
  pop r15
  pop r14
  pop r13
  pop r12
  pop rbx
  ret
_ex_u64:
  push rbx
  sub rsp, 32
  lea rbx, [rsp+32]
  mov r8d, 10
.d:
  xor edx, edx
  div r8
  add dl, 48
  dec rbx
  mov [rbx], dl
  dec ecx
  test rax, rax
  jnz .d
.p:
  test ecx, ecx
  jle .c
  dec rbx
  mov byte [rbx], 48
  dec ecx
  jmp .p
.c:
  lea rdx, [rsp+32]
.c2:
  cmp rbx, rdx
  jae .e
  mov al, [rbx]
  mov [rdi], al
  inc rdi
  inc rbx
  jmp .c2
.e:
  add rsp, 32
  pop rbx
  ret
_ex_str:
  push rbx
  push rbp
  push r12
  push r13
  push r14
  push r15
  mov rbp, rsp
  mov r12, rdi
  mov r13, rsi
  mov rbx, [rsi]
  test rbx, rbx
  jnz .nz
  mov word [rdi], 0x0030
  mov eax, 1
  jmp .ret
.nz:
  cmp rbx, 16384
  ja .big
  mov rax, rbx
  shr rax, 5
  lea rax, [rax+rbx+2]
  add rax, rbx
  lea rax, [rax*8+15]
  and rax, -16
  sub rsp, rax
  mov rdi, rsp
  lea rsi, [r13+16]
  mov rcx, rbx
  rep movsq
  lea r15, [rsp+rbx*8]
  xor r14d, r14d
  mov r9, 0x8AC7230489E80000
.div:
  xor edx, edx
  mov r8, rbx
.dl:
  dec r8
  mov rax, [rsp+r8*8]
  div r9
  mov [rsp+r8*8], rax
  test r8, r8
  jnz .dl
  mov [r15+r14*8], rdx
  inc r14
.tr:
  test rbx, rbx
  jz .out
  cmp qword [rsp+rbx*8-8], 0
  jne .div
  dec rbx
  jmp .tr
.out:
  mov rdi, r12
  dec r14
  mov rax, [r15+r14*8]
  mov ecx, 1
  call _ex_u64
.o2:
  test r14, r14
  jz .end
  dec r14
  mov rax, [r15+r14*8]
  mov ecx, 19
  call _ex_u64
  jmp .o2
.end:
  mov byte [rdi], 0
  mov rax, rdi
  sub rax, r12
  jmp .ret
.big:
  mov rax, -1
.ret:
  mov rsp, rbp
  pop r15
  pop r14
  pop r13
  pop r12
  pop rbp
  pop rbx
  ret
_ex_parse:
  push rbx
  push r12
  push r13
  mov r12, rdi
  mov r13, rsi
  mov qword [rdi], 0
.c:
  xor ebx, ebx
  xor ecx, ecx
  mov r10d, 1
.d:
  movzx eax, byte [r13]
  sub eax, 48
  cmp eax, 9
  ja .f
  inc r13
  imul rbx, rbx, 10
  add rbx, rax
  lea r10, [r10+r10*4]
  add r10, r10
  inc ecx
  cmp ecx, 19
  jb .d
.f:
  test ecx, ecx
  jz .ok
  mov rdi, r12
  mov rdx, r10
  mov r8, rbx
  push rcx
  call _ex_muladd
  pop rcx
  test eax, eax
  jnz .out
  cmp ecx, 19
  jae .c
.ok:
  xor eax, eax
.out:
  pop r13
  pop r12
  pop rbx
  ret
_ex_big:
_ex_big_skip:
end if
''')
cmds=[]; docs=[]
def cmd(sig,help,name,n,body,big=False):
    docs.append((sig,help)); cmds.append('cmd %s %d none\n%s\n'%(name,n,(BIG+'\n' if big else '')+ind(body)))
cmd('mulhi_u(a, b)','upper 64 bits of the 128-bit product a * b (unsigned)','mulhi_u',2,'mul rcx\nmov rax, rdx')
cmd('mulhi_s(a, b)','upper 64 bits of the 128-bit product a * b (signed)','mulhi_s',2,'imul rcx\nmov rax, rdx')
cmd('muldiv(a, b, c)','a * b / c with a 128-bit middle (no overflow in a * b), unsigned, rounded down. -1 if c is 0 or the result does not fit','muldiv',3,'''
mov r8, rdx
mul rcx
test r8, r8
jz .bad
cmp rdx, r8
jae .bad
div r8
jmp .e
.bad:
mov rax, -1
.e:''')
cmd('muldiv_r(a, b, c)','like muldiv but rounded to the nearest (halves up): good for fixed-point money / percentages','muldiv_r',3,'''
mov r8, rdx
mul rcx
test r8, r8
jz .bad
mov r9, r8
shr r9, 1
add rax, r9
adc rdx, 0
cmp rdx, r8
jae .bad
div r8
jmp .e
.bad:
mov rax, -1
.e:''')
cmd('smuldiv(a, b, c)','signed a * b / c with a 128-bit middle, cut toward zero. -9223372036854775808 if c is 0 or the result does not fit','smuldiv',3,'''
mov r9, rax
xor r9, rcx
xor r9, rdx
mov r10, rax
sar r10, 63
xor rax, r10
sub rax, r10
mov r10, rcx
sar r10, 63
xor rcx, r10
sub rcx, r10
mov r10, rdx
sar r10, 63
xor rdx, r10
sub rdx, r10
mov r8, rdx
test r8, r8
jz .bad
mul rcx
cmp rdx, r8
jae .bad
div r8
test r9, r9
js .n
test rax, rax
js .bad
jmp .e
.n:
mov rcx, 0x8000000000000000
cmp rax, rcx
ja .bad
neg rax
jmp .e
.bad:
mov rax, 0x8000000000000000
.e:''')
cmd('mulmod(a, b, m)','(a * b) mod m, exact for any 64-bit values (-1 if m is 0)','mulmod',3,'''
mov r8, rdx
test r8, r8
jz .bad
xor edx, edx
div r8
mov r9, rdx
mov rax, rcx
xor edx, edx
div r8
mov rax, rdx
mul r9
div r8
mov rax, rdx
jmp .e
.bad:
mov rax, -1
.e:''')
cmd('powmod(b, e, m)','b to the power e, mod m, exact (-1 if m is 0). Fast: about 64 steps','powmod',3,'''
mov r8, rdx
test r8, r8
jz .bad
mov r9, rcx
xor edx, edx
div r8
mov r10, rdx
mov eax, 1
xor edx, edx
div r8
mov r11, rdx
.l:
test r9, r9
jz .d
test r9b, 1
jz .s
mov rax, r11
mul r10
div r8
mov r11, rdx
.s:
mov rax, r10
mul rax
div r8
mov r10, rdx
shr r9, 1
jmp .l
.d:
mov rax, r11
jmp .e
.bad:
mov rax, -1
.e:''')
cmd('gcd(a, b)','greatest common divisor (unsigned)','gcd',2,'''
.l:
test rcx, rcx
jz .e
xor edx, edx
div rcx
mov rax, rcx
mov rcx, rdx
jmp .l
.e:''')
cmd('modinv(a, m)','x with a * x mod m = 1 (m up to 2^63), or -1 when there is none','modinv',2,'''
mov r8, rcx
test r8, r8
jz .bad
xor edx, edx
div r8
mov r10, rdx
mov r9, r8
xor r11d, r11d
mov esi, 1
.l:
test r10, r10
jz .d
mov rax, r9
xor edx, edx
div r10
mov rcx, rax
mov r9, r10
mov r10, rdx
mov rax, rcx
imul rax, rsi
sub r11, rax
xchg r11, rsi
jmp .l
.d:
cmp r9, 1
jne .bad
mov rax, r11
test rax, rax
jns .e
add rax, r8
jmp .e
.bad:
mov rax, -1
.e:''')
cmd('isqrt(n)','whole part of the square root of n (unsigned, exact)','isqrt',1,'''
mov rcx, rax
xor eax, eax
mov rdx, 0x4000000000000000
.a:
cmp rdx, rcx
jbe .b
shr rdx, 2
jmp .a
.b:
test rdx, rdx
jz .e
lea r8, [rax+rdx]
cmp rcx, r8
jb .c
sub rcx, r8
shr rax, 1
add rax, rdx
jmp .d
.c:
shr rax, 1
.d:
shr rdx, 2
jmp .b
.e:''')
cmd('ilog2(n)','position of the highest 1 bit (0 for n = 1), -1 for n = 0','ilog2',1,'mov rcx, -1\nbsr rax, rax\ncmovz rax, rcx')
# ---- big numbers
cmd('big_init(p, limbs)','make p an empty big number that can hold that many 64-bit limbs; p = alloc(16 + 8 * limbs) first. returns p','big_init',2,'mov [rax], 0\nmov [rax+8], rcx'.replace('mov [rax], 0','mov qword [rax], 0'))
cmd('big_set(p, v)','p = the unsigned 64-bit number v','big_set',2,'''
mov qword [rax], 0
test rcx, rcx
jz .e
mov [rax+16], rcx
mov qword [rax], 1
.e:
xor eax, eax''')
cmd('big_copy(d, x)','d = x. 0 = ok, -1 = d is too small','big_copy',2,'''
mov rdi, rax
mov rsi, rcx
mov rcx, [rsi]
cmp [rdi+8], rcx
jb .bad
mov [rdi], rcx
add rdi, 16
add rsi, 16
rep movsq
xor eax, eax
jmp .e
.bad:
mov rax, -1
.e:''')
cmd('big_cmp(x, y)','-1, 0 or 1 : x is smaller than, equal to, or larger than y','big_cmp',2,'mov rsi, rax\nmov rdx, rcx\ncall _ex_cmp\nmovsxd rax, eax',True)
cmd('big_add(d, x, y)','d = x + y (d may be x or y). 0 = ok, -1 = d too small','big_add',3,'mov rdi, rax\nmov rsi, rcx\ncall _ex_add\nmovsxd rax, eax',True)
cmd('big_sub(d, x, y)','d = x - y (d may be x). 0 = ok, -2 = x is smaller than y (numbers are never negative)','big_sub',3,'mov rdi, rax\nmov rsi, rcx\ncall _ex_sub\nmovsxd rax, eax',True)
cmd('big_mul(d, x, y)','d = x * y (d must be a different number than x and y). 0 = ok, -1 = d too small (needs len x + len y limbs), -3 = same number','big_mul',3,'mov rdi, rax\nmov rsi, rcx\ncall _ex_mul\nmovsxd rax, eax',True)
cmd('big_muls(d, x, v)','d = x * v, v a 64-bit number (d may be x). 0 = ok, -1 = d too small','big_muls',3,'mov rdi, rax\nmov rsi, rcx\ncall _ex_muls\nmovsxd rax, eax',True)
cmd('big_divs(d, x, v)','d = x / v, v a 64-bit number (d may be x). returns the remainder (-1 if v is 0 or d too small)','big_divs',3,'mov rdi, rax\nmov rsi, rcx\ncall _ex_divs',True)
cmd('big_shl(d, x, n)','d = x shifted left by n bits (d may be x). 0 = ok, -1 = d too small','big_shl',3,'mov rdi, rax\nmov rsi, rcx\ncall _ex_shl\nmovsxd rax, eax',True)
cmd('big_shr(d, x, n)','d = x shifted right by n bits (d may be x)','big_shr',3,'mov rdi, rax\nmov rsi, rcx\ncall _ex_shr\nmovsxd rax, eax',True)
cmd('big_divmod(q, r, x, y)','q = x / y, r = x mod y (q, r, x, y all different numbers; r needs len y + 1 limbs). 0 = ok, -1 = too small, -2 = y is 0','big_divmod',4,'mov rdi, rax\nmov rsi, rcx\ncall _ex_divmod\nmovsxd rax, eax',True)
cmd('big_str(x, buf)','write x as decimal text (ends with 0) at buf; buf needs digits + 1 bytes (len x * 20 + 1 is always enough). returns the length (-1 if x has more than 16384 limbs)','big_str',2,'mov rsi, rax\nmov rdi, rcx\ncall _ex_str',True)
cmd('big_fromstr(d, s)','d = the decimal number in the text s (digits only, stops at the first other character). 0 = ok, -1 = d too small','big_fromstr',2,'mov rdi, rax\nmov rsi, rcx\ncall _ex_parse\nmovsxd rax, eax',True)
cmd('big_bits(x)','number of bits of x (0 for 0)','big_bits',1,'''
mov rcx, [rax]
test rcx, rcx
jz .z
mov rdx, [rax+8+rcx*8]
bsr rdx, rdx
shl rcx, 6
lea rax, [rcx+rdx-63]
jmp .e
.z:
xor eax, eax
.e:''')
cmd('big_bit(x, i)','bit number i of x (0 or 1)','big_bit',2,'''
mov rdx, rcx
shr rdx, 6
xor r8d, r8d
cmp rdx, [rax]
jae .e
mov r8, [rax+16+rdx*8]
shr r8, cl
and r8d, 1
.e:
mov rax, r8''')
cmd('big_tou(x)','the lowest 64 bits of x','big_tou',1,'''
mov rcx, rax
xor eax, eax
cmp qword [rcx], 0
je .e
mov rax, [rcx+16]
.e:''')
lines=['name: exact','desc: exact integer maths: 128-bit middle steps (muldiv, mulmod, powmod ...) and big numbers of any size',
 'hint: unsigned 64-bit scalars with a 128-bit middle (no overflow), and big numbers kept in memory you allocate: alloc(16 + 8 * limbs), big_init, then big_add / big_mul / big_divmod / big_str ... x86-64 only']
for s,h in docs: lines.append('doc %s  %s'%(s.ljust(36),h))
os.makedirs(R+'/inc_src/exact',exist_ok=True)
open(R+'/inc_src/exact/inc.txt','w').write('\n'.join(lines)+'\n'+''.join(cmds)); print('exact',len(docs),'commands',sum(len(c) for c in cmds),'bytes')
