#!/usr/bin/env python3
# limits are far above the old ones (4096 variables, 1024 functions, 32 loops, 262142 tokens, 4 MB stack) and the stack really grows with the calls
import subprocess,os,tempfile
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CORE=R+'/aeloxisc'; FG=R+'/tc/fasmg.x64'; env=dict(os.environ,INCLUDE=R+'/tc/include'); fails=0
def run(src,extra=()):
    d=tempfile.mkdtemp(); open(d+'/a.axis','w').write(src)
    c=subprocess.run([CORE,'-S',d+'/a.axis'],capture_output=True,text=True)
    if c.returncode: return 'COMPILE: '+c.stderr.strip()[:120]
    open(d+'/a.asm','w').write(c.stdout)
    q=subprocess.run([FG,'-i','TARGET=2','-i','ARCH=0',*extra,d+'/a.asm',d+'/a'],capture_output=True,text=True,env=env)
    if q.returncode: return 'ASM: '+q.stdout[-200:]
    os.chmod(d+'/a',0o755); return subprocess.run([d+'/a'],capture_output=True,text=True,timeout=60).stdout.split()
def t(n,src,exp,extra=()):
    global fails
    out=run(src,extra); ok=out==exp
    print(('OK   ' if ok else 'FAIL ')+n+('' if ok else '  '+repr(out)))
    if not ok: fails+=1
N=6000
t('6000 variables','in:os\n'+''.join('pub v%d = %d\n'%(i,i) for i in range(N))+'print(v0 + v%d)\n'%(N-1),[str(N-1)])
t('3000 functions','in:os\n'+''.join('function f%d(x): {\n  scr t = x + %d\n  return t\n}\n'%(i,i) for i in range(3000))+'print(f0(1) + f2999(1))\n',[str(1+3000)])
d=100
t('%d nested loops'%d,'in:os\nscr n = 0\n'+''.join('%sfor (i%d:1,1,i%d++): {\n'%('  '*i,i,i) for i in range(d))+'  '*d+'n = n + 1\n'+''.join('%s}\n'%('  '*i) for i in reversed(range(d)))+'print(n)\n',['1'])
t('400000 tokens','in:os\nscr s = 0\n'+'s = s + 1\n'*100000+'print(s)\n',['100000'])
F='in:os\nfunction depth(n): {\n  if n == 0: {\n    return 0\n  }\n  scr r = depth(n - 1)\n  return r + 1\n}\n'
t('recursion 3,000,000 deep (was 4 MB)',F+'print(depth(3000000))\n',['3000000'])
t('stack overflow is still caught (protect)',F+'scr e = protect({\n  print(depth(1000000000))\n})\nprint(e)\nprint(depth(10))\n',['7','10'],extra=('-i','STACK_MB=64'))
raise SystemExit(1 if fails else 0)
