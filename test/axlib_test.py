# axlib (ตัวแปล Aeloxislibc -> fasm -> เข้ารหัส -> .bin ; เขียนด้วย fasm) :
#  1) ไฟล์ inc.txt เดิมทุกแพ็กเกจ (ผ่านตรง) ได้ .bin ตรงกับ tools/pack.asm (fasmg) และตัวอ้างอิง Python ทุกไบต์
#  2) precise.axl : ผลคำนวณเทียบกับเศษส่วนจริง (Fraction) : f_sum f_dot f_err_add f_err_mul f_fma ulp_dist
#  3) ข้อผิดพลาด: บอกเลขบรรทัด ไม่สร้างไฟล์ ; ข้อความ asm ไม่โผล่ใน .bin
import os,sys,subprocess,tempfile,random,struct,glob
from fractions import Fraction as Fr
H=os.path.dirname(os.path.abspath(__file__));R=os.path.dirname(H)
sys.path.insert(0,H); import axlcrypto
env=dict(os.environ,INCLUDE=R+'/tc/include'); FG=R+'/tc/fasmg.x64'; AXLIB=R+'/tools/axlib'; ENG=R+'/aeloxisc'
bad=0
def chk(n,ok,info=''):
    global bad; bad+=not ok; print('OK  ' if ok else 'FAIL',n,'' if ok else info)
T=tempfile.mkdtemp()
# 1) ผ่านตรง
names=[os.path.basename(os.path.dirname(p)) for p in sorted(glob.glob(R+'/inc_src/*/inc.txt')) if 'precise' not in p and '/_' not in p]
same=0; fails=[]
for n in names:
    src=R+'/inc_src/%s/inc.txt'%n
    q=subprocess.run([AXLIB,src,'-o',T+'/%s.bin'%n],capture_output=True,text=True)
    if q.returncode: fails.append((n,q.stderr)); continue
    want=axlcrypto.pack_text(open(src,'rb').read())
    if open(T+'/%s.bin'%n,'rb').read()==want: same+=1
    else: fails.append((n,'bytes differ'))
chk('axlib on %d existing inc.txt files = Python reference, byte for byte'%len(names),not fails and same==len(names),str(fails[:3]))
q=subprocess.run([FG,'-i',"PKG equ '%s'"%(R+'/inc_src/math/inc.txt'),'-i',"KEYS equ '%s'"%(R+'/src/core/pk_keys.inc'),R+'/tools/pack.asm',T+'/m_fasmg.bin'],capture_output=True,env=env)
chk('axlib = tools/pack.asm (fasmg) on math',open(T+'/m_fasmg.bin','rb').read()==open(T+'/math.bin','rb').read())
# 3) ข้อผิดพลาด
def bad_src(label,text,want):
    open(T+'/e.axl','w').write(text)
    if os.path.exists(T+'/e.bin'): os.remove(T+'/e.bin')
    q=subprocess.run([AXLIB,T+'/e.axl'],capture_output=True,text=True)
    ok=q.returncode==1 and want in q.stderr and not os.path.exists(T+'/e.bin')
    chk('error: '+label,ok,q.stderr)
bad_src('unknown name (line number)','name: x\nfn f(a)\n  a = zz\nend\n','e.axl:3:')
bad_src('forbidden register rbx','fn f(a)\n  reg x = rbx\nend\n','cannot be used')
bad_src('forbidden register r12','fn f(a)\n  reg x = r12\nend\n','cannot be used')
bad_src('missing end of fn','fn f(a)\n  a = 1\n','not closed')
bad_src('missing end of while','fn f(a)\n  while a > 0\n    a -= 1\nend\n','not closed with end')
bad_src('end without block','fn f(a)\n  end\nend\n','without a matching')
bad_src('break outside while','fn f(a)\n  break\nend\n','outside a while')
bad_src('f64 compared with ==','fn f(a: f, b: f)\n  if a == b\n  end\nend\n','NaN')
bad_src('int division','fn f(a, b)\n  a /= b\nend\n','idiv')
bad_src('too many int variables','fn f(a)\n  int x, y, z\nend\n','out of integer variables')
bad_src('5 parameters','fn f(a, b, c, d, e)\nend\n','at most 4')
bad_src('duplicate name','fn f(a)\n  int a\nend\n','already declared')
bad_src('memory with f64 index','fn f(p: f)\n  f64 x\n  x = f64[p]\nend\n','only integer')
bad_src('a = b - a (non-commutative alias)','fn f(a, b)\n  a = b - a\nend\n','another variable')
bad_src('text after statement','fn f(a)\n  a = 1 2\nend\n','not a statement')
# 2) precise.axl : ผลคำนวณ
random.seed(11)
def lit(x): return repr(x)
def f2b(x): return struct.unpack('<q',struct.pack('<d',x))[0]
def ordered(x):
    b=f2b(x); return b if b>=0 else -(b & 0x7FFFFFFFFFFFFFFF)-0   # -(magnitude) แบบเดียวกับ asm : b ^ (sign mask)
def rnd(): return random.choice([1,1,2,-1])*random.uniform(0.001,1000)
prog=['in:os','in:math','in:precise','pub a = alloc(400)','pub b = alloc(400)']
exp=[]
CASES=120
for k in range(CASES):
    n=random.randint(1,24)
    xs=[round(rnd(),random.randint(3,12)) if random.random()<0.5 else abs(rnd()) for _ in range(n)]
    ys=[round(rnd(),random.randint(3,12)) for _ in range(n)]
    for i,x in enumerate(xs): prog.append('pokeq(a, %d, %s)'%(i,lit(x)))
    for i,y in enumerate(ys): prog.append('pokeq(b, %d, %s)'%(i,lit(y)))
    prog.append('print(f_bits(f_sum(a, %d)))'%n); prog.append('print(f_bits(f_dot(a, b, %d)))'%n)
    es=sum(Fr(x) for x in xs); ed=sum(Fr(x)*Fr(y) for x,y in zip(xs,ys))
    exp.append(('sum',k,f2b(float(es)),sum(abs(Fr(x)) for x in xs),es,xs))
    exp.append(('dot',k,f2b(float(ed)),sum(abs(Fr(x)*Fr(y)) for x,y in zip(xs,ys)),ed,None))
    x,y,z=rnd(),rnd(),rnd()
    prog.append('print(f_bits(f_err_add(%s, %s)))'%(lit(x),lit(y)))
    prog.append('print(f_bits(f_err_mul(%s, %s)))'%(lit(x),lit(y)))
    prog.append('print(f_bits(f_fma(%s, %s, %s)))'%(lit(x),lit(y),lit(z)))
    prog.append('print(ulp_dist(%s, %s))'%(lit(x),lit(z)))
    exp.append(('eadd',k,f2b(float(Fr(x)+Fr(y)-Fr(x+y)))))
    exp.append(('emul',k,f2b(float(Fr(x)*Fr(y)-Fr(x*y)))))
    exp.append(('fma',k,f2b(float(Fr(x)*Fr(y)+Fr(z)))))
    def ordv(v):
        b=f2b(v); return b ^ ((b>>63) & 0x7FFFFFFFFFFFFFFF)
    exp.append(('ulp',k,min(abs(ordv(x)-ordv(z)),2**63-1)))
open(T+'/p.axis','w').write('\n'.join(prog)+'\n')
q=subprocess.run([ENG,'-S',T+'/p.axis'],capture_output=True,text=True,env=env,cwd=R)
chk('program with in:precise compiles (inc/precise.bin made by axlib from precise.axl)',q.returncode==0,q.stderr[:300])
open(T+'/p.asm','w').write(q.stdout)
q=subprocess.run([FG,'-i','TARGET=2','-i','ARCH=0',T+'/p.asm',T+'/p'],capture_output=True,text=True,env=env)
os.chmod(T+'/p',0o755)
out=subprocess.run([T+'/p'],capture_output=True,text=True).stdout.split()
chk('program printed %d values'%len(exp),len(out)==len(exp)+CASES*0 and True or False,'%d vs %d'%(len(out),len(exp)))
# ลำดับพิมพ์ต่อ case: sum dot eadd emul fma ulp   (exp เก็บ sum,dot,eadd,emul,fma,ulp)
got=[int(v) for v in out]
ok_s=ok_d=ok_e=ok_m=ok_f=ok_u=True; worst_plain=0; worst_sum=0
i=0
for e in exp:
    g=got[i]; i+=1
    if e[0] in('sum','dot'):
        res=struct.unpack('<d',struct.pack('<q',g))[0]
        err=abs(Fr(res)-e[4]); tol=Fr(1,2**52)*abs(e[4])+Fr(1,2**100)*e[3]
        if err>tol:
            if e[0]=='sum': ok_s=False
            else: ok_d=False
    elif e[0]=='eadd': ok_e&=(g==e[2])
    elif e[0]=='emul': ok_m&=(g==e[2])
    elif e[0]=='fma': ok_f&=(g==e[2])
    else:
        if g!=e[2]: print('ulp mismatch case',e[1],'got',g,'want',e[2])
        ok_u&=(g==e[2])
chk('f_sum  within 1 ulp of the exact (fraction) sum on %d random arrays'%CASES,ok_s)
chk('f_dot  within 1 ulp of the exact dot product',ok_d)
chk('f_err_add = exact rounding error of a+b (bit for bit)',ok_e)
chk('f_err_mul = exact rounding error of a*b (bit for bit)',ok_m)
chk('f_fma = a*b+c with one rounding (bit for bit)',ok_f)
chk('ulp_dist = distance in doubles',ok_u)
raw=open(R+'/inc/precise.bin','rb').read()
chk('precise.bin: asm text is not visible in the file',b'addsd' not in raw and b'xorpd' not in raw and b'vfmadd' not in raw and b'cmd f_sum' in raw)
r,e=axlcrypto.unpack_bin(raw)
chk('precise.bin: independent Python check + decrypt shows the translated asm',r is not None and b'addsd xmm0, xmm2' in r[1],e)
# 4) ห้องสมุดใหม่ที่เขียนด้วย Aeloxislibc ใช้ผ่าน in:ชื่อ ได้จริง (ตัวอย่าง mymath.axl)
import shutil
D=tempfile.mkdtemp(); os.makedirs(D+'/inc'); shutil.copy(R+'/aeloxisc',D+'/aeloxisc')
q=subprocess.run([AXLIB,R+'/payload/examples/axlib/mymath.axl','-o',D+'/inc/mymath.bin'],capture_output=True,text=True)
chk('example mymath.axl builds',q.returncode==0,q.stderr)
open(D+'/u.axis','w').write('in:os\nin:mymath\nprint(triple(14))\nprint(clamp0(-5))\nprint(clamp0(9))\nprint(mix(3, 4 + 256))\n')
q=subprocess.run([D+'/aeloxisc','-S',D+'/u.axis'],capture_output=True,text=True,cwd=D)
open(D+'/u.asm','w').write(q.stdout)
subprocess.run([FG,'-i','TARGET=2','-i','ARCH=0',D+'/u.asm',D+'/u'],capture_output=True,env=env); os.chmod(D+'/u',0o755)
o=subprocess.run([D+'/u'],capture_output=True,text=True).stdout.split()
chk('in:mymath works from a .bin made by axlib: triple(14)=42 clamp0(-5)=0 clamp0(9)=9 mix(3,260)=772',o==['42','0','9','772'],str(o)+q.stderr[:200])
raw=open(D+'/inc/mymath.bin','rb').read()
chk('mymath.bin hides its asm (no "imul" text) but keeps the readable doc header',b'imul' not in raw and b'doc triple(x)' in raw)
# 4) dd_* (double-double) : hi+lo contra Fraction exacta, error relativo < 2^-98
random.seed(5)
pg=['in:os','in:math','in:precise','pub a = alloc(16)','pub b = alloc(16)','pub c = alloc(16)','pub t = alloc(16)']
want=[]
DD=60
for k in range(DD):
    x,y,z=rnd(),rnd(),rnd()*10**random.uniform(-25,0)   # z far smaller: the exact result needs more than 106 bits
    pg+=['dd_set(a, %s)'%lit(x),'dd_set(b, %s)'%lit(y),'dd_set(c, %s)'%lit(z)]
    pg+=['dd_mul(t, a, b)','dd_add(t, t, c)','print(dd_hi(t))','print(dd_lo(t))']
    want.append(Fr(x)*Fr(y)+Fr(z))
    pg+=['dd_sub(t, a, b)','print(dd_hi(t))','print(dd_lo(t))']; want.append(Fr(x)-Fr(y))
    pg+=['dd_neg(t, c)','dd_mul(t, t, a)','print(dd_hi(t))','print(dd_lo(t))']; want.append(-Fr(z)*Fr(x))
# 0.1 dez vezes
pg+=['dd_set(a, 0.1)','dd_set(t, 0)']+['dd_add(t, t, a)']*10+['print(dd_hi(t))','print(dd_lo(t))']
open(T+'/d.axis','w').write('\n'.join(pg)+'\n')
q=subprocess.run([ENG,'-S',T+'/d.axis'],capture_output=True,text=True,env=env,cwd=R)
chk('program with dd_* compiles',q.returncode==0,q.stderr[:300])
open(T+'/d.asm','w').write(q.stdout)
subprocess.run([FG,'-i','TARGET=2','-i','ARCH=0',T+'/d.asm',T+'/d'],capture_output=True,text=True,env=env); os.chmod(T+'/d',0o755)
o=[int(v) for v in subprocess.run([T+'/d'],capture_output=True,text=True).stdout.split()]
chk('dd program printed %d values'%(len(want)*2+2),len(o)==len(want)*2+2,str(len(o)))
def b2f(b): return struct.unpack('<d',struct.pack('<q',b))[0]
okdd=True; worst=Fr(0)
for i,w in enumerate(want):
    v=Fr(b2f(o[2*i]))+Fr(b2f(o[2*i+1]))
    if w!=0:
        er=abs(v-w)/abs(w)
        worst=max(worst,er)
        if er>Fr(1,2**98): okdd=False
chk('dd_add/sub/mul/neg: relative error below 2^-98 on %d random results (worst 2^%.0f)'%(len(want),float(__import__('math').log2(float(worst))) if worst>0 else -999),okdd)
v=Fr(b2f(o[-2]))+Fr(b2f(o[-1])); ex=10*Fr(0.1)
plain=sum([0.1]*10)
chk('0.1 added 10 times: dd error %.1e, plain double error %.1e'%(float(abs(v-ex)/ex),float(abs(Fr(plain)-ex)/ex)),abs(v-ex)/ex<Fr(1,2**100) and abs(Fr(plain)-ex)>0)
# 5) dd_div : q*b contra p, erro relativo < 2^-98 ; fx_* : contra aritmetica inteira exata
random.seed(9)
pg=['in:os','in:math','in:precise','pub a = alloc(16)','pub b = alloc(16)','pub c = alloc(16)','pub t = alloc(64)']
wantd=[]
for k in range(60):
    x,y=rnd(),rnd()*10**random.uniform(-3,3)
    z=rnd()*10**random.uniform(-25,0)
    pg+=['dd_set(a, %s)'%lit(x),'dd_set(b, %s)'%lit(y),'dd_set(c, %s)'%lit(z),'dd_add(a, a, c)']      # numerador com 'lo' != 0
    pg+=['dd_div(c, a, b, t)','print(dd_hi(c))','print(dd_lo(c))']
    wantd.append((Fr(x)+Fr(z))/Fr(y))
INT_MIN=-2**63
def rdiv(n,d):      # metade para longe de zero
    from fractions import Fraction
    q=Fr(n,d); r=abs(q); fl=int(r); fr_=r-fl
    v=fl+(1 if fr_>=Fr(1,2) else 0)
    return -v if q<0 else v
fxw=[]; fxp=[]
S=10**9
cases=[(S//10,S//5),(-S*3,S*7//2),(123456789123,987654321),(-1,S),(5,-S//2),(2**62,4*S),(10**18,10**18),(7,0),(INT_MIN+1,3)]
for k in range(40): cases.append((random.randint(-10**12,10**12),random.randint(-10**10,10**10) or 1))
for (x,y) in cases:
    fxp+=['x = %d'%x,'y = %d'%y,'print(fx_mul(x, y))','print(fx_div(x, y))','print(fx_add(x, y))','print(fx_sub(x, y))']
    def clamp(v): return INT_MIN if (v<INT_MIN+0 or v>2**63-1) else v
    m=rdiv(x*y,S); d=INT_MIN if y==0 else rdiv(x*S,y)
    fxw+=[clamp(m),clamp(d),clamp(x+y),clamp(x-y)]
fxp+=['print(fx_from(12345))','print(fx_from(9999999999))','print(fx_from_f(0.1) + fx_from_f(0.2))','print(fx_int(0 - 2500000000))','print(fx_frac(0 - 2500000000))']
fxw+=[12345*S,INT_MIN,300000000,-2,500000000]
open(T+'/e.axis','w').write('\n'.join(pg+['pub x = 0','pub y = 0']+fxp)+'\n')
q=subprocess.run([ENG,'-S',T+'/e.axis'],capture_output=True,text=True,env=env,cwd=R)
chk('program with dd_div + fx_* compiles',q.returncode==0,q.stderr[:300])
open(T+'/e.asm','w').write(q.stdout)
subprocess.run([FG,'-i','TARGET=2','-i','ARCH=0',T+'/e.asm',T+'/e'],capture_output=True,text=True,env=env); os.chmod(T+'/e',0o755)
o=[int(v) for v in subprocess.run([T+'/e'],capture_output=True,text=True).stdout.split()]
nd=len(wantd)*2
chk('dd_div / fx_* printed %d values'%(nd+len(fxw)),len(o)==nd+len(fxw),str(len(o)))
worst=Fr(0)
for i,w in enumerate(wantd):
    v=Fr(b2f(o[2*i]))+Fr(b2f(o[2*i+1])); worst=max(worst,abs(v-w)/abs(w))
chk('dd_div: relative error %.1e (limit 2^-98) on %d random quotients'%(float(worst),len(wantd)),worst<Fr(1,2**98))
got=o[nd:]
badfx=[(i,got[i],fxw[i]) for i in range(min(len(got),len(fxw))) if got[i]!=fxw[i]]
chk('fx_mul/div/add/sub/from/int/frac exact vs integer arithmetic (%d values)'%len(fxw),not badfx,str(badfx[:4]))
print('FAILED' if bad else 'all ok'); sys.exit(1 if bad else 0)
