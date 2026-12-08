; host_linux_data
msg_usage    db "usage: aeloxisc [-S] <file.axis>", 10, 0
msg_usage_len = $ - msg_usage - 1
msg_openfail db "error: cannot open file", 10, 0
msg_openfail_len = $ - msg_openfail - 1
msg_nomod1 db "error: the module '"
msg_nomod1_len = $ - msg_nomod1
msg_nomod2 db "' was not found: put its package file  inc/<name>.bin  next to aeloxisc (or in ./inc)", 10
msg_nomod2_len = $ - msg_nomod2
msg_badpk1 db "error: the package '"
msg_badpk1_len = $ - msg_badpk1
msg_badpk2 db "' is damaged, or it does not say  name: <the same name>", 10
msg_badpk2_len = $ - msg_badpk2
msg_incbig db "error: the module packages are too large", 10
msg_incbig_len = $ - msg_incbig
exe_self db '/proc/self/exe', 0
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
src_rounds dd 0
hblk rq BLK_SIZE / 8
statbuf rb 144
herr rb 65536
incname rb 32
incpath rb 4096
incbuf rb INC_MAX
incprev rb 32
srcpath rb 4096
filebuf rb FILE_MAX
