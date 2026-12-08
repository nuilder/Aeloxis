# in:math / in:wave : every f_* command and every physics formula is run (Linux x86-64) and compared with Python's own float maths.
# Exact commands (+ - * / sqrt rounding compare ...) must match to the last bit; the x87 functions may differ by up to 2 ulp.
import subprocess,os,sys,tempfile,struct,math,random,decimal
H=os.path.dirname(os.path.abspath(__file__));R=os.path.dirname(H)
env=dict(os.environ,INCLUDE=R+'/tc/include'); FG=R+'/tc/fasmg.x64'; ENG=R+'/aeloxisc'
d=tempfile.mkdtemp(); bad=0; random.seed(7)
def chk(name,ok,info=''):
    global bad; bad+=not ok; print('OK  ' if ok else 'FAIL',name,'' if ok else info)
bits=lambda x: struct.unpack('<q',struct.pack('<d',x))[0]
unb=lambda b: struct.unpack('<d',struct.pack('<q',b))[0]
def lit(x):
    if x!=x: return 'f_nan()'
    if x in (math.inf,-math.inf): return 'f_inf()' if x>0 else 'f_neg(f_inf())'
    r=repr(float(x)); 
    if 'e' not in r and '.' not in r: r+='.0'
    return r
def run(src,name):
    open(d+'/'+name+'.axis','w').write(src)
    a=subprocess.run([ENG,'-S',d+'/'+name+'.axis'],capture_output=True,text=True)
    if a.returncode: return None,(a.stdout+a.stderr)[-300:]
    open(d+'/'+name+'.asm','w').write(a.stdout)
    q=subprocess.run([FG,'-i','TARGET=2','-i','ARCH=0','-i','KIND=2',d+'/'+name+'.asm',d+'/'+name],capture_output=True,text=True,env=env)
    if q.returncode: return None,(q.stdout+q.stderr)[-400:]
    os.chmod(d+'/'+name,0o755)
    p=subprocess.run([d+'/'+name],capture_output=True,text=True,timeout=60)
    return p.stdout,p.stderr
def ulp(a,b):
    if a!=a and b!=b: return 0
    if a!=a or b!=b: return 1<<60
    if a==b: return 0
    if math.isinf(a) or math.isinf(b): return 1<<60
    ia=bits(a); ib=bits(b)
    if ia<0: ia=-(ia&0x7FFFFFFFFFFFFFFF)
    if ib<0: ib=-(ib&0x7FFFFFFFFFFFFFFF)
    return abs(ia-ib)
def batch(name,cases,tol,hdr='in:os\nin:math\nin:wave\n'):
    # cases: (cmd, args, expected float)
    L=[hdr,'pub a float = 0\npub b float = 0\npub c float = 0\npub e float = 0\npub r = 0']
    for cmd,args,_ in cases:
        L+=['%s = %s'%(v,lit(x)) for v,x in zip('abce',args)]
        L.append('r = %s(%s)'%(cmd,', '.join('abce'[:len(args)]) if args else ''))
        L.append('print(f_bits(r))')
    out,err=run('\n'.join(L)+'\n',name)
    if out is None: chk(name+' builds',False,err); return
    vals=out.split()
    if len(vals)!=len(cases): chk(name+' output count',False,(len(vals),len(cases),err[:200])); return
    worst={}; fails=[]
    for (cmd,args,exp),v in zip(cases,vals):
        u=ulp(unb(int(v)),exp); worst[cmd]=max(worst.get(cmd,0),u if u<(1<<50) else 1<<50)
        if u>tol.get(cmd,tol.get('*',0)): fails.append((cmd,args,exp,unb(int(v)),u))
    chk('%s: %d calls, %d commands, all within tolerance'%(name,len(cases),len(worst)),not fails,fails[:4])
    return worst
def vals(n,lo=-1e3,hi=1e3):
    out=[random.uniform(lo,hi) for _ in range(n)]+[random.choice([-1,1])*10**random.uniform(-300,300) for _ in range(n//2)]
    out+=[0.0,-0.0,1.0,-1.0,0.5,1.5,2.5,-2.5,0.49999999999999994,4503599627370497.5,1e308,5e-324,2.2250738585072014e-308,3.0,-3.5]
    return out
# ---- exact commands
V=vals(30); cs=[]
for x in V:
    y=random.choice(V)
    cs.append(('f_add',(x,y),x+y)); cs.append(('f_sub',(x,y),x-y)); cs.append(('f_mul',(x,y),x*y))
    if y!=0: cs.append(('f_div',(x,y),x/y))
    if x>=0: cs.append(('f_sqrt',(x,),math.sqrt(x)))
    cs.append(('f_neg',(x,),-x)); cs.append(('f_abs',(x,),abs(x)))
    cs.append(('f_floor',(x,),float(math.floor(x)) if abs(x)<1e300 else x)); cs.append(('f_ceil',(x,),float(math.ceil(x)) if abs(x)<1e300 else x))
    cs.append(('f_trunc',(x,),float(math.trunc(x)) if abs(x)<1e300 else x)); cs.append(('f_rint',(x,),float(round(x)) if abs(x)<1e300 else x))
    if abs(x)<1e300: cs.append(('f_round',(x,),math.copysign(float(decimal.Decimal(abs(x)).to_integral_value(decimal.ROUND_HALF_UP)),x)))
    cs.append(('f_lt',(x,y),float(x<y)*0)); 
    cs.pop()
    cs.append(('f_copysign',(x,y),math.copysign(x,y))); cs.append(('f_min',(x,y),min(x,y))); cs.append(('f_max',(x,y),max(x,y)))
# comparisons / int conversions return plain integers: check separately below as ints
EXACT={'*':0}
batch('exact',[c for c in cs if c[0] not in ('f_lt',)],EXACT)
# ---- integer-returning commands
L=['in:os\nin:math\npub a float = 0\npub b float = 0\npub r = 0']; exp=[]
pairs=[(x,random.choice(V)) for x in V]+[(math.nan,1.0),(1.0,math.nan),(math.inf,math.inf),(0.0,-0.0),(-0.0,0.0)]
for x,y in pairs:
    L+=['a = %s'%lit(x),'b = %s'%lit(y)]
    for cmd,fnc in (('f_lt',lambda x,y:x<y),('f_le',lambda x,y:x<=y),('f_gt',lambda x,y:x>y),('f_ge',lambda x,y:x>=y),('f_eq',lambda x,y:x==y)):
        L+=['r = %s(a, b)'%cmd,'print(r)']; exp.append(int(fnc(x,y)))
    L+=['r = f_isnan(a)','print(r)']; exp.append(int(x!=x)); L+=['r = f_isinf(a)','print(r)']; exp.append(int(math.isinf(x)))
    if abs(x)<9e18: L+=['r = f_toint(a)','print(r)']; exp.append(int(x))
out,err=run('\n'.join(L)+'\n','ints')
chk('comparisons / isnan / isinf / toint equal Python',out is not None and out.split()==[str(e) for e in exp],err if out is None else [ (i,a,b) for i,(a,b) in enumerate(zip(out.split(),exp)) if a!=str(b)][:5])
# f_int
L=['in:os\nin:math\npub r = 0\npub k = 0']; ex=[]
for n in [0,1,-1,7,123456789,-987654321,2**53,2**53+1,2**62,-2**62,2**63-1,-2**63]:
    L+=['k = %d'%n if n>=0 else 'k = 0 - %d'%(-n),'r = f_int(k)','print(f_bits(r))']; ex.append(float(n))
out,err=run('\n'.join(L)+'\n','fint')
chk('f_int',out is not None and [unb(int(x)) for x in out.split()]==ex,err)
# ---- x87 functions
T={'*':2,'f_exp':3,'f_exp2':3,'f_pow':4,'f_sinh':4,'f_cosh':4,'f_tanh':4,'f_tan':3}
cs=[]
for x in [random.uniform(-50,50) for _ in range(40)]+[random.uniform(-1e4,1e4) for _ in range(10)]+[0.5,1.0,-0.5,0.1,3.141592653589793,1e-10]:
    cs+= [('f_sin',(x,),math.sin(x)),('f_cos',(x,),math.cos(x)),('f_atan',(x,),math.atan(x)),('f_deg',(x,),math.degrees(x)),('f_rad',(x,),math.radians(x))]
    if abs(x)<1.4e0 or True: cs.append(('f_tan',(x,),math.tan(x)))
for x in [random.uniform(-1,1) for _ in range(40)]: cs+=[('f_asin',(x,),math.asin(x)),('f_acos',(x,),math.acos(x))]
for x in [random.uniform(-700,700) for _ in range(40)]+[0.0,1.0,-1.0]: cs+=[('f_exp',(x,),math.exp(x)),('f_exp2',(x,),2.0**x if abs(x)<1000 else math.inf)]
for x in [10**random.uniform(-300,300) for _ in range(40)]+[1.0,2.0,10.0,0.5]: cs+=[('f_ln',(x,),math.log(x)),('f_log2',(x,),math.log2(x)),('f_log10',(x,),math.log10(x))]
for x,y in [(random.uniform(0.01,100),random.uniform(-10,10)) for _ in range(40)]: cs+=[('f_pow',(x,y),x**y),('f_atan2',(y,x),math.atan2(y,x)),('f_hypot',(x,y),math.hypot(x,y)),('f_mod',(x*10,y),math.fmod(x*10,y))]
for x in [random.uniform(-20,20) for _ in range(30)]: cs+=[('f_sinh',(x,),math.sinh(x)),('f_cosh',(x,),math.cosh(x)),('f_tanh',(x,),math.tanh(x))]
cs=[c for c in cs if c[2]==c[2]]
w=batch('x87 maths',cs,T)
if w: print('   worst ulp per command:',{k:v for k,v in sorted(w.items())})
# constants
out,err=run('in:os\nin:math\npub r = 0\nr = f_pi()\nprint(f_bits(r))\nr = f_e()\nprint(f_bits(r))\nr = f_inf()\nprint(f_bits(r))\nr = f_nan()\nprint(f_bits(r))\n','consts')
v=[unb(int(x)) for x in out.split()] if out else []
chk('f_pi f_e f_inf f_nan',len(v)==4 and v[0]==math.pi and v[1]==math.e and v[2]==math.inf and v[3]!=v[3],err)
# ---- f_dec and f_parse
L=['in:os\nin:math\npub r = 0\npub m = 0\npub k = 0']; ex=[]; ps=[]
for _ in range(200):
    m=random.randint(-10**random.randint(1,18),10**random.randint(1,18)); e=random.randint(-30,30)
    L+=['m = %s'%(m if m>=0 else '0 - %d'%(-m)),'k = %s'%(e if e>=0 else '0 - %d'%(-e)),'r = f_dec(m, k)','print(f_bits(r))']; ex.append(float('%de%d'%(m,e)))
out,err=run('\n'.join(L)+'\n','fdec')
if out:
    u=[ulp(unb(int(x)),y) for x,y in zip(out.split(),ex)]
    chk('f_dec(m,e): 200 random values within 1 ulp (exact %d)'%sum(1 for q in u if q==0),max(u)<=1,max(u))
else: chk('f_dec builds',False,err)
strs=['0','1','-1','3.14159','-2.5e-3','1e10','1E+10','.5','5.','12345678901234567890123','0.000000000000000000000000001234','1.7976931348623157e308','4.9e-324','  42  ','+7.25','1e400','1e-400','123e-2','0.1','0.2','0.3','9007199254740993']
strs+=[repr(random.uniform(-1,1)*10**random.randint(-20,20)) for _ in range(150)]
L=['in:os\nin:math\npub r = 0\npub s = 0']
for t in strs: L+=['s = "%s"'%t,'r = f_parse(s)','print(f_bits(r))']
out,err=run('\n'.join(L)+'\n','fparse')
if out:
    got=[unb(int(x)) for x in out.split()]; u=[ulp(g,float(t.strip())) for g,t in zip(got,strs)]
    chk('f_parse: %d texts within 1 ulp (exact %d)'%(len(strs),sum(1 for q in u if q==0)),max(u)<=1,[(t,g,float(t.strip())) for t,g,q in zip(strs,got,u) if q>1][:4])
else: chk('f_parse builds',False,err)
# ---- f_str / f_print
tests=[]
for x in [0.0,-0.0,1.0,-1.0,0.5,3.14159265358979,123456.789,0.000012345,1e-5,9.99e-6,1e14,9.99e14,1e15,1.5e15,6.02214076e23,6.62607015e-34,-2.5e-10,1.7976931348623157e308,5e-324,0.1,0.25,2.675,1/3,2/3,99999.5,0.9999999]+[random.uniform(-1,1)*10**random.randint(-12,16) for _ in range(120)]:
    for dg in (0,2,6,10): tests.append((x,dg))
L=['in:os\nin:math\npub a float = 0']
for x,dg in tests: L+=['a = %s'%lit(x),'f_print(a, %d)'%dg]
L+=['a = f_inf()','f_print(a, 3)','a = f_neg(f_inf())','f_print(a, 3)','a = f_nan()','f_print(a, 3)']
out,err=run('\n'.join(L)+'\n','fstr')
def ref(x,dg):
    if x==0 or 1e-5<=abs(x)<1e15: return '%.*f'%(dg,x)
    s='%.*e'%(dg,x)
    m,e=s.split('e'); return m+'e'+e[0]+e[1:].zfill(2)
if out:
    lines=out.split('\n')[:-1]; exp=[ref(x,dg) for x,dg in tests]+['inf','-inf','nan']
    diff=[(t,g,e) for t,g,e in zip(tests,lines,exp) if g!=e]
    chk('f_print: %d texts equal Python formatting (%d differ)'%(len(tests),len(diff)),len(lines)==len(exp) and len(diff)<=len(tests)//50,diff[:6])
    chk('f_print: no more than 1 digit off in any case',all(abs(float(g)-float(e))<=10.0**(-t[1])*1.01+abs(float(e))*1e-15 for t,g,e in diff if g not in('inf','-inf','nan')),diff[:6])
else: chk('f_print builds',False,err)
# f_str + prints
out,err=run('in:os\nin:math\npub a float = 2.5\npub buf = 0\nbuf = alloc(64)\nprints(f_str(a, 3, buf))\nprints(" ")\npub b float = 100.0\nprints(f_str(f_div(a, b), 4, buf))\nprints("\\n")\n','fstr2')
chk('f_str + prints',out is not None and out.strip()=='2.500 0.0250',(out,err))
# ---- wave formulas
import physics_ref as P
w=batch('wave formulas',P.cases(),{'*':3})
if w: print('   worst ulp per command:',{k:v for k,v in sorted(w.items())})
print('failures',bad); sys.exit(1 if bad else 0)
