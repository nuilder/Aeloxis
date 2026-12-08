#!/usr/bin/env python3
# Generates inc_src/sec/inc.txt : security commands (hashes, HMAC, checksums, stream cipher block, constant-time compare, wiping, true random numbers)
import os,struct,math
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
K=[0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2]
H0=[0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19]
def dd(v): return '\n'.join('  dd '+', '.join('0x%08X'%x for x in v[i:i+4]) for i in range(0,len(v),4))
SHA='''  if ~ definite _sec_sha
    jmp _sec_sha_skip
  _sec_k:
%s
  _sec_h0:
%s
  _sec_iv:
    lea rax, [_sec_h0]
    mov ecx, 8
  .l:
    mov edx, [rax+rcx*4-4]
    mov [rdi+rcx*4-4], edx
    dec ecx
    jnz .l
    ret
  _sec_blk:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 256
    xor ecx, ecx
  .ld:
    mov eax, [rsi+rcx*4]
    bswap eax
    mov [rsp+rcx*4], eax
    inc ecx
    cmp ecx, 16
    jb .ld
  .ex:
    mov eax, [rsp+rcx*4-60]
    mov edx, eax
    ror eax, 7
    mov r8d, edx
    ror r8d, 18
    xor eax, r8d
    shr edx, 3
    xor eax, edx
    mov r9d, [rsp+rcx*4-8]
    mov edx, r9d
    ror r9d, 17
    mov r8d, edx
    ror r8d, 19
    xor r9d, r8d
    shr edx, 10
    xor r9d, edx
    add eax, r9d
    add eax, [rsp+rcx*4-64]
    add eax, [rsp+rcx*4-28]
    mov [rsp+rcx*4], eax
    inc ecx
    cmp ecx, 64
    jb .ex
    mov r8d, [rdi]
    mov r9d, [rdi+4]
    mov r10d, [rdi+8]
    mov r11d, [rdi+12]
    mov r12d, [rdi+16]
    mov r13d, [rdi+20]
    mov r14d, [rdi+24]
    mov r15d, [rdi+28]
    xor ecx, ecx
  .rd:
    mov eax, r12d
    ror eax, 6
    mov ebx, r12d
    ror ebx, 11
    xor eax, ebx
    mov ebx, r12d
    ror ebx, 25
    xor eax, ebx
    mov ebx, r13d
    and ebx, r12d
    mov ebp, r12d
    not ebp
    and ebp, r14d
    xor ebx, ebp
    add eax, ebx
    add eax, r15d
    add eax, [rsp+rcx*4]
    lea rdx, [_sec_k]
    add eax, [rdx+rcx*4]
    mov ebx, r8d
    ror ebx, 2
    mov ebp, r8d
    ror ebp, 13
    xor ebx, ebp
    mov ebp, r8d
    ror ebp, 22
    xor ebx, ebp
    mov ebp, r8d
    and ebp, r9d
    mov edx, r8d
    and edx, r10d
    xor ebp, edx
    mov edx, r9d
    and edx, r10d
    xor ebp, edx
    add ebx, ebp
    mov r15d, r14d
    mov r14d, r13d
    mov r13d, r12d
    mov r12d, r11d
    add r12d, eax
    mov r11d, r10d
    mov r10d, r9d
    mov r9d, r8d
    mov r8d, eax
    add r8d, ebx
    inc ecx
    cmp ecx, 64
    jb .rd
    add [rdi], r8d
    add [rdi+4], r9d
    add [rdi+8], r10d
    add [rdi+12], r11d
    add [rdi+16], r12d
    add [rdi+20], r13d
    add [rdi+24], r14d
    add [rdi+28], r15d
    add rsp, 256
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
  _sec_run:
    push rbx
    push r12
    push r13
    sub rsp, 128
    mov rbx, rcx
    mov r12, r8
  .full:
    cmp rbx, 64
    jb .tail
    call _sec_blk
    add rsi, 64
    sub rbx, 64
    jmp .full
  .tail:
    push rdi
    lea rdi, [rsp+8]
    mov rcx, rbx
    rep movsb
    mov byte [rdi], 0x80
    inc rdi
    mov edx, 56
    cmp rbx, 56
    jb .z
    mov edx, 120
  .z:
    lea rcx, [rsp+8+rdx]
    sub rcx, rdi
    xor eax, eax
    rep stosb
    mov rax, r12
    shl rax, 3
    bswap rax
    mov [rsp+8+rdx], rax
    mov r13d, edx
    pop rdi
    lea rsi, [rsp]
    call _sec_blk
    cmp r13d, 120
    jne .d
    lea rsi, [rsp+64]
    call _sec_blk
  .d:
    add rsp, 128
    pop r13
    pop r12
    pop rbx
    ret
  _sec_sha:
    push rbx
    push rsi
    push rdi
    push r12
    sub rsp, 32
    mov r12, rdx
    mov rsi, rax
    mov rbx, rcx
    lea rdi, [rsp]
    call _sec_iv
    mov rcx, rbx
    mov r8, rbx
    call _sec_run
    mov rdi, r12
    xor ecx, ecx
  .o:
    mov eax, [rsp+rcx*4]
    bswap eax
    mov [rdi+rcx*4], eax
    inc ecx
    cmp ecx, 8
    jb .o
    mov rax, r12
    add rsp, 32
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret
  _sec_hmac:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 192
    mov r12, rax
    mov rbx, rcx
    mov r13, rdx
    mov r15, r8
    mov r14d, r8d
    shr r15, 32
    lea rdi, [rsp]
    xor eax, eax
    mov ecx, 8
    rep stosq
    cmp r15, 64
    ja .hk
    mov rsi, rbx
    lea rdi, [rsp]
    mov rcx, r15
    rep movsb
    jmp .kd
  .hk:
    mov rax, rbx
    mov rcx, r15
    lea rdx, [rsp]
    call _sec_sha
  .kd:
    xor ecx, ecx
  .i:
    mov al, [rsp+rcx]
    xor al, 0x36
    mov [rsp+64+rcx], al
    inc ecx
    cmp ecx, 64
    jb .i
    lea rdi, [rsp+128]
    call _sec_iv
    lea rsi, [rsp+64]
    lea rdi, [rsp+128]
    call _sec_blk
    mov rsi, r13
    mov rcx, r14
    lea r8, [r14+64]
    lea rdi, [rsp+128]
    call _sec_run
    xor ecx, ecx
  .s:
    mov eax, [rsp+128+rcx*4]
    bswap eax
    mov [rsp+160+rcx*4], eax
    inc ecx
    cmp ecx, 8
    jb .s
    lea rdi, [rsp+128]
    call _sec_iv
    xor ecx, ecx
  .p:
    mov al, [rsp+rcx]
    xor al, 0x5C
    mov [rsp+64+rcx], al
    inc ecx
    cmp ecx, 64
    jb .p
    lea rsi, [rsp+64]
    lea rdi, [rsp+128]
    call _sec_blk
    lea rsi, [rsp+160]
    mov ecx, 32
    mov r8d, 96
    lea rdi, [rsp+128]
    call _sec_run
    xor ecx, ecx
  .q:
    mov eax, [rsp+128+rcx*4]
    bswap eax
    mov [r12+rcx*4], eax
    inc ecx
    cmp ecx, 8
    jb .q
    mov rax, r12
    add rsp, 192
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret
  _sec_sha_skip:
  end if
'''%(dd(K),dd(H0))

def qr(a,b,c,d):
    X=64
    o=['    mov eax, [rsp+%d]'%(X+4*a),'    mov ebx, [rsp+%d]'%(X+4*b),'    mov ecx, [rsp+%d]'%(X+4*c),'    mov edx, [rsp+%d]'%(X+4*d)]
    for (p,q,r,n) in ((0,1,3,16),(2,3,1,12),(0,1,3,8),(2,3,1,7)):
        regs='eax ebx ecx edx'.split()
        A,Bq,Cq,Dq=regs
        if (p,q,r,n)==(0,1,3,16): o+=['    add eax, ebx','    xor edx, eax','    rol edx, 16']
        if (p,q,r,n)==(2,3,1,12): o+=['    add ecx, edx','    xor ebx, ecx','    rol ebx, 12']
        if (p,q,r,n)==(0,1,3,8): o+=['    add eax, ebx','    xor edx, eax','    rol edx, 8']
        if (p,q,r,n)==(2,3,1,7): o+=['    add ecx, edx','    xor ebx, ecx','    rol ebx, 7']
    o+=['    mov [rsp+%d], eax'%(X+4*a),'    mov [rsp+%d], ebx'%(X+4*b),'    mov [rsp+%d], ecx'%(X+4*c),'    mov [rsp+%d], edx'%(X+4*d)]
    return o
CH=['  if ~ definite _sec_chacha','    jmp _sec_chacha_skip','  _sec_chacha:']
CH+=['    push rbx','    push rsi','    push rdi','    push r12','    push r13','    push r14','    push r15','    push rbp','    sub rsp, 128',
     '    mov r9, rax','    mov r10, rcx']
for i,v in enumerate((0x61707865,0x3320646e,0x79622d32,0x6b206574)): CH.append('    mov dword [rsp+%d], 0x%08X'%(4*i,v))
for i in range(8): CH+=['    mov r11d, [r9+%d]'%(4*i),'    mov [rsp+%d], r11d'%(16+4*i)]
CH.append('    mov [rsp+48], edx')
for i in range(3): CH+=['    mov r11d, [r10+%d]'%(4*i),'    mov [rsp+%d], r11d'%(52+4*i)]
for i in range(16): CH+=['    mov r11d, [rsp+%d]'%(4*i),'    mov [rsp+%d], r11d'%(64+4*i)]
CH.append('    mov ebp, 10'); CH.append('  .r:')
for q in ((0,4,8,12),(1,5,9,13),(2,6,10,14),(3,7,11,15),(0,5,10,15),(1,6,11,12),(2,7,8,13),(3,4,9,14)): CH+=qr(*q)
CH+=['    dec ebp','    jnz .r']
for i in range(16): CH+=['    mov eax, [rsp+%d]'%(64+4*i),'    add eax, [rsp+%d]'%(4*i),'    mov [r8+%d], eax'%(4*i)]
CH+=['    mov rax, r8','    add rsp, 128','    pop rbp','    pop r15','    pop r14','    pop r13','    pop r12','    pop rdi','    pop rsi','    pop rbx','    ret','  _sec_chacha_skip:','  end if']
CHA='\n'.join(CH)+'\n'

cmds=[]; docs=[]
def cmd(sig,help,name,n,needs,body):
    docs.append((sig,help)); cmds.append('cmd %s %d %s\n%s\n'%(name,n,needs,body.rstrip('\n')))
cmd('sha256(p, n, out)','SHA-256 of the n bytes at address p; the 32-byte digest is written to out; returns out','sha256',3,'none',SHA+'  call _sec_sha')
cmd('hmac_sha256(out, key, msg, lens)','HMAC-SHA-256 into out (32 bytes). lens = key_length * 4294967296 + message_length. returns out','hmac_sha256',4,'none',SHA+'  call _sec_hmac')
cmd('crc32_zip(p, n)','CRC-32 (the zip / PNG one) of n bytes at p','crc32_zip',2,'none','''  mov rsi, rax
  mov rdx, rcx
  mov eax, -1
  @@:
  test rdx, rdx
  jz .e
  xor al, [rsi]
  inc rsi
  mov ecx, 8
  .k:
  shr eax, 1
  jnc .n
  xor eax, 0xEDB88320
  .n:
  dec ecx
  jnz .k
  dec rdx
  jmp @b
  .e:
  not eax''')
cmd('adler32(p, n)','Adler-32 checksum of n bytes at p','adler32',2,'none','''  mov rsi, rax
  mov rdx, rcx
  mov r8d, 1
  xor r9d, r9d
  @@:
  test rdx, rdx
  jz .e
  movzx eax, byte [rsi]
  add r8d, eax
  cmp r8d, 65521
  jb .a
  sub r8d, 65521
  .a:
  add r9d, r8d
  cmp r9d, 65521
  jb .b
  sub r9d, 65521
  .b:
  inc rsi
  dec rdx
  jmp @b
  .e:
  mov eax, r9d
  shl rax, 16
  or rax, r8''')
cmd('ct_eq(a, b, n)','1 if the n bytes at a and b are the same, else 0; always looks at all n bytes (no timing leak)','ct_eq',3,'none','''  mov rsi, rax
  mov rdi, rcx
  xor eax, eax
  @@:
  test rdx, rdx
  jz .e
  mov r9b, [rsi]
  xor r9b, [rdi]
  or al, r9b
  inc rsi
  inc rdi
  dec rdx
  jmp @b
  .e:
  movzx eax, al
  dec eax
  shr eax, 31''')
cmd('ct_sel(cond, a, b)','a if cond is not 0, else b; without a jump on cond (no timing leak)','ct_sel',3,'none','''  mov r8, rax
  neg r8
  sbb r8, r8
  and rcx, r8
  not r8
  and rdx, r8
  or rcx, rdx
  mov rax, rcx''')
cmd('mem_wipe(p, n)','overwrite n bytes at p with zeros (the compiler never removes it)','mem_wipe',2,'none','''  mov rdi, rax
  xor eax, eax
  rep stosb''')
cmd('mem_xor(dst, src, n)','dst[i] = dst[i] xor src[i] for n bytes (use with chacha20_block for a stream cipher)','mem_xor',3,'none','''  @@:
  test rdx, rdx
  jz .e
  mov r8b, [rcx]
  xor [rax], r8b
  inc rax
  inc rcx
  dec rdx
  jmp @b
  .e:
  xor eax, eax''')
cmd('hex_enc(src, n, dst)','write the n bytes at src as 2n lowercase hex letters + a 0 at dst; returns dst','hex_enc',3,'none','''  mov rsi, rax
  mov rdi, rdx
  mov r10, rdx
  @@:
  test rcx, rcx
  jz .e
  movzx eax, byte [rsi]
  mov r8d, eax
  shr r8d, 4
  and eax, 15
  lea r9d, [r8+48]
  cmp r8d, 9
  jbe .a
  add r9d, 39
  .a:
  mov [rdi], r9b
  lea r9d, [rax+48]
  cmp eax, 9
  jbe .b
  add r9d, 39
  .b:
  mov [rdi+1], r9b
  add rdi, 2
  inc rsi
  dec rcx
  jmp @b
  .e:
  mov byte [rdi], 0
  mov rax, r10''')
cmd('chacha20_block(key, nonce, counter, out)','ChaCha20 (RFC 8439): 64 bytes of key stream into out. key = 32 bytes, nonce = 12 bytes, counter = block number. xor them over your data with mem_xor','chacha20_block',4,'none',CHA+'  call _sec_chacha')
cmd('rand_ok()','1 if this CPU has the RDRAND hardware random generator, else 0','rand_ok',0,'cpu','''  push rbx
  mov eax, 1
  cpuid
  pop rbx
  mov eax, ecx
  shr eax, 30
  and eax, 1''')
cmd('rand_u64()','a true random 64-bit number from the CPU (check rand_ok() first; 0 if the generator is out of entropy)','rand_u64',0,'cpu','''  mov ecx, 100
  @@:
  rdrand rax
  jc @f
  dec ecx
  jnz @b
  xor eax, eax
  @@:''')
cmd('rand_below(n)','a true random number 0 .. n-1 without bias (-1 if n is 0 or the generator failed)','rand_below',1,'cpu','''  mov rcx, rax
  test rcx, rcx
  jz .bad
  mov rax, rcx
  neg rax
  xor edx, edx
  div rcx
  mov r9, rdx
  mov r10d, 200
  .t:
  rdrand r8
  jnc .f
  cmp r8, r9
  jb .t
  mov rax, r8
  xor edx, edx
  div rcx
  mov rax, rdx
  jmp .e
  .f:
  dec r10d
  jnz .t
  .bad:
  mov rax, -1
  .e:''')
cmd('rand_bytes(p, n)','fill n bytes at p with true random bytes. 0 = ok, -1 = the generator failed','rand_bytes',2,'cpu','''  mov rdi, rax
  mov rsi, rcx
  xor eax, eax
  .l:
  test rsi, rsi
  jz .e
  mov r10d, 100
  .r:
  rdrand r8
  jc .g
  dec r10d
  jnz .r
  mov rax, -1
  jmp .e
  .g:
  mov ecx, 8
  .b:
  test rsi, rsi
  jz .e
  mov [rdi], r8b
  shr r8, 8
  inc rdi
  dec rsi
  dec ecx
  jnz .b
  jmp .l
  .e:''')
lines=['name: sec','desc: security: SHA-256, HMAC, CRC32, ChaCha20, constant-time compare, wiping memory, true random numbers',
 'hint: memory and bytes work on raw addresses (alloc, peek, poke); hashes and the cipher block are exact, the random numbers come from the CPU (RDRAND). x86-64 only']
for s,h in docs: lines.append('doc %s  %s'%(s.ljust(36),h))
os.makedirs(R+'/inc_src/sec',exist_ok=True)
open(R+'/inc_src/sec/inc.txt','w').write('\n'.join(lines)+'\n'+''.join(cmds)); print('sec',len(docs),'commands')
