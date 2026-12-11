# Loop unrolling must never change what a program prints: every corpus program is built plain and with in:unroll3 / in:unroll16 (x86-64),
# in:unroll4 (x86-32 and the ARM64 simulator) and the outputs must be identical.     python3 test/unroll_test.py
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
def build(d,src,arch,tag):
    open(d+'/%s.axis'%tag,'w',encoding='utf8').write(src)
    c=subprocess.run([ENG,'-S',d+'/%s.axis'%tag],capture_output=True,text=True)
    if c.returncode: return None
    open(d+'/%s.asm'%tag,'w').write(c.stdout)
    q=subprocess.run([FG,'-i','TARGET=2','-i','ARCH=%d'%arch,d+'/%s.asm'%tag,d+'/%s'%tag],capture_output=True,text=True,env=env)
    if q.returncode: return 'FAIL'+(q.stdout+q.stderr)[-200:]
    os.chmod(d+'/%s'%tag,0o755); return d+'/%s'%tag
def one(a):
    n,s=a
    if 'in:os' not in s and 'in:linux' not in s: return (n,'skip-nos')
    if re.search(r'\b(send|sendregisters)\(|mcode|in:opencl|in:unroll|now_ms|cycles\(|sleep\(|rand',s): return (n,'skip-unsupported')
    d=tempfile.mkdtemp()
    base=build(d,s,0,'base')
    if base is None or base.startswith('FAIL'): return (n,'skip-reject')
    ref=run(base)
    if ref[0]==b'timeout': return (n,'skip-slow')
    for tag,arch,u in (('u3',0,3),('u16',0,16),('u4x86',1,4),('u4arm',2,4)):
        exe=build(d,'in:unroll%d\n'%u+s,arch,tag)
        if exe is None: return (n,'BUILD FAIL '+tag)
        if exe.startswith('FAIL'):
            if arch>=1 and any(w in exe for w in ('x86-64','32 bits','x86-32','only available')): continue
            return (n,'BUILD FAIL '+tag,exe)
        got=run_a64(exe) if arch==2 else run(exe)
        if arch==2:
            b2=build(d,s,2,'b4arm')
            if b2 is None or b2.startswith('FAIL'): continue
            want=run_a64(b2)
        elif arch==1:
            b1=build(d,s,1,'b4x86')
            if b1 is None or b1.startswith('FAIL'): continue
            want=run(b1)
        else: want=ref
        if got!=want: return (n,'DIFF '+tag,want[:2],got[:2])
    return (n,'same')
with ThreadPoolExecutor(4) as ex: res=list(ex.map(one,list(enumerate(progs))))
from collections import Counter
print(Counter(r[1].split(' ')[0] for r in res))
bad=[r for r in res if r[1].startswith('DIFF') or r[1].startswith('BUILD')]
for r in bad: print(r, repr(progs[r[0]][:160]))
sys.exit(1 if bad else 0)
