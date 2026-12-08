; core_bss - บัฟเฟอร์ใหญ่ที่ไม่ต้องมีค่าเริ่มต้น (ต้องอยู่ท้ายสุดของไฟล์ เพื่อไม่ให้ถูกเขียนลงไฟล์ exe)
tokens_buf: rb MAX_TOKENS * TOKEN_SIZE
ex_pos rq 8192
ex_rec rw 8192
ex_lh rq 256
ex_ld rq 256
ex_ll rq 256
ex_lw rq 256
ex_hotn rb 8192
ex_nhot rd 1
ex_lt rq 256
ex_ln rq 256
ex_hb rq 128
ex_hc rq 128
ex_xp rq 128
ex_ro rq 128
ex_xs rq 128
ex_xl rq 128
ex_nb rb 32
ex_nrec rd 1
ex_nlp rd 1
ex_fail rd 1
ex_done rd 1
ex_wait rq 1
ex_waitn rq 1
ex_hb0 rq 1
ex_obase rq 1
ex_newlen rq 1
node_arena: rb NODE_SIZE * MAX_NODES
cg_loop_cont rd LOOP_MAX
cg_loop_brk rd LOOP_MAX
cg_seen rq CGS_MAX * 4
cg_funcs rq FUNCS_MAX

sr_lo     rd 32
sr_hi     rd 32
sr_bits   rb 64
sr_nbytes rd 1
sr_mode   rd 1
sr_cur    rd 1
src_copy  rb SRC_MAX

cg_ul_tab: rb 32 * UL_MAX
cg_ul_n: rd 1
cg_ul_scope: rd 1
cg_ul_next: rd 1
cg_loop_node: rq LOOP_MAX
cg_sv_tab: rb 16 * 256
cg_sv_n: rd 1

pk_name_ptr rq 32
pk_name_len rd 32
pk_flags rd 32
PK_AL_MAX = 512
PK_OP_MAX = 256
pk_op_cmd rq PK_OP_MAX
pk_op_word rq PK_OP_MAX
pk_op_val rq PK_OP_MAX
pk_op_max rq PK_OP_MAX
pk_op_clen rd PK_OP_MAX
pk_op_wlen rd PK_OP_MAX
pk_al_from rq PK_AL_MAX
pk_al_to rq PK_AL_MAX
pk_al_flen rd PK_AL_MAX
pk_al_tlen rd PK_AL_MAX
pk_al_pkg rd PK_AL_MAX
pk_cmds rb (PK_CMD_MAX + 1) * 32
pk_text rb PK_TEXT_MAX

cg_pr_sym rq 8
cg_pr_dirty rd 8
cg_pc_sym rq 16
cg_pc_w rd 16
cg_pc_d rd 16

xl_buf rb XL_BUF
xl_obuf rb XL_BUF
xl_ap rq 4
xl_al rq 4
cg_np_edge rb 128*128
cg_np_rec rb 128
cg_nm_p rq 1024
cg_nm_l rd 1024
cg_nm_o rd 1024
cg_nm_s rb 1024
