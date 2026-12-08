#!/usr/bin/env python3
# a call of a small `return <expression>` function is rewritten into the expression: same answer as in:noopt (real calls), and no `ir_call` left
import subprocess,os,tempfile
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CORE=R+'/aeloxisc'; FG=R+'/tc/fasmg.x64'; env=dict(os.environ,INCLUDE=R+'/tc/include'); fails=0
def run(src):
    d=tempfile.mkdtemp(); open(d+'/a.axis','w').write(src)
    c=subprocess.run([CORE,'-S',d+'/a.axis'],capture_output=True,text=True)
    if c.returncode: return None,c.stderr
    open(d+'/a.asm','w').write(c.stdout)
    q=subprocess.run([FG,'-i','TARGET=2','-i','ARCH=0',d+'/a.asm',d+'/a'],capture_output=True,text=True,env=env)
    if q.returncode: return None,q.stdout[-200:]
    os.chmod(d+'/a',0o755); return subprocess.run([d+'/a'],capture_output=True,text=True,timeout=20).stdout,c.stdout
def t(n,body,exp,inl=True):
    global fails
    a=run('in:os\nin:math\n'+body); b=run('in:os\nin:math\nin:noopt\n'+body)
    ok=a[0] is not None and a[0]==b[0]==exp and (('ir_call fn_' not in a[1].split('_aeloxis_main:')[-1]) if inl else True)
    print(('OK   ' if ok else 'FAIL ')+n+('' if ok else '  '+repr((a[0],b[0],a[1][-100:]))))
    if not ok: fails+=1
t('int function','function sq(x): { return x * x }\nfunction f(a, b): { return sq(a) + b }\nprint(sq(7), sq(3 + 4), f(2, 1))\n','49 49 5\n',False)
t('float dot, float args','function dot(ax float, ay float, bx float, by float) float: { return (ax * bx) + (ay * by) }\nscr p float = 1.5\nscr q float = 2.0\nprint(dot(p, q, p, q), dot(1.0, 2.0, 3.0, 4.0))\n','6.25 11.0\n')
t('argument used twice (name) and once (expression)','function m(a, b): { return (a * a) + b }\nscr k = 5\nprint(m(k, k + 1), m(k + 1, 2))\n','31 38\n',False)
t('argument expression used twice stays a call','function m(a): { return a * a }\nscr k = 5\nprint(m(k + 1))\n','36\n',False)
t('int arg to a float param is converted (call kept)','function half(x float) float: { return x / 2 }\nscr k = 5\nprint(half(k), half(5.0))\n','2.5 2.5\n',False)
t('body naming a global stays a call','scr g = 10\nfunction add(a): { return a + g }\nscr g2 = 1\nprint(add(5))\n','15\n',False)
t('pure built-in in the body','function dist(x float, y float) float: { return f_sqrt((x * x) + (y * y)) }\nprint(dist(3.0, 4.0))\n','5.0\n')
t('inline inside a loop','function sq(x): { return x * x }\nscr s = 0\nscr i = 0\nwhile i < 1000: {\n  s = s + sq(i)\n  i = i + 1\n}\nprint(s)\n','332833500\n')
raise SystemExit(1 if fails else 0)
