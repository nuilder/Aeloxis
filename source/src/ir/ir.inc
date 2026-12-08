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
; x / K and x % K for a decimal constant K (2 .. 2^31-1) : no idiv.  rcx already holds K (used when K is outside that range).
;   K = 2^k : shifts.  other K : multiply by a magic number (Granlund-Montgomery, signed, 64 bit), computed here by fasmg.
macro ir_divk v
	local l, m, p
	if v < 2 | v > 2147483647
		ir_div
	else if v and (v - 1) = 0
		l = 0
		while (1 shl l) < v
			l = l + 1
		end while
		mov rcx, rax
		sar rcx, 63
		shr rcx, 64 - l
		add rax, rcx
		sar rax, l
	else
		l = 0
		while (1 shl l) < v
			l = l + 1
		end while
		m = (1 shl (63 + l)) / v + 1 - (1 shl 64)
		mov rcx, rax
		mov rdx, m
		mov rax, rdx
		imul rcx
		add rdx, rcx
		if l > 1
			sar rdx, l - 1
		end if
		mov rax, rcx
		sar rax, 63
		sub rdx, rax
		mov rax, rdx
	end if
end macro
macro ir_modk v
	local l, m, p
	if v < 2 | v > 2147483647
		ir_mod
	else if v and (v - 1) = 0
		l = 0
		while (1 shl l) < v
			l = l + 1
		end while
		mov rcx, rax
		sar rcx, 63
		shr rcx, 64 - l
		lea rdx, [rax + rcx]
		and rdx, -v
		sub rax, rdx
	else
		l = 0
		while (1 shl l) < v
			l = l + 1
		end while
		m = (1 shl (63 + l)) / v + 1 - (1 shl 64)
		mov rcx, rax
		mov rdx, m
		mov rax, rdx
		imul rcx
		add rdx, rcx
		if l > 1
			sar rdx, l - 1
		end if
		mov rax, rcx
		sar rax, 63
		sub rdx, rax
		imul rdx, rdx, v
		sub rcx, rdx
		mov rax, rcx
	end if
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
	xorps xmm0, xmm0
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
; ---------------------------------------------------------------------------------------------
;  ir_mcverify first, last, usos : ตรวจ machine code ของ sendregisters ตอนประกอบ (ก่อนที่โปรแกรมจะได้รัน)
;  ถอดความยาวคำสั่ง x86-64 ทีละคำสั่ง (prefix, REX, opcode 1 ไบต์ / 0F, ModRM, SIB, disp, imm)
;    stop    : คำสั่งสุดท้ายขาดกลางทาง (immediate/displacement ไม่ครบ) , opcode ที่ใช้ไม่ได้ใน 64 บิต , ret (พาโปรแกรมหลุด) ,
;              คำสั่ง ring 0 (hlt cli sti in out wrmsr lgdt mov cr ...) เมื่อโปรแกรมใช้ in:os
;    warning : เขียน rbx rbp rsp r12-r15 (ค่าเหล่านี้ต้องคงเดิม)
;  เจอ opcode ที่ไม่รู้จัก / VEX / EVEX : หยุดตรวจเงียบ ๆ (ไม่เดา ไม่ฟ้องผิด)
; ---------------------------------------------------------------------------------------------
macro ir_mcverify first*, last*, usos*
	local n, p, q, b, rex, o66, o67, o, o2, m, mdx, rm, rg, sib, hasm, imm, known, ring0, isret, inval, trunc, wr, wreg, stopv, done
	p = first
	n = 0
	stopv = 0
	while p < last & ~ stopv
		q = p
		rex = 0
		o66 = 0
		o67 = 0
		trunc = 0
		done = 0
		while q < last & ~ done
			load b:1 from q
			if b = 66h
				o66 = 1
				q = q + 1
			else if b = 67h
				o67 = 1
				q = q + 1
			else if b = 0F2h | b = 0F3h | b = 2Eh | b = 36h | b = 3Eh | b = 26h | b = 64h | b = 65h | b = 0F0h
				q = q + 1
			else
				done = 1
			end if
		end while
		if q < last
			load b:1 from q
			if (b and 0F0h) = 40h
				rex = b
				q = q + 1
			end if
		end if
		hasm = 0
		imm = 0
		known = 1
		ring0 = 0
		isret = 0
		inval = 0
		wr = 0
		wreg = 0
		o = 0
		o2 = 0
		if q >= last
			trunc = 1
		else
			load o:1 from q
			q = q + 1
			if o = 0Fh
				if q >= last
					trunc = 1
				else
					load o2:1 from q
					q = q + 1
					if o2 = 38h
						hasm = 1
						q = q + 1
					else if o2 = 3Ah
						hasm = 1
						imm = 1
						q = q + 1
					else if o2 >= 80h & o2 <= 8Fh
						imm = 4
					else if o2 = 05h | o2 = 0Bh | o2 = 31h | o2 = 33h | o2 = 34h | o2 = 77h | o2 = 0A2h | o2 = 0A0h | o2 = 0A1h | o2 = 0A8h | o2 = 0A9h | (o2 >= 0C8h & o2 <= 0CFh)
						hasm = 0
					else if o2 = 06h | o2 = 07h | o2 = 08h | o2 = 09h | o2 = 30h | o2 = 32h | o2 = 35h
						ring0 = 1
					else if o2 = 04h | o2 = 0Ah | o2 = 0Ch | o2 = 0Eh | o2 = 0Fh | (o2 >= 24h & o2 <= 27h) | o2 = 36h | o2 = 37h | o2 = 39h | (o2 >= 3Bh & o2 <= 3Fh) | (o2 >= 78h & o2 <= 7Bh) | o2 = 0A6h | o2 = 0A7h
						known = 0
					else
						hasm = 1
						if (o2 >= 70h & o2 <= 73h) | o2 = 0A4h | o2 = 0ACh | o2 = 0BAh | o2 = 0C2h | o2 = 0C4h | o2 = 0C5h | o2 = 0C6h
							imm = 1
						end if
						if o2 >= 20h & o2 <= 23h
							ring0 = 1
						end if
						if o2 = 0B6h | o2 = 0B7h | o2 = 0BEh | o2 = 0BFh | o2 = 0AFh | (o2 >= 40h & o2 <= 4Fh) | o2 = 0B8h | o2 = 0BCh | o2 = 0BDh
							wr = 1
						end if
					end if
				end if
			else if o = 62h | o = 0C4h | o = 0C5h
				known = 0
			else if o = 06h | o = 07h | o = 0Eh | o = 16h | o = 17h | o = 1Eh | o = 1Fh | o = 27h | o = 2Fh | o = 37h | o = 3Fh | o = 60h | o = 61h | o = 82h | o = 9Ah | o = 0CEh | o = 0D4h | o = 0D5h | o = 0D6h | o = 0EAh
				inval = 1
			else if o < 40h & (o and 7) < 4
				hasm = 1
				if (o and 38h) <> 38h
					wr = 1
				end if
			else if o = 04h | o = 0Ch | o = 14h | o = 1Ch | o = 24h | o = 2Ch | o = 34h | o = 3Ch | o = 6Ah | o = 0A8h | o = 0CDh | o = 0EBh | (o >= 70h & o <= 7Fh) | (o >= 0E0h & o <= 0E3h) | (o >= 0B0h & o <= 0B7h)
				imm = 1
			else if o = 05h | o = 0Dh | o = 15h | o = 1Dh | o = 25h | o = 2Dh | o = 35h | o = 3Dh | o = 68h | o = 0A9h
				imm = 4
				if o66
					imm = 2
				end if
			else if o = 0E8h | o = 0E9h
				imm = 4
			else if o >= 0B8h & o <= 0BFh
				imm = 4
				if rex and 8
					imm = 8
				else if o66
					imm = 2
				end if
				wr = 2
				wreg = (o and 7) or ((rex and 1) shl 3)
			else if o = 0C2h | o = 0CAh
				imm = 2
				isret = 1
			else if o = 0C3h | o = 0CBh
				isret = 1
			else if o = 0C8h
				imm = 3
			else if o >= 0A0h & o <= 0A3h
				imm = 8
				if o67
					imm = 4
				end if
			else if o >= 50h & o <= 57h
				hasm = 0
			else if o >= 58h & o <= 5Fh
				wr = 2
				wreg = (o and 7) or ((rex and 1) shl 3)
			else if o = 0F4h | o = 0FAh | o = 0FBh | o = 0CFh | (o >= 0E4h & o <= 0E7h) | (o >= 0ECh & o <= 0EFh) | (o >= 6Ch & o <= 6Fh)
				ring0 = 1
				if o >= 0E4h & o <= 0E7h
					imm = 1
				end if
			else if (o >= 90h & o <= 99h) | (o >= 9Bh & o <= 9Fh) | (o >= 0A4h & o <= 0A7h) | (o >= 0AAh & o <= 0AFh) | o = 0C9h | o = 0CCh | o = 0D7h | o = 0F5h | (o >= 0F8h & o <= 0FDh)
				hasm = 0
			else if o = 63h | o = 8Bh | o = 8Dh
				hasm = 1
				wr = 1
			else if o = 69h | o = 81h | o = 0C7h
				hasm = 1
				imm = 4
				if o66
					imm = 2
				end if
				if o <> 69h
					wr = 3
				end if
			else if o = 6Bh | o = 80h | o = 83h | o = 0C0h | o = 0C1h | o = 0C6h
				hasm = 1
				imm = 1
				wr = 3
			else if (o >= 84h & o <= 8Ah) | o = 8Ch | o = 8Eh | o = 8Fh | (o >= 0D0h & o <= 0D3h) | (o >= 0D8h & o <= 0DFh) | o = 0FEh | o = 0FFh | o = 0F6h | o = 0F7h
				hasm = 1
				if o = 88h | o = 89h | o = 87h | o = 86h | (o >= 0D0h & o <= 0D3h) | o = 0FEh | o = 0FFh
					wr = 3
				end if
			else
				known = 0
			end if
		end if
		if ~ trunc & known & hasm
			if q >= last
				trunc = 1
			else
				load m:1 from q
				q = q + 1
				mdx = m shr 6
				rm = m and 7
				rg = (m shr 3) and 7
				if mdx <> 3 & rm = 4
					if q >= last
						trunc = 1
					else
						load sib:1 from q
						q = q + 1
						if mdx = 0 & (sib and 7) = 5
							q = q + 4
						end if
					end if
				end if
				if mdx = 0 & rm = 5
					q = q + 4
				else if mdx = 1
					q = q + 1
				else if mdx = 2
					q = q + 4
				end if
				if o = 0F6h & rg < 2
					imm = 1
				else if o = 0F7h & rg < 2
					imm = 4
					if o66
						imm = 2
					end if
				end if
				if o = 0Fh & o2 = 01h
					if mdx <> 3 & (rg = 2 | rg = 3 | rg = 7)
						ring0 = 1
					else if mdx = 3 & (m = 0F8h | m = 0D1h)
						ring0 = 1
					end if
				else if o = 0Fh & o2 = 00h
					if rg = 2 | rg = 3
						ring0 = 1
					end if
				end if
				; ปลายทางที่เขียน : wr 1 = reg , 3 = r/m (ถ้าเป็น register) , เว้น cmp (38h..3Bh , 80h/81h/83h /7)
				if wr = 1
					wreg = rg or ((rex and 4) shl 1)
				else if wr = 3 & mdx = 3
					wreg = rm or ((rex and 1) shl 3)
				else if wr = 3
					wr = 0
				end if
				if (o = 80h | o = 81h | o = 83h) & rg = 7
					wr = 0
				end if
				if o = 0FFh & rg > 1
					wr = 0
				end if
				if o < 40h & (o and 7) < 4 & (o and 38h) <> 38h
					if (o and 2) = 0
						if mdx = 3
							wr = 3
							wreg = rm or ((rex and 1) shl 3)
						else
							wr = 0
						end if
					end if
				end if
			end if
		end if
		if ~ trunc & known & p + (q - p) + imm > last
			trunc = 1
		end if
		if trunc
			err 'sendregisters: the machine code ends in the middle of an instruction (an immediate / displacement / ModRM byte is missing)'
			stopv = 1
		else if ~ known
			stopv = 1
		else
			if inval
				err 'sendregisters: this opcode is not valid in 64-bit mode (the CPU would stop with an invalid-opcode fault)'
			end if
			if isret
				err 'sendregisters: ret inside sendregisters would leave the program (the code is placed inline: let it run to its end)'
			end if
			if ring0 & usos
				err 'sendregisters: this instruction needs ring 0 (hlt cli sti in out wrmsr lgdt mov cr ...) and cannot run in a normal program; remove it, or build without in:os (raw .bin)'
			end if
			if wr & (wreg = 3 | wreg = 4 | wreg = 5 | (wreg >= 12 & wreg <= 15))
				display 'warning: sendregisters writes rbx, rsp, rbp or r12-r15 : keep them unchanged (the compiler keeps loop variables there)', 10
			end if
			p = q + imm
			n = n + 1
		end if
	end while
	mcv_count = n
end macro
macro ir_need64
end macro
macro ir_jo
	jo _aeloxis_overflow
end macro
; ---- fused operations made by the peephole pass (codegen/ir_peep.asm); the other CPUs: src/ir/ir_fuse.inc
macro ir_raddn n*
	add rax, _PR#n
end macro
macro ir_rsubn n*
	sub rax, _PR#n
end macro
macro ir_rmuln n*
	imul rax, _PR#n
end macro
macro ir_subr
	sub rcx, rax
	mov rax, rcx
end macro
macro ir_addk k*
	add rax, k
end macro
macro ir_subk k*
	sub rax, k
end macro
macro ir_mulk k*
	imul rax, rax, k
end macro
macro ir_jfk_eq k*, l*
	cmp rax, k
	jne l
end macro
macro ir_jfk_ne k*, l*
	cmp rax, k
	je l
end macro
macro ir_jfk_gt k*, l*
	cmp rax, k
	jle l
end macro
macro ir_jfk_lt k*, l*
	cmp rax, k
	jge l
end macro
macro ir_jfk_ge k*, l*
	cmp rax, k
	jl l
end macro
macro ir_jfk_le k*, l*
	cmp rax, k
	jg l
end macro
macro ir_radd n*, k*
	add _PR#n, k
end macro
macro ir_rsub n*, k*
	sub _PR#n, k
end macro
macro ir_rmulk n*, k*
	imul rax, _PR#n, k
end macro
macro ir_rmul3 n*
	lea rax, [_PR#n + _PR#n*2]
end macro
macro ir_rmul5 n*
	lea rax, [_PR#n + _PR#n*4]
end macro
macro ir_rmul9 n*
	lea rax, [_PR#n + _PR#n*8]
end macro
macro ir_a2x n*
	movq xmm#n, rax
end macro
macro ir_x2a n*
	movq rax, xmm#n
end macro
macro ir_i2x n*
	xorps xmm#n, xmm#n
	cvtsi2sd xmm#n, rax
end macro
macro ir_xsqrt n*
	sqrtsd xmm#n, xmm#n
end macro
macro ir_xneg n*
	movq rax, xmm#n
	btc rax, 63
	movq xmm#n, rax
end macro
macro ir_xadd n*, m*
	addsd xmm#n, xmm#m
end macro
macro ir_xsub n*, m*
	subsd xmm#n, xmm#m
end macro
macro ir_xmul n*, m*
	mulsd xmm#n, xmm#m
end macro
macro ir_xdiv n*, m*
	divsd xmm#n, xmm#m
end macro
macro ir_xgt n*, m*
	ucomisd xmm#n, xmm#m
	seta al
	movzx eax, al
end macro
macro ir_xge n*, m*
	ucomisd xmm#n, xmm#m
	setae al
	movzx eax, al
end macro
macro ir_xlt n*, m*
	ucomisd xmm#m, xmm#n
	seta al
	movzx eax, al
end macro
macro ir_xle n*, m*
	ucomisd xmm#m, xmm#n
	setae al
	movzx eax, al
end macro
macro ir_xeq n*, m*
	ucomisd xmm#n, xmm#m
	sete al
	setnp cl
	and al, cl
	movzx eax, al
end macro
macro ir_xne n*, m*
	ucomisd xmm#n, xmm#m
	setne al
	setp cl
	or al, cl
	movzx eax, al
end macro
macro ir_xr2a n*
	movq rax, xmm#n
end macro
macro ir_xr2b n*
	movq rcx, xmm#n
end macro
macro ir_a2xr n*
	movq xmm#n, rax
end macro
macro ir_xin n*, a*
	movq xmm#n, qword [a]
end macro
macro ir_xout n*, a*
	movq qword [a], xmm#n
end macro
macro ir_xrinc n*
	movq rax, xmm#n
	add rax, 1
	movq xmm#n, rax
end macro
macro ir_xrdec n*
	movq rax, xmm#n
	sub rax, 1
	movq xmm#n, rax
end macro
macro ir_xmov n*, m*
	movapd xmm#n, xmm#m
end macro
macro ir_xmovr n*, m*
	movapd xmm#n, xmm#m
end macro
macro ir_rshr n*, k*
	shr _PR#n, k
end macro
macro ir_rshl n*, k*
	shl _PR#n, k
end macro
macro ir_rsar n*, k*
	sar _PR#n, k
end macro
macro ir_rlea n*, k*
	lea rax, [_PR#n + (k)]
end macro
macro ir_rjfk_eq n*, k*, l*
	cmp _PR#n, k
	jne l
end macro
macro ir_rjfk_ne n*, k*, l*
	cmp _PR#n, k
	je l
end macro
macro ir_rjfk_gt n*, k*, l*
	cmp _PR#n, k
	jle l
end macro
macro ir_rjfk_lt n*, k*, l*
	cmp _PR#n, k
	jge l
end macro
macro ir_rjfk_ge n*, k*, l*
	cmp _PR#n, k
	jl l
end macro
macro ir_rjfk_le n*, k*, l*
	cmp _PR#n, k
	jg l
end macro
end if
