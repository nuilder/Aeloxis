# Package loader robustness: damaged / hostile inc/*.bin files must give a clean result (error or normal output) - never a crash or a hang.
# Truncations at every length, random byte flips (the MAC must catch them), oversized fields, and hostile text inside a CORRECTLY signed package (600 commands, huge text).
import os,sys,random,struct,subprocess,tempfile,shutil,io
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); import axlcrypto
from concurrent.futures import ThreadPoolExecutor
H=os.path.dirname(os.path.abspath(__file__));R=os.path.dirname(H)
T=tempfile.mkdtemp(); os.makedirs(T+'/inc'); shutil.copy(R+'/aeloxisc',T+'/aeloxisc')
SRC={'hdd':'in:cpu\nin:hdd\nscr r = 0\nr = ata_status(496)\nr = ata_read(496, 0, 1, 4096)\n',
     'py':'in:py\nfunction f(p): {\n  return rd8(p)\n}\n',
     'opencl':'in:os\nin:mem\nin:opencl\npub g = 0\ng = alloc(256)\nscr r = 0\nr = cl_start(g)\n'}
GOOD={n:open(R+'/inc/%s.bin'%n,'rb').read() for n in SRC}
def run(name,data):
    d=tempfile.mkdtemp(dir=T); os.makedirs(d+'/inc'); os.link(T+'/aeloxisc',d+'/aeloxisc')
    open(d+'/inc/%s.bin'%name,'wb').write(data); open(d+'/a.axis','w').write(SRC[name])
    try: r=subprocess.run([d+'/aeloxisc','-S',d+'/a.axis'],capture_output=True,timeout=20,cwd=d)
    except subprocess.TimeoutExpired: return 'HANG'
    finally: shutil.rmtree(d,ignore_errors=True)
    if r.returncode not in (0,1): return 'CRASH rc=%d'%r.returncode
    if r.returncode==1 and not r.stderr: return 'SILENT FAIL'
    return None
def stored(files):
    return axlcrypto.pack_text(dict(files)['inc.txt'].encode())
cases=[]
random.seed(7)
for n,g in GOOD.items():
    for L in list(range(0,min(len(g),200)))+list(range(200,len(g),37)): cases.append((n,'truncate %d'%L,g[:L]))
    for i in range(400):
        b=bytearray(g)
        for _ in range(random.choice((1,1,2,5,20))): b[random.randrange(len(b))]=random.randrange(256)
        cases.append((n,'flip #%d'%i,bytes(b)))
    for off,nm in ((4,'version'),(8,'pub_len'),(12,'body_len')):
        b=bytearray(g); b[off:off+4]=b'\xff\xff\xff\xff'; cases.append((n,'huge '+nm,bytes(b)))
    cases.append((n,'garbage',os.urandom(5000))); cases.append((n,'empty',b'')); cases.append((n,'all 0xFF',b'\xff'*3000))
many=''.join('cmd c%d 1 none\n  mov rax, rax\n'%i for i in range(600))
cases.append(('hdd','600 commands',stored([('inc.txt','name: hdd\n'+many)])))
cases.append(('hdd','huge template',stored([('inc.txt','name: hdd\ncmd x 1 none\n'+'  mov rax, rax\n'*30000)])))
cases.append(('hdd','1 MB of one line',stored([('inc.txt','name: hdd\n'+'a'*1000000)])))
cases.append(('hdd','long names',stored([('inc.txt','name: '+'h'*5000+'\ncmd '+'z'*5000+' 1 none\n  nop\n')])))
cases.append(('hdd','CR only',stored([('inc.txt','name: hdd\r\rcmd x 1 none\r  nop\r')])))
cases.append(('hdd','no newline end',stored([('inc.txt','name: hdd\ncmd x 1 none\n  nop')])))
cases.append(('hdd','two inc.txt',stored([('inc.txt','name: zzz\n'),('inc.txt','name: hdd\n')])))
cases.append(('py','wrong name inside',stored([('inc.txt','name: other\nkind: lib\n')])))
with ThreadPoolExecutor(8) as ex: res=list(ex.map(lambda c:run(c[0],c[2]),cases))
bad=[(c[0],c[1],r) for c,r in zip(cases,res) if r]
print('cases',len(cases),'problems',len(bad))
for b in bad[:10]: print(b)
sys.exit(1 if bad else 0)
