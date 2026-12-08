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
