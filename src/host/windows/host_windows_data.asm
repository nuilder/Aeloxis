; host_windows_data
msg_usage    db "usage: aeloxisc [-S] <file.axis>", 10, 0
msg_usage_len = $ - msg_usage - 1
msg_openfail db "error: cannot open file", 10, 0
msg_openfail_len = $ - msg_openfail - 1
os_written dd 0
hstatus    dd 0
hFile      dq 0
fsize      dq 0
argv_ptrs  rq 4
argc_val   dd 0
argv_buf   rb 1024              ; สำเนา command line (ตัดเป็น token ด้วย 0)
msg_nomod1 db "error: the module '"
msg_nomod1_len = $ - msg_nomod1
msg_nomod2 db "' was not found: put its package file  inc\<name>.bin  next to aeloxisc.exe (or in .\inc)", 10
msg_nomod2_len = $ - msg_nomod2
msg_badpk1 db "error: the package '"
msg_badpk1_len = $ - msg_badpk1
msg_badpk2 db "' is damaged, or it does not say  name: <the same name>", 10
msg_badpk2_len = $ - msg_badpk2
msg_incbig db "error: the module packages are too large", 10
msg_incbig_len = $ - msg_incbig
INC_MAX = 4194304
inc_used dq 0
inc_rounds dd 0
msg_filebig db "error: the files loaded with load(...) are too large", 10
msg_filebig_len = $ - msg_filebig
msg_nofile1 db "error: load(...) cannot open the file '"
msg_nofile1_len = $ - msg_nofile1
msg_nofile2 db "' (a relative path starts at the folder of the main file; a full path also works)", 10
msg_nofile2_len = $ - msg_nofile2
msg_badload db "error: load(...) path must be relative to the main file's folder and must not contain '..'", 10
msg_badload_len = $ - msg_badload
FILE_MAX = 8388608
main_path dq 0
file_used dq 0
src_lenpos dq 0
src_rounds dd 0
kind_table:
  db 'bin',0,0,0,'bin',0
  db 'exe',0,1,0,'exe',0
  db 'elf',0,2,0,'elf',0
  db 'efi',0,3,0,'efi',0
  db 'dll',0,4,0,'dll',0
  db 'so',0,5,0,'o',0
  db 'obj',0,6,0,'obj',0
  db 'sys',0,7,0,'sys',0
  db 'rom',0,8,0,'rom',0
  db 'img',0,9,0,'img',0
  db 'x86exe',0,1,1,'x86.exe',0
  db 'x86elf',0,2,1,'x86.elf',0
  db 'x86bin',0,0,1,'x86.bin',0
  db 'a64elf',0,2,2,'a64.elf',0
  db 'a64bin',0,0,2,'a64.bin',0
  db 'boot',0,10,0,'boot',0
  db 0
kind_default db 'bin',0
build_flag dd 0
build_n dd 0
build_a dd 0
build_ext dq 0
exitcode dd 0
str_prefix db 'aeloxis_',0
str_dot_asm db '.asm',0
str_dot_exe db '.exe',0
str_include db 'include',0
str_include_name db 'INCLUDE',0
str_cmd1 db '" -i "TARGET=',0
str_cmd2 db '" -i "ARCH=',0
str_cmd3 db '" "',0
str_cmd4 db '" "',0
str_nl_only db 10
msg_badkind db "error: unknown target kind (use: bin exe elf efi dll so obj sys rom img x86exe x86elf x86bin a64elf a64bin)", 10
msg_badkind_len = $ - msg_badkind
msg_nofasmg db "error: could not start the assembler (fasmg) from the temporary folder", 10
msg_nofasmg_len = $ - msg_nofasmg
msg_tmpwrite db "error: could not write the temporary files (check %TEMP%)", 10
msg_tmpwrite_len = $ - msg_tmpwrite
msg_built db "Built: "
msg_built_len = $ - msg_built
fasmg_blob:
  file '../../../tc/fasmg.exe'
fasmg_blob_len = $ - fasmg_blob
hblk       rq BLK_SIZE / 8
herr       rb 65536
incname rb 32
incpath rb 4096
incbuf rb INC_MAX
incprev rb 32
srcpath rb 4096
filebuf rb FILE_MAX
tmpdir rb 300
asmpath rb 340
fasmgpath rb 340
outpath rb 400
incdir rb 340
cmdbuf rb 1400
startinfo rb 112
procinfo rb 32
