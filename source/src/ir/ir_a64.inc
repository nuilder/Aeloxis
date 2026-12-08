; ============================================================================
;  Aeloxis IR backend: ARM64 / AArch64   (ARCH = 2)
;  A = x0   B = x1   scratch = x9..x13   x30 = return address (saved by every function)
;  Linux (ELF64, svc system calls) and raw .bin.   Windows / macOS ARM64: not yet.
;  Every instruction is encoded here by macros (fasmg has no ARM instruction set).
; ============================================================================
if ARCH = 2
macro a64_word w*
	dd w
end macro
macro a64_movz rd*, imm*, sh*
	a64_word 0D2800000h or ((sh) shl 21) or (((imm) and 0FFFFh) shl 5) or (rd)
end macro
macro a64_movk rd*, imm*, sh*
	a64_word 0F2800000h or ((sh) shl 21) or (((imm) and 0FFFFh) shl 5) or (rd)
end macro
macro a64_movr rd*, rm*
	a64_word 0AA0003E0h or ((rm) shl 16) or (rd)
end macro
macro a64_movsp rd*
	a64_word 910003E0h or (rd)
end macro
macro a64_add rd*, rn*, rm*
	a64_word 8B000000h or ((rm) shl 16) or ((rn) shl 5) or (rd)
end macro
macro a64_sub rd*, rn*, rm*
	a64_word 0CB000000h or ((rm) shl 16) or ((rn) shl 5) or (rd)
end macro
macro a64_mul rd*, rn*, rm*
	a64_word 9B007C00h or ((rm) shl 16) or ((rn) shl 5) or (rd)
end macro
macro a64_sdiv rd*, rn*, rm*
	a64_word 9AC00C00h or ((rm) shl 16) or ((rn) shl 5) or (rd)
end macro
macro a64_udiv rd*, rn*, rm*
	a64_word 9AC00800h or ((rm) shl 16) or ((rn) shl 5) or (rd)
end macro
macro a64_msub rd*, rn*, rm*, ra*
	a64_word 9B008000h or ((rm) shl 16) or ((ra) shl 10) or ((rn) shl 5) or (rd)
end macro
macro a64_and rd*, rn*, rm*
	a64_word 8A000000h or ((rm) shl 16) or ((rn) shl 5) or (rd)
end macro
macro a64_orr rd*, rn*, rm*
	a64_word 0AA000000h or ((rm) shl 16) or ((rn) shl 5) or (rd)
end macro
macro a64_eor rd*, rn*, rm*
	a64_word 0CA000000h or ((rm) shl 16) or ((rn) shl 5) or (rd)
end macro
macro a64_neg rd*, rm*
	a64_word 0CB0003E0h or ((rm) shl 16) or (rd)
end macro
macro a64_cmp rn*, rm*
	a64_word 0EB00001Fh or ((rm) shl 16) or ((rn) shl 5)
end macro
macro a64_cmpi rn*, imm*
	a64_word 0F100001Fh or (((imm) and 0FFFh) shl 10) or ((rn) shl 5)
end macro
macro a64_cmni rn*, imm*
	a64_word 0B100001Fh or (((imm) and 0FFFh) shl 10) or ((rn) shl 5)
end macro
macro a64_cset rd*, cond*
	a64_word 9A9F07E0h or (((cond) xor 1) shl 12) or (rd)
end macro
macro a64_addi rd*, rn*, imm*
	a64_word 91000000h or (((imm) and 0FFFh) shl 10) or ((rn) shl 5) or (rd)
end macro
macro a64_subi rd*, rn*, imm*
	a64_word 0D1000000h or (((imm) and 0FFFh) shl 10) or ((rn) shl 5) or (rd)
end macro
macro a64_subi12 rd*, rn*, imm*
	a64_word 0D1400000h or (((imm) and 0FFFh) shl 10) or ((rn) shl 5) or (rd)
end macro
macro a64_ldr rt*, rn*
	a64_word 0F9400000h or ((rn) shl 5) or (rt)
end macro
macro a64_str rt*, rn*
	a64_word 0F9000000h or ((rn) shl 5) or (rt)
end macro
macro a64_push rt*
	a64_word 0F81F0FE0h or (rt)
end macro
macro a64_pop rt*
	a64_word 0F84107E0h or (rt)
end macro
macro a64_strbpre rt*, rn*, imm*
	a64_word 38000C00h or (((imm) and 1FFh) shl 12) or ((rn) shl 5) or (rt)
end macro
macro a64_adr rd*, target*
	local d
	d = (target) - $
	if d < -100000h | d >= 100000h
		err 'ARM64: a variable or string is more than 1 MiB away from the code'
	end if
	a64_word 10000000h or ((d and 3) shl 29) or (((d shr 2) and 7FFFFh) shl 5) or (rd)
end macro
macro a64_b target*
	local d
	d = ((target) - $) / 4
	a64_word 14000000h or (d and 3FFFFFFh)
end macro
macro a64_bl target*
	local d
	d = ((target) - $) / 4
	a64_word 94000000h or (d and 3FFFFFFh)
end macro
macro a64_bcond cond*, target*
	local d
	d = ((target) - $) / 4
	if d < -40000h | d >= 40000h
		err 'ARM64: a conditional jump is more than 1 MiB long'
	end if
	a64_word 54000000h or ((d and 7FFFFh) shl 5) or (cond)
end macro
macro a64_cbz rt*, target*
	local d
	d = ((target) - $) / 4
	if d < -40000h | d >= 40000h
		err 'ARM64: a conditional jump is more than 1 MiB long'
	end if
	a64_word 0B4000000h or ((d and 7FFFFh) shl 5) or (rt)
end macro
macro a64_cbnz rt*, target*
	local d
	d = ((target) - $) / 4
	if d < -40000h | d >= 40000h
		err 'ARM64: a conditional jump is more than 1 MiB long'
	end if
	a64_word 0B5000000h or ((d and 7FFFFh) shl 5) or (rt)
end macro
macro a64_ret
	a64_word 0D65F03C0h
end macro
macro a64_svc
	a64_word 0D4000001h
end macro
macro a64_wfi
	a64_word 0D503207Fh
end macro
macro a64_imm rd*, v*
	local x
	x = (v) and 0FFFFFFFFFFFFFFFFh
	a64_movz rd, x and 0FFFFh, 0
	if (x shr 16) and 0FFFFh
		a64_movk rd, (x shr 16) and 0FFFFh, 1
	end if
	if (x shr 32) and 0FFFFh
		a64_movk rd, (x shr 32) and 0FFFFh, 2
	end if
	if (x shr 48) and 0FFFFh
		a64_movk rd, (x shr 48) and 0FFFFh, 3
	end if
end macro

; ---- IR ----
macro ir_const v*
	a64_imm 0, v
end macro
macro ir_constb v*
	a64_imm 1, v
end macro
macro ir_load a*
	a64_adr 9, a
	a64_ldr 0, 9
end macro
macro ir_loadb a*
	a64_adr 9, a
	a64_ldr 1, 9
end macro
macro ir_zero
	a64_movz 0, 0, 0
end macro
macro ir_store a*
	a64_adr 9, a
	a64_str 0, 9
end macro
macro ir_inc a*
	a64_adr 9, a
	a64_ldr 10, 9
	a64_addi 10, 10, 1
	a64_str 10, 9
end macro
macro ir_dec a*
	a64_adr 9, a
	a64_ldr 10, 9
	a64_subi 10, 10, 1
	a64_str 10, 9
end macro
macro ir_addr a*
	a64_adr 0, a
end macro
macro ir_push
	a64_push 0
end macro
macro ir_popb
	a64_movr 1, 0
	a64_pop 0
end macro
macro ir_movba
	a64_movr 1, 0
end macro
macro ir_add
	a64_add 0, 0, 1
end macro
macro ir_sub
	a64_sub 0, 0, 1
end macro
macro ir_mul
	a64_mul 0, 0, 1
end macro
macro ir_div
	local L1, L2
	a64_cbz 1, _aeloxis_div_zero
	a64_cmni 1, 1
	a64_bcond 1, L1
	a64_neg 0, 0
	a64_b L2
L1:
	a64_sdiv 0, 0, 1
L2:
end macro
macro ir_divk v
	ir_div
end macro
macro ir_modk v
	ir_mod
end macro
macro ir_mod
	local L1, L2
	a64_cbz 1, _aeloxis_div_zero
	a64_cmni 1, 1
	a64_bcond 1, L1
	a64_movz 0, 0, 0
	a64_b L2
L1:
	a64_sdiv 9, 0, 1
	a64_msub 0, 9, 1, 0
L2:
end macro
macro ir_eq
	a64_cmp 0, 1
	a64_cset 0, 0
end macro
macro ir_ne
	a64_cmp 0, 1
	a64_cset 0, 1
end macro
macro ir_gt
	a64_cmp 0, 1
	a64_cset 0, 12
end macro
macro ir_lt
	a64_cmp 0, 1
	a64_cset 0, 11
end macro
macro ir_ge
	a64_cmp 0, 1
	a64_cset 0, 10
end macro
macro ir_le
	a64_cmp 0, 1
	a64_cset 0, 13
end macro
macro ir_and
	a64_cmpi 0, 0
	a64_cset 9, 1
	a64_cmpi 1, 0
	a64_cset 10, 1
	a64_and 0, 9, 10
end macro
macro ir_or
	a64_cmpi 0, 0
	a64_cset 9, 1
	a64_cmpi 1, 0
	a64_cset 10, 1
	a64_orr 0, 9, 10
end macro
macro ir_xor
	a64_cmpi 0, 0
	a64_cset 9, 1
	a64_cmpi 1, 0
	a64_cset 10, 1
	a64_eor 0, 9, 10
end macro
macro ir_neg
	a64_neg 0, 0
end macro
macro ir_not
	a64_cmpi 0, 0
	a64_cset 0, 0
end macro
macro ir_rin n*, s*
	ir_load s
	ir_store _aeloxis_rv+(n)*8
end macro
macro ir_rout n*, s*
	ir_load _aeloxis_rv+(n)*8
	ir_store s
end macro
macro ir_rld n*
	ir_load _aeloxis_rv+(n)*8
end macro
macro ir_rldb n*
	ir_loadb _aeloxis_rv+(n)*8
end macro
macro ir_rst n*
	ir_store _aeloxis_rv+(n)*8
end macro
macro ir_rinc n*
	ir_inc _aeloxis_rv+(n)*8
end macro
macro ir_rdec n*
	ir_dec _aeloxis_rv+(n)*8
end macro
macro ir_rsave n*
end macro
macro ir_rrest n*
end macro
macro ir_jf_eq l*
	a64_cmp 0, 1
	a64_bcond 1, l
end macro
macro ir_jf_ne l*
	a64_cmp 0, 1
	a64_bcond 0, l
end macro
macro ir_jf_gt l*
	a64_cmp 0, 1
	a64_bcond 13, l
end macro
macro ir_jf_lt l*
	a64_cmp 0, 1
	a64_bcond 10, l
end macro
macro ir_jf_ge l*
	a64_cmp 0, 1
	a64_bcond 11, l
end macro
macro ir_jf_le l*
	a64_cmp 0, 1
	a64_bcond 12, l
end macro
macro ir_jmp l*
	a64_b l
end macro
macro ir_jz l*
	a64_cbz 0, l
end macro
macro ir_jcmp_g l*
	a64_cmp 0, 1
	a64_bcond 12, l
end macro
macro ir_jcmp_l l*
	a64_cmp 0, 1
	a64_bcond 11, l
end macro
macro ir_call f*
	a64_bl f
end macro
macro ir_ret
	a64_pop 30
	a64_ret
end macro
macro ir_enter
	a64_push 30
	a64_movsp 9
	a64_adr 10, _aeloxis_stack_floor
	a64_ldr 10, 10
	a64_cmp 9, 10
	a64_bcond 3, _aeloxis_stack_overflow
end macro
macro ir_align
	align 4
end macro
macro ir_write p*, n*
	if (n) > 0FFFFh
		err 'ARM64: a text longer than 64 KiB cannot be printed'
	end if
	a64_adr 1, p
	a64_movz 2, n, 0
	a64_bl _aeloxis_write
end macro
macro ir_putnum
	a64_bl _aeloxis_print_num
end macro
macro ir_puts
	err 'text values are only available on x86-64 for now'
end macro

; ---- runtime (Linux system calls: write = 64, exit = 93, rt_sigaction = 134) ----
macro ir_rt_prelude useos*, hasfunc*, osonly*
	if KIND = 2
		ELF.Settings.Class = ELFCLASS64
		ELF.Settings.Machine = EM_AARCH64
		ELF.Settings.BaseAddress = 400000h
		__include 'format/elfexe.inc'
		entry _start
		segment readable executable
	else if KIND = 0
		format binary
		org 0
	else
		err 'ARM64 can be built as a Linux .elf or a raw .bin for now (not a Windows .exe)'
	end if
_start:
	if hasfunc
		a64_movsp 9
		a64_subi12 9, 9, 1024
		a64_adr 10, _aeloxis_stack_floor
		a64_str 9, 10
	end if
	if useos
		if KIND = 2
			irp sig, 4, 7, 8, 11
				a64_movz 0, sig, 0
				a64_adr 1, _aeloxis_sigact
				a64_movz 2, 0, 0
				a64_movz 3, 8, 0
				a64_movz 8, 134, 0
				a64_svc
			end irp
		end if
		a64_b _aeloxis_main
_aeloxis_stack_overflow:
		a64_adr 1, _aeloxis_so_msg
		a64_movz 2, _aeloxis_so_len, 0
		a64_b _aeloxis_fatal
_aeloxis_div_zero:
		a64_adr 1, _aeloxis_dz_msg
		a64_movz 2, _aeloxis_dz_len, 0
		a64_b _aeloxis_fatal
_aeloxis_overflow:
		a64_adr 1, _aeloxis_ov_msg
		a64_movz 2, _aeloxis_ov_len, 0
		a64_b _aeloxis_fatal
_aeloxis_assert:
		a64_adr 1, _aeloxis_as_msg
		a64_movz 2, _aeloxis_as_len, 0
		a64_b _aeloxis_fatal
_aeloxis_bounds:
		a64_adr 1, _aeloxis_bd_msg
		a64_movz 2, _aeloxis_bd_len, 0
		a64_b _aeloxis_fatal
_aeloxis_oom:
		a64_adr 1, _aeloxis_om_msg
		a64_movz 2, _aeloxis_om_len, 0
		a64_b _aeloxis_fatal
_aeloxis_rng:
		a64_adr 1, _aeloxis_rn_msg
		a64_movz 2, _aeloxis_rn_len, 0
		a64_b _aeloxis_fatal
_aeloxis_crash:
		a64_adr 1, _aeloxis_cr_msg
		a64_movz 2, _aeloxis_cr_len, 0
_aeloxis_fatal:
		if KIND = 2
			a64_movz 0, 2, 0
			a64_movz 8, 64, 0
			a64_svc
			a64_movz 0, 1, 0
			a64_movz 8, 93, 0
			a64_svc
		else
			a64_wfi
			a64_b _aeloxis_fatal
		end if
_aeloxis_so_msg: db 'aeloxis: stack overflow (function calls nested too deeply)', 10
_aeloxis_so_len = $ - _aeloxis_so_msg
_aeloxis_dz_msg: db 'aeloxis: division by zero', 10
_aeloxis_dz_len = $ - _aeloxis_dz_msg
_aeloxis_cr_msg: db 'aeloxis: the program crashed (bad memory access, illegal instruction or arithmetic fault)', 10
_aeloxis_cr_len = $ - _aeloxis_cr_msg
_aeloxis_ov_msg: db 'aeloxis: integer overflow (safe_add / safe_sub / safe_mul)', 10
_aeloxis_ov_len = $ - _aeloxis_ov_msg
_aeloxis_as_msg: db 'aeloxis: assertion failed (ensure)', 10
_aeloxis_as_len = $ - _aeloxis_as_msg
_aeloxis_om_msg: db 'aeloxis: out of memory (alloc: the arena is full - build with -i ARENA_MB=16 for more)', 10
_aeloxis_om_len = $ - _aeloxis_om_msg
_aeloxis_bd_msg: db 'aeloxis: index out of range (check)', 10
_aeloxis_bd_len = $ - _aeloxis_bd_msg
_aeloxis_rn_msg: db 'aeloxis: the hardware random generator (rdrand) is not available', 10
_aeloxis_rn_len = $ - _aeloxis_rn_msg
		align 8
		if KIND = 2
_aeloxis_sigact: dq _aeloxis_crash, 40000000h, 0
		end if
	end if
end macro
macro ir_rt_epilogue useos*
	if useos
		if KIND = 2
			a64_movz 0, 0, 0
			a64_movz 8, 93, 0
			a64_svc
		else
			a64_wfi
		end if
	else
_aeloxis_stack_overflow:
_aeloxis_div_zero:
_aeloxis_overflow:
_aeloxis_assert:
_aeloxis_bounds:
_aeloxis_oom:
_aeloxis_rng:
		a64_wfi
		a64_b _aeloxis_stack_overflow
	end if
end macro
macro ir_rt_helpers
_aeloxis_write:
	a64_movz 0, 1, 0
	a64_movz 8, 64, 0
	a64_svc
	a64_ret
_aeloxis_print_num:
	a64_push 30
	a64_subi 31, 31, 32
	a64_addi 9, 31, 32
	a64_movz 10, 10, 0
	a64_movr 11, 0
	a64_cmpi 0, 0
	a64_bcond 10, _apn_pos
	a64_neg 0, 0
_apn_pos:
_apn_dig:
	a64_udiv 12, 0, 10
	a64_msub 13, 12, 10, 0
	a64_addi 13, 13, 48
	a64_strbpre 13, 9, -1
	a64_movr 0, 12
	a64_cbnz 0, _apn_dig
	a64_cmpi 11, 0
	a64_bcond 10, _apn_ns
	a64_movz 13, 45, 0
	a64_strbpre 13, 9, -1
_apn_ns:
	a64_addi 10, 31, 32
	a64_sub 2, 10, 9
	a64_movr 1, 9
	a64_bl _aeloxis_write
	a64_addi 31, 31, 32
	a64_pop 30
	a64_ret
end macro
macro ir_rt_data hasfunc*
	align 16
	if hasfunc
_aeloxis_stack_floor: dq 0
	end if
end macro
macro ir_rt_imports
end macro
macro ir_i2f
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_fadd
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_fsub
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_fmul
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_fdiv
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_fneg
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_fgt
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_fge
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_flt
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_fle
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_feq
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_fne
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_pushm a*
	a64_adr 9, a
	a64_ldr 12, 9
	a64_push 12
end macro
macro ir_popm a*
	a64_adr 9, a
	a64_pop 12
	a64_str 12, 9
end macro

macro ir_mcverify first*, last*, usos*
end macro
macro ir_need64
	err 'lists need x86-64 (not available in the ARM64 build yet)'
end macro
macro ir_jo
	err 'in:checked works on x86 only for now'
end macro
end if
