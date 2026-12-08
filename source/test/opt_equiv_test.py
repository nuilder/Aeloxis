# optimizer test: random expressions must give the same result with the optimizer (default), with in:noopt,
# and with an independent Python reference (64-bit wrap-around, truncating division, left-to-right via parentheses)
import random, subprocess, tempfile, os, sys
H=os.path.dirname(os.path.abspath(__file__)); R=os.path.dirname(H)
ENG=R+'/aeloxisc'; FG=R+'/tc/fasmg.x64'; env=dict(os.environ, INCLUDE=R+'/tc/include')
M=1<<64
def s64(v): v%=M; return v-M if v>=1<<63 else v
class Div0(Exception): pass
VARS={'x':7,'y':-3,'z':1000000007}
def gen(d):
    if d==0 or random.random()<.25:
        if random.random()<.3: n=random.choice(list(VARS)); return (n,VARS[n])
        v=random.choice([0,1,2,3,5,9,10,100,65535,2147483647,4294967296,9223372036854775807,random.randrange(0,1000)]); return (str(v),v)
    if random.random()<.15:
        o=random.choice(['-','not']); t,v=gen(d-1)
        return ('(%s%s)'%(o if o=='-' else 'not ',t), s64(-v) if o=='-' else int(v==0))
    o=random.choice(['+','-','*','/','%','==','!=','>','<','>=','<=','and','or','xor'])
    a,av=gen(d-1); b,bv=gen(d-1)
    if o in '/%' and bv==0: raise Div0
    if o=='+': r=s64(av+bv)
    elif o=='-': r=s64(av-bv)
    elif o=='*': r=s64(av*bv)
    elif o in '/%':
        if bv==-1: r=s64(-av) if o=='/' else 0
        else:
            q=abs(av)//abs(bv)*(1 if (av<0)==(bv<0) else -1); r=q if o=='/' else av-q*bv
    elif o=='==': r=int(av==bv)
    elif o=='!=': r=int(av!=bv)
    elif o=='>': r=int(av>bv)
    elif o=='<': r=int(av<bv)
    elif o=='>=': r=int(av>=bv)
    elif o=='<=': r=int(av<=bv)
    elif o=='and': r=int(bool(av) and bool(bv))
    elif o=='or': r=int(bool(av) or bool(bv))
    else: r=int(bool(av)!=bool(bv))
    return ('(%s %s %s)'%(a,o,b), r)
def run(src):
    d=tempfile.mkdtemp(); open(d+'/t.axis','w').write(src)
    a=subprocess.run([ENG,'-S',d+'/t.axis'],capture_output=True,text=True)
    if a.returncode: return 'ENGINE '+a.stdout[-200:]+a.stderr
    open(d+'/t.asm','w').write(a.stdout)
    r=subprocess.run([FG,'-i','TARGET=2',d+'/t.asm',d+'/t.elf'],capture_output=True,text=True,env=env)
    if r.returncode: return 'FASMG '+r.stdout[-300:]
    os.chmod(d+'/t.elf',0o755); return subprocess.run([d+'/t.elf'],capture_output=True,timeout=20).stdout.decode()
random.seed(int(sys.argv[1]) if len(sys.argv)>1 else 7); bad=0; total=0
for rnd in range(8):
    lines=[];exp=[]
    while len(lines)<40:
        try: t,v=gen(random.randint(1,5))
        except Div0: continue
        lines.append('print(%s)'%t); exp.append(str(v))
    head='in:os\n'+''.join('pub %s = %d\n'%(k,v) for k,v in VARS.items())
    body='\n'.join(lines)+'\n'; want='\n'.join(exp)+'\n'
    g1=run(head+body); g2=run('in:noopt\n'+head+body); total+=40
    ok=(g1==want and g2==want); bad+=not ok
    if not ok:
        w=want.split('\n'); a=g1.split('\n'); b=g2.split('\n')
        for i,l in enumerate(lines):
            if i>=len(a) or a[i]!=w[i] or b[i]!=w[i]: print('  MISMATCH',l,'want',w[i],'opt',a[i] if i<len(a) else None,'noopt',b[i] if i<len(b) else None); break
    print('OK  ' if ok else 'FAIL','round',rnd)
print('expressions',total,'failures',bad)
