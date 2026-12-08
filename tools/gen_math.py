#!/usr/bin/env python3
# Generates inc_src/math/inc.txt (decimal numbers: IEEE double) and inc_src/wave/inc.txt (light / heat / sound formulas).
# Doubles travel as their 64 raw bits inside normal Aeloxis integer variables (the same bits `pub x float = 3.14` stores).
# The maths is written once as expression trees and turned into x87 code (64-bit mantissa inside, rounded to a double at the end).
import os,struct,math
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def bits(x): return struct.unpack('<Q',struct.pack('<d',x))[0]

# ---------------- expression trees -> x87 ----------------
class E:
    def __init__(s,op,*a): s.op=op; s.a=a
    def __add__(s,o): return E('+',s,k(o))
    def __radd__(s,o): return E('+',k(o),s)
    def __sub__(s,o): return E('-',s,k(o))
    def __rsub__(s,o): return E('-',k(o),s)
    def __mul__(s,o): return E('*',s,k(o))
    def __rmul__(s,o): return E('*',k(o),s)
    def __truediv__(s,o): return E('/',s,k(o))
    def __rtruediv__(s,o): return E('/',k(o),s)
    def __neg__(s): return E('chs',s)
    def __pow__(s,n):
        assert isinstance(n,int) and n>=1
        r=s
        for _ in range(n-1): r=r*s
        return r
def k(v): return v if isinstance(v,E) else E('k',float(v))
A,B,C,D=[E('arg',i) for i in range(4)]
def fn(name): return lambda *a: E(name,*[k(x) for x in a])
sqrt,sin,cos,tan,atan,exp,exp2,ln,log2,log10,fabs=[fn(n) for n in 'sqrt sin cos tan atan exp exp2 ln log2 log10 fabs'.split()]
atan2=fn('atan2'); pw=fn('pow'); fmod=fn('fmod')
def asin(x): return atan2(x,sqrt(1-x*x))
def acos(x): return atan2(sqrt(1-x*x),x)
def sinh(x): return (exp(x)-exp(-x))*0.5
def cosh(x): return (exp(x)+exp(-x))*0.5
def tanh(x): return (exp(x*2)-1)/(exp(x*2)+1)
PI=math.pi

from fractions import Fraction
from decimal import Decimal,getcontext
getcontext().prec=120
PI_HP=Fraction(Decimal("3.14159265358979323846264338327950288419716939937510582097494459230781640628620899"))
def ext80(fr):
    # 80-bit extended: 64-bit mantissa (integer bit explicit), returns (mantissa, exponent field)
    sign=fr<0; fr=abs(fr); e=0
    while fr>=2: fr/=2; e+=1
    while fr<1: fr*=2; e-=1
    m=int(fr*2**63)     # truncated
    return m,e+16383
def split_pi2():
    half=PI_HP/2
    def cut(v,bits):
        e=0; t=v
        while abs(t)>=2: t/=2; e+=1
        while abs(t)<1: t*=2; e-=1
        m=int(t*2**(bits-1)); return Fraction(m,2**(bits-1))*Fraction(2)**e
    p1=cut(half,40); r=half-p1; p2=cut(r,40); r=r-p2
    return p1,p2,r
P1,P2,P3=split_pi2(); TWO_OVER_PI=2/PI_HP
def dt(fr): 
    m,e=ext80(fr); return '  dq 0x%016X\n  dw 0x%04X'%(m,e)
TRIG="""  if ~ definite _f_trig_h
    jmp _f_trig_skip
    align 16
  _f_c_p1:
%s
  _f_c_p2:
%s
  _f_c_p3:
%s
  _f_c_2opi:
%s
  _f_c_lim:
%s
  _f_trig:
    fld st0
    fabs
    fld tbyte [_f_c_lim]
    fcomip st1
    fstp st0
    jb .nored
    fld tbyte [_f_c_2opi]
    fmul st0, st1
    frndint
    sub rsp, 8
    fist dword [rsp]
    mov eax, [rsp]
    add rsp, 8
    fld st0
    fld tbyte [_f_c_p1]
    fmulp st1, st0
    fsubp st2, st0
    fld st0
    fld tbyte [_f_c_p2]
    fmulp st1, st0
    fsubp st2, st0
    fld tbyte [_f_c_p3]
    fmulp st1, st0
    fsubp st1, st0
    fsincos
    and eax, 3
    ret
  .nored:
    fsincos
    xor eax, eax
    ret
  _f_sinx:
    call _f_trig
    test al, 1
    jz .s
    fstp st1
    jmp .n
  .s:
    fstp st0
  .n:
    test al, 2
    jz .e
    fchs
  .e:
    ret
  _f_cosx:
    call _f_trig
    test al, 1
    jz .c
    fstp st0
    jmp .n
  .c:
    fstp st1
  .n:
    lea ecx, [rax+1]
    test cl, 2
    jz .e
    fchs
  .e:
    ret
  _f_tanx:
    call _f_trig
    test al, 1
    jnz .o
    fdivp st1, st0
    ret
  .o:
    fxch
    fdivp st1, st0
    fchs
    ret
  _f_trig_h:
  _f_trig_skip:
  end if
""" % (dt(P1),dt(P2),dt(P3),dt(TWO_OVER_PI),dt(Fraction(2)**24*PI_HP/2))
EXP2=['  fld st0','  frndint','  fsub st1, st0','  fxch','  f2xm1','  fld1','  faddp','  fscale','  fstp st1']
def gen(e,o,depth=[0]):
    op=e.op
    if op=='arg': o.append('  fld qword [rsp+%d]'%(8*e.a[0]))
    elif op=='k':
        o.append('  mov r9, 0x%016X'%bits(e.a[0])); o.append('  mov [rsp+32], r9'); o.append('  fld qword [rsp+32]')
    elif op in '+-*/':
        gen(e.a[0],o); gen(e.a[1],o)
        o.append({'+':'  faddp st1, st0','-':'  fsubp st1, st0','*':'  fmulp st1, st0','/':'  fdivp st1, st0'}[op])
    else:
        if op=='atan2': gen(e.a[0],o); gen(e.a[1],o); o.append('  fpatan'); return
        if op=='pow':
            gen(e.a[1],o); gen(e.a[0],o); o.append('  fyl2x'); o.extend(EXP2); return
        if op=='fmod':
            gen(e.a[1],o); gen(e.a[0],o); o+=['  @@:','  fprem','  fnstsw ax','  test ax, 0x400','  jnz @b','  fstp st1']; return
        gen(e.a[0],o)
        o.extend({'chs':['  fchs'],'sqrt':['  fsqrt'],'fabs':['  fabs'],'sin':['  call _f_sinx'],'cos':['  call _f_cosx'],'tan':['  call _f_tanx'],
          'atan':['  fld1','  fpatan'],'ln':['  fldln2','  fxch','  fyl2x'],'log2':['  fld1','  fxch','  fyl2x'],'log10':['  fldlg2','  fxch','  fyl2x'],
          'exp2':EXP2,'exp':['  fldl2e','  fmulp st1, st0']+EXP2}[op])
def depth(e):
    if e.op in('arg','k'): return 1
    d=[depth(x) for x in e.a]
    if e.op in ('+','-','*','/','atan2','pow','fmod'): return max(d[0],1+d[1]) if e.op in '+-*/' or e.op=='atan2' else max(d[1],1+d[0])
    return max(d)+(2 if e.op in('exp','exp2','pow','ln','log10','log2','atan','tan') else 0)
def mathcmd(name,n,e):
    assert depth(e)<=7,(name,depth(e))
    uses=set()
    def walk(x):
        uses.add(x.op); [walk(y) for y in x.a if isinstance(y,E)]
    walk(e)
    o=(TRIG.rstrip('\n').split('\n') if uses & {'sin','cos','tan'} else [])+['  sub rsp, 48']+['  mov [rsp+%d], %s'%(8*i,r) for i,r in enumerate(('rax','rcx','rdx','r8')[:n])]
    gen(e,o)
    o+=['  fstp qword [rsp]','  mov rax, [rsp]','  add rsp, 48']
    return 'cmd %s %d none\n%s\n'%(name,n,'\n'.join(o))

def sse2(op): return lambda: ['  movq xmm0, rax','  movq xmm1, rcx','  %s xmm0, xmm1'%op,'  movq rax, xmm0']
def cmp_cmd(cc,swap=False):
    # ucomisd: unordered (NaN) sets CF=ZF=PF=1, so use ja / jae on the swapped operands and test parity for eq
    return None

# ---------------- hand-written helpers (decimal text) ----------------
HELPERS='''  if ~ definite _f_helpers
    jmp _f_helpers_skip
  _f_helpers:
  _f_p10:
    fld1
    push 10
    fild qword [rsp]
    add rsp, 8
  .l:
    test ecx, ecx
    jz .d
    test cl, 1
    jz .s
    fmul st1, st0
  .s:
    fmul st0, st0
    shr ecx, 1
    jmp .l
  .d:
    fstp st0
    ret
  _f_u64:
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
  _f_str:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    sub rsp, 32
    mov rdi, rdx
    mov rbx, rdx
    mov r12, rcx
    cmp r12, 17
    jbe .dok
    mov r12d, 17
  .dok:
    test rax, rax
    jns .pos
    mov byte [rdi], 45
    inc rdi
    btr rax, 63
  .pos:
    mov [rsp], rax
    mov rcx, rax
    shr rcx, 52
    cmp ecx, 0x7FF
    jne .fin
    mov rcx, 0x000FFFFFFFFFFFFF
    test rax, rcx
    jnz .nan
    mov dword [rdi], 0x00666E69
    add rdi, 3
    jmp .done
  .nan:
    mov dword [rdi], 0x006E616E
    add rdi, 3
    jmp .done
  .fin:
    fld qword [rsp]
    test rax, rax
    jz .fixed
    mov rcx, 0x430C6BF526340000
    cmp rax, rcx
    jae .sci
    mov rcx, 0x3EE4F8B588E368F1
    cmp rax, rcx
    jb .sci
  .fixed:
    movq xmm0, rax
    cvttsd2si r13, xmm0
    push r13
    fild qword [rsp]
    add rsp, 8
    fsubp st1, st0
    mov ecx, r12d
    call _f_p10
    fmulp st1, st0
    fistp qword [rsp+8]
    mov rax, 1
    mov ecx, r12d
    jecxz .pd
  .pl:
    lea rax, [rax+rax*4]
    add rax, rax
    dec ecx
    jnz .pl
  .pd:
    mov rsi, rax
    mov rax, [rsp+8]
    cmp rax, rsi
    jb .nc
    sub rax, rsi
    inc r13
  .nc:
    mov [rsp+8], rax
    mov rax, r13
    mov ecx, 1
    call _f_u64
    test r12d, r12d
    jz .done
    mov byte [rdi], 46
    inc rdi
    mov rax, [rsp+8]
    mov ecx, r12d
    call _f_u64
    jmp .done
  .sci:
    fldlg2
    fld st1
    fyl2x
    fstp qword [rsp+8]
    movsd xmm0, [rsp+8]
    cvttsd2si r13, xmm0
    cvtsi2sd xmm1, r13
    ucomisd xmm0, xmm1
    jae .e1
    dec r13
  .e1:
    mov rcx, r13
    test r13, r13
    jns .e2
    neg rcx
    call _f_p10
    fmulp st1, st0
    jmp .sc
  .e2:
    call _f_p10
    fdivp st1, st0
  .sc:
    fld1
    fcomip st1
    jbe .c1
    push 10
    fild qword [rsp]
    add rsp, 8
    fmulp st1, st0
    dec r13
  .c1:
    push 10
    fild qword [rsp]
    add rsp, 8
    fcomip st1
    ja .c2
    push 10
    fild qword [rsp]
    add rsp, 8
    fdivp st1, st0
    inc r13
  .c2:
    mov ecx, r12d
    call _f_p10
    fmulp st1, st0
    fistp qword [rsp+8]
    mov rax, 1
    mov ecx, r12d
    jecxz .qd
  .ql:
    lea rax, [rax+rax*4]
    add rax, rax
    dec ecx
    jnz .ql
  .qd:
    mov rsi, rax
    lea rcx, [rax+rax*4]
    add rcx, rcx
    mov rax, [rsp+8]
    cmp rax, rcx
    jb .q2
    mov rax, rsi
    inc r13
  .q2:
    xor edx, edx
    div rsi
    add al, 48
    mov [rdi], al
    inc rdi
    test r12d, r12d
    jz .ex
    mov byte [rdi], 46
    inc rdi
    mov rax, rdx
    mov ecx, r12d
    call _f_u64
  .ex:
    mov byte [rdi], 101
    inc rdi
    mov rax, r13
    mov byte [rdi], 43
    test rax, rax
    jns .x1
    mov byte [rdi], 45
    neg rax
  .x1:
    inc rdi
    mov ecx, 2
    call _f_u64
  .done:
    mov byte [rdi], 0
    mov rax, rbx
    mov rdx, rdi
    add rsp, 32
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret
  _f_parse:
    push rbx
    push rsi
    mov rsi, rax
    xor ebx, ebx
    xor r10d, r10d
    xor r9d, r9d
    xor r11d, r11d
  .ws:
    mov al, [rsi]
    cmp al, 32
    je .w1
    cmp al, 9
    jne .sg
  .w1:
    inc rsi
    jmp .ws
  .sg:
    cmp al, 45
    jne .s2
    mov r9d, 1
    inc rsi
    jmp .dig
  .s2:
    cmp al, 43
    jne .dig
    inc rsi
  .dig:
    movzx eax, byte [rsi]
    sub eax, 48
    cmp eax, 9
    ja .dot
    inc rsi
    cmp r11d, 18
    jae .drop
    imul rbx, rbx, 10
    add rbx, rax
    test rbx, rbx
    jz .dig
    inc r11d
    jmp .dig
  .drop:
    inc r10d
    jmp .dig
  .dot:
    cmp byte [rsi], 46
    jne .exp
    inc rsi
  .fr:
    movzx eax, byte [rsi]
    sub eax, 48
    cmp eax, 9
    ja .exp
    inc rsi
    cmp r11d, 18
    jae .fr
    imul rbx, rbx, 10
    add rbx, rax
    dec r10d
    test rbx, rbx
    jz .fr
    inc r11d
    jmp .fr
  .exp:
    mov al, [rsi]
    or al, 0x20
    cmp al, 101
    jne .calc
    inc rsi
    xor r8d, r8d
    cmp byte [rsi], 45
    jne .e3
    mov r8d, 1
    inc rsi
    jmp .e4
  .e3:
    cmp byte [rsi], 43
    jne .e4
    inc rsi
  .e4:
    xor ecx, ecx
  .e5:
    movzx eax, byte [rsi]
    sub eax, 48
    cmp eax, 9
    ja .e6
    inc rsi
    cmp ecx, 100000
    jae .e5
    imul ecx, ecx, 10
    add ecx, eax
    jmp .e5
  .e6:
    test r8d, r8d
    jz .e7
    neg ecx
  .e7:
    add r10d, ecx
  .calc:
    push rbx
    fild qword [rsp]
    add rsp, 8
    mov ecx, r10d
    test ecx, ecx
    jz .sgn
    js .ng
    cmp ecx, 6000
    jbe .pp
    mov ecx, 6000
  .pp:
    call _f_p10
    fmulp st1, st0
    jmp .sgn
  .ng:
    neg ecx
    cmp ecx, 6000
    jbe .pn
    mov ecx, 6000
  .pn:
    call _f_p10
    fdivp st1, st0
  .sgn:
    sub rsp, 8
    fstp qword [rsp]
    pop rax
    test r9d, r9d
    jz .rt
    btc rax, 63
  .rt:
    pop rsi
    pop rbx
    ret
  _f_helpers_skip:
  end if
'''

def hand(name,n,needs,body): return 'cmd %s %d %s\n%s\n'%(name,n,needs,body.rstrip('\n'))

FLOAT=[]   # (doc, cmdtext)
def add(doc,text): FLOAT.append((doc,text))
for nm,op,d in (('f_add','addsd','a + b'),('f_sub','subsd','a - b'),('f_mul','mulsd','a * b'),('f_div','divsd','a / b (a/0 = infinity, 0/0 = nan, never stops)')):
    add('%s(a, b)'%nm+' '*0+'\t'+d,hand(nm,2,'none','\n'.join(sse2(op)())))
add('f_sqrt(a)\tsquare root (negative gives nan)',hand('f_sqrt',1,'none','  movq xmm0, rax\n  sqrtsd xmm0, xmm0\n  movq rax, xmm0'))
add('f_neg(a)\t-a',hand('f_neg',1,'none','  btc rax, 63'))
add('f_abs(a)\t|a|',hand('f_abs',1,'none','  btr rax, 63'))
for nm,m,d in (('f_floor',1,'round down'),('f_ceil',2,'round up'),('f_trunc',3,'cut off the fraction (round toward zero)'),('f_rint',0,'round to the nearest, halves to even')):
    add('%s(a)\t%s  (needs SSE4.1)'%(nm,d),hand(nm,1,'none','  movq xmm0, rax\n  roundsd xmm0, xmm0, %d\n  movq rax, xmm0'%m))
add('f_round(a)\tround to the nearest whole number, halves away from zero',hand('f_round',1,'none','''  movq xmm0, rax
  roundsd xmm1, xmm0, 3
  movapd xmm2, xmm0
  subsd xmm2, xmm1
  movq rcx, xmm2
  btr rcx, 63
  mov rdx, 0x3FE0000000000000
  cmp rcx, rdx
  jb @f
  mov rdx, 0x3FF0000000000000
  test rax, rax
  jns .p
  mov rdx, 0xBFF0000000000000
  .p:
  movq xmm2, rdx
  addsd xmm1, xmm2
  @@:
  movq rax, xmm1'''))
add('f_int(n)\tthe whole number n as a double',hand('f_int',1,'none','  cvtsi2sd xmm0, rax\n  movq rax, xmm0'))
add('f_toint(a)\tcut off the fraction, as a whole number (out of range = -9223372036854775808)',hand('f_toint',1,'none','  movq xmm0, rax\n  cvttsd2si rax, xmm0'))
def cmpcmd(nm,doc,code): add('%s(a, b)\t%s (0 if either is nan)'%(nm,doc),hand(nm,2,'none',code))
cmpcmd('f_lt','1 if a < b else 0','  movq xmm0, rcx\n  movq xmm1, rax\n  xor eax, eax\n  ucomisd xmm0, xmm1\n  seta al')
cmpcmd('f_le','1 if a <= b else 0','  movq xmm0, rcx\n  movq xmm1, rax\n  xor eax, eax\n  ucomisd xmm0, xmm1\n  setae al')
cmpcmd('f_gt','1 if a > b else 0','  movq xmm0, rax\n  movq xmm1, rcx\n  xor eax, eax\n  ucomisd xmm0, xmm1\n  seta al')
cmpcmd('f_ge','1 if a >= b else 0','  movq xmm0, rax\n  movq xmm1, rcx\n  xor eax, eax\n  ucomisd xmm0, xmm1\n  setae al')
add('f_eq(a, b)\t1 if a == b else 0 (nan is never equal; 0 == -0)',hand('f_eq',2,'none','  movq xmm0, rax\n  movq xmm1, rcx\n  xor eax, eax\n  ucomisd xmm0, xmm1\n  jp @f\n  sete al\n  @@:'))
add('f_bits(a)\tthe 64 bits of a float as a whole number (for exact comparisons / storing)',hand('f_bits',1,'none','  nop'))
add('f_frombits(n)\tthe float that has these 64 bits (undo f_bits)',hand('f_frombits',1,'none','  nop'))
add('f_isnan(a)\t1 if a is not a number',hand('f_isnan',1,'none','  movq xmm0, rax\n  xor eax, eax\n  ucomisd xmm0, xmm0\n  setp al'))
add('f_isinf(a)\t1 if a is +infinity or -infinity',hand('f_isinf',1,'none','  btr rax, 63\n  mov rcx, 0x7FF0000000000000\n  cmp rax, rcx\n  sete al\n  movzx eax, al'))
add('f_min(a, b)\tthe smaller (the other one if one is nan)',hand('f_min',2,'none','  movq xmm0, rax\n  movq xmm1, rcx\n  ucomisd xmm0, xmm0\n  jp @f\n  ucomisd xmm1, xmm1\n  jp .a\n  minsd xmm0, xmm1\n  jmp @f\n  .a:\n  @@:\n  movq rax, xmm0'.replace('  jp @f\n  ucomisd xmm1, xmm1\n  jp .a\n  minsd xmm0, xmm1\n  jmp @f\n  .a:\n  @@:','  jp .n\n  ucomisd xmm1, xmm1\n  jp @f\n  minsd xmm0, xmm1\n  jmp @f\n  .n:\n  movapd xmm0, xmm1\n  @@:')))
add('f_max(a, b)\tthe larger (the other one if one is nan)',hand('f_max',2,'none','  movq xmm0, rax\n  movq xmm1, rcx\n  ucomisd xmm0, xmm0\n  jp .n\n  ucomisd xmm1, xmm1\n  jp @f\n  maxsd xmm0, xmm1\n  jmp @f\n  .n:\n  movapd xmm0, xmm1\n  @@:\n  movq rax, xmm0'))
add('f_copysign(a, b)\ta with the sign of b',hand('f_copysign',2,'none','  btr rax, 63\n  shr rcx, 63\n  shl rcx, 63\n  or rax, rcx'))
add('f_dec(m, e)\tm * 10^e exactly as text would say it: f_dec(314, -2) = 3.14   (m, e whole numbers)',hand('f_dec',2,'none',HELPERS+'''  push rax
  fild qword [rsp]
  add rsp, 8
  test rcx, rcx
  jz @f
  js .n
  cmp rcx, 6000
  jbe .p
  mov ecx, 6000
  .p:
  call _f_p10
  fmulp st1, st0
  jmp @f
  .n:
  neg rcx
  cmp rcx, 6000
  jbe .q
  mov ecx, 6000
  .q:
  call _f_p10
  fdivp st1, st0
  @@:
  sub rsp, 8
  fstp qword [rsp]
  pop rax'''))
add('f_parse(s)\ttext such as "-12.5e3" (a string in memory, ends with 0) to a double',hand('f_parse',1,'none',HELPERS+'  call _f_parse'))
add('f_str(a, digits, buf)\twrite a as text into buf (64 bytes is enough), digits = places after the point (0..17); 1e-5 .. 1e15 plain, others as 1.23e+20; returns buf (use prints(buf))',hand('f_str',3,'none',HELPERS+'  call _f_str\n  mov rax, rbx'.replace('  mov rax, rbx','')))
add('f_print(a, digits)\tshow a as text and a new line (needs in:os)',hand('f_print',2,'os',HELPERS+'''  sub rsp, 120
  mov rdx, rsp
  call _f_str
  mov byte [rdx], 10
  inc rdx
  sub rdx, rax
  mov rsi, rax
  call _aeloxis_write
  add rsp, 120
  xor eax, eax'''))
M=[('f_sin(a)','sin of a (radians)','f_sin',1,sin(A)),('f_cos(a)','cos of a (radians)','f_cos',1,cos(A)),('f_tan(a)','tan of a (radians)','f_tan',1,tan(A)),
 ('f_asin(a)','arc sin, result in radians (|a| > 1 gives nan)','f_asin',1,asin(A)),('f_acos(a)','arc cos, result in radians','f_acos',1,acos(A)),
 ('f_atan(a)','arc tan, radians','f_atan',1,atan(A)),('f_atan2(y, x)','angle of the point (x, y), -pi..pi','f_atan2',2,atan2(A,B)),
 ('f_exp(a)','e to the power a','f_exp',1,exp(A)),('f_exp2(a)','2 to the power a','f_exp2',1,exp2(A)),('f_ln(a)','natural logarithm (a <= 0 gives nan / -infinity)','f_ln',1,ln(A)),
 ('f_log2(a)','logarithm base 2','f_log2',1,log2(A)),('f_log10(a)','logarithm base 10','f_log10',1,log10(A)),
 ('f_pow(a, b)','a to the power b (a must be > 0)','f_pow',2,pw(A,B)),('f_hypot(a, b)','sqrt(a*a + b*b)','f_hypot',2,sqrt(A*A+B*B)),
 ('f_mod(a, b)','remainder of a / b, same sign as a (like C fmod)','f_mod',2,fmod(A,B)),
 ('f_sinh(a)','hyperbolic sin','f_sinh',1,sinh(A)),('f_cosh(a)','hyperbolic cos','f_cosh',1,cosh(A)),('f_tanh(a)','hyperbolic tan','f_tanh',1,tanh(A)),
 ('f_deg(a)','radians -> degrees','f_deg',1,A*(180/PI)),('f_rad(a)','degrees -> radians','f_rad',1,A*(PI/180))]
for sig,d,nm,n,e in M: add(sig+'\t'+d,mathcmd(nm,n,e))
for nm,v,d in (('f_pi',PI,'pi'),('f_e',math.e,'e (Euler number)'),('f_inf',math.inf,'+infinity'),('f_nan',float('nan'),'not a number')):
    add('%s()\t%s'%(nm,d),hand(nm,0,'none','  mov rax, 0x%016X'%bits(v)))

def write(name,desc,hint,items,extra_head=''):
    out=['name: '+name,'desc: '+desc,'hint: '+hint]
    for doc,_ in items:
        sig,h=doc.split('\t',1); out.append('doc %-34s%s'%(sig,'' if False else '')) if False else None
    lines=['name: '+name,'desc: '+desc,'hint: '+hint]
    for doc,_ in items:
        sig,h=doc.split('\t',1)
        lines.append('doc %s  %s'%(sig.ljust(32),h))
    body='\n'.join(lines)+'\n'+''.join(t for _,t in items)
    os.makedirs(R+'/inc_src/'+name,exist_ok=True)
    open(R+'/inc_src/%s/inc.txt'%name,'w').write(body)
    print(name,len(items),'commands',len(body),'bytes')
write('math','decimal numbers: IEEE double arithmetic, sin/cos/exp/log/pow, text <-> number',
 'doubles live in normal variables as their 64 raw bits (the same bits  pub x float = 3.14  stores); f_* commands calculate with them; print them with f_print / prints(f_str(...)). x86-64 only',FLOAT)

# ---------------- wave: light / heat / sound ----------------
c=299792458.0; h=6.62607015e-34; kB=1.380649e-23; NA=6.02214076e23; qe=1.602176634e-19
sigma=2*PI**5*kB**4/(15*h**3*c**2); wienb=h*c/(kB*4.965114231744276); Rg=kB*NA
G=6.67430e-11; eps0=8.8541878128e-12; mu0=1.25663706212e-6
W=[]
def w(sig,d,nm,n,e): W.append((sig+'\t'+d,mathcmd(nm,n,e)))
def const(nm,v,d): W.append(('%s()\t%s'%(nm,d),hand(nm,0,'none','  mov rax, 0x%016X'%bits(v))))
const('ph_c',c,'speed of light in vacuum, 299792458 m/s'); const('ph_h',h,'Planck constant, J s'); const('ph_kb',kB,'Boltzmann constant, J/K')
const('ph_na',NA,'Avogadro number, 1/mol'); const('ph_r',Rg,'gas constant, J/(mol K)'); const('ph_sigma',sigma,'Stefan-Boltzmann constant, W/(m^2 K^4)')
const('ph_wien',wienb,'Wien displacement constant, m K'); const('ph_e',qe,'elementary charge, C'); const('ph_g',G,'gravitational constant, m^3/(kg s^2)')
const('ph_eps0',eps0,'vacuum permittivity, F/m'); const('ph_mu0',mu0,'vacuum permeability, N/A^2')
# --- light (SI units: metres, hertz, joules, kelvin, radians)
w('light_wl(f)','wavelength in vacuum (m) of light with frequency f (Hz)','light_wl',1,c/A)
w('light_freq(wl)','frequency (Hz) of light with wavelength wl (m)','light_freq',1,c/A)
w('photon_e(f)','energy (J) of one photon of frequency f (Hz) : h f','photon_e',1,h*A)
w('photon_e_wl(wl)','energy (J) of one photon of wavelength wl (m) : h c / wl','photon_e_wl',1,(h*c)/A)
w('photon_wl(e)','wavelength (m) of a photon with energy e (J)','photon_wl',1,(h*c)/A)
w('planck(wl, t)','black body spectral radiance (W / (sr m^3)) at wavelength wl (m), temperature t (K)','planck',2,2*h*c*c/(A**5)/(exp((h*c)/(A*kB*B))-1))
w('wien_peak(t)','wavelength (m) where a black body at t (K) shines the most','wien_peak',1,wienb/A)
w('stefan(t)','power per square metre (W/m^2) a black body at t (K) radiates : sigma t^4','stefan',1,sigma*A**4)
w('snell(n1, a1, n2)','refraction: angle (rad) inside medium n2 for light arriving at angle a1 in n1 (nan = total reflection)','snell',3,asin(A*sin(B)/C))
w('crit_angle(n1, n2)','critical angle (rad) for total internal reflection going from n1 into smaller n2','crit_angle',2,asin(B/A))
w('fresnel_r(n1, n2)','share of light reflected at a surface n1 -> n2 straight on (0..1)','fresnel_r',2,((A-B)/(A+B))**2)
w('brewster(n1, n2)','Brewster angle (rad)','brewster',2,atan(B/A))
w('lens_image(f, d)','thin lens: distance of the image when the object is d away (same unit as f)','lens_image',2,1/(1/A-1/B))
w('lens_mag(f, d)','thin lens: magnification (negative = upside down)','lens_mag',2,-A/(B-A))
w('inv_square(p, r)','intensity at distance r from a point source of power p : p / (4 pi r^2)','inv_square',2,A/(4*PI*B*B))
w('malus(i0, a)','light through a polarizer turned by angle a (rad) : i0 cos^2(a)','malus',2,A*cos(B)**2)
w('beer(i0, alpha, x)','light (or sound) left after distance x in a medium with absorption alpha : i0 e^(-alpha x)','beer',3,A*exp(-B*C))
w('doppler_light(f, beta)','frequency seen when the source moves away at beta = v/c (negative = approaching), relativistic','doppler_light',2,A*sqrt((1-B)/(1+B)))
w('lorentz(beta)','Lorentz factor 1 / sqrt(1 - beta^2), beta = v/c','lorentz',1,1/sqrt(1-A*A))
w('rayleigh(wl, d)','smallest angle (rad) a lens/aperture of diameter d can separate at wavelength wl : 1.22 wl / d','rayleigh',2,1.22*A/B)
w('fringe(wl, l, d)','double slit: distance between bright fringes on a screen l away, slits d apart : wl l / d','fringe',3,A*B/C)
w('slit_min(wl, a, m)','single slit of width a: angle (rad) of the m-th dark fringe','slit_min',3,asin(C*A/B))
w('refr_index(v)','refractive index of a medium where light travels at v (m/s)','refr_index',1,c/A)
# --- heat
w('heat_q(m, c, dt)','heat (J) to change mass m (kg) with specific heat c (J/(kg K)) by dt (K)','heat_q',3,A*B*C)
w('heat_cond(k, area, dt, l)','heat flow (W) through a wall: conductivity k, area, temperature difference dt, thickness l','heat_cond',4,A*B*C/D)
w('heat_rad(e, area, t, tenv)','net power (W) a body with emissivity e radiates to surroundings at tenv (K)','heat_rad',4,A*B*sigma*(C**4-D**4))
w('cooling(t, tenv, k, time)','Newton cooling: temperature after time : tenv + (t - tenv) e^(-k time)','cooling',4,B+(A-B)*exp(-C*D))
w('expand(l0, alpha, dt)','length after heating by dt (K), linear expansion alpha : l0 (1 + alpha dt)','expand',3,A*(1+B*C))
w('gas_p(n, t, v)','ideal gas pressure (Pa) : n R t / v   (n in mol, t in K, v in m^3)','gas_p',3,A*Rg*B/C)
w('rms_speed(t, m)','typical speed (m/s) of gas molecules of mass m (kg) at t (K) : sqrt(3 kB t / m)','rms_speed',2,sqrt(3*kB*A/B))
w('c_to_k(c)','Celsius -> Kelvin','c_to_k',1,A+273.15); w('k_to_c(k)','Kelvin -> Celsius','k_to_c',1,A-273.15)
w('c_to_f(c)','Celsius -> Fahrenheit','c_to_f',1,A*1.8+32); w('f_to_c(f)','Fahrenheit -> Celsius','f_to_c',1,(A-32)/1.8)
# --- sound / waves
w('sound_c(tc)','speed of sound in air (m/s) at tc degrees Celsius','sound_c',1,331.3*sqrt(1+A/273.15))
w('sound_gas(gamma, t, m)','speed of sound (m/s) in a gas: adiabatic index gamma, t (K), molar mass m (kg/mol)','sound_gas',3,sqrt(A*Rg*B/C))
w('wave_wl(v, f)','wavelength = speed / frequency','wave_wl',2,A/B)
w('wave_v(f, wl)','speed = frequency * wavelength','wave_v',2,A*B)
w('wave_k(wl)','wave number 2 pi / wl','wave_k',1,2*PI/A)
w('wave_w(f)','angular frequency 2 pi f','wave_w',1,2*PI*A)
w('wave_y(amp, k, x, ph)','travelling wave amp * sin(k x - ph) where ph = omega * time (+ start phase)','wave_y',4,A*sin(B*C-D))
w('wave_sum(a1, a2, dphi)','amplitude of two waves of the same frequency added, phase difference dphi (rad)','wave_sum',3,sqrt(A*A+B*B+2*A*B*cos(C)))
w('beat(f1, f2)','beat frequency |f1 - f2|','beat',2,fabs(A-B))
w('spl(p)','sound pressure level (dB SPL) of a pressure p (Pa), 0 dB = 20 micropascal','spl',1,20*log10(A/2e-5))
w('spl_p(db)','pressure (Pa) of a sound at db dB SPL','spl_p',1,2e-5*pw(10,A/20))
w('db_i(i)','level (dB) of an intensity i (W/m^2), 0 dB = 1e-12 W/m^2','db_i',1,10*log10(A/1e-12))
w('db_sum(a, b)','level (dB) of two sounds added','db_sum',2,10*log10(pw(10,A/10)+pw(10,B/10)))
w('doppler_s(f, c, vo, vs)','sound pitch heard: f * (c + vo) / (c - vs); vo = listener speed toward the source, vs = source speed toward the listener','doppler_s',4,A*(B+C)/(B-D))
w('note(n)','frequency (Hz) of MIDI note n (a double; 69 = A4 = 440 Hz)','note',1,440*pw(2,(A-69)/12))
w('string_f(l, t, mu)','first tone (Hz) of a string: length l, tension t (N), mass per length mu (kg/m)','string_f',3,sqrt(B/C)/(2*A))
w('pipe_open(l, c, n)','n-th tone (Hz) of a pipe open at both ends','pipe_open',3,C*B/(2*A))
w('pipe_closed(l, c, n)','n-th tone (Hz) of a pipe closed at one end (n = 1, 2, 3 ...)','pipe_closed',3,(2*C-1)*B/(4*A))
w('acoustic_r(z1, z2)','share of sound power reflected at a boundary between impedances z1 and z2','acoustic_r',2,((B-A)/(B+A))**2)
write('wave','physics formulas for light, heat and sound (SI units, doubles)',
 'doubles in normal variables (see in:math); formulas for light (photon energy, Planck, refraction, lenses), heat (conduction, radiation, cooling, gas) and sound (speed, decibel, Doppler, strings, pipes). Needs in:math only to print results. x86-64 only',W)
