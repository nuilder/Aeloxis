# Every ARM64 encoder macro (src/ir/ir_a64.inc) must give the same bytes as the LLVM assembler (llvm-mc).
import subprocess,os,sys,tempfile,re
H=os.path.dirname(os.path.abspath(__file__));R=os.path.dirname(H)
FG=R+'/tc/fasmg.x64'; env=dict(os.environ,INCLUDE=R+'/tc/include')
pairs=[
 ('a64_movz 0, 1234h, 0','movz x0, #0x1234'),('a64_movz 0, 1234h, 1','movz x0, #0x1234, lsl #16'),('a64_movk 0, 0abcdh, 3','movk x0, #0xabcd, lsl #48'),
 ('a64_movz 8, 64, 0','movz x8, #64'),('a64_movr 1, 0','mov x1, x0'),('a64_movsp 9','mov x9, sp'),
 ('a64_add 0, 0, 1','add x0, x0, x1'),('a64_sub 0, 0, 1','sub x0, x0, x1'),('a64_mul 0, 0, 1','mul x0, x0, x1'),
 ('a64_sdiv 0, 0, 1','sdiv x0, x0, x1'),('a64_udiv 12, 0, 10','udiv x12, x0, x10'),('a64_msub 0, 9, 1, 0','msub x0, x9, x1, x0'),
 ('a64_and 0, 9, 10','and x0, x9, x10'),('a64_orr 0, 9, 10','orr x0, x9, x10'),('a64_eor 0, 9, 10','eor x0, x9, x10'),
 ('a64_neg 0, 0','neg x0, x0'),('a64_cmp 0, 1','cmp x0, x1'),('a64_cmpi 0, 0','cmp x0, #0'),('a64_cmni 1, 1','cmn x1, #1'),
 ('a64_cset 0, 0','cset x0, eq'),('a64_cset 9, 1','cset x9, ne'),('a64_cset 0, 12','cset x0, gt'),('a64_cset 0, 11','cset x0, lt'),
 ('a64_cset 0, 10','cset x0, ge'),('a64_cset 0, 13','cset x0, le'),
 ('a64_addi 13, 13, 48','add x13, x13, #48'),('a64_addi 9, 31, 32','add x9, sp, #32'),('a64_addi 31, 31, 32','add sp, sp, #32'),
 ('a64_subi 31, 31, 32','sub sp, sp, #32'),('a64_subi 10, 10, 1','sub x10, x10, #1'),('a64_subi12 9, 9, 1024','sub x9, x9, #1024, lsl #12'),
 ('a64_ldr 0, 9','ldr x0, [x9]'),('a64_str 0, 9','str x0, [x9]'),('a64_ldr 10, 10','ldr x10, [x10]'),
 ('a64_push 30','str x30, [sp, #-16]!'),('a64_pop 30','ldr x30, [sp], #16'),('a64_push 0','str x0, [sp, #-16]!'),('a64_pop 0','ldr x0, [sp], #16'),
 ('a64_strbpre 13, 9, -1','strb w13, [x9, #-1]!'),
 ('a64_ret','ret'),('a64_svc','svc #0'),('a64_wfi','wfi'),
 ('a64_adr 9, tgt_f','adr x9, tgt_f'),('a64_adr 0, tgt_b','adr x0, tgt_b'),
 ('a64_b tgt_f','b tgt_f'),('a64_b tgt_b','b tgt_b'),('a64_bl tgt_f','bl tgt_f'),('a64_bl tgt_b','bl tgt_b'),
 ('a64_bcond 1, tgt_f','b.ne tgt_f'),('a64_bcond 12, tgt_b','b.gt tgt_b'),('a64_bcond 3, tgt_f','b.lo tgt_f'),
 ('a64_cbz 0, tgt_f','cbz x0, tgt_f'),('a64_cbz 1, tgt_b','cbz x1, tgt_b'),('a64_cbnz 0, tgt_b','cbnz x0, tgt_b'),
]
body_m=[];body_l=[]
for i,(m,l) in enumerate(pairs):
    if i==len(pairs)//2: body_m.append('tgt_b:'); body_l.append('tgt_b:')
    body_m.append(m); body_l.append(l)
body_m.append('tgt_f:\na64_word 0'); body_l.append('tgt_f:\n.word 0')
# tgt_b must be defined before use: put it first
asm='ARCH = 2\ninclude "fasm2.inc"\n'+open(R+'/src/ir/ir_a64.inc').read()+'\ntgt_b:\n'+'\n'.join(m for m in [p[0] for p in pairs])+'\ntgt_f:\na64_word 0\n'
d=tempfile.mkdtemp(); open(d+'/e.asm','w').write(asm)
r=subprocess.run([FG,d+'/e.asm',d+'/e.bin'],capture_output=True,text=True,env=env)
if r.returncode: print('FASMG FAILED',r.stdout[-300:],r.stderr[-300:]); sys.exit(1)
ours=open(d+'/e.bin','rb').read()
ref='.text\ntgt_b:\n'+'\n'.join(p[1] for p in pairs)+'\ntgt_f:\n.word 0\n'
open(d+'/r.s','w').write(ref)
subprocess.run(['llvm-mc','-triple=aarch64','-filetype=obj','-o',d+'/r.o',d+'/r.s'],check=True)
subprocess.run(['llvm-objcopy','-O','binary','--only-section=.text',d+'/r.o',d+'/r.bin'],check=True)
theirs=open(d+'/r.bin','rb').read()
bad=0
for i,p in enumerate(pairs):
    a=ours[4*i:4*i+4]; b=theirs[4*i:4*i+4]
    if a!=b: bad+=1; print('MISMATCH',p, a.hex(), b.hex())
print('instructions',len(pairs),'mismatches',bad, 'size ok' if len(ours)==len(theirs) else 'SIZE DIFF %d %d'%(len(ours),len(theirs)))
sys.exit(1 if bad or len(ours)!=len(theirs) else 0)
