#!/usr/bin/env python3
# real float arithmetic: 0.1 + 0.3 = 0.4, int -> float, comparisons, f_ commands, % refused
import subprocess,os,tempfile
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CORE=R+'/aeloxisc'; FG=R+'/tc/fasmg.x64'; env=dict(os.environ,INCLUDE=R+'/tc/include'); fails=0
def run(src,flag='-S'):
    d=tempfile.mkdtemp(); open(d+'/a.axis','w').write(src)
    c=subprocess.run([CORE,flag,d+'/a.axis'],capture_output=True,text=True)
    if c.returncode: return None,c.stderr
    open(d+'/a.asm','w').write(c.stdout)
    q=subprocess.run([FG,'-i','TARGET=2','-i','ARCH=0','-i','KIND=2',d+'/a.asm',d+'/a.elf'],capture_output=True,text=True,env=env)
    if q.returncode: return None,(q.stdout+q.stderr)[-300:]
    os.chmod(d+'/a.elf',0o755); r=subprocess.run([d+'/a.elf'],capture_output=True,text=True,timeout=10); return r.stdout.split('\n'),''
def check(n,ok,i=''):
    global fails; print(('OK   ' if ok else 'FAIL ')+n+('' if ok else '  '+str(i)))
    if not ok: fails+=1
def t(n,src,exp):
    o,e=run(src); check(n,o is not None and o[:len(exp)]==exp,(o,e))
    o2,e2=run(src,'-X'); check(n+' (-X same)',o==o2,(o2,e2))
t('0.1 + 0.3 = 0.4 (the bug report)','in:os\npub id1 = 0.1\npub id2 = 0.3\npub id3 = id1 + id2\nprint(id3)\n',['0.4'])
t('mixed int and float, whole floats show .0','in:os\nprint(7 / 2.0, 1.5 - 4, 100.0, 2 * 1.5)\n',['3.5 -2.5 100.0 3.0'])
t('float variable takes an int value','in:os\npub n float = 3\nprint(n, n / 2)\npub k = 5\npub y float = 0\ny = k\nprint(y / 2)\n',['3.0 1.5','2.5'])
t('variable becomes float from what it is given','in:os\npub a = 0.5\npub b = a * 4\nprint(b)\n',['2.0'])
t('comparisons','in:os\npub a = 0.1\npub b = 0.3\nprint(a < b, b < a, a == a, 0.1 + 0.2 == 0.3, 2.5 >= 2)\nIf a < b {\n  print("lt")\n}\n',['1 0 1 0 1','lt'])
t('negation and big / small','in:os\npub a = 0.4\nprint(-a, 1e20, 0.000001234, 1.0 / 0.0, 0.0 / 0.0)\n',['-0.4 1e+20 1.234e-06 inf nan'])
t('15 digits','in:os\nprint(3.14159265358979, 0.1 * 3, 123456789012345678.0)\n',['3.14159265358979 0.3 1.23456789012346e+17'])
t('integers are unchanged','in:os\nprint(7 / 2, 7 % 3, 2 + 3 * 4)\n',['3 1 20'])
t('f_ commands give floats','in:os\nin:math\nprint(f_sqrt(2.0), f_sqrt(16.0) + 1, f_toint(3.7) + 1)\n',['1.4142135623731 5.0 4'])
t('float parameters and results','in:os\nfunction dot(ax float, ay float, bx float, by float) float: {\n  return (ax * bx) + (ay * by)\n}\nfunction half(x float) float: {\n  return x / 2\n}\nfunction one() float: {\n  return 1\n}\nscr r = dot(1.5, 2.0, 3.0, 4.0)\nprint(r)\nprint(dot(1, 2, 3, 4))\nprint(half(5), one(), half(dot(1.0, 1.0, 2.0, 2.0)))\nscr k = 3\nprint(dot(k, k, 0.5, 0.5) + 1)\n',['12.5','11.0','2.5 1.0 2.0','4.0'])
t('float function called before it is declared','in:os\nprint(sq(3) + 0.5)\nfunction sq(x float) float: {\n  return x * x\n}\n',['9.5'])
# memory commands and f_ commands inside a loop keep the loop variables in registers : same answers as with in:noopt
LOOP='in:os\nin:mem\nin:math\nscr a = alloc(8000)\nscr i = 0\nscr v float = 0.0\nscr s float = 0.0\nwhile i < 1000: {\n  pokeq(a, i, i * 0.5)\n  i = i + 1\n}\ni = 0\nwhile i < 1000: {\n  v = f_frombits(peekq(a, i))\n  s = s + f_sqrt((v * v) + 1.0)\n  i = i + 1\n}\nprint(s, f_toint(s))\n'
o1,e1=run(LOOP); o2,e2=run(LOOP.replace('in:os\n','in:os\nin:noopt\n',1))
check('loops with peekq / pokeq / f_sqrt : same with and without optimisation',o1 is not None and o1==o2 and o1[0].split()[1]=='249757',(o1,o2,e1,e2))
# float variables that live in xmm registers inside a loop : same answers as with in:noopt
XL='in:os\nin:math\nscr i = 0\nscr a float = 1.5\nscr b float = 0.0\nscr c float = 2.0\nscr n = 0\nwhile i < 300: {\n  b = b + (a * c)\n  a = a + 0.25\n  c = f_sqrt(c + b)\n  If b > 1000.0: {\n    b = b - 1000.0\n    n = n + 1\n  }\n  If (a < 3.0) or (c >= 50.0): {\n    a = a + 1\n  }\n  i = i + 1\n}\nprint(a, b, c, n)\n'
o1,e1=run(XL); o2,e2=run(XL.replace('in:os\n','in:os\nin:noopt\n',1)); o3,e3=run(XL,'-X')
check('xmm-resident float variables in a loop : same as in:noopt (and -X)',o1 is not None and o1==o2==o3 and len(o1[0].split())==4,(o1,o2,o3,e1))
o,e=run('in:os\nprint(1.5 % 2)\n'); check('% on floats is refused',o is None and '%' in e,(o,e))
raise SystemExit(print('failures',fails) or fails)
