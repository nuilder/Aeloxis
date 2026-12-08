#!/usr/bin/env python3
# สร้าง inc_src/bigint/bigint.axl : เลขใหญ่ไม่จำกัดหลัก (in:bigint). ทุกคำสั่งเป็น asm ล้วน (วนลูปบน limb 64 บิต) -> ยืดขนาดเองในอารีนา
# บล็อกเลข:  [0]=ความจุ(limb) [8]=ความยาว(limb ที่ใช้) [16]=เศษของ bi_divs ล่าสุด  [24..]=limb (ต่ำไปสูง)
import sys
out = []
def fn(name, params, body, needs='mem'):
    out.append('fn %s(%s) %s' % (name, params, needs))
    for l in body.strip('\n').split('\n'):
        l = l.strip()
        if l and not l.startswith(';'):
            out.append('  asm ' + l)
    out.append('end\n')
def pushes(regs): return '\n'.join('push ' + r for r in regs)
def pops(regs): return '\n'.join('pop ' + r for r in reversed(regs))
ENSURE = '''
test r12, r12
jz .gX
cmp [r12], r9
jae .hX
.gX:
mov rcx, r9
shr rcx, 1
lea r9, [r9+rcx+2]
cmp r9, 100000
ja _aeloxis_oom
lea rcx, [r9*8+39]
and rcx, -16
mov rdx, [_aeloxis_arena_off]
lea r8, [rdx+rcx]
cmp r8, 1048576
ja _aeloxis_oom
mov [_aeloxis_arena_off], r8
lea rax, [_aeloxis_arena]
add rax, rdx
mov r12, rax
mov [r12], r9
.hX:
'''
TRIM = '''
.trX:
test rcx, rcx
jz .tzX
cmp qword [r12+rcx*8+16], 0
jne .tzX
dec rcx
jmp .trX
.tzX:
mov [r12+8], rcx
'''
out += ['name: bigint',
 'desc: whole numbers of any size: they grow by themselves (no 64-bit limit): add, subtract, multiply, divide, compare, read / print decimal',
 'hint: A normal Aeloxis number is 64 bits. (in:exact also has big numbers, but in memory YOU size; these grow by themselves, so the commands are named bi_*.) A bigint is an address of a block that holds as many 64-bit pieces as it needs. Write  x = bi_add(x, x, y)  - the answer comes back as an address: the same block if it is big enough, a bigger new block if not (that is how it grows). Numbers are not negative (bi_sub needs a >= b). Memory comes from the alloc arena (1 MiB): reuse a number with  x = bi_add(x, ...)  in loops instead of making new ones.',
 'doc bi_set(r, n)                     r = the number n (0 .. 2^64-1). r = 0 makes a new number. Returns the (possibly new) address',
 'doc bi_new(cap)                      a new number = 0 with room for cap pieces of 64 bits (it grows later when needed)',
 'doc bi_add(r, a, b)                  r = a + b. Returns the address of the answer (r if it was big enough, else a new bigger block). r may be 0, a or b',
 'doc bi_sub(r, a, b)                  r = a - b. a must be >= b: otherwise it returns 0 (no number). r may be 0, a or b',
 'doc bi_mul(r, a, b)                  r = a * b. Returns the answer address (a new block when r is 0, too small, a or b)',
 'doc bi_adds(r, a, m)                 r = a + m  where m is a normal 64-bit number (unsigned)',
 'doc bi_muls(r, a, m)                 r = a * m  where m is a normal 64-bit number (unsigned)',
 'doc bi_divs(r, a, d)                 r = a / d  (d: normal 64-bit number, unsigned, not 0 - else returns 0). The remainder comes from bi_rem(r)',
 'doc bi_rem(r)                        the remainder (a normal number) of the last bi_divs that returned r',
 'doc bi_cmp(a, b)                     -1 if a < b, 0 if equal, 1 if a > b',
 'doc bi_len(a)                        how many 64-bit pieces the number uses (0 = zero)',
 'doc bi_bits(a)                       how many bits the number needs (0 for zero)',
 'doc bi_low(a)                        the lowest 64 bits as a normal number',
 'doc bi_from_str(s)                   read decimal digits from the text s (stops at the first non-digit). Returns a new number',
 'doc bi_to_str(a)                     the number as decimal text (a new text in the arena: use with print / prints)',
 '']

fn('bi_new', 'cap', '''
test rax, rax
jnz .a
mov eax, 1
.a:
mov r9, rax
cmp r9, 100000
ja _aeloxis_oom
lea rcx, [r9*8+39]
and rcx, -16
mov rdx, [_aeloxis_arena_off]
lea r8, [rdx+rcx]
cmp r8, 1048576
ja _aeloxis_oom
mov [_aeloxis_arena_off], r8
lea rax, [_aeloxis_arena]
add rax, rdx
mov [rax], r9
''')
fn('bi_set', 'r, n', pushes(['r12']) + '''
mov r12, rax
mov r10, rcx
mov r9d, 1
''' + ENSURE + '''
mov [r12+24], r10
xor eax, eax
test r10, r10
setnz al
mov [r12+8], rax
mov rax, r12
''' + pops(['r12']))
fn('bi_len', 'a', 'mov rax, [rax+8]', 'none')
fn('bi_rem', 'r', 'mov rax, [rax+16]', 'none')
fn('bi_low', 'a', '''
xor ecx, ecx
cmp qword [rax+8], 0
je .z
mov rcx, [rax+24]
.z:
mov rax, rcx
''', 'none')
fn('bi_bits', 'a', '''
mov rcx, [rax+8]
xor edx, edx
test rcx, rcx
jz .e
mov r8, [rax+rcx*8+16]
bsr r8, r8
inc r8
dec rcx
shl rcx, 6
lea rdx, [r8+rcx]
.e:
mov rax, rdx
''', 'none')
fn('bi_cmp', 'a, b', '''
mov rdx, [rax+8]
mov r8, [rcx+8]
cmp rdx, r8
ja .gt
jb .lt
.l:
test rdx, rdx
jz .eq
mov r9, [rax+rdx*8+16]
cmp r9, [rcx+rdx*8+16]
ja .gt
jb .lt
dec rdx
jmp .l
.eq:
xor eax, eax
jmp .d
.gt:
mov eax, 1
jmp .d
.lt:
mov rax, -1
.d:
''', 'none')

R = ['rbx', 'rsi', 'rdi', 'r12']
fn('bi_add', 'r, a, b', pushes(R) + '''
mov r12, rax
mov rsi, rcx
mov rdi, rdx
mov rbx, [rsi+8]
mov r9, [rdi+8]
cmp r9, rbx
cmova rbx, r9
lea r9, [rbx+1]
''' + ENSURE + '''
xor ecx, ecx
xor r10d, r10d
.lp:
cmp rcx, rbx
jae .dn
xor eax, eax
cmp rcx, [rsi+8]
jae .xa
mov rax, [rsi+rcx*8+24]
.xa:
xor edx, edx
cmp rcx, [rdi+8]
jae .xb
mov rdx, [rdi+rcx*8+24]
.xb:
add rax, rdx
setc r11b
add rax, r10
adc r11b, 0
movzx r10d, r11b
mov [r12+rcx*8+24], rax
inc rcx
jmp .lp
.dn:
mov [r12+rbx*8+24], r10
lea rax, [rbx+r10]
mov [r12+8], rax
mov rax, r12
''' + pops(R))
fn('bi_sub', 'r, a, b', pushes(R) + '''
mov r12, rax
mov rsi, rcx
mov rdi, rdx
mov rbx, [rsi+8]
mov r9, [rdi+8]
cmp r9, rbx
ja .err
lea r9, [rbx+1]
''' + ENSURE + '''
xor ecx, ecx
xor r10d, r10d
.lp:
cmp rcx, rbx
jae .dn
mov rax, [rsi+rcx*8+24]
xor edx, edx
cmp rcx, [rdi+8]
jae .xb
mov rdx, [rdi+rcx*8+24]
.xb:
sub rax, rdx
setc r11b
sub rax, r10
adc r11b, 0
movzx r10d, r11b
mov [r12+rcx*8+24], rax
inc rcx
jmp .lp
.dn:
test r10, r10
jnz .err
mov rcx, rbx
''' + TRIM + '''
mov rax, r12
jmp .out
.err:
xor eax, eax
.out:
''' + pops(R))
R8 = ['rbx', 'rsi', 'rdi', 'rbp', 'r12', 'r13', 'r14', 'r15']
fn('bi_mul', 'r, a, b', pushes(R8) + '''
mov r12, rax
mov rsi, rcx
mov rdi, rdx
mov rbp, [rsi+8]
mov r13, [rdi+8]
cmp r12, rsi
je .z1
cmp r12, rdi
jne .ok1
.z1:
xor r12d, r12d
.ok1:
lea r9, [rbp+r13+1]
''' + ENSURE + '''
lea rcx, [rbp+r13]
xor eax, eax
xor r10d, r10d
.z:
cmp r10, rcx
jae .zd
mov [r12+r10*8+24], rax
inc r10
jmp .z
.zd:
xor ebx, ebx
.oi:
cmp rbx, rbp
jae .od
xor r15d, r15d
xor r14d, r14d
.oj:
cmp r14, r13
jae .oe
mov rax, [rsi+rbx*8+24]
mul qword [rdi+r14*8+24]
lea r10, [rbx+r14]
add rax, [r12+r10*8+24]
adc rdx, 0
add rax, r15
adc rdx, 0
mov [r12+r10*8+24], rax
mov r15, rdx
inc r14
jmp .oj
.oe:
lea r10, [rbx+r13]
mov [r12+r10*8+24], r15
inc rbx
jmp .oi
.od:
lea rcx, [rbp+r13]
''' + TRIM + '''
mov rax, r12
''' + pops(R8))
R5 = ['rbx', 'rsi', 'rdi', 'r12']
fn('bi_adds', 'r, a, m', pushes(R5) + '''
mov r12, rax
mov rsi, rcx
mov rdi, rdx
mov rbx, [rsi+8]
lea r9, [rbx+1]
''' + ENSURE + '''
xor ecx, ecx
mov r10, rdi
.lp:
cmp rcx, rbx
jae .dn
mov rax, [rsi+rcx*8+24]
add rax, r10
setc r10b
movzx r10d, r10b
mov [r12+rcx*8+24], rax
inc rcx
jmp .lp
.dn:
mov [r12+rbx*8+24], r10
xor eax, eax
test r10, r10
setnz al
add rax, rbx
mov [r12+8], rax
mov rax, r12
''' + pops(R5))
fn('bi_muls', 'r, a, m', pushes(R5) + '''
mov r12, rax
mov rsi, rcx
mov rdi, rdx
mov rbx, [rsi+8]
lea r9, [rbx+1]
''' + ENSURE + '''
xor ecx, ecx
xor r10d, r10d
.lp:
cmp rcx, rbx
jae .dn
mov rax, [rsi+rcx*8+24]
mul rdi
add rax, r10
adc rdx, 0
mov [r12+rcx*8+24], rax
mov r10, rdx
inc rcx
jmp .lp
.dn:
mov [r12+rbx*8+24], r10
lea rcx, [rbx+1]
''' + TRIM + '''
mov rax, r12
''' + pops(R5))
fn('bi_divs', 'r, a, d', pushes(R5) + '''
mov r12, rax
mov rsi, rcx
mov rdi, rdx
test rdi, rdi
jz .err
mov rbx, [rsi+8]
lea r9, [rbx+1]
''' + ENSURE + '''
xor edx, edx
mov rcx, rbx
.lp:
test rcx, rcx
jz .dn
dec rcx
mov rax, [rsi+rcx*8+24]
div rdi
mov [r12+rcx*8+24], rax
jmp .lp
.dn:
mov [r12+16], rdx
mov rcx, rbx
''' + TRIM + '''
mov rax, r12
jmp .out
.err:
xor eax, eax
.out:
''' + pops(R5))
R6 = ['rbx', 'rsi', 'rdi', 'r12', 'r13']
fn('bi_from_str', 's', pushes(R6) + '''
mov rsi, rax
xor ecx, ecx
.c:
movzx edx, byte [rsi+rcx]
sub edx, 48
cmp edx, 9
ja .cd
inc rcx
jmp .c
.cd:
mov r13, rcx
mov rax, rcx
xor edx, edx
mov r8d, 19
div r8
lea r9, [rax+2]
xor r12d, r12d
''' + ENSURE + '''
xor ebx, ebx
xor ecx, ecx
.dl:
cmp rcx, r13
jae .done
movzx r10d, byte [rsi+rcx]
sub r10d, 48
xor edi, edi
.ml:
cmp rdi, rbx
jae .me
mov rax, [r12+rdi*8+24]
mov r11d, 10
mul r11
add rax, r10
adc rdx, 0
mov [r12+rdi*8+24], rax
mov r10, rdx
inc rdi
jmp .ml
.me:
test r10, r10
jz .nx
mov [r12+rbx*8+24], r10
inc rbx
.nx:
inc rcx
jmp .dl
.done:
mov [r12+8], rbx
mov rax, r12
''' + pops(R6))
R7 = ['rbx', 'rsi', 'rdi', 'rbp', 'r12', 'r13']
fn('bi_to_str', 'a', pushes(R7) + '''
mov rsi, rax
mov rbx, [rsi+8]
lea rax, [rbx*8+16]
lea rcx, [rbx*8+16+15]
and rcx, -16
mov rdx, [_aeloxis_arena_off]
lea r8, [rdx+rcx]
cmp r8, 1048576
ja _aeloxis_oom
mov [_aeloxis_arena_off], r8
lea rdi, [_aeloxis_arena]
add rdi, rdx
xor ecx, ecx
.cp:
cmp rcx, rbx
jae .cpd
mov rax, [rsi+rcx*8+24]
mov [rdi+rcx*8], rax
inc rcx
jmp .cp
.cpd:
lea rcx, [rbx+rbx*4]
shl rcx, 2
add rcx, 55
and rcx, -16
mov rdx, [_aeloxis_arena_off]
lea r8, [rdx+rcx]
cmp r8, 1048576
ja _aeloxis_oom
mov [_aeloxis_arena_off], r8
lea r12, [_aeloxis_arena]
add r12, rdx
lea rbp, [r12+rcx-1]
mov byte [rbp], 0
test rbx, rbx
jnz .nz
dec rbp
mov byte [rbp], 48
.nz:
mov r13, 1000000000000000000
.big:
test rbx, rbx
jz .strip
xor edx, edx
mov rcx, rbx
.dv:
dec rcx
mov rax, [rdi+rcx*8]
div r13
mov [rdi+rcx*8], rax
test rcx, rcx
jnz .dv
.tw:
test rbx, rbx
jz .dg
cmp qword [rdi+rbx*8-8], 0
jne .dg
dec rbx
jmp .tw
.dg:
mov r8, rdx
mov ecx, 18
.dd:
mov rax, r8
xor edx, edx
mov r11d, 10
div r11
mov r8, rax
add dl, 48
dec rbp
mov [rbp], dl
dec ecx
jnz .dd
jmp .big
.strip:
cmp byte [rbp], 48
jne .fin
cmp byte [rbp+1], 0
je .fin
inc rbp
jmp .strip
.fin:
mov rax, rbp
''' + pops(R7))

R7b = ['rbx', 'rsi', 'rdi', 'rbp', 'r12', 'r13', 'r14']
fn('bi_shl', 'r, a, k', pushes(R7b) + """
mov r12, rax
mov rsi, rcx
mov rbp, rdx
shr rbp, 6
and edx, 63
mov r13, rdx
mov rdi, [rsi+8]
lea r9, [rdi+rbp+1]
""" + ENSURE + """
mov rcx, r13
mov rbx, rdi
add rbx, rbp
.lp:
xor r8d, r8d
xor edx, edx
mov rax, rbx
sub rax, rbp
js .st
cmp rax, rdi
jae .nh
mov r8, [rsi+rax*8+24]
.nh:
dec rax
js .st
cmp rax, rdi
jae .st
mov rdx, [rsi+rax*8+24]
.st:
shld r8, rdx, cl
mov [r12+rbx*8+24], r8
test rbx, rbx
jz .dn
dec rbx
jmp .lp
.dn:
lea rcx, [rdi+rbp+1]
""" + TRIM + """
mov rax, r12
""" + pops(R7b))
fn('bi_shr', 'r, a, k', pushes(R7b) + """
mov r12, rax
mov rsi, rcx
mov rbp, rdx
shr rbp, 6
and edx, 63
mov r13, rdx
mov rdi, [rsi+8]
lea r9, [rdi+1]
""" + ENSURE + """
mov rcx, r13
cmp rbp, rdi
jae .zero
mov r14, rdi
sub r14, rbp
xor ebx, ebx
.lp:
cmp rbx, r14
jae .dn
lea rax, [rbx+rbp]
mov r8, [rsi+rax*8+24]
xor edx, edx
inc rax
cmp rax, rdi
jae .st
mov rdx, [rsi+rax*8+24]
.st:
shrd r8, rdx, cl
mov [r12+rbx*8+24], r8
inc rbx
jmp .lp
.dn:
mov rcx, r14
jmp .trX
.zero:
xor ecx, ecx
""" + TRIM + """
mov rax, r12
""" + pops(R7b))

R8d = ['rbx', 'rsi', 'rdi', 'rbp', 'r12', 'r13', 'r14', 'r15']
def divcore(name, want_rem):
    ensure_need = 'lea r9, [r14+1]' if want_rem else 'lea r9, [r13+1]'
    alias = '' if want_rem else """
cmp r12, rsi
je .z1
cmp r12, rdi
jne .ok1
.z1:
xor r12d, r12d
.ok1:
"""
    fin = ("""
xor ecx, ecx
.cr:
cmp rcx, r14
jae .crd
mov rax, [rbp+rcx*8]
mov [r12+rcx*8+24], rax
inc rcx
jmp .cr
.crd:
mov rcx, r14
""" if want_rem else """
mov rcx, r13
""")
    fn(name, 'r, a, b', pushes(R8d) + """
mov r12, rax
mov rsi, rcx
mov rdi, rdx
mov r13, [rsi+8]
mov r14, [rdi+8]
test r14, r14
jz .err
""" + alias + ensure_need + ENSURE + """
lea rcx, [r14*8+8+15]
and rcx, -16
mov rdx, [_aeloxis_arena_off]
lea r8, [rdx+rcx]
cmp r8, 1048576
ja _aeloxis_oom
mov [_aeloxis_arena_off], r8
lea rbp, [_aeloxis_arena]
add rbp, rdx
""" + ("" if want_rem else """
xor ecx, ecx
xor eax, eax
.zq:
cmp rcx, r13
jae .zqd
mov [r12+rcx*8+24], rax
inc rcx
jmp .zq
.zqd:
""") + """
mov rbx, r13
shl rbx, 6
.bl:
test rbx, rbx
jz .bd
dec rbx
mov rax, rbx
shr rax, 6
mov rcx, rbx
and ecx, 63
mov rdx, [rsi+rax*8+24]
shr rdx, cl
and edx, 1
mov r9, rdx
xor r8d, r8d
.sh:
cmp r8, r14
ja .shd
mov rax, [rbp+r8*8]
mov rcx, rax
shr rcx, 63
shl rax, 1
or rax, r9
mov [rbp+r8*8], rax
mov r9, rcx
inc r8
jmp .sh
.shd:
cmp qword [rbp+r14*8], 0
jne .ge
mov r8, r14
.cm:
test r8, r8
jz .ge
mov rax, [rbp+r8*8-8]
cmp rax, [rdi+r8*8+16]
ja .ge
jb .nx
dec r8
jmp .cm
.ge:
xor r8d, r8d
xor r9d, r9d
.sb:
cmp r8, r14
jae .sbd
mov rax, [rbp+r8*8]
sub rax, [rdi+r8*8+24]
setc r10b
sub rax, r9
adc r10b, 0
movzx r9d, r10b
mov [rbp+r8*8], rax
inc r8
jmp .sb
.sbd:
sub [rbp+r14*8], r9
""" + ("" if want_rem else """
mov rax, rbx
shr rax, 6
mov rcx, rbx
and ecx, 63
mov edx, 1
shl rdx, cl
or [r12+rax*8+24], rdx
""") + """
.nx:
jmp .bl
.bd:
""" + fin + TRIM + """
mov rax, r12
jmp .out
.err:
xor eax, eax
.out:
""" + pops(R8d))
divcore('bi_div', False)
divcore('bi_mod', True)
for d in ('doc bi_shl(r, a, k)                   r = a * 2^k  (shift left by k bits)',
          'doc bi_shr(r, a, k)                   r = a / 2^k  (shift right by k bits, drops the low bits)',
          'doc bi_div(r, a, b)                   r = a / b (whole part; b is a big number, not 0 - else returns 0). r must not be a or b (a new block is made then)',
          'doc bi_mod(r, a, b)                   r = a mod b (the remainder as a big number). b not 0 - else returns 0'):
    out.insert(out.index('doc bi_cmp(a, b)                     -1 if a < b, 0 if equal, 1 if a > b') if False else 3, d)

open('inc_src/bigint/bigint.axl', 'w').write('\n'.join(out) + '\n')
print('wrote inc_src/bigint/bigint.axl', len(out), 'lines')
