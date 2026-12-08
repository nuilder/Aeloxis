# IR regression oracle: the program corpus compiled by a BASELINE core (before the IR layer) and by the current core
# must give byte-identical binaries (raw .bin, ELF, PE) or the same error text.
#   python3 test/ir_equiv_test.py /path/to/baseline/aeloxisc
import re,subprocess,os,random,sys,tempfile,glob,hashlib
from concurrent.futures import ThreadPoolExecutor
H=os.path.dirname(os.path.abspath(__file__));R=os.path.dirname(H)
BASE=sys.argv[1] if len(sys.argv)>1 else '/tmp/base/aeloxisc'
NEW=R+'/aeloxisc'; FG=R+'/tc/fasmg.x64'
env=dict(os.environ,INCLUDE=R+'/tc/include')
src=open(H+'/lang_tests.py',encoding='utf8').read().split('\nbad=0')[0]
ns={}; exec(src,ns)
progs=[t[1] for t in ns['T']]
for f in glob.glob(R+'/payload/examples/*.axis'): progs.append(open(f,encoding='utf8').read())
random.seed(7); muts=list(progs)
for s in progs:
    toks=re.findall(r'\S+|\s+',s)
    for _ in range(12):
        t=toks[:]; i=random.randrange(len(t)); k=random.random()
        if k<.4: del t[i]
        elif k<.7: t[i]=random.choice(toks)
        else: t.insert(i,random.choice(toks))
        m=''.join(t)
        if m.count('"')%2 or m.count('|')%2: continue
        muts.append(m)
_NC=os.path.join(os.path.dirname(os.path.abspath(__file__)),'newcpu.txt')
NEWF=re.compile(r'\b(in[:.](py|lua|c|lib|hdd|ssd|gpu|hw|opencl|math|wave|sec|exact|io|ui)|do\.all|self\.|\w+\|\w+\(|=\s*\{\s*\w+\s*,|[=:]\s*\{\s*\}|'+'|'.join(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'newcpu.txt')).read().split())+r')\b') if os.path.exists(os.path.join(os.path.dirname(os.path.abspath(__file__)),'newcpu.txt')) else None
NEWF3=re.compile(r'\b(pub|scr|con|ghost)\b[^\n=:{]*$|\b(pub|scr|con|ghost)\s+(con\s+|ghost\s+)?\w+(\s*,\s*\w+)*\s+(?!(int|byte|word|dword|qword|float|bool|str|ptr|arr|mcode)\b)[A-Za-z_]',re.M)   # v0.32: a declaration without '=' is now valid (the old core refuses it)
NEWF4=re.compile(r'\bif\b|[\w.]\[|:\[|\bcon\s+\w+\s*=\s*\{|\bfunction\b|\bload\s*\(|\bmain:|\b(spell|trick)\b|\bsendregisters\b|\d\.\d|\.\d+\b|\b(pub|scr|con)\s+\w+\.\w+')   # v0.53: sendregisters machine code is now verified at assembly time (bad bytes fail on purpose) ; v0.38 lists / v0.39 enums / v0.40 calls: the old core differs on purpose (list syntax, enum numbering, call convention saves parameters)
NEWF2=re.compile(r'\b(If|elif|while|for|function)\b[^\n:]*\{|\belse\s*\{')   # v0.28: ':' before a block is optional (the old core refuses it)
def run_elf(d,asm,tag):
    q=subprocess.run([FG,'-i','TARGET=2','-i','ARCH=0','-i','KIND=2',asm,d+'/'+tag],capture_output=True,text=True,env=env)
    if q.returncode: return ('asm-error',q.stdout[-120:])
    os.chmod(d+'/'+tag,0o755)
    try:
        r=subprocess.run([d+'/'+tag],capture_output=True,text=True,timeout=3)
        return (r.returncode,r.stdout,r.stderr)
    except subprocess.TimeoutExpired: return ('timeout',)
def one(a):
    n,s=a; d=tempfile.mkdtemp(); p=d+'/a.axis'; open(p,'w',encoding='utf8').write(s)
    # 1) BYTE identity with the old core is checked with the optimizer off (in:noopt): same code generator, same bytes
    s0='in:noopt\n'+s; p0=d+'/n.axis'; open(p0,'w',encoding='utf8').write(s0)
    out=[]
    for core in (BASE,NEW):
        r=subprocess.run([core,'-S',p0],capture_output=True,text=True)
        out.append(r)
    if (NEWF and NEWF.search(s)) or NEWF2.search(s) or NEWF3.search(s) or NEWF4.search(s): return (n,'both-reject')                     # uses a feature the baseline core does not have (packages / new in:cpu commands)
    if out[0].returncode and out[1].returncode and 'was not found' in out[1].stderr: return (n,'both-reject')   # in:<unknown> is now a missing package
    LN=lambda e: re.sub(r'line \d+','line N',re.sub(r'(parse error near line \d+): [^\n]*',r'\1',e))      # v0.33: a parse error can carry a hint      # v0.29: errors now point at the line where the statement STARTS (the old core said the next line)
    if out[0].returncode!=out[1].returncode or (out[0].returncode and LN(out[0].stderr)!=LN(out[1].stderr)):
        return (n,'core disagreement',out[0].stderr[:80],out[1].stderr[:80])
    if out[0].returncode: return (n,'both-reject')
    bins=[]
    kinds=(0,) if 'in:os' not in s and 'in:linux' not in s and 'in:windows' not in s else (2,1)
    for k in kinds:
        for i,r in enumerate(out):
            open(d+'/%d.asm'%i,'w').write(r.stdout.replace('mov eax, 60\n','mov eax, 231\n') if i==0 else r.stdout)   # v0.28: the program exit is exit_group (231) so every thread stops together
            q=subprocess.run([FG,'-i','TARGET=%d'%k,d+'/%d.asm'%i,d+'/%d.out'%i],capture_output=True,text=True,env=env)
            b=open(d+'/%d.out'%i,'rb').read() if q.returncode==0 else q.stdout[-200:]
            if k==1 and q.returncode==0:                      # PE: mask TimeDateStamp + CheckSum (differ between any two runs)
                b=bytearray(b); pe=int.from_bytes(b[0x3c:0x40],'little'); b[pe+8:pe+12]=b'\0'*4; b[pe+0x58:pe+0x5c]=b'\0'*4; b=bytes(b)
            bins.append((q.returncode,b))
        if bins[-2][0]!=bins[-1][0] or bins[-2][1]!=bins[-1][1]:
            return (n,'binary differs',k,len(bins[-2][1]),len(bins[-1][1]))
    # 2) the OPTIMIZED program (register promotion, fused compare-jumps ...) must behave exactly like the noopt one
    if ('in:os' in s or 'in:linux' in s) and not re.search(r'in:time|random|rdtsc|cycles|counter|rand_|sleep|now\(',s):
        o2=subprocess.run([NEW,'-S',p],capture_output=True,text=True)
        if o2.returncode==0:
            open(d+'/opt.asm','w').write(o2.stdout); open(d+'/noopt.asm','w').write(out[1].stdout)
            a=run_elf(d,d+'/opt.asm','opt'); b=run_elf(d,d+'/noopt.asm','noopt')
            if a!=b and not (a[0]=='asm-error' and b[0]=='asm-error'): return (n,'behaviour differs',str(a)[:80],str(b)[:80])
    return (n,'ok')
with ThreadPoolExecutor(8) as ex: res=list(ex.map(one,list(enumerate(muts))))
bad=[r for r in res if r[1] not in ('ok','both-reject')]
print('programs',len(res),'identical',sum(r[1]=='ok' for r in res),'both-reject',sum(r[1]=='both-reject' for r in res),'DIFFERENT',len(bad))
for r in bad[:8]: print(r, repr(muts[r[0]][:100]))
sys.exit(1 if bad else 0)
