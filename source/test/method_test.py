#!/usr/bin/env python3
# group methods (Lua style  you:method  written  you|method), groups, optional ':' before blocks, machine-code literals still fine
import subprocess,os,sys,tempfile
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CORE=R+'/aeloxisc'; FG=R+'/tc/fasmg.x64'; env=dict(os.environ,INCLUDE=R+'/tc/include'); fails=0
def run(src):
    d=tempfile.mkdtemp(); open(d+'/a.axis','w').write(src)
    c=subprocess.run([CORE,'-S',d+'/a.axis'],capture_output=True,text=True)
    if c.returncode: return None,c.stderr
    open(d+'/a.asm','w').write(c.stdout)
    q=subprocess.run([FG,'-i','TARGET=2','-i','ARCH=0','-i','KIND=2',d+'/a.asm',d+'/a.elf'],capture_output=True,text=True,env=env)
    if q.returncode: return None,(q.stdout+q.stderr)[-300:]
    os.chmod(d+'/a.elf',0o755); r=subprocess.run([d+'/a.elf'],capture_output=True,text=True,timeout=10); return r.stdout.split(),''
def check(n,ok,i=''):
    global fails; print(('OK   ' if ok else 'FAIL ')+n+('' if ok else '  '+str(i)))
    if not ok: fails+=1
G='in:os\npub you = {You, Urh}\nyou.You = 37836\nyou.Urh = 7865\n'
o,e=run(G+'function you|uoy(k) {\n  self.Urh = self.Urh + k\n  return self.You + self.Urh\n}\nprint(you|uoy(5))\nprint(you.Urh)\nprint(|0x48|)\n')
check('you|method with self, group fields, |0x48| literal',o==['45706','7870','72'],(o,e))
o,e=run(G+'function you|a(): {\n  return self.You\n}\nfunction you|b() {\n  return you|a() + 1\n}\nprint(you|b())\n')
check('two methods, one calls the other, with and without colon',o==['37837'],(o,e))
o,e=run('in:os\npub g = {x}\npub h = {x}\ng.x = 1\nh.x = 2\nfunction g|f() {\n  return self.x\n}\nfunction h|f() {\n  return self.x\n}\nprint(g|f())\nprint(h|f())\n')
check('same method name on two groups, self follows the group',o==['1','2'],(o,e))
o,e=run('in:os\nIf 1 == 1 {\n  print(7)\n} else {\n  print(8)\n}\nscr i = 0\nwhile i < 2 {\n  i++\n}\nprint(i)\n')
check('block without ":"',o==['7','2'],(o,e))
o,e=run(G+'function you|a() {\n  return self.Nope\n}\n'); check('unknown member through self is refused',o is None and 'self.Nope' in e.replace('you.Nope','self.Nope') or (o is None and 'Nope' in e),(o,e))
o,e=run('in:os\npub you = {\n  You = 37836\n  Urh = 7865\n  Z\n}\nprint(you.You)\nprint(you.Urh + 1)\nprint(you.Z)\n')
check('group members with values, one per line (like a Lua table)',o==['37836','7866','0'],(o,e))
o,e=run('in:os\nscr base = 10\npub p = {x = base * 2, y = p.x + 1, z,}\nprint(p.x)\nprint(p.y)\nprint(p.z)\n')
check('group members with values, commas, expressions, trailing comma',o==['20','21','0'],(o,e))
o,e=run('in:os\nin:math\npub id1 = {\n\tid2 = 2\n}\nprint(id1.id2)\n')
check('the one-member group from the bug report',o==['2'],(o,e))
o,e=run('in:os\npub i2\nprint(i2)\ni2 = 5\nprint(i2)\npub a, b\nscr c int\nprint(a + b + c)\n')
check('pub / scr without a value start at 0',o==['0','5','0'],(o,e))
o,e=run('in:os\npub mob = {Id1 = 46, Id2 = 89}\nfunction mob.fiut(a) {\n  return a * 2\n}\nfunction mob|fiut() {\n  return self.Id1 + self.Id2\n}\nprint(mob.fiut(21))\nprint(mob|fiut())\n')
check('g.f is a plain function, g|f is the method with self; both names can exist',o==['42','135'],(o,e))
o,e=run('in:os\npub g = {a = 1}\nfunction g.f() {\n  return self.a\n}\nprint(g.f())\n')
check('self is not available in a g.f function',o is None and 'self.a' in e,(o,e))
o,e=run('in:os\npub id1 = {}\npub id1.score = 10\nfunction id1|bump(k) {\n  self.score = self.score + k\n  return self.score\n}\nfunction id1.twice(x) {\n  return x * 2\n}\nprint(id1|bump(5))\nprint(id1.twice(21))\nprint(id1.score)\n')
check('empty group {} grows later: pub id1.score, methods and functions',o==['15','42','15'],(o,e))
_d=tempfile.mkdtemp(); open(_d+'/g.axis','w').write('in:os\nmob = {\n  Id1 = 46\n}\n')
b=subprocess.run([CORE,'-S',_d+'/g.axis'],capture_output=True,text=True)
check('a group without pub/scr/con gives a clear message',b.returncode!=0 and 'pub name' in b.stderr,b.stderr)
print('failures',fails); sys.exit(1 if fails else 0)

o,e=run('in:os\npub counter = {\n\tpub count = 10\n\tscr step = 2\n\tfunction bump() {\n\t\tself.count = self.count + self.step\n\t\treturn self.count\n\t}\n\tfunction add(k) {\n\t\tself.count = self.count + k\n\t\treturn self.count\n\t}\n}\nprint(counter|bump())\nprint(counter|add(5))\nprint(counter.count)\npub tools = {\n\tfunction twice(x) {\n\t\treturn x * 2\n\t}\n}\nprint(tools|twice(21))\npub mixed = { a = 1, function get() { return self.a }, b = 2 }\nprint(mixed|get(), mixed.b)\n')
check('Java style: pub / scr fields and function methods inside the { } of a group',o==['12','17','17','42','1','2'],(o,e))
