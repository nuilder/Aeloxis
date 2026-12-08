#!/usr/bin/env python3
# Photon on a big text program (60000 lines, 9000 labels, jumps / calls everywhere) : bytes identical to fasm, and much faster
import os, random, subprocess, tempfile, time
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
env = dict(os.environ, INCLUDE=R + '/tc/include')
D = tempfile.mkdtemp(); r = random.Random(5); N, NL = 60000, 9000
R64 = 'rax rcx rdx rbx rsi rdi r8 r9 r10 r11 r12 r13 r14 r15'.split(); cc = 'e ne l le g ge b ae a be s ns'.split()
L = []; lab = 0
for i in range(N):
    c = r.random()
    if c < .12 and lab < NL: L.append('L%d:' % lab); lab += 1
    elif c < .22: L.append('jmp L%d' % r.randrange(NL))
    elif c < .32: L.append('j%s L%d' % (r.choice(cc), r.randrange(NL)))
    elif c < .35: L.append('call L%d' % r.randrange(NL))
    elif c < .5: L.append('mov %s, %s' % (r.choice(R64), r.choice(R64)))
    elif c < .6: L.append('add %s, %d' % (r.choice(R64), r.randrange(-100000, 100000)))
    elif c < .7: L.append('mov byte [%s+%d], %d' % (r.choice(R64), r.randrange(-300, 300), r.randrange(0, 127)))
    elif c < .8: L.append('mov %s, qword [%s+%s*8+%d]' % (r.choice(R64), r.choice(R64), r.choice(R64[:6]), r.randrange(-2000, 2000)))
    elif c < .9: L.append('cmp %s, %s' % (r.choice(R64), r.choice(R64)))
    else: L.append(r.choice(['ret', 'nop', 'cqo']))
while lab < NL: L.append('L%d:' % lab); lab += 1
open(D + '/photon_test.asm', 'w').write('\n'.join(L) + '\n')
open(D + '/f.asm', 'w').write("include 'fasm2.inc'\nuse64\nformat binary\norg 0x100000000\n" + '\n'.join(L) + '\n')
t0 = time.time(); subprocess.run([R + '/tc/fasmg.x64', D + '/f.asm', D + '/want.bin'], capture_output=True, env=env); tf = time.time() - t0
if not os.path.exists(R + '/photon/photon'): print('FAIL: photon not built (run photon_test.py first)'); raise SystemExit(1)
t0 = time.time(); p = subprocess.run([R + '/photon/photon'], cwd=D, capture_output=True, text=True); tp = time.time() - t0
ok = open(D + '/want.bin', 'rb').read() == open(D + '/photon_test.out', 'rb').read()
print('%d lines: fasm %.2fs  photon %.2fs  %s' % (len(L), tf, tp, 'PASS: identical' if ok else 'FAIL'))
raise SystemExit(0 if ok else 1)
