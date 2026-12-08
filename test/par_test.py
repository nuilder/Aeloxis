#!/usr/bin/env python3
# hardware:cpu:core:do.all  (multi-core) : runs on Linux with the real cores; the Windows build is only assembled (no Windows machine here)
import subprocess,os,sys,tempfile
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CORE=R+'/aeloxisc'; FG=R+'/tc/fasmg.x64'
env=dict(os.environ,INCLUDE=R+'/tc/include')
fails=0
def build(src,target=2,kind=2,arch=0):
    d=tempfile.mkdtemp(); open(d+'/a.axis','w').write(src)
    c=subprocess.run([CORE,'-S',d+'/a.axis'],capture_output=True,text=True)
    if c.returncode: return None,c.stderr
    open(d+'/a.asm','w').write(c.stdout)
    q=subprocess.run([FG,'-i','TARGET=%d'%target,'-i','ARCH=%d'%arch,'-i','KIND=%d'%kind,d+'/a.asm',d+'/a.out'],capture_output=True,text=True,env=env)
    if q.returncode: return None,(q.stdout+q.stderr)[-300:]
    os.chmod(d+'/a.out',0o755); return d+'/a.out',''
def run(path):
    r=subprocess.run([path],capture_output=True,text=True,timeout=30); return r.returncode,r.stdout
def check(name,ok,info=''):
    global fails
    print(('OK   ' if ok else 'FAIL ')+name+('' if ok else '  '+str(info)))
    if not ok: fails+=1
HEAD='in:os\nin:cpu\nin:hw\n'
# 1) every core works on its own private variables ; results land in per-core slots
src=HEAD+'''function sq(x): {
  return x * x
}
pub slots = 0
slots = alloc(1024)
scr cores = core_count()
hardware:cpu:core:do.all: {
  scr id = core_id()
  scr i = 0
  scr s = 0
  while i < 400000: {
    s = s + (sq(i) % 10)
    i++
  }
  pokeq(slots, id, s)
}
scr k = 0
scr t = 0
while k < cores: {
  t = t + peekq(slots, k)
  k++
}
print(t)
print(cores)
'''
exp=sum((i*i)%10 for i in range(400000))
p,e=build(src); check('do.all builds',p is not None,e)
if p:
    for rep in range(8):
        rc,out=run(p); v=out.split()
        ok=rc==0 and len(v)==2 and int(v[1])>=1 and int(v[0])==int(v[1])*exp
        if not ok: check('do.all private variables + function calls (run %d)'%rep,False,(rc,out)); break
    else: check('do.all private variables + function calls (8 runs, %s cores)'%v[1],True)
# 2) core ids are 0..n-1, each once
src=HEAD+'''pub slots = 0
slots = alloc(1024)
scr cores = core_count()
hardware:cpu:core:do.all: {
  pokeq(slots, core_id(), (1000 + core_id()))
}
scr k = 0
scr ok = 1
while k < cores: {
  If peekq(slots, k) != (1000 + k): {
    ok = 0
  }
  k++
}
print(ok)
'''
p,e=build(src)
if p: rc,out=run(p); check('core_id() gives 0..core_count()-1',rc==0 and out.strip()=='1',(rc,out))
else: check('core_id test builds',False,e)
# 3) two do.all blocks in a row (stacks are reused)
src=HEAD+'''pub slots = 0
slots = alloc(1024)
scr cores = core_count()
hardware:cpu:core:do.all: {
  pokeq(slots, core_id(), 5)
}
hardware:cpu:core:do.all: {
  scr id = core_id()
  pokeq(slots, id, (peekq(slots, id) + 1))
}
scr k = 0
scr t = 0
while k < cores: {
  t = t + peekq(slots, k)
  k++
}
print(t == (cores * 6))
'''
p,e=build(src)
if p: rc,out=run(p); check('two do.all blocks in a row',rc==0 and out.strip()=='1',(rc,out))
else: check('two blocks build',False,e)
# 4) the .exe assembles
p,e=build(src,target=1,kind=1); check('same program assembles as a Windows .exe',p is not None,e)
# 5) error messages
for name,s,frag in [('no in:hw',  'in:os\nin:cpu\nhardware:cpu:core:do.all: {\n  print(1)\n}\n','in:hw'),
                    ('no in:cpu', 'in:os\nin:hw\nhardware:cpu:core:do.all: {\n  print(1)\n}\n','in:cpu'),
                    ('no in:os',  'in:cpu\nin:hw\nhardware:cpu:core:do.all: {\n  scr a = 1\n}\n','in:os'),
                    ('core_id without lines','in:os\nprint(core_id())\n','in:')]:
    d=tempfile.mkdtemp(); open(d+'/a.axis','w').write(s)
    c=subprocess.run([CORE,'-S',d+'/a.axis'],capture_output=True,text=True)
    check('error: '+name,c.returncode!=0 and frag in c.stderr,c.stderr[:120])
# 6) a name that is shared outside and private inside is refused with a clear message
s=HEAD+'pub x = 1\nfunction f(x): {\n  return x\n}\nhardware:cpu:core:do.all: {\n  scr a = f(1)\n}\n'
d=tempfile.mkdtemp(); open(d+'/a.axis','w').write(s)
c=subprocess.run([CORE,'-S',d+'/a.axis'],capture_output=True,text=True)
check('error: shared name used as a function parameter',c.returncode!=0 and 'its own' in c.stderr,c.stderr[:120])
# 7) ARM64 refuses do.all
s=HEAD+'hardware:cpu:core:do.all: {\n  scr a = 1\n}\n'
p,e=build(s,arch=2); check('ARM64 refuses do.all',p is None and 'x86-64' in e,e)
print('failures',fails); sys.exit(1 if fails else 0)
