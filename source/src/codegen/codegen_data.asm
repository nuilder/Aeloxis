; codegen - DATA ----
; engine ปล่อยข้อความ asm (fasmg) ออก stdout  ->  fasmg แปลเป็น .bin
cg_mode dd 0
cg_use_os dd 0
cg_use_cpu dd 0
cg_use_time dd 0
cg_noopt dd 0
cg_unroll dd 1
cg_unl dd 0
cg_loops_seen dd 0
cg_uloops rd 64                   ; in:uLxF : (source line, factor) pairs
cg_off dd 0                        ; in:nofold(1) in:nofx(2) in:nodivk(4) in:nonosave(8) in:noinline(16) in:noreg(32) in:nopeep(64) in:nobranch(256) : switch off one optimisation each (used by tools/axopt.py)
cg_noexam dd 0
cg_exam_rep dd 0
cg_checked dd 0
cg_use_mem dd 0
cg_has_func dd 0
cg_os_only dd 0               ; 0 = ไม่จำกัด, 2 = in:linux, 3 = in:windows
cg_arg_idx dd 0
kwtxt_send db 'send',0
kwtxt_sendregisters db 'sendregisters',0
cg_lbl dd 0
cg_loop_depth dd 0
cg_pr_active dd 0
cg_pr_used dd 0
cg_pr_bad dd 0
cg_pc_n dd 0
cg_in_func dd 0
cg_fx_pos dq 0
cg_pr_isx dd 8 dup 0
cg_inl_np dd 0
cg_np_off dd 1
cg_use_protect dd 0
cg_prot_depth dd 0
cg_loop_pd dd 128 dup 0
cg_call_dir dd 0
cg_np_cur dd -1
cg_nm_n dd 0
cg_inl_pp dq 8 dup 0
cg_inl_pa dq 8 dup 0
cg_inl_cnt dd 8 dup 0
cg_cur_fn dq 0
cg_seen_n dd 0
cg_func_n dd 0
cg_scope dd 0
cg_cur_line dd 0
cg_err_msg dq 0
cg_err_name dq 0
cg_err_nlen dd 0
msg_cg_err db 'error line ',0
msg_cg_sep db ': ',0
msg_cg_q db "' ",0
msg_cg_q2 db "'",0
msg_cg_nl db 10,0
kwtxt_purge_dbg db 0
e_ret_one db 'return gives back ONE value only (to return several, put them in a group:  pub g = {a, b}  and return the address, or write them to memory)',0
e_undecl db 'is not declared (use pub/scr first)',0
e_const db 'is a constant and cannot be changed',0
e_purged db 'was deleted by purge - declare it again with pub/scr',0
e_already db 'is already declared',0
e_notnldel db 'does not hold nldel, so purge cannot delete it',0
e_toomany db 'too many variables (limit is 65536)',0
c_purged db '  ; purged ',0

e_sr_fmt  db "sendregisters: first argument must be a format like 'op:12-15,r1:8-11,r2:0-7'",0
e_sr_cnt  db 'sendregisters: the number of values does not match the number of fields',0
e_sr_val  db 'sendregisters: values must be numbers or |bits| constants',0
e_sr_bits db 'sendregisters: the number of bits in |...| does not match the total width of the fields',0
e_lim_tok  db 'file too large: more than 1048574 tokens (split it into smaller parts)',0
e_lim_node db 'file too large: more than 1048575 syntax nodes (split it into smaller parts)',0
e_lim_loop db 'loops are nested too deeply (limit is 128)',0
e_lim_func db 'too many functions (limit is 8192)',0
e_lim_slot db 'can hold at most 8 values (64 bytes) - send fewer values or use several variables',0

e_bi_args db 'wrong number of arguments for this built-in command (see docs: LANGUAGE.txt)',0
e_bi_swap db 'swap needs exactly two variable names, e.g. swap(a, b)',0
bin_abs db 'abs',0
bis_abs db '  mov rcx, rax',10,'  sar rcx, 63',10,'  xor rax, rcx',10,'  sub rax, rcx',10,0
bin_sign db 'sign',0
bis_sign db '  mov rcx, rax',10,'  sar rcx, 63',10,'  neg rax',10,'  shr rax, 63',10,'  or rax, rcx',10,0
bin_min db 'min',0
bis_min db '  cmp rax, rcx',10,'  cmovg rax, rcx',10,0
bin_max db 'max',0
bis_max db '  cmp rax, rcx',10,'  cmovl rax, rcx',10,0
bin_clamp db 'clamp',0
bis_clamp db '  cmp rax, rcx',10,'  cmovl rax, rcx',10,'  cmp rax, rdx',10,'  cmovg rax, rdx',10,0
bin_band db 'band',0
bis_band db '  and rax, rcx',10,0
bin_bor db 'bor',0
bis_bor db '  or rax, rcx',10,0
bin_bxor db 'bxor',0
bis_bxor db '  xor rax, rcx',10,0
bin_bnot db 'bnot',0
bis_bnot db '  not rax',10,0
bin_shl db 'shl',0
bis_shl db '  mov rdx, rax',10,'  shl rdx, cl',10,'  xor r8d, r8d',10,'  cmp rcx, 63',10,'  cmova rdx, r8',10,'  mov rax, rdx',10,0
bin_shr db 'shr',0
bis_shr db '  mov rdx, rax',10,'  shr rdx, cl',10,'  xor r8d, r8d',10,'  cmp rcx, 63',10,'  cmova rdx, r8',10,'  mov rax, rdx',10,0
bin_sar db 'sar',0
bis_sar db '  mov edx, 63',10,'  cmp rcx, 63',10,'  cmova rcx, rdx',10,'  sar rax, cl',10,0
bin_rol db 'rol',0
bis_rol db '  rol rax, cl',10,0
bin_ror db 'ror',0
bis_ror db '  ror rax, cl',10,0
bin_odd db 'odd',0
bis_odd db '  and eax, 1',10,0
bin_even db 'even',0
bis_even db '  not eax',10,'  and eax, 1',10,0
bin_swap db 'swap',0
bin_safe_add db 'safe_add',0
bis_safe_add db '  add rax, rcx',10,'  jo _aeloxis_overflow',10,0
bin_safe_sub db 'safe_sub',0
bis_safe_sub db '  sub rax, rcx',10,'  jo _aeloxis_overflow',10,0
bin_safe_mul db 'safe_mul',0
bis_safe_mul db '  imul rax, rcx',10,'  jo _aeloxis_overflow',10,0
bin_ensure db 'ensure',0
bis_ensure db '  test rax, rax',10,'  jz _aeloxis_assert',10,0
bin_list_new db 'list_new',0
bis_list_new db '  ir_need64',10,'  cmp rax, 1',10,'  jl _aeloxis_bounds',10,'  cmp rax, 100000',10,'  jg _aeloxis_oom',10,'  mov r9, rax',10,'  lea rax, [rax*8+16]',10,'  lea rcx, [rax+15]',10,'  and rcx, -16',10
 db '  mov rdx, [_aeloxis_arena_off]',10,'  lea r8, [rdx+rcx]',10,'  cmp r8, AEL_ARENA',10,'  ja _aeloxis_oom',10,'  mov [_aeloxis_arena_off], r8',10
 db '  lea rax, [_aeloxis_arena]',10,'  add rax, rdx',10,'  mov [rax], r9',10,0
bin_list_len db 'list_len',0
bis_list_len db '  ir_need64',10,'  test rax, rax',10,'  jz _aeloxis_bounds',10,'  lea r9, [_aeloxis_arena]',10,'  mov r10, rax',10,'  sub r10, r9',10,'  cmp r10, [_aeloxis_arena_off]',10,'  jae _aeloxis_bounds',10
 db '  mov rax, [rax+8]',10,0
bin_list_get db 'list_get',0
bis_list_get db '  ir_need64',10,'  xor r9d, r9d',10,'  test rax, rax',10,'  jz @f',10,'  mov r10, rax',10,'  lea r11, [_aeloxis_arena]',10,'  sub r10, r11',10,'  cmp r10, [_aeloxis_arena_off]',10,'  jae _aeloxis_bounds',10,10
 db '  cmp rcx, [rax+8]',10,'  jae @f',10,'  mov r9, [rax+rcx*8+16]',10,'@@:',10,'  mov rax, r9',10,0
bin_list_has db 'list_has',0
bis_list_has db '  ir_need64',10,'  xor r9d, r9d',10,'  test rax, rax',10,'  jz @f',10,'  mov r10, rax',10,'  lea r11, [_aeloxis_arena]',10,'  sub r10, r11',10,'  cmp r10, [_aeloxis_arena_off]',10,'  jae _aeloxis_bounds',10,10
 db '  cmp rcx, [rax+8]',10,'  jae @f',10,'  mov r9d, 1',10,'@@:',10,'  mov rax, r9',10,0
bin_list_cap db 'list_cap',0
bis_list_cap db '  ir_need64',10,'  test rax, rax',10,'  jz _aeloxis_bounds',10,'  mov r10, rax',10,'  lea r11, [_aeloxis_arena]',10,'  sub r10, r11',10,'  cmp r10, [_aeloxis_arena_off]',10,'  jae _aeloxis_bounds',10,10
 db '  mov rax, [rax]',10,0
bin_list_push db 'list_push',0
bis_list_push db '  ir_need64',10,'  test rax, rax',10,'  jz _aeloxis_bounds',10,'  mov r10, rax',10,'  lea r11, [_aeloxis_arena]',10,'  sub r10, r11',10,'  cmp r10, [_aeloxis_arena_off]',10,'  jae _aeloxis_bounds',10,10
 db '  mov r10, rax',10,'  mov eax, 1',10,'  lock xadd [r10+8], rax',10,'  cmp rax, [r10]',10,'  jae _aeloxis_bounds',10,'  mov [r10+rax*8+16], rcx',10,0
bin_list_pop db 'list_pop',0
bis_list_pop db '  ir_need64',10,'  test rax, rax',10,'  jz _aeloxis_bounds',10,'  mov r10, rax',10,'  lea r11, [_aeloxis_arena]',10,'  sub r10, r11',10,'  cmp r10, [_aeloxis_arena_off]',10,'  jae _aeloxis_bounds',10,10
 db '  mov r10, rax',10,'@@:',10,'  mov rax, [r10+8]',10,'  test rax, rax',10,'  jz @f',10,'  lea r9, [rax-1]',10,'  lock cmpxchg [r10+8], r9',10,'  jne @b',10,'  mov rax, [r10+r9*8+16]',10,'@@:',10,0
bin_list_clear db 'list_clear',0
bis_list_clear db '  ir_need64',10,'  test rax, rax',10,'  jz _aeloxis_bounds',10,'  mov r10, rax',10,'  lea r11, [_aeloxis_arena]',10,'  sub r10, r11',10,'  cmp r10, [_aeloxis_arena_off]',10,'  jae _aeloxis_bounds',10,10
 db '  mov r10, rax',10,'  mov rcx, [r10]',10,'  xor r9d, r9d',10,'@@:',10,'  mov qword [r10+r9*8+16], 0',10,'  inc r9',10,'  cmp r9, rcx',10,'  jb @b',10,'  mov qword [r10+8], 0',10,'  xor eax, eax',10,0
bin_list_set db 'list_set',0
bis_list_set db '  ir_need64',10,'  test rax, rax',10,'  jz _aeloxis_bounds',10,'  lea r9, [_aeloxis_arena]',10,'  mov r10, rax',10,'  sub r10, r9',10,'  cmp r10, [_aeloxis_arena_off]',10,'  jae _aeloxis_bounds',10
 db '  cmp rcx, [rax+8]',10,'  jae _aeloxis_bounds',10,'  mov [rax+rcx*8+16], rdx',10,'  mov rax, rdx',10,0
bin_list_put db 'list_put',0
bis_list_put db '  ir_need64',10,'  test rax, rax',10,'  jz _aeloxis_bounds',10,'  lea r9, [_aeloxis_arena]',10,'  mov r10, rax',10,'  sub r10, r9',10,'  cmp r10, [_aeloxis_arena_off]',10,'  jae _aeloxis_bounds',10
 db '  cmp rcx, [rax]',10,'  jae _aeloxis_bounds',10,'  mov [rax+rcx*8+16], rdx',10,'  mov r10, rax',10,'  mov rax, [r10+8]',10
 db '@@:',10,'  lea r9, [rcx+1]',10,'  cmp r9, rax',10,'  jbe @f',10,'  lock cmpxchg [r10+8], r9',10,'  jne @b',10,'@@:',10,'  mov rax, rdx',10,0
bin_check db 'check',0
bis_check db '  cmp rax, rcx',10,'  jae _aeloxis_bounds',10,0
bin_inrange db 'inrange',0
bis_inrange db '  cmp rax, rcx',10,'  setge r8b',10,'  cmp rax, rdx',10,'  setle al',10,'  and al, r8b',10,'  movzx eax, al',10,0
bin_pow2 db 'pow2',0
bis_pow2 db '  mov rcx, rax',10,'  mov eax, 1',10,'  shl rax, cl',10,'  xor edx, edx',10,'  cmp rcx, 63',10,'  cmova rax, rdx',10,0
bin_cycles db 'cycles',0
bis_cycles db '  rdtsc',10,'  shl rdx, 32',10,'  or rax, rdx',10,0
bin_core_id db 'core_id',0
bis_core_id db '  call _aeloxis_core_id',10,0
bin_core_count db 'core_count',0
bis_core_count db '  call _aeloxis_core_count',10,0
bin_pause db 'pause',0
bis_pause db '  pause',10,'  xor eax, eax',10,0
bin_cpuid db 'cpuid',0
bis_cpuid db '  mov r8, rcx',10,'  push rbx',10,'  xor ecx, ecx',10,'  cpuid',10,'  mov r9d, ebx',10,'  pop rbx',10
 db '  and r8d, 3',10,'  cmp r8d, 1',10,'  cmove eax, r9d',10,'  cmp r8d, 2',10,'  cmove eax, ecx',10,'  cmp r8d, 3',10,'  cmove eax, edx',10,0
bin_now_ms db 'now_ms',0
bis_now_ms db 'if TARGET = 2',10,'  sub rsp, 16',10,'  mov edi, 1',10,'  mov rsi, rsp',10,'  mov eax, 228',10,'  syscall',10
 db '  mov rax, [rsp+8]',10,'  xor edx, edx',10,'  mov ecx, 1000000',10,'  div rcx',10,'  mov r8, rax',10
 db '  mov rax, [rsp]',10,'  imul rax, rax, 1000',10,'  add rax, r8',10,'  add rsp, 16',10
 db 'else if TARGET = 1',10,'  push rbp',10,'  mov rbp, rsp',10,'  and rsp, -16',10,'  sub rsp, 48',10,'  call [GetTickCount]',10,'  mov eax, eax',10,'  mov rsp, rbp',10,'  pop rbp',10
 db 'else',10,'  xor eax, eax',10,'end if',10,0
bin_errcode db 'errcode',0
bin_tyield db 'thread.yield',0
bis_tyield db 'if TARGET = 2',10,'  mov eax, 24',10,'  syscall',10,'else if TARGET = 1',10,'  push rbp',10,'  mov rbp, rsp',10,'  and rsp, -16',10,'  sub rsp, 48',10,'  xor ecx, ecx',10,'  call [Sleep]',10,'  mov rsp, rbp',10,'  pop rbp',10,'end if',10,'  xor eax, eax',10,0
bis_errcode db '  mov rax, [_aeloxis_err]',10,0
bin_sleep db 'sleep',0
bis_sleep db 'if TARGET = 2',10,'  xor edx, edx',10,'  mov ecx, 1000',10,'  div rcx',10,'  imul rdx, rdx, 1000000',10,'  sub rsp, 16',10
 db '  mov [rsp], rax',10,'  mov [rsp+8], rdx',10,'  mov rdi, rsp',10,'  xor esi, esi',10,'  mov eax, 35',10,'  syscall',10,'  add rsp, 16',10
 db 'else if TARGET = 1',10,'  push rbp',10,'  mov rbp, rsp',10,'  and rsp, -16',10,'  sub rsp, 48',10,'  mov ecx, eax',10,'  call [Sleep]',10,'  mov rsp, rbp',10,'  pop rbp',10
 db 'end if',10,'  xor eax, eax',10,0
bin_alloc db 'alloc',0
bis_alloc db '  cmp rax, 0',10,'  jle _aeloxis_bounds',10,'  cmp rax, AEL_ARENA',10,'  ja _aeloxis_oom',10,'  lea rcx, [rax+15]',10,'  and rcx, -16',10
 db '  mov rdx, [_aeloxis_arena_off]',10,'  lea r8, [rdx+rcx]',10,'  cmp r8, AEL_ARENA',10,'  ja _aeloxis_oom',10,'  mov [_aeloxis_arena_off], r8',10
 db '  lea rax, [_aeloxis_arena]',10,'  add rax, rdx',10,0
bin_mark db 'mark',0
bis_mark db '  mov rax, [_aeloxis_arena_off]',10,0
bin_release db 'release',0
bis_release db '  mov rdx, [_aeloxis_arena_off]',10,'  cmp rax, rdx',10,'  ja _aeloxis_bounds',10,'  mov rcx, rdx',10,'  sub rcx, rax',10,'  push rdi',10
 db '  lea rdi, [_aeloxis_arena]',10,'  add rdi, rax',10,'  mov [_aeloxis_arena_off], rax',10,'  xor eax, eax',10,'  rep stosb',10,'  pop rdi',10,0
bin_peek db 'peek',0
bis_peek db '  add rax, rcx',10,'  lea rdx, [_aeloxis_arena]',10,'  sub rax, rdx',10,'  cmp rax, [_aeloxis_arena_off]',10,'  jae _aeloxis_bounds',10,'  movzx eax, byte [rdx+rax]',10,0
bin_poke db 'poke',0
bis_poke db '  add rax, rcx',10,'  lea rcx, [_aeloxis_arena]',10,'  sub rax, rcx',10,'  cmp rax, [_aeloxis_arena_off]',10,'  jae _aeloxis_bounds',10,'  mov [rcx+rax], dl',10,'  xor eax, eax',10,0
bin_peekq db 'peekq',0
bis_peekq db '  lea rax, [rax+rcx*8]',10,'  lea rdx, [_aeloxis_arena]',10,'  sub rax, rdx',10,'  cmp rax, [_aeloxis_arena_off]',10,'  jae _aeloxis_bounds',10
 db '  lea rcx, [rax+8]',10,'  cmp rcx, [_aeloxis_arena_off]',10,'  ja _aeloxis_bounds',10,'  mov rax, [rdx+rax]',10,0
bin_pokeq db 'pokeq',0
bis_pokeq db '  lea rax, [rax+rcx*8]',10,'  lea rcx, [_aeloxis_arena]',10,'  sub rax, rcx',10,'  cmp rax, [_aeloxis_arena_off]',10,'  jae _aeloxis_bounds',10
 db '  lea r8, [rax+8]',10,'  cmp r8, [_aeloxis_arena_off]',10,'  ja _aeloxis_bounds',10,'  mov [rcx+rax], rdx',10,'  xor eax, eax',10,0
bin_memleft db 'memleft',0
bis_memleft db '  mov eax, AEL_ARENA',10,'  sub rax, [_aeloxis_arena_off]',10,0
bin_strlen db 'strlen',0
bis_strlen db '  call _aeloxis_s_len',10,0
bin_streq db 'streq',0
bis_streq db '  call _aeloxis_s_eq',10,0
bin_strat db 'strat',0
bis_strat db '  call _aeloxis_s_at',10,0
bin_stoi db 'stoi',0
bis_stoi db '  call _aeloxis_s_stoi',10,0
bin_prints db 'prints',0
bis_prints db '  call _aeloxis_s_puts',10,0
bin_strcat db 'strcat',0
bis_strcat db '  call _aeloxis_s_cat',10,0
bin_substr db 'substr',0
bis_substr db '  call _aeloxis_s_sub',10,0
bin_itos db 'itos',0
bis_itos db '  call _aeloxis_s_itos',10,0
bin_strdup db 'strdup',0
bis_strdup db '  call _aeloxis_s_dup',10,0
bin_popcount db 'popcount',0
bis_popcount db '  popcnt rax, rax',10, 0
bin_clz db 'clz',0
bis_clz db '  bsr rdx, rax',10, '  mov rcx, -1',10, '  cmovz rdx, rcx',10, '  mov eax, 63',10, '  sub rax, rdx',10, 0
bin_ctz db 'ctz',0
bis_ctz db '  bsf rdx, rax',10, '  mov ecx, 64',10, '  cmovz rdx, rcx',10, '  mov rax, rdx',10, 0
bin_bswap64 db 'bswap64',0
bis_bswap64 db '  bswap rax',10, 0
bin_bitget db 'bitget',0
bis_bitget db '  xor edx, edx',10, '  bt rax, rcx',10, '  setc dl',10, '  mov rax, rdx',10, 0
bin_bitset db 'bitset',0
bis_bitset db '  bts rax, rcx',10, 0
bin_bitclr db 'bitclr',0
bis_bitclr db '  btr rax, rcx',10, 0
bin_bitflip db 'bitflip',0
bis_bitflip db '  btc rax, rcx',10, 0
bin_mulhi db 'mulhi',0
bis_mulhi db '  mul rcx',10, '  mov rax, rdx',10, 0
bin_ult db 'ult',0
bis_ult db '  cmp rax, rcx',10, '  setb al',10, '  movzx eax, al',10, 0
bin_crc32 db 'crc32',0
bis_crc32 db '  crc32 rax, rcx',10, '  mov eax, eax',10, 0
bin_rdtscp db 'rdtscp',0
bis_rdtscp db '  rdtscp',10, '  shl rdx, 32',10, '  or rax, rdx',10, 0
bin_cpuidx db 'cpuidx',0
bis_cpuidx db '  mov r8, rdx',10, '  mov r9, rcx',10, '  push rbx',10, '  mov ecx, r9d',10, '  cpuid',10, '  mov r10d, ebx',10, '  pop rbx',10, '  and r8d, 3',10, '  cmp r8d, 1',10, '  cmove eax, r10d',10, '  cmp r8d, 2',10, '  cmove eax, ecx',10, '  cmp r8d, 3',10, '  cmove eax, edx',10, 0
bin_cpuhas db 'cpuhas',0
bis_cpuhas db '  mov r9, rdx',10, '  mov r8, rcx',10, '  push rbx',10, '  xor ecx, ecx',10, '  cpuid',10, '  mov r10d, ebx',10, '  pop rbx',10, '  and r8d, 3',10, '  cmp r8d, 1',10, '  cmove eax, r10d',10, '  cmp r8d, 2',10, '  cmove eax, ecx',10, '  cmp r8d, 3',10, '  cmove eax, edx',10, '  bt rax, r9',10, '  setc al',10, '  movzx eax, al',10, 0
bin_seed db 'seed',0
bis_seed db '  mov ecx, 16',10, '@@:',10, '  rdseed rax',10, '  jc @f',10, '  pause',10, '  dec ecx',10, '  jnz @b',10, '  jmp _aeloxis_rng',10, '@@:',10, 0
bin_spin db 'spin',0
bis_spin db '  mov rcx, rax',10, '  test rcx, rcx',10, '  jle @f',10, '@@:',10, '  pause',10, '  dec rcx',10, '  jnz @b',10, '@@:',10, '  xor eax, eax',10, 0
bin_mfence db 'mfence',0
bis_mfence db '  mfence',10, '  xor eax, eax',10, 0
bin_lfence db 'lfence',0
bis_lfence db '  lfence',10, '  xor eax, eax',10, 0
bin_sfence db 'sfence',0
bis_sfence db '  sfence',10, '  xor eax, eax',10, 0
bin_prefetch db 'prefetch',0
bis_prefetch db '  prefetcht0 [rax]',10, '  xor eax, eax',10, 0
bin_flush db 'flush',0
bis_flush db '  clflush [rax]',10, '  xor eax, eax',10, 0
bin_rflags db 'rflags',0
bis_rflags db '  pushfq',10, '  pop rax',10, 0
bin_sp db 'sp',0
bis_sp db '  mov rax, rsp',10, 0
bin_ip db 'ip',0
bis_ip db '  lea rax, [$]',10, 0
bin_int3 db 'int3',0
bis_int3 db '  int3',10, '  xor eax, eax',10, 0
bin_ud2 db 'ud2',0
bis_ud2 db '  ud2',10, 0
bin_cli db 'cli',0
bis_cli db '  cli',10, '  xor eax, eax',10, 0
bin_sti db 'sti',0
bis_sti db '  sti',10, '  xor eax, eax',10, 0
bin_hlt db 'hlt',0
bis_hlt db '  hlt',10, '  xor eax, eax',10, 0
bin_inb db 'inb',0
bis_inb db '  mov edx, eax',10, '  xor eax, eax',10, '  in al, dx',10, 0
bin_inw db 'inw',0
bis_inw db '  mov edx, eax',10, '  xor eax, eax',10, '  in ax, dx',10, 0
bin_ind db 'ind',0
bis_ind db '  mov edx, eax',10, '  in eax, dx',10, 0
bin_outb db 'outb',0
bis_outb db '  mov edx, eax',10, '  mov eax, ecx',10, '  out dx, al',10, '  xor eax, eax',10, 0
bin_outw db 'outw',0
bis_outw db '  mov edx, eax',10, '  mov eax, ecx',10, '  out dx, ax',10, '  xor eax, eax',10, 0
bin_outd db 'outd',0
bis_outd db '  mov edx, eax',10, '  mov eax, ecx',10, '  out dx, eax',10, '  xor eax, eax',10, 0
bin_rdmsr db 'rdmsr',0
bis_rdmsr db '  mov ecx, eax',10, '  rdmsr',10, '  shl rdx, 32',10, '  or rax, rdx',10, 0
bin_wrmsr db 'wrmsr',0
bis_wrmsr db '  mov r8, rax',10, '  mov rax, rcx',10, '  mov rdx, rcx',10, '  shr rdx, 32',10, '  mov ecx, r8d',10, '  wrmsr',10, '  xor eax, eax',10, 0
bin_cr0 db 'cr0',0
bis_cr0 db '  mov rax, cr0',10, 0
bin_cr2 db 'cr2',0
bis_cr2 db '  mov rax, cr2',10, 0
bin_cr3 db 'cr3',0
bis_cr3 db '  mov rax, cr3',10, 0
bin_cr4 db 'cr4',0
bis_cr4 db '  mov rax, cr4',10, 0
bin_setcr0 db 'setcr0',0
bis_setcr0 db '  mov cr0, rax',10, '  xor eax, eax',10, 0
bin_setcr3 db 'setcr3',0
bis_setcr3 db '  mov cr3, rax',10, '  xor eax, eax',10, 0
bin_setcr4 db 'setcr4',0
bis_setcr4 db '  mov cr4, rax',10, '  xor eax, eax',10, 0
bin_lgdt db 'lgdt',0
bis_lgdt db '  lgdt [rax]',10, '  xor eax, eax',10, 0
bin_lidt db 'lidt',0
bis_lidt db '  lidt [rax]',10, '  xor eax, eax',10, 0
bin_invlpg db 'invlpg',0
bis_invlpg db '  invlpg [rax]',10, '  xor eax, eax',10, 0
bin_wbinvd db 'wbinvd',0
bis_wbinvd db '  wbinvd',10, '  xor eax, eax',10, 0
bin_cpubrand db 'cpubrand',0
bis_cpubrand db '  call _aeloxis_c_brand',10,0
bin_cpuvendor db 'cpuvendor',0
bis_cpuvendor db '  call _aeloxis_c_vendor',10,0
bin_wipe db 'wipe',0
bin_exit db 'exit',0
bin_random db 'random',0
bin_bswap32 db 'bswap32',0
bis_bswap32 db '  bswap eax',10,0
bin_rotl32 db 'rotl32',0
bis_rotl32 db '  rol eax, cl',10,0
bin_rotr32 db 'rotr32',0
bis_rotr32 db '  ror eax, cl',10,0
bin_parity db 'parity',0
bis_parity db '  popcnt rax, rax',10,'  and eax, 1',10,0
bin_sext8 db 'sext8',0
bis_sext8 db '  movsx rax, al',10,0
bin_sext16 db 'sext16',0
bis_sext16 db '  movsx rax, ax',10,0
bin_sext32 db 'sext32',0
bis_sext32 db '  movsxd rax, eax',10,0
bin_zext8 db 'zext8',0
bis_zext8 db '  movzx eax, al',10,0
bin_zext16 db 'zext16',0
bis_zext16 db '  movzx eax, ax',10,0
bin_zext32 db 'zext32',0
bis_zext32 db '  mov eax, eax',10,0
bin_pext db 'pext',0
bis_pext db '  pext rax, rax, rcx',10,0
bin_pdep db 'pdep',0
bis_pdep db '  pdep rax, rax, rcx',10,0
bin_xgetbv db 'xgetbv',0
bis_xgetbv db '  mov ecx, eax',10,'  xgetbv',10,'  shl rdx, 32',10,'  or rax, rdx',10,0
bin_rdpmc db 'rdpmc',0
bis_rdpmc db '  mov ecx, eax',10,'  rdpmc',10,'  shl rdx, 32',10,'  or rax, rdx',10,0
bin_rdfsbase db 'rdfsbase',0
bis_rdfsbase db '  rdfsbase rax',10,0
bin_rdgsbase db 'rdgsbase',0
bis_rdgsbase db '  rdgsbase rax',10,0
bin_wrfsbase db 'wrfsbase',0
bis_wrfsbase db '  wrfsbase rax',10,'  xor eax, eax',10,0
bin_wrgsbase db 'wrgsbase',0
bis_wrgsbase db '  wrgsbase rax',10,'  xor eax, eax',10,0
bin_cr8 db 'cr8',0
bis_cr8 db '  mov rax, cr8',10,0
bin_setcr8 db 'setcr8',0
bis_setcr8 db '  mov cr8, rax',10,'  xor eax, eax',10,0
bin_swapgs db 'swapgs',0
bis_swapgs db '  swapgs',10,'  xor eax, eax',10,0
bin_sgdt db 'sgdt',0
bis_sgdt db '  sgdt [rax]',10,'  xor eax, eax',10,0
bin_sidt db 'sidt',0
bis_sidt db '  sidt [rax]',10,'  xor eax, eax',10,0
bin_lldt db 'lldt',0
bis_lldt db '  lldt ax',10,'  xor eax, eax',10,0
bin_ltr db 'ltr',0
bis_ltr db '  ltr ax',10,'  xor eax, eax',10,0
bin_xchg db 'xchg',0
bis_xchg db '  xchg [rax], rcx',10,'  mov rax, rcx',10,0
bin_xadd db 'xadd',0
bis_xadd db '  lock xadd [rax], rcx',10,'  mov rax, rcx',10,0
bin_cas db 'cas',0
bis_cas db '  mov r8, rax',10,'  mov rax, rcx',10,'  lock cmpxchg [r8], rdx',10,0
bin_atomic_add db 'atomic_add',0
bis_atomic_add db '  lock add [rax], rcx',10,'  xor eax, eax',10,0
bin_movnti db 'movnti',0
bis_movnti db '  movnti [rax], rcx',10,'  xor eax, eax',10,0
bin_monitor db 'monitor',0
bis_monitor db '  xor ecx, ecx',10,'  xor edx, edx',10,'  monitor',10,'  xor eax, eax',10,0
bin_mwait db 'mwait',0
bis_mwait db '  xor eax, eax',10,'  xor ecx, ecx',10,'  mwait',10,'  xor eax, eax',10,0
align 8
bi_table:
    dq bin_abs, 1, bis_abs, 0
    dq bin_sign, 1, bis_sign, 0
    dq bin_min, 2, bis_min, 0
    dq bin_max, 2, bis_max, 0
    dq bin_clamp, 3, bis_clamp, 0
    dq bin_band, 2, bis_band, 0
    dq bin_bor, 2, bis_bor, 0
    dq bin_bxor, 2, bis_bxor, 0
    dq bin_bnot, 1, bis_bnot, 0
    dq bin_shl, 2, bis_shl, 0
    dq bin_shr, 2, bis_shr, 0
    dq bin_sar, 2, bis_sar, 0
    dq bin_rol, 2, bis_rol, 0
    dq bin_ror, 2, bis_ror, 0
    dq bin_odd, 1, bis_odd, 0
    dq bin_even, 1, bis_even, 0
    dq bin_safe_add, 2, bis_safe_add, 0
    dq bin_safe_sub, 2, bis_safe_sub, 0
    dq bin_safe_mul, 2, bis_safe_mul, 0
    dq bin_ensure, 1, bis_ensure, 0
    dq bin_check, 2, bis_check, 0
    dq bin_list_new, 1, bis_list_new, 3
    dq bin_list_len, 1, bis_list_len, 3
    dq bin_list_get, 2, bis_list_get, 3
    dq bin_list_set, 3, bis_list_set, 3
    dq bin_list_put, 3, bis_list_put, 3
    dq bin_list_has, 2, bis_list_has, 3
    dq bin_list_cap, 1, bis_list_cap, 3
    dq bin_list_push, 2, bis_list_push, 3
    dq bin_list_pop, 1, bis_list_pop, 3
    dq bin_list_clear, 1, bis_list_clear, 3
    dq bin_inrange, 3, bis_inrange, 0
    dq bin_pow2, 1, bis_pow2, 0
    dq bin_wipe, 1, 1, 0
    dq bin_exit, 1, 2, 0
    dq bin_random, 0, 3, 0
    dq bin_swap, 2, 0, 0
    dq bin_cycles, 0, bis_cycles, 1
    dq bin_pause, 0, bis_pause, 1
    dq bin_core_id, 0, bis_core_id, 10
    dq bin_core_count, 0, bis_core_count, 10
    dq bin_cpuid, 2, bis_cpuid, 1
    dq bin_now_ms, 0, bis_now_ms, 2
    dq bin_sleep, 1, bis_sleep, 2
    dq bin_errcode, 0, bis_errcode, 9
    dq bin_tyield, 0, bis_tyield, 9
    dq bin_alloc, 1, bis_alloc, 3
    dq bin_mark, 0, bis_mark, 3
    dq bin_release, 1, bis_release, 3
    dq bin_peek, 2, bis_peek, 3
    dq bin_poke, 3, bis_poke, 3
    dq bin_peekq, 2, bis_peekq, 3
    dq bin_pokeq, 3, bis_pokeq, 3
    dq bin_memleft, 0, bis_memleft, 3
    dq bin_strlen, 1, bis_strlen, 5
    dq bin_streq, 2, bis_streq, 5
    dq bin_strat, 2, bis_strat, 5
    dq bin_stoi, 1, bis_stoi, 5
    dq bin_prints, 1, bis_prints, 7
    dq bin_strcat, 2, bis_strcat, 6
    dq bin_substr, 3, bis_substr, 6
    dq bin_itos, 1, bis_itos, 6
    dq bin_strdup, 1, bis_strdup, 6
    dq bin_popcount, 1, bis_popcount, 1
    dq bin_clz, 1, bis_clz, 1
    dq bin_ctz, 1, bis_ctz, 1
    dq bin_bswap64, 1, bis_bswap64, 1
    dq bin_bitget, 2, bis_bitget, 1
    dq bin_bitset, 2, bis_bitset, 1
    dq bin_bitclr, 2, bis_bitclr, 1
    dq bin_bitflip, 2, bis_bitflip, 1
    dq bin_mulhi, 2, bis_mulhi, 1
    dq bin_ult, 2, bis_ult, 1
    dq bin_crc32, 2, bis_crc32, 1
    dq bin_rdtscp, 0, bis_rdtscp, 1
    dq bin_cpuidx, 3, bis_cpuidx, 1
    dq bin_cpuhas, 3, bis_cpuhas, 1
    dq bin_seed, 0, bis_seed, 1
    dq bin_spin, 1, bis_spin, 1
    dq bin_mfence, 0, bis_mfence, 1
    dq bin_lfence, 0, bis_lfence, 1
    dq bin_sfence, 0, bis_sfence, 1
    dq bin_prefetch, 1, bis_prefetch, 1
    dq bin_flush, 1, bis_flush, 1
    dq bin_rflags, 0, bis_rflags, 1
    dq bin_sp, 0, bis_sp, 1
    dq bin_ip, 0, bis_ip, 1
    dq bin_int3, 0, bis_int3, 1
    dq bin_ud2, 0, bis_ud2, 1
    dq bin_cli, 0, bis_cli, 1
    dq bin_sti, 0, bis_sti, 1
    dq bin_hlt, 0, bis_hlt, 1
    dq bin_inb, 1, bis_inb, 1
    dq bin_inw, 1, bis_inw, 1
    dq bin_ind, 1, bis_ind, 1
    dq bin_outb, 2, bis_outb, 1
    dq bin_outw, 2, bis_outw, 1
    dq bin_outd, 2, bis_outd, 1
    dq bin_rdmsr, 1, bis_rdmsr, 1
    dq bin_wrmsr, 2, bis_wrmsr, 1
    dq bin_cr0, 0, bis_cr0, 1
    dq bin_cr2, 0, bis_cr2, 1
    dq bin_cr3, 0, bis_cr3, 1
    dq bin_cr4, 0, bis_cr4, 1
    dq bin_setcr0, 1, bis_setcr0, 1
    dq bin_setcr3, 1, bis_setcr3, 1
    dq bin_setcr4, 1, bis_setcr4, 1
    dq bin_lgdt, 1, bis_lgdt, 1
    dq bin_lidt, 1, bis_lidt, 1
    dq bin_invlpg, 1, bis_invlpg, 1
    dq bin_wbinvd, 0, bis_wbinvd, 1
    dq bin_cpubrand, 0, bis_cpubrand, 8
    dq bin_cpuvendor, 0, bis_cpuvendor, 8
    dq bin_bswap32, 1, bis_bswap32, 1
    dq bin_rotl32, 2, bis_rotl32, 1
    dq bin_rotr32, 2, bis_rotr32, 1
    dq bin_parity, 1, bis_parity, 1
    dq bin_sext8, 1, bis_sext8, 1
    dq bin_sext16, 1, bis_sext16, 1
    dq bin_sext32, 1, bis_sext32, 1
    dq bin_zext8, 1, bis_zext8, 1
    dq bin_zext16, 1, bis_zext16, 1
    dq bin_zext32, 1, bis_zext32, 1
    dq bin_pext, 2, bis_pext, 1
    dq bin_pdep, 2, bis_pdep, 1
    dq bin_xgetbv, 1, bis_xgetbv, 1
    dq bin_rdpmc, 1, bis_rdpmc, 1
    dq bin_rdfsbase, 0, bis_rdfsbase, 1
    dq bin_rdgsbase, 0, bis_rdgsbase, 1
    dq bin_wrfsbase, 1, bis_wrfsbase, 1
    dq bin_wrgsbase, 1, bis_wrgsbase, 1
    dq bin_cr8, 0, bis_cr8, 1
    dq bin_setcr8, 1, bis_setcr8, 1
    dq bin_swapgs, 0, bis_swapgs, 1
    dq bin_sgdt, 1, bis_sgdt, 1
    dq bin_sidt, 1, bis_sidt, 1
    dq bin_lldt, 1, bis_lldt, 1
    dq bin_ltr, 1, bis_ltr, 1
    dq bin_xchg, 2, bis_xchg, 1
    dq bin_xadd, 2, bis_xadd, 1
    dq bin_cas, 3, bis_cas, 1
    dq bin_atomic_add, 2, bis_atomic_add, 1
    dq bin_movnti, 2, bis_movnti, 1
    dq bin_monitor, 1, bis_monitor, 1
    dq bin_mwait, 0, bis_mwait, 1
    dq 0, 0, 0, 0

e_bi_needs_cpu db 'needs the line  in:cpu  at the top',0
e_bi_needs_time db 'needs the line  in:time  at the top',0
kwtxt_print db 'print',0
e_print_os db 'print needs the line  in:os  at the top (programs without it never touch an OS)',0
e_send_val db 'send(, ...) only takes plain numbers and "text" (it puts bytes in the file); to show a value while the program runs use print(...) with in:os',0
print_helpers db '_aeloxis_write:',10
 db '  test edx, edx',10,'  jg _aeloxis_write_go',10,'  ret',10,'_aeloxis_write_go:',10
 db 'if TARGET = 1',10
 db '  push rbp',10,'  mov rbp, rsp',10,'  and rsp, -16',10,'  sub rsp, 48',10
 db '  mov edi, edx',10,'  mov ecx, -11',10,'  call [GetStdHandle]',10
 db '  mov rcx, rax',10,'  mov rdx, rsi',10,'  mov r8d, edi',10,'  lea r9, [rsp+40]',10
 db '  mov qword [rsp+32], 0',10,'  call [WriteFile]',10,'  mov rsp, rbp',10,'  pop rbp',10,'  ret',10
 db 'else if TARGET = 2',10
 db '  mov edx, edx',10,'  mov eax, 1',10,'  mov edi, 1',10,'  syscall',10,'  ret',10
 db 'else',10,'  ret',10,'end if',10
 db '_aeloxis_print_num:',10
 db '  push rbp',10,'  mov rbp, rsp',10,'  sub rsp, 48',10
 db '  mov r8, rax',10,'  test rax, rax',10,'  jns _apn_pos',10,'  neg rax',10,'_apn_pos:',10
 db '  lea rsi, [rbp-1]',10,'  mov ecx, 10',10
 db '_apn_dig:',10,'  xor edx, edx',10,'  div rcx',10,'  add dl, 48',10,'  mov [rsi], dl',10,'  dec rsi',10
 db '  test rax, rax',10,'  jnz _apn_dig',10
 db '  test r8, r8',10,'  jns _apn_ns',10,'  mov byte [rsi], 45',10,'  dec rsi',10,'_apn_ns:',10
 db '  inc rsi',10,'  mov rdx, rbp',10,'  sub rdx, rsi',10,'  call _aeloxis_write',10
 db '  mov rsp, rbp',10,'  pop rbp',10,'  ret',10,0
e_unknown_cmd db 'is not a known command or function (check the spelling - see docs\LANGUAGE.txt)',0
e_bi_wipe db 'wipe needs one variable name, e.g. wipe(secret)',0
e_exit_os db 'exit needs the line  in:os  at the top (programs without it never touch an OS)',0
e_func_dup db 'is already declared as a function (each function needs its own name)',0

asm_deny_tab:
 db 'include',0
 db 'format',0
 db 'section',0
 db 'segment',0
 db 'org',0
 db 'entry',0
 db 'macro',0
 db 'calminstruction',0
 db 'virtual',0
 db 'load',0
 db 'store',0
 db 'restore',0
 db 'purge',0
 db 'define',0
 db 'namespace',0
 db 'repeat',0
 db 'iterate',0
 db 'rept',0
 db 'irp',0
 db 'irps',0
 db 'match',0
 db 'rawmatch',0
 db 'postpone',0
 db 'struc',0
 db 'restruc',0
 db 'local',0
 db 'element',0
 db 'file',0
 db 'eval',0
 db 'esc',0
 db 'if',0
 db 'else',0
 db 'end',0
 db 'assert',0
 db 'err',0
 db 'display',0
 db 'irpv',0
 db 'rmatch',0
 db 0
asm_eq_txt db '=',0
e_asm86 db 'asm86x blocks are not supported yet (only asm64x with in:cpu)',0
e_asm_cpu db 'asm64x needs the line  in:cpu  at the top',0
e_asm_deny db 'is not allowed inside asm64x (it would change how the whole file is assembled)',0

kwtxt_goto db 'goto',0
kwtxt_label db 'label',0
e_ul_dup db 'label is defined twice in the same function (every label name must be unique there)',0
e_ul_many db 'too many labels (limit 8192)',0
e_prot_os db 'protect( ) needs the line  in:os  (it catches run-time errors with the OS crash handler)',0
e_thread_later db 'thread: blocks are not in version 1.0 yet (planned for 1.1) : use hardware:cpu:core:do.all { } for parallel work',0
e_prot_goto db 'goto cannot jump out of / inside protect( ): use break or return, or move the label',0
e_prot_arch db 'protect( ) is x86-64 only for now',0
e_ul_none db 'goto: there is no label with this name in this function (write  label name:  somewhere in it)',0
e_ul_in db 'goto cannot jump into a for/while loop from outside it (the label is inside a loop this goto is not in)',0
e_oom_msg_dummy db 0
cg_tmpb db 0

cg_use_str dd 0
cg_use_fp dd 0
cg_float_off dd 0
e_bi_needs_os db 'needs the line  in:os  at the top',0
str_helpers_a:
 db '_aeloxis_s_len:',10
 db '  xor ecx, ecx',10
 db '_asl_l:',10
 db '  cmp byte [rax+rcx], 0',10
 db '  je _asl_d',10
 db '  inc rcx',10
 db '  jmp _asl_l',10
 db '_asl_d:',10
 db '  mov rax, rcx',10
 db '  ret',10
 db '_aeloxis_s_eq:',10
 db '  xor edx, edx',10
 db '_ase_l:',10
 db '  mov r8b, [rax+rdx]',10
 db '  cmp r8b, [rcx+rdx]',10
 db '  jne _ase_no',10
 db '  test r8b, r8b',10
 db '  jz _ase_yes',10
 db '  inc rdx',10
 db '  jmp _ase_l',10
 db '_ase_yes:',10
 db '  mov eax, 1',10
 db '  ret',10
 db '_ase_no:',10
 db '  xor eax, eax',10
 db '  ret',10
 db '_aeloxis_s_at:',10
 db '  mov r8, rax',10
 db '  mov r9, rcx',10
 db '  call _aeloxis_s_len',10
 db '  cmp r9, rax',10
 db '  jae _aeloxis_bounds',10
 db '  movzx eax, byte [r8+r9]',10
 db '  ret',10
 db '_aeloxis_s_stoi:',10
 db '  xor edx, edx',10
 db '  xor r8d, r8d',10
 db '  cmp byte [rax], 45',10
 db '  jne _ass_l',10
 db '  inc rax',10
 db '  mov r8d, 1',10
 db '_ass_l:',10
 db '  movzx ecx, byte [rax]',10
 db '  sub ecx, 48',10
 db '  cmp ecx, 9',10
 db '  ja _ass_d',10
 db '  imul rdx, rdx, 10',10
 db '  add rdx, rcx',10
 db '  inc rax',10
 db '  jmp _ass_l',10
 db '_ass_d:',10
 db '  mov rax, rdx',10
 db '  test r8d, r8d',10
 db '  jz _ass_e',10
 db '  neg rax',10
 db '_ass_e:',10
 db '  ret',10
 db 0
str_helpers_b:
 db '_aeloxis_s_alloc:',10
 db '  cmp rcx, AEL_ARENA',10
 db '  ja _aeloxis_oom',10
 db '  lea rdx, [rcx+15]',10
 db '  and rdx, -16',10
 db '  mov rax, [_aeloxis_arena_off]',10
 db '  lea r8, [rax+rdx]',10
 db '  cmp r8, AEL_ARENA',10
 db '  ja _aeloxis_oom',10
 db '  mov [_aeloxis_arena_off], r8',10
 db '  lea rdx, [_aeloxis_arena]',10
 db '  add rax, rdx',10
 db '  ret',10
 db '_aeloxis_s_cat:',10
 db '  push rbx',10
 db '  push r12',10
 db '  push r13',10
 db '  push r14',10
 db '  push rsi',10
 db '  push rdi',10
 db '  mov r12, rax',10
 db '  mov r13, rcx',10
 db '  mov rax, r12',10
 db '  call _aeloxis_s_len',10
 db '  mov rbx, rax',10
 db '  mov rax, r13',10
 db '  call _aeloxis_s_len',10
 db '  mov r14, rax',10
 db '  lea rcx, [rbx+r14+1]',10
 db '  call _aeloxis_s_alloc',10
 db '  mov rdx, rax',10
 db '  mov rdi, rax',10
 db '  mov rsi, r12',10
 db '  mov rcx, rbx',10
 db '  rep movsb',10
 db '  mov rsi, r13',10
 db '  mov rcx, r14',10
 db '  rep movsb',10
 db '  mov byte [rdi], 0',10
 db '  mov rax, rdx',10
 db '  pop rdi',10
 db '  pop rsi',10
 db '  pop r14',10
 db '  pop r13',10
 db '  pop r12',10
 db '  pop rbx',10
 db '  ret',10
 db '_aeloxis_s_sub:',10
 db '  push rbx',10
 db '  push r12',10
 db '  push r13',10
 db '  push r14',10
 db '  push rsi',10
 db '  push rdi',10
 db '  mov r12, rax',10
 db '  mov r13, rcx',10
 db '  mov r14, rdx',10
 db '  mov rax, r12',10
 db '  call _aeloxis_s_len',10
 db '  mov rbx, rax',10
 db '  cmp r13, rbx',10
 db '  ja _aeloxis_bounds',10
 db '  test r14, r14',10
 db '  js _aeloxis_bounds',10
 db '  mov rax, rbx',10
 db '  sub rax, r13',10
 db '  cmp r14, rax',10
 db '  cmova r14, rax',10
 db '  lea rcx, [r14+1]',10
 db '  call _aeloxis_s_alloc',10
 db '  mov rdx, rax',10
 db '  mov rdi, rax',10
 db '  lea rsi, [r12+r13]',10
 db '  mov rcx, r14',10
 db '  rep movsb',10
 db '  mov byte [rdi], 0',10
 db '  mov rax, rdx',10
 db '  pop rdi',10
 db '  pop rsi',10
 db '  pop r14',10
 db '  pop r13',10
 db '  pop r12',10
 db '  pop rbx',10
 db '  ret',10
 db '_aeloxis_s_dup:',10
 db '  push rbx',10
 db '  push rsi',10
 db '  push rdi',10
 db '  mov rsi, rax',10
 db '  call _aeloxis_s_len',10
 db '  lea rcx, [rax+1]',10
 db '  mov rbx, rcx',10
 db '  call _aeloxis_s_alloc',10
 db '  mov rdi, rax',10
 db '  mov rdx, rax',10
 db '  mov rcx, rbx',10
 db '  rep movsb',10
 db '  mov rax, rdx',10
 db '  pop rdi',10
 db '  pop rsi',10
 db '  pop rbx',10
 db '  ret',10
 db '_aeloxis_s_itos:',10
 db '  push rbx',10
 db '  push rsi',10
 db '  push rdi',10
 db '  sub rsp, 48',10
 db '  mov r8, rax',10
 db '  test rax, rax',10
 db '  jns _asi_p',10
 db '  neg rax',10
 db '_asi_p:',10
 db '  lea rsi, [rsp+40]',10
 db '  mov byte [rsi], 0',10
 db '  mov ecx, 10',10
 db '_asi_d:',10
 db '  xor edx, edx',10
 db '  div rcx',10
 db '  add dl, 48',10
 db '  dec rsi',10
 db '  mov [rsi], dl',10
 db '  test rax, rax',10
 db '  jnz _asi_d',10
 db '  test r8, r8',10
 db '  jns _asi_n',10
 db '  dec rsi',10
 db '  mov byte [rsi], 45',10
 db '_asi_n:',10
 db '  lea rcx, [rsp+41]',10
 db '  sub rcx, rsi',10
 db '  mov rbx, rcx',10
 db '  call _aeloxis_s_alloc',10
 db '  mov rdi, rax',10
 db '  mov rdx, rax',10
 db '  mov rcx, rbx',10
 db '  rep movsb',10
 db '  mov rax, rdx',10
 db '  add rsp, 48',10
 db '  pop rdi',10
 db '  pop rsi',10
 db '  pop rbx',10
 db '  ret',10
 db 0
str_helpers_c:
 db '_aeloxis_s_puts:',10
 db '  mov rsi, rax',10
 db '  call _aeloxis_s_len',10
 db '  mov edx, eax',10
 db '  call _aeloxis_write',10
 db '  xor eax, eax',10
 db '  ret',10
 db 0
svn_strcat db 'strcat',0
svn_substr db 'substr',0
svn_itos db 'itos',0
svn_strdup db 'strdup',0

cpu_helpers:
 db '_aeloxis_c_brand:',10
 db '  push rbx',10
 db '  push rsi',10
 db '  push rdi',10
 db '  mov ecx, 49',10
 db '  call _aeloxis_s_alloc',10
 db '  mov rsi, rax',10
 db '  mov r8d, 80000002h',10
 db '_acb_l:',10
 db '  mov eax, r8d',10
 db '  push rbx',10
 db '  push rsi',10
 db '  cpuid',10
 db '  pop rsi',10
 db '  mov [rsi], eax',10
 db '  mov [rsi+4], ebx',10
 db '  mov [rsi+8], ecx',10
 db '  mov [rsi+12], edx',10
 db '  pop rbx',10
 db '  add rsi, 16',10
 db '  inc r8d',10
 db '  cmp r8d, 80000005h',10
 db '  jb _acb_l',10
 db '  mov rax, rsi',10
 db '  sub rax, 48',10
 db '  pop rdi',10
 db '  pop rsi',10
 db '  pop rbx',10
 db '  ret',10
 db '_aeloxis_c_vendor:',10
 db '  push rbx',10
 db '  push rsi',10
 db '  mov ecx, 13',10
 db '  call _aeloxis_s_alloc',10
 db '  mov rsi, rax',10
 db '  push rbx',10
 db '  xor eax, eax',10
 db '  cpuid',10
 db '  mov [rsi], ebx',10
 db '  mov [rsi+4], edx',10
 db '  mov [rsi+8], ecx',10
 db '  pop rbx',10
 db '  mov rax, rsi',10
 db '  pop rsi',10
 db '  pop rbx',10
 db '  ret',10
 db 0
cg_use_cpuh dd 0

cg_use_lib dd 0
cg_lib_i dd 0
e_lib_params db 'is exported to other languages, so it can take at most 4 parameters',0
lib_pro db '  push rbx',10,'  push rbp',10,'  push rdi',10,'  push rsi',10,'  push r12',10,'  push r13',10,'  push r14',10,'  push r15',10,'  sub rsp, 8',10,0
lib_epi db '  add rsp, 8',10,'  pop r15',10,'  pop r14',10,'  pop r13',10,'  pop r12',10,'  pop rsi',10,'  pop rdi',10,'  pop rbp',10,'  pop rbx',10,'  ret',10,0
lr_rcx db 'rcx',0
lr_rdx db 'rdx',0
lr_r8 db 'r8',0
lr_r9 db 'r9',0
lr_rdi db 'rdi',0
lr_rsi db 'rsi',0
lib_regs_win dq lr_rcx, lr_rdx, lr_r8, lr_r9
lib_regs_sys dq lr_rdi, lr_rsi, lr_rdx, lr_rcx

bios_blob:
  file '../boot/bios_boot.inc'
  db 0

ir_blob:
  file '../ir/ir.inc'
  file '../ir/ir_x86.inc'
  file '../ir/ir_a64.inc'
  file '../ir/ir_fuse.inc'
  db 0

par_helpers:
 db '_aeloxis_par_init:',10
 db '  cmp dword [_aeloxis_par_n], 0',10
 db '  jne .ret',10
 db 'if TARGET = 2',10
 db '  sub rsp, 136',10
 db '  mov eax, 204',10
 db '  xor edi, edi',10
 db '  mov esi, 128',10
 db '  mov rdx, rsp',10
 db '  syscall',10
 db '  mov ecx, 1',10
 db '  test rax, rax',10
 db '  jle .got',10
 db '  xor ecx, ecx',10
 db '  mov r8, rax',10
 db '  shr r8, 3',10
 db '  xor edx, edx',10
 db '.cnt:',10
 db '  cmp edx, r8d',10
 db '  jae .cnt_end',10
 db '  popcnt rax, qword [rsp+rdx*8]',10
 db '  add ecx, eax',10
 db '  inc edx',10
 db '  jmp .cnt',10
 db '.cnt_end:',10
 db '  test ecx, ecx',10
 db '  jnz .got',10
 db '  mov ecx, 1',10
 db '.got:',10
 db '  add rsp, 136',10
 db 'else if TARGET = 1',10
 db '  push rbx',10
 db '  mov rbx, rsp',10
 db '  and rsp, -16',10
 db '  sub rsp, 96',10
 db '  lea rcx, [rsp+32]',10
 db '  call [GetSystemInfo]',10
 db '  mov ecx, [rsp+64]',10
 db '  mov rsp, rbx',10
 db '  pop rbx',10
 db '  test ecx, ecx',10
 db '  jnz .got',10
 db '  mov ecx, 1',10
 db '.got:',10
 db 'else',10
 db '  err "hardware:cpu:core:do.all needs a Windows .exe or a Linux .elf (it cannot be a raw .bin / .efi: the OS starts the other cores)"',10
 db 'end if',10
 db '  cmp ecx, 64',10
 db '  jbe .cap',10
 db '  mov ecx, 64',10
 db '.cap:',10
 db '  mov [_aeloxis_par_n], ecx',10
 db '.ret:',10
 db '  ret',10
 db '_aeloxis_core_count:',10
 db '  call _aeloxis_par_init',10
 db '  mov eax, [_aeloxis_par_n]',10
 db '  ret',10
 db '_aeloxis_core_id:',10
 db '  mov rcx, rsp',10
 db '  lea rdx, [_aeloxis_par_stk]',10
 db '  xor eax, eax',10
 db '.l:',10
 db '  cmp eax, 63',10
 db '  jae .main',10
 db '  mov r8, [rdx+rax*8]',10
 db '  test r8, r8',10
 db '  jz .main',10
 db '  mov r9, rcx',10
 db '  sub r9, r8',10
 db '  cmp r9, _AEL_STK',10
 db '  jb .hit',10
 db '  inc eax',10
 db '  jmp .l',10
 db '.hit:',10
 db '  inc eax',10
 db '  ret',10
 db '.main:',10
 db '  xor eax, eax',10
 db '  ret',10
 db 'if TARGET = 2',10
 db '_aeloxis_par:',10
 db '  push rbx',10
 db '  push r12',10
 db '  push r13',10
 db '  push r14',10
 db '  push rbp',10
 db '  mov [_aeloxis_par_fn], rax',10
 db '  call _aeloxis_par_init',10
 db '  mov r12d, [_aeloxis_par_n]',10
 db 'if _AEL_FLOOR',10
 db '  mov r13, [_aeloxis_stack_floor]',10
 db '  mov qword [_aeloxis_stack_floor], 0',10
 db 'end if',10
 db '  lea r14, [_aeloxis_par_stk]',10
 db '  lea eax, [r12-1]',10
 db '  mov [_aeloxis_par_left], eax',10
 db '  mov ebx, 1',10
 db '.spawn:',10
 db '  cmp ebx, r12d',10
 db '  jae .run',10
 db '  mov rax, [r14+rbx*8-8]',10
 db '  test rax, rax',10
 db '  jnz .have',10
 db '  mov eax, 9',10
 db '  xor edi, edi',10
 db '  mov esi, _AEL_STK + _AEL_REP',10
 db '  mov edx, 3',10
 db '  mov r10d, 22h',10
 db '  mov r8, -1',10
 db '  xor r9d, r9d',10
 db '  syscall',10
 db '  cmp rax, -4096',10
 db '  ja _aeloxis_oom',10
 db '  mov [r14+rbx*8-8], rax',10
 db '  lea rcx, [rax+_AEL_STK]',10
 db '  lea rdx, [_aeloxis_slots]',10
 db '  sub rcx, rdx',10
 db '  lea rdx, [_aeloxis_par_dl]',10
 db '  mov [rdx+rbx*8-8], rcx',10
 db '  mov rdi, rax',10
 db '  mov esi, 4096',10
 db '  xor edx, edx',10
 db '  mov eax, 10',10
 db '  syscall',10
 db '  mov rax, [r14+rbx*8-8]',10
 db '.have:',10
 db '  lea rsi, [rax+_AEL_STK]',10
 db '  mov edi, 50F00h',10
 db '  xor edx, edx',10
 db '  xor r10d, r10d',10
 db '  xor r8d, r8d',10
 db '  mov eax, 56',10
 db '  syscall',10
 db '  test rax, rax',10
 db '  jnz .parent',10
 db '  lea r8, [_aeloxis_par_dl]',10
 db '  mov rbp, [r8+rbx*8-8]',10
 db '  call qword [_aeloxis_par_fn]',10
 db '  lock dec dword [_aeloxis_par_left]',10
 db '  mov eax, 202',10
 db '  lea rdi, [_aeloxis_par_left]',10
 db '  mov esi, 1',10
 db '  mov edx, 1',10
 db '  syscall',10
 db '  mov eax, 60',10
 db '  xor edi, edi',10
 db '  syscall',10
 db '.parent:',10
 db '  jns .okp',10
 db '  lock dec dword [_aeloxis_par_left]',10
 db '.okp:',10
 db '  inc ebx',10
 db '  jmp .spawn',10
 db '.run:',10
 db '  xor ebp, ebp',10
 db '  call qword [_aeloxis_par_fn]',10
 db '.wait:',10
 db '  mov eax, [_aeloxis_par_left]',10
 db '  test eax, eax',10
 db '  jz .done',10
 db '  mov edx, eax',10
 db '  lea rdi, [_aeloxis_par_left]',10
 db '  xor esi, esi',10
 db '  xor r10d, r10d',10
 db '  mov eax, 202',10
 db '  syscall',10
 db '  jmp .wait',10
 db '.done:',10
 db 'if _AEL_FLOOR',10
 db '  mov [_aeloxis_stack_floor], r13',10
 db 'end if',10
 db '  pop rbp',10
 db '  pop r14',10
 db '  pop r13',10
 db '  pop r12',10
 db '  pop rbx',10
 db '  ret',10
 db 'else if TARGET = 1',10
 db '_aeloxis_par_thr:',10
 db '  lea r8, [_aeloxis_par_stk]',10
 db '  mov rax, [r8+rcx*8-8]',10
 db '  lea r8, [_aeloxis_par_dl]',10
 db '  mov rbp, [r8+rcx*8-8]',10
 db '  lea rsp, [rax+_AEL_STK-64]',10
 db '  call qword [_aeloxis_par_fn]',10
 db '  lock dec dword [_aeloxis_par_left]',10
 db '  xor ecx, ecx',10
 db '  call [ExitThread]',10
 db '_aeloxis_par:',10
 db '  push rbx',10
 db '  push r12',10
 db '  push r13',10
 db '  push r14',10
 db '  push r15',10
 db '  push rbp',10
 db '  xor ebp, ebp',10
 db '  mov [_aeloxis_par_sp], rsp',10
 db '  and rsp, -16',10
 db '  sub rsp, 64',10
 db '  mov [_aeloxis_par_fn], rax',10
 db '  call _aeloxis_par_init',10
 db '  mov r12d, [_aeloxis_par_n]',10
 db 'if _AEL_FLOOR',10
 db '  mov r13, [_aeloxis_stack_floor]',10
 db '  mov qword [_aeloxis_stack_floor], 0',10
 db 'end if',10
 db '  lea r14, [_aeloxis_par_stk]',10
 db '  lea eax, [r12-1]',10
 db '  mov [_aeloxis_par_left], eax',10
 db '  mov ebx, 1',10
 db '.spawn:',10
 db '  cmp ebx, r12d',10
 db '  jae .run',10
 db '  mov rax, [r14+rbx*8-8]',10
 db '  test rax, rax',10
 db '  jnz .have',10
 db '  xor ecx, ecx',10
 db '  mov edx, _AEL_STK + _AEL_REP',10
 db '  mov r8d, 3000h',10
 db '  mov r9d, 4',10
 db '  call [VirtualAlloc]',10
 db '  test rax, rax',10
 db '  jz _aeloxis_oom',10
 db '  mov [r14+rbx*8-8], rax',10
 db '  lea rcx, [rax+_AEL_STK]',10
 db '  lea rdx, [_aeloxis_slots]',10
 db '  sub rcx, rdx',10
 db '  lea rdx, [_aeloxis_par_dl]',10
 db '  mov [rdx+rbx*8-8], rcx',10
 db '.have:',10
 db '  xor ecx, ecx',10
 db '  xor edx, edx',10
 db '  lea r8, [_aeloxis_par_thr]',10
 db '  mov r9, rbx',10
 db '  mov qword [rsp+32], 0',10
 db '  mov qword [rsp+40], 0',10
 db '  call [CreateThread]',10
 db '  test rax, rax',10
 db '  jnz .okp',10
 db '  lock dec dword [_aeloxis_par_left]',10
 db '  jmp .nx',10
 db '.okp:',10
 db '  mov rcx, rax',10
 db '  call [CloseHandle]',10
 db '.nx:',10
 db '  inc ebx',10
 db '  jmp .spawn',10
 db '.run:',10
 db '  call qword [_aeloxis_par_fn]',10
 db '.wait:',10
 db '  mov eax, [_aeloxis_par_left]',10
 db '  test eax, eax',10
 db '  jz .done',10
 db '  xor ecx, ecx',10
 db '  call [Sleep]',10
 db '  jmp .wait',10
 db '.done:',10
 db 'if _AEL_FLOOR',10
 db '  mov [_aeloxis_stack_floor], r13',10
 db 'end if',10
 db '  mov rsp, [_aeloxis_par_sp]',10
 db '  pop rbp',10
 db '  pop r15',10
 db '  pop r14',10
 db '  pop r13',10
 db '  pop r12',10
 db '  pop rbx',10
 db '  ret',10
 db 'end if',10
 db 0
par_data:
 db '_aeloxis_par_n: dd 0',10
 db '_aeloxis_par_left: dd 0',10
 db '_aeloxis_par_fn: dq 0',10
 db '_aeloxis_par_sp: dq 0',10
 db '_aeloxis_par_stk: dq 64 dup 0',10
 db '_aeloxis_par_dl: dq 64 dup 0',10
 db 0
cg_use_par dd 0
cg_use_hw dd 0
cg_par_depth dd 0
cg_par_prog dd 0
cg_use_thread dd 0
cg_col_priv dd 0
cg_slot_raw dd 0
e_par_shared db 'inside do.all and inside functions this name must be its own (it is already a shared variable somewhere else)',0
e_par_needs db 'hardware:cpu:core:do.all needs the lines  in:os  in:cpu  in:hw  at the top',0
e_par_x86 db 'hardware:cpu:core:do.all is only available on x86-64 for now',0
e_par_needs_bi db 'needs the lines  in:os  in:cpu  in:hw  at the top',0

align 8
shift_ops dq bin_shl, bin_shr, bin_sar, bin_rol, bin_ror, 0
shift_mn dq sm_shl, sm_shr, sm_sar, sm_rol, sm_ror
sm_shl db 'shl',0
sm_shr db 'shr',0
sm_sar db 'sar',0
sm_rol db 'rol',0
sm_ror db 'ror',0
