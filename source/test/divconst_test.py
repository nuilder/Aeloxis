#!/usr/bin/env python3
# x / K and x % K with a decimal constant K (no idiv): 36 divisors x (20000 pseudo-random + 16 edge values) must equal gcc's / and %.
import os, subprocess, sys, tempfile
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
env = dict(os.environ, INCLUDE=R + '/tc/include'); D = tempfile.mkdtemp()
Ks = [2,3,4,5,6,7,8,9,10,11,12,13,16,25,31,32,60,64,99,100,127,128,255,256,641,1000,1023,1024,4096,65535,65536,1000003,16777216,999999999,1073741824,2147483647]
edge = [0,1,-1,2,-2,7,-7,100,-100,2147483647,-2147483648,9223372036854775807,-9223372036854775807,4294967296,-4294967296,-9223372036854775807-1]
ax = ["in:os","scr x = 88172645463325252","scr n = 0","scr h = 0","scr a = 0","scr b = 0"]
c = ["#include <stdio.h>","#include <stdint.h>","int main(void){ uint64_t x=88172645463325252ULL; int64_t n,h,a,b;"]
for K in Ks:
    ax += ["h = 0","for (i:1,20000,i++): {","  x = (x * 6364136223846793005) + 1442695040888963407","  n = x","  if (i % 3) == 0: {","    n = x / 65536","  }","  if (i % 7) == 0: {","    n = (x / 4294967296) - 1000","  }","  a = n / %d" % K,"  b = n %% %d" % K,"  h = ((h * 31) + a) + (b * 7)","}","print(h)"]
    c += ["h=0;","for(long i=1;i<=20000;i++){ x=x*6364136223846793005ULL+1442695040888963407ULL; n=(int64_t)x; if(i%%3==0) n=(int64_t)x/65536; if(i%%7==0) n=((int64_t)x/4294967296LL)-1000; a=n/%d; b=n%%%d; h=(int64_t)((uint64_t)h*31+(uint64_t)a+(uint64_t)b*7); }" % (K, K), 'printf("%ld\\n",h);']
    for e in edge:
        lit = "(%d)" % e if e != -9223372036854775807-1 else "((0 - 9223372036854775807) - 1)"
        ax += ["n = " + lit, "a = n / %d" % K, "b = n %% %d" % K, "print(a)", "print(b)"]
        cl = "%dLL" % e if e != -9223372036854775807-1 else "(-9223372036854775807LL-1)"
        c += ['n=%s; a=n/%d; b=n%%%d; printf("%%ld\\n%%ld\\n",a,b);' % (cl, K, K)]
c.append("return 0;}")
open(D+'/d.axis','w').write("\n".join(ax)+"\n"); open(D+'/d.c','w').write("\n".join(c)+"\n")
s = subprocess.run([R+'/aeloxisc','-S',D+'/d.axis'], capture_output=True, text=True, env=env)
if s.returncode or 'ir_divk' not in s.stdout: print('FAIL compile', s.stderr[:200]); sys.exit(1)
open(D+'/d.asm','w').write(s.stdout)
a = subprocess.run([R+'/tc/fasmg.x64','-i','TARGET=2',D+'/d.asm',D+'/d.elf'], capture_output=True, text=True, env=env)
if a.returncode: print('FAIL assemble', (a.stdout+a.stderr)[-200:]); sys.exit(1)
os.chmod(D+'/d.elf',0o755)
g = subprocess.run(['gcc','-O0','-o',D+'/dc',D+'/d.c'], capture_output=True, text=True)
got = subprocess.run([D+'/d.elf'], capture_output=True, text=True).stdout
want = subprocess.run([D+'/dc'], capture_output=True, text=True).stdout
ok = got == want and len(got.split()) == 1188
print(('PASS' if ok else 'FAIL'), 'divide/modulo by constants:', len(got.split()), 'results compared with gcc')
sys.exit(0 if ok else 1)
