#!/usr/bin/env python3
"""axopt - search for the fastest way to compile one Aeloxis program, without changing what it computes.

  python3 tools/axopt.py prog.axis [--stdin file] [--runs 5] [--rounds 4] [--timeout 60] [-o prog.tuned.axis]

How it works (rounds, until nothing improves):
  1. REFERENCE  the program compiled with `in:noopt` (no optimisation at all) is run: its stdout + exit code are the truth.
  2. CANDIDATES the optimiser has switches (in:nofold in:nofx in:nodivk in:nonosave in:noinline in:noreg in:nopeep in:nobranch) and the unroll factor of every for loop (in:uLxF).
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

    def header(self, off, unr):
        """the in: lines put on top of the program.  in:uLxF = unroll factor F for the loop on line L of the FINAL file,
        so the original line number is shifted by the number of header lines."""
        k = ['in:%s' % x for x in sorted(off)]
        h = len(k) + len(unr)
        return k + ['in:u%dx%d' % (ln + h, f) for ln, f in sorted(unr.items())]

    def build(self, off, unr=None, noopt=False):
        """-> (exe path, asm text) or (None, error)"""
        self.n += 1
        base = os.path.join(self.tmp, 'c%d' % self.n)
        head = 'in:noopt\n' if noopt else ''.join(l + '\n' for l in self.header(off, unr or {}))
        open(base + '.axis', 'w', encoding='utf-8').write(head + self.src)
        r = run([self.cc, '-S', base + '.axis'], env=self.env)
        if r.returncode != 0:
            return None, r.stderr.decode('utf-8', 'replace')[:300]
        open(base + '.asm', 'wb').write(r.stdout)
        r = run([self.fasm, '-i', 'TARGET=2', base + '.asm', base], env=self.env)
        if r.returncode != 0 or not os.path.exists(base):
            return None, (r.stdout + r.stderr).decode('utf-8', 'replace')[-300:]
        os.chmod(base, 0o755)
        return base, r.stdout.decode('utf-8', 'replace')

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

        cur, unr = set(), {}
        exe, _ = self.build(cur, unr)
        if exe is None:
            sys.exit('default build fails')
        m = self.measure(exe)
        if m == 'unstable' or m is None or m[0] != (ref_out, ref_code):
            sys.exit('DEFAULT optimisation already differs from in:noopt on this program - that is a compiler bug, please report it.\n'
                     'Nothing was tuned.')
        cur_t = m[1]
        cur_d = self.stats(exe)
        print('default    (all on)           ' + self.fmt(cur_t, cur_d))
        rejected = 0
        st = {'t': cur_t, 'd': cur_d, 'rej': 0}

        def attempt(label, off2, unr2):
            """build + verify + measure one candidate ; adopt it into (cur, unr) when it is verified and better.  -> True when adopted"""
            nonlocal cur, unr
            exe, msg = self.build(off2, unr2)
            if exe is None:
                print('  %-22s does not compile' % label)
                return False
            m = self.measure(exe)
            if m is None or m == 'unstable':
                print('  %-22s rejected (timeout / unstable)' % label)
                st['rej'] += 1
                return False
            if m[0] != (ref_out, ref_code):
                print('  %-22s REJECTED: output differs from the reference' % label)
                st['rej'] += 1
                return False
            t = m[1]
            d = self.stats(exe)
            why = self.better(st['t'], st['d'], t, d)
            if why == 'time':      # confirm: measure the current best again, next to the candidate
                ce, _ = self.build(cur, unr)
                mc = self.measure(ce)
                m2 = self.measure(exe)
                if mc and m2 and mc != 'unstable' and m2 != 'unstable':
                    st['t'] = mc[1]
                    t = min(t, m2[1])
                    why = self.better(st['t'], st['d'], t, d)
            verdict = ''
            if why:
                cur, unr = set(off2), dict(unr2)
                st['t'], st['d'] = t, d
                verdict = '  <- kept (%s)' % ('faster' if why == 'time' else 'fewer instructions')
            print('  %-22s %s%s' % (label, self.fmt(t, d), verdict))
            return bool(why)

        # phase 1: the optimiser switches, one flip at a time, round after round
        for rnd in range(1, a.rounds + 1):
            improved = False
            for k in KNOBS:
                tag = ('+' if k in cur else '-') + k
                if attempt('round %d  %s' % (rnd, tag), set(cur) ^ {k}, unr):
                    improved = True
            if not improved:
                print('  round %d: no switch is better - stop' % rnd)
                break
        # phase 2: loop unrolling, one `for` loop at a time (each loop gets its own factor, or none)
        loops = [i + 1 for i, l in enumerate(self.src.split('\n')) if re.match(r'\s*for\s*\(', l)]
        for rnd in range(1, a.rounds + 1):
            improved = False
            for ln in loops[:a.max_loops]:
                for f in (2, 4, 8, 16):
                    if unr.get(ln) == f:
                        continue
                    u2 = dict(unr); u2[ln] = f
                    if attempt('loop line %d unroll %d' % (ln, f), cur, u2):
                        improved = True
            if not improved:
                print('  unroll round %d: no loop gets better - stop' % rnd)
                break
        cur_t, cur_d, rejected = st['t'], st['d'], st['rej']
        exe, _ = self.build(cur, unr)
        final = self.measure(exe)
        assert final not in (None, 'unstable') and final[0] == (ref_out, ref_code)
        fd = self.stats(exe)
        print('\nBEST  off = %s' % (', '.join(sorted(cur)) or '(none: the default is already the best)'))
        print('      unroll = %s' % (', '.join('line %d x%d' % kv for kv in sorted(unr.items())) or '(none)'))
        print('      ' + self.fmt(final[1], fd))
        print('      vs in:noopt: %.2fx faster, %s fewer instructions executed' % (
            ref_t / final[1] if final[1] else 0,
            ('%.2fx' % (ref_d['dyn'] / fd['dyn'])) if ref_d['dyn'] and fd['dyn'] else '-'))
        print('      output identical to in:noopt: yes (stdout + exit code, byte for byte; %d builds, %d rejected)' % (self.n, rejected))
        out = a.output or re.sub(r'\.axis$', '', a.prog) + '.tuned.axis'
        open(out, 'w', encoding='utf-8').write(''.join(l + '\n' for l in self.header(cur, unr)) + self.src +
                                               ('\n' if not self.src.endswith('\n') else '') + '# tuned by axopt (same output as in:noopt)\n')
        print('      written ' + out)
        shutil.rmtree(self.tmp, ignore_errors=True)


if __name__ == '__main__':
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('prog')
    ap.add_argument('--stdin')
    ap.add_argument('--runs', type=int, default=7)
    ap.add_argument('--rounds', type=int, default=4)
    ap.add_argument('--max-loops', type=int, default=12, help='how many for-loops get their own unroll search')
    ap.add_argument('--timeout', type=float, default=60)
    ap.add_argument('--no-icount', dest='icount', action='store_false', help='skip the valgrind instruction count (faster)')
    ap.add_argument('--margin', type=float, default=0.04, help='a candidate must be faster by more than this (noise guard)')
    ap.add_argument('-o', '--output')
    Tuner(ap.parse_args()).go()
