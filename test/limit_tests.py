# ทดสอบ "ล้น": ขีดจำกัดตอนแปลต้องแจ้ง error ชัดเจน, stack ล้นตอนรันต้องจบพร้อมข้อความ (ELF)
import subprocess, os, tempfile
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__))); ENG=R+'/aeloxisc'; FG=R+'/tc/fasmg.x64'
env=dict(os.environ,INCLUDE=R+'/tc/include'); d=tempfile.mkdtemp(); bad=0
def comp(src):
    p=d+'/t.axis'; open(p,'w').write(src)
    return subprocess.run([ENG,'-S',p],capture_output=True,text=True)
def chk(name,ok,info=''):
    global bad; bad+=not ok; print('OK  ' if ok else 'FAIL',name,'' if ok else info)
r=comp('pub a = 1\n'+'a = a + 1\n'*60000); chk('too many tokens -> clear error',r.returncode==1 and 'file too large' in r.stderr,r.stderr)
r=comp('pub a = 1\n'+'a = a + 1\n'*20000); chk('large file still compiles',r.returncode==0,r.stderr)
r=comp(''.join('pub v%d = 1\n'%i for i in range(5000))); chk('too many variables',r.returncode==1 and 'too many variables' in r.stderr,r.stderr)
r=comp('pub a = 1\n'+'while true: {\n'*40+'a = 2\n'+'}\n'*40); chk('loops nested too deep',r.returncode==1 and 'nested too deeply' in r.stderr,r.stderr)
r=comp(''.join('function f%d(x): {\n return x\n}\n'%i for i in range(1100))); chk('too many functions',r.returncode==1 and 'too many functions' in r.stderr,r.stderr)
r=comp('in:os\nfunction f(n): {\n  return f(n + 1)\n}\npub R = f(0)\n'); open(d+'/t.asm','w').write(r.stdout)
subprocess.run([FG,'-i','TARGET=2',d+'/t.asm',d+'/t.elf'],capture_output=True,env=env); os.chmod(d+'/t.elf',0o755)
x=subprocess.run([d+'/t.elf'],capture_output=True,text=True,timeout=20)
chk('runaway recursion -> message + exit 1',x.returncode==1 and 'stack overflow' in x.stderr,(x.returncode,x.stderr))
r=comp('in:os\nfunction fact(n): {\n If n <= 1: {\n  return 1\n }\n return n * fact(n - 1)\n}\npub r = fact(10)\n'); open(d+'/t.asm','w').write(r.stdout)
subprocess.run([FG,'-i','TARGET=2',d+'/t.asm',d+'/t.elf'],capture_output=True,env=env)
x=subprocess.run([d+'/t.elf'],capture_output=True,text=True,timeout=20); chk('normal recursion still fine',x.returncode==0,(x.returncode,x.stderr))
# W^X: ELF โค้ด = R E, ข้อมูล = RW (เขียนข้อมูลล้นก็ไปทับโค้ดไม่ได้)
r=comp('in:os\npub A = 1\nA = A + 1\n'); open(d+'/t.asm','w').write(r.stdout)
subprocess.run([FG,'-i','TARGET=2',d+'/t.asm',d+'/t.elf'],capture_output=True,env=env)
rl=subprocess.run(['readelf','-lW',d+'/t.elf'],capture_output=True,text=True).stdout
loads=[l.split() for l in rl.splitlines() if l.strip().startswith('LOAD')]
flags=[''.join(x for x in l[6:-1]) for l in loads]
chk('ELF: no segment is both writable and executable',loads and not any('W' in f and 'E' in f for f in flags),flags)
chk('ELF: code segment is executable, data segment writable',any('E' in f and 'W' not in f for f in flags) and any('W' in f and 'E' not in f for f in flags),flags)
# in:os : ไม่มีบรรทัดนี้ = asm ที่ได้ไม่มีชื่อ OS/syscall/API เลย และสร้างได้เฉพาะ .bin ดิบ
r=comp('pub A = 1\nA = A + 1\nfunction f(n): {\n return n\n}\n'); a=r.stdout
ap=a[a.index('if ARCH <> 0\n  ir_rt_prelude'):] if 'ir_rt_prelude' in a else a     # the IR backends above name other OSes ; the program itself must not
chk('no in:os -> asm has no OS names',r.returncode==0 and not any(w in ap for w in ('syscall','ExitProcess','GetStdHandle','WriteFile','kernel32')),a[:200])
open(d+'/n.asm','w').write(a)
for tg,name in ((0,'raw'),(1,'exe'),(2,'elf')):
    x=subprocess.run([FG,'-i','TARGET=%d'%tg,d+'/n.asm',d+'/n.out'],capture_output=True,text=True,env=env)
    chk('no in:os -> %s target %s'%(name,'builds' if tg==0 else 'refused with a clear message'),(x.returncode==0) if tg==0 else (x.returncode!=0 and 'in:os' in x.stdout+x.stderr),x.stdout+x.stderr)
r=comp('pub A = 1\nin:os\nA = A + 1\n'); open(d+'/n.asm','w').write(r.stdout)
x=subprocess.run([FG,'-i','TARGET=2',d+'/n.asm',d+'/n.elf'],capture_output=True,text=True,env=env); os.chmod(d+'/n.elf',0o755)
y=subprocess.run([d+'/n.elf'],capture_output=True,timeout=10)
chk('in:os anywhere in the file -> elf builds and runs, exit 0',x.returncode==0 and y.returncode==0,(x.stdout,y.returncode))
r=comp('in:os\npub A = 1\n'); open(d+'/n.asm','w').write(r.stdout)
chk('in:os asm has no TODO',r.returncode==0 and 'TODO' not in r.stdout)
# ไม่ให้ segfault: หารด้วย 0 / ซ้อนลึก / โค้ดเครื่องที่ทำผิด -> ข้อความชัดเจนและ exit 1
def runelf(prog):
    r=comp(prog); open(d+'/s.asm','w').write(r.stdout)
    b=subprocess.run([FG,'-i','TARGET=2',d+'/s.asm',d+'/s.elf'],capture_output=True,env=env)
    if b.returncode: return None
    os.chmod(d+'/s.elf',0o755); return subprocess.run([d+'/s.elf'],capture_output=True,text=True,timeout=10)
x=runelf('in:os\npub a = 5\npub b = 0\npub c = a / b\n'); chk('division by zero -> message, exit 1',x and x.returncode==1 and 'division by zero' in x.stderr,x and (x.returncode,x.stderr))
x=runelf('in:os\npub a = 5\npub b = 0\npub c = a % b\n'); chk('modulo by zero -> message, exit 1',x and x.returncode==1 and 'division by zero' in x.stderr,x and (x.returncode,x.stderr))
for name,code in (('bad memory write',"|0xC6 04 25 00 00 00 00 01|"),('illegal instruction',"|0x0F 0B 90 90 90 90 90 90|"),('privileged instruction',"|0xF4 90 90 90 90 90 90 90|")):
    x=runelf("in:os\npub R = sendregisters('x:0-63', %s)\n"%code)
    chk('crash caught: '+name,x and x.returncode==1 and 'crashed' in x.stderr,x and (x.returncode,x.stderr))
for name,prog in (('100000 nested parentheses','pub a = '+'('*100000+'1'+')'*100000+'\n'),('30000 nested blocks','pub a = 1\n'+'If true: {\n'*30000+'a = 2\n'+'}\n'*30000),('100000-term expression','pub a = 1\npub b = '+'a + '*100000+'1\n')):
    r=comp(prog); chk('compiler survives '+name,r.returncode==1 and 'too deep' in r.stderr,(r.returncode,r.stderr[:100]))
r=subprocess.run([FG,'-i','TARGET=1',d+'/s.asm',d+'/s.exe'],capture_output=True,env=env); chk('same program also assembles as PE (.exe) with crash filter',r.returncode==0)
print('failures',bad)
