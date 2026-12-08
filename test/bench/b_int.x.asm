if ~ defined x86.mode
  include 'fasm2.inc'
end if
if ~ definite ARCH
  ARCH = 0
end if
if ARCH <> 0
  err 'this .asm was made with aeloxisc -X: it only works for x86-64 (ARCH = 0); make it again with -S for other CPUs'
end if
; ============================================================================
;  Aeloxis IR  (intermediate representation)
;
;  The core translates .axis into a small, CPU-neutral instruction set (the IR) written as macro calls
;  (ir_add, ir_load ...).  This file is the BACKEND: it turns every IR op into real instructions for the
;  chosen CPU.  ARCH is chosen when the .asm is assembled:   fasmg -i "ARCH=0"   (0 = x86-64 (default))
;
;  Model: an accumulator machine.   A = result register   B = second operand   ("slot" = a variable's memory)
;    ir_const n / ir_constb n     A = n / B = n            ir_load s / ir_loadb s     A = [s] / B = [s]
;    ir_zero                      A = 0                    ir_store s                 [s] = A
;    ir_addr label                A = address of label     ir_push / ir_popb          save A / B = A, A = saved
;    ir_movba                     B = A
;    ir_add ir_sub ir_mul ir_div ir_mod              A = A op B   (div/mod stop on zero, never trap)
;    ir_eq ir_ne ir_gt ir_lt ir_ge ir_le             A = (A op B) ? 1 : 0   (signed)
;    ir_and ir_or ir_xor                             logical on truth values
;    ir_neg / ir_not                                 A = -A / A = (A == 0)
;    ir_jmp L / ir_jz L                              jump / jump if A == 0
;    ir_jcmp_g L / ir_jcmp_l L                       jump if A > B / A < B (signed)
;    ir_call f / ir_ret / ir_enter                   call, return, function entry (stack-floor check)
; ============================================================================
if ARCH = 0
macro ir_const v*
	mov rax, v
end macro
macro ir_constb v*
	mov rcx, v
end macro
macro ir_load a*
	mov rax, [a]
end macro
macro ir_loadb a*
	mov rcx, [a]
end macro
macro ir_inc a*
	inc qword [a]
end macro
macro ir_dec a*
	dec qword [a]
end macro
macro ir_zero
	xor eax, eax
end macro
macro ir_store a*
	mov [a], rax
end macro
macro ir_store_b a*
	mov [a], rcx
end macro
macro ir_addr a*
	lea rax, [a]
end macro
macro ir_push
	push rax
end macro
macro ir_popb
	mov rcx, rax
	pop rax
end macro
macro ir_movba
	mov rcx, rax
end macro
macro ir_add
	add rax, rcx
end macro
macro ir_sub
	sub rax, rcx
end macro
macro ir_mul
	imul rax, rcx
end macro
macro ir_div
	local L1, L2
	test rcx, rcx
	jz _aeloxis_div_zero
	cmp rcx, -1
	jne L1
	neg rax
	jmp L2
L1:
	cqo
	idiv rcx
L2:
end macro
macro ir_mod
	local L1, L2
	test rcx, rcx
	jz _aeloxis_div_zero
	cmp rcx, -1
	jne L1
	xor eax, eax
	jmp L2
L1:
	cqo
	idiv rcx
	mov rax, rdx
L2:
end macro
macro ir_eq
	cmp rax, rcx
	sete al
	movzx eax, al
end macro
macro ir_ne
	cmp rax, rcx
	setne al
	movzx eax, al
end macro
macro ir_gt
	cmp rax, rcx
	setg al
	movzx eax, al
end macro
macro ir_lt
	cmp rax, rcx
	setl al
	movzx eax, al
end macro
macro ir_ge
	cmp rax, rcx
	setge al
	movzx eax, al
end macro
macro ir_le
	cmp rax, rcx
	setle al
	movzx eax, al
end macro
macro ir_and
	test rax, rax
	setne al
	test rcx, rcx
	setne cl
	and al, cl
	movzx eax, al
end macro
macro ir_or
	test rax, rax
	setne al
	test rcx, rcx
	setne cl
	or al, cl
	movzx eax, al
end macro
macro ir_xor
	test rax, rax
	setne al
	test rcx, rcx
	setne cl
	xor al, cl
	movzx eax, al
end macro
macro ir_neg
	neg rax
end macro
macro ir_not
	test rax, rax
	sete al
	movzx eax, al
end macro
_PR0 equ rbx
_PR1 equ r12
_PR2 equ r13
_PR3 equ r14
_PR4 equ r15
macro ir_rin n*, s*
	mov _PR#n, [s]
end macro
macro ir_rout n*, s*
	mov [s], _PR#n
end macro
macro ir_rld n*
	mov rax, _PR#n
end macro
macro ir_rldb n*
	mov rcx, _PR#n
end macro
macro ir_rst n*
	mov _PR#n, rax
end macro
macro ir_rinc n*
	inc _PR#n
end macro
macro ir_rdec n*
	dec _PR#n
end macro
macro ir_rsave n*
	push _PR#n
end macro
macro ir_rrest n*
	pop _PR#n
end macro
macro ir_jf_eq l*
	cmp rax, rcx
	jne l
end macro
macro ir_jf_ne l*
	cmp rax, rcx
	je l
end macro
macro ir_jf_gt l*
	cmp rax, rcx
	jle l
end macro
macro ir_jf_lt l*
	cmp rax, rcx
	jge l
end macro
macro ir_jf_ge l*
	cmp rax, rcx
	jl l
end macro
macro ir_jf_le l*
	cmp rax, rcx
	jg l
end macro
macro ir_jmp l*
	jmp l
end macro
macro ir_jz l*
	test rax, rax
	jz l
end macro
macro ir_jcmp_g l*
	cmp rax, rcx
	jg l
end macro
macro ir_jcmp_l l*
	cmp rax, rcx
	jl l
end macro
macro ir_call f*
	call f
end macro
macro ir_ret
	ret
end macro
macro ir_enter
	cmp rsp, [_aeloxis_stack_floor]
	jb _aeloxis_stack_overflow
end macro
macro ir_align
end macro
macro ir_write p*, n*
	lea rsi, [p]
	mov edx, n
	call _aeloxis_write
end macro
macro ir_putnum
	call _aeloxis_print_num
end macro
macro ir_puts
	call _aeloxis_s_puts
end macro
macro ir_i2f
	cvtsi2sd xmm0, rax
	movq rax, xmm0
end macro
macro ir_fadd
	movq xmm0, rax
	movq xmm1, rcx
	addsd xmm0, xmm1
	movq rax, xmm0
end macro
macro ir_fsub
	movq xmm0, rax
	movq xmm1, rcx
	subsd xmm0, xmm1
	movq rax, xmm0
end macro
macro ir_fmul
	movq xmm0, rax
	movq xmm1, rcx
	mulsd xmm0, xmm1
	movq rax, xmm0
end macro
macro ir_fdiv
	movq xmm0, rax
	movq xmm1, rcx
	divsd xmm0, xmm1
	movq rax, xmm0
end macro
macro ir_fneg
	btc rax, 63
end macro
macro ir_fgt
	movq xmm0, rax
	movq xmm1, rcx
	ucomisd xmm0, xmm1
	seta al
	movzx eax, al
end macro
macro ir_fge
	movq xmm0, rax
	movq xmm1, rcx
	ucomisd xmm0, xmm1
	setae al
	movzx eax, al
end macro
macro ir_flt
	movq xmm0, rax
	movq xmm1, rcx
	ucomisd xmm1, xmm0
	seta al
	movzx eax, al
end macro
macro ir_fle
	movq xmm0, rax
	movq xmm1, rcx
	ucomisd xmm1, xmm0
	setae al
	movzx eax, al
end macro
macro ir_feq
	movq xmm0, rax
	movq xmm1, rcx
	ucomisd xmm0, xmm1
	sete al
	setnp cl
	and al, cl
	movzx eax, al
end macro
macro ir_fne
	movq xmm0, rax
	movq xmm1, rcx
	ucomisd xmm0, xmm1
	setne al
	setp cl
	or al, cl
	movzx eax, al
end macro
macro ir_pushm a*
	push qword [a]
end macro
macro ir_popm a*
	pop qword [a]
end macro
end if
; ============================================================================
;  Aeloxis IR backend: x86-32   (ARCH = 1)
;  int is 32 bits on this CPU: a number that does not fit is refused when the program is assembled.
;  Linux: int 0x80 system calls (ELF32).   Windows: kernel32 (PE32, stdcall).
; ============================================================================
if ARCH = 1
macro ir_const v*
	if (v) > 0FFFFFFFFh | (v) < -80000000h
		err 'a number does not fit in 32 bits (this program is built for x86-32)'
	end if
	mov eax, v
end macro
macro ir_constb v*
	if (v) > 0FFFFFFFFh | (v) < -80000000h
		err 'a number does not fit in 32 bits (this program is built for x86-32)'
	end if
	mov ecx, v
end macro
macro ir_load a*
	mov eax, [a]
end macro
macro ir_loadb a*
	mov ecx, [a]
end macro
macro ir_inc a*
	inc dword [a]
end macro
macro ir_dec a*
	dec dword [a]
end macro
macro ir_zero
	xor eax, eax
end macro
macro ir_store a*
	mov [a], eax
end macro
macro ir_addr a*
	mov eax, a
end macro
macro ir_push
	push eax
end macro
macro ir_popb
	mov ecx, eax
	pop eax
end macro
macro ir_movba
	mov ecx, eax
end macro
macro ir_add
	add eax, ecx
end macro
macro ir_sub
	sub eax, ecx
end macro
macro ir_mul
	imul eax, ecx
end macro
macro ir_div
	local L1, L2
	test ecx, ecx
	jz _aeloxis_div_zero
	cmp ecx, -1
	jne L1
	neg eax
	jmp L2
L1:
	cdq
	idiv ecx
L2:
end macro
macro ir_mod
	local L1, L2
	test ecx, ecx
	jz _aeloxis_div_zero
	cmp ecx, -1
	jne L1
	xor eax, eax
	jmp L2
L1:
	cdq
	idiv ecx
	mov eax, edx
L2:
end macro
macro ir_eq
	cmp eax, ecx
	sete al
	movzx eax, al
end macro
macro ir_ne
	cmp eax, ecx
	setne al
	movzx eax, al
end macro
macro ir_gt
	cmp eax, ecx
	setg al
	movzx eax, al
end macro
macro ir_lt
	cmp eax, ecx
	setl al
	movzx eax, al
end macro
macro ir_ge
	cmp eax, ecx
	setge al
	movzx eax, al
end macro
macro ir_le
	cmp eax, ecx
	setle al
	movzx eax, al
end macro
macro ir_and
	test eax, eax
	setne al
	test ecx, ecx
	setne cl
	and al, cl
	movzx eax, al
end macro
macro ir_or
	test eax, eax
	setne al
	test ecx, ecx
	setne cl
	or al, cl
	movzx eax, al
end macro
macro ir_xor
	test eax, eax
	setne al
	test ecx, ecx
	setne cl
	xor al, cl
	movzx eax, al
end macro
macro ir_neg
	neg eax
end macro
macro ir_not
	test eax, eax
	sete al
	movzx eax, al
end macro
macro ir_rin n*, s*
  mov rax, [s]
  mov [_aeloxis_rv+(n)*8], rax
end macro
macro ir_rout n*, s*
  mov rax, [_aeloxis_rv+(n)*8]
  mov [s], rax
end macro
macro ir_rld n*
  mov rax, [_aeloxis_rv+(n)*8]
end macro
macro ir_rldb n*
  mov rcx, [_aeloxis_rv+(n)*8]
end macro
macro ir_rst n*
  mov [_aeloxis_rv+(n)*8], rax
end macro
macro ir_rinc n*
  inc qword [_aeloxis_rv+(n)*8]
end macro
macro ir_rdec n*
  dec qword [_aeloxis_rv+(n)*8]
end macro
macro ir_rsave n*
end macro
macro ir_rrest n*
end macro
macro ir_jf_eq l*
	cmp eax, ecx
	jne l
end macro
macro ir_jf_ne l*
	cmp eax, ecx
	je l
end macro
macro ir_jf_gt l*
	cmp eax, ecx
	jle l
end macro
macro ir_jf_lt l*
	cmp eax, ecx
	jge l
end macro
macro ir_jf_ge l*
	cmp eax, ecx
	jl l
end macro
macro ir_jf_le l*
	cmp eax, ecx
	jg l
end macro
macro ir_jmp l*
	jmp l
end macro
macro ir_jz l*
	test eax, eax
	jz l
end macro
macro ir_jcmp_g l*
	cmp eax, ecx
	jg l
end macro
macro ir_jcmp_l l*
	cmp eax, ecx
	jl l
end macro
macro ir_call f*
	call f
end macro
macro ir_ret
	ret
end macro
macro ir_enter
	cmp esp, [_aeloxis_stack_floor]
	jb _aeloxis_stack_overflow
end macro
macro ir_align
end macro
macro ir_write p*, n*
	mov esi, p
	mov edx, n
	call _aeloxis_write
end macro
macro ir_putnum
	call _aeloxis_print_num
end macro
macro ir_puts
	err 'text values are only available on x86-64 for now'
end macro

; ---- runtime ----
macro ir_rt_prelude useos*, hasfunc*, osonly*
	if KIND = 1
		include 'win32a.inc'
		format PE console 5.0
		entry _start
		section '.text' code readable executable
	else if KIND = 2
		format ELF executable 3
		entry _start
		segment readable executable
	else
		format binary
		use32
		org 0
	end if
_start:
	if hasfunc
		lea eax, [esp-4194304]
		mov [_aeloxis_stack_floor], eax
	end if
	if useos
		if KIND = 2
			irp sig, 4, 7, 8, 11
				mov eax, 174
				mov ebx, sig
				mov ecx, _aeloxis_sigact
				xor edx, edx
				mov esi, 8
				int 80h
			end irp
		else if KIND = 1
			invoke SetUnhandledExceptionFilter, _aeloxis_filter
		end if
		jmp _aeloxis_main
_aeloxis_stack_overflow:
		mov esi, _aeloxis_so_msg
		mov edx, _aeloxis_so_len
		jmp _aeloxis_fatal
_aeloxis_div_zero:
		mov esi, _aeloxis_dz_msg
		mov edx, _aeloxis_dz_len
		jmp _aeloxis_fatal
_aeloxis_overflow:
		mov esi, _aeloxis_ov_msg
		mov edx, _aeloxis_ov_len
		jmp _aeloxis_fatal
_aeloxis_assert:
		mov esi, _aeloxis_as_msg
		mov edx, _aeloxis_as_len
		jmp _aeloxis_fatal
_aeloxis_bounds:
		mov esi, _aeloxis_bd_msg
		mov edx, _aeloxis_bd_len
		jmp _aeloxis_fatal
_aeloxis_oom:
		mov esi, _aeloxis_om_msg
		mov edx, _aeloxis_om_len
		jmp _aeloxis_fatal
_aeloxis_rng:
		mov esi, _aeloxis_rn_msg
		mov edx, _aeloxis_rn_len
		jmp _aeloxis_fatal
_aeloxis_crash:
		mov esi, _aeloxis_cr_msg
		mov edx, _aeloxis_cr_len
_aeloxis_fatal:
		if KIND = 2
			mov eax, 4
			mov ebx, 2
			mov ecx, esi
			int 80h
			mov eax, 1
			mov ebx, 1
			int 80h
		else if KIND = 1
			push edx
			push esi
			invoke GetStdHandle, -12
			pop esi
			pop edx
			sub esp, 4
			mov ecx, esp
			invoke WriteFile, eax, esi, edx, ecx, 0
			invoke ExitProcess, 1
		else
			hlt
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
_aeloxis_om_msg: db 'aeloxis: out of memory (alloc: the 1 MiB arena is full)', 10
_aeloxis_om_len = $ - _aeloxis_om_msg
_aeloxis_bd_msg: db 'aeloxis: index out of range (check)', 10
_aeloxis_bd_len = $ - _aeloxis_bd_msg
_aeloxis_rn_msg: db 'aeloxis: the hardware random generator (rdrand) is not available', 10
_aeloxis_rn_len = $ - _aeloxis_rn_msg
		if KIND = 1
_aeloxis_filter:
			jmp _aeloxis_crash
		else if KIND = 2
_aeloxis_sigact: dd _aeloxis_crash, 40000000h, 0, 0, 0
		end if
	end if
end macro
macro ir_rt_epilogue useos*
	if useos
		if KIND = 1
			invoke ExitProcess, 0
		else if KIND = 2
			mov eax, 1
			xor ebx, ebx
			int 80h
		else
			hlt
		end if
	else
_aeloxis_stack_overflow:
_aeloxis_div_zero:
_aeloxis_overflow:
_aeloxis_assert:
_aeloxis_bounds:
_aeloxis_oom:
_aeloxis_rng:
		hlt
	end if
end macro
macro ir_rt_helpers
_aeloxis_write:
	if KIND = 2
		push ebx
		mov eax, 4
		mov ebx, 1
		mov ecx, esi
		int 80h
		pop ebx
		ret
	else
		push ebx
		push esi
		push edx
		invoke GetStdHandle, -11
		pop edx
		pop esi
		mov ebx, eax
		sub esp, 4
		mov ecx, esp
		invoke WriteFile, ebx, esi, edx, ecx, 0
		add esp, 4
		pop ebx
		ret
	end if
_aeloxis_print_num:
	push ebx
	push esi
	push edi
	sub esp, 16
	lea edi, [esp+16]
	mov ebx, 10
	mov esi, eax
	test eax, eax
	jns @f
	neg eax
@@:
_apn_dig:
	xor edx, edx
	div ebx
	add dl, '0'
	dec edi
	mov [edi], dl
	test eax, eax
	jnz _apn_dig
	test esi, esi
	jns @f
	dec edi
	mov byte [edi], '-'
@@:
	lea edx, [esp+16]
	sub edx, edi
	mov esi, edi
	call _aeloxis_write
	add esp, 16
	pop edi
	pop esi
	pop ebx
	ret
end macro
macro ir_rt_data hasfunc*
	if KIND = 1
		section '.data' data readable writeable
	else if KIND = 2
		segment readable writeable
	end if
	if hasfunc
_aeloxis_stack_floor: dd 0
	end if
end macro
macro ir_rt_imports
	if KIND = 1
		section '.idata' import data readable writeable
		library kernel32, 'kernel32.dll'
		include 'api/kernel32.inc'
	end if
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
	push dword [a]
end macro
macro ir_popm a*
	pop dword [a]
end macro
end if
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
  mov rax, [s]
  mov [_aeloxis_rv+(n)*8], rax
end macro
macro ir_rout n*, s*
  mov rax, [_aeloxis_rv+(n)*8]
  mov [s], rax
end macro
macro ir_rld n*
  mov rax, [_aeloxis_rv+(n)*8]
end macro
macro ir_rldb n*
  mov rcx, [_aeloxis_rv+(n)*8]
end macro
macro ir_rst n*
  mov [_aeloxis_rv+(n)*8], rax
end macro
macro ir_rinc n*
  inc qword [_aeloxis_rv+(n)*8]
end macro
macro ir_rdec n*
  dec qword [_aeloxis_rv+(n)*8]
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
_aeloxis_om_msg: db 'aeloxis: out of memory (alloc: the 1 MiB arena is full)', 10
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
end if
if ~ definite TARGET
  TARGET = 1
end if
KIND = TARGET
RAWK = 0
if KIND = 0 | KIND = 8 | KIND = 9
  RAWK = 1
end if
if KIND = 3 | KIND = 7 | KIND = 8 | KIND = 9
  TARGET = 0
else if KIND = 4 | KIND = 6
  TARGET = 1
else if KIND = 5
  TARGET = 2
end if
if KIND > 9
  err 'unknown output kind'
end if
if ARCH > 2
  err 'unknown CPU (ARCH): 0 = x86-64, 1 = x86-32, 2 = ARM64'
end if
if ARCH <> 0 & KIND > 2
  err 'for this CPU only .bin / .exe / .elf can be built for now'
end if
if KIND = 4 | KIND = 5 | KIND = 6
  err 'a .dll / .o / .obj needs something to export: add the line  in:py  (or in:lua / in:c) at the top'
end if
if KIND = 3 | KIND = 7 | KIND = 8 | KIND = 9
  err '.efi / .sys / .rom / .img run without an OS: remove the in:os (in:linux / in:windows / in:time) lines'
end if
if KIND = 6
  err 'a .obj cannot use in:os yet: build a .dll (Windows) or a .o (Linux) instead'
end if
if ARCH <> 0
  ir_rt_prelude 1, 0, 0
else
if TARGET = 1
  include 'win64a.inc'
  if KIND = 4
    format PE64 DLL
  else
    format PE64 console 5.0
    stack 0x800000, 0x10000
  end if
  entry _start
  section '.text' code readable executable
else if TARGET = 2
  if KIND = 5
    format ELF64
    section '.text' executable
  else
    format ELF64 executable 3
    entry _start
    segment readable executable
  end if
else
  format binary
  use64
  org 0
end if
_start:
if TARGET = 2
  mov r8d, 4
.sigs:
  mov eax, 13
  mov edi, r8d
  lea rsi, [_aeloxis_sigact]
  xor edx, edx
  mov r10d, 8
  syscall
  mov eax, r8d
  cmp eax, 4
  jne @f
  mov r8d, 7
  jmp .sigs
@@:
  cmp eax, 7
  jne @f
  mov r8d, 8
  jmp .sigs
@@:
  cmp eax, 8
  jne @f
  mov r8d, 11
  jmp .sigs
@@:
end if
if TARGET = 1
  sub rsp, 40
  lea rcx, [_aeloxis_filter]
  call [SetUnhandledExceptionFilter]
  add rsp, 40
end if
  jmp _aeloxis_main
_aeloxis_stack_overflow:
  lea rsi, [_aeloxis_so_msg]
  mov edx, _aeloxis_so_len
  jmp _aeloxis_fatal
_aeloxis_div_zero:
  lea rsi, [_aeloxis_dz_msg]
  mov edx, _aeloxis_dz_len
  jmp _aeloxis_fatal
_aeloxis_overflow:
  lea rsi, [_aeloxis_ov_msg]
  mov edx, _aeloxis_ov_len
  jmp _aeloxis_fatal
_aeloxis_assert:
  lea rsi, [_aeloxis_as_msg]
  mov edx, _aeloxis_as_len
  jmp _aeloxis_fatal
_aeloxis_bounds:
  lea rsi, [_aeloxis_bd_msg]
  mov edx, _aeloxis_bd_len
  jmp _aeloxis_fatal
_aeloxis_oom:
  lea rsi, [_aeloxis_om_msg]
  mov edx, _aeloxis_om_len
  jmp _aeloxis_fatal
_aeloxis_rng:
  lea rsi, [_aeloxis_rn_msg]
  mov edx, _aeloxis_rn_len
  jmp _aeloxis_fatal
_aeloxis_crash:
  lea rsi, [_aeloxis_cr_msg]
  mov edx, _aeloxis_cr_len
_aeloxis_fatal:
if TARGET = 1
  mov edi, edx
  and rsp, -16
  sub rsp, 64
  mov ecx, -12
  call [GetStdHandle]
  mov rcx, rax
  mov rdx, rsi
  mov r8d, edi
  lea r9, [rsp+40]
  mov qword [rsp+32], 0
  call [WriteFile]
  mov ecx, 1
  call [ExitProcess]
else if TARGET = 2
  mov eax, 1
  mov edi, 2
  syscall
  mov eax, 231
  mov edi, 1
  syscall
else
  hlt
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
_aeloxis_om_msg: db 'aeloxis: out of memory (alloc: the 1 MiB arena is full)', 10
_aeloxis_om_len = $ - _aeloxis_om_msg
_aeloxis_bd_msg: db 'aeloxis: index out of range (check)', 10
_aeloxis_bd_len = $ - _aeloxis_bd_msg
_aeloxis_rn_msg: db 'aeloxis: the hardware random generator (rdrand) is not available', 10
_aeloxis_rn_len = $ - _aeloxis_rn_msg
if TARGET = 1
_aeloxis_filter:
  jmp _aeloxis_crash
end if
if KIND = 2
_aeloxis_sigact: dq _aeloxis_crash, 0x04000000, _aeloxis_crash, 0
end if
end if
_aeloxis_main:
if ARCH <> 0
  err 'now_ms is only available on x86-64 for now'
end if
L0:
if TARGET = 2
  sub rsp, 16
  mov edi, 1
  mov rsi, rsp
  mov eax, 228
  syscall
  mov rax, [rsp+8]
  xor edx, edx
  mov ecx, 1000000
  div rcx
  mov r8, rax
  mov rax, [rsp]
  imul rax, rax, 1000
  add rax, r8
  add rsp, 16
else if TARGET = 1
  push rbp
  mov rbp, rsp
  and rsp, -16
  sub rsp, 48
  call [GetTickCount]
  mov eax, eax
  mov rsp, rbp
  pop rbp
else
  xor eax, eax
end if
  mov [v_t0], rax
  mov rax, 0
  mov [v_s], rax
  mov rax, 0
  mov [v_i], rax
  mov _PR#0, [v_i]
  mov _PR#1, [v_s]
L1:
  mov rax, _PR#0
  mov rcx, 400000000
  cmp rax, rcx
  jge L2
  mov rax, _PR#1
  push rax
if ARCH <> 0
  err 'bxor is only available on x86-64 for now'
end if
  mov rax, _PR#0
  push rax
if ARCH <> 0
  err 'shr is only available on x86-64 for now'
end if
  mov rax, _PR#0
  shr rax, 3
  mov rcx, rax
  pop rax
L3:
  xor rax, rcx
  mov rcx, rax
  pop rax
  add rax, rcx
  mov _PR#1, rax
  inc _PR#0
  jmp L1
L2:
  mov [v_i], _PR#0
  mov [v_s], _PR#1
  mov rax, [v_s]
  call _aeloxis_print_num
  jmp Q4
P4: db 10
Q4:
  lea rsi, [P4]
  mov edx, 1
  call _aeloxis_write
  xor eax, eax
if ARCH <> 0
  err 'now_ms is only available on x86-64 for now'
end if
L5:
if TARGET = 2
  sub rsp, 16
  mov edi, 1
  mov rsi, rsp
  mov eax, 228
  syscall
  mov rax, [rsp+8]
  xor edx, edx
  mov ecx, 1000000
  div rcx
  mov r8, rax
  mov rax, [rsp]
  imul rax, rax, 1000
  add rax, r8
  add rsp, 16
else if TARGET = 1
  push rbp
  mov rbp, rsp
  and rsp, -16
  sub rsp, 48
  call [GetTickCount]
  mov eax, eax
  mov rsp, rbp
  pop rbp
else
  xor eax, eax
end if
  mov rcx, [v_t0]
  sub rax, rcx
  call _aeloxis_print_num
  jmp Q6
P6: db 10
Q6:
  lea rsi, [P6]
  mov edx, 1
  call _aeloxis_write
  xor eax, eax
_aeloxis_end:
if ARCH <> 0
  ir_rt_epilogue 1
else
if TARGET = 1
  and rsp, -16
  sub rsp, 48
  xor ecx, ecx
  call [ExitProcess]
else if TARGET = 2
  mov eax, 231
  xor edi, edi
  syscall
else
  hlt
end if
end if
if ARCH <> 0
  ir_rt_helpers
else
_aeloxis_write:
if TARGET = 1
  push rbp
  mov rbp, rsp
  and rsp, -16
  sub rsp, 48
  mov edi, edx
  mov ecx, -11
  call [GetStdHandle]
  mov rcx, rax
  mov rdx, rsi
  mov r8d, edi
  lea r9, [rsp+40]
  mov qword [rsp+32], 0
  call [WriteFile]
  mov rsp, rbp
  pop rbp
  ret
else if TARGET = 2
  mov edx, edx
  mov eax, 1
  mov edi, 1
  syscall
  ret
else
  ret
end if
_aeloxis_print_num:
  push rbp
  mov rbp, rsp
  sub rsp, 48
  mov r8, rax
  test rax, rax
  jns _apn_pos
  neg rax
_apn_pos:
  lea rsi, [rbp-1]
  mov ecx, 10
_apn_dig:
  xor edx, edx
  div rcx
  add dl, 48
  mov [rsi], dl
  dec rsi
  test rax, rax
  jnz _apn_dig
  test r8, r8
  jns _apn_ns
  mov byte [rsi], 45
  dec rsi
_apn_ns:
  inc rsi
  mov rdx, rbp
  sub rdx, rsi
  call _aeloxis_write
  mov rsp, rbp
  pop rbp
  ret
end if
if ARCH = 0
end if
if ARCH <> 0
  ir_rt_data 0
else if KIND = 1 | KIND = 3 | KIND = 4 | KIND = 7
section '.data' data readable writeable
else if KIND = 2
segment readable writeable
else if KIND = 5
section '.data' writeable
else if KIND = 6
section '.data' data readable writeable
end if
v_t0: db 64 dup 0
v_s: db 64 dup 0
v_i: db 64 dup 0
_aeloxis_rv: db 64 dup 0
if ARCH <> 0
  ir_rt_imports
else if TARGET = 1
section '.idata' import data readable writeable
  library kernel32, 'kernel32.dll'
  include 'api/kernel32.inc'
end if
if KIND = 8
  ROMSZ = 512
  while ROMSZ < $ + 1
    ROMSZ = ROMSZ * 2
  end while
  db ROMSZ - 1 - $ dup 0
  ROMSUM = 0
  repeat $
    load ROMB:byte from % - 1
    ROMSUM = ROMSUM + ROMB
  end repeat
  db (0 - ROMSUM) and 0FFh
else if KIND = 9
  db (512 - $ mod 512) mod 512 dup 0
end if
