import subprocess, os, sys
ax = '/tmp/axcheck'; env = dict(os.environ, AX_INC=os.path.abspath('inc'))
def chk(src):
    open('/tmp/_o.axis', 'w').write(src)
    return subprocess.run([ax, '/tmp/_o.axis'], capture_output=True, text=True, env=env).stdout
def ctx(line):
    return subprocess.run([ax, '--optctx', 'ui', line], capture_output=True, text=True, env=env).stdout
H = 'in:os\nin:ui\n'
bad = 0
def t(name, ok):
    global bad
    print(('ok   ' if ok else 'FAIL ') + name); bad += (not ok)
t('valid option', chk(H + "ui_color('red', 'blue')\n") == '')
t('unknown option flagged', 'is not a value of ui_color' in chk(H + "ui_color('purple', 'red')\n"))
t('number still fine', chk(H + "ui_color(3, 'cyan')\n") == '')
t('enum wins', chk(H + "pub con Mood = { calm, angry }\nui_color('calm', 'red')\n") == '')
t('Group.name skipped', chk(H + "pub con Mood = { calm }\nui_color('Mood.calm', 'red')\n") == '')
t('popup ctx inside quote', ctx("ui_color('gr").startswith('cmd=ui_color arg=0 word=gr opts: black'))
t('popup ctx 2nd arg', ctx("ui_color('red', 'bl").startswith('cmd=ui_color arg=1 word=bl'))
t('no ctx after closed quote', ctx("ui_color('red', ").strip() == 'none')
t('no ctx in comment', ctx("# ui_color('r").strip() == 'none')
t('no ctx in string', ctx('print("it\'s').strip() == 'none')
t('xyz literal ok', chk(H + "ui_xyz('x:120', 'y:200', 'z:80')\n") == '')
t('xyz out of range', 'whole number 0..255' in chk(H + "ui_xyz('x:300', 'y:1', 'z:1')\n"))
t('xyz wrong order', 'is written x:NUMBER' in chk(H + "ui_xyz('y:1', 'x:1', 'z:1')\n"))
t('xyz number ok', chk(H + "ui_xyz(5, 6, 7)\n") == '')
t('popup arg index', ctx("ui_xyz('x:1', 'y").startswith('cmd=ui_xyz arg=1'))
sys.exit(1 if bad else 0)
