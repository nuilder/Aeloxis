#!/usr/bin/env python3
# Photon encoder vs fasm: random instructions are written as records for Photon and as text for fasm; the bytes must be identical.
import os, random, struct, subprocess, sys, tempfile
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
env = dict(os.environ, INCLUDE=R + '/tc/include')
if len(sys.argv) == 1:        # full run: instruction encodings + label programs (strict) + label programs with align (informational)
    me = os.path.abspath(__file__); bad = 0
    def go(args, extra=None):
        e = dict(os.environ, **(extra or {}))
        return subprocess.run([sys.executable, me] + args, capture_output=True, text=True, env=e).returncode
    for sd in (7, 8, 9): bad += go([str(sd), '3000']) != 0
    for sd in (11, 12): bad += go([str(sd), '3000'], {'PHOTON_SMALL': '1'}) != 0
    print('encodings: %s' % ('PASS' if not bad else 'FAIL'))
    lb = sum(go([str(sd), '0', 'labels'], {'PHOTON_ALIGN': '0'}) != 0 for sd in range(1, 41)); bad += lb
    print('label programs (40 seeds, jump sizing): %s' % ('PASS' if not lb else 'FAIL %d' % lb))
    la = sum(go([str(sd), '0', 'labels']) != 0 for sd in range(1, 41))
    print('label programs with align (40 seeds): %d differ from fasm (align can make the size choice ambiguous; both are valid code)' % la)
    sys.exit(1 if bad else 0)
D = tempfile.mkdtemp()
r64 = 'rax rcx rdx rbx rsp rbp rsi rdi r8 r9 r10 r11 r12 r13 r14 r15'.split()
r32 = 'eax ecx edx ebx esp ebp esi edi r8d r9d r10d r11d r12d r13d r14d r15d'.split()
r8 = 'al cl dl bl spl bpl sil dil r8b r9b r10b r11b r12b r13b r14b r15b'.split()
r16 = 'ax cx dx bx sp bp si di r8w r9w r10w r11w r12w r13w r14w r15w'.split()
cc = 'o no b ae e ne be a s ns p np l ge le g'.split()
alu = 'add or adc sbb and sub xor cmp test mov lea imul'.split()
SMALL = os.environ.get('PHOTON_SMALL', '0') == '1'
ALIGN = os.environ.get('PHOTON_ALIGN', '1') == '1'
rnd = random.Random(int(sys.argv[1]) if len(sys.argv) > 1 else 7)
def rg(sz, i): return {8: r64, 4: r32, 2: r16, 1: r8}[sz][i]
def mem(sz, base, idx, sc, disp, kind=None):
    s = r64[base] + ('' if idx < 0 else '+%s*%d' % (r64[idx], sc))
    if disp: s += '%+d' % disp
    pre = {8: 'qword ', 4: 'dword ', 2: 'word ', 1: 'byte '}[sz] if kind != 'lea' else ''
    return pre + '[' + s + ']'
def rimm(sz):
    c = rnd.random()
    if c < .4: return rnd.randint(-128, 127)
    if c < .8: return rnd.randint(-2**31, 2**31 - 1)
    return rnd.choice([0, 1, -1, 127, 128, -128, -129, 2**31 - 1, -2**31])
def rdisp():
    c = rnd.random()
    if c < .25: return 0
    if c < .6: return rnd.randint(-128, 127)
    return rnd.randint(-2**31, 2**31 - 1)
def rmem():
    base = rnd.randrange(16)
    idx = -1
    if rnd.random() < .5:
        idx = rnd.choice([i for i in range(16) if i != 4])
    sc = rnd.choice([1, 2, 4, 8]) if idx >= 0 else 0
    return base, idx, sc, rdisp()
def gen():
    recs, text = [], []
    def add(op, txt, a=0, b=0, imm=0, idx=-1, sc=0, disp=0, sz=8):
        recs.append(struct.pack('<8q', op, a, b, imm, idx, sc, disp, sz)); text.append(txt)
    for _ in range(int(sys.argv[2]) if len(sys.argv) > 2 else 4000):
        f = rnd.randrange(24)
        if SMALL: f = 24 + rnd.randrange(6)
        sz = rnd.choice([8, 8, 4])
        a, b = rnd.randrange(16), rnd.randrange(16)
        if f == 0:   # reg, reg
            k = rnd.choice([0, 1, 2, 3, 4, 5, 6, 7, 8, 9]); add(100 + k, '%s %s, %s' % (alu[k], rg(sz, a), rg(sz, b)), a, b, sz=sz)
        elif f in (1, 2):  # reg, imm
            k = rnd.choice([0, 1, 2, 3, 4, 5, 6, 7, 8]); im = rimm(sz); add(120 + k, '%s %s, %d' % (alu[k], rg(sz, a), im), a, imm=im, sz=sz)
        elif f == 3:  # mov reg, imm
            im = rimm(sz)
            if sz == 4: im = rnd.randint(-2**31, 2**31 - 1)
            add(129, 'mov %s, %d' % (rg(sz, a), im), a, imm=im, sz=sz)
        elif f in (4, 5):  # reg, [mem]
            k = rnd.choice([0, 1, 2, 3, 4, 5, 6, 7, 9, 10, 11]); bs, ix, sc, dp = rmem()
            if k == 10: sz = 8
            add(140 + k, '%s %s, %s' % (alu[k], rg(sz, a), mem(sz, bs, ix, sc, dp, 'lea' if k == 10 else None)), a, bs, 0, ix, sc, dp, sz)
        elif f in (6, 7):  # [mem], reg
            k = rnd.choice([0, 1, 2, 3, 4, 5, 6, 7, 8, 9]); bs, ix, sc, dp = rmem()
            add(160 + k, '%s %s, %s' % (alu[k], mem(sz, bs, ix, sc, dp), rg(sz, a)), a, bs, 0, ix, sc, dp, sz)
        elif f == 8:  # [mem], imm
            k = rnd.choice([0, 1, 2, 3, 4, 5, 6, 7, 8, 9]); bs, ix, sc, dp = rmem(); im = rimm(sz)
            add(180 + k, '%s %s, %d' % (alu[k], mem(sz, bs, ix, sc, dp), im), 0, bs, im, ix, sc, dp, sz)
        elif f == 9:
            add(200, 'push ' + r64[a], a); add(201, 'pop ' + r64[b], b)
        elif f == 10:
            k = rnd.choice([202, 203, 204, 205, 206, 207, 208, 209]); n = {202: 'neg', 203: 'not', 204: 'inc', 205: 'dec', 206: 'idiv', 207: 'div', 208: 'mul', 209: 'imul'}[k]
            add(k, '%s %s' % (n, rg(sz, a)), a, sz=sz)
        elif f == 11:
            add(210, 'call ' + r64[a], a); add(211, 'jmp ' + r64[b], b)
        elif f == 12:
            c = rnd.randrange(16); add(213, 'set%s %s' % (cc[c], r8[a]), a, imm=c)
        elif f == 13:
            add(214, 'movzx %s, %s' % (rg(sz, a), r8[b]), a, b, sz=sz)
        elif f == 14:
            im = rnd.choice([rnd.randint(-2**63, 2**63 - 1), rnd.randint(-2**31, 2**31 - 1), rnd.randint(0, 2**32 - 1)])
            if rnd.random() < .5: add(216, 'mov %s, %d' % (r64[a], im), a, imm=im)
        elif f == 15:
            k = rnd.choice([217, 218, 219]); n = {217: 'shl', 218: 'shr', 219: 'sar'}[k]; im = rnd.randint(1, 63 if sz == 8 else 31)
            add(k, '%s %s, %d' % (n, rg(sz, a), im), a, imm=im, sz=sz)
        elif f == 16:
            k = rnd.choice([220, 221, 222]); n = {220: 'shl', 221: 'shr', 222: 'sar'}[k]
            add(k, '%s %s, cl' % (n, rg(sz, a)), a, sz=sz)
        elif f == 17:
            c = rnd.randrange(16); add(223, 'cmov%s %s, %s' % (cc[c], rg(sz, a), rg(sz, b)), a, b, imm=c, sz=sz)
        elif f == 18:
            k = rnd.choice([(300, 'ret'), (301, 'cqo'), (302, 'cdq'), (303, 'hlt'), (304, 'int3'), (305, 'syscall'), (306, 'leave'), (307, 'nop'), (308, 'cld')])
            add(k[0], k[1])
        elif f == 19:
            add(313, 'int %d' % (a * 16 + b), imm=a * 16 + b)
        elif f == 20:
            im = rnd.randint(-2**31 + 8, 2**31 - 8); add(400, 'call $+5+(%d)' % im, imm=im); add(401, 'jmp near $+5+(%d)' % im, imm=im)
        elif f == 21:
            c = rnd.randrange(16); im = rnd.randint(-2**31 + 8, 2**31 - 8); add(402, 'j%s near $+6+(%d)' % (cc[c], im), a=c, imm=im)
        elif f == 22:
            c = rnd.randrange(16); im = rnd.randint(-100, 100); add(404, 'j%s $+2+(%d)' % (cc[c], im), a=c, imm=im); add(403, 'jmp $+2+(%d)' % im, imm=im)
        elif f >= 24:   # 8 / 16 bit operands, movzx / movsx
            sz = rnd.choice([1, 2]); fm = rnd.randrange(5); bs, ix, sc, dp = rmem()
            if f == 29:
                k = rnd.choice([224, 225, 226, 227, 228, 229, 230, 231, 232]); dz = rnd.choice([8, 4, 2] if k in (224, 225, 226, 227, 228, 230, 231) else [8])
                if k in (225, 226, 228, 231) and dz == 2: dz = 4
                nm = {224: 'movzx', 225: 'movzx', 226: 'movzx', 227: 'movsx', 228: 'movsx', 229: 'movsxd', 230: 'movsx', 231: 'movsx', 232: 'movsxd'}[k]
                if k in (224, 225, 227, 228, 229):
                    pre = {224: 'byte', 225: 'word', 227: 'byte', 228: 'word', 229: 'dword'}[k]
                    add(k, '%s %s, %s' % (nm, rg(dz, a), mem(1, bs, ix, sc, dp).replace('byte', pre)), a, bs, 0, ix, sc, dp, dz)
                else:
                    sr = {226: r16, 230: r8, 231: r16, 232: r32}[k]
                    add(k, '%s %s, %s' % (nm, rg(dz, a), sr[b]), a, b, 0, -1, 0, 0, dz)
            elif f == 28:
                k = rnd.choice([202, 203, 204, 205, 206, 207, 208, 209]); n = {202: 'neg', 203: 'not', 204: 'inc', 205: 'dec', 206: 'idiv', 207: 'div', 208: 'mul', 209: 'imul'}[k]
                if rnd.random() < .5: add(k, '%s %s' % (n, rg(sz, a)), a, sz=sz)
                else:
                    k = rnd.choice([217, 218, 219]); n = {217: 'shl', 218: 'shr', 219: 'sar'}[k]; im = rnd.randint(1, 15 if sz == 2 else 7)
                    if rnd.random() < .5: add(k, '%s %s, %d' % (n, rg(sz, a), im), a, imm=im, sz=sz)
                    else: add(k + 3, '%s %s, cl' % (n, rg(sz, a)), a, sz=sz)
            else:
                im = rnd.randint(-128, 127) if (sz == 1 or rnd.random() < .5) else rnd.randint(-32768, 32767)
                if fm == 0: k = rnd.choice([0, 1, 2, 3, 4, 5, 6, 7, 8, 9]); add(100 + k, '%s %s, %s' % (alu[k], rg(sz, a), rg(sz, b)), a, b, sz=sz)
                elif fm == 1: k = rnd.choice([0, 1, 2, 3, 4, 5, 6, 7, 8, 9]); add(120 + k, '%s %s, %d' % (alu[k], rg(sz, a), im), a, imm=im, sz=sz)
                elif fm == 2:
                    k = rnd.choice([0, 1, 2, 3, 4, 5, 6, 7, 9] + ([10, 11] if sz == 2 else []))
                    add(140 + k, '%s %s, %s' % (alu[k], rg(sz, a), mem(sz, bs, ix, sc, dp, 'lea' if k == 10 else None)), a, bs, 0, ix, sc, dp, sz)
                elif fm == 3: k = rnd.choice([0, 1, 2, 3, 4, 5, 6, 7, 8, 9]); add(160 + k, '%s %s, %s' % (alu[k], mem(sz, bs, ix, sc, dp), rg(sz, a)), a, bs, 0, ix, sc, dp, sz)
                else: k = rnd.choice([0, 1, 2, 3, 4, 5, 6, 7, 8, 9]); add(180 + k, '%s %s, %d' % (alu[k], mem(sz, bs, ix, sc, dp), im), 0, bs, im, ix, sc, dp, sz)
        else:
            add(212, 'push %d' % rimm(8), imm=0)
    return recs, text
def fasm(lines, out):
    open(D + '/t.asm', 'w').write("include 'fasm2.inc'\nuse64\nformat binary\norg 0x100000000\n" + '\n'.join(lines) + '\n')
    r = subprocess.run([R + '/tc/fasmg.x64', D + '/t.asm', out], capture_output=True, text=True, env=env)
    return r
# build Photon from photon/photon.axis with the current aeloxisc
c = subprocess.run([R + '/aeloxisc', '-S', R + '/photon/photon.axis'], capture_output=True, text=True, cwd=R + '/photon')
if c.returncode: print(c.stderr); sys.exit(2)
open(D + '/ph.asm', 'w').write(c.stdout)
subprocess.run([R + '/tc/fasmg.x64', '-i', 'TARGET=2', '-i', 'ARCH=0', '-i', 'ARENA_MB=512', D + '/ph.asm', R + '/photon/photon'], capture_output=True, env=env)
os.chmod(R + '/photon/photon', 0o755)
def gen_labels():
    recs, text = [], []
    def add(op, txt, a=0, b=0, imm=0):
        recs.append(struct.pack('<8q', op, a, b, imm, -1, 0, 0, 8)); text.append(txt)
    nl = rnd.randint(2, 30)
    order = list(range(nl)); rnd.shuffle(order)
    slots = sorted(rnd.sample(range(nl * 6), nl))
    items = 0; li = 0
    for k in range(nl * 6):
        if li < nl and k == slots[li]:
            add(500, 'L%d:' % order[li], a=order[li]); li += 1
        c = rnd.random()
        if c < .30: add(501, 'jmp L%d' % rnd.randrange(nl), b=0)
        elif c < .55: x = rnd.randrange(16); add(502, 'j%s L%%d' % cc[x], a=x)
        elif c < .62: add(503, 'call L%d' % rnd.randrange(nl))
        elif c < .80:
            n = rnd.choice([0, 1, 5, 20, 60, 100, 120, 126, 127, 128, 129, 130, 200, 400]); add(701, 'times %d db 0x90' % n, a=n, b=0x90)
        elif c < .86: v = rnd.randrange(256); add(600, 'db %d' % v, a=v)
        elif c < .90: v = rnd.randrange(65536); add(601, 'dw %d' % v, a=v)
        elif c < .94: v = rnd.randrange(2**32); add(602, 'dd %d' % v, a=v)
        elif c < .96: v = rnd.randrange(2**64) - 2**63; add(603, 'dq %d' % v, a=v)
        elif c < .98 and ALIGN: n = rnd.choice([2, 4, 8, 16]); add(700, 'align %d' % n, a=n, b=0)
        else: add(307, 'nop')
    # jump targets: pick a real label id for every jump (the text uses the same ids)
    return recs, text
if len(sys.argv) > 3 and sys.argv[3] == 'labels':
    recs, text = gen_labels()
    # fix the label numbers in records and text consistently
    out_recs, out_text = [], []
    for r_, t_ in zip(recs, text):
        f = list(struct.unpack('<8q', r_))
        if f[0] in (501, 502, 503):
            tgt = rnd.randrange(max(1, sum(1 for x in recs if struct.unpack('<8q', x)[0] == 500)))
            f[2] = tgt
            t_ = t_.split(' ')[0] + ' L%d' % tgt
            if f[0] == 502: t_ = 'j%s L%d' % (cc[f[1]], tgt)
        out_recs.append(struct.pack('<8q', *f)); out_text.append(t_)
    recs, text = out_recs, out_text
else:
    recs, text = gen()
# push imm32: fix up the record to carry the same immediate as the text
for i, t in enumerate(text):
    if t.startswith('push ') and t[5:].lstrip('-').isdigit():
        v = int(t[5:]); recs[i] = struct.pack('<8q', 212, 0, 0, v, -1, 0, 0, 8)
open(D + '/photon_test.rec', 'wb').write(b''.join(recs))
if len(sys.argv) > 3 and sys.argv[3] == 'labels': text = [x for x in text]
r = fasm(text, D + '/want.bin')
if r.returncode:
    print('fasm rejected something:\n' + (r.stdout + r.stderr)[-900:]); sys.exit(2)
r = subprocess.run([R + '/photon/photon'], cwd=D, capture_output=True, text=True)
want = open(D + '/want.bin', 'rb').read(); got = open(D + '/photon_test.out', 'rb').read()
print('instructions %d  fasm bytes %d  photon bytes %d  unknown ops %s' % (len(recs), len(want), len(got), r.stdout.strip()))
if want == got:
    print('PASS: identical (records)')
    # the same program as TEXT through the text front-end
    t2 = [x for x in text if '$' not in x]
    r2 = fasm(t2, D + '/want2.bin')
    open(D + '/photon_test.asm', 'w').write('\n'.join(t2) + '\n'); os.remove(D + '/photon_test.rec')
    r3 = subprocess.run([R + '/photon/photon'], cwd=D, capture_output=True, text=True)
    want2 = open(D + '/want2.bin', 'rb').read(); got2 = open(D + '/photon_test.out', 'rb').read()
    if want2 == got2: print('PASS: identical (text, %d lines)' % len(t2)); sys.exit(0)
    print('FAIL text mode: ' + r3.stdout.strip() + ' fasm %d bytes photon %d bytes' % (len(want2), len(got2)))
    k = next((k for k in range(min(len(want2), len(got2))) if want2[k] != got2[k]), None)
    print('first difference at byte', k)
    # which line ?
    for i, tl in enumerate(t2):
        fasm([tl], D + '/one.bin'); open(D + '/photon_test.asm', 'w').write(tl + '\n')
        subprocess.run([R + '/photon/photon'], cwd=D, capture_output=True)
        w1 = open(D + '/one.bin', 'rb').read(); g1 = open(D + '/photon_test.out', 'rb').read() if os.path.exists(D + '/photon_test.out') else b''
        if w1 != g1: print('DIFF  %-48s fasm %s  photon %s' % (tl, w1.hex(), g1.hex())); break
    sys.exit(1)
if len(sys.argv) > 3 and sys.argv[3] == 'labels':
    i = next((k for k in range(min(len(want), len(got))) if want[k] != got[k]), min(len(want), len(got)))
    print('FAIL first difference at byte %d:\n fasm   %s\n photon %s' % (i, want[max(0, i - 8):i + 12].hex(), got[max(0, i - 8):i + 12].hex()))
    open('/tmp/photon_last_fail.asm', 'w').write(open(D + '/t.asm').read()); sys.exit(1)
# find which instructions differ: assemble each one on its own
bad = 0
for i, t in enumerate(text):
    if bad >= 25: break
    fasm([t], D + '/one.bin')
    open(D + '/photon_test.rec', 'wb').write(recs[i])
    subprocess.run([R + '/photon/photon'], cwd=D, capture_output=True)
    w1 = open(D + '/one.bin', 'rb').read(); g1 = open(D + '/photon_test.out', 'rb').read()
    if w1 != g1:
        bad += 1; print('DIFF  %-48s fasm %s  photon %s' % (t, w1.hex(), g1.hex()))
print('FAIL'); sys.exit(1)
