import subprocess, time, statistics, sys
names=['loop_sum','fib','sieve','collatz','harmonic','mandel','matmul']
def run(cmd):
    ts=[];out=None
    for _ in range(5):
        t=time.perf_counter(); r=subprocess.run(cmd,capture_output=True,text=True); ts.append(time.perf_counter()-t); out=r.stdout.split()
    return statistics.median(ts),out
print('| program | Aeloxis s | gcc -O2 s | Aeloxis / gcc | same answer |'); print('|---|---|---|---|---|')
for n in names:
    a,ao=run(['./%s.elf'%n]); c,co=run(['./c_%s'%n])
    ok = ao==co or (n=='harmonic' and abs(float(ao[0])-float(co[0]))<1e-3)
    print('| %s | %.3f | %.3f | %.1fx | %s |'%(n,a,c,a/c,'yes' if ok else 'NO %s vs %s'%(ao,co)))
