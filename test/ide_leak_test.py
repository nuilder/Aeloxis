# IDE state-leak test: running the checker on many programs in ONE process (like the IDE does while you type)
# must give exactly the same errors as checking each program in a fresh process.
import subprocess,os,random,re,tempfile,sys
H=os.path.dirname(os.path.abspath(__file__)); R=os.path.dirname(H)
os.environ.setdefault('AX_INC',R+'/inc')
subprocess.check_call(['gcc','-w','-O1','-o','/tmp/seq_leak',H+'/seq_leak.c','-I',R+'/c']); subprocess.check_call(['gcc','-w','-O1','-o','/tmp/axcheck',R+'/c/ide/axcheck_cli.c','-I',R+'/c','-I',R+'/c/ide'])
src=open(H+'/lang_tests.py',encoding='utf8').read().split('\nbad=0')[0]; ns={}; exec(src,ns)
d=tempfile.mkdtemp(); files=[]
for i,t in enumerate([t[1] for t in ns['T']]): f='%s/p%d.axis'%(d,i); open(f,'w').write(t); files.append(f)
random.seed(1); bad=0
for rnd in range(4):
    order=files[:]; random.shuffle(order)
    out=subprocess.run(['/tmp/seq_leak']+order,capture_output=True,text=True).stdout.splitlines()
    for k,(f,line) in enumerate(zip(order,out),1):
        ln=3 if k%3==0 else 100000000
        one=subprocess.run(['/tmp/axcheck',f,str(ln)],capture_output=True,text=True).stdout
        if int(re.search(r'errs=(\d+)',line).group(1))!=sum(1 for l in one.splitlines() if l.startswith('error')): bad+=1; print('LEAK',f)
print('ide state leaks:',bad); sys.exit(bad)
