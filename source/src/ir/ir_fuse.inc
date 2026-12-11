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
irp k, 3, 5, 9
macro ir_rmul#k n*
	ir_rld n
	ir_constb k
	ir_mul
end macro
end irp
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
