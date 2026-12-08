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
macro ir_divk v
	ir_div
end macro
macro ir_modk v
	ir_mod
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
_aeloxis_om_msg: db 'aeloxis: out of memory (alloc: the arena is full - build with -i ARENA_MB=16 for more)', 10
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
	test edx, edx
	jg _aeloxis_write_go
	ret
_aeloxis_write_go:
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

macro ir_mcverify first*, last*, usos*
end macro
macro ir_need64
	err 'lists need x86-64 (this build is x86-32)'
end macro
macro ir_jo
	jo _aeloxis_overflow
end macro
end if
