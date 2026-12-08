# cpu_has('x') must agree with the Linux kernel's own view (/proc/cpuinfo flags) for every feature name
import subprocess,os,sys,tempfile
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
env=dict(os.environ,INCLUDE=R+'/tc/include')
M={'sse2':'sse2','sse3':'pni','ssse3':'ssse3','sse41':'sse4_1','sse42':'sse4_2','popcnt':'popcnt','aes':'aes','pclmul':'pclmulqdq','fma':'fma','avx':'avx','avx2':'avx2','avx512f':'avx512f','bmi1':'bmi1','bmi2':'bmi2','lzcnt':'abm','adx':'adx','sha':'sha_ni','rdrand':'rdrand','rdseed':'rdseed'}
try: flags=set(next(l for l in open('/proc/cpuinfo') if l.startswith('flags')).split(':')[1].split())
except Exception: print('no /proc/cpuinfo : skipped'); sys.exit(0)
names=list(M)
src='in:os\nin:cpuinfo\n'+''.join("print(cpu_has('%s'))\n"%n for n in names)
d=tempfile.mkdtemp(); open(d+'/a.axis','w').write(src)
a=subprocess.run([R+'/aeloxisc','-S',d+'/a.axis'],capture_output=True,text=True); assert a.returncode==0,a.stderr
open(d+'/a.asm','w').write(a.stdout)
q=subprocess.run([R+'/tc/fasmg.x64','-i','TARGET=2','-i','ARCH=0',d+'/a.asm',d+'/a'],capture_output=True,text=True,env=env); assert q.returncode==0,q.stdout[-200:]
os.chmod(d+'/a',0o755); out=subprocess.run([d+'/a'],capture_output=True,text=True).stdout.split()
bad=[(n,o,M[n] in flags) for n,o in zip(names,out) if (o=='1')!=(M[n] in flags)]
print('cpu_has: %d features, mismatches %d'%(len(names),len(bad)),bad); sys.exit(1 if bad else 0)
