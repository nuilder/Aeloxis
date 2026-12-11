# Benchmarks: Aeloxis vs gcc -O2

Same algorithm in both, the answers are checked to be equal. Wall time, median of 5 runs, one machine (Intel(R). Aeloxis is built with the default level (opt 2). Run it yourself: `sh bench/run.sh`.

| program | Aeloxis s | gcc -O2 s | now (Aeloxis / gcc) | before this change | same answer |
|---|---|---|---|---|---|
| loop_sum | 0.208 | 0.146 | 1.4x | 3.4x | yes |
| fib | 0.205 | 0.054 | 3.8x | 3.5x | yes |
| sieve | 0.201 | 0.129 | 1.6x | 1.6x | yes |
| collatz | 0.618 | 0.385 | 1.6x | 4.5x | yes |
| harmonic | 0.210 | 0.210 | 1.0x | 1.0x | yes |
| mandel | 0.114 | 0.053 | 2.2x | 2.1x | yes |
| matmul | 0.076 | 0.014 | 5.4x | 5.0x | yes |

**Reading it:** gcc -O2 is still faster on most programs. The first step of the speed plan is in: `x / K` and `x % K` with a constant K no longer use `idiv`
(powers of two become shifts, other constants a multiply by a magic number, computed by fasmg while assembling). It took loop_sum from 3.4x to 1.4x and collatz from 4.5x to 1.6x slower than gcc.
Still far behind: matmul (5x) and fib (3.8x): the next steps are variables in registers across function calls and loop work.
The new code is checked against gcc's `/` and `%` for 36 divisors x 20016 values each (`test/divconst_test.py`). Aeloxis does not beat C.

## Tried and measured, no gain (kept out of the compiler)

* **Arguments of peekq / pokeq straight into registers** (no push / pop for variables and for the last complex argument): matmul 0.076 s -> 0.080 s, sieve
  0.201 s -> 0.220 s. A modern CPU runs push / pop almost for free, so the removed instructions did not matter. Removed again.
* **Loop unrolling** (in:unrollN, per loop with tools/axopt.py): loop_sum -6 %, matmul -3..8 %, others 0 %, sieve unchanged after the search picked "no unroll".
  Kept as a switch, off by default. Timing noise on this machine is about +-10 % for runs of 0.1-0.2 s, so differences below 5 % should not be believed.
* **Bounds checks** of peekq / pokeq: cutting all three check sites out of the generated asm of matmul gave 0.077 s -> 0.076 s. Not the cause either.
* So the matmul gap to gcc (5x) is not the jump, the stack traffic or the bounds checks. What is left is unmeasured: the inner iteration runs roughly 35
  instructions, and gcc -O2 probably runs far fewer (maybe vectorised); I did not look at gcc's code, so this is a guess. Next step: read gcc's asm for the same loop loop
  (gcc -S) and count, before changing the compiler again.
