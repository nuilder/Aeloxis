# Benchmarks: Aeloxis 1.0.1 vs gcc -O2

Same algorithm in both, the answers are checked to be equal. Wall time, median of 5 runs, one machine (Intel(R) Xeon(R) Processor @ 2.30GHz, 2 cores). Aeloxis is built with the default level (opt 2). Run it yourself: `sh bench/run.sh`.

| program | Aeloxis s | gcc -O2 s | Aeloxis / gcc | same answer |
|---|---|---|---|---|
| loop_sum | 0.527 | 0.154 | 3.4x | yes |
| fib | 0.219 | 0.063 | 3.5x | yes |
| sieve | 0.158 | 0.096 | 1.6x | yes |
| collatz | 1.776 | 0.391 | 4.5x | yes |
| harmonic | 0.212 | 0.212 | 1.0x | yes |
| mandel | 0.116 | 0.054 | 2.1x | yes |
| matmul | 0.082 | 0.016 | 5.0x | yes |

**Reading it:** gcc -O2 is faster on every program except harmonic (limited by the division, so equal). The gap is about 1.6x on memory-bound code (sieve) and 3.4x to 5x on tight integer loops, recursion and nested loops (matmul). Aeloxis does not beat C. These are the numbers the speed plan (per-function variables in registers, bigger inlining, loop work) has to improve; every step will be measured against this table.
