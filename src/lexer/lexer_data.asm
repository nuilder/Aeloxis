; lexer - DATA ----
; =================================================================
; pasm lexer.asm - tokenizer (ไม่มี format/entry - ถูก include จาก main.asm)
; หมายเหตุสถาปัตยกรรม: ตามแผนสุดท้าย lexer/parser จะย้ายไปอยู่ฝั่ง IDE
; (ทำหน้าที่ตรวจ syntax) ส่วน engine จะเหลือแค่ codegen รับ AST เข้ามา
; ตอนนี้ยังรวมกันเป็น pipeline เดียวเพื่อทดสอบ end-to-end ก่อน
; =================================================================

; (ค่าคงที่ย้ายไปอยู่ aeloxis.inc)


; ---- buffer สำหรับอ่านไฟล์จริงที่ส่งมาทาง argv[1] ----
; (statbuf/msg_usage/msg_openfail ย้ายไปอยู่ main.asm แล้ว เพราะเป็นเรื่อง CLI
;  ไม่ใช่หน้าที่ของ tokenizer)


token_count  dd 0

num_out_buf  rb 24
dbg_r12_val dq 0
dbg_hex_buf rb 16
str_nl_dbg db 10

; ---- keyword table (ตรงกับ KEYWORDS set ใน lexer.py) ----
kw_table:
    dq kw_scr, kw_pub, kw_con, kw_ghost, kw_nldel, kw_purge
    dq kw_If, kw_if2, kw_elif, kw_else, kw_for, kw_while, kw_function
    dq kw_return, kw_break, kw_continue, kw_do, kw_wait
    dq kw_protect, kw_assert, kw_type, kw_Size
    dq kw_In, kw_and, kw_or, kw_not, kw_xor
    dq kw_true, kw_false, kw_nl, kw_raw
    dq kw_asm64x, kw_asm86x
    dq kw_int, kw_byte, kw_word, kw_dword, kw_qword
    dq kw_float, kw_bool, kw_ptr, kw_arr, kw_mcode, kw_str
    dq 0

kw_scr db 'scr',0
kw_pub db 'pub',0
kw_con db 'con',0
kw_ghost db 'ghost',0
kw_nldel db 'nldel',0
kw_purge db 'purge',0
kw_If db 'If',0
kw_if2 db 'if',0
kw_elif db 'elif',0
kw_else db 'else',0
kw_for db 'for',0
kw_while db 'while',0
kw_function db 'function',0
kw_return db 'return',0
kw_break db 'break',0
kw_continue db 'continue',0
kw_do db 'do',0
kw_wait db 'wait',0
kw_protect db 'protect',0
kw_assert db 'assert',0
kw_type db 'type',0
kw_Size db 'Size',0
kw_In db 'In',0
kw_and db 'and',0
kw_or db 'or',0
kw_not db 'not',0
kw_xor db 'xor',0
kw_true db 'true',0
kw_false db 'false',0
kw_nl db 'nl',0
kw_raw db 'raw',0
kw_asm64x db 'asm64x',0
kw_asm86x db 'asm86x',0
kw_int db 'int',0
kw_byte db 'byte',0
kw_word db 'word',0
kw_dword db 'dword',0
kw_qword db 'qword',0
kw_float db 'float',0
kw_bool db 'bool',0
kw_ptr db 'ptr',0
kw_arr db 'arr',0
kw_mcode db 'mcode',0
kw_str db 'str',0

; ---- ข้อความ label ชนิด token (ใช้ตอนพิมพ์ debug) ----
type_names:
    dq s_NUMBER, s_STRING, s_CMDLIT, s_RAWSTRING, s_IDENT, s_KEYWORD
    dq s_EQ, s_COLON, s_DOT, s_COMMA, s_SEMI, s_LBRACE, s_RBRACE
    dq s_LPAREN, s_RPAREN, s_LBRACKET, s_RBRACKET
    dq s_PLUS, s_MINUS, s_STAR, s_SLASH, s_PERCENT
    dq s_PLUSPLUS, s_MINUSMINUS, s_EQEQ, s_NEQ, s_GT, s_LT, s_GE, s_LE
    dq s_EOF

s_NUMBER db 'NUMBER',0
s_STRING db 'STRING',0
s_CMDLIT db 'CMDLIT',0
s_RAWSTRING db 'RAWSTRING',0
s_IDENT db 'IDENT',0
s_KEYWORD db 'KEYWORD',0
s_EQ db 'EQ',0
s_COLON db 'COLON',0
s_DOT db 'DOT',0
s_COMMA db 'COMMA',0
s_SEMI db 'SEMI',0
s_LBRACE db 'LBRACE',0
s_RBRACE db 'RBRACE',0
s_LPAREN db 'LPAREN',0
s_RPAREN db 'RPAREN',0
s_LBRACKET db 'LBRACKET',0
s_RBRACKET db 'RBRACKET',0
s_PLUS db 'PLUS',0
s_MINUS db 'MINUS',0
s_STAR db 'STAR',0
s_SLASH db 'SLASH',0
s_PERCENT db 'PERCENT',0
s_PLUSPLUS db 'PLUSPLUS',0
s_MINUSMINUS db 'MINUSMINUS',0
s_EQEQ db 'EQEQ',0
s_NEQ db 'NEQ',0
s_GT db 'GT',0
s_LT db 'LT',0
s_GE db 'GE',0
s_LE db 'LE',0
s_EOF db 'EOF',0

str_line_prefix db '  L',0
str_colon db ':',9,0
str_quote db 39,0
str_nl db 10,0
str_space db ' ',0

; =================================================================


; tokenize(rdi=source_ptr) : รัน tokenizer เต็มรูปแบบ เขียนผลลง tokens_buf/token_count
; ตั้ง r12=source r13=line=1 r14=tokens_buf แล้ววนจนจบไฟล์ (ใส่ EOF token ปิดท้ายเสมอ)
