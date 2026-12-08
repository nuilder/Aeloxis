#!/usr/bin/env python3
# v1.0.1 fixes: file_append, out_bytes with a negative length, .o -> .so loads without -z noexecstack, float function parameters.
import os, subprocess, sys, tempfile
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
env = dict(os.environ, INCLUDE=R + '/tc/include'); D = tempfile.mkdtemp(); bad = 0
def build(src, target='2'):
    open(D + '/a.axis', 'w').write(src)
    s = subprocess.run([R + '/aeloxisc', '-S', D + '/a.axis'], capture_output=True, text=True, env=env, cwd=R)
    if s.returncode: return None, s.stderr
    open(D + '/a.asm', 'w').write(s.stdout)
    a = subprocess.run([R + '/tc/fasmg.x64', '-i', 'TARGET=' + target, D + '/a.asm', D + '/a.out'], capture_output=True, text=True, env=env, cwd=R)
    if a.returncode: return None, a.stdout + a.stderr
    os.chmod(D + '/a.out', 0o755); return D + '/a.out', ''
def check(name, ok, extra=''):
    global bad
    print(('PASS ' if ok else 'FAIL ') + name, extra if not ok else ''); bad += 0 if ok else 1
f = D + '/t.txt'
exe, e = build('in:os\nin:io\nscr p = alloc(16)\npoke(p, 0, 65)\nfile_write("%s", p, 1)\nprint(file_append("%s", p, 1))\n' % (f, f))
r = subprocess.run([exe], capture_output=True, text=True) if exe else None
check('file_append', exe and r.stdout.strip() == '1' and open(f).read() == 'AA', e)
exe, e = build('in:os\nin:io\nscr p = alloc(16)\nout_bytes(p, 0 - 1)\nout_bytes(p, 0)\nprints("ok")\n')
r = subprocess.run([exe], capture_output=True) if exe else None
check('out_bytes negative length writes nothing', exe and r.stdout == b'ok', e)
exe, e = build('in:py\nfunction add(a, b): {\n  return a + b\n}\n', '5')
if exe:
    so = D + '/a.so'
    l = subprocess.run(['gcc', '-shared', '-o', so, exe], capture_output=True, text=True)
    r = subprocess.run([sys.executable, '-c', 'import ctypes; ctypes.CDLL("%s"); print("ok")' % so], capture_output=True, text=True)
    check('.so from .o loads without -z noexecstack', l.returncode == 0 and r.stdout.strip() == 'ok', l.stderr + r.stderr)
else: check('.so build', False, e)
exe, e = build('in:os\nfunction half(x float) float: {\n  return x / 2.0\n}\nprint(half(5))\nscr y float = 3.0\nprint(half(y))\n')
r = subprocess.run([exe], capture_output=True, text=True) if exe else None
check('float parameter', exe and r.stdout.split() == ['2.5', '1.5'], e)
sys.exit(1 if bad else 0)
