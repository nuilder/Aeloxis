# Aeloxis

A small, fast, assembler-close language with a simple Lua/Python-like look. It is NOT Lua semantics: no operator precedence (always parenthesize), parameters and loop counters are global by name, no closures. See source/payload/docs/LANGUAGE.txt ("honest design limits"). Compiler written in fasm2,
IDE and setup written in C.

![Aeloxis demo](docs/demo.gif)

## About this project

Aeloxis is a **hobby project made for fun**. The question behind it: *what can an assembler-style language do, if you push it?*
The compiler, the IDE, the packages and the tests were **written by an AI (Claude, by Anthropic)**, directed by the author (nuilder),
and **tested by a group of people** who tried it, broke it and sent bug reports (the 1.0.1 release is the answer to one of those reviews).

So please read it as an experiment, not as a finished product: it is fast on the loops we measured, it has sharp edges
(see "honest design limits" in `source/payload/docs/LANGUAGE.txt`), and the Windows parts were written but not all run on real Windows.
Bug reports, wild ideas and pull requests are welcome.

## Show us what you made

If you take it and try it, **please show us what you built**: open an issue or a pull request with your code, a screenshot or a short note.
Even a failed experiment is useful. People have already used it to write a **ray-tracing (RT) renderer** and a **light-wave simulation**,
and we would like to see more (games, tools, boot sectors, strange things).
We also welcome **co-development**: if you want to build a part together (a backend, a package, the IDE, Photon), say so in an issue.
(We have not benchmarked these programs against other languages, so no speed claim is made for them.)

## What makes it different

- **Assembler speed, Lua-easy syntax.** `while`, `for`, `function`, `if`, no types to declare, no header files.
- **Tiny native programs.** Hello world is about 1 KB (Linux x86-64: 1036 bytes). No libc, no C runtime.
- **One source, many targets.** Linux ELF, Windows EXE, raw `.bin` (boot sectors, kernels, firmware), x86-64, x86-32 and ARM64 (ARM64 is only assembled so far, not run on real hardware).
- **`protect({ ... })`** works like `pcall` for everything: division by zero, bounds errors, crashes. `errcode()` tells you what happened.
- **Every core with one block:** `hardware:cpu:core:do.all { ... }`.
- **No OS needed:** leave out `in:os` and the program never touches an OS.

Speed, measured honestly ([source/bench/RESULTS.md](source/bench/RESULTS.md)): against gcc -O2 on 7 programs, Aeloxis is **1.0x to about 5x slower**
(equal on a division-bound loop, 1.3x to 1.6x on constant division loops, a sieve and collatz, 2x on mandelbrot, 3.8x on recursion, 5x on matrix multiply). It does not beat C; making the gap smaller is the next job.
Example: 50 million function calls in a loop run in about 156 ms. Source: [`source/payload/examples/showcase/`](source/payload/examples/showcase).

Note: the assembling step is still done by fasmg today. Photon, our own assembler, is in progress and not part of 1.0. Parallel work in 1.0: `hardware:cpu:core:do.all { }` ; `thread:` blocks are planned for 1.1.

**Aeloxis is open source (MIT).** This repository has the full source (compiler, IDE, setup, packages, tests) and the ready-made release.

## Download

Latest: **1.0.2** (speed, decimals in lists, a Linux terminal IDE; older versions stay available below).

| OS | Latest 1.0.2 | Previous 1.0.1 | 1.0 |
|---|---|---|---|
| Windows (setup) | [aeloxis-setup-windows-v1.0.2.zip](downloads/aeloxis-setup-windows-v1.0.2.zip?raw=true) : unzip, run `aeloxis-setup.exe` | [v1.0.1](downloads/aeloxis-setup-windows-v1.0.1.zip?raw=true) | [v1.0](downloads/aeloxis-setup-windows-v1.0.zip?raw=true) |
| Linux x64 | [aeloxis-linux-x64-v1.0.2.tar.gz](downloads/aeloxis-linux-x64-v1.0.2.tar.gz?raw=true) : `tar xzf`, then run `./aeloxis-linux-v1.0.2/aeloxis-setup` (a window; `--text` for the terminal; it needs X11 only) - or `sh aeloxis-linux-v1.0.2/linux/install.sh` | [v1.0.1](downloads/aeloxis-linux-x64-v1.0.1.tar.gz?raw=true) | [v1.0](downloads/aeloxis-linux-x64-v1.0.tar.gz?raw=true) |

What changed in 1.0.2: `x / K` and `x % K` with a constant K no longer use `idiv` (loop_sum 0.53 s -> 0.20 s), lists can hold decimals (`l:[i] = 2.5`), a loop that multiplies its counter by 3, 5 or 9 now assembles on ARM64 / x86-32 (it failed before), optimisation switches (`in:nofold` ... `in:noopt`) and `in:unrollN` / `in:uLxF` (loop unrolling, off by default, results never change), `source/tools/axopt.py` (searches the switches per program and keeps a build only if its output is byte-identical to the unoptimised one), a terminal IDE for Linux written in C on top of the assembly core, and a Linux setup program with a window (`aeloxis-setup`, Xlib, plus uninstall). Still **not faster than C**: see the benchmark table (gcc -O2 wins on 6 of 7 programs; `source/bench/RESULTS.md` also lists what was tried and gave nothing). The Windows parts were rebuilt but, as before, not run on a real Windows machine.

What changed in 1.0.1: `file_append` now exists (the manual listed it but it did not), `out_bytes` with a negative length no longer writes 67 MB, a Linux `.o` now links into a `.so` that loads without `-z noexecstack`, broken examples fixed, the manual now says v1.0.1 and lists the honest design limits.

## Quick start

Linux:

    cd source/payload/aeloxis/linux
    ./aeloxisc -S ../../examples/hello.axis > hello.asm
    INCLUDE=../include ./fasmg -i TARGET=2 hello.asm hello.elf

Windows: run `aeloxis-setup.exe`, or use `aeloxis\build.bat file.axis exe`.

See `source/payload/docs/` and `source/payload/examples/` for the language.

## Build from source

    cd source
    export INCLUDE=$PWD/tc/include
    tc/fasmg.x64 src/main.asm aeloxisc              # the compiler (Linux)
    tc/fasmg.x64 -i OS=1 src/main.asm aeloxisc.exe  # the compiler (Windows)
    sh tools/mkbin.sh                               # the packages inc/*.bin from inc_src/
    sh test/run_all.sh                              # all tests (python3, gcc, clang needed for some)
    sh tools/release.sh                             # IDE + setup + payload (clang, lld-link)

## Folders

| Folder | What is in it |
|---|---|
| `downloads/` | ready-made setup (Windows) and Linux packages, every version kept |
| `docs/` | the demo GIF |
| `source/src/` | the compiler (fasm2) |
| `source/c/` | the Windows IDE and the setup program (C); `source/c/linux/` = the Linux terminal IDE |
| `source/inc_src/` | sources of the packages (`in:math`, `in:io`, ...) |
| `source/test/`, `source/tools/` | tests and generators |
| `source/photon/` | our own assembler (in progress, not used yet) |
| `source/tc/` | fasmg and fasm2 includes (third party) |
| `source/payload/` | what the setup installs: `aeloxis/` (compiler, libs), `aeloxiside/` (IDE), `docs/` (manual), `examples/` |

## Contributing

Issues and pull requests are welcome. Please run `sh test/run_all.sh` first (the known failure is `ir_equiv_test`, a stale baseline). See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT License](LICENSE): everyone may take the code and do what they like with it (use, change, rename, sell, build something else from it).
The only thing we ask is the MIT condition: **keep the copyright notice and say where it came from** ("based on Aeloxis by nuilder,
https://github.com/nuilder/aeloxis"). Programs you compile with Aeloxis are yours, no credit needed.
fasmg/fasm2 in `source/tc/` belong to Tomasz Grysztar and keep their own terms (see [NOTICE](NOTICE)).
