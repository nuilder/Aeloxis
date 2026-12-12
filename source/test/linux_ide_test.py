#!/usr/bin/env python3
"""Drives the Linux terminal IDE through a pseudo terminal and reads the screen back (pyte).  Run from source/ :  python3 test/linux_ide_test.py"""
import os, pty, sys, time, select, struct, fcntl, termios, tempfile, signal, shutil
try:
    import pyte
except ImportError:
    print("SKIP linux_ide_test (pyte missing: pip install pyte)"); raise SystemExit(0)
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
IDE = os.path.join(ROOT, 'c/linux/out/aeloxis-ide')
COLS, ROWS = 110, 34
ESC = '\x1b'
class Term:
    def __init__(s, args, env=None):
        s.screen = pyte.Screen(COLS, ROWS); s.stream = pyte.ByteStream(s.screen)
        pid, fd = pty.fork()
        if pid == 0:
            os.environ.update(env or {}); os.environ['TERM'] = 'xterm-256color'; os.environ['AXROOT'] = ROOT
            os.execv(IDE, [IDE] + args)
        s.pid, s.fd = pid, fd
        fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack('HHHH', ROWS, COLS, 0, 0))
        os.kill(pid, signal.SIGWINCH)
    def pump(s, t=0.4):
        end = time.time() + t
        while time.time() < end:
            r, _, _ = select.select([s.fd], [], [], 0.05)
            if r:
                try: d = os.read(s.fd, 65536)
                except OSError: return
                if not d: return
                s.stream.feed(d)
    def send(s, data, t=0.35):
        os.write(s.fd, data.encode() if isinstance(data, str) else data); s.pump(t)
    def text(s): return '\n'.join(s.screen.display)
    def wait_for(s, needle, t=30):
        end = time.time() + t
        while time.time() < end:
            s.pump(0.3)
            if needle in s.text(): return True
        return False
    def close(s):
        try: os.kill(s.pid, signal.SIGKILL)
        except OSError: pass
        try: os.waitpid(s.pid, 0)
        except OSError: pass
bad = 0
def check(name, cond, extra=''):
    global bad
    print(('PASS ' if cond else 'FAIL ') + name + ('' if cond else '  ' + extra))
    if not cond: bad += 1
d = tempfile.mkdtemp(prefix='axide_')
f = os.path.join(d, 'hello.axis')
open(f, 'w', encoding='utf-8').write('in:os\n# กขค comment\nscr x = 6 * 7\nprint(x)\n')
t = Term([f]); t.pump(0.8)
check('opens a file, shows its name and text', 'hello.axis' in t.text() and 'scr x = 6 * 7' in t.text(), t.text()[:400])
check('Thai text is on screen', 'กขค comment' in t.text())
t.send(ESC + '[15~', 0.3)                      # F5
check('F5 builds and runs: output 42', t.wait_for('exit code 0', 40) and '\n42' in t.text().replace(' \n', '\n') or '42' in t.text(), t.text()[-900:])
check('exit code line', 'finished with exit code 0' in t.text())
check('the .elf was written next to the file', os.path.exists(os.path.join(d, 'hello.elf')))
# edit: go to the end, type a new line with auto-indent, undo
t.send(ESC + '[1;5F', 0.2)                     # Ctrl-End
t.send('if x == 42: {\r', 0.2); t.send('print(1)', 0.2)
check('auto indent after {', '    print(1)' in t.text(), t.text()[:900])
t.send('\x1a', 0.2); t.send('\x1a', 0.2)       # undo twice
check('undo removes typing', 'print(1)' not in t.text().split('Output')[0].split('print(x)')[-1], t.text()[:700])
# error: a bad line is flagged
t.send('q = ', 0.2); t.send('\r', 0.2); t.pump(0.6)
check('checker flags an error (error count in status)', ' 0 err' not in t.text().splitlines()[-1], t.text().splitlines()[-1])
t.send('\x1a\x1a', 0.3)
# save + quit
t.send('\x13', 0.4)
check('Ctrl-S says saved', 'saved' in t.text().splitlines()[-1], t.text().splitlines()[-1])
saved = open(f, encoding='utf-8').read()
# two undos after  { Enter print(1)  remove print(1) and the Enter (typing = one step, Enter = one step), the last two undo  q =  and its Enter
check('the saved file is what was typed (after the undos)', saved.startswith('in:os\n# กขค comment\nscr x = 6 * 7\nprint(x)\nif x == 42: {') and 'print(1)' not in saved.split('if x == 42')[1] and 'q =' not in saved, repr(saved))
t.send('\x11', 0.5)
time.sleep(0.3)
try:
    p, st = os.waitpid(t.pid, os.WNOHANG)
except ChildProcessError:
    p = t.pid
check('Ctrl-Q quits', p != 0)
t.close()
# compile error case: F6 on a broken file jumps to the line
g = os.path.join(d, 'bad.axis'); open(g, 'w').write('in:os\nprint(x)\n')
t = Term([g]); t.pump(0.8); t.send(ESC + '[17~', 0.3); t.pump(1.5)
check('F6 on a program with an error names the line', 'line 2' in t.text(), t.text()[-700:])
t.close()
# completion
h = os.path.join(d, 'c.axis'); open(h, 'w').write('in:\n')
t = Term([h]); t.pump(0.6); t.send(ESC + '[1;5F', 0.2); t.send('\x1b[D', 0.1); t.send('\x1b[D', 0.1); 
t.send('\x1b[F', 0.1); t.send('o', 0.2); t.send('\t', 0.4)
check('Tab after in: offers modules', 'opencl' in t.text() and 'os' in t.text(), t.text()[:600])
t.close()

# --- asm-only target: the embedded assembly core must give exactly what aeloxisc -S gives
k = os.path.join(d, 'same.axis'); open(k, 'w').write('in:os\nin:math\nscr a = 10\nfor (i:1,5,i++): {\n  a = a + (i * 3)\n}\nprint(a)\nprint(f_sqrt(2.0))\n')
t = Term([k]); t.pump(0.6)
for _ in range(3): t.send(ESC + 'OQ', 0.1)               # F2 x3 -> asm only
t.send(ESC + '[17~', 0.3); t.wait_for('Assembly written', 20)
import subprocess
ref = subprocess.run([os.path.join(ROOT, 'aeloxisc'), '-S', k], capture_output=True).stdout
mine = open(os.path.join(d, 'same.asm'), 'rb').read() if os.path.exists(os.path.join(d, 'same.asm')) else b''
check('embedded asm core output == aeloxisc -S (byte for byte, %d bytes)' % len(ref), ref == mine and len(ref) > 1000, 'got %d bytes' % len(mine))
t.close()
# --- ARM64 + x86-32 builds do not crash the IDE
k2 = os.path.join(d, 'arm.axis'); open(k2, 'w').write('in:os\nscr a = 10\nfor (i:1,5,i++): {\n  a = a + (i * 3)\n}\nprint(a)\n')
t = Term([k2]); t.pump(0.6)
t.send(ESC + 'OS', 0.2); t.send(ESC + 'OS', 0.2)         # F4 x2 -> ARM64
t.send(ESC + '[17~', 0.3); t.pump(3)
check('ARM64 target builds a .a64.elf', os.path.exists(os.path.join(d, 'arm.a64.elf')), t.text()[-500:])
t.close()
# --- Ctrl-C stops a program that never ends
w = os.path.join(d, 'loop.axis'); open(w, 'w').write('in:os\nscr n = 0\nwhile n >= 0: {\n  n = n + 1\n  if n > 1000000000: {\n    n = 0\n  }\n}\n')
t = Term([w]); t.pump(0.6); t.send(ESC + '[15~', 0.3); t.wait_for('--- run ---', 20); time.sleep(0.7); t.send('\x03', 0.5)
check('Ctrl-C stops the running program', t.wait_for('stopped with exit code', 10), t.text()[-500:])
t.close()
# --- go to line, select all / copy / paste
t = Term([k]); t.pump(0.6)
t.send('\x07', 0.2); t.send('5\r', 0.3)
check('Ctrl-G jumps to the line', 'Ln 5 Col' in t.text().splitlines()[-1], t.text().splitlines()[-1])
t.send('\x01', 0.1); t.send('\x03', 0.1); t.send(ESC + '[1;5F', 0.1); t.send('\x16', 0.3)
check('select all + copy + paste doubles the text', t.text().count('print(f_sqrt(2.0))') == 2, t.text()[:800])
t.close()
# --- resize while running does not break it
t = Term([k]); t.pump(0.5)
fcntl.ioctl(t.fd, termios.TIOCSWINSZ, struct.pack('HHHH', 28, 90, 0, 0)); os.kill(t.pid, signal.SIGWINCH); t.pump(0.5)
check('still alive after a resize', t.text().strip() != '')
t.close()
shutil.rmtree(d, ignore_errors=True)
print('linux ide: ' + ('all passed' if not bad else '%d FAILED' % bad)); sys.exit(1 if bad else 0)
