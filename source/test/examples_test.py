#!/usr/bin/env python3
# Every file in examples/ must build the way its first lines say (in:os -> Linux .elf, no in:os -> raw .bin, in:py/lua/c -> .o ,
# in:windows/OpenCL -> skipped), except lib/*.axis (libraries loaded by another file).
import os, re, subprocess, sys, tempfile, glob
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
env = dict(os.environ, INCLUDE=R + '/tc/include')
D = tempfile.mkdtemp(); bad = 0; n = 0
files = sorted(glob.glob(R + '/payload/examples/*.axis') + glob.glob(R + '/payload/examples/showcase/*.axis'))
for f in files:
    txt = open(f).read()
    if 'cl_open' in txt: continue                       # OpenCL.dll : Windows only
    if re.search(r'^in:(py|lua|c|lib)\s*$', txt, re.M): target = '5'
    elif re.search(r'^in:os\s*$', txt, re.M): target = '2'
    else: target = '0'
    n += 1
    r = subprocess.run([R + '/aeloxisc', '-S', f], capture_output=True, text=True, cwd=os.path.dirname(f), env=env)
    if r.returncode: bad += 1; print('COMPILE', os.path.basename(f), r.stderr.strip()[:120]); continue
    open(D + '/e.asm', 'w').write(r.stdout)
    a = subprocess.run([R + '/tc/fasmg.x64', '-i', 'TARGET=' + target, D + '/e.asm', D + '/e.out'], capture_output=True, text=True, env=env)
    if a.returncode: bad += 1; print('ASSEMBLE', os.path.basename(f), 'TARGET', target, (a.stdout + a.stderr).strip()[-140:])
print('examples: %d built, %d failed' % (n, bad)); sys.exit(1 if bad else 0)
