m_axlib db 'axlib: ',0
m_colon db ':',0
m_colsp db ': ',0
m_nl db 10,0
m_wrote db 'axlib: wrote ',0
m_usage db 'axlib - Aeloxislibc compiler:  .axl --> fasm text --> encrypted --> .bin',10
        db '  axlib input.axl [-o output.bin]     build a package (default output: input.bin) ; copy it to the inc folder',10
        db '  axlib -t input.axl [-o out.txt]     only show the fasm text the translator makes (nothing is encrypted)',10,0
m_noopen db 'cannot read the input file',0
m_nowrite db 'cannot write the output file',0
m_toobig db 'the input file is larger than 1 MB',0
m_toolong db 'the file name is too long',0
outname: rb 520
