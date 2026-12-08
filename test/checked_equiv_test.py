# in:checked gives the same results as the normal build when nothing overflows (random programs).
# (based on promo_test): random loop programs run optimized and with in:noopt - output and exit code must be identical.
import subprocess,os,sys,tempfile,random
from concurrent.futures import ThreadPoolExecutor
H=os.path.dirname(os.path.abspath(__file__));R=os.path.dirname(H)
env=dict(os.environ,INCLUDE=R+'/tc/include'); FG=R+'/tc/fasmg.x64'; ENG=R+'/aeloxisc'
V=['a','b','c','d','e','f','g','h']
def expr(r,depth=0):
    k=r.random()
    if depth>2 or k<.35: return r.choice(V+[str(r.randrange(0,50)),str(r.randrange(1,9))])
    k2=r.random()
    if k2<.30:
        f=r.choice(['band','bor','bxor','min','max'])
        return '%s(%s, %s)'%(f,expr(r,depth+1),expr(r,depth+1))
    if k2<.55:
        f=r.choice(['shl','shr','sar','rol','ror'])
        n=r.choice(['0','1','3','7','31','32','63','64','65','100','-1',expr(r,depth+1)])
        return '%s(%s, %s)'%(f,expr(r,depth+1),n)
    if k2<.62: return r.choice(['abs','bnot','odd','sign'])+'(%s)'%expr(r,depth+1)
    if k2<.70: return '(%s %s fx(%s))'%(r.choice(V),r.choice(['+','*','==','!=']),expr(r,depth+1))
    op=r.choice(['+','-','*','+','-','%','/'])
    if op in '%/': return '(%s %s %d)'%(expr(r,depth+1),op,r.randrange(1,9))
    return '(%s %s %s)'%(expr(r,depth+1),op,expr(r,depth+1))
def cond(r): return '%s %s %s'%(expr(r,2),r.choice(['<','>','<=','>=','==','!=']),expr(r,2))
def stmts(r,depth,n,inloop,iv):
    out=[]
    for _ in range(n):
        k=r.random()
        if k<.40: out.append('%s = %s'%(r.choice(V),expr(r)))
        elif k<.50: out.append('%s%s'%(r.choice(V),r.choice(['++','--'])))
        elif k<.65 and depth<3:
            out.append('If %s: {'%cond(r)); out+=['  '+x for x in stmts(r,depth+1,r.randrange(1,3),inloop,iv)]
            if r.random()<.4: out+=['} else: {']+['  '+x for x in stmts(r,depth+1,r.randrange(1,3),inloop,iv)]
            out.append('}')
        elif k<.80 and depth<3:
            i=iv[0]; iv[0]+=1; v='i%d'%i
            if r.random()<.5: out.append('for (%s:%d,%d,%s++): {'%(v,r.randrange(0,3),r.randrange(0,7),v))
            else: out.append('for (%s:%d,%d,%s--): {'%(v,r.randrange(4,9),r.randrange(0,3),v))
            out+=['  '+x for x in stmts(r,depth+1,r.randrange(1,4),True,iv)]+['  %s = %s + %s'%(r.choice(V),r.choice(V),v)]; out.append('}')
        elif k<.90 and depth<3:
            w='w%d'%iv[0]; iv[0]+=1
            out.append('pub %s = 0'%w); out.append('while %s < %d: {'%(w,r.randrange(1,6))); out.append('  %s++'%w)
            out+=['  '+x for x in stmts(r,depth+1,r.randrange(1,4),True,iv)]; out.append('}')
        elif inloop and k<.95: out.append('If %s: {\n  %s\n}'%(cond(r),r.choice(['break','continue'])))
        else: out.append('print(%s)'%r.choice(V))
    return out
def prog(seed):
    r=random.Random(seed); L=['in:os']+['pub %s = %d'%(v,r.randrange(0,20)) for v in V]
    L+=['function fx(x): {','  a = a + 1','  return x + 2','}']
    if r.random()<.5:
        L+=['function fn(x): {','  pub t = 0','  for (j:0,5,j++): {','    t = t + x * j','  }','  return t','}']
        L+=['for (k:0,3,k++): {','  a = fn(a + k)','}']
    L+=stmts(r,0,r.randrange(3,8),False,[0])
    L+=['print(%s)'%', '.join(V)]; return '\n'.join(L)+'\n'
def one(seed):
    s=prog(seed); d=tempfile.mkdtemp(); res=[]
    for tag,src in (('opt',s),('checked','in:checked\n'+s)):
        open(d+'/%s.axis'%tag,'w').write(src)
        a=subprocess.run([ENG,'-S',d+'/%s.axis'%tag],capture_output=True,text=True)
        if a.returncode: res.append(('core-error',a.stderr[-100:])); continue
        open(d+'/%s.asm'%tag,'w').write(a.stdout)
        q=subprocess.run([FG,'-i','TARGET=2','-i','ARCH=0','-i','KIND=2',d+'/%s.asm'%tag,d+'/'+tag],capture_output=True,text=True,env=env)
        if q.returncode: res.append(('asm-error',q.stdout[-150:])); continue
        os.chmod(d+'/'+tag,0o755)
        try: p=subprocess.run([d+'/'+tag],capture_output=True,text=True,timeout=5); res.append((p.returncode,p.stdout,p.stderr))
        except subprocess.TimeoutExpired: res.append(('timeout',))
    same=res[0]==res[1]
    if not same and len(res)==2 and len(res[1])==3 and res[1][0]==1 and 'integer overflow' in res[1][2] and res[0][0]==0 and res[0][1].startswith(res[1][1]):
        same=True                    # a genuine overflow : the checked build stopped there, everything before matches
    return seed,same and res[0][0] not in ('core-error','asm-error'),res,s
if __name__=='__main__':
    N=int(sys.argv[1]) if len(sys.argv)>1 else 300
    with ThreadPoolExecutor(8) as ex: R_=list(ex.map(one,range(N)))
    bad=[r for r in R_ if not r[1]]; ok_loops=sum('while' in r[3] or 'for' in r[3] for r in R_)
    print('programs',N,'with loops',ok_loops,'different',len(bad))
    for r in bad[:3]: print(r[0],r[2],'\n',r[3][:600])
    sys.exit(1 if bad else 0)
