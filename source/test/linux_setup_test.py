#!/usr/bin/env python3
# aeloxis-setup (Linux): text mode, window mode (Xvfb + XTEST clicks and keys), uninstall, and the safety rules.
#   needs: gcc, libx11-dev, Xvfb, python-xlib
import os, subprocess, sys, tempfile, shutil, time, signal
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
fails = 0
def check(name, ok, info=''):
    global fails
    print(('PASS ' if ok else 'FAIL ') + name + ('' if ok else '   ' + str(info)))
    if not ok: fails += 1
try:
    from Xlib import X, display, XK
    from Xlib.ext import xtest
except Exception as e:
    print('SKIP linux_setup_test (python-xlib missing: %s)' % e); sys.exit(0)
if not shutil.which('Xvfb'): print('SKIP linux_setup_test (no Xvfb)'); sys.exit(0)

T = tempfile.mkdtemp(prefix='axsetup_')
tar = os.path.join(T, 'pkg.tar.gz')
r = subprocess.run(['sh', os.path.join(ROOT, 'tools/release_linux.sh'), '1.0.2', tar], cwd=ROOT, capture_output=True, text=True)
check('package builds (release_linux.sh)', r.returncode == 0 and os.path.exists(tar), r.stderr[-300:])
subprocess.run(['tar', 'xzf', tar, '-C', T], check=True)
PK = os.path.join(T, 'aeloxis-linux-v1.0.2'); SETUP = os.path.join(PK, 'aeloxis-setup')
check('setup sits in the package', os.access(SETUP, os.X_OK))

def env(home): e = dict(os.environ); e['HOME'] = home; e.pop('DISPLAY', None); return e
def run(args, home, **kw): return subprocess.run([SETUP] + args, env=env(home), capture_output=True, text=True, timeout=60, **kw)
def listing(p): return sorted(os.path.relpath(os.path.join(d, f), p) for d, _, fs in os.walk(p) for f in fs)

# ---- text mode
H1 = os.path.join(T, 'h1'); os.makedirs(H1); P1 = os.path.join(H1, 'ax')
r = run(['--yes', '--prefix', P1], H1)
check('text --yes installs', r.returncode == 0 and os.path.exists(P1 + '/.aeloxis-install'), r.stdout + r.stderr)
for f in ['linux/aeloxisc', 'linux/fasmg', 'linux/build.sh', 'linux/aeloxis-ide', 'include/fasm2.inc', 'inc/bigint.bin', 'docs/LANGUAGE.txt', 'examples/loops.axis', 'aeloxis-uninstall', 'LICENSE']:
    check('installed ' + f, os.path.exists(os.path.join(P1, f)))
check('no setup binary / stage folder left behind', not any(n.startswith('ax.new') or n.startswith('ax.old') for n in os.listdir(H1)))
for l in ['aeloxis-build', 'aeloxisc', 'aeloxis-ide', 'aeloxis-uninstall']:
    check('link ~/.local/bin/' + l, os.path.islink(os.path.join(H1, '.local/bin', l)) and os.path.realpath(os.path.join(H1, '.local/bin', l)).startswith(os.path.realpath(P1)))
dk = os.path.join(H1, '.local/share/applications/aeloxis-ide.desktop')
check('menu entry', os.path.exists(dk) and 'Exec=' + P1 in open(dk).read())
# the installed compiler really works
src = os.path.join(H1, 't.axis'); open(src, 'w').write('in:os\nfor (i:1,3,i++): {\n  print(i * 7)\n}\n')
r = subprocess.run([os.path.join(H1, '.local/bin/aeloxis-build'), src], env=env(H1), capture_output=True, text=True, cwd=H1)
o = subprocess.run([os.path.join(H1, 't.elf')], capture_output=True, text=True)
check('installed aeloxis-build compiles and the program runs', o.stdout.split() == ['7', '14', '21'], r.stdout + r.stderr + o.stdout)
# reinstall replaces
open(P1 + '/stale.txt', 'w').write('x')
r = run(['--yes', '--prefix', P1], H1)
check('reinstall over an Aeloxis install works and drops stale files', r.returncode == 0 and not os.path.exists(P1 + '/stale.txt'), r.stdout + r.stderr)
# uninstall via the installed copy
r = subprocess.run([os.path.join(H1, '.local/bin/aeloxis-uninstall'), '--yes'], env=env(H1), capture_output=True, text=True)
check('uninstall removes the folder', r.returncode == 0 and not os.path.exists(P1), r.stdout + r.stderr)
left = [l for l in ['aeloxis-build', 'aeloxisc', 'aeloxis-ide', 'aeloxis-uninstall'] if os.path.lexists(os.path.join(H1, '.local/bin', l))]
check('uninstall removes the links and the menu entry', not left and not os.path.exists(dk), left)

# ---- safety: foreign folder is never touched
H2 = os.path.join(T, 'h2'); os.makedirs(H2); F = os.path.join(H2, 'mydata'); os.makedirs(F); open(F + '/keep.txt', 'w').write('mine')
r = run(['--yes', '--prefix', F], H2)
check('a folder with foreign files is refused', r.returncode != 0 and open(F + '/keep.txt').read() == 'mine' and listing(F) == ['keep.txt'], r.stdout + r.stderr)
r = run(['--yes', '--prefix', H2], H2)
check('the home folder itself is refused', r.returncode != 0)
r = run(['--yes', '--prefix', PK + '/inside'], H2)
check('a folder inside the package is refused', r.returncode != 0 and not os.path.exists(PK + '/inside'))
r = run(['--uninstall', '--yes', '--prefix', F], H2)
check('uninstall refuses a folder without the marker', r.returncode != 0 and open(F + '/keep.txt').read() == 'mine', r.stdout)
r = run(['--yes', '--prefix', 'relative/dir'], H2)
check('a relative path is refused', r.returncode != 0)
r = run(['--yes', '--no-ide', '--no-links', '--prefix', os.path.join(H2, 'min')], H2)
check('--no-ide --no-links: no IDE, no links', r.returncode == 0 and not os.path.exists(H2 + '/min/linux/aeloxis-ide') and not os.path.exists(H2 + '/.local/bin'), r.stdout + r.stderr)

# ---- window mode
D = ':%d' % (90 + os.getpid() % 100)
xv = subprocess.Popen(['Xvfb', D, '-screen', '0', '1024x768x24'], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
time.sleep(1.2)
dpy = display.Display(D)
def find_win(timeout=6):
    t0 = time.time()
    while time.time() - t0 < timeout:
        for w in dpy.screen().root.query_tree().children:
            try:
                if w.get_wm_name() == 'Aeloxis setup': return w
            except Exception: pass
        time.sleep(0.1)
    return None
def click(x, y):
    xtest.fake_input(dpy, X.MotionNotify, x=100 + x, y=100 + y); dpy.sync(); time.sleep(0.05)
    xtest.fake_input(dpy, X.ButtonPress, 1); dpy.sync(); time.sleep(0.05)
    xtest.fake_input(dpy, X.ButtonRelease, 1); dpy.sync(); time.sleep(0.25)
def key(ks, shift=False, ctrl=False):
    kc = dpy.keysym_to_keycode(XK.string_to_keysym(ks))
    if ctrl: xtest.fake_input(dpy, X.KeyPress, dpy.keysym_to_keycode(XK.string_to_keysym('Control_L')))
    if shift: xtest.fake_input(dpy, X.KeyPress, dpy.keysym_to_keycode(XK.string_to_keysym('Shift_L')))
    xtest.fake_input(dpy, X.KeyPress, kc); xtest.fake_input(dpy, X.KeyRelease, kc)
    if shift: xtest.fake_input(dpy, X.KeyRelease, dpy.keysym_to_keycode(XK.string_to_keysym('Shift_L')))
    if ctrl: xtest.fake_input(dpy, X.KeyRelease, dpy.keysym_to_keycode(XK.string_to_keysym('Control_L')))
    dpy.sync(); time.sleep(0.04)
def typ(s):
    names = {'/': 'slash', '.': 'period', '-': 'minus', '_': 'underscore'}
    for ch in s:
        if ch == '_': key('minus', shift=True)
        else: key(names.get(ch, ch))
def start(home, extra=()):
    e = env(home); e['DISPLAY'] = D
    return subprocess.Popen([SETUP, '--gui'] + list(extra), env=e, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
def shot(name):
    subprocess.run(['import', '-display', D, '-window', 'root', os.path.join(T, name)], capture_output=True)

# layout constants from aeloxis-setup.c
FIELD = (24 + 100, 176 + 14); CB = [(40, 233), (40, 261), (40, 289)]; BTN1 = (560 - 24 - 55, 340 + 16); BTN2 = (560 - 24 - 110 - 14 - 55, 340 + 16)
H3 = os.path.join(T, 'h3'); os.makedirs(H3); P3 = os.path.join(H3, 'my-ax')
p = start(H3); w = find_win()
check('window opens', w is not None)
if w:
    time.sleep(0.4); shot('page0.png')
    check('window size 560x392', (w.get_geometry().width, w.get_geometry().height) == (560, 392))
    click(*FIELD); key('u', ctrl=True); typ(P3)                       # Ctrl-U clears the field, then type the folder
    click(*CB[2])                                                    # untick the menu entry
    shutil.copy(os.path.join(T, 'page0.png'), os.path.join(T, 'page0_keep.png'))
    click(*BTN1)                                                     # Install
    t0 = time.time()
    while time.time() - t0 < 20 and not os.path.exists(P3 + '/.aeloxis-links'): time.sleep(0.2)
    time.sleep(0.8); shot('page2.png')
    check('window install: files in the folder that was typed', os.path.exists(P3 + '/linux/aeloxisc') and os.path.exists(P3 + '/.aeloxis-install'))
    check('window install: menu entry was unticked -> none', not os.path.exists(os.path.join(H3, '.local/share/applications/aeloxis-ide.desktop')))
    check('window install: links made', os.path.islink(os.path.join(H3, '.local/bin/aeloxis-build')))
    click(*BTN1)                                                     # Close
    try: rc = p.wait(timeout=5)
    except Exception: p.kill(); rc = -9
    check('Close ends the program with exit 0', rc == 0, rc)
else: p.kill()

# Esc on the first page: nothing installed
H4 = os.path.join(T, 'h4'); os.makedirs(H4); P4 = os.path.join(H4, 'ax')
p = start(H4, ['--prefix', P4]); w = find_win()
if w:
    time.sleep(0.4); key('Escape')
    try: rc = p.wait(timeout=5)
    except Exception: p.kill(); rc = -9
    check('Esc on the first page quits without installing', rc == 0 and not os.path.exists(P4), rc)
else: p.kill(); check('window opens (Esc test)', False)

# Enter installs with the defaults; the folder comes from --prefix
H5 = os.path.join(T, 'h5'); os.makedirs(H5); P5 = os.path.join(H5, 'ax')
p = start(H5, ['--prefix', P5]); w = find_win()
if w:
    time.sleep(0.4); key('Return')
    t0 = time.time()
    while time.time() - t0 < 20 and not os.path.exists(P5 + '/.aeloxis-links'): time.sleep(0.2)
    time.sleep(0.6)
    check('Enter installs with the default choices (IDE, links, menu entry)', os.path.exists(P5 + '/linux/aeloxis-ide') and os.path.islink(os.path.join(H5, '.local/bin/aeloxis-ide')) and os.path.exists(os.path.join(H5, '.local/share/applications/aeloxis-ide.desktop')))
    key('Return')
    try: rc = p.wait(timeout=5)
    except Exception: p.kill(); rc = -9
    check('Enter on the last page closes', rc == 0, rc)
else: p.kill(); check('window opens (Enter test)', False)

# error page: foreign folder through the window -> nothing changed, window stays until Close
p = start(H2, ['--prefix', F]); w = find_win()
if w:
    time.sleep(0.4); key('Return'); time.sleep(1.0); shot('error.png')
    alive = p.poll() is None
    check('error page stays open and the folder is untouched', alive and listing(F) == ['keep.txt'])
    click(*BTN1)
    try: rc = p.wait(timeout=5)
    except Exception: p.kill(); rc = -9
    check('Close on the error page', rc == 0, rc)
else: p.kill(); check('window opens (error test)', False)

# window closed by the window manager (WM_DELETE) on page 0 -> quit, nothing installed
H6 = os.path.join(T, 'h6'); os.makedirs(H6)
p = start(H6, ['--prefix', H6 + '/ax']); w = find_win()
if w:
    time.sleep(0.4)
    from Xlib import Xatom, protocol
    wm = dpy.intern_atom('WM_PROTOCOLS'); dl = dpy.intern_atom('WM_DELETE_WINDOW')
    ev = protocol.event.ClientMessage(window=w, client_type=wm, data=(32, [dl, X.CurrentTime, 0, 0, 0]))
    w.send_event(ev, event_mask=0); dpy.sync()
    try: rc = p.wait(timeout=5)
    except Exception: p.kill(); rc = -9
    check('closing the window quits without installing', rc == 0 and not os.path.exists(H6 + '/ax'), rc)
else: p.kill(); check('window opens (WM_DELETE test)', False)

xv.terminate()
print('screenshots: ' + T + '/page0.png page2.png error.png' if os.environ.get('KEEP') else '')
if not os.environ.get('KEEP'): shutil.rmtree(T, ignore_errors=True)
print('linux setup: ' + ('all passed' if not fails else '%d FAILED' % fails))
sys.exit(1 if fails else 0)
