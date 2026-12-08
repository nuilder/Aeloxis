#!/usr/bin/env python3
# plain include:  load("file")  /  main:dir:file('axis')  as a statement (no  pub NAME = ) : the file's lines are placed right there
import os, subprocess, tempfile
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
env = dict(os.environ, INCLUDE=R + '/tc/include')
D = tempfile.mkdtemp(); os.makedirs(D + '/lib')
fails = 0
def chk(name, ok, info=''):
    global fails
    print(('OK   ' if ok else 'FAIL ') + name + ('' if ok else '  ' + str(info)))
    fails += 0 if ok else 1
def w(p, t): open(D + '/' + p, 'w').write(t)
def run(src):
    w('m.axis', src)
    c = subprocess.run([R + '/aeloxisc', '-S', D + '/m.axis'], capture_output=True, text=True, cwd=D)
    if c.returncode: return None, c.stderr
    w('m.asm', c.stdout)
    subprocess.run([R + '/tc/fasmg.x64', '-i', 'TARGET=2', '-i', 'ARCH=0', D + '/m.asm', D + '/m'], capture_output=True, env=env)
    os.chmod(D + '/m', 0o755)
    return subprocess.run([D + '/m'], capture_output=True, text=True).stdout.split(), ''
w('lib/a.axis', 'in:os\nscr n = 41\nprint(n)\nfunction twice(x): {\n    return x * 2\n}\n')
o, e = run("in:os\nin:file\nload(\"lib/a.axis\")\nprint(twice(n))\n")
chk('load("x") as a statement includes the lines in place (names are global, code runs there)', o == ['41', '82'], (o, e))
o, e = run("in:os\nin:file\nmain:lib:a('axis')\nprint(n + 1)\n")
chk("main:lib:a('axis') as a statement", o == ['41', '42'], (o, e))
w('lib/g.axis', 'pub id1: {\n    pub allcore = {}\n}\nfunction id1|work(a): {\n    return a + 1\n}\nid1.allcore: 5\n')
o, e = run("in:os\nin:file\nmain:lib:g\nprint(id1.allcore)\nprint(id1|work(1))\n")
chk('an included file may hold groups, methods and statements', o == ['5', '2'], (o, e))
w('lib/u.axis', 'pub n = 41\n')
o, e = run("in:os\nin:file\npub q = load(\"lib/u.axis\")\nprint(q.n)\nscr loadx = 3\nprint(loadx)\n")
chk('pub NAME = load(...) still builds a group; names starting with load are normal', o == ['41', '3'], (o, e))
w('lib/bad.axis', 'scr a = 1\nprint(zzz)\n')
o, e = run("in:os\nin:file\nprint(1)\nload(\"lib/bad.axis\")\n")
chk('an error inside an included file names the file and its own line', o is None and "error line 2 (lib/bad.axis)" in e, (o, e))
o, e = run("in:os\nin:file\nload(\"lib/none.axis\")\n")
chk('missing file is reported', o is None and 'cannot open' in e, (o, e))
o, e = run("in:os\nload(\"lib/a.axis\")\n")
chk('needs in:file', o is None and 'in:file' in e, (o, e))
print('failures', fails); raise SystemExit(1 if fails else 0)
