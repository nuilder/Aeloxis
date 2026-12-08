# in:exact : 128-bit scalar maths and big numbers checked against Python integers.
import subprocess,os,sys,tempfile,random,math
H=os.path.dirname(os.path.abspath(__file__));R=os.path.dirname(H)
env=dict(os.environ,INCLUDE=R+'/tc/include'); FG=R+'/tc/fasmg.x64'; ENG=R+'/aeloxisc'
d=tempfile.mkdtemp(); bad=0; random.seed(5)
def chk(name,ok,info=''):
    global bad; bad+=not ok; print('OK  ' if ok else 'FAIL',name,'' if ok else info)
def run(src,name):
    open(d+'/'+name+'.axis','w').write(src)
    a=subprocess.run([ENG,'-S',d+'/'+name+'.axis'],capture_output=True,text=True)
    if a.returncode: return None,(a.stdout+a.stderr)[-300:]
    open(d+'/'+name+'.asm','w').write(a.stdout)
    q=subprocess.run([FG,'-i','TARGET=2','-i','ARCH=0','-i','KIND=2',d+'/'+name+'.asm',d+'/'+name],capture_output=True,text=True,env=env)
    if q.returncode: return None,(q.stdout+q.stderr)[-600:]
    os.chmod(d+'/'+name,0o755)
    p=subprocess.run([d+'/'+name],capture_output=True,text=True,timeout=120)
    return p.stdout,p.stderr+('' if p.returncode==0 else ' rc=%d'%p.returncode)
M=2**64; S=lambda v: v-M if v>=2**63 else v
def u(): return random.choice([random.randrange(M),random.randrange(1000),random.randrange(2**32),M-1-random.randrange(5),2**63,2**63-1])
def lit(v): return str(v) if v<2**63 else '0x%X'%v
L=['in:os','in:exact','pub a = 0','pub b = 0','pub c = 0']; exp=[]
def T(expr,val): L.append('print(%s)'%expr); exp.append(str(S(val%M)))
for _ in range(120):
    a,b,c=u(),u(),u()
    L+=['a = %s'%lit(a),'b = %s'%lit(b),'c = %s'%lit(c)]
    T('mulhi_u(a, b)',a*b>>64)
    sa,sb=S(a),S(b); T('mulhi_s(a, b)',(sa*sb)>>64)
    q=(a*b)//c if c else None
    T('muldiv(a, b, c)',q if c and q<M else -1)
    r=(a*b+c//2)//c if c else None
    T('muldiv_r(a, b, c)',r if c and r<M else -1)
    sc=S(c); ok=sc!=0
    if ok:
        pr=abs(sa*sb); qq=pr//abs(sc); neg=(sa*sb<0)!=(sc<0)
        val=-qq if neg else qq; ok=-2**63<=val<2**63
    T('smuldiv(a, b, c)',val if ok else -2**63)
    T('mulmod(a, b, c)',(a*b)%c if c else -1)
    T('powmod(a, b, c)',pow(a,b,c) if c else -1)
    T('gcd(a, b)',math.gcd(a,b))
    T('isqrt(a)',math.isqrt(a)); T('ilog2(a)',a.bit_length()-1)
    m=random.randrange(2,2**63); x=random.randrange(1,m)
    L+=['a = %d'%x,'b = %d'%m]
    try: iv=pow(x,-1,m)
    except ValueError: iv=-1
    T('modinv(a, b)',iv)
out,err=run('\n'.join(L)+'\n','scalar')
got=out.split('\n')[:-1] if out is not None else []
chk('scalar commands: %d results equal Python'%len(exp),got==exp,(err,[(i,g,e) for i,(g,e) in enumerate(zip(got,exp)) if g!=e][:4]))
# ---- big numbers
def bigrand():
    bits=random.choice([1,10,63,64,65,128,200,500,1000,2000]); v=random.getrandbits(bits)
    return random.choice([v,v,(1<<random.choice([64,128,192,256]))-random.choice([0,1]),0])
CAP=80
L=['in:os','in:exact','pub x = 0','pub y = 0','pub z = 0','pub w = 0','pub s = 0','pub r = 0','x = alloc(%d)'%(16+8*CAP),'y = alloc(%d)'%(16+8*CAP),'z = alloc(%d)'%(16+8*CAP),'w = alloc(%d)'%(16+8*CAP),'s = alloc(%d)'%(20*CAP+64)]
L+=['r = big_init(x, %d)'%CAP,'r = big_init(y, %d)'%CAP,'r = big_init(z, %d)'%CAP,'r = big_init(w, %d)'%CAP]
exp=[]
def P(var): L.append('r = big_str(%s, s)'%var); L.append('prints(s)'); L.append('prints("\\n")')
for _ in range(150):
    a,b=bigrand(),bigrand()
    L+=['r = big_fromstr(x, "%d")'%a,'r = big_fromstr(y, "%d")'%b]
    P('x'); exp.append(str(a))
    L.append('print(big_cmp(x, y), big_bits(x), big_tou(x) - %d)'%(a%M)); exp.append('%d %d 0'%((a>b)-(a<b),a.bit_length()))
    L.append('r = big_add(z, x, y)'); P('z'); exp.append(str(a+b))
    L.append('r = big_sub(z, x, y)'); L.append('print(r)')
    if a>=b: exp.append('0'); P('z'); exp.append(str(a-b))
    else: exp.append('-2')
    if a.bit_length()+b.bit_length()<=64*CAP-64:
        L.append('r = big_mul(z, x, y)'); P('z'); exp.append(str(a*b))
        if b:
            L.append('r = big_divmod(z, w, x, y)'); L.append('print(r)'); exp.append('0'); P('z'); exp.append(str(a//b)); P('w'); exp.append(str(a%b))
    else: pass
    v=random.choice([1,2,3,10,255,2**32,2**63,M-1,random.randrange(1,M)])
    L+=['r = big_muls(z, x, %s)'%lit(v)]; L.append('print(r)'); exp.append('0' if a.bit_length()+64<=64*CAP else '-1')
    if a.bit_length()+64<=64*CAP: P('z'); exp.append(str(a*v))
    L+=['r = big_copy(z, x)','r = big_divs(z, z, %s)'%lit(v),'print(r)']; exp.append(str(S(a%v))); P('z'); exp.append(str(a//v))
    n=random.choice([0,1,5,63,64,65,100,127,128,200])
    if a.bit_length()+n+64<=64*CAP:
        L+=['r = big_shl(z, x, %d)'%n]; P('z'); exp.append(str(a<<n))
    L+=['r = big_shr(z, x, %d)'%n]; P('z'); exp.append(str(a>>n))
    L+=['r = big_shr(x, x, %d)'%n]; P('x'); exp.append(str(a>>n))
out,err=run('\n'.join(L)+'\n','big')
got=out.split('\n')[:-1] if out is not None else []
bd=[(i,g,e) for i,(g,e) in enumerate(zip(got,exp)) if g!=e]
chk('big numbers: %d results equal Python (add sub mul divmod muls divs shl shr cmp str fromstr)'%len(exp),len(got)==len(exp) and not bd,(err,len(got),len(exp),[(i,g[:50],e[:50]) for i,g,e in bd[:3]]))
# a factorial and a power with the language itself
L=['in:os','in:exact','pub x = 0','pub s = 0','pub r = 0','pub i = 2','x = alloc(%d)'%(16+8*400),'s = alloc(9000)','r = big_init(x, 400)','r = big_set(x, 1)','while i <= 1000: {','  r = big_muls(x, x, i)','  i = i + 1','}','r = big_str(x, s)','prints(s)','prints("\\n")',
   'r = big_set(x, 1)','r = big_shl(x, x, 4000)','r = big_str(x, s)','prints(s)','prints("\\n")']
out,err=run('\n'.join(L)+'\n','fact')
chk('1000! and 2^4000',out is not None and out.split('\n')[:2]==[str(math.factorial(1000)),str(2**4000)],err)
# overflow / error paths never crash
L=['in:os','in:exact','pub x = 0','pub y = 0','pub z = 0','pub r = 0','x = alloc(48)','y = alloc(48)','z = alloc(48)','r = big_init(x, 2)','r = big_init(y, 2)','r = big_init(z, 1)','r = big_fromstr(x, "340282366920938463463374607431768211455")','r = big_fromstr(y, "340282366920938463463374607431768211455")',
   'print(big_add(z, x, y))','print(big_mul(z, x, y))','print(big_mul(x, x, y))','print(big_shl(z, x, 100))','print(big_divmod(z, y, x, x))','print(big_divs(z, x, 0))','r = big_set(y, 0)','print(big_divmod(z, x, x, y))','print(big_fromstr(z, "99999999999999999999999999"))']
out,err=run('\n'.join(L)+'\n','errs')
chk('error codes (no crash)',out is not None and len(out.split())==8,(out,err))
print('failures',bad); sys.exit(1 if bad else 0)
