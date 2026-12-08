#!/usr/bin/env python3
# festival themes (in:helloween / christmas / holy_week / easter): a program written with theme words must give the SAME assembly
# as the normal program, mixing works, errors keep their line number, and the IDE check agrees with the core
import subprocess,os,sys,tempfile,re
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CORE=R+'/aeloxisc'; fails=0
subprocess.check_call(['gcc','-w','-O1','-o','/tmp/axcheck_th',R+'/c/ide/axcheck_cli.c','-I',R+'/c','-I',R+'/c/ide'])
def check(n,ok,i=''):
    global fails; print(('OK   ' if ok else 'FAIL ')+n+('' if ok else '  '+str(i)))
    if not ok: fails+=1
def core(src):
    d=tempfile.mkdtemp(); open(d+'/a.axis','w').write(src)
    r=subprocess.run([CORE,'-S',d+'/a.axis'],capture_output=True,text=True); return r.returncode,r.stdout,r.stderr,d+'/a.axis'
def ide(path): return subprocess.run(['/tmp/axcheck_th',path],capture_output=True,text=True,env=dict(os.environ,AX_INC=R+'/inc'))
COMMON='pub scr con If elif else while for function return print break cpu core do.all'.split()
BASE='in:os\nin:hw\nin:cpu\nIN\npub total = 0\nfunction add(a, b) {\n  return a + b\n}\nhardware:cpu:core:do.all: {\n  scr n = 0\n  while n < 10 {\n    n++\n  }\n}\nIf total == 0 {\n  print(add(3, 4))\n} elif total == 1 {\n  print(1)\n} else {\n  print(2)\n}\nfor (i:1,3,i++): {\n  print(i)\n}\n'
for th in ('helloween','christmas','holy_week','easter'):
    words=[l.split()[1] for l in open(R+'/inc_src/%s/inc.txt'%th) if l.startswith('alias ')]
    froms=[l.split()[1] for l in open(R+'/inc_src/%s/inc.txt'%th) if l.startswith('alias ')]; tos=[l.split()[2] for l in open(R+'/inc_src/%s/inc.txt'%th) if l.startswith('alias ')]
    m=dict(zip(tos,froms))
    t=BASE.replace('IN','in:'+th)
    body=t.split('in:'+th+'\n')[1]
    def tr(s):
        s=s.replace('hardware:cpu:core:do.all','hardware:%s:%s:%s'%(m['cpu'],m['core'],m['do.all']))
        for k in ('pub','scr','if','elif','else','while','function','return','print','for'):
            s=re.sub(r'\b%s\b'%k,m[k],s)
        return s
    themed=t.split('in:'+th+'\n')[0]+'in:'+th+'\n'+tr(body)
    a=core(t); b=core(themed)
    check(th+': same assembly as the normal program',a[0]==0 and b[0]==0 and a[1].replace('in:'+th,'')==b[1],(b[0],b[2][:100]))
    c=ide(b[3]); check(th+': IDE accepts it',c.returncode==0,c.stdout+c.stderr)
a=core('in:os\nin:easter\nin:christmas\negg a = 5\njingle(a)\nchirp(a+1)\n'); check('two themes mixed',a[0]==0,a[2])
src='in:os\nin:helloween\ncoffin x = 1\nscream(x)\nscream(nope)\n'; a=core(src); c=ide(a[3])
check('error keeps its line (core and IDE)',a[0]!=0 and 'line 5' in a[2] and 'line 5' in c.stdout+c.stderr,(a[2],c.stdout))
a=core('in:os\ncoffin x = 1\nscream(x)\n'); check('theme words need the in: line',a[0]!=0,a[2])
print('failures',fails); sys.exit(1 if fails else 0)
