#!/usr/bin/env python3
# Photon text front-end vs fasm: instructions that use LABELS as data ([label], [label+n], [reg+label], mov r,label, dq label, push label).
import os, random, subprocess, sys, tempfile
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
env = dict(os.environ, INCLUDE=R + '/tc/include')
D = tempfile.mkdtemp()
r64 = 'rax rcx rdx rbx rbp rsi rdi r8 r9 r10 r11 r12 r13 r14 r15'.split()
r32 = 'eax ecx edx ebx ebp esi edi r8d r9d r10d r11d r12d r13d r14d r15d'.split()
alu = 'add or adc sbb and sub xor cmp mov'.split()
bad = 0; total = 0
for seed in range(1, 31):
    rnd = random.Random(seed); nl = rnd.randint(2, 12); L = []
    def lab(): return 'D%d' % rnd.randrange(nl)
    def off(): return rnd.choice(['', '+8', '+4', '-8', '+200', '+1000'])
    for k in range(rnd.randint(20, 120)):
        c = rnd.randrange(12); a = rnd.choice(r64); a32 = rnd.choice(r32); op = rnd.choice(alu)
        if c == 0: L.append('mov %s, [%s%s]' % (a, lab(), off()))
        elif c == 1: L.append('mov [%s%s], %s' % (lab(), off(), a))
        elif c == 2: L.append('lea %s, [%s%s]' % (a, lab(), off()))
        elif c == 3: L.append('%s %s, %s' % (op, a, lab()))
        elif c == 4: L.append('%s %s, [%s%s]' % (op, a32, lab(), off()))
        elif c == 5: L.append('%s qword [%s%s], %d' % (op if op != 'mov' else 'mov', lab(), off(), rnd.choice([1, 5, 300, -2])))
        elif c == 6: L.append('mov %s, [%s+%s%s]' % (a, rnd.choice(r64), lab(), off()))
        elif c == 7: L.append('mov %s, [%s+%s*8+%s]' % (a, rnd.choice(r64), rnd.choice([x for x in r64 if x != 'rsp']), lab()))
        elif c == 8: L.append('push %s' % lab())
        elif c == 9: L.append('%s qword [%s], %s' % ('cmp', lab(), lab())) if False else L.append('cmp qword [%s%s], %d' % (lab(), off(), rnd.choice([0, 7, 1000])))
        elif c == 10: L.append('%s %s, %s' % (op, a32, lab()))
        else: L.append('nop')
    for i in range(nl): L.append('D%d: dq %s' % (i, rnd.choice(['0', 'D%d' % rnd.randrange(nl), '5'])))
    L.append('dd D0, D1')
    body = '\n'.join(['org 0x400000'] + L) + '\n'
    open(D + '/f.asm', 'w').write("include 'fasm2.inc'\nuse64\nformat binary\n" + body)
    r = subprocess.run([R + '/tc/fasmg.x64', D + '/f.asm', D + '/want.bin'], capture_output=True, text=True, env=env)
    if r.returncode: print('fasm rejected seed', seed, (r.stdout + r.stderr)[-300:]); sys.exit(2)
    open(D + '/photon_test.asm', 'w').write(body)
    if os.path.exists(D + '/photon_test.out'): os.remove(D + '/photon_test.out')
    p = subprocess.run([R + '/photon/photon'], cwd=D, capture_output=True, text=True)
    total += 1
    got = open(D + '/photon_test.out', 'rb').read() if os.path.exists(D + '/photon_test.out') else b''
    want = open(D + '/want.bin', 'rb').read()
    if got != want:
        bad += 1
        k = next((k for k in range(min(len(got), len(want))) if got[k] != want[k]), min(len(got), len(want)))
        print('seed %d differs at byte %d (photon %d bytes, fasm %d) %s' % (seed, k, len(got), len(want), p.stdout.strip()))
print('label operands: %d programs, %d differ' % (total, bad))
sys.exit(1 if bad else 0)
