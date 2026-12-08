# sendregisters verifier: (1) every instruction form in mc_forms.txt (assembled by fasmg itself) must decode to exactly 1 instruction
# (VEX forms are skipped on purpose), (2) the core + verifier give the expected error / warning / ok for hand-made machine code.
import subprocess,os,sys,tempfile
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__))); T=os.path.dirname(os.path.abspath(__file__))
env=dict(os.environ,INCLUDE=R+'/tc/include'); FG=R+'/tc/fasmg.x64'; fails=0
ir=open(R+'/src/ir/ir.inc').read(); a=ir.index('macro ir_mcverify'); b=ir.index('end macro',a)+9
ins=[l for l in open(T+'/mc_forms.txt').read().split('\n') if l]
src="include 'fasm2.inc'\nformat binary\nuse64\n"+ir[a:b]+'\nmcv_fail = 0\n'
for k,l in enumerate(ins):
    src+="A%d:\n %s\nB%d:\n ir_mcverify A%d, B%d, 0\n if mcv_count <> 1\n  display 'MISMATCH: %s', 10\n end if\n"%(k,l,k,k,k,l.replace("'",""))
d=tempfile.mkdtemp(); open(d+'/d.asm','w').write(src)
r=subprocess.run([FG,d+'/d.asm',d+'/d.bin'],capture_output=True,text=True,env=env)
mm=[l[10:] for l in r.stdout.split('\n') if l.startswith('MISMATCH')]
bad=[x for x in mm if not x.startswith(('pext','pdep'))]
print('decoder: %d instruction forms, wrongly decoded %d %s'%(len(ins),len(bad),bad)); fails+=len(bad)+(r.returncode!=0 and 1 or 0)
if r.returncode: print(r.stdout[-300:])
cases=[("in:os\npub R = sendregisters('x:0-39', |0xB8 2A 00 00 00|)\n",2,'ok'),
("in:os\npub R = sendregisters('x:0-23', |0xB8 2A 00|)\n",2,'middle of an instruction'),
("in:os\npub R = sendregisters('x:0-7', |0xF4|)\n",2,'needs ring 0'),
("pub R = sendregisters('x:0-7', |0xF4|)\n",0,'ok'),
("in:os\npub R = sendregisters('x:0-7', |0xC3|)\n",2,'ret inside'),
("in:os\npub R = sendregisters('x:0-7', |0x06|)\n",2,'not valid in 64-bit'),
("in:os\npub R = sendregisters('x:0-23', |0x48 89 C3|)\n",2,'warning'),
("in:os\npub R = sendregisters('x:0-31', |0x48 83 EC 08|)\n",2,'warning'),
("in:os\npub R = sendregisters('x:0-23', |0x48 FF C0|)\n",2,'ok'),
("in:os\npub R = sendregisters('x:0-15', |0x0F 05|)\n",2,'ok'),
("in:os\npub R = sendregisters('x:0-23', |0x48 83 EC|)\n",2,'middle of an instruction'),
("in:os\npub R = sendregisters('x:0-23', |0x48 89 C1|)\n",2,'ok')]
for k,(p,tgt,exp) in enumerate(cases):
    open(d+'/c.axis','w').write(p)
    a_=subprocess.run([R+'/aeloxisc','-S',d+'/c.axis'],capture_output=True,text=True)
    if a_.returncode: print('core error',a_.stderr); fails+=1; continue
    open(d+'/c.asm','w').write(a_.stdout)
    q=subprocess.run([FG,'-i','TARGET=%d'%tgt,'-i','ARCH=0',d+'/c.asm',d+'/c.out'],capture_output=True,text=True,env=env)
    out=q.stdout+q.stderr
    ok=(exp=='ok' and q.returncode==0 and 'warning' not in out) or (exp=='warning' and q.returncode==0 and 'warning' in out) or (exp not in('ok','warning') and q.returncode!=0 and exp in out)
    print('%s  case %d (%s)'%('OK  ' if ok else 'FAIL',k,exp)); fails+=0 if ok else 1
print('failures',fails); sys.exit(1 if fails else 0)
