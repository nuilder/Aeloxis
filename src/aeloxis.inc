; =====================================================================
; aeloxis.inc - ค่าสำคัญของ core ทั้งหมดอยู่ที่นี่ที่เดียว  (core ไม่รู้จัก OS เลย: ไม่มี syscall / Win32 / ตัวเลือก OS)
;   core เป็นฟังก์ชันล้วน:  aeloxis_compile(block*)  ดู core/core_api.asm
; =====================================================================
AEL_VERSION_TEXT equ '1.0.1'

; ---- ขีดจำกัด / ขนาดโครงสร้าง ----
MAX_TOKENS = 1048576          ; ใหญ่เกินนี้ -> error ชัดเจน (ไม่เขียนทะลุบัฟเฟอร์)
TOKEN_SIZE = 24
NODE_SIZE  = 64
MAX_NODES  = 1048576
CGS_MAX    = 65536           ; จำนวนตัวแปรสูงสุดในตารางสัญลักษณ์ (ช่องละ 32 ไบต์)
FUNCS_MAX  = 8192            ; จำนวนฟังก์ชันระดับบนสุดสูงสุด
SLOT_VALUES = 8              ; ค่า (qword) ที่ใส่ในตัวแปรหนึ่งตัวได้ (ช่อง 64 ไบต์)
LOOP_MAX   = 128             ; ความลึกของ loop ซ้อนสูงสุด

; ---- ธง/สถานะของตัวแปร (ตารางสัญลักษณ์ cg_seen) ----
VF_CONST   = 1               ; con  : อ่านได้อย่างเดียว
VF_GHOST   = 2
VF_SCR     = 4               ; scr  : อยู่แค่ในบล็อกที่ประกาศ
VF_PUB     = 8               ; pub  : ใช้ได้ทั้งไฟล์
VS_ALIVE   = 0               ; สถานะ: ปกติ
VS_NLDEL   = 1               ; สถานะ: ถือค่า nldel (ไม่มีค่าจริง ๆ รอ purge)
VS_PURGED  = 2               ; สถานะ: ถูก purge แล้ว (ต้องประกาศใหม่)

; ---- รหัส token ----
T_NUMBER=0 
T_STRING=1
T_CMDLIT=2
T_RAWSTRING=3
T_IDENT=4
T_KEYWORD=5
T_EQ=6
T_COLON=7
T_DOT=8
T_COMMA=9
T_SEMI=10
T_LBRACE=11
T_RBRACE=12
T_LPAREN=13
T_RPAREN=14
T_LBRACKET=15
T_RBRACKET=16
T_PLUS=17
T_MINUS=18
T_STAR=19
T_SLASH=20
T_PERCENT=21
T_PLUSPLUS=22
T_MINUSMINUS=23
T_EQEQ=24
T_NEQ=25
T_GT=26
T_LT=27
T_GE=28
T_LE=29
T_EOF=30
T_MCODE=31
T_BAD=32
T_ARROW=33

; ---- รหัส node ของ AST / ตัวดำเนินการ ----
N_NUM=1
N_STR=2
N_IDENT=3
N_BINOP=4
N_UNARY=5
N_MEMREF=6
N_INDEX=7
N_CALL=8
N_VARDECL=9
N_INCDEC=10
N_IF=11
N_ELIF=12
N_WHILE=13
N_FOR=14
N_FUNCDECL=15
N_PARAM=16
N_RETURN=17
N_BREAK=18
N_CONTINUE=19
N_MNEMONIC=20
N_ASMBLOCK=21
N_RAWLINE=22
N_EXPRSTMT=23
N_ARRAY=24
N_MCODE=25
N_CMDLIT=26
N_PROTECT=27
N_EMPTY=28
N_NLDEL=29
N_PURGE=30
N_INOS=31
N_LABEL=32
N_GOTO=33
N_PAR=34
N_THREAD=35
N_WAIT=36
UL_MAX=8192

OP_RANGE=40
OP_ADD=1
OP_SUB=2
OP_EQEQ=3
OP_NEQ=4
OP_GT=5
OP_LT=6
OP_GE=7
OP_LE=8
OP_NEG=9
OP_MUL=10
OP_DIV=11
OP_MOD=12
OP_AND=13
OP_OR=14
OP_XOR=15
OP_NOT=16

; ---- ขนาดบัฟเฟอร์ที่ core เก็บเอง ----
SRC_MAX    = 4194304         ; ซอร์สใหญ่สุด 4 MB (เกิน -> status 2, ไม่เขียนทะลุ)

; ---- block ที่ host ส่งให้ aeloxis_compile (ทุกช่อง qword) ----
BLK_SRC     = 0              ; ชี้ซอร์ส (ไม่ต้องมี 0 ปิดท้าย core คัดลอกไปปิดเอง)
BLK_SRCLEN  = 8
BLK_OUT     = 16             ; บัฟเฟอร์ผลลัพธ์ (ข้อความ fasm2)
BLK_OUTCAP  = 24
BLK_ERR     = 32             ; บัฟเฟอร์ข้อความ error
BLK_ERRCAP  = 40
BLK_MODE    = 48             ; 1 = ปล่อย asm , 0 = dump AST (ดีบัก)
BLK_OUTLEN  = 56             ; <- core เขียนกลับ : จำนวนไบต์ใน OUT
BLK_ERRLEN  = 64             ; <- core เขียนกลับ : จำนวนไบต์ใน ERR (ปิดท้ายด้วย 0 เสมอ)
BLK_STATUS  = 72             ; <- core เขียนกลับ : 0 สำเร็จ, 1 โค้ดมีที่ผิด, 2 ขีดจำกัด/บัฟเฟอร์เต็ม, 3 ต้องการแพ็กเกจ (ข้อความ ERR = need-inc:ชื่อ), 4 ต้องการไฟล์ของ load (ERR = need-src:path)
BLK_INC     = 80              ; (host ใส่) ชี้ชุดแพ็กเกจ inc: แต่ละก้อน = ความยาว 8 ไบต์ + ไฟล์ zip ; 0 = ไม่มี
BLK_INCLEN  = 88
BLK_FILES   = 96              ; (host ใส่) ไฟล์ที่ load("...") ขอ: ก้อนละ [ความยาว path 8][path][ความยาวข้อมูล 8][ข้อมูล] ; 0 = ไม่มี
BLK_FILESLEN = 104
BLK_SIZE    = 112
