#!/usr/bin/env python3
# สร้าง src/codegen/fp_data.asm : _aeloxis_print_f (พิมพ์ float 64 บิตใน rax  15 หลักนัยสำคัญ ตัดศูนย์ท้าย) ; x86-64 เท่านั้น
import os,re
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC=r'''
_aeloxis_print_f:
  push rbp
  mov rbp, rsp
  sub rsp, 192
  lea rdi, [rbp-64]
  mov rdx, rax
  shr rdx, 63
  btr rax, 63
  mov rcx, 0x7FF0000000000000
  cmp rax, rcx
  jb _apf_fin
  ja _apf_nan
  test rdx, rdx
  jz _apf_inf
  @c '-'
_apf_inf:
  @c 'i'
  @c 'n'
  @c 'f'
  jmp _apf_out
_apf_nan:
  @c 'n'
  @c 'a'
  @c 'n'
  jmp _apf_out
_apf_fin:
  test rdx, rdx
  jz _apf_pos
  @c '-'
_apf_pos:
  test rax, rax
  jnz _apf_nz
  @c '0'
  @c '.'
  @c '0'
  jmp _apf_out
_apf_nz:
  mov [rbp-72], rax
  fnstcw word [rbp-76]
  movzx ecx, word [rbp-76]
  or ecx, 0x0300
  and ecx, 0xF3FF
  mov [rbp-78], cx
  or ecx, 0x0400
  mov [rbp-80], cx
  fldcw word [rbp-80]
  fldlg2
  fld qword [rbp-72]
  fyl2x
  fistp dword [rbp-84]
  fldcw word [rbp-78]
  movsxd rsi, dword [rbp-84]
  mov dword [rbp-88], 10
_apf_try:
  mov ecx, 14
  sub ecx, esi
  fld qword [rbp-72]
  fild dword [rbp-88]
  test ecx, ecx
  js _apf_div
  jz _apf_scaled
_apf_ml:
  fmul st1, st0
  dec ecx
  jnz _apf_ml
  jmp _apf_scaled
_apf_div:
  neg ecx
_apf_dl:
  fdiv st1, st0
  dec ecx
  jnz _apf_dl
_apf_scaled:
  fstp st0
  fistp qword [rbp-96]
  mov r9, [rbp-96]
  mov r10, 1000000000000000
  cmp r9, r10
  jl _apf_lo
  inc esi
  jmp _apf_try
_apf_lo:
  mov r10, 100000000000000
  cmp r9, r10
  jge _apf_ok
  dec esi
  jmp _apf_try
_apf_ok:
  fldcw word [rbp-76]
  lea r11, [rbp-128]
  mov ecx, 15
  mov rax, r9
  mov r8d, 10
_apf_dg:
  xor edx, edx
  div r8
  add dl, 48
  dec ecx
  mov [r11+rcx], dl
  test ecx, ecx
  jnz _apf_dg
  mov r10d, 15
_apf_tz:
  cmp r10d, 1
  jbe _apf_tzd
  cmp byte [r11+r10-1], 48
  jne _apf_tzd
  dec r10d
  jmp _apf_tz
_apf_tzd:
  cmp esi, -5
  jl _apf_sci
  cmp esi, 14
  jg _apf_sci
  test esi, esi
  js _apf_small
  xor ecx, ecx
_apf_ip:
  mov al, 48
  cmp ecx, r10d
  jae _apf_ipz
  mov al, [r11+rcx]
_apf_ipz:
  mov [rdi], al
  inc rdi
  inc ecx
  cmp ecx, esi
  jbe _apf_ip
  cmp ecx, r10d
  jae _apf_dz
  @c '.'
_apf_fr:
  mov al, [r11+rcx]
  mov [rdi], al
  inc rdi
  inc ecx
  cmp ecx, r10d
  jb _apf_fr
  jmp _apf_out
_apf_dz:
  @c '.'
  @c '0'
  jmp _apf_out
_apf_small:
  @c '0'
  @c '.'
  mov ecx, esi
  neg ecx
  dec ecx
  jz _apf_nz0
_apf_zl:
  @c '0'
  dec ecx
  jnz _apf_zl
_apf_nz0:
  xor ecx, ecx
_apf_sd:
  mov al, [r11+rcx]
  mov [rdi], al
  inc rdi
  inc ecx
  cmp ecx, r10d
  jb _apf_sd
  jmp _apf_out
_apf_sci:
  mov al, [r11]
  mov [rdi], al
  inc rdi
  mov ecx, 1
  cmp ecx, r10d
  jae _apf_e
  @c '.'
_apf_sf:
  mov al, [r11+rcx]
  mov [rdi], al
  inc rdi
  inc ecx
  cmp ecx, r10d
  jb _apf_sf
_apf_e:
  @c 'e'
  mov eax, esi
  test eax, eax
  js _apf_en
  @c '+'
  jmp _apf_ev
_apf_en:
  @c '-'
  neg eax
_apf_ev:
  cmp eax, 100
  jb _apf_e2
  xor edx, edx
  mov ecx, 100
  div ecx
  add al, 48
  mov [rdi], al
  inc rdi
  mov eax, edx
_apf_e2:
  xor edx, edx
  mov ecx, 10
  div ecx
  add al, 48
  add dl, 48
  mov [rdi], al
  mov [rdi+1], dl
  add rdi, 2
_apf_out:
  lea rsi, [rbp-64]
  mov rdx, rdi
  sub rdx, rsi
  call _aeloxis_write
  mov rsp, rbp
  pop rbp
  ret
'''
out=[]
for ln in SRC.strip('\n').split('\n'):
    m=re.match(r"\s*@c '(.)'",ln)
    ls=["  mov byte [rdi], %d"%ord(m.group(1)),"  inc rdi"] if m else [ln]
    out+=ls
def q(s): return "db "+",".join(str(ord(c)) for c in s)+",10"
txt="; สร้างโดย tools/gen_fp.py — อย่าแก้ตรงนี้\nfp_helpers:\n"+"\n".join(" "+q(l) for l in out)+"\n db 0\n"
open(R+'/src/codegen/fp_data.asm','w').write(txt)
