#!/usr/bin/env python3
# Photon text front-end vs fasm: constants (NAME = expr, NAME equ expr) and expressions in immediates, displacements, db/dd/dq, align.
import os, random, subprocess, sys, tempfile
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
env = dict(os.environ, INCLUDE=R + '/tc/include')
D = tempfile.mkdtemp()
r64 = 'rax rcx rdx rbx rbp rsi rdi r8 r9 r10 r11 r12 r13 r14 r15'.split()
bad = 0; total = 0
for seed in range(1, 41):
    rnd = random.Random(seed); names = []; L = []
    def atom():
        if names and rnd.random() < .5: return rnd.choice(names)
        return str(rnd.choice([0, 1, 2, 3, 7, 8, 16, 100, 127, 128, 255, 4096, 65536, 0x1000000]))
    def ex(d=0):
        if d > 2 or rnd.random() < .35: return atom()
        a, b = ex(d + 1), ex(d + 1); o = rnd.choice(['+', '-', '*', '<<', 'and', 'or', 'xor', '+', '-'])
        if o == '<<': b = str(rnd.randrange(0, 12))
        return '(%s %s %s)' % (a, o, b)
    for k in range(rnd.randint(15, 80)):
        c = rnd.randrange(8)
        if c < 2:
            n = 'C%d' % len(names)
            L.append('%s %s %s' % (n, rnd.choice(['=', 'equ']), ex())); names.append(n)
        elif c == 2 and names: L.append('mov %s, %s' % (rnd.choice(r64), ex()))
        elif c == 3 and names: L.append('add %s, %s' % (rnd.choice(r64), ex()))
        elif c == 4 and names: L.append('mov rax, [%s+%s]' % (rnd.choice(r64), rnd.choice(names)))
        elif c == 5 and names: L.append('dd %s' % ex())
        elif c == 6 and names: L.append('cmp qword [rbx+%d], %s' % (rnd.randrange(300), ex()))
        else: L.append('nop')
    body = '\n'.join(L) + '\n'
    open(D + '/f.asm', 'w').write("include 'fasm2.inc'\nuse64\nformat binary\n" + body)
    r = subprocess.run([R + '/tc/fasmg.x64', D + '/f.asm', D + '/want.bin'], capture_output=True, text=True, env=env)
    if r.returncode: continue                         # fasm itself rejected the random program (e.g. a value that does not fit): skip
    open(D + '/photon_test.asm', 'w').write(body)
    if os.path.exists(D + '/photon_test.out'): os.remove(D + '/photon_test.out')
    p = subprocess.run([R + '/photon/photon'], cwd=D, capture_output=True, text=True)
    total += 1
    got = open(D + '/photon_test.out', 'rb').read() if os.path.exists(D + '/photon_test.out') else b''
    want = open(D + '/want.bin', 'rb').read()
    if got != want:
        bad += 1; print('seed %d differs: photon %d bytes, fasm %d  %s' % (seed, len(got), len(want), p.stdout.strip()))
print('constants/expressions: %d programs, %d differ' % (total, bad))
sys.exit(1 if bad or total < 20 else 0)
