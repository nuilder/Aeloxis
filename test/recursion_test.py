#!/usr/bin/env python3
# recursion: scr a = {}  a:[i] = v (create/overwrite)  a[i] (read/write existing, bounds-checked)  send(a:[i], v)  list_len / list_new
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
    os.chmod(d+'/a.elf',0o755); r=subprocess.run([d+'/a.elf'],capture_output=True,text=True,timeout=20); return r.stdout.split('\n')+[r.stderr.strip()],''
def check(n,ok,i=''):
    global fails; print(('OK   ' if ok else 'FAIL ')+n+('' if ok else '  '+str(i)))
    if not ok: fails+=1
def t(n,src,exp):
    o,e=run(src); check(n,o is not None and o[:len(exp)]==exp,(o,e))
    o2,e2=run(src,'-X'); check(n+' (-X same)',o==o2,(o2,e2))
t('fib / fact / nested calls','in:os\nfunction dbl(x) {\n\treturn x * 2\n}\nfunction add(a, b) {\n\treturn a + b\n}\nfunction fib(n) {\n\tIf n < 2 {\n\t\treturn n\n\t}\n\treturn fib(n - 1) + fib(n - 2)\n}\nprint(dbl(dbl(3)), add(dbl(1), dbl(2)), add(add(1, 2), add(3, 4)), fib(15))\n',['12 6 10 610'])
t('mutual recursion and ackermann','in:os\nfunction ev(n) {\n\tIf n == 0 {\n\t\treturn 1\n\t}\n\treturn od(n - 1)\n}\nfunction od(n) {\n\tIf n == 0 {\n\t\treturn 0\n\t}\n\treturn ev(n - 1)\n}\nfunction ack(m, n) {\n\tIf m == 0 {\n\t\treturn n + 1\n\t}\n\tIf n == 0 {\n\t\treturn ack(m - 1, 1)\n\t}\n\treturn ack(m - 1, ack(m, n - 1))\n}\nprint(ev(10), od(7), ack(2, 3))\n',['1 1 9'])
t('argument order is kept','in:os\nfunction sub(a, b) {\n\treturn a - b\n}\nprint(sub(10, 3), sub(sub(10, 3), 2))\n',['7 5'])
raise SystemExit(print('failures',fails) or fails)
