#!/usr/bin/env python3
# the save of the callee's parameters around a call is dropped only when it cannot matter (private name, no recursion): same answers as in:noopt
import subprocess,os,tempfile
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CORE=R+'/aeloxisc'; FG=R+'/tc/fasmg.x64'; env=dict(os.environ,INCLUDE=R+'/tc/include'); fails=0
def run(src):
    d=tempfile.mkdtemp(); open(d+'/a.axis','w').write(src)
    c=subprocess.run([CORE,'-S',d+'/a.axis'],capture_output=True,text=True)
    if c.returncode: return None
    open(d+'/a.asm','w').write(c.stdout)
    q=subprocess.run([FG,'-i','TARGET=2','-i','ARCH=0',d+'/a.asm',d+'/a'],capture_output=True,text=True,env=env)
    if q.returncode: return None
    os.chmod(d+'/a',0o755); return subprocess.run([d+'/a'],capture_output=True,text=True,timeout=20).stdout, c.stdout.split('_aeloxis_main:')[-1].count('ir_pushm')+c.stdout.count('  ir_pushm ')
def t(n,body,exp,saved=None):
    global fails
    a=run('in:os\n'+body); b=run('in:os\nin:noopt\n'+body)
    ok=a and b and a[0]==b[0]==exp
    if ok and saved is not None: ok=(a[1]<b[1]) if saved=='less' else (a[1]==b[1])
    print(('OK   ' if ok else 'FAIL ')+n+('' if ok else '  '+repr((a,b))))
    if not ok: fails+=1
t('private names: saves dropped','function inc(x): {\n  scr m = x + 1\n  return m\n}\nfunction twice(y): {\n  scr t = inc(y)\n  return inc(t) + y\n}\nprint(twice(5), twice(10))\n','12 22\n','less')
t('recursion keeps its saves','function fib(n): {\n  if n < 2: {\n    return n\n  }\n  return fib(n - 1) + fib(n - 2)\n}\nprint(fib(20))\n','6765\n','same')
t('mutual recursion','function ev(n): {\n  if n == 0: {\n    return 1\n  }\n  return od(n - 1)\n}\nfunction od(n): {\n  if n == 0: {\n    return 0\n  }\n  return ev(n - 1)\n}\nprint(ev(10), od(7), ev(7))\n','1 1 0\n','same')
t('same parameter name in two functions (live across the call)','function g(x): {\n  scr m = x * 10\n  return m\n}\nfunction f(x): {\n  scr r = g(x + 1)\n  return r + x\n}\nprint(f(3), f(4))\n','43 54\n','same')
t('parameter name shared with a main variable','function h(a): {\n  scr m = a + 1\n  return m\n}\nfunction k(b): {\n  scr z = h(b)\n  return z + b\n}\nscr a = 100\nprint(k(5), a)\n','11 100\n','same')
t('callee uses a local of the caller by name','function lo(p): {\n  return p * 2\n}\nfunction up(q): {\n  scr w = lo(q)\n  scr v = lo(w)\n  return v + q\n}\nprint(up(3))\n','15\n','less')
t('three levels deep, loop calling','function c1(a): {\n  scr m = a + 1\n  return m\n}\nfunction c2(b): {\n  return c1(b) * 2\n}\nfunction c3(c): {\n  return c2(c) + c1(c)\n}\nscr s = 0\nscr i = 0\nwhile i < 100: {\n  s = s + c3(i)\n  i = i + 1\n}\nprint(s)\n','15150\n','less')
raise SystemExit(1 if fails else 0)
