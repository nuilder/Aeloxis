import re,subprocess,os,random,sys,tempfile
H=os.path.dirname(os.path.abspath(__file__));R=os.path.dirname(H)
os.environ.setdefault('AX_INC',R+'/inc')
src=open(H+'/lang_tests.py',encoding='utf8').read().split('\nbad=0')[0]
ns={}
exec(src,ns)
progs=[t[1] for t in ns['T']]
import glob
for f in glob.glob(R+'/payload/examples/*.axis'): progs.append(open(f,encoding='utf8').read())
d=tempfile.mkdtemp()
def core(s):
    p=d+'/a.axis';open(p,'w',encoding='utf8').write(s)
    r=subprocess.run([R+'/aeloxisc','-S',p,d+'/a.asm'],capture_output=True)
    return r.returncode==0
def ide(s):
    p=d+'/b.axis';open(p,'w',encoding='utf8').write(s)
    return subprocess.run(['/tmp/axcheck',p],capture_output=True).returncode==0
random.seed(1);bad=0;n=0;strict=0
muts=list(progs)
for s in progs:
    toks=re.findall(r'\S+|\s+',s)
    for _ in range(25):
        t=toks[:];i=random.randrange(len(t));k=random.random()
        if k<.4: del t[i]
        elif k<.7: t[i]=random.choice(toks)
        else: t.insert(i,random.choice(toks))
        m=''.join(t)
        if m.count('"')%2 or m.count('|')%2: continue
        muts.append(m)
for s in muts:
    n+=1;c=core(s);i=ide(s)
    if c and not i: bad+=1;print('IDE REJECTS CORE-OK:',repr(s[:200]))
    if i and not c: strict+=1; print("LENIENT:",repr(s[:160]))
print(n,'programs; ide-rejects-valid',bad,'; ide-too-lenient',strict)
