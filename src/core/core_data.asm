; core_data - ข้อมูลของทุกโมดูล (ต้องอยู่โซน writeable) - ใช้ร่วม Linux/Windows
include '../lexer/lexer_data.asm'
include '../parser/parser_data.asm'
include '../debug/debug_dump_data.asm'
include '../codegen/codegen_data.asm'
core_blk       dq 0
core_sp        dq 0
core_state_begin:
core_out_len   dq 0
pp_v           dq 10 dup 0
pp_tmp         db 600 dup 0
core_err_len   dq 0
xl_n           dd 0
xl_cnt         dd 0
xl_raw         dd 0
xl_bypass      dd 0
xl_expanding   dd 0
xl_over        dd 0
core_state_end:
include '../codegen/xl_data.asm'
include '../codegen/fp_data.asm'
ld_len dq 0
ld_zend dq 0
ld_n dd 0
ld_has dd 0
ld_kw_p dq 0
ld_kw_l dq 0
ld_id_p dq 0
ld_id_l dq 0
ld_path_p dq 0
ld_path_l dq 0
ld_need db 'need-src:',0
ld_nl db 10
ld_pubw db 'pub'
ld_tmp db 96 dup (0)
ld_pbuf db 1024 dup (0)
ld_ex_n dd 0
ld_map_k dd -1
ld_inc_tried dd 0
ld_ex_hdr dd 64 dup (0)
ld_ex_orig dd 64 dup (0)
ld_ex_nl dd 64 dup (0)
ld_ex_path db 4096 dup (0)
ld_sp_open db ' (',0
ld_sp_close db ')',0
e_load_nofile db 'error: load("file") needs the line  in:file  at the top',10,0
e_load_nested db 'error: a loaded file cannot use load(...) itself - load every file from the main file',10,0
e_load_many db 'error: too many load expansions (does a file load itself?)',10,0
e_core_srcbig db 'error: source file too large (limit is 4 MB)',10,0
e_core_outfull db 'error: output too large for the buffer given by the host',10,0
e_core_deep db 'nesting is too deep (too many nested parentheses, blocks or operators)',0


pk_k_name db 'name:',0
pk_k_kind db 'kind:',0
pk_k_cmd  db 'cmd ',0
pk_k_alias db 'alias ',0
pk_al_n dd 0
pk_op_n dd 0
pk_k_opt db 'opt ',0
pk_k_optn db 'optn ',0
pk_need   db 'need-inc:',0
e_pk_bad  db 'error: a package file (inc/NAME.bin) is damaged, was changed, or was not built for this aeloxisc (its check value does not match)',10,0
pk_qr_tab db 0,4,8,12, 1,5,9,13, 2,6,10,14, 3,7,11,15, 0,5,10,15, 1,6,11,12, 2,7,8,13, 3,4,9,14
include 'pk_keys.inc'
e_pk_big  db 'error: the packages are too large (limit 256 KB of text)',10,0
e_pk_name db 'is not a valid module name (only a-z 0-9 _ , at most 24 letters): the line should look like  in:os  or  in:gpu',0
pk_n dd 0
pk_cmd_n dd 0
pk_cur dd 0
pk_open dd 0
pk_scan2 dd 0
pk_text_n dq 0
