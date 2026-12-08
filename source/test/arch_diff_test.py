# Cross-CPU differential test: every corpus program that builds for x86-32 must print the same as the x86-64 build
# (programs using x86-64-only commands or numbers wider than 32 bits are skipped).    python3 test/arch_diff_test.py
import re,subprocess,os,sys,tempfile,glob
from concurrent.futures import ThreadPoolExecutor
H=os.path.dirname(os.path.abspath(__file__));R=os.path.dirname(H)
FG=R+'/tc/fasmg.x64'; ENG=R+'/aeloxisc'; env=dict(os.environ,INCLUDE=R+'/tc/include')
src=open(H+'/lang_tests.py',encoding='utf8').read().split('\nbad=0')[0]; ns={}; exec(src,ns)
import ast
progs=[]
for node in ast.parse(open(H+'/lang_tests.py',encoding='utf8').read()).body:   # every [(name, source, expected), ...] table in lang_tests.py
    if isinstance(node,ast.Assign) and isinstance(node.value,ast.List):
        try: v=ast.literal_eval(node.value)
        except Exception: continue
        if v and all(isinstance(t,tuple) and len(t)>=3 and isinstance(t[1],str) for t in v): progs+=[t[1] for t in v]
for f in sorted(glob.glob(R+'/payload/examples/*.axis')): progs.append(open(f,encoding='utf8').read())
import random
def gen(seed):
    r=random.Random(seed); out=['in:linux']; names=['a','b','c','d']
    for n in names: out.append('pub %s = %d'%(n,r.randint(-50,50)))
    def ex(dep=0):
        if dep>2 or r.random()<.3: return r.choice(names+[str(r.randint(0,40))])
        o=r.choice(['+','-','*','/','%','==','!=','<','>','<=','>=','and','or'])
        return '(%s %s %s)'%(ex(dep+1),o,ex(dep+1))
    out.append('function f(x, y): {\n  If x > y: {\n    return x - y\n  }\n  return (x * 2) + y\n}')
    for _ in range(r.randint(4,9)):
        k=r.random()
        if k<.35: out.append('%s = %s'%(r.choice(names),ex()))
        elif k<.55: out.append('print(%s)'%ex())
        elif k<.7: out.append('If %s: {\n  print(1)\n} else: {\n  print(2)\n}'%ex())
        elif k<.85: out.append('for (i:1,%d,i++): {\n  %s = %s + i\n}'%(r.randint(1,6),r.choice(names),r.choice(names)))
        else: out.append('%s = f(%s, %s)'%(r.choice(names),ex(2),ex(2)))
    out.append('print(a, b, c, d)')
    return '\n'.join(out)
progs+=[gen(i) for i in range(160)]
def run(exe):
    try: r=subprocess.run([exe],capture_output=True,timeout=10); return (r.stdout,r.returncode)
    except Exception as e: return (b'timeout',-1)
sys.path.insert(0,H)
import a64sim
def run_a64(path):
    try:
        sim=a64sim.Sim(path); r=sim.run(5_000_000)
        return (sim.out, r[1] if r[0]=='exit' else -1)
    except Exception as e: return (('SIM ERROR %s'%e).encode(),-9)
def one(a):
    n,s=a
    if 'in:os' not in s and 'in:linux' not in s: return (n,'skip-nos')
    if re.search(r'\b(send|sendregisters)\(|mcode|in:opencl',s): return (n,'skip-unsupported')
    d=tempfile.mkdtemp(); open(d+'/a.axis','w',encoding='utf8').write(s)
    c=subprocess.run([ENG,'-S',d+'/a.axis'],capture_output=True,text=True)
    if c.returncode: return (n,'skip-reject')
    open(d+'/a.asm','w').write(c.stdout)
    outs=[]
    for arch in (0,1,2):
        q=subprocess.run([FG,'-i','TARGET=2','-i','ARCH=%d'%arch,d+'/a.asm',d+'/o%d'%arch],capture_output=True,text=True,env=env)
        if q.returncode:
            if (arch>=1 and any(w in q.stdout+q.stderr for w in ('x86-64','32 bits','x86-32'))) or 'has no in:os' in q.stdout+q.stderr: return (n,'skip-unsupported')
            return (n,'BUILD FAIL arch %d'%arch,(q.stdout+q.stderr)[-300:])
        os.chmod(d+'/o%d'%arch,0o755); outs.append(run(d+'/o%d'%arch) if arch<2 else run_a64(d+'/o%d'%arch))
    if outs[0]!=outs[1]: return (n,'DIFF x86-32',outs[0][:2],outs[1][:2])
    if outs[0]!=outs[2]: return (n,'DIFF arm64',outs[0][:2],outs[2][:2])
    return (n,'same')
with ThreadPoolExecutor(2) as ex: res=list(ex.map(one,list(enumerate(progs))))
from collections import Counter
print(Counter(r[1].split(' ')[0] for r in res))
bad=[r for r in res if r[1].startswith('DIFF') or r[1].startswith('BUILD')]
for r in bad: print(r, repr(progs[r[0]][:120]))
sys.exit(1 if bad else 0)
