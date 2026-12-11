# Regression: fused loop operations (ir_rmul3/5/9 ...) must exist on every CPU.  x86-32 is run and compared with x86-64, ARM64 is assembled.
import subprocess, os, sys, tempfile
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
env = dict(os.environ, INCLUDE=R + '/tc/include'); bad = 0
progs = {
 'mul3': 'in:os\nscr a = 10\nfor (i:1,5,i++): {\n  a = a + (i * 3)\n}\nprint(a)\n',
 'mul5': 'in:os\nscr a = 0\nfor (i:1,9,i++): {\n  a = a + (i * 5)\n}\nprint(a)\n',
 'mul9': 'in:os\nscr a = 0\nfor (i:1,9,i++): {\n  a = (a + (i * 9)) - i\n}\nprint(a)\n',
 'mul7': 'in:os\nscr a = 1\nfor (i:1,6,i++): {\n  a = a + (i * 7)\n}\nprint(a)\n',
}
d = tempfile.mkdtemp()
for n, s in progs.items():
    open(d + '/%s.axis' % n, 'w').write(s)
    asm = subprocess.run([R + '/aeloxisc', '-S', d + '/%s.axis' % n], capture_output=True).stdout
    open(d + '/%s.asm' % n, 'wb').write(asm)
    outs = {}
    for arch in (0, 1, 2):
        o = d + '/%s.%d' % (n, arch)
        r = subprocess.run([R + '/tc/fasmg.x64', '-i', 'TARGET=2', '-i', 'ARCH=%d' % arch, d + '/%s.asm' % n, o], capture_output=True, env=env)
        if r.returncode != 0:
            print('FAIL %s arch %d does not assemble: %s' % (n, arch, r.stdout.decode()[-120:])); bad += 1; continue
        if arch < 2:
            os.chmod(o, 0o755); outs[arch] = subprocess.run([o], capture_output=True).stdout
    if 0 in outs and 1 in outs and outs[0] != outs[1]:
        print('FAIL %s x86-32 prints %r, x86-64 prints %r' % (n, outs[1], outs[0])); bad += 1
print('arm_fuse: ' + ('all passed' if not bad else '%d FAILED' % bad)); sys.exit(1 if bad else 0)
