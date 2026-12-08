#!/usr/bin/env python3
# in:bigint : เลขใหญ่ไม่จำกัดหลัก -> เทียบกับ int ของ Python (บวก ลบ คูณ หาร เทียบ แปลงข้อความ ยืดขนาดในลูป ชื่อซ้ำ/alias)
import os, random, subprocess, sys, tempfile
sys.set_int_max_str_digits(0)
H = os.path.dirname(os.path.abspath(__file__)); R = os.path.dirname(H)
FG = R + '/tc/fasmg.x64'; ENG = R + '/aeloxisc'
env = dict(os.environ, INCLUDE=R + '/tc/include')
bad = 0
def chk(name, ok, info=''):
    global bad
    print(('OK   ' if ok else 'FAIL ') + name, info if not ok else '')
    if not ok: bad += 1
random.seed(77)
def rnd_big():
    bits = random.choice([1, 8, 63, 64, 65, 127, 128, 200, 640, 1200])
    v = random.getrandbits(bits)
    if random.random() < 0.1: v = (1 << random.choice([64, 128, 192])) - random.choice([0, 1])
    if random.random() < 0.05: v = 0
    return v
pg = ['in:os', 'in:bigint', 'pub a = 0', 'pub b = 0', 'pub h = 0', 'pub l = 0', 'pub q = 0']
want = []
def emit(expr_text, val):          # สั่งพิมพ์ข้อความ แล้วจำค่าที่ควรได้
    pg.append('prints(bi_to_str(%s))' % expr_text); pg.append('prints("\\n")'); want.append(str(val))
N = 30
for k in range(N):
    a, b = rnd_big(), rnd_big()
    pg += ['a = bi_from_str("%d")' % a, 'b = bi_from_str("%d")' % b]
    emit('a', a)
    emit('bi_add(0, a, b)', a + b)
    emit('bi_mul(0, a, b)', a * b)
    hi, lo = (a, b) if a >= b else (b, a)
    pg.append('h = bi_from_str("%d")' % hi); pg.append('l = bi_from_str("%d")' % lo)
    emit('bi_sub(0, h, l)', hi - lo)
    m = random.choice([1, 2, 10, 255, 2**32 + 1, 2**63 + 12345, 2**64 - 1])
    emit('bi_adds(0, a, %d)' % m, a + m)
    emit('bi_muls(0, a, %d)' % m, a * m)
    pg += ['q = bi_divs(0, a, %d)' % m]
    emit('q', a // m); pg.append('print(bi_rem(q))'); want.append(str(a % m))
    pg.append('print(bi_cmp(a, b))'); want.append(str((a > b) - (a < b)))
    pg.append('print(bi_bits(a))'); want.append(str(a.bit_length()))
    pg.append('print(bi_len(a))'); want.append(str((a.bit_length() + 63) // 64))
    pg.append('print(bi_low(a))'); want.append(str(a & (2**64 - 1)) if (a & (2**64 - 1)) < 2**63 else str((a & (2**64 - 1)) - 2**64))
# เลื่อนบิต + หารเลขใหญ่ด้วยเลขใหญ่ (ใช้ตัวแปรผลลัพธ์ซ้ำเพื่อไม่ให้อารีนาเต็ม)
pg += ['pub s_ = bi_new(40)', 'pub d_ = bi_new(40)', 'pub m_ = bi_new(40)', 'pub x_ = 0', 'pub y_ = 0']
for k in range(40):
    a = rnd_big(); b = rnd_big() >> random.choice([0, 0, 50, 90]) or 1
    sh = random.choice([0, 1, 5, 63, 64, 65, 100, 128, 200, 300])
    pg += ['x_ = bi_from_str("%d")' % a, 'y_ = bi_from_str("%d")' % b]
    pg += ['s_ = bi_shl(s_, x_, %d)' % sh]; emit('s_', a << sh)
    pg += ['s_ = bi_shr(s_, x_, %d)' % sh]; emit('s_', a >> sh)
    pg += ['d_ = bi_div(d_, x_, y_)']; emit('d_', a // b)
    pg += ['m_ = bi_mod(m_, x_, y_)']; emit('m_', a % b)
    pg += ['x_ = bi_mod(x_, x_, y_)']; emit('x_', a % b)          # r = a (alias)
pg += ['print(bi_div(0, x_, bi_set(0, 0)))']; want.append('0')
pg += ['print(bi_mod(0, x_, bi_set(0, 0)))']; want.append('0')
# a < b : bi_sub ได้ 0 (ไม่มีเลข)
pg += ['pub s1 = bi_from_str("5")', 'pub s2 = bi_from_str("7")', 'print(bi_sub(0, s1, s2))']; want.append('0')
pg += ['print(bi_divs(0, s1, 0))']; want.append('0')
# โตเองในลูป: ทบ 2 ทีละครั้ง 5000 ครั้ง (ที่อยู่เปลี่ยนเองเมื่อเต็ม)  และ 300!  และ fibonacci 3000
pg += ['pub p = bi_set(0, 1)', 'pub i = 0', 'while i < 5000 {', '  p = bi_add(p, p, p)', '  i = i + 1', '}']
emit('p', 2**5000)
pg += ['pub f = bi_set(0, 1)', 'pub j = 2', 'while j <= 300 {', '  f = bi_muls(f, f, j)', '  j = j + 1', '}']
import math; emit('f', math.factorial(300))
pg += ['pub fa = bi_set(0, 0)', 'pub fb = bi_set(0, 1)', 'pub ft = bi_new(1)', 'pub k = 0', 'while k < 3000 {',
       '  ft = bi_add(ft, fa, fb)', '  fa = fb', '  fb = ft', '  ft = fa', '  k = k + 1', '}']
fa, fb = 0, 1
for _ in range(3000): fa, fb = fb, fa + fb
emit('fa', fa)
# สตริงยาว 3000 หลัก <-> เลข (ไป-กลับ)
big = random.getrandbits(9900)
pg += ['pub bs = bi_from_str("%d")' % big]; emit('bs', big)
pg += ['pub bm = bi_mul(0, bs, bs)']; emit('bm', big * big)
src = '\n'.join(pg) + '\n'
T = tempfile.mkdtemp()
open(T + '/b.axis', 'w').write(src)
q = subprocess.run([ENG, '-S', T + '/b.axis'], capture_output=True, text=True, env=env, cwd=R)
chk('program with in:big compiles (%d lines)' % len(pg), q.returncode == 0, q.stderr[:300])
open(T + '/b.asm', 'w').write(q.stdout)
subprocess.run([FG, '-i', 'TARGET=2', '-i', 'ARCH=0', T + '/b.asm', T + '/b'], capture_output=True, text=True, env=env)
os.chmod(T + '/b', 0o755)
r = subprocess.run([T + '/b'], capture_output=True, text=True)
got = r.stdout.split('\n')
if got and got[-1] == '': got.pop()
chk('program ran (exit %d) and printed %d lines (want %d)' % (r.returncode, len(got), len(want)), r.returncode == 0 and len(got) == len(want), r.stdout[-200:] + r.stderr[-200:])
bads = [(i, g[:60], w[:60]) for i, (g, w) in enumerate(zip(got, want)) if g != w]
chk('every big result equals Python int arithmetic (%d values)' % len(want), not bads, str(bads[:3]))
# the shipped example (power, gcd, factorial, fibonacci, pi) must print exactly the Python values
ex = R + '/payload/examples/bigint_numbers.axis'
q = subprocess.run([ENG, '-S', ex], capture_output=True, text=True, env=env, cwd=R)
open(T + '/x.asm', 'w').write(q.stdout)
subprocess.run([FG, '-i', 'TARGET=2', '-i', 'ARCH=0', T + '/x.asm', T + '/x'], capture_output=True, text=True, env=env); os.chmod(T + '/x', 0o755)
xo = subprocess.run([T + '/x'], capture_output=True, text=True).stdout.strip().split('\n')
def atan_inv(x, one):
    s_ = 0; p = one // x; k = 0; sg = 1
    while p: s_ += sg * (p // (2 * k + 1)); p //= x * x; sg = -sg; k += 1
    return s_
pi = (16 * atan_inv(5, 10**210) - 4 * atan_inv(239, 10**210)) // 10**10
a_, b_ = 0, 1
for _ in range(300): a_, b_ = b_, a_ + b_
exp = ['2^1000 = %d' % 2**1000, '30! = %d' % math.factorial(30), 'fib(300) = %d' % a_,
       'gcd(2^200 * 3^50, 6^120) = %d' % math.gcd(2**200 * 3**50, 6**120), 'pi = %d  (that is 3.14159... : the first digit is the 3)' % pi]
chk('example bigint_numbers.axis prints the exact Python values', xo == exp, str(xo)[:200])
print('FAILED' if bad else 'all ok'); sys.exit(1 if bad else 0)
