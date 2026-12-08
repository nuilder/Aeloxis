#!/usr/bin/env python3
# in:file : pub NAME = load("path") builds several files together (Linux run) ; IDE check (axcheck) maps errors to (file, line)
import subprocess,os,sys,tempfile
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CORE=R+'/aeloxisc'; FG=R+'/tc/fasmg.x64'; env=dict(os.environ,INCLUDE=R+'/tc/include',AX_INC=R+'/inc'); fails=0
AXC='/tmp/axcheck'
import os as _o, subprocess as _s
if not _o.path.exists(AXC):
    _R=_o.path.dirname(_o.path.dirname(_o.path.abspath(__file__)))
    _s.check_call(['gcc','-w','-O1','-o',AXC,_R+'/c/ide/axcheck_cli.c','-I',_R+'/c','-I',_R+'/c/ide'])
def check(n,ok,i=''):
    global fails; print(('OK   ' if ok else 'FAIL ')+n+('' if ok else '  '+str(i)))
    if not ok: fails+=1
def proj(files):
    d=tempfile.mkdtemp()
    for n,t in files.items():
        os.makedirs(os.path.dirname(d+'/'+n),exist_ok=True); open(d+'/'+n,'w').write(t)
    return d
def build_run(d,main='main.axis',cwd=None):
    c=subprocess.run([CORE,'-S',d+'/'+main],capture_output=True,text=True,cwd=cwd)
    if c.returncode: return None,c.stderr
    open(d+'/a.asm','w').write(c.stdout)
    q=subprocess.run([FG,'-i','TARGET=2','-i','ARCH=0','-i','KIND=2',d+'/a.asm',d+'/a.bin'],capture_output=True,text=True,env=env)
    if q.returncode: return None,(q.stdout+q.stderr)[-300:]
    os.chmod(d+'/a.bin',0o755); return subprocess.run([d+'/a.bin'],capture_output=True,timeout=10).stdout,''
UTIL='in:os\npub base = 100\nscr step = 2\nfunction add(a, b) {\n    return a + b + self.base\n}\nfunction bump() {\n    self.base = self.base + self.step\n    return self.base\n}\n'
d=proj({'lib/util.axis':UTIL,'main.axis':'in:os\nin:file\npub u = load("lib/util.axis")\nprint(u|add(1, 2))\nprint(u|bump())\nprint(u.base)\n'})
o,e=build_run(d); check('load: functions + fields of the loaded file',o is not None and o.split()==[b'103',b'102',b'102'],(o,e))
o,e=build_run(d,cwd='/'); check('load: relative to the main file, not to the cwd',o is not None and o.split()==[b'103',b'102',b'102'],(o,e))
d=proj({'util.axis':UTIL,'main.axis':'in:os\nin:file\npub a = load("util.axis")\npub b = load("util.axis")\nprint(a|bump())\nprint(b|bump())\nprint(a|bump())\n'})
o,e=build_run(d); check('load: two loads are independent copies',o is not None and o.split()==[b'102',b'102',b'104'],(o,e))
d=proj({'main.axis':'in:os\nin:file\npub a = load("nope.axis")\n'})
o,e=build_run(d); check('load: missing file is an error',o is None and 'cannot open the file' in e,(o,e))
d=proj({'u.axis':UTIL,'main.axis':'in:os\npub a = load("u.axis")\n'})
o,e=build_run(d); check('load: needs in:file',o is None and 'in:file' in e,(o,e))
d=proj({'u.axis':UTIL})
d2=proj({'main.axis':'in:os\nin:file\npub a = load("'+d+'/u.axis")\nprint(a|add(1, 1))\n'})
o,e=build_run(d2); check('load: a full path works',o is not None and o.split()==[b'102'],(o,e))
d3=proj({'sub/x.axis':'in:os\nin:file\npub a = load("../u.axis")\nprint(a|add(2, 2))\n','u.axis':UTIL})
o,e=build_run(d3,main='sub/x.axis'); check('load: ".." goes up a folder',o is not None and o.split()==[b'104'],(o,e))
d=proj({'c.axis':'pub b = load("c.axis")\n','main.axis':'in:os\nin:file\npub a = load("c.axis")\n'})
o,e=build_run(d); check('load: a loaded file cannot load (no cycles)',o is None and 'cannot use load' in e,(o,e))
d=proj({'u.axis':'in:os\nin:file\npub v = 7\n','main.axis':'in:os\nin:file\npub a = load("u.axis")\nprint(a.v)\n'})
o,e=build_run(d); check('load: in: lines of the loaded file are ignored',o is not None and o.split()==[b'7'],(o,e))
# IDE check (needs /tmp/axcheck built from c/ide/axcheck_cli.c)
def ide(d,main='main.axis'):
    return subprocess.run([AXC,d+'/'+main],capture_output=True,text=True,env=env).stdout
d=proj({'u.axis':'in:os\npub a = 1\nprint(a)\n','main.axis':'in:os\nin:file\npub x = load("u.axis")\n'})
o,e=build_run(d); check('load: a statement in a loaded file says what a loaded file may hold',o is None and 'can only contain declarations' in e and 'u.axis' in e,(o,e))
check('ide: a statement in a loaded file says what a loaded file may hold',"can only contain pub / scr / con / function" in ide(d),ide(d))
d=proj({'lib/util.axis':UTIL,'main.axis':'in:os\nin:file\npub u = load("lib/util.axis")\nprint(u|add(1, 2))\n'})
check('ide: loaded file passes',ide(d)=='',ide(d))
d=proj({'lib/bad.axis':'in:os\npub q = 1\nfunction oops() {\n    return zzz + 1\n}\n','main.axis':'in:os\nin:file\nscr x = 1\npub b = load("lib/bad.axis")\nprint(b|oops())\nprint(nope)\n'})
r=ide(d); check('ide: error inside the loaded file names file and line',"[lib/bad.axis:4]" in r and 'error line 4' in r,r)
check('ide: error after the load keeps the main-file line',"error line 6: 'nope'" in r,r)
d=proj({'u.axis':UTIL,'main.axis':'in:os\npub a = load("u.axis")\n'})
check('ide: load without in:file',"in:file" in ide(d),ide(d))
d=proj({'main.axis':'in:os\nin:file\npub id1 = load\n'})
check('ide: unfinished load says what to write',"load(" in ide(d) and 'not complete' in ide(d),ide(d))
d=proj({'app/sub/main.axis':'in:os\nin:file\npub xa = main:pre:pre:shared:util('+"'axis'"+')\npub xb = main:loc('+"'axis'"+')\npub xc = main:loc\nprint(xa|add(1, 2))\nprint(xb|bump())\nprint(xc|add(0, 0))\n','shared/util.axis':UTIL,'app/sub/loc.axis':UTIL})
o,e=build_run(d,main='app/sub/main.axis'); check('main:pre:pre:folder:file(axis) builds and runs',o is not None and o.split()==[b'103',b'102',b'100'],(o,e))
check('ide: main:pre:... passes the check',ide(d,'app/sub/main.axis')=='',ide(d,'app/sub/main.axis'))
d=proj({'main.axis':'in:os\nin:file\npub x = main:nothere('+"'axis'"+')\n'})
o,e=build_run(d); check('main: missing file is an error',o is None and 'cannot open the file' in e,(o,e))
d=proj({'u.axis':UTIL,'main.axis':'in:os\npub x = main:u('+"'axis'"+')\n'})
o,e=build_run(d); check('main: needs in:file',o is None and 'in:file' in e,(o,e))
def mctx(l): return subprocess.run([AXC,'--mainctx',l],capture_output=True,text=True,env=env).stdout.strip()
check('ide popup: after main:',mctx('pub a = main:')=='rel= word= inparen=0',mctx('pub a = main:'))
check('ide popup: after main:pre:sub:lo',mctx('pub a = main:pre:sub:lo')=='rel=../sub/ word=lo inparen=0')
check('ide popup: inside the extension parens',mctx("pub a = main:x(")=='rel= word= inparen=1' or mctx("pub a = main:x(").endswith('inparen=1'))
check('ide popup: not after a finished line',mctx("pub a = main:x('axis')")=='none')
d=proj({'lib/bad.axis':'in:os\npub q = 1\nfunction oops() {\n    return zzz + 1\n}\n','main.axis':'in:os\nin:file\nscr x = 1\npub b = load("lib/bad.axis")\nprint(b|oops())\nprint(nope)\n'})
o,e=build_run(d); check('build error inside a loaded file names the file and its own line',o is None and 'error line 4 (lib/bad.axis)' in e,(o,e))
d=proj({'lib/bad.axis':'in:os\npub q = 1\nfunction oops() {\n    return 1\n}\n','main.axis':'in:os\nin:file\nscr x = 1\npub b = load("lib/bad.axis")\nprint(b|oops())\nprint(nope)\n'})
o,e=build_run(d); check('build error after a load keeps the main-file line',o is None and "error line 6: 'nope'" in e and '(' not in e.split(':')[0],(o,e))
d=proj({'lib/syn.axis':'in:os\npub q = 1\nfunction f() {\n    return (1 +\n}\n','main.axis':'in:os\nin:file\nscr x = 1\npub b = load("lib/syn.axis")\n'})
o,e=build_run(d); check('parse error inside a loaded file names the file',o is None and '(lib/syn.axis)' in e,(o,e))
EX=R+'/payload/examples'
c=subprocess.run([CORE,'-S',EX+'/load_files.axis'],capture_output=True,text=True)
open('/tmp/_lf.asm','w').write(c.stdout)
subprocess.run([FG,'-i','TARGET=2','-i','ARCH=0','-i','KIND=2','/tmp/_lf.asm','/tmp/_lf.bin'],capture_output=True,env=env); os.chmod('/tmp/_lf.bin',0o755)
check('example load_files.axis prints 10 15 5 15 15',subprocess.run(['/tmp/_lf.bin'],capture_output=True).stdout.split()==[b'10',b'15',b'5',b'15',b'15'])
d=proj({'u.axis':UTIL,'main.axis':'in:os\nin:file\npub a = load("u.axis")   # trailing comment\npub b = main:u('+"'axis'"+')   # comment too\nprint(a|add(1, 1))\nprint(b|add(2, 2))\n'})
o,e=build_run(d); check('load / main: lines may end with a # comment',o is not None and o.split()==[b'102',b'104'],(o,e))
check('ide: the example and its library file both pass the check',subprocess.run([AXC,EX+'/load_files.axis'],capture_output=True,text=True,env=env).stdout=='' and subprocess.run([AXC,EX+'/lib/counter.axis'],capture_output=True,text=True,env=env).stdout=='')
print('failures',fails); sys.exit(1 if fails else 0)
