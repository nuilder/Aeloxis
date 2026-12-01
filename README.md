# Aeloxis

An assembler-like language with Lua/Python-easy syntax. Compiler written in fasm2,
IDE and setup written in C.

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
