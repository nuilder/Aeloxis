; parser - DATA ----
; =================================================================
; pasm parser.asm - recursive-descent parser -> AST
; (ไม่มี format/entry - ถูก include จาก main.asm)
; =================================================================

; (ค่าคงที่ย้ายไปอยู่ aeloxis.inc)


node_arena_next dq node_arena

tok_index dd 0

kwtxt_If db 'If',0
kwtxt_if2 db 'if',0
kwtxt_elif db 'elif',0
kwtxt_else db 'else',0
kwtxt_for db 'for',0
kwtxt_while db 'while',0
kwtxt_function db 'function',0
kwtxt_return db 'return',0
kwtxt_break db 'break',0
kwtxt_continue db 'continue',0
kwtxt_scr db 'scr',0
kwtxt_pub db 'pub',0
kwtxt_con db 'con',0
kwtxt_ghost db 'ghost',0
kwtxt_nldel db 'nldel',0
kwtxt_purge db 'purge',0
kwtxt_asm64x db 'asm64x',0
kwtxt_asm86x db 'asm86x',0
kwtxt_raw db 'raw',0
kwtxt_nl db 'nl',0
kwtxt_true db 'true',0
kwtxt_false db 'false',0
kwtxt_wait db 'wait',0
str_thread_done db 'thread.done',0
str_thread_yield db 'thread.yield',0
str_zero1 db '0',0

ast_root dq 0

msg_parse_err db 'parse error near line ',0
parse_hint dq 0
hint_sep db ': ',0
hint_group_decl db 'a group needs a declaration word: write  pub name = { ... }  (or scr / con)',0
err_line_buf rb 24

dbg_indent_unit db '  ',0
d_NUM db 'NUM ',0
d_STR db 'STR ',0
d_IDENT db 'IDENT ',0
d_BINOP db 'BINOP',0
d_UNARY db 'UNARY',0
d_MEMREF db 'MEMREF',0
d_INDEX db 'INDEX',0
d_CALL db 'CALL ',0
d_VARDECL db 'VARDECL ',0
d_INCDEC db 'INCDEC ',0
d_IF db 'IF',0
d_ELIF db 'ELIF',0
d_WHILE db 'WHILE',0
d_FOR db 'FOR ',0
d_FUNCDECL db 'FUNCDECL ',0
d_PARAM db 'PARAM ',0
d_RETURN db 'RETURN',0
d_BREAK db 'BREAK',0
d_CONTINUE db 'CONTINUE',0
d_MNEMONIC db 'MNEMONIC ',0
d_ASMBLOCK db 'ASMBLOCK',0
d_RAWLINE db 'RAWLINE ',0
d_EXPRSTMT db 'EXPRSTMT',0
d_ARRAY db 'ARRAY',0
d_UNKNOWN db '???',0

; ---- debug checkpoint markers (ชั่วคราว ไว้ไล่ segfault) ----
dbg_on dd 0
dbg1 db '[dbg1 enter parse_program]',10,0
dbg2 db '[dbg2 enter parse_statement]',10,0
dbg3 db '[dbg3 enter p_vardecl]',10,0
dbg4 db '[dbg4 flags_done]',10,0
dbg5 db '[dbg5 got ident]',10,0
dbg6 db '[dbg6 before parse_expr]',10,0
dbg7 db '[dbg7 after parse_expr]',10,0
dbg8 db '[dbg8 before alloc_node]',10,0
dbg9 db '[dbg9 after alloc_node vardecl built]',10,0
dbgA db '[dbgA enter dump_ast]',10,0
dbgZ db '[dbgZ exit dump_ast]',10,0
dbgN db '[dbgN enter dump_node]',10,0

; (segment directive เดิมถูกตัดออก - ตอนนี้ main.asm เป็นคนคุม segment เอง
;  ไฟล์ .asm นี้มีแต่ data+code ปนกัน ไม่ประกาศ segment ของตัวเอง)


; ---- type keywords (code = index+1) ----
pending_type dd 0
type_kw_table:
    dq tk_int
    dq tk_byte
    dq tk_word
    dq tk_dword
    dq tk_qword
    dq tk_float
    dq tk_bool
    dq tk_str
    dq tk_ptr
    dq tk_arr
    dq tk_mcode
    dq 0
tk_int db 'int',0
tk_byte db 'byte',0
tk_word db 'word',0
tk_dword db 'dword',0
tk_qword db 'qword',0
tk_float db 'float',0
tk_bool db 'bool',0
tk_str db 'str',0
tk_ptr db 'ptr',0
tk_arr db 'arr',0
tk_mcode db 'mcode',0
d_MCODE db 'MCODE ',0
d_colon_type db ' :',0
d_CMDLIT db 'CMDLIT ',0
d_PROTECT db 'PROTECT',0
d_ALSO db 'ALSO ',0
extra_head dq 0
extra_tail dq 0
kwtxt_protect2 db 'protect',0
d_EMPTY db 'EMPTY',0
kwtxt_and db 'and',0
kwtxt_or db 'or',0
kwtxt_xor db 'xor',0
kwtxt_not db 'not',0
str_digit1 db '1',0
str_digit0 db '0',0

grp_first_ptr dq 0
grp_first_init dq 0
grp_is_first dd 0
grp_first_len dq 0
grp_zero db '0',0

par_kw db 'hardware',0,0,0,0
 db 'cpu',0,0,0,0,0,0,0,0,0
 db 'core',0,0,0,0,0,0,0,0
 db 'do.all',0,0,0,0,0,0
par_kl db 8,3,4,6

ls_get db 'list_get',0
ls_set db 'list_set',0
ls_put db 'list_put',0
ls_nn dd 0
ls_names dq 128 dup 0
grp_enum_next dd 0
en_n dd 0
en_tab dq 384 dup 0
hint_enum_amb db 'this enum name is in more than one group: write it with its group, e.g. Color.red',0
grp_pend_head dq 0
grp_pend_tail dq 0

hint_loadfile db 'a loaded file can only contain declarations: pub / scr / con / function (no print, return, if, while) - put those lines in the main file', 0

; optimisation switches (in:nofx ...) : name, bit of cg_off  (tools/axopt.py turns them off one by one to find the best mix)
knob_table:
    dq kn_nounroll, 512, kn_fold, 1, kn_fx, 2, kn_divk, 4, kn_nosave, 8, kn_inline, 16, kn_reg, 32, kn_peep, 64, kn_branch, 256, 0, 0
kn_nounroll db 'nounroll',0
kn_fold db 'nofold',0
kn_fx db 'nofx',0
kn_divk db 'nodivk',0
kn_nosave db 'nonosave',0
kn_inline db 'noinline',0
kn_reg db 'noreg',0
kn_peep db 'nopeep',0
kn_branch db 'nobranch',0
