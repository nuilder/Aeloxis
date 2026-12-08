#!/usr/bin/env python3
# สร้างกุญแจแพ็กเกจ .bin ครั้งเดียว: src/core/pk_keys.inc (asm) + c/axl_keys.h (C) ต้องตรงกันเสมอ
# (ไฟล์ทั้งสองมีอยู่แล้ว: เปลี่ยนกุญแจ = แพ็กเกจ .bin เก่าทั้งหมดอ่านไม่ได้ ต้อง build ใหม่)
import secrets
k=secrets.token_bytes(32); m=secrets.token_bytes(16)
print('ไม่ได้เขียนทับไฟล์ (กัน .bin เก่าเสีย). ถ้าจะเปลี่ยนกุญแจ ให้ลบไฟล์เดิมแล้วแก้สคริปต์นี้ให้เขียนไฟล์')
