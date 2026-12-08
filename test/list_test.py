#!/usr/bin/env python3
# lists: scr a = {}  a:[i] = v (create/overwrite)  a[i] (read/write existing, bounds-checked)  send(a:[i], v)  list_len / list_new
import subprocess,os,tempfile
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CORE=R+'/aeloxisc'; FG=R+'/tc/fasmg.x64'; env=dict(os.environ,INCLUDE=R+'/tc/include'); fails=0
def run(src,flag='-S'):
    d=tempfile.mkdtemp(); open(d+'/a.axis','w').write(src)
    c=subprocess.run([CORE,flag,d+'/a.axis'],capture_output=True,text=True)
    if c.returncode: return None,c.stderr
    open(d+'/a.asm','w').write(c.stdout)
    q=subprocess.run([FG,'-i','TARGET=2','-i','ARCH=0','-i','KIND=2',d+'/a.asm',d+'/a.elf'],capture_output=True,text=True,env=env)
    if q.returncode: return None,(q.stdout+q.stderr)[-300:]
    os.chmod(d+'/a.elf',0o755); r=subprocess.run([d+'/a.elf'],capture_output=True,text=True,timeout=20); return r.stdout.split('\n')+[r.stderr.strip()],''
def check(n,ok,i=''):
    global fails; print(('OK   ' if ok else 'FAIL ')+n+('' if ok else '  '+str(i)))
    if not ok: fails+=1
def t(n,src,exp):
    o,e=run(src); check(n,o is not None and o[:len(exp)]==exp,(o,e))
    o2,e2=run(src,'-X'); check(n+' (-X same)',o==o2,(o2,e2))
t('create, overwrite, read, length','in:os\nscr a = {}\na:[0] = 4\na:[2] = 9\na[0] = 5\nsend(a:[1], 7)\nprint(a[0], a[1], a[2], list_len(a))\n',['5 7 9 3'])
t('member list in a group','in:os\npub g = {\n\titems = {}\n\tn = 4\n}\ng.items:[0] = 11\nprint(g.items[0], g.n)\n',['11 4'])
t('list in a function, returned','in:os\nfunction mk() {\n\tscr l = {}\n\tl:[0] = 3\n\tl:[1] = 4\n\treturn l\n}\npub r = mk()\nprint(r[0] + r[1])\n',['7'])
t('reading a slot that does not exist is nl (0)','in:os\nscr a = {}\na:[1] = 1\nprint(a[5], a[0 - 1], a[1])\n',['0 0 1'])
t('writing a[i] before it exists stops','in:os\nscr a = {}\na[0] = 1\n',['','aeloxis: index out of range (check)'])
t('list_new with a size','in:os\nscr a = list_new(4)\na:[3] = 1\nprint(list_len(a))\na:[4] = 1\n',['4','','aeloxis: index out of range (check)'])
t('do.all fills a list','in:os\nin:cpu\nin:hw\nscr l = {}\nhardware:cpu:core:do.all: {\n\tscr c: core_id()\n\tl:[c] = c + 1\n}\nprint(l[0])\n',['1'])
t('enum: pub con group counts up, explicit values continue','in:os\npub con Color = {red, green, blue = 10, white}\npub con Mode = {off, on}\nprint(Color.red, Color.green, Color.blue, Color.white, Mode.off, Mode.on)\n',['0 1 10 11 0 1'])
t('plain group without con stays 0','in:os\npub g = {a, b}\nprint(g.a, g.b)\n',['0 0'])
o,e=run('in:os\npub con Color = {red, green}\nColor.red = 3\n'); check('enum members are read only',o is None and 'constant' in e,(o,e))
t('enum names in single quotes','in:os\npub con Color = {red, green, blue = 10}\nfunction f(c) {\n\treturn c + 1\n}\nprint(\'green\', \'Color.blue\', f(\'blue\'))\nIf \'green\' == Color.green {\n\tprint("same")\n}\n',['1 10 11','same'])
o,e=run('in:os\npub con A = {x}\npub con B = {x}\nprint(\'x\')\n'); check('ambiguous enum name is refused',o is None and 'more than one group' in e,(o,e))
t('nl / not / and / or on missing slots','in:os\npub id1 = {\n\twork = {}\n}\nscr a = 3\nid1.work:[1] = 5\nif not id1.work[a] {\n\tprint("absent")\n}\nif id1.work[a] == nl {\n\tprint("nl")\n}\nif id1.work[1] and not id1.work[7] {\n\tprint("both")\n}\nif id1.work[7] or id1.work[1] {\n\tprint("or")\n}\nprint(list_has(id1.work, 1), list_has(id1.work, 3), list_has(id1.work, 0 - 1))\n',['absent','nl','both','or','1 0 0'])
t('list_push / list_pop / list_clear / list_cap','in:os\nscr w = {}\nscr i = list_push(w, 7)\nscr j = list_push(w, 8)\nprint(i, j, list_len(w), list_cap(w))\nprint(list_pop(w), list_len(w), list_pop(w), list_pop(w), list_len(w))\nlist_push(w, 9)\nlist_clear(w)\nprint(list_len(w), w[0])\n',['0 1 2 256','8 1 7 0 0','0 0'])
t('pop and push on a full list stop','in:os\nscr w = list_new(2)\nlist_push(w, 1)\nlist_push(w, 2)\nlist_push(w, 3)\n',['','aeloxis: index out of range (check)'])
raise SystemExit(print('failures',fails) or fails)
