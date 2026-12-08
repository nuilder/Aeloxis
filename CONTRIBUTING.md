# Contributing to Aeloxis

1. Fork, make a branch, change one thing at a time.
2. Build: `cd source; export INCLUDE=$PWD/tc/include; tc/fasmg.x64 src/main.asm aeloxisc`
3. Test: `sh test/run_all.sh`. A change must not add failures (`ir_equiv_test` already fails: stale baseline).
4. A new language feature needs a test in `source/test/` and a line in `source/payload/docs/LANGUAGE.txt` (say honestly what is NOT tested, e.g. Windows paths).
5. Do not claim a speed result you did not measure.
6. By sending a pull request you agree that your change is licensed under the MIT License (see LICENSE).

The language rules are in `source/payload/docs/LANGUAGE.txt` (read "THE HONEST DESIGN LIMITS" first).
