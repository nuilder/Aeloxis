# Aeloxis

An assembler-like language with Lua/Python-easy syntax. Compiler written in fasm2,
IDE and setup written in C.

This repository contains the **binary release only** (compiler, IDE, setup,
packages, docs, examples). The source code is not published.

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
