#!/usr/bin/env python3
"""axopt - search for the fastest way to compile one Aeloxis program, without changing what it computes.

  python3 tools/axopt.py prog.axis [--stdin file] [--runs 5] [--rounds 4] [--timeout 60] [-o prog.tuned.axis]

How it works (rounds, until nothing improves):
  1. REFERENCE  the program compiled with `in:noopt` (no optimisation at all) is run: its stdout + exit code are the truth.
  2. CANDIDATES the optimiser has switches (in:nofold in:nofx in:nodivk in:nonosave in:noinline in:noreg in:nopeep in:nobranch).
                Each round flips every switch once, compiles, and
  3. VERIFY     runs the result: stdout and exit code must be IDENTICAL to the reference, byte for byte
                (floats included - a single changed bit rejects the candidate).
  4. MEASURE    best-of-N run time, number of machine instructions, code size, bytes of the program file.
  5. KEEP       a candidate is kept only if it is verified AND faster by more than the noise margin.
  The winning switch set is written as `in:no...` lines at the top of <name>.tuned.axis (+ a report).
Nothing here changes the compiler: the result is ordinary Aeloxis, with some optimisations switched off where they
turned out slower (or not worth their size).  Output of the tuned program == output of the `in:noopt` program.
"""
import argparse, os, subprocess, sys, tempfile, time, shutil, re

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
KNOBS = ['nofold', 'nofx', 'nodivk', 'nonosave', 'noinline', 'noreg', 'nopeep', 'nobranch']


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, **kw)


class Tuner:
    def __init__(self, a):
        self.a = a
        self.src = open(a.prog, encoding='utf-8').read()
        self.stdin = open(a.stdin, 'rb').read() if a.stdin else b''
        self.tmp = tempfile.mkdtemp(prefix='axopt_')
        self.env = dict(os.environ, INCLUDE=os.path.join(ROOT, 'tc', 'include'))
        self.cc = os.path.join(ROOT, 'aeloxisc')
        self.fasm = os.path.join(ROOT, 'tc', 'fasmg.x64')
        self.n = 0
        self.objdump = shutil.which('objdump')

    def build(self, off, noopt=False):
        """-> (exe path, asm text) or (None, error)"""
        self.n += 1
        base = os.path.join(self.tmp, 'c%d' % self.n)
        head = ''.join('in:%s\n' % k for k in sorted(off))
        if noopt:
            head = 'in:noopt\n'
        open(base + '.axis', 'w', encoding='utf-8').write(self.add_header(head))
        r = run([self.cc, '-S', base + '.axis'], env=self.env)
        if r.returncode != 0:
            return None, r.stderr.decode('utf-8', 'replace')[:300]
        open(base + '.asm', 'wb').write(r.stdout)
        r = run([self.fasm, '-i', 'TARGET=2', base + '.asm', base], env=self.env)
        if r.returncode != 0 or not os.path.exists(base):
            return None, (r.stdout + r.stderr).decode('utf-8', 'replace')[-300:]
        os.chmod(base, 0o755)
        return base, r.stdout.decode('utf-8', 'replace')

    def add_header(self, head):
        # the in: lines may sit anywhere before code ; put ours first
        return head + self.src

    def exec(self, exe):
        t = time.perf_counter()
        try:
            p = subprocess.run([exe], input=self.stdin, capture_output=True, timeout=self.a.timeout)
        except subprocess.TimeoutExpired:
            return None
        return (p.stdout, p.returncode, time.perf_counter() - t)

    def measure(self, exe):
        best = None
        out = None
        for _ in range(self.a.runs):
            r = self.exec(exe)
            if r is None:
                return None
            if out is None:
                out = (r[0], r[1])
            elif out != (r[0], r[1]):
                return 'unstable'
            best = r[2] if best is None else min(best, r[2])
        return out, best

    def stats(self, exe):
        """-> dict: size, static instructions, instructions with a memory operand (code segment), dynamic instructions"""
        d = {'size': os.path.getsize(exe), 'ins': None, 'mem': None, 'dyn': None}
        if self.objdump:
            with open(exe, 'rb') as f:
                h = f.read(64 + 56)
            filesz = int.from_bytes(h[64 + 32:64 + 40], 'little')      # first LOAD segment = the code
            r = run([self.objdump, '-D', '-b', 'binary', '-m', 'i386:x86-64', '--no-show-raw-insn', '-M', 'intel',
                     '--stop-address=%d' % filesz, exe])
            lines = [l for l in r.stdout.decode('latin1').splitlines() if re.match(r'\s+[0-9a-f]+:\t', l)]
            d['ins'] = len(lines)
            d['mem'] = sum(1 for l in lines if '[' in l and not re.search(r'\blea\b', l))
        if self.a.icount and shutil.which('valgrind'):
            try:
                r = subprocess.run(['valgrind', '--tool=lackey', '--basic-counts=yes', exe], input=self.stdin,
                                   capture_output=True, timeout=self.a.timeout * 40)
                m = re.search(r'guest instrs:\s+([0-9,]+)', r.stderr.decode('latin1'))
                if m:
                    d['dyn'] = int(m.group(1).replace(',', ''))
            except subprocess.TimeoutExpired:
                pass
        return d

    @staticmethod
    def fmt(t, d):
        return '%8.3f s  %s instr run  %s instr  %s memops  %d bytes' % (
            t, ('{:,}'.format(d['dyn']) if d['dyn'] else '-'), d['ins'], d['mem'], d['size'])

    def better(self, cur_t, cur_d, t, d):
        """candidate (t, d) vs current (cur_t, cur_d) -> 'time' | 'instr' | None
           time : clearly faster (more than the noise margin)
           instr: same speed within the margin but clearly fewer executed instructions (and code not much bigger)"""
        gain = (cur_t - t) / cur_t if cur_t else 0
        if gain > self.a.margin:
            return 'time'
        if abs(gain) <= self.a.margin and cur_d['dyn'] and d['dyn'] and d['dyn'] < cur_d['dyn'] * 0.99 \
                and d['size'] <= cur_d['size'] * 1.05:
            return 'instr'
        return None

    def go(self):
        a = self.a
        ref_exe, msg = self.build(set(), noopt=True)
        if ref_exe is None:
            sys.exit('reference (in:noopt) does not compile:\n' + msg)
        ref = self.measure(ref_exe)
        if ref is None:
            sys.exit('reference run timed out (--timeout)')
        if ref == 'unstable':
            sys.exit('the program prints something different on each run (time, random ...): cannot verify it. '
                     'Make it deterministic for tuning.')
        (ref_out, ref_code), ref_t = ref
        ref_d = self.stats(ref_exe)
        print('reference  in:noopt        ' + self.fmt(ref_t, ref_d) + '   exit %d, %d bytes of output' % (ref_code, len(ref_out)))
        if ref_t < 0.15:
            print('  (the program runs in %.0f ms: times are noisy, the executed-instruction count decides more here)' % (ref_t * 1000))

        cur = set()
        exe, _ = self.build(cur)
        if exe is None:
            sys.exit('default build fails')
        m = self.measure(exe)
        if m == 'unstable' or m is None or m[0] != (ref_out, ref_code):
            sys.exit('DEFAULT optimisation already differs from in:noopt on this program - that is a compiler bug, please report it.\n'
                     'Nothing was tuned.')
        cur_t = m[1]
        cur_d = self.stats(exe)
        print('default    (all on)        ' + self.fmt(cur_t, cur_d))
        rejected = 0
        for rnd in range(1, a.rounds + 1):
            improved = False
            for k in KNOBS:
                cand = set(cur) ^ {k}
                tag = ('+' if k in cur else '-') + k
                exe, msg = self.build(cand)
                if exe is None:
                    print('  round %d  %-10s does not compile' % (rnd, tag))
                    continue
                m = self.measure(exe)
                if m is None or m == 'unstable':
                    print('  round %d  %-10s rejected (timeout / unstable)' % (rnd, tag))
                    rejected += 1
                    continue
                if m[0] != (ref_out, ref_code):
                    print('  round %d  %-10s REJECTED: output differs from the reference' % (rnd, tag))
                    rejected += 1
                    continue
                t = m[1]
                d = self.stats(exe)
                why = self.better(cur_t, cur_d, t, d)
                if why == 'time':      # confirm: measure the current best again, next to the candidate
                    ce, _ = self.build(cur)
                    mc = self.measure(ce)
                    m2 = self.measure(exe)
                    if mc and m2 and mc != 'unstable' and m2 != 'unstable':
                        cur_t = mc[1]
                        t = min(t, m2[1])
                        why = self.better(cur_t, cur_d, t, d)
                verdict = ''
                if why:
                    cur, cur_t, cur_d, improved = cand, t, d, True
                    verdict = '  <- kept (%s)' % ('faster' if why == 'time' else 'fewer instructions')
                print('  round %d  %-10s %s%s' % (rnd, tag, self.fmt(t, d), verdict))
            if not improved:
                print('  round %d: nothing better - stop' % rnd)
                break
        exe, _ = self.build(cur)
        final = self.measure(exe)
        assert final not in (None, 'unstable') and final[0] == (ref_out, ref_code)
        fd = self.stats(exe)
        print('\nBEST  off = %s' % (', '.join(sorted(cur)) or '(none: the default is already the best)'))
        print('      ' + self.fmt(final[1], fd))
        print('      vs in:noopt: %.2fx faster, %s fewer instructions executed' % (
            ref_t / final[1] if final[1] else 0,
            ('%.2fx' % (ref_d['dyn'] / fd['dyn'])) if ref_d['dyn'] and fd['dyn'] else '-'))
        print('      output identical to in:noopt: yes (stdout + exit code, byte for byte; %d builds, %d rejected)' % (self.n, rejected))
        out = a.output or re.sub(r'\.axis$', '', a.prog) + '.tuned.axis'
        open(out, 'w', encoding='utf-8').write(
            '# tuned by axopt: ' + (', '.join(sorted(cur)) or 'default') + '\n' + ''.join('in:%s\n' % k for k in sorted(cur)) + self.src)
        print('      written ' + out)
        shutil.rmtree(self.tmp, ignore_errors=True)


if __name__ == '__main__':
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('prog')
    ap.add_argument('--stdin')
    ap.add_argument('--runs', type=int, default=7)
    ap.add_argument('--rounds', type=int, default=4)
    ap.add_argument('--timeout', type=float, default=60)
    ap.add_argument('--no-icount', dest='icount', action='store_false', help='skip the valgrind instruction count (faster)')
    ap.add_argument('--margin', type=float, default=0.04, help='a candidate must be faster by more than this (noise guard)')
    ap.add_argument('-o', '--output')
    Tuner(ap.parse_args()).go()
