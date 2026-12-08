# Aeloxis

A small, fast, assembler-close language with a simple Lua/Python-like look. It is NOT Lua semantics: no operator precedence (always parenthesize), parameters and loop counters are global by name, no closures. See docs/LANGUAGE.txt ("honest design limits"). Compiler written in fasm2,
IDE and setup written in C.

![Aeloxis demo](docs/demo.gif)

## What makes it different

- **Assembler speed, Lua-easy syntax.** `while`, `for`, `function`, `if`, no types to declare, no header files.
- **Tiny native programs.** Hello world is about 1 KB (Linux x86-64: 1036 bytes). No libc, no C runtime.
- **One source, many targets.** Linux ELF, Windows EXE, raw `.bin` (boot sectors, kernels, firmware), x86-64, x86-32 and ARM64 (ARM64 is only assembled so far, not run on real hardware).
- **`protect({ ... })`** works like `pcall` for everything: division by zero, bounds errors, crashes. `errcode()` tells you what happened.
- **Every core with one block:** `hardware:cpu:core:do.all { ... }`.
- **No OS needed:** leave out `in:os` and the program never touches an OS.

Speed example (measured on one machine, no comparison with other languages is claimed):
50 million function calls in a loop run in about 156 ms. Source: `examples/showcase/`.

Note: the assembling step is still done by fasmg today. Photon, our own assembler, is in progress and not part of 1.0. Parallel work in 1.0: `hardware:cpu:core:do.all { }` ; `thread:` blocks are planned for 1.1.

This repository contains the **binary release only** (compiler, IDE, setup,
packages, docs, examples). The source code is not published.

## Download

Latest: **1.0.1** (fixes after the first outside review; older versions stay available below).

| OS | Latest 1.0.1 | Previous 1.0 |
|---|---|---|
| Windows (setup) | [aeloxis-setup-windows-v1.0.1.zip](downloads/aeloxis-setup-windows-v1.0.1.zip?raw=true) : unzip, run `aeloxis-setup.exe` | [v1.0](downloads/aeloxis-setup-windows-v1.0.zip?raw=true) |
| Linux x64 | [aeloxis-linux-x64-v1.0.1.tar.gz](downloads/aeloxis-linux-x64-v1.0.1.tar.gz?raw=true) : `tar xzf`, then `sh aeloxis-linux-v1.0.1/linux/install.sh` | [v1.0](downloads/aeloxis-linux-x64-v1.0.tar.gz?raw=true) |

What changed in 1.0.1: `file_append` now exists (the manual listed it but it did not), `out_bytes` with a negative length no longer writes 67 MB, a Linux `.o` now links into a `.so` that loads without `-z noexecstack`, broken examples fixed, the manual now says v1.0.1 and lists the honest design limits.

## Quick start

Linux:

    cd aeloxis/linux
    ./aeloxisc -S ../../examples/hello.axis > hello.asm
    INCLUDE=../include ./fasmg -i TARGET=2 hello.asm hello.elf

Windows: run `aeloxis-setup.exe`, or use `aeloxis\build.bat file.axis exe`.

See `docs/` and `examples/` for the language.

## License

Free to use and to compile programs with. You may not modify it, fork it,
build on it, reverse engineer it, or remove the credit without written
permission. Output of your own programs is yours. Full text: [LICENSE](LICENSE).
