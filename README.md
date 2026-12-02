# Aeloxis

An assembler-like language with Lua/Python-easy syntax. Compiler written in fasm2,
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

Note: the assembling step is still done by fasmg today. Photon, our own assembler, is in progress and not used yet.

This repository contains the **binary release only** (compiler, IDE, setup,
packages, docs, examples). The source code is not published.

## Download

| OS | File |
|---|---|
| Windows (setup) | [aeloxis-setup-windows-v0.72.zip](downloads/aeloxis-setup-windows-v0.72.zip?raw=true) : unzip, run `aeloxis-setup.exe` |
| Linux x64 | [aeloxis-linux-x64-v0.72.tar.gz](downloads/aeloxis-linux-x64-v0.72.tar.gz?raw=true) : `tar xzf`, then `sh aeloxis-linux-v0.72/linux/install.sh` |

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
