#!/usr/bin/env python3
# examine pass: hot loops get their test moved to the bottom (loop inversion); same results; in:noexam / in:noopt switch it off
import os, subprocess, tempfile
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
env = dict(os.environ, INCLUDE=R + '/tc/include')
D = tempfile.mkdtemp(); fails = 0
def chk(name, ok, info=''):
    global fails
    print(('OK   ' if ok else 'FAIL ') + name + ('' if ok else '  ' + str(info))); fails += 0 if ok else 1
BODY = ("scr n = 1\nscr best = 0\nwhile n < 3000:\n{\n  scr x = n\n  scr s = 0\n  while x != 1:\n  {\n    if band(x, 1) == 0: {\n      x = shr(x, 1)\n    }\n    else: {\n      x = (x * 3) + 1\n    }\n    if s > 1000: {\n      break\n    }\n    s = s + 1\n  }\n  if s > best: {\n    best = s\n  }\n  n = n + 1\n}\nprint(best)\n").replace(":\n{", ": {")
def build(head):
    open(D + '/m.axis', 'w').write(head + BODY)
    c = subprocess.run([R + '/aeloxisc', '-S', D + '/m.axis'], capture_output=True, text=True, cwd=D)
    if c.returncode: return None, c.stderr, ''
    open(D + '/m.asm', 'w').write(c.stdout)
    subprocess.run([R + '/tc/fasmg.x64', '-i', 'TARGET=2', '-i', 'ARCH=0', D + '/m.asm', D + '/m'], capture_output=True, env=env)
    os.chmod(D + '/m', 0o755)
    return subprocess.run([D + '/m'], capture_output=True, text=True).stdout.split(), c.stderr, c.stdout
o1, e1, a1 = build('in:os\nin:examine\n')
o2, e2, a2 = build('in:os\nin:noexam\n')
o3, e3, a3 = build('in:os\nin:noopt\n')
chk('same result with and without examine', o1 is not None and o1 == o2 == o3, (o1, o2, o3))
chk('report names the loops', 'examine: 2 loop(s), 1 inverted' in e1 and 'depth 2' in e1, e1)
chk('inverted loops get a body label', 'L2b:' in a1 or 'L1b:' in a1 or 'b:\n' in a1, '')
chk('in:noexam leaves the loops alone', e2 == '' and 'b:\n' not in a2.replace('ir_', ''), e2)
chk('in:noopt leaves the loops alone', e3 == '', e3)
raise SystemExit(1 if fails else 0)
