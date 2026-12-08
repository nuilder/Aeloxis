#!/usr/bin/env python3
# in:io (input/output/files/OS command) and in:ui (ANSI text screens) on Linux; Windows builds are only ASSEMBLED here
import subprocess,os,sys,tempfile
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CORE=R+'/aeloxisc'; FG=R+'/tc/fasmg.x64'; env=dict(os.environ,INCLUDE=R+'/tc/include'); fails=0
def build(src,tgt):
    d=tempfile.mkdtemp(); open(d+'/a.axis','w').write(src)
    c=subprocess.run([CORE,'-S',d+'/a.axis'],capture_output=True,text=True)
    if c.returncode: return None,c.stderr
    open(d+'/a.asm','w').write(c.stdout)
    q=subprocess.run([FG,'-i','TARGET=%d'%tgt,'-i','ARCH=0','-i','KIND=2',d+'/a.asm',d+'/a.bin'],capture_output=True,text=True,env=env)
    if q.returncode: return None,(q.stdout+q.stderr)[-300:]
    os.chmod(d+'/a.bin',0o755); return d+'/a.bin',''
def run(src,inp=b''):
    b,e=build(src,2)
    if not b: return None,e
    return subprocess.run([b],input=inp,capture_output=True,timeout=10).stdout,''
def check(n,ok,i=''):
    global fails; print(('OK   ' if ok else 'FAIL ')+n+('' if ok else '  '+str(i)))
    if not ok: fails+=1
IO='''in: os
in: io
scr buf = alloc(256)
scr n = input_num()
print(n + 1)
scr l = input_line(buf, 256)
print(l)
out_bytes(buf, l)
put_char(10)
file_write("/tmp/ax_io_t.txt", buf, l)
print(file_exists("/tmp/ax_io_t.txt"))
scr b2 = alloc(64)
print(file_read("/tmp/ax_io_t.txt", b2, 64))
print(file_delete("/tmp/ax_io_t.txt"))
print(file_exists("/tmp/ax_io_t.txt"))
print(sys_run("exit 3"))
print(sys_name())
'''
o,e=run(IO,b'41\nhello world\n'); check('io: input_num/line, out, files, sys_run, sys_name',o is not None and o.split()==[b'42',b'11',b'hello',b'world',b'1',b'11',b'0',b'0',b'3',b'2'],(o,e))
o,e=run('in: os\nin: io\nscr b = alloc(16)\nprint(input_line(b, 16))\nprint(input_num())\n',b''); check('io: end of input gives -1 and 0',o is not None and o.split()==[b'-1',b'0'],(o,e))
o,e=run('in: os\nin: io\nscr b = alloc(8)\nprint(input_line(b, 4))\nprints(b)\n',b'abcdefgh\n'); check('io: long line is cut to max-1',o is not None and o.split()==[b'3',b'abc'],(o,e))
UI='''in: os
in: io
in: ui
ui_start()
ui_color(196, -1)
ui_text(2, 1, "Hi")
ui_reset()
ui_box(0, 0, 6, 3)
scr k = ui_key()
ui_stop()
print(k)
print(ui_cols())
'''
o,e=run(UI,b'q')
want=b'\x1b[?25l\x1b[2J\x1b[H\x1b[38;5;196m\x1b[49m\x1b[2;3HHi\x1b[0m\x1b[1;1H+----+\x1b[2;1H|\x1b[2;6H|\x1b[3;1H+----+\x1b[0m\x1b[?25h\x1b[2J\x1b[H'
check('ui: exact ANSI bytes',o is not None and o.startswith(want),(o,e))
check('ui: key and size',o is not None and o[len(want):].split()==[b'113',b'80'],(o,e))
for nm,src in (('io',IO),('ui',UI)):
    b,e=build(src,1); check('windows PE assembles: '+nm,b is not None,e)
o,e=run('in: os\nin: ui\nui_start()\n'); check('ui needs io for ui_key only: ui_start alone works',o is not None,(o,e))
b,e=build('in: io\nprint(1)\n',2); check('io without in:os is refused',b is None,(b,e))
o,e=run("in: os\nin: ui\nui_xyz(242, 255, 277)\nui_bgxyz(0, 0, 0)\nui_xyz(50, 100, 20)\nui_xyz('x:0', 'y:255', 'z:0')\n",b'')
check('ui: xyz white/black/mid/literal',o is not None and o.startswith(b'\x1b[38;2;255;255;255m\x1b[48;2;0;0;0m\x1b[38;2;0;196;31m\x1b[38;2;0;255;'),(o,e))
print('failures',fails); sys.exit(1 if fails else 0)
