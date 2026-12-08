#!/usr/bin/env python3
# `scr` variables declared inside a loop body: the loop is still promoted to registers, and gives the same answer as in:noopt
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
    os.chmod(d+'/a',0o755); return subprocess.run([d+'/a'],capture_output=True,text=True,timeout=20).stdout, c.stdout
def t(n,body,exp):
    global fails
    a=run('in:os\n'+body); b=run('in:os\nin:noopt\n'+body)
    ok=a and b and a[0]==b[0]==exp
    print(('OK   ' if ok else 'FAIL ')+n+('' if ok else '  '+repr((a and a[0],b and b[0]))))
    if not ok: fails+=1
    return a
a=t('scr in a while body','scr s = 0\nscr i = 0\nwhile i < 1000: {\n  scr t = i * 3\n  scr u = t + 1\n  s = s + u\n  i = i + 1\n}\nprint(s)\n','1499500\n')
print(('OK   ' if a and 'ir_rin' in a[1] else 'FAIL ')+'the loop was promoted'); fails+= 0 if a and 'ir_rin' in a[1] else 1
t('inner scr shadows an outer name','scr t = 7\nscr i = 0\nscr s = 0\nwhile i < 10: {\n  scr t = i * 2\n  s = s + t\n  i = i + 1\n}\nprint(s, t)\n','90 7\n')
t('scr in for loop','scr s = 0\nfor (i:1,100,i++): {\n  scr q = i * i\n  s = s + q\n}\nprint(s)\n','338350\n')
raise SystemExit(1 if fails else 0)
