if ~ defined x86.mode
  include 'fasm2.inc'
end if
if ~ definite ARCH
  ARCH = 0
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
; ============================================================================
;  Aeloxis IR: fused operations made by the peephole pass (codegen/ir_peep.asm).
;  x86-64: one CPU instruction instead of 2-4.   Other CPUs: the same meaning written with the plain IR ops.
;  K is a 32-bit signed number.   n = register number of a loop / hot variable (_PR#n).
; ============================================================================
if ARCH <> 0
macro ir_raddn n*
	ir_rldb n
	ir_add
end macro
macro ir_rsubn n*
	ir_rldb n
	ir_sub
end macro
macro ir_rmuln n*
	ir_rldb n
	ir_mul
end macro
macro ir_subr
	ir_neg
	ir_add
end macro
macro ir_addk k*
	ir_constb k
	ir_add
end macro
macro ir_subk k*
	ir_constb k
	ir_sub
end macro
macro ir_mulk k*
	ir_constb k
	ir_mul
end macro
irp x, eq, ne, gt, lt, ge, le
macro ir_jfk_#x k*, l*
	ir_constb k
	ir_jf_#x l
end macro
macro ir_rjfk_#x n*, k*, l*
	ir_rld n
	ir_constb k
	ir_jf_#x l
end macro
end irp
macro ir_radd n*, k*
	ir_rld n
	ir_constb k
	ir_add
	ir_rst n
end macro
macro ir_rsub n*, k*
	ir_rld n
	ir_constb k
	ir_sub
	ir_rst n
end macro
macro ir_rmulk n*, k*
	ir_rld n
	ir_constb k
	ir_mul
end macro
macro ir_rlea n*, k*
	ir_rld n
	ir_constb k
	ir_add
end macro
macro ir_a2x n*
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_x2a n*
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_i2x n*
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_xsqrt n*
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_xneg n*
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_xadd n*, m*
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_xsub n*, m*
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_xmul n*, m*
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_xdiv n*, m*
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_xgt n*, m*
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_xge n*, m*
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_xlt n*, m*
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_xle n*, m*
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_xeq n*, m*
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_xne n*, m*
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_xr2a n*
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_xr2b n*
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_a2xr n*
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_xin n*, m*
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_xout n*, m*
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_xrinc n*
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_xrdec n*
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_xmov n*, m*
	err 'float arithmetic is only available on x86-64 for now'
end macro
macro ir_xmovr n*, m*
	err 'float arithmetic is only available on x86-64 for now'
end macro
end if
; ============================================================================
;  Aeloxis BIOS boot stub  (kind "boot": a disk image a PC BIOS can start)
;
;  Layout of the image :   sector 0      boot sector (16-bit, ends with 55 AA)
;                          sectors 1..n  stage 2 (this file: A20, memory map, load, long mode)
;                          after that    YOUR PROGRAM (64-bit code, loaded at 1 MiB and started there)
;
;  What it does (all by the book, nothing exotic) :
;    1. BIOS loads sector 0 at 0x7C00 (DL = boot drive).  We load stage 2 with INT 13h AH=42h (LBA extensions).
;    2. stage 2: video mode 3 (80x25 text), fast A20, memory map by INT 15h E820 -> boot info block at 0x500,
;       "unreal mode" (4 GiB data segment in FS) so the program can be copied above 1 MiB, program loaded by INT 13h
;       in 28 KiB pieces and copied to 0x100000.
;    3. protected mode -> identity-mapped page tables (4 GiB, 2 MiB pages; addresses >= 3 GiB are uncached for devices)
;       -> long mode (PAE, LME, paging, SSE on) -> stack at 0x90000 -> jump to 0x100000 = the Aeloxis program.
;
;  Boot info block (read it with the in:os-free commands of in:boot):
;    0x500  dd 'AXBT'    0x504 db boot drive    0x508 dw number of memory-map entries
;    0x510  entries, 24 bytes each: base (8), length (8), type (4; 1 = usable RAM), attributes (4)   (max 40)
;
;  NOT run-tested on a real machine or an emulator (none on the build machine) - see LANGUAGE.txt.
; ============================================================================
if ~ definite BOOTSTUB_DEFINED
BOOTSTUB_DEFINED = 1
KBASE = 100000h
macro aeloxis_boot_begin
	org 7C00h
	use16
boot1:
	cli
	xor ax, ax
	mov ds, ax
	mov es, ax
	mov ss, ax
	mov sp, 7C00h
	sti
	cld
	mov [bootdrv], dl
	mov si, dap1
	mov ah, 42h
	int 13h
	jc diskfail
	jmp stage2
diskfail:
	mov si, msg_err
.p:	lodsb
	test al, al
	jz .h
	mov ah, 0Eh
	mov bx, 7
	int 10h
	jmp .p
.h:	hlt
	jmp .h
dap1:	db 10h, 0
	dw S2SECT
	dw 7E00h, 0
	dq 1
bootdrv: db 0
msg_err: db 'Aeloxis: cannot read the disk', 0
	db 510 - ($ - boot1) dup 0
	dw 0AA55h

stage2:
	mov ax, 3				; 80x25 text
	int 10h
	in al, 92h				; fast A20
	or al, 2
	and al, 0FEh
	out 92h, al
	; boot info + memory map (INT 15h E820)
	mov dword [500h], 'AXBT'
	mov al, [bootdrv]
	mov [504h], al
	xor ebx, ebx
	mov di, 510h
	xor bp, bp
.e820:
	mov eax, 0E820h
	mov edx, 534D4150h
	mov ecx, 24
	mov dword [di+20], 1
	int 15h
	jc .e820done
	cmp eax, 534D4150h
	jne .e820done
	jcxz .next
	mov eax, [di+8]
	or eax, [di+12]
	jz .next
	inc bp
	add di, 24
.next:
	test ebx, ebx
	jz .e820done
	cmp bp, 40
	jb .e820
.e820done:
	mov [508h], bp
	; unreal mode : FS gets a flat 4 GiB limit and keeps it in real mode
	cli
	lgdt [gdtr]
	mov eax, cr0
	or al, 1
	mov cr0, eax
	jmp $ + 2
	mov bx, 10h
	mov fs, bx
	and al, 0FEh
	mov cr0, eax
	jmp 0:.real
.real:
	xor ax, ax
	mov ds, ax
	mov es, ax
	mov ss, ax
	mov sp, 7C00h
	sti
	; load the program : KSECT sectors from LBA 1+S2SECT, 56 sectors at a time via 0x10000, copied to 1 MiB
	mov edi, KBASE
	mov ebp, KSECT
	mov dword [dap2 + 8], 1 + S2SECT
.chunk:
	test ebp, ebp
	jz .loaded
	mov eax, 56
	cmp ebp, eax
	jae @f
	mov eax, ebp
@@:
	mov [dap2 + 2], ax
	movzx ebx, ax
	mov si, dap2
	mov ah, 42h
	mov dl, [bootdrv]
	int 13h
	jc diskfail
	mov ecx, ebx
	shl ecx, 7
	mov esi, 10000h
.cp:
	mov eax, [fs:esi]
	mov [fs:edi], eax
	add esi, 4
	add edi, 4
	dec ecx
	jnz .cp
	add [dap2 + 8], ebx
	sub ebp, ebx
	jmp .chunk
.loaded:
	cli
	mov eax, cr0
	or eax, 1
	mov cr0, eax
	jmp 08h:pm32
dap2:	db 10h, 0
	dw 0
	dw 0, 1000h
	dq 0

	align 8
gdt:	dq 0
	dq 00CF9A000000FFFFh			; 08h  code32 flat
	dq 00CF92000000FFFFh			; 10h  data flat
	dq 00AF9A000000FFFFh			; 18h  code64
gdtr:	dw $ - gdt - 1
	dd gdt

	use32
pm32:
	mov ax, 10h
	mov ds, ax
	mov es, ax
	mov ss, ax
	mov fs, ax
	mov gs, ax
	mov esp, 90000h
	xor eax, eax				; page tables at 0x1000 .. 0x6FFF
	mov edi, 1000h
	mov ecx, 6000h / 4
	rep stosd
	mov dword [1000h], 2000h or 3		; PML4[0] -> PDPT
	mov dword [2000h], 3000h or 3		; PDPT[0..3] -> four page directories (4 GiB)
	mov dword [2008h], 4000h or 3
	mov dword [2010h], 5000h or 3
	mov dword [2018h], 6000h or 3
	mov edi, 3000h
	mov eax, 83h				; present, writable, 2 MiB page
	mov ecx, 2048
.pd:
	mov edx, eax
	cmp eax, 0C0000000h
	jb @f
	or edx, 18h				; device space (>= 3 GiB): write-through, cache disabled
@@:
	mov [edi], edx
	mov dword [edi + 4], 0
	add eax, 200000h
	add edi, 8
	dec ecx
	jnz .pd
	mov eax, cr4
	or eax, 620h				; PAE + OSFXSR + OSXMMEXCPT (SSE for decimals)
	mov cr4, eax
	mov eax, 1000h
	mov cr3, eax
	mov ecx, 0C0000080h
	rdmsr
	or eax, 100h				; EFER.LME
	wrmsr
	mov eax, cr0
	or eax, 80000003h			; paging + MP + protected
	and eax, not 4				; EM off (SSE)
	mov cr0, eax
	jmp 18h:lm64

	use64
lm64:
	mov ax, 10h
	mov ds, ax
	mov es, ax
	mov ss, ax
	mov fs, ax
	mov gs, ax
	mov rsp, 90000h
	mov rax, KBASE
	jmp rax
	align 512
stage2_end:
S2SECT = (stage2_end - stage2) / 512
	org KBASE
	use64
end macro
end if
if ~ definite TARGET
  TARGET = 1
end if
KIND = TARGET
RAWK = 0
if KIND = 0 | KIND = 8 | KIND = 9 | KIND = 10
  RAWK = 1
end if
if KIND = 3 | KIND = 7 | KIND = 8 | KIND = 9 | KIND = 10
  TARGET = 0
else if KIND = 4 | KIND = 6
  TARGET = 1
else if KIND = 5
  TARGET = 2
end if
if KIND > 10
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
if KIND = 3 | KIND = 7 | KIND = 8 | KIND = 9 | KIND = 10
  err '.efi / .sys / .rom / .img / boot run without an OS: remove the in:os (in:linux / in:windows / in:time) lines'
end if
if KIND = 6
  err 'a .obj cannot use in:os yet: build a .dll (Windows) or a .o (Linux) instead'
end if
if ARCH <> 0
  ir_rt_prelude 1, 0, 0
else
if ~ definite STACK_MB
  STACK_MB = 512
end if
if TARGET = 1
  include 'win64a.inc'
  if KIND = 4
    format PE64 DLL
  else
    format PE64 console 5.0
    stack STACK_MB * 1048576, 0x10000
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
macro _pf n
end macro
_aeloxis_stack_overflow:
  _pf 7
  lea rsi, [_aeloxis_so_msg]
  mov edx, _aeloxis_so_len
  jmp _aeloxis_fatal
_aeloxis_div_zero:
  _pf 1
  lea rsi, [_aeloxis_dz_msg]
  mov edx, _aeloxis_dz_len
  jmp _aeloxis_fatal
_aeloxis_overflow:
  _pf 3
  lea rsi, [_aeloxis_ov_msg]
  mov edx, _aeloxis_ov_len
  jmp _aeloxis_fatal
_aeloxis_assert:
  _pf 4
  lea rsi, [_aeloxis_as_msg]
  mov edx, _aeloxis_as_len
  jmp _aeloxis_fatal
_aeloxis_bounds:
  _pf 6
  lea rsi, [_aeloxis_bd_msg]
  mov edx, _aeloxis_bd_len
  jmp _aeloxis_fatal
_aeloxis_oom:
  _pf 5
  lea rsi, [_aeloxis_om_msg]
  mov edx, _aeloxis_om_len
  jmp _aeloxis_fatal
_aeloxis_rng:
  _pf 8
  lea rsi, [_aeloxis_rn_msg]
  mov edx, _aeloxis_rn_len
  jmp _aeloxis_fatal
_aeloxis_crash:
  _pf 2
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
_aeloxis_om_msg: db 'aeloxis: out of memory (alloc: the arena is full - build with -i ARENA_MB=16 for more)', 10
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
  ir_const 300
  ir_store v_n
if ARCH <> 0
  err 'alloc is only available on x86-64 for now'
end if
  ir_load v_n
  ir_loadb v_n
  ir_mul
  ir_mulk 8
  push rax
  pop rax
L0:
  cmp rax, 0
  jle _aeloxis_bounds
  cmp rax, AEL_ARENA
  ja _aeloxis_oom
  lea rcx, [rax+15]
  and rcx, -16
  mov rdx, [_aeloxis_arena_off]
  lea r8, [rdx+rcx]
  cmp r8, AEL_ARENA
  ja _aeloxis_oom
  mov [_aeloxis_arena_off], r8
  lea rax, [_aeloxis_arena]
  add rax, rdx
  ir_store v_a
if ARCH <> 0
  err 'alloc is only available on x86-64 for now'
end if
  ir_load v_n
  ir_loadb v_n
  ir_mul
  ir_mulk 8
  push rax
  pop rax
L1:
  cmp rax, 0
  jle _aeloxis_bounds
  cmp rax, AEL_ARENA
  ja _aeloxis_oom
  lea rcx, [rax+15]
  and rcx, -16
  mov rdx, [_aeloxis_arena_off]
  lea r8, [rdx+rcx]
  cmp r8, AEL_ARENA
  ja _aeloxis_oom
  mov [_aeloxis_arena_off], r8
  lea rax, [_aeloxis_arena]
  add rax, rdx
  ir_store v_b
if ARCH <> 0
  err 'alloc is only available on x86-64 for now'
end if
  ir_load v_n
  ir_loadb v_n
  ir_mul
  ir_mulk 8
  push rax
  pop rax
L2:
  cmp rax, 0
  jle _aeloxis_bounds
  cmp rax, AEL_ARENA
  ja _aeloxis_oom
  lea rcx, [rax+15]
  and rcx, -16
  mov rdx, [_aeloxis_arena_off]
  lea r8, [rdx+rcx]
  cmp r8, AEL_ARENA
  ja _aeloxis_oom
  mov [_aeloxis_arena_off], r8
  lea rax, [_aeloxis_arena]
  add rax, rdx
  ir_store v_c
  ir_rin 0, v_j
  ir_rin 1, v_i
  ir_rin 2, v_n
  ir_rin 3, v_a
  ir_rin 4, v_b
  ir_const 0
  ir_rst 1
L3:
  ir_constb 299
  ir_rld 1
  ir_jcmp_g L4
  ir_const 0
  ir_rst 0
L6:
  ir_constb 299
  ir_rld 0
  ir_jcmp_g L7
if ARCH <> 0
  err 'pokeq is only available on x86-64 for now'
end if
  ir_rld 3
  push rax
  ir_rld 1
  ir_rmuln 2
  ir_raddn 0
  push rax
  ir_rld 1
  ir_raddn 0
  push rax
  pop rdx
  pop rcx
  pop rax
L9:
  lea rax, [rax+rcx*8]
  lea rcx, [_aeloxis_arena]
  sub rax, rcx
  cmp rax, [_aeloxis_arena_off]
  jae _aeloxis_bounds
  lea r8, [rax+8]
  cmp r8, [_aeloxis_arena_off]
  ja _aeloxis_bounds
  mov [rcx+rax], rdx
  xor eax, eax
if ARCH <> 0
  err 'pokeq is only available on x86-64 for now'
end if
  ir_rld 4
  push rax
  ir_rld 1
  ir_rmuln 2
  ir_raddn 0
  push rax
  ir_rld 1
  ir_rsubn 0
  push rax
  pop rdx
  pop rcx
  pop rax
L10:
  lea rax, [rax+rcx*8]
  lea rcx, [_aeloxis_arena]
  sub rax, rcx
  cmp rax, [_aeloxis_arena_off]
  jae _aeloxis_bounds
  lea r8, [rax+8]
  cmp r8, [_aeloxis_arena_off]
  ja _aeloxis_bounds
  mov [rcx+rax], rdx
  xor eax, eax
L8:
  ir_rinc 0
  ir_jmp L6
L7:
L5:
  ir_rinc 1
  ir_jmp L3
L4:
  ir_rout 0, v_j
  ir_rout 1, v_i
  ir_rin 0, v_k
  ir_rin 1, v_n
  ir_rin 2, v_j
  ir_rin 3, v_i
  ir_rin 4, v_a
  ir_const 0
  ir_rst 3
L11:
  ir_constb 299
  ir_rld 3
  ir_jcmp_g L12
  ir_const 0
  ir_rst 2
L14:
  ir_constb 299
  ir_rld 2
  ir_jcmp_g L15
  ir_const 0
  ir_store v_s
  ir_const 0
  ir_rst 0
L17:
  ir_constb 299
  ir_rld 0
  ir_jcmp_g L18
  ir_load v_s
  ir_push
if ARCH <> 0
  err 'peekq is only available on x86-64 for now'
end if
  ir_rld 4
  push rax
  ir_rld 3
  ir_rmuln 1
  ir_raddn 0
  mov rcx, rax
  pop rax
L20:
  lea rax, [rax+rcx*8]
  lea rdx, [_aeloxis_arena]
  sub rax, rdx
  cmp rax, [_aeloxis_arena_off]
  jae _aeloxis_bounds
  lea rcx, [rax+8]
  cmp rcx, [_aeloxis_arena_off]
  ja _aeloxis_bounds
  mov rax, [rdx+rax]
  ir_push
if ARCH <> 0
  err 'peekq is only available on x86-64 for now'
end if
  ir_load v_b
  push rax
  ir_rld 0
  ir_rmuln 1
  ir_raddn 2
  mov rcx, rax
  pop rax
L21:
  lea rax, [rax+rcx*8]
  lea rdx, [_aeloxis_arena]
  sub rax, rdx
  cmp rax, [_aeloxis_arena_off]
  jae _aeloxis_bounds
  lea rcx, [rax+8]
  cmp rcx, [_aeloxis_arena_off]
  ja _aeloxis_bounds
  mov rax, [rdx+rax]
  ir_popb
  ir_mul
  ir_popb
  ir_add
  ir_store v_s+0
L19:
  ir_rinc 0
  ir_jmp L17
L18:
if ARCH <> 0
  err 'pokeq is only available on x86-64 for now'
end if
  ir_load v_c
  push rax
  ir_rld 3
  ir_rmuln 1
  ir_raddn 2
  push rax
  ir_load v_s
  push rax
  pop rdx
  pop rcx
  pop rax
L22:
  lea rax, [rax+rcx*8]
  lea rcx, [_aeloxis_arena]
  sub rax, rcx
  cmp rax, [_aeloxis_arena_off]
  jae _aeloxis_bounds
  lea r8, [rax+8]
  cmp r8, [_aeloxis_arena_off]
  ja _aeloxis_bounds
  mov [rcx+rax], rdx
  xor eax, eax
L16:
  ir_rinc 2
  ir_jmp L14
L15:
L13:
  ir_rinc 3
  ir_jmp L11
L12:
  ir_rout 0, v_k
  ir_rout 2, v_j
  ir_rout 3, v_i
if ARCH <> 0
  err 'peekq is only available on x86-64 for now'
end if
  ir_load v_c
  push rax
  ir_const 123
  ir_loadb v_n
  ir_mul
  ir_addk 45
  mov rcx, rax
  pop rax
L23:
  lea rax, [rax+rcx*8]
  lea rdx, [_aeloxis_arena]
  sub rax, rdx
  cmp rax, [_aeloxis_arena_off]
  jae _aeloxis_bounds
  lea rcx, [rax+8]
  cmp rcx, [_aeloxis_arena_off]
  ja _aeloxis_bounds
  mov rax, [rdx+rax]
  ir_putnum
  ir_jmp Q24
P24: db 10
  ir_align
Q24:
  ir_write P24, 1
  ir_zero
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
  test edx, edx
  jg _aeloxis_write_go
  ret
_aeloxis_write_go:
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
section '.note.GNU-stack'
section '.data' writeable
else if KIND = 6
section '.data' data readable writeable
end if
v_i: db 64 dup 0
v_j: db 64 dup 0
v_k: db 64 dup 0
v_n: db 64 dup 0
v_a: db 64 dup 0
v_b: db 64 dup 0
v_c: db 64 dup 0
v_s: db 64 dup 0
_aeloxis_rv: db 64 dup 0
if ARCH = 0
_aeloxis_arena_off: dq 0
if KIND = 10
_aeloxis_kend:
  db (512 - (_aeloxis_kend - KBASE) mod 512) mod 512 dup 0
  KSECT = (_aeloxis_kend - KBASE + 511) / 512
end if
if ~ definite ARENA_MB
  if RAWK | KIND = 10
    ARENA_MB = 1
  else
    ARENA_MB = 64
  end if
end if
AEL_ARENA = ARENA_MB * 1048576
align 16
_aeloxis_arena:
if RAWK & KIND <> 10
  db AEL_ARENA dup 0
else
  rb AEL_ARENA
end if
end if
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
