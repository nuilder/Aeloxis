; pack.asm - สร้างแพ็กเกจ inc/NAME.bin จาก inc_src/NAME/inc.txt   (เขียนด้วย fasmg ล้วน ๆ ไม่ต้องมีโปรแกรมอื่น)
;   fasmg -i "PKG equ 'inc_src/math/inc.txt'" -i "KEYS equ 'src/core/pk_keys.inc'" tools/pack.asm inc/math.bin
;   รูปแบบไฟล์ (ตรงกับ pk_bin ใน src/core/core_pkg.asm):
;     0 "AXLB"  4 เวอร์ชัน 1  8 u32 pub_len  12 u32 body_len  16 nonce 12  28 ข้อความเปิด (บรรทัดที่ไม่ย่อหน้า: name desc hint doc cmd ...)
;     แล้วตัวโค้ดเข้ารหัส ChaCha20 (counter เริ่ม 1) = inc.txt เต็ม  แล้ว MAC SipHash-2-4 8 ไบต์ ครอบทุกไบต์ก่อนหน้า
M32 = 0FFFFFFFFh
M64 = 0FFFFFFFFFFFFFFFFh

virtual at 0
  keys::
  include KEYS
end virtual
virtual at 0
  src::
  file PKG
  srcsize = $ - $$
end virtual

; ---- ข้อความเปิด = ทุกบรรทัดที่ไม่ย่อหน้า (บรรทัดย่อหน้า = โค้ด asm ของคำสั่ง -> เข้ารหัส) ----
publen = 0
bol = 1
keep = 0
repeat srcsize
  load c:1 from src:%-1
  if bol
    if c = 32 | c = 9 | c = 13 | c = 10
      keep = 0
    else
      keep = 1
    end if
  end if
  if keep
    publen = publen + 1
  end if
  if c = 10
    bol = 1
  else
    bol = 0
  end if
end repeat

; ---- SipHash-2-4 : siphash out, area, len, k0, k1 ----
macro rotl64 v*, n*
  v = ((v shl n) or (v shr (64 - n))) and M64
end macro
macro sipround
  s0 = (s0 + s1) and M64
  rotl64 s1, 13
  s1 = s1 xor s0
  rotl64 s0, 32
  s2 = (s2 + s3) and M64
  rotl64 s3, 16
  s3 = s3 xor s2
  s0 = (s0 + s3) and M64
  rotl64 s3, 21
  s3 = s3 xor s0
  s2 = (s2 + s1) and M64
  rotl64 s1, 17
  s1 = s1 xor s2
  rotl64 s2, 32
end macro
macro siphash out*, area*, nbytes*, k0*, k1*
  s0 = k0 xor 736f6d6570736575h
  s1 = k1 xor 646f72616e646f6dh
  s2 = k0 xor 6c7967656e657261h
  s3 = k1 xor 7465646279746573h
  repeat (nbytes) shr 3
    load m:8 from area:((%-1)*8)
    s3 = s3 xor m
    sipround
    sipround
    s0 = s0 xor m
  end repeat
  b = ((nbytes) and 0FFh) shl 56
  repeat (nbytes) and 7
    load t:1 from area:(((nbytes) shr 3)*8 + %-1)
    b = b or (t shl (8*(%-1)))
  end repeat
  s3 = s3 xor b
  sipround
  sipround
  s0 = s0 xor b
  s2 = s2 xor 0FFh
  sipround
  sipround
  sipround
  sipround
  out = s0 xor s1 xor s2 xor s3
end macro

load mk0:8 from keys:32
load mk1:8 from keys:40
siphash nA, src, srcsize, mk0, mk1
siphash nB, src, srcsize, mk0 xor 5a5a5a5a5a5a5a5ah, mk1 xor 3c3c3c3c3c3c3c3ch
nonce0 = nA and M32
nonce1 = nA shr 32
nonce2 = nB and M32

; ---- ChaCha20 ----
macro qr a*, b*, c*, d*
  a = (a + b) and M32
  d = d xor a
  d = ((d shl 16) or (d shr 16)) and M32
  c = (c + d) and M32
  b = b xor c
  b = ((b shl 12) or (b shr 20)) and M32
  a = (a + b) and M32
  d = d xor a
  d = ((d shl 8) or (d shr 24)) and M32
  c = (c + d) and M32
  b = b xor c
  b = ((b shl 7) or (b shr 25)) and M32
end macro
macro emitw x*, s*
  w = (x + s) and M32
  repeat 4
    if pos < srcsize
      load p:1 from src:pos
      db p xor ((w shr (8*(%-1))) and 255)
      pos = pos + 1
    end if
  end repeat
end macro

virtual at 0
  bin::
  db 'AXLB', 1, 0, 0, 0
  dd publen
  dd srcsize
  dd nonce0, nonce1, nonce2
  ; ข้อความเปิด
  bol = 1
  keep = 0
  repeat srcsize
    load c:1 from src:%-1
    if bol
      if c = 32 | c = 9 | c = 13 | c = 10
        keep = 0
      else
        keep = 1
      end if
    end if
    if keep
      db c
    end if
    if c = 10
      bol = 1
    else
      bol = 0
    end if
  end repeat
  assert $ - $$ = 28 + publen
  ; ตัวโค้ดเข้ารหัส
  pos = 0
  ctr = 1
  while pos < srcsize
    i0 = 61707865h
    i1 = 3320646Eh
    i2 = 79622D32h
    i3 = 6B206574h
    iterate n, 4, 5, 6, 7, 8, 9, 10, 11
      load kk:4 from keys:((n-4)*4)
      i#n = kk
    end iterate
    i12 = ctr
    i13 = nonce0
    i14 = nonce1
    i15 = nonce2
    iterate n, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15
      x#n = i#n
    end iterate
    repeat 10
      qr x0, x4, x8, x12
      qr x1, x5, x9, x13
      qr x2, x6, x10, x14
      qr x3, x7, x11, x15
      qr x0, x5, x10, x15
      qr x1, x6, x11, x12
      qr x2, x7, x8, x13
      qr x3, x4, x9, x14
    end repeat
    emitw x0, i0
    emitw x1, i1
    emitw x2, i2
    emitw x3, i3
    emitw x4, i4
    emitw x5, i5
    emitw x6, i6
    emitw x7, i7
    emitw x8, i8
    emitw x9, i9
    emitw x10, i10
    emitw x11, i11
    emitw x12, i12
    emitw x13, i13
    emitw x14, i14
    emitw x15, i15
    ctr = ctr + 1
  end while
  binlen = $ - $$
  siphash mac, bin, binlen, mk0, mk1
  dq mac
  binlen2 = $ - $$
end virtual

repeat binlen2
  load b:1 from bin:%-1
  db b
end repeat
