# Minimal AArch64 user-mode simulator for Aeloxis test programs (Linux ELF64).
# Instructions are decoded by LLVM (llvm-mc --disassemble), so decoding is independent of our own encoder tables;
# this file only implements what the instructions DO.   usage: a64sim.py file.elf  -> prints program output, exit code
import sys,struct,subprocess,re,tempfile,os
M64=(1<<64)-1
def sx(v,b): return v-(1<<b) if v>>(b-1) else v
def load(path):
    d=open(path,'rb').read()
    assert d[:4]==b'\x7fELF' and struct.unpack_from('<H',d,18)[0]==183, 'not an AArch64 ELF'
    entry=struct.unpack_from('<Q',d,24)[0]; phoff=struct.unpack_from('<Q',d,32)[0]; phn=struct.unpack_from('<H',d,56)[0]
    segs=[]
    for i in range(phn):
        t,fl,off,va,pa,fsz,msz,al=struct.unpack_from('<IIQQQQQQ',d,phoff+56*i)
        if t==1: segs.append((va,bytearray(d[off:off+fsz]+b'\0'*(msz-fsz)),fl))
    return entry,segs
def decode_elf(path,segs):
    """decode every word of the executable segments with ONE llvm-mc call (invalid words = data, left undecoded)"""
    out={}
    for va,b,fl in segs:
        if not fl&1: continue
        n=len(b)//4
        txt=''.join('0x%02x 0x%02x 0x%02x 0x%02x\n'%tuple(b[4*i:4*i+4]) for i in range(n))
        r=subprocess.run(['llvm-mc','--disassemble','-triple=aarch64'],input=txt,capture_output=True,text=True)
        bad=set(int(m.group(1)) for m in re.finditer(r'<stdin>:(\d+):',r.stderr))
        good=[l.strip() for l in r.stdout.splitlines() if l.strip() and not l.strip().startswith('.text')]
        gi=0
        for i in range(n):
            if i+1 in bad: continue
            out[va+4*i]=good[gi]; gi+=1
    return out
class Sim:
    def __init__(s,path):
        s.entry,s.segs=load(path); s.cache=decode_elf(path,s.segs)
        s.stack=bytearray(1<<20); s.stack_base=0x7ff00000
        s.x=[0]*32; s.sp=s.stack_base+(1<<20)-64; s.nzcv=0; s.out=b''; s.err=b''; s.code=None
    def mem(s,a,n):
        for va,b,fl in s.segs:
            if va<=a and a+n<=va+len(b): return b,a-va
        if s.stack_base<=a and a+n<=s.stack_base+len(s.stack): return s.stack,a-s.stack_base
        raise MemoryError('bad address 0x%x'%a)
    def rd(s,a,n): b,o=s.mem(a,n); return int.from_bytes(b[o:o+n],'little')
    def wr(s,a,n,v): b,o=s.mem(a,n); b[o:o+n]=(v&((1<<(8*n))-1)).to_bytes(n,'little')
    def reg(s,n,sp=False):
        if n==31: return s.sp if sp else 0
        return s.x[n]
    def setreg(s,n,v,sp=False):
        v&=M64
        if n==31:
            if sp: s.sp=v
        else: s.x[n]=v
    def fetch(s,pc):
        return s.cache.get(pc)
    def tgt(s,tok,pc):
        tok=tok.strip()
        return pc+int(tok[1:],0) if tok.startswith('#') else int(tok,0)
    def flags_sub(s,a,b):
        r=(a-b)&M64; n=r>>63; z=int(r==0); c=int(a>=b); v=int(((a^b)&(a^r))>>63)
        s.nzcv=(n<<3)|(z<<2)|(c<<1)|v
        return r
    def cond(s,c):
        n,z,cc,v=(s.nzcv>>3)&1,(s.nzcv>>2)&1,(s.nzcv>>1)&1,s.nzcv&1
        t={'eq':z==1,'ne':z==0,'hs':cc==1,'cs':cc==1,'lo':cc==0,'cc':cc==0,'mi':n==1,'pl':n==0,'vs':v==1,'vc':v==0,
           'hi':cc==1 and z==0,'ls':cc==0 or z==1,'ge':n==v,'lt':n!=v,'gt':z==0 and n==v,'le':z==1 or n!=v}
        return t[c]
    def val(s,tok):
        tok=tok.strip()
        if tok.startswith('#'): return int(tok[1:],0)
        raise ValueError(tok)
    def R(s,tok,sp=False):
        tok=tok.strip().lower()
        if tok in('sp',): return s.sp
        if tok in('xzr','wzr'): return 0
        if tok[0]=='x': return s.reg(int(tok[1:]),sp)
        if tok[0]=='w': return s.reg(int(tok[1:]),sp)&0xFFFFFFFF
        raise ValueError(tok)
    def W(s,tok,v):
        tok=tok.strip().lower()
        if tok=='sp': s.sp=v&M64
        elif tok in('xzr','wzr'): pass
        else: s.setreg(int(tok[1:]),v&(M64 if tok[0]=='x' else 0xFFFFFFFF),True)
    def run(s,limit=3_000_000):
        pc=s.entry; n=0
        while n<limit:
            n+=1
            ins=s.fetch(pc)
            if ins is None: raise RuntimeError('cannot decode at 0x%x'%pc)
            m=re.match(r'(\S+)\s*(.*)',ins); op=m.group(1); args=m.group(2)
            args=re.sub(r'\s*//.*','',args)
            npc=pc+4
            def parts(a): return [p.strip() for p in re.split(r',(?![^\[]*\])',a)]
            P=parts(args) if args else []
            if op=='mov':
                if P[1].startswith('#'): s.W(P[0],int(P[1][1:],0))
                else: s.W(P[0],s.R(P[1],True))
            elif op=='movz':
                v=int(P[1][1:],0); sh=int(P[2].split('#')[1]) if len(P)>2 else 0; s.W(P[0],v<<sh)
            elif op=='movk':
                v=int(P[1][1:],0); sh=int(P[2].split('#')[1]) if len(P)>2 else 0
                old=s.R(P[0]); s.W(P[0],(old&~(0xFFFF<<sh))|(v<<sh))
            elif op in('add','sub','adds','subs'):
                a=s.R(P[1],True); 
                if P[2].startswith('#'):
                    b=int(P[2][1:],0)
                    if len(P)>3: b<<=int(P[3].split('#')[1])
                else: b=s.R(P[2])
                if op=='add': r=(a+b)&M64
                elif op=='sub': r=(a-b)&M64
                elif op=='subs': r=s.flags_sub(a,b)
                else: r=(a+b)&M64; s.flags_sub(a,(-b)&M64)
                s.W(P[0],r)
            elif op=='cmp': s.flags_sub(s.R(P[0],True), s.val(P[1]) if P[1].startswith('#') else s.R(P[1]))
            elif op=='cmn':
                b=s.val(P[1]) if P[1].startswith('#') else s.R(P[1]); a=s.R(P[0]); r=(a+b)&M64
                n_=r>>63; z=int(r==0); c=int(a+b>M64); v=int((~(a^b)&(a^r))>>63); s.nzcv=(n_<<3)|(z<<2)|(c<<1)|v
            elif op=='neg': s.W(P[0],(-s.R(P[1]))&M64)
            elif op=='mul': s.W(P[0],(s.R(P[1])*s.R(P[2]))&M64)
            elif op=='sdiv':
                a,b=sx(s.R(P[1]),64),sx(s.R(P[2]),64)
                s.W(P[0], 0 if b==0 else int(abs(a)//abs(b))*(1 if (a<0)==(b<0) else -1))
            elif op=='udiv': b=s.R(P[2]); s.W(P[0],0 if b==0 else s.R(P[1])//b)
            elif op=='msub': s.W(P[0],(s.R(P[3])-s.R(P[1])*s.R(P[2]))&M64)
            elif op=='and': s.W(P[0],s.R(P[1])&s.R(P[2]))
            elif op=='orr': s.W(P[0],s.R(P[1])|s.R(P[2]))
            elif op=='eor': s.W(P[0],s.R(P[1])^s.R(P[2]))
            elif op=='cset':
                c=P[1].strip(); s.W(P[0],1 if s.cond(c) else 0)
            elif op=='adr':
                s.W(P[0],s.tgt(P[1],pc))
            elif op in('ldr','str','strb','ldrb'):
                m2=re.match(r'\[(\w+)(?:,\s*#(-?\w+))?\](!)?(?:,\s*#(-?\w+))?$',P[1] if len(P)==2 else ','.join(P[1:]))
                base,off,pre,post=m2.group(1),m2.group(2),m2.group(3),m2.group(4)
                a=s.R(base,True)
                if pre: a=(a+int(off,0))&M64; s.W(base,a)
                elif off: a=(a+int(off,0))&M64
                size=1 if op.endswith('b') else 8
                if op.startswith('ldr'): s.W(P[0],s.rd(a,size))
                else: s.wr(a,size,s.R(P[0]))
                if post: s.W(base,(a+int(post,0))&M64)
            elif op=='b': npc=s.tgt(args,pc)
            elif op=='bl': s.x[30]=pc+4; npc=s.tgt(args,pc)
            elif op.startswith('b.'):
                if s.cond(op[2:]): npc=s.tgt(args,pc)
            elif op=='cbz':
                if s.R(P[0])==0: npc=s.tgt(P[1],pc)
            elif op=='cbnz':
                if s.R(P[0])!=0: npc=s.tgt(P[1],pc)
            elif op=='ret': npc=s.x[30]
            elif op=='wfi': return ('wfi',n)
            elif op=='svc':
                nr=s.x[8]
                if nr==64:
                    data=bytes(s.mem(s.x[1],s.x[2])[0][s.mem(s.x[1],s.x[2])[1]:s.mem(s.x[1],s.x[2])[1]+s.x[2]])
                    if s.x[0]==1: s.out+=data
                    else: s.err+=data
                    s.x[0]=s.x[2]
                elif nr==93: return ('exit',s.x[0]&0xFF)
                elif nr==134: s.x[0]=0
                else: raise RuntimeError('syscall %d'%nr)
            else: raise RuntimeError('unsupported instruction: '+ins)
            pc=npc
        return ('timeout',n)
if __name__=='__main__':
    sim=Sim(sys.argv[1]); r=sim.run()
    sys.stdout.write(sim.out.decode(errors='replace')); sys.stderr.write(sim.err.decode(errors='replace')); print('|%s'%(r,),file=sys.stderr)
