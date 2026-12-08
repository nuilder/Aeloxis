#!/usr/bin/env python3
# oracle for  aeloxisc -X  (IR macros expanded by the core): for every program of the corpus, the binary made from the -X text must be
# byte-identical to the binary made from the -S text  (raw .bin, Linux ELF, Windows PE) ; both must give the same errors.
import re,subprocess,os,random,sys,tempfile,glob
from concurrent.futures import ThreadPoolExecutor
H=os.path.dirname(os.path.abspath(__file__));R=os.path.dirname(H)
CORE=R+'/aeloxisc'; FG=R+'/tc/fasmg.x64'; env=dict(os.environ,INCLUDE=R+'/tc/include')
src=open(H+'/lang_tests.py',encoding='utf8').read().split('\nbad=0')[0]
ns={}; exec(src,ns)
progs=[t[1] for t in ns['T']]
for f in glob.glob(R+'/payload/examples/*.axis'): progs.append(open(f,encoding='utf8').read())
random.seed(11); muts=list(progs)
for s in progs:
    toks=re.findall(r'\S+|\s+',s)
    for _ in range(6):
        t=toks[:]; i=random.randrange(len(t)); k=random.random()
        if k<.4: del t[i]
        elif k<.7: t[i]=random.choice(toks)
        else: t.insert(i,random.choice(toks))
        m=''.join(t)
        if m.count('"')%2 or m.count('|')%2: continue
        muts.append(m)
def mask(b,k):
    if k==1 and len(b)>0x40:
        b=bytearray(b); pe=int.from_bytes(b[0x3c:0x40],'little'); b[pe+8:pe+12]=b'\0'*4; b[pe+0x58:pe+0x5c]=b'\0'*4; b=bytes(b)
    return b
def one(a):
    n,s=a; d=tempfile.mkdtemp(); p=d+'/a.axis'; open(p,'w',encoding='utf8').write(s)
    r=[subprocess.run([CORE,f,p],capture_output=True,text=True) for f in ('-S','-X')]
    if r[0].returncode!=r[1].returncode or r[0].stderr!=r[1].stderr: return (n,'core disagreement',r[0].stderr[:80],r[1].stderr[:80])
    if r[0].returncode: return (n,'both-reject')
    kinds=(0,) if 'in:os' not in s and 'in:linux' not in s and 'in:windows' not in s else (0,2,1)
    for k in kinds:
        outs=[]
        for i in (0,1):
            open(d+'/%d.asm'%i,'w').write(r[i].stdout)
            q=subprocess.run([FG,'-i','TARGET=%d'%k,d+'/%d.asm'%i,d+'/%d.out'%i],capture_output=True,text=True,env=env)
            outs.append((q.returncode,mask(open(d+'/%d.out'%i,'rb').read(),k) if q.returncode==0 else re.sub(r'\[\d+\]','',q.stdout)[-150:]))
        if outs[0][0]!=outs[1][0] or (outs[0][0]==0 and outs[0][1]!=outs[1][1]): return (n,'binary differs',k,outs[0][0],outs[1][0],len(outs[0][1]),len(outs[1][1]))
    return (n,'identical')
with ThreadPoolExecutor(8) as ex: res=list(ex.map(one,enumerate(muts)))
from collections import Counter
c=Counter(x[1] for x in res); bad=[x for x in res if x[1] in ('binary differs','core disagreement')]
for x in bad[:5]: print(x)
print('programs',len(muts),dict(c),'DIFFERENT',len(bad)); sys.exit(1 if bad else 0)
