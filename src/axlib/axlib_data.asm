; axlib_data - ข้อความ / ตาราง / ตัวแปรของ axlib
s_bits db 'bits',0
s_u8 db 'u8',0
s_u16 db 'u16',0
s_u32 db 'u32',0
s_i32 db 'i32',0
s_q db 'q',0
s_f64 db 'f64',0
s_f db 'f',0
s_int db 'int',0
s_reg db 'reg',0
s_while db 'while',0
s_if db 'if',0
s_else db 'else',0
s_end db 'end',0
s_break db 'break',0
s_continue db 'continue',0
s_return db 'return',0
s_asm db 'asm',0
s_sqrt db 'sqrt(',0
s_eq db '=',0
s_lt db '<',0
s_le db '<=',0
s_gt db '>',0
s_ge db '>=',0
s_eqeq db '==',0
s_ne db '!=',0
s_none db 'none',0
s_cmd db 'cmd ',0
s_indent db '  ',0
s_comma db ', ',0
s_comma_q db ', qword ',0
s_comma_b db ', byte ',0
s_comma_w db ', word ',0
s_comma_d db ', dword ',0
s_comma_r11 db ', r11',0
s_qword db 'qword ',0
s_mov db '  mov ',0
s_mov_q db '  mov qword ',0
s_mov_d db '  mov dword ',0
s_mov_r11 db '  mov r11, ',0
s_movq db '  movq ',0
s_movzx db '  movzx ',0
s_movsxd db '  movsxd ',0
s_movapd db '  movapd ',0
s_movsd db '  movsd ',0
s_movsd_m db '  movsd qword ',0
s_xorpd db '  xorpd ',0
s_andpd db '  andpd ',0
s_sqrtsd db '  sqrtsd ',0
s_imul db '  imul ',0
s_cmp db '  cmp ',0
s_ucomisd db '  ucomisd ',0
s_j db '  j',0
s_dotax db '.ax',0
s_labpre db '  .ax',0
s_jmpax db '  jmp .ax',0
s_jmpret db '  jmp .axret',10,0
s_retlab db '  .axret:',10,0
align 16
i_names:
  db '  add ',0,0,0,0,0,0,0,0,0,0
  db '  sub ',0,0,0,0,0,0,0,0,0,0
  db '  imul ',0,0,0,0,0,0,0,0,0
  db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  db '  and ',0,0,0,0,0,0,0,0,0,0
  db '  or ',0,0,0,0,0,0,0,0,0,0,0
  db '  xor ',0,0,0,0,0,0,0,0,0,0
  db '  shl ',0,0,0,0,0,0,0,0,0,0
  db '  shr ',0,0,0,0,0,0,0,0,0,0
  db '  sar ',0,0,0,0,0,0,0,0,0,0
f_names:
  db '  addsd ',0,0,0,0,0,0,0,0
  db '  subsd ',0,0,0,0,0,0,0,0
  db '  mulsd ',0,0,0,0,0,0,0,0
  db '  divsd ',0,0,0,0,0,0,0,0
jt_signed:   db 'ge ',0, 'g ',0,0, 'le ',0, 'l ',0,0, 'ne ',0, 'e ',0,0
jt_unsigned: db 'ae ',0, 'a ',0,0, 'be ',0, 'b ',0,0, 'ne ',0, 'e ',0,0
jt_float:    db 'be ',0, 'b ',0,0, 'be ',0, 'b ',0,0
o_add db '+',0
o_sub db '-',0
o_mul db '*',0
o_div db '/',0
o_and db '&',0
o_or db '|',0
o_xor db '^',0
o_shl db '<<',0
o_shr db '>>',0
o_sar db '>>>',0
align 8
op_codes dq o_add, o_sub, o_mul, o_div, o_and, o_or, o_xor, o_shl, o_shr, o_sar
r_r9 db 'r9',0
r_r10 db 'r10',0
r_rax db 'rax',0
r_rcx db 'rcx',0
r_rdx db 'rdx',0
r_r8 db 'r8',0
x_0 db 'xmm0',0
x_1 db 'xmm1',0
x_2 db 'xmm2',0
x_3 db 'xmm3',0
x_4 db 'xmm4',0
x_5 db 'xmm5',0
x_6 db 'xmm6',0
x_7 db 'xmm7',0
align 8
int_pool dq r_r9, r_r10
flt_pool dq x_0, x_1, x_2, x_3, x_4, x_5, x_6, x_7
arg_regs dq r_rax, r_rcx, r_rdx, r_r8
ok_int_regs db 'rax',0,'rcx',0,'rdx',0,'r8',0,'r9',0,'r10',0,0
; ---- ข้อความผิดพลาด ----
e_axl_big db 'the translated text is too large',0
e_axl_idlong db 'a name is longer than 31 characters',0
e_axl_dup db 'this name is already declared in this fn',0
e_axl_full db 'too many variables in one fn (limit 24)',0
e_axl_paren db 'expected a closing )',0
e_axl_elt db 'unknown memory type (use u8 u16 u32 i32 q f64)',0
e_axl_unk db 'unknown name (declare it with: int x   f64 x   reg x = rax)',0
e_axl_operand db 'a variable, a number, or [memory] was expected here',0
e_axl_memreg db 'inside [ ] only integer variables and numbers are allowed (not a f64)',0
e_axl_mem db 'a [memory] operand is not closed with ] or is too long',0
e_axl_dst db 'the left side must be a variable or [memory]',0
e_axl_src db 'this kind of value cannot be used here (check int / f64 / number / [memory])',0
e_axl_fimm db 'a f64 cannot take a number here: use  x = 0  or  x = bits(0x3FF0000000000000)',0
e_axl_store db 'only a 64-bit (q) or u32 store of an int variable is supported: use asm for narrower stores',0
e_axl_idiv db 'no integer division here: write the idiv in an asm line',0
e_axl_shift db 'a shift count must be a number (for a variable count write the shift in an asm line)',0
e_axl_fop db 'this operator does not work on f64 (use + - * / & ^)',0
e_axl_size db 'a memory operand of this operation must be q or f64',0
e_axl_alias db 'the destination is also the right side of - or / : use another variable',0
e_axl_3mem db 'a = b op c needs a variable on the left (not [memory])',0
e_axl_stmt db 'not a statement. forms:  a = b   a op= b   a = b op c   a = sqrt(b)   while/if/else/end/break/continue/return/asm/int/f64/reg',0
e_axl_extra db 'unexpected text at the end of the line',0
e_axl_sqrt db 'sqrt needs a f64 on the left and a f64 or f64[memory] inside',0
e_axl_cond db 'a condition is:  a < b   (< <= > >= == != and <u <=u >u >=u for ints; only < <= > >= for f64)',0
e_axl_fcmp db 'f64 can only be compared with < <= > >= (NaN is always false); for == use ulp_dist',0
e_axl_deep db 'blocks are nested more than 16 deep',0
e_axl_noblk db 'end / else without a matching if or while',0
e_axl_nowhile db 'break / continue outside a while',0
e_axl_noint db 'out of integer variables (2 are free: r9 r10). bind others with:  reg x = rdx',0
e_axl_noflt db 'out of f64 variables (xmm0-xmm7)',0
e_axl_declname db 'a variable name was expected',0
e_axl_regsyn db 'form:  reg name = rdx   (or xmm3)',0
e_axl_badreg db 'this register cannot be used: allowed rax rcx rdx r8 r9 r10 xmm0-xmm7 (rbx rbp rsp rsi rdi r12-r15 belong to the Aeloxis compiler; r11 is a scratch for bits())',0
e_axl_fnname db 'fn needs a name:  fn name(a, b)',0
e_axl_fnsyn db 'fn form:  fn name(a, b: f) [none|cpu|time|mem|os]',0
e_axl_args db 'a command takes at most 4 parameters',0
e_axl_open db 'a while / if block is not closed with end',0
e_axl_noend db 'the fn is not closed: add a line  end  (no indent) after it',0
align 8
include '../core/pk_keys.inc'
pk_qr_tab db 0,4,8,12, 1,5,9,13, 2,6,10,14, 3,7,11,15, 0,5,10,15, 1,6,11,12, 2,7,8,13, 3,4,9,14
align 8
axl_sp dq 0
axl_inp dq 0
axl_ine dq 0
axl_cur dq 0
axl_ls dq 0
axl_le dq 0
axl_cp dq 0
axl_lp0 dq 0
axl_line dq 0
axl_tp dq 0
axl_t_len dq 0
axl_res_ptr dq 0
axl_res_len dq 0
axl_err_msg dq 0
axl_err_line dq 0
axl_pre_n dq 0
axl_xreg dq 0
axl_mode dd 0
axl_in_fn dd 0
axl_nsym dd 0
axl_bsp dd 0
axl_bnext dd 0
axl_ret_used dd 0
axl_nflt dd 0
axl_decl_kind dd 0
axl_id: rb 32
axl_id2: rb 32
axl_id3: rb 32
axl_regtmp: rb 32
axl_fname: rb 32
axl_opw: rb 16
axl_tmp: rb 48
axl_op0: rb 128
axl_op1: rb 128
axl_op2: rb 128
axl_op3: rb 128
axl_syms: rb 32*AXL_SYM_MAX
axl_blk: rb 8*17
axl_pre: rb 512
