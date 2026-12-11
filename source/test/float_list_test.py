# Lists that hold floats: l[i] reads a float, int values stored into such a list become floats, int lists are unchanged.
import subprocess, os, sys, tempfile
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
env = dict(os.environ, INCLUDE=R + '/tc/include'); bad = 0; d = tempfile.mkdtemp()
T = [
 ('float list', 'in:os\nscr l = {}\nl:[0] = 2.5\nl:[1] = 4\nprint(l[0])\nprint(l[1])\nscr x float = l[0]\nprint(x + 1.0)\nprint((l[0] * l[1]) + 0.5)\nl[1] = 3\nprint(l[1] * 2)\nl:[2] = l[0] + l[1]\nprint(l[2])\n', '2.5\n4.0\n3.5\n10.5\n6.0\n5.5\n'),
 ('int list unchanged', 'in:os\nscr a = {}\nfor (i:0,9,i++): {\n  a:[i] = i\n}\nprint(a[3] + 1)\nprint(a[9])\n', '4\n9\n'),
 ('float sum loop', 'in:os\nscr w = {}\nfor (i:0,9,i++): {\n  w:[i] = i * 0.5\n}\nscr s float = 0.0\nfor (i:0,9,i++): {\n  s = s + w[i]\n}\nprint(s)\n', '22.5\n'),
]
for n, s, want in T:
    open(d + '/t.axis', 'w').write(s)
    a = subprocess.run([R + '/aeloxisc', '-S', d + '/t.axis'], capture_output=True)
    open(d + '/t.asm', 'wb').write(a.stdout)
    r = subprocess.run([R + '/tc/fasmg.x64', '-i', 'TARGET=2', d + '/t.asm', d + '/t'], capture_output=True, env=env)
    if r.returncode: print('FAIL %s: does not build %s' % (n, a.stderr.decode()[:100])); bad += 1; continue
    os.chmod(d + '/t', 0o755); got = subprocess.run([d + '/t'], capture_output=True).stdout.decode()
    if got != want: print('FAIL %s: got %r want %r' % (n, got, want)); bad += 1
print('float_list: ' + ('all passed' if not bad else '%d FAILED' % bad)); sys.exit(1 if bad else 0)
