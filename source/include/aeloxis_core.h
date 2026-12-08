/* aeloxis_core.h - วิธีเรียก core (เขียนด้วย fasm2) จาก C  ;  core ไม่มี OS: ไม่มี syscall / Win32 / malloc / exit
   ลิงก์:  aeloxis_core.o (ELF64) หรือ aeloxis_core.obj (COFF x64)  สร้างด้วย  fasmg -i FMT=0|1 src/core_obj.asm ...
   ใช้:
       static char out[1 << 24], err[4096];
       AeloxisBlock b = {0};
       b.src = text; b.src_len = n;              // ไม่ต้องมี '\\0' ปิดท้าย
       b.out = out; b.out_cap = sizeof out;      // ข้อความ fasm2 ที่แปลได้
       b.err = err; b.err_cap = sizeof err;      // ข้อความ error (ปิดท้ายด้วย '\\0' เสมอ)
       b.mode = 1;                               // 1 = ปล่อย asm   0 = dump AST (ดีบัก)
       int st = AELOXIS_COMPILE(&b);             // 0 สำเร็จ, 1 โค้ดมีที่ผิด, 2 ขีดจำกัด/บัฟเฟอร์เต็ม, 3 ต้องการแพ็กเกจ inc
       //   status 3: ข้อความ err = "need-inc:NAME" -> อ่านไฟล์ inc/NAME.inc ต่อท้าย b.inc (ก้อนละ [ความยาว 8 ไบต์][zip]) แล้วเรียกใหม่
   core ไม่ thread-safe (สถานะเป็น global) แต่เรียกซ้ำได้ ; ทุกการเขียนตรวจขอบเขต out/err */
#ifndef AELOXIS_CORE_H
#define AELOXIS_CORE_H
typedef struct {
    const void *src;            /* +0  */
    unsigned long long src_len; /* +8  */
    void *out;                  /* +16 */
    unsigned long long out_cap; /* +24 */
    void *err;                  /* +32 */
    unsigned long long err_cap; /* +40 */
    unsigned long long mode;    /* +48 */
    unsigned long long out_len; /* +56  <- core */
    unsigned long long err_len; /* +64  <- core */
    unsigned long long status;  /* +72  <- core: 0 ok, 1 error in the code, 2 limit/buffer full, 3 a package is needed (err = "need-inc:NAME") */
    const void *inc;            /* +80  packages: a list of [8-byte length][zip file of inc/NAME.inc] ; 0 = none */
    unsigned long long inc_len; /* +88  total bytes of that list */
} AeloxisBlock;

#if defined(_WIN32)
  extern int aeloxis_compile_ms(AeloxisBlock *);
  #define AELOXIS_COMPILE(b) aeloxis_compile_ms(b)
#else
  extern int aeloxis_compile(AeloxisBlock *);
  #define AELOXIS_COMPILE(b) aeloxis_compile(b)
#endif
#endif
