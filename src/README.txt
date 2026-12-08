Aeloxis core engine (fasm2) - source layout

  main.asm                 the only entry file. Pick the OS when assembling:
                             fasmg -i "OS=0" src/main.asm aeloxisc        (Linux ELF64, default)
                             fasmg -i "OS=1" src/main.asm aeloxisc.exe    (Windows PE64)
  aeloxis.inc              every important constant in one place: limits, token codes, AST node codes,
                           variable flags (con/scr/pub) and states (nldel/purged), OS switch
  core/                    core_code (pipeline: tokenize -> parse -> codegen), core_data, core_bss
  lexer/                   source text -> tokens
  parser/                  tokens -> AST
  codegen/                 AST -> fasm2 text (variables, scopes, con/scr, nldel/purge live here)
  debug/                   AST dump (aeloxisc <file>  without -S)
  os/linux/                syscalls + start-up for Linux
  os/windows/              kernel32 calls + start-up for Windows

Only os/ differs between systems; everything else is shared.
