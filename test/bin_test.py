# แพ็กเกจ .bin : ตัวแพ็ก (tools/pack.asm, fasmg) เทียบกับ ChaCha20 / SipHash-2-4 ที่เขียนแยกใน Python (ผ่านเวกเตอร์ทดสอบมาตรฐาน)
import struct,subprocess,os,sys,tempfile,re
H=os.path.dirname(os.path.abspath(__file__));R=os.path.dirname(H)
env=dict(os.environ,INCLUDE=R+'/tc/include'); FG=R+'/tc/fasmg.x64'
bad=0
def chk(n,ok,info=''):
    global bad; bad+=not ok; print('OK  ' if ok else 'FAIL',n,'' if ok else info)
M32=0xFFFFFFFF
def rol(v,n): return ((v<<n)|(v>>(32-n)))&M32
def chacha_block(key,ctr,nonce):
    s=[0x61707865,0x3320646e,0x79622d32,0x6b206574]+list(struct.unpack('<8I',key))+[ctr]+list(struct.unpack('<3I',nonce))
    x=s[:]
    def qr(a,b,c,d):
        x[a]=(x[a]+x[b])&M32;x[d]=rol(x[d]^x[a],16);x[c]=(x[c]+x[d])&M32;x[b]=rol(x[b]^x[c],12)
        x[a]=(x[a]+x[b])&M32;x[d]=rol(x[d]^x[a],8);x[c]=(x[c]+x[d])&M32;x[b]=rol(x[b]^x[c],7)
    for _ in range(10):
        qr(0,4,8,12);qr(1,5,9,13);qr(2,6,10,14);qr(3,7,11,15);qr(0,5,10,15);qr(1,6,11,12);qr(2,7,8,13);qr(3,4,9,14)
    return struct.pack('<16I',*[(x[i]+s[i])&M32 for i in range(16)])
def chacha_xor(key,nonce,data,ctr=1):
    o=bytearray()
    for i in range(0,len(data),64):
        ks=chacha_block(key,ctr+i//64,nonce); o+=bytes(a^b for a,b in zip(data[i:i+64],ks))
    return bytes(o)
M64=(1<<64)-1
def rl(v,n): return ((v<<n)|(v>>(64-n)))&M64
def sip(key,data):
    k0,k1=struct.unpack('<2Q',key)
    v=[k0^0x736f6d6570736575,k1^0x646f72616e646f6d,k0^0x6c7967656e657261,k1^0x7465646279746573]
    def rnd():
        v[0]=(v[0]+v[1])&M64;v[1]=rl(v[1],13);v[1]^=v[0];v[0]=rl(v[0],32)
        v[2]=(v[2]+v[3])&M64;v[3]=rl(v[3],16);v[3]^=v[2]
        v[0]=(v[0]+v[3])&M64;v[3]=rl(v[3],21);v[3]^=v[0]
        v[2]=(v[2]+v[1])&M64;v[1]=rl(v[1],17);v[1]^=v[2];v[2]=rl(v[2],32)
    n=len(data)
    for i in range(0,n-n%8,8):
        m=struct.unpack('<Q',data[i:i+8])[0];v[3]^=m;rnd();rnd();v[0]^=m
    b=((n&0xff)<<56)|int.from_bytes(data[n-n%8:]+b'',  'little')
    v[3]^=b;rnd();rnd();v[0]^=b;v[2]^=0xff
    for _ in range(4): rnd()
    return v[0]^v[1]^v[2]^v[3]
# เวกเตอร์มาตรฐาน
key=bytes(range(32)); nonce=bytes.fromhex('000000090000004a00000000')
blk=chacha_block(key,1,nonce)
chk('ChaCha20 block = RFC 8439 2.3.2',blk[:16].hex()=='10f1e7e4d13b5915500fdd1fa32071c4',blk[:16].hex())
chk('SipHash-2-4 = vector ของผู้ออกแบบ',sip(bytes(range(16)),bytes(range(15)))==0xa129ca6149be45e5,hex(sip(bytes(range(16)),bytes(range(15)))))
def keys():
    t=open(R+'/src/core/pk_keys.inc').read()
    b=[bytes(int(x,16) for x in re.findall(r'0x([0-9A-F]{2})',part)) for part in t.split('pk_key_mac:')]
    return b[0],b[1]
KE,KM=keys()
def pack(src_path,out):
    q=subprocess.run([FG,'-i',"PKG equ '%s'"%src_path,'-i',"KEYS equ '%s'"%(R+'/src/core/pk_keys.inc'),R+'/tools/pack.asm',out],capture_output=True,text=True,env=env)
    return q.returncode==0,(q.stdout+q.stderr)[-300:]
def unpack(path):
    d=open(path,'rb').read()
    if d[:4]!=b'AXLB' or d[4]!=1: return None,'magic'
    pl,bl=struct.unpack('<II',d[8:16]); nonce=d[16:28]
    if len(d)!=36+pl+bl: return None,'length'
    if sip(KM,d[:-8])!=struct.unpack('<Q',d[-8:])[0]: return None,'mac'
    pub=d[28:28+pl]; body=chacha_xor(KE,nonce,d[28+pl:28+pl+bl])
    return (pub,body),''
tmp=tempfile.mkdtemp()
for name in sys.argv[1:] or ['cpuinfo','boot','sys','math','exact']:
    src=R+'/inc_src/%s/inc.txt'%name
    ok,e=pack(src,tmp+'/%s.bin'%name); chk('%s: pack'%name,ok,e)
    if not ok: continue
    r,e=unpack(tmp+'/%s.bin'%name); chk('%s: MAC ok + decrypt'%name,r is not None,e)
    if r is None: continue
    pub,body=r; want=open(src,'rb').read()
    chk('%s: decrypted body == inc.txt'%name,body==want)
    exp=b''.join(l+b'\n' for l in want.split(b'\n') if l and l[:1] not in b' \t\r')
    chk('%s: public text = unindented lines only (no asm)'%name,pub==exp and b'\n  ' not in pub)
    d=bytearray(open(tmp+'/%s.bin'%name,'rb').read()); d[40]^=1; open(tmp+'/bad.bin','wb').write(d)
    chk('%s: one flipped bit is caught'%name,unpack(tmp+'/bad.bin')[0] is None)
print('FAILED' if bad else 'all ok'); sys.exit(bad)
