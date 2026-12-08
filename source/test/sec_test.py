# in:sec : hashes / HMAC / checksums / ChaCha20 / constant-time helpers / random numbers checked against Python's hashlib, hmac, zlib and a reference ChaCha20.
import subprocess,os,sys,tempfile,hashlib,hmac,zlib,random,struct
H=os.path.dirname(os.path.abspath(__file__));R=os.path.dirname(H)
env=dict(os.environ,INCLUDE=R+'/tc/include'); FG=R+'/tc/fasmg.x64'; ENG=R+'/aeloxisc'
d=tempfile.mkdtemp(); bad=0; random.seed(11)
def chk(name,ok,info=''):
    global bad; bad+=not ok; print('OK  ' if ok else 'FAIL',name,'' if ok else info)
def run(src,name):
    open(d+'/'+name+'.axis','w').write(src)
    a=subprocess.run([ENG,'-S',d+'/'+name+'.axis'],capture_output=True,text=True)
    if a.returncode: return None,(a.stdout+a.stderr)[-300:]
    open(d+'/'+name+'.asm','w').write(a.stdout)
    q=subprocess.run([FG,'-i','TARGET=2','-i','ARCH=0','-i','KIND=2',d+'/'+name+'.asm',d+'/'+name],capture_output=True,text=True,env=env)
    if q.returncode: return None,(q.stdout+q.stderr)[-400:]
    os.chmod(d+'/'+name,0o755)
    p=subprocess.run([d+'/'+name],capture_output=True,text=True,timeout=60)
    return p.stdout,p.stderr+('' if p.returncode==0 else ' rc=%d'%p.returncode)
def put(var,data):      # poke bytes into a fresh arena block
    return ['%s = alloc(%d)'%(var,max(16,len(data)+1))]+['poke(%s, %d, %d)'%(var,i,b) for i,b in enumerate(data) if b]
def chacha_ref(key,nonce,ctr):
    rol=lambda v,n:((v<<n)|(v>>(32-n)))&0xffffffff
    s=[0x61707865,0x3320646e,0x79622d32,0x6b206574]+list(struct.unpack('<8I',key))+[ctr]+list(struct.unpack('<3I',nonce)); x=s[:]
    def qr(a,b,c,d):
        x[a]=(x[a]+x[b])&0xffffffff; x[d]=rol(x[d]^x[a],16); x[c]=(x[c]+x[d])&0xffffffff; x[b]=rol(x[b]^x[c],12)
        x[a]=(x[a]+x[b])&0xffffffff; x[d]=rol(x[d]^x[a],8);  x[c]=(x[c]+x[d])&0xffffffff; x[b]=rol(x[b]^x[c],7)
    for _ in range(10):
        qr(0,4,8,12);qr(1,5,9,13);qr(2,6,10,14);qr(3,7,11,15);qr(0,5,10,15);qr(1,6,11,12);qr(2,7,8,13);qr(3,4,9,14)
    return struct.pack('<16I',*[(x[i]+s[i])&0xffffffff for i in range(16)])
# ---- sha256 / crc32 / adler32 on many lengths (block boundaries 55,56,63,64,65,119,120 are the risky ones)
lens=[0,1,2,3,54,55,56,57,63,64,65,100,119,120,121,127,128,129,191,192,255,256,1000]
L=['in:os','in:sec','pub p = 0','pub o = 0','pub r = 0','o = alloc(256)']; exp=[]
for n in lens:
    data=bytes(random.randrange(256) for _ in range(n))
    L+=put('p',data)+['r = sha256(p, %d, o)'%n,'prints(hex_enc(o, 32, o + 40))','prints("\\n")','print(crc32_zip(p, %d), adler32(p, %d))'%(n,n)]
    exp.append(hashlib.sha256(data).hexdigest()); exp.append('%d %d'%(zlib.crc32(data),zlib.adler32(data)))
out,err=run('\n'.join(L)+'\n','sha')
chk('sha256 / crc32 / adler32 : %d lengths equal hashlib / zlib'%len(lens),out is not None and out.split('\n')[:-1]==exp,(err,[ (a,b) for a,b in zip((out or '').split('\n'),exp) if a!=b][:3]))
# ---- HMAC
L=['in:os','in:sec','pub k = 0','pub m = 0','pub o = 0','pub r = 0','o = alloc(256)']; exp=[]
for kl,ml in [(0,0),(1,1),(16,20),(20,50),(32,64),(63,0),(64,64),(65,10),(100,200),(131,300),(200,55),(32,56),(8,1000)]:
    key=bytes(random.randrange(256) for _ in range(kl)); msg=bytes(random.randrange(256) for _ in range(ml))
    L+=put('k',key)+put('m',msg)+['r = hmac_sha256(o, k, m, %d)'%(kl*4294967296+ml),'prints(hex_enc(o, 32, o + 40))','prints("\\n")']
    exp.append(hmac.new(key,msg,hashlib.sha256).hexdigest())
out,err=run('\n'.join(L)+'\n','hmac')
chk('hmac_sha256 equals Python hmac (13 key/message sizes, keys longer than a block)',out is not None and out.split('\n')[:-1]==exp,(err,[ (a,b) for a,b in zip((out or '').split('\n'),exp) if a!=b][:2]))
# ---- ChaCha20 : RFC 8439 2.3.2 vector + random
key=bytes(range(32)); nonce=bytes.fromhex('000000090000004a00000000')
rfc=bytes.fromhex('10f1e7e4d13b5915500fdd1fa32071c4c7d1f4c733c068030422aa9ac3d46c4ed2826446079faa0914c2d705d98b02a2b5129cd1de164eb9cbd083e8a2503c4e')
chk('reference ChaCha20 matches the RFC 8439 vector',chacha_ref(key,nonce,1)==rfc)
L=['in:os','in:sec','pub k = 0','pub n = 0','pub o = 0','pub r = 0','o = alloc(256)']; exp=[]
for ctr in (1,0,7,0xFFFFFFFF,12345):
    key=bytes(range(32)) if ctr==1 else bytes(random.randrange(256) for _ in range(32)); nonce=bytes.fromhex('000000090000004a00000000') if ctr==1 else bytes(random.randrange(256) for _ in range(12))
    L+=put('k',key)+put('n',nonce)+['r = chacha20_block(k, n, %d, o)'%ctr,'prints(hex_enc(o, 64, o + 80))','prints("\\n")']; exp.append(chacha_ref(key,nonce,ctr).hex())
out,err=run('\n'.join(L)+'\n','chacha')
chk('chacha20_block equals the RFC 8439 vector and a reference (5 blocks)',out is not None and out.split('\n')[:-1]==exp,(err,out))
# ---- stream cipher round trip, ct_eq, ct_sel, wipe, xor
msg=bytes(random.randrange(256) for _ in range(150))
L=['in:os','in:sec','pub k = 0','pub n = 0','pub m = 0','pub s = 0','pub r = 0','pub q = 0','s = alloc(64)']+put('k',bytes(range(32)))+put('n',bytes(12))+put('m',msg)
L+=['pub i = 0','pub pos = 0','while pos < 150: {','  r = chacha20_block(k, n, i, s)','  q = 150 - pos','  If q > 64: {','    q = 64','  }','  r = mem_xor(m + pos, s, q)','  pos = pos + 64','  i = i + 1','}','prints(hex_enc(m, 150, m + 160))','prints("\\n")']
ks=b''.join(chacha_ref(bytes(range(32)),bytes(12),i) for i in range(3)); enc=bytes(a^b for a,b in zip(msg,ks))
out,err=run('\n'.join(L)+'\n','stream')
chk('chacha20 + mem_xor encrypts a 150 byte message like the reference',out is not None and out.strip()==enc.hex(),(err,out))
L=['in:os','in:sec','pub a = 0','pub b = 0','pub r = 0']+put('a',b'secret-token-12345')+put('b',b'secret-token-12345')
L+=['print(ct_eq(a, b, 18))','poke(b, 17, 0x7A)','print(ct_eq(a, b, 18))','print(ct_eq(a, b, 17))','print(ct_eq(a, b, 0))','poke(b, 0, 0x74)','print(ct_eq(a, b, 18))',
    'print(ct_sel(1, 111, 222), ct_sel(0, 111, 222), ct_sel(0x8000000000000000, 5, 6), ct_sel(0 - 1, 5, 6))',
    'r = mem_wipe(a, 18)','print(peek(a, 0), peek(a, 5), peek(a, 17))']
out,err=run('\n'.join(L)+'\n','misc')
chk('ct_eq / ct_sel / mem_wipe',out is not None and out.split('\n')[:-1]==['1','0','1','1','0','111 222 5 5','0 0 0'],(err,out))
# ---- random numbers (this machine may have no RDRAND)
out,err=run('in:os\nin:cpu\nin:sec\nprint(rand_ok())\n','rok')
if out is not None and out.strip()=='1':
    L=['in:os','in:cpu','in:sec','pub p = 0','pub r = 0','p = alloc(4096)','r = rand_bytes(p, 4000)','print(r)','pub i = 0','pub z = 0','while i < 4000: {','  If peek(p, i) == 0: {','    z = z + 1','  }','  i = i + 1','}','print(z)',
       'pub t = 0','pub hit = 0','i = 0','while i < 3000: {','  t = rand_below(6)','  If t < 0: {','    hit = 99999','  }','  If t > 5: {','    hit = 99999','  }','  hit = hit + t','  i = i + 1','}','print(hit)','print(rand_below(0))','print(rand_below(1))']
    out,err=run('\n'.join(L)+'\n','rnd'); v=out.split() if out else []
    chk('rand_bytes / rand_below (RDRAND present): sensible output',len(v)==5 and v[0]=='0' and 3<=int(v[1])<=40 and 7000<int(v[2])<8000 and v[3]=='-1' and v[4]=='0',(out,err))
else: print('SKIP random numbers: this CPU reports no RDRAND (rand_ok() = %s)'%(out and out.strip()))
# repeated use of the same command twice in one program (local labels must not clash)
out,err=run('in:os\nin:sec\npub p = 0\np = alloc(16)\nprint(crc32_zip(p, 4), crc32_zip(p, 8), adler32(p, 3), adler32(p, 1))\nprint(ct_eq(p, p, 4) + ct_eq(p, p, 2))\n','twice')
chk('same command used several times',out is not None and out.split()[-1]=='2',(out,err))
print('failures',bad); sys.exit(1 if bad else 0)
