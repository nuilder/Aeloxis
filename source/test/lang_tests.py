import subprocess, sys, os, re, tempfile
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__))) if '__file__' in globals() else os.getcwd()
ENG=R+'/aeloxisc'; FG=R+'/tc/fasmg.x64'
env=dict(os.environ, INCLUDE=R+'/tc/include')
def run(src, names):
    d=tempfile.mkdtemp(); p=d+'/t.axis'; open(p,'w').write(src)
    asm=subprocess.run([ENG,'-S',p],capture_output=True,text=True)
    if asm.returncode: return 'ENGINE ERR '+asm.stderr.strip()
    open(d+'/t.asm','w').write(asm.stdout)
    r=subprocess.run([FG,d+'/t.asm',d+'/t.bin'],capture_output=True,text=True,env=env)
    if r.returncode: return 'FASMG ERR '+r.stdout[-300:]+r.stderr[-300:]
    tot=asm.stdout.count(': db 64 dup 0')
    r=subprocess.run(['python3','-I',os.path.join(os.path.dirname(os.path.abspath(__file__)),'runbin.py'),d+'/t.bin',str(len(names)),str(tot)],capture_output=True,text=True,timeout=10)
    if r.returncode: return 'RUN ERR rc=%s %s'%(r.returncode,r.stderr[-200:])
    return dict(zip(names,map(int,r.stdout.split())))
T=[]
def t(name,src,names,exp): T.append((name,src,names,exp))
t('arith ltr','pub A = 2 + 3 * 4\npub B = 10 - 3 - 2\npub C = 7 / 2\npub D = 17 % 5\npub E = -5 + 8',['A','B','C','D','E'],dict(A=20,B=5,C=3,D=2,E=3))
t('compare','pub A = 3 == 3\npub B = 3 != 3\npub C = 2 < 3\npub D = 2 > 3\npub E = 3 >= 3\npub F = 4 <= 3',list('ABCDEF'),dict(A=1,B=0,C=1,D=0,E=1,F=0))
t('logic','pub A = true and false\npub B = true or false\npub C = true xor true\npub D = not false\npub E = 5 and 2\npub F = nl',list('ABCDEF'),dict(A=0,B=1,C=0,D=1,E=1,F=0))
t('if/elif/else','pub K = 7\npub R = 0\nIf K == 1: {\n R = 10\n} elif K == 7: {\n R = 70\n} else: {\n R = 99\n}\npub S = 0\nIf K > 100: {\n S = 1\n} else: {\n S = 2\n}',['K','R','S'],dict(K=7,R=70,S=2))
t('while','pub I = 0\npub S = 0\nwhile I < 5: {\n S = S + I\n I++\n}',['I','S'],dict(I=5,S=10))
t('for up','pub S = 0\nfor (i:1,10,i++): {\n S = S + i\n}',['S','i'],dict(S=55,i=11))
t('for down','pub S = 0\nfor (i:5,1,i--): {\n S = S * 10 + i\n}',['S','i'],dict(S=54321,i=0))
t('break/continue','pub S = 0\nfor (i:1,10,i++): {\n If i == 3: {\n continue\n }\n If i == 6: {\n break\n }\n S = S + i\n}',['S','i'],dict(S=1+2+4+5,i=6))
t('nested loops','pub S = 0\nfor (i:1,3,i++): {\n for (j:1,3,j++): {\n S = S + (i * j)\n }\n}',['S','i','j'],dict(S=36,i=4,j=4))
t('function','in:noopt\nfunction add(a, b): {\n return a + b\n}\npub R = add(3, 4)\npub Q = add(R, 10)',['a','b','R','Q'],dict(a=7,b=10,R=7,Q=17))
t('function loop','in:noopt\nfunction sq(n): {\n return n * n\n}\npub S = 0\nfor (i:1,4,i++): {\n S = S + sq(i)\n}',['n','S','i'],dict(n=4,S=30,i=5))
t('recursion','function fact(n): {\n If n <= 1: {\n return 1\n }\n return n * fact(n - 1)\n}\npub R = fact(5)',['n','R'],dict(n=5,R=120))
t('paren precedence','pub A = 2 + (3 * 4)\npub B = (2 + 3) * 4\npub C = 2 + 3 * 4',['A','B','C'],dict(A=14,B=20,C=20))
t('send var','pub A = 0\npub K = 9\nsend(A, 5, 6, K + 1)',['A','K'],None)

# ---- scope / const / nldel / purge ----
t('scr block scope','pub R = 0\nIf true: {\n scr t = 5\n R = t + 1\n}',['R'],dict(R=6))
t('scr shadows pub','pub x = 1\npub R = 0\nIf true: {\n scr x = 10\n R = x\n}',['x','R'],dict(x=1,R=10))
t('scr init reads outer','pub x = 1\npub R = 0\nIf true: {\n scr x = x + 1\n R = x\n}',['x','R'],dict(x=1,R=2))
t('scr in loop','pub S = 0\nfor (i:1,4,i++): {\n scr d = i * 2\n S = S + d\n}',['S','i'],dict(S=20,i=5))
t('scr redeclare in sibling blocks','pub R = 0\nIf true: {\n scr t = 3\n R = R + t\n}\nIf true: {\n scr t = 4\n R = R + t\n}',['R'],dict(R=7))
t('con pub','pub con K = 7\npub R = K * 2',['K','R'],dict(K=7,R=14))
t('con scr','pub R = 0\nIf true: {\n scr con c = 6\n R = c + 1\n}',['R'],dict(R=7))
t('nldel reads as 0','pub a = 5\npub R = 0\na = nldel\nR = a + 3',['a','R'],dict(a=0,R=3))
t('nl is NOT purged','pub z = nl\npurge\npub R = z + 1',['z','R'],dict(z=0,R=1))
t('nldel + purge + redeclare','pub a = 5\npub R = 0\na = nldel\npurge\npub a = 9\nR = a',['a','R'],dict(a=9,R=9))
t('purge named keeps others','pub a = 1\npub b = 2\npub R = 0\na = nldel\nb = nldel\npurge a\npub a = 4\nR = a + b',['a','b','R'],dict(a=4,b=0,R=4))
t('assign revives nldel','pub a = 1\npub R = 0\na = nldel\na = 5\npurge\nR = a',['a','R'],dict(a=5,R=5))
t('decl as nldel','pub a = nldel\npurge\npub a = 3\npub R = a',['a','R'],dict(a=3,R=3))
t('purge inside function','pub t = 8\nfunction f(): {\n t = nldel\n purge\n}\nf()\npub t = 2\npub R = t',['t','R'],dict(t=2,R=2))
def err(name,src,frag): T.append((name,src,None,frag))
t('sendregisters mov eax,2 returns rax',"pub R = sendregisters('x:0-39', |1011 1000 00000010 00000000 00000000 00000000|)",['R'],{'R':2})
t('sendregisters per-field numbers',"pub R = sendregisters('op:32-39,imm:0-31', 184, 77)",['R'],{'R':77<<24})
t('sendregisters bits split by fields',"pub R = sendregisters('op:32-39,imm:0-31', |10111000 00000000000000000000000000000111|)",['R'],{'R':7<<24})
t('sendregisters bytes in written order (imm little-endian)',"pub R = sendregisters('op:32-39,b0:24-31,b1:16-23,b2:8-15,b3:0-7', 184, 77, 0, 0, 0)",['R'],{'R':77})
t('sendregisters then continues',"pub R = 5\nsendregisters('x:0-39', |1011 1000 00000010 00000000 00000000 00000000|)\nR = R + 1",['R'],{'R':6})
t('sendregisters inc rax (48 FF C0) after value',"pub R = 9\nR = sendregisters('x:0-23', |01001000 11111111 11000000|)",['R'],{'R':10})
err('E sendregisters count','sendregisters(\'a:0-3\', 1, 2)','does not match the number of fields')
err('E sendregisters bits','sendregisters(\'a:0-3,b:4-7\', |111|)','number of bits')
err('E sendregisters fmt','sendregisters(\'junk\', 1)','format like')
err('E sendregisters runtime value','pub x = 1\nsendregisters(\'a:0-7\', x)','numbers or')
t('hex literal |0x..|',"pub R = |0x1F|\npub S = |0x 0A b0|",['R','S'],{'R':31,'S':0x0AB0})
t('sendregisters hex block mov eax,2',"pub R = sendregisters('x:0-39', |0xB8 02 00 00 00|)",['R'],{'R':2})
t('sendregisters hex inc rax',"pub R = 9\nR = sendregisters('x:0-23', |0x48 FF C0|)",['R'],{'R':10})
t('sendregisters hex per field',"pub R = 9\nR = sendregisters('a:16-23,b:8-15,c:0-7', |0x48|, |0xFF|, 0xC0)",['R'],{'R':10})
err('E sendregisters hex width','sendregisters(\'x:0-15\', |0x48 FF C0|)','number of bits')
t('hex number 0x',"pub A = 0xFF\npub B = 0x10 + 1",['A','B'],{'A':255,'B':17})
t('send fills a variable up to 8 values',"pub A = 0\npub B = 777\nsend(A, 1,2,3,4,5,6,7,8)",['A','B'],{'A':1,'B':777})
err('E send overflows slot','pub A = 0\npub B = 777\nsend(A, 1,2,3,4,5,6,7,8,9)','at most 8 values')
t('division and modulo',"pub A = 7 / 2\npub B = 7 % 2\npub C = 0 - 7\npub D = C / 2\npub E = C % 2\npub F = 7 / (0 - 1)\npub G = 7 % (0 - 1)\npub H = C / (0 - 1)",['A','B','C','D','E','F','G','H'],{'A':3,'B':1,'C':-7,'D':-3,'E':-1,'F':-7,'G':0,'H':7})
t('INT_MIN / -1 does not trap',"pub M = 0 - 9223372036854775807 - 1\npub A = M / (0 - 1)\npub B = M % (0 - 1)",['M','A','B'],{'M':-9223372036854775808,'A':-9223372036854775808,'B':0})
err('E const assign','pub con K = 1\nK = 2','constant')
err('E const ++','pub con K = 1\nK++','constant')
err('E const nldel','pub con K = 1\nK = nldel','constant')
err('E scr con assign','If true: {\n scr con c = 1\n c = 2\n}','constant')
err('E scr outside','If true: {\n scr t = 1\n}\npub R = t','not declared')
err('E use after purge','pub a = 1\na = nldel\npurge\npub R = a','deleted by purge')
err('E assign after purge','pub a = 1\na = nldel\npurge\na = 3','deleted by purge')
err('E redeclare alive','pub a = 1\npub a = 2','already declared')
err('E scr redeclare alive','If true: {\n scr a = 1\n scr a = 2\n}','already declared')
err('E purge not nldel','pub a = 1\npurge a','does not hold nldel')
err('E assign undeclared','q = 1','not declared')
err('E error has line','pub a = 1\n\npub a = 2','line 3')
t('builtins math',"pub a = 0 - 7\npub b = 3\npub r = abs(a)\npub m = min(a, b)\npub x = max(a, b)\npub c = clamp(100, 0, 50)\npub c2 = clamp(0 - 5, 0, 50)\npub s1 = sign(a)\npub s2 = sign(0)\npub s3 = sign(9)",['a','b','r','m','x','c','c2','s1','s2','s3'],dict(a=-7,b=3,r=7,m=-7,x=3,c=50,c2=0,s1=-1,s2=0,s3=1))
t('builtins bits',"pub a = shl(1, 5)\npub b = shl(1, 64)\npub c = shl(1, 0 - 1)\npub d = shr(256, 4)\npub e = sar(0 - 8, 1)\npub f = sar(0 - 8, 200)\npub g = rol(1, 3)\npub h = ror(1, 1)\npub i = band(12, 10)\npub j = bor(12, 10)\npub k = bxor(12, 10)\npub l = bnot(0)\npub m = odd(7)\npub n = even(7)",list('abcdefghijklmn'),dict(a=32,b=0,c=0,d=16,e=-4,f=-1,g=8,h=-9223372036854775808,i=8,j=14,k=6,l=-1,m=1,n=0))
t('builtins nest and mix',"pub R = max(abs(0 - 9), min(4, 2 + 3)) + clamp(shl(1, 4), 0, 10)",['R'],dict(R=19))
t('swap',"pub a = 1\npub b = 2\nswap(a, b)",['a','b'],dict(a=2,b=1))
t('swap revives nldel',"pub a = 5\npub b = 0\nb = nldel\nswap(a, b)\npurge\npub R = b",['a','b','R'],dict(a=0,b=5,R=5))
t('user function beats built-in',"in:noopt\nfunction max(a, b): {\n return 42\n}\npub R = max(1, 2)",['a','b','R'],dict(a=1,b=2,R=42))
t('builtins in loops',"pub S = 0\nfor (i:1,10,i++): {\n S = S + min(i, 5)\n}",['S'],dict(S=1+2+3+4+5+5+5+5+5+5))
err('E builtin arg count','pub R = max(1)','wrong number of arguments')
err('E builtin arg count 3','pub R = abs(1, 2)','wrong number of arguments')
err('E swap needs names','pub a = 1\nswap(a, 3)','two variable names')
err('E swap const','pub con a = 1\npub b = 2\nswap(a, b)','constant')
err('E swap undeclared','pub a = 1\nswap(a, zz)','not declared')
err('E send(, var) is not silently dropped','in:os\npub a = 5\nsend(, a)','only takes plain numbers')
err('E print needs in:os','pub a = 5\nprint(a)','in:os')
t('safe math ok',"pub a = safe_add(40, 2)\npub b = safe_mul(6, 7)\npub c = safe_sub(5, 8)",['a','b','c'],dict(a=42,b=42,c=-3))
t('check/inrange/pow2',"pub i = check(3, 10)\npub r = inrange(5, 1, 10)\npub r2 = inrange(11, 1, 10)\npub r3 = inrange(0 - 1, 0, 10)\npub p = pow2(10)\npub p2 = pow2(64)\npub p3 = pow2(0 - 1)",['i','r','r2','r3','p','p2','p3'],dict(i=3,r=1,r2=0,r3=0,p=1024,p2=0,p3=0))
t('wipe clears all 8 values',"pub s = 99\nsend(s, 1,2,3,4,5,6,7,8)\npub z = 5\nwipe(s)",['s','z'],dict(s=0,z=5))
t('ensure passes',"pub a = 1\nensure(a == 1)\npub b = 2",['a','b'],dict(a=1,b=2))
err('E wipe needs a name','wipe(3)','one variable name')
err('E wipe const','pub con k = 1\nwipe(k)','constant')
err('E exit needs in:os','exit(1)','in:os')
err('E unknown command','pub a = 1\nprnt(a)','not a known command')
err('E duplicate function','function f(): {\n return 1\n}\nfunction f(): {\n return 2\n}','already declared as a function')
bad=0
for name,src,names,exp in T:
    if names is None:
        got=run(src,[])
        ok = isinstance(got,str) and 'ENGINE ERR' in got and exp in got
        bad+=not ok
        print('OK  ' if ok else 'FAIL',name,'' if ok else got)
        continue
    got=run(src,names)
    if exp is None: print('INFO',name,got); continue
    ok = got==exp
    bad+=not ok
    print('OK  ' if ok else 'FAIL',name,'' if ok else (got,exp))
print('failures',bad)

# ---- print (in:os) : build a real Linux ELF and run it ----
def run_elf(src):
    d=tempfile.mkdtemp(); open(d+'/t.axis','w').write(src)
    a=subprocess.run([ENG,'-S',d+'/t.axis'],capture_output=True,text=True)
    if a.returncode: return 'ENGINE ERR '+a.stderr
    open(d+'/t.asm','w').write(a.stdout)
    r=subprocess.run([FG,'-i','TARGET=2',d+'/t.asm',d+'/t.elf'],capture_output=True,text=True,env=env)
    if r.returncode: return 'FASMG ERR '+r.stdout[-200:]
    os.chmod(d+'/t.elf',0o755)
    p=subprocess.run([d+'/t.elf'],capture_output=True,timeout=10)
    return p.stdout.decode()+p.stderr.decode()+'|rc=%d'%p.returncode
PT=[('safe_add overflow stops','in:os\npub a = safe_add(9223372036854775807, 1)\nprint(a)','aeloxis: integer overflow (safe_add / safe_sub / safe_mul)\n|rc=1'),
    ('ensure fails stops','in:os\nensure(1 == 2)\nprint(1)','aeloxis: assertion failed (ensure)\n|rc=1'),
    ('check out of range stops','in:os\npub i = check(10, 10)\nprint(i)','aeloxis: index out of range (check)\n|rc=1'),
    ('exit code','in:os\nprint(1)\nexit(7)\nprint(2)','1\n|rc=7'),
    ('random runs','in:os\npub r = random()\nprint(r - r)','0\n|rc=0'),
    ('print sum','in:os\npub id5 = 20\npub id6 = 10\npub id7 = id6 + id5\nprint(id7)','30\n|rc=0'),
    ('print mixed','in:os\npub x = 7\nprint("x =", x, "neg", 0 - 42)','x = 7 neg -42\n|rc=0'),
    ('print INT_MIN','in:os\nprint(0 - 9223372036854775807 - 1)','-9223372036854775808\n|rc=0'),
    ('print zero and loop','in:os\nfor (i:1,3,i++): {\n print(i, i * i)\n}\nprint(0)','1 1\n2 4\n3 9\n0\n|rc=0'),
    ('print builtins','in:os\nprint(abs(0 - 5), max(3, 9))','5 9\n|rc=0')]
for n,s_,e in PT:
    g=run_elf(s_); ok=(g==e); bad+=not ok
    print('OK  ' if ok else 'FAIL','ELF',n,'' if ok else (g,e))
print('failures',bad)

# ---- generated .asm must also assemble with the fasm2 launcher (it pre-includes fasm2.inc) ----
F2=os.path.dirname(FG)+'/fasm2'
for n,s_ in [('raw','pub a = 1\npub b = a + 2'),('os','in:os\npub a = 1\nprint(a)')]:
    d=tempfile.mkdtemp(); open(d+'/t.axis','w').write(s_)
    a=subprocess.run([ENG,'-S',d+'/t.axis'],capture_output=True,text=True); open(d+'/t.asm','w').write(a.stdout)
    for tg in ([0,1,2] if n=='os' else [0]):
        r=subprocess.run([F2,'-i','TARGET=%d'%tg,d+'/t.asm',d+'/t.o'],capture_output=True,text=True,env=env)
        ok=r.returncode==0; bad+=not ok
        print('OK  ' if ok else 'FAIL','fasm2 launcher',n,'TARGET',tg,'' if ok else r.stdout[-200:])
print('failures',bad)

# ---- Windows ABI: every `call [api]` must have 16-byte aligned rsp + 32 bytes shadow space (ExitProcess at program end crashed before) ----
_f=tempfile.mkdtemp()+'/w.axis'; open(_f,'w').write('in:os\npub a = 1\nprint(a)')
a=subprocess.run([ENG,'-S',_f],capture_output=True,text=True).stdout
i=a.index('_aeloxis_end:'); seg=a[i:i+200]
ok='and rsp, -16' in seg.split('call [ExitProcess]')[0] and 'sub rsp, 48' in seg.split('call [ExitProcess]')[0]; bad+=not ok
print('OK  ' if ok else 'FAIL','win64 ExitProcess call is aligned with shadow space')
print('failures',bad)

# ---- in:cpu / in:time / asm64x ----
CT=[('cpu cycles/cpuid/pause','in:linux\nin:cpu\nprint(cycles() > 0)\nprint(cpuid(0, 0) > 0)\npause()','1\n1\n|rc=0'),
    ('cpu bits','in:linux\nin:cpu\nprint(popcount(255), clz(1), clz(0), ctz(8), ctz(0))\nprint(bitget(5, 2), bitset(0, 4), bitclr(31, 0), bitflip(5, 1), mulhi(4294967296, 4294967296), ult(0 - 1, 1))','8 63 64 3 64\n1 16 30 7 1 0\n|rc=0'),
    ('cpu info/fence/spin','in:linux\nin:cpu\nmfence()\nlfence()\nsfence()\nspin(50)\nprefetch(sp())\nprint(cpuhas(1, 3, 25), rdtscp() > 0, ip() > 0)\nprint(strlen(cpuvendor()))','1 1 1\n12\n|rc=0'),
    ('time sleep+now_ms','in:linux\nin:time\npub t = now_ms()\nsleep(120)\npub d = now_ms() - t\nprint(d >= 100 and d < 600)','1\n|rc=0'),
    ('asm64x reads/writes variable','in:linux\nin:cpu\npub a = 41\nasm64x: {\n  mov rax, [$a]   # c\n  inc rax\n  mov [$a], rax\n  jmp @f\n  nop\n@@:\n}\nprint(a)','42\n|rc=0'),
    ('asm64x without os','in:cpu\npub a = 1\nasm64x: {\n  nop\n}\nasm64x: {\n  pause\n}','')]
for n,s_,e in CT:
    if n=='asm64x without os':
        d=tempfile.mkdtemp(); open(d+'/t.axis','w').write(s_)
        a=subprocess.run([ENG,'-S',d+'/t.axis'],capture_output=True,text=True)
        ok=a.returncode==0 and 'nop' in a.stdout and 'error' not in a.stdout; bad+=not ok
        print('OK  ' if ok else 'FAIL','asm64x raw (no OS)'); continue
    g=run_elf(s_); ok=(g==e); bad+=not ok
    print('OK  ' if ok else 'FAIL','ELF',n,'' if ok else (g,e))
def comp_err(n,s_,frag):
    global bad
    d=tempfile.mkdtemp(); open(d+'/t.axis','w').write(s_)
    a=subprocess.run([ENG,'-S',d+'/t.axis'],capture_output=True,text=True)
    ok=frag in a.stdout+a.stderr; bad+=not ok
    print('OK  ' if ok else 'FAIL',n,'' if ok else (a.stdout[-150:]))
comp_err('cycles needs in:cpu','pub a = cycles()','in:cpu')
comp_err('now_ms needs in:time','in:os\npub a = now_ms()','in:time')
comp_err('asm64x needs in:cpu','asm64x: {\n nop\n}','in:cpu')
comp_err('asm64x denies include','in:cpu\nasm64x: {\n include "x"\n}',"'include' is not allowed")
comp_err('asm64x denies =','in:cpu\nasm64x: {\n x = 1\n}',"'=' is not allowed")
comp_err('asm64x undeclared $var','in:cpu\nasm64x: {\n mov rax, [$zz]\n}',"'zz' is not declared")
comp_err('asm86x unsupported','in:cpu\nasm86x: {\n nop\n}','asm86x')
print('failures',bad)

# ---- label / goto ----
g,e=run_elf('in:os\npub n = 0\nlabel top:\nn++\nprint(n)\nIf n < 3: {\n  goto top\n}\ngoto done\nprint("skipped")\nlabel done:\nfunction f(a): {\n  scr i = 0\n  label again:\n  i++\n  If i < a: {\n    goto again\n  }\n  return i\n}\nprint(f(4))\nfor (k:1,3,k++): {\n  If k == 2: {\n    goto out\n  }\n  print("k", k)\n}\nlabel out:\nprint("out")'),'1\n2\n3\n4\nk 1\nout\n|rc=0'
ok=(g==e); bad+=not ok; print('OK  ' if ok else 'FAIL','ELF goto/label (loop-back, forward, in function, out of loop)','' if ok else (g,e))
g,e=run_elf('in:os\npub n = 0\nwhile n < 3: {\n  label s:\n  n++\n  If n == 1: {\n    goto s\n  }\n}\nprint(n)'),'3\n|rc=0'
ok=(g==e); bad+=not ok; print('OK  ' if ok else 'FAIL','ELF goto inside a loop','' if ok else (g,e))
comp_err('goto without label','goto nowhere','no label with this name')
comp_err('duplicate label','label a:\nlabel a:','defined twice')
comp_err('goto into loop refused','pub n = 0\ngoto inside\nwhile n < 2: {\n label inside:\n n++\n}','cannot jump into a for/while loop')
comp_err('goto across functions refused','function f(): {\n label q:\n}\ngoto q','no label with this name')
print('failures',bad)

# ---- memory: alloc / mark / release / peek / poke (arena, no GC) ----
MT=[('arena roundtrip','in:os\npub m = mark()\npub p = alloc(32)\npoke(p, 0, 65)\npoke(p, 1, 66)\npokeq(p, 2, 123456789)\nprint(peek(p, 0), peek(p, 1), peekq(p, 2))\nprint(memleft())\nrelease(m)\nprint(memleft())','65 66 123456789\n67108832\n67108864\n|rc=0'),
    ('release wipes and reuses','in:os\npub m = mark()\npub p = alloc(16)\npoke(p,3,99)\nrelease(m)\npub p2 = alloc(16)\nprint(p == p2, peek(p2,3))','1 0\n|rc=0'),
    ('write past block end stops','in:os\npub p = alloc(16)\npoke(p, 16, 1)\nprint(1)','aeloxis: index out of range (check)\n|rc=1'),
    ('alloc too big stops','in:os\npub p = alloc(67108865)\nprint(1)','aeloxis: out of memory (alloc: the arena is full - build with -i ARENA_MB=16 for more)\n|rc=1'),
    ('arena exhaustion stops','in:os\nalloc(40000000)\nalloc(20000000)\nalloc(20000000)\nprint(1)','aeloxis: out of memory (alloc: the arena is full - build with -i ARENA_MB=16 for more)\n|rc=1'),
    ('alloc(0) stops','in:os\npub p = alloc(0)\nprint(1)','aeloxis: index out of range (check)\n|rc=1'),
    ('wild pointer stops','in:os\nprint(peek(5, 0))','aeloxis: index out of range (check)\n|rc=1'),
    ('peekq past the used part stops','in:os\npub p = alloc(8)\npub q = peekq(p, 2)\nprint(1)','aeloxis: index out of range (check)\n|rc=1')]
for n,s_,e in MT:
    g=run_elf(s_); ok=(g==e); bad+=not ok
    print('OK  ' if ok else 'FAIL','ELF',n,'' if ok else (g,e))
print('failures',bad)

# ---- in: separators, minimal raw output ----
g=run_elf('in.os\nprint(7)'); ok=(g=='7\n|rc=0'); bad+=not ok; print('OK  ' if ok else 'FAIL','in.os (dot separator) works like in:os','' if ok else g)
def asm_of(s_):
    d=tempfile.mkdtemp(); open(d+'/t.axis','w').write(s_)
    return subprocess.run([ENG,'-S',d+'/t.axis'],capture_output=True,text=True).stdout
a=asm_of('pub a = 1\npub b = a + 2')
a=a[a.index('if ARCH <> 0\n  ir_rt_prelude'):]     # only the program part (the IR backends above it contain their own hlt)
ok=('_aeloxis_stack_floor: dq 0' not in a and '.so_os0' not in a and a.count('hlt')==1); bad+=not ok
print('OK  ' if ok else 'FAIL','raw program without functions has no stack-floor cell, no jump over handlers, one shared hlt')
a=asm_of('function f(a): {\n return a\n}\npub x = f(1)')
ok=('_aeloxis_stack_floor' in a); bad+=not ok
print('OK  ' if ok else 'FAIL','raw program with a function keeps the stack check')
print('failures',bad)

# ---- text values + escapes ----
XT=[('escapes in literals','in:os\nprint("a\\nb\\tc \\"q\\" \\\\ end")','a\nb\tc "q" \\ end\n|rc=0'),
    ('empty text','in:os\nprint("")\nprint("x", "")','\nx \n|rc=0'),
    ('strcat/strlen/substr','in:os\npub g = strcat("Hello, ", "Aeloxis")\nprint(g, strlen(g))\nprint(substr(g, 7, 3))\nprint(substr(g, 100 - 93, 99))','Hello, Aeloxis 14\nAel\nAeloxis\n|rc=0'),
    ('streq / strat','in:os\nprint(streq("ab", "ab"), streq("ab", "ac"), streq("ab", "a"), strat("A", 0))','1 0 0 65\n|rc=0'),
    ('itos / stoi','in:os\nprints(itos(0 - 123))\nprints("|")\nprint(stoi("987") + 1, stoi("-5"), stoi("12ab"))','-123|988 -5 12\n|rc=0'),
    ('strdup is writable','in:os\npub s = "Aeloxis"\npub d = strdup(s)\npoke(d, 0, 97)\nprint(d, s)','aeloxis Aeloxis\n|rc=0'),
    ('string var printed as text, number var as number','in:os\npub t = "hi"\npub n = 5\nprint(t, n)','hi 5\n|rc=0'),
    ('mixed variable prints number (safe)','in:os\npub k = 5\nk = "x"\nprint(k > 0)','1\n|rc=0'),
    ('strat past the end stops','in:os\npub c = strat("ab", 2)\nprint(1)','aeloxis: index out of range (check)\n|rc=1'),
    ('substr start past the end stops','in:os\npub c = substr("ab", 3, 1)\nprint(1)','aeloxis: index out of range (check)\n|rc=1')]
for n,s_,e in XT:
    g=run_elf(s_); ok=(g==e); bad+=not ok
    print('OK  ' if ok else 'FAIL','ELF',n,'' if ok else (g,e))
comp_err('prints needs in:os','prints("x")','in:os')
print('failures',bad)

# ---- ไลบรารีให้ภาษาอื่น (in:py / lua / c) + ชนิดไฟล์ efi dll obj sys rom img ----
def _asm(src):
    d=tempfile.mkdtemp(); open(d+'/t.axis','w').write(src)
    a=subprocess.run([ENG,'-S',d+'/t.axis'],capture_output=True,text=True)
    open(d+'/t.asm','w').write(a.stdout); return d,a
def _fasmg(d,t,out):
    return subprocess.run([FG,'-i','TARGET=%d'%t,d+'/t.asm',d+'/'+out],capture_output=True,text=True,env=env)
LIB='in:py\npub counter = 5\npub total = 0\nfunction add(a, b): {\n  return a + b\n}\nfunction fact(n): {\n  If n <= 1: {\n    return 1\n  }\n  return n * fact(n - 1)\n}\nfunction bump(by): {\n  counter = counter + by\n  return counter\n}\ntotal = add(counter, 10)\n'
d,a=_asm(LIB)
r=_fasmg(d,5,'t.o'); ok=r.returncode==0
if ok:
    ok=subprocess.run(['ld','-shared','-o',d+'/t.so',d+'/t.o'],capture_output=True).returncode==0
if ok:
    py="import ctypes\nl=ctypes.CDLL(%r)\nfor f in ('add','fact','bump','axis_main'): getattr(l,f).restype=ctypes.c_int64\nc=ctypes.c_int64.in_dll(l,'counter'); t=ctypes.c_int64.in_dll(l,'total')\nprint(l.add(20,22),l.fact(10),c.value,t.value)\nl.axis_main()\nprint(c.value,t.value)\nprint(l.bump(7),c.value)\nc.value=100\nprint(l.bump(1))\n"%(d+'/t.so')
    g=subprocess.run(['python3','-c',py],capture_output=True,text=True).stdout
    ok=(g=='42 3628800 0 0\n5 15\n12 12\n101\n')
bad+=not ok; print('OK  ' if ok else 'FAIL','in:py library: Python (ctypes) calls functions, reads/writes pub variables, axis_main runs top level')
d,a=_asm('in:linux\nin:py\nfunction hi(n): {\n  print(n * 2)\n  return n\n}\nprint(1)\n')
ok=_fasmg(d,5,'t.o').returncode==0 and subprocess.run(['ld','-shared','-o',d+'/t.so',d+'/t.o']).returncode==0
if ok:
    g=subprocess.run(['python3','-c',"import ctypes;l=ctypes.CDLL(%r);l.axis_main();print(l.hi(21))"%(d+'/t.so')],capture_output=True,text=True).stdout
    ok=(g=='1\n42\n21\n')
bad+=not ok; print('OK  ' if ok else 'FAIL','in:py + in:linux library can print')
d,a=_asm(LIB); r=_fasmg(d,4,'t.dll')
exp=subprocess.run(['objdump','-p',d+'/t.dll'],capture_output=True,text=True).stdout
ok=r.returncode==0 and all(('\t[%4d] %s'%(i,n)) in exp or n in exp for i,n in enumerate(['add','axis_main','bump','counter','fact','total']))
bad+=not ok; print('OK  ' if ok else 'FAIL','.dll exports functions + pub variables')
ok=_fasmg(d,6,'t.obj').returncode==0; bad+=not ok; print('OK  ' if ok else 'FAIL','.obj (COFF) for a library')
d,a=_asm('pub a = 6\npub b = a * 7\nfunction f(x): {\n  return x + 1\n}\nb = f(b)\n')
for t,nm,chk in ((3,'.efi',lambda x:b'PE\0\0' in x[:600]),(7,'.sys',lambda x:b'PE\0\0' in x[:600]),(8,'.rom',lambda x:len(x)==512 and sum(x)%256==0),(9,'.img',lambda x:len(x)%512==0)):
    r=_fasmg(d,t,'o'+nm); ok=r.returncode==0 and chk(open(d+'/o'+nm,'rb').read()); bad+=not ok
    print('OK  ' if ok else 'FAIL','OS-free program builds as',nm,'' if ok else r.stdout[-200:])
def _must_fail(name,src,t,frag):
    global bad
    d,a=_asm(src); r=_fasmg(d,t,'x'); ok=r.returncode!=0 and frag in (r.stdout+r.stderr); bad+=not ok
    print('OK  ' if ok else 'FAIL',name,'' if ok else (r.stdout+r.stderr)[-200:])
_must_fail('library cannot be a .exe',LIB,1,'library for other languages')
_must_fail('.dll without in:py is refused','pub a = 1\n',4,'needs something to export')
_must_fail('.efi refuses in:os','in:os\nprint(1)\n',3,'without an OS')
d,a=_asm('in:py\nfunction f(a,b,c,d,e): {\n return a\n}\n'); ok=a.returncode!=0 and 'at most 4 parameters' in (a.stdout+a.stderr); bad+=not ok
print('OK  ' if ok else 'FAIL','exported function with 5 parameters is refused')
print('failures',bad)

# ---- แพ็กเกจ (in:ชื่อ -> inc/ชื่อ.bin : ส่วนหัวอ่านได้ + โค้ดเข้ารหัส) ----
def _pk_src(s):
    d=tempfile.mkdtemp(); open(d+'/t.axis','w').write(s); return subprocess.run([ENG,'-S',d+'/t.axis'],capture_output=True,text=True)
r=_pk_src('in:nosuchmodule\npub a = 1\n'); ok=r.returncode!=0 and 'nosuchmodule' in r.stderr and 'inc/' in r.stderr; bad+=not ok
print('OK  ' if ok else 'FAIL','in:<unknown> says which package file is missing','' if ok else r.stderr)
r=_pk_src('in:Bad-Name\n'); ok=r.returncode!=0 and 'not a valid module name' in (r.stdout+r.stderr); bad+=not ok
print('OK  ' if ok else 'FAIL','in:<bad name> is refused (no path tricks)','' if ok else r.stderr)
ok=all(os.path.exists(R+'/inc/%s.bin'%n) for n in ('py','lua','c','lib','hdd','ssd','gpu','hw')); bad+=not ok
print('OK  ' if ok else 'FAIL','all packages are present in inc/')
sys.path.insert(0,R+'/test'); import axlcrypto
for n in ('py','lua','c','lib','hdd','ssd','gpu','hw'):
    raw=open(R+'/inc/%s.bin'%n,'rb').read(); r,e=axlcrypto.unpack_bin(raw)
    ok=r is not None and ('name: %s'%n).encode() in r[0] and ('name: %s'%n).encode() in r[1] and b'\n  ' not in r[0] and (b'\n  ' in r[1] or n=='x') and b'mov ' not in raw and b'cmd ' in r[0]
    bad+=not ok
    print('OK  ' if ok else 'FAIL','inc/%s.bin: MAC ok, public header readable, asm bodies encrypted (not visible in the file)'%n,e)
d,a=_asm('in:py\nfunction f(a,b,c,d,e): {\n return a\n}\n'); ok=a.returncode!=0 and 'at most 4 parameters' in (a.stdout+a.stderr); bad+=not ok
print('OK  ' if ok else 'FAIL','exported function with 5 parameters is refused')
print('failures',bad)

# ---- แพ็กเกจ (in:ชื่อ -> inc/ชื่อ.bin : ส่วนหัวอ่านได้ + โค้ดเข้ารหัส) ----
def _pk_src(s):
    d=tempfile.mkdtemp(); open(d+'/t.axis','w').write(s); return subprocess.run([ENG,'-S',d+'/t.axis'],capture_output=True,text=True)
r=_pk_src('in:nosuchmodule\npub a = 1\n'); ok=r.returncode!=0 and 'nosuchmodule' in r.stderr and 'inc/' in r.stderr; bad+=not ok
print('OK  ' if ok else 'FAIL','in:<unknown> says which package file is missing','' if ok else r.stderr)
r=_pk_src('in:Bad-Name\n'); ok=r.returncode!=0 and 'not a valid module name' in (r.stdout+r.stderr); bad+=not ok
print('OK  ' if ok else 'FAIL','in:<bad name> is refused (no path tricks)','' if ok else r.stderr)
ok=all(os.path.exists(R+'/inc/%s.bin'%n) for n in ('py','lua','c','lib','hdd','ssd','gpu','hw')); bad+=not ok
print('OK  ' if ok else 'FAIL','all packages are present in inc/')
d,a=_asm('in:py\npub cb = 0\nfunction sum_buf(p, n): {\n  scr s = 0\n  for (i:0,n - 1,i++): {\n    s = s + rd8(p + i)\n  }\n  return s\n}\nfunction fill(p, n, v): {\n  for (i:0,n - 1,i++): {\n    wr8(p + i, v + i)\n  }\n  return n\n}\nfunction call2(x): {\n  return callc2(cb, x, 1)\n}\nfunction slen(p): {\n  return cstrlen(p)\n}\nfunction put64(p, v): {\n  wr64(p, v)\n  return rd64(p) + rd32(p)\n}\n')
ok=_fasmg(d,5,'t.o').returncode==0 and subprocess.run(['ld','-shared','-o',d+'/t.so',d+'/t.o']).returncode==0
if ok:
    py=("import ctypes\nL=ctypes.CDLL(%r)\nfor f in ('sum_buf','fill','call2','slen','put64'): getattr(L,f).restype=ctypes.c_int64\n"
        "vp=lambda x:ctypes.cast(x,ctypes.c_void_p)\nbuf=(ctypes.c_ubyte*8)(1,2,3,4,5,6,7,8)\nprint(L.sum_buf(vp(buf),ctypes.c_int64(8)))\n"
        "L.fill(vp(buf),ctypes.c_int64(8),ctypes.c_int64(10)); print(list(buf))\n"
        "CB=ctypes.CFUNCTYPE(ctypes.c_int64,ctypes.c_int64,ctypes.c_int64); f=CB(lambda a,b:a*100+b)\n"
        "ctypes.c_int64.in_dll(L,'cb').value=ctypes.cast(f,ctypes.c_void_p).value\nprint(L.call2(ctypes.c_int64(7)))\n"
        "print(L.slen(ctypes.c_char_p(b'hello')))\nb8=(ctypes.c_ubyte*8)(); print(L.put64(vp(b8),ctypes.c_int64(0x100000005)))\n")%(d+'/t.so')
    g=subprocess.run(['python3','-c',py],capture_output=True,text=True).stdout
    ok=(g=='36\n[10, 11, 12, 13, 14, 15, 16, 17]\n701\n5\n4294967306\n')
bad+=not ok; print('OK  ' if ok else 'FAIL','in:py rd8/wr8/rd64/wr64/rd32/cstrlen/callc2: buffers and callbacks both ways','' if ok else g)
d,a=_asm('in:py\nin:cpu\nfunction t_xchg(p, v): {\n  return xchg(p, v)\n}\nfunction t_xadd(p, v): {\n  return xadd(p, v)\n}\nfunction t_cas(p, o, n): {\n  return cas(p, o, n)\n}\nfunction t_add(p, v): {\n  return atomic_add(p, v)\n}\n')
ok=_fasmg(d,5,'t.o').returncode==0 and subprocess.run(['ld','-shared','-o',d+'/t.so',d+'/t.o']).returncode==0
if ok:
    py=("import ctypes\nL=ctypes.CDLL(%r)\nfor f in ('t_xchg','t_xadd','t_cas','t_add'): getattr(L,f).restype=ctypes.c_int64\n"
        "v=ctypes.c_int64(5); p=ctypes.c_void_p(ctypes.addressof(v)); I=ctypes.c_int64\n"
        "print(L.t_xchg(p,I(9)),v.value); print(L.t_xadd(p,I(3)),v.value); print(L.t_cas(p,I(12),I(100)),v.value); print(L.t_cas(p,I(1),I(7)),v.value); L.t_add(p,I(1)); print(v.value)\n")%(d+'/t.so')
    g=subprocess.run(['python3','-c',py],capture_output=True,text=True).stdout
    ok=(g=='5 9\n9 12\n12 100\n100 100\n101\n')
bad+=not ok; print('OK  ' if ok else 'FAIL','in:cpu atomics xchg/xadd/cas/atomic_add on a raw address','' if ok else g)
g=run_elf('in:linux\nin:cpu\nprint(bswap32(0x11223344))\nprint(rotl32(0x80000001, 4))\nprint(rotr32(1, 1))\nprint(parity(7))\nprint(sext8(200))\nprint(sext16(40000))\nprint(sext32(4294967295))\nprint(zext8(-1))\nprint(zext16(-1))\nprint(zext32(-1))\n')
ok=(g=='1144201745\n24\n2147483648\n1\n-56\n-25536\n-1\n255\n65535\n4294967295\n|rc=0'); bad+=not ok; print('OK  ' if ok else 'FAIL','new in:cpu commands (bswap32 rotl32 rotr32 parity sext* zext*)','' if ok else g)
HW=open(R+'/test/hw_all.axis').read() if os.path.exists(R+'/test/hw_all.axis') else None
if HW:
    d,a=_asm(HW); r=_fasmg(d,0,'t.bin'); ok=a.returncode==0 and r.returncode==0; bad+=not ok
    print('OK  ' if ok else 'FAIL','every hdd / ssd / gpu / hw command assembles as a raw .bin','' if ok else (a.stderr+r.stdout)[-300:])
r=_pk_src('in:hw\nscr x = 0\nx = com_in()\n'); ok=r.returncode!=0 and 'in:cpu' in r.stderr; bad+=not ok
print('OK  ' if ok else 'FAIL','hardware commands need in:cpu','' if ok else r.stderr)
print('failures',bad)
