; core_code - โค้ดของทุกโมดูล + core_run  (ไม่ผูกกับ OS ใด ๆ)
; ตัวป้องกัน stack ของตัวแปลเอง: ฟังก์ชันที่เรียกตัวเองซ้ำ (parser / codegen) ตรวจที่ทางเข้าว่าใช้ stack เกินงบหรือยัง
; (ซ้อนวงเล็บ/บล็อกลึกเกิน -> error ชัดเจน แทนที่จะ segfault ; งบเล็กพอสำหรับ stack 1 MB ของโปรแกรมที่ฝัง core)
CORE_STACK_BUDGET = 393216
macro core_stack_check
    mov r11, [core_sp]
    sub r11, rsp
    cmp r11, CORE_STACK_BUDGET
    ja core_too_deep
end macro

include '../lexer/lexer_code.asm'
include '../parser/parser_code.asm'
include '../debug/debug_dump_code.asm'
include '../codegen/codegen_code.asm'
include '../codegen/ir_peep.asm'
include '../codegen/ir_exam.asm'
include 'core_api.asm'
include 'core_pkg.asm'
include 'core_load.asm'
include 'core_xl.asm'

; core_run(rdi = ptr ซอร์สที่ลงท้ายด้วย 0)
; cg_mode=0 -> dump AST, cg_mode=1 -> ปล่อย asm
core_run:
    push rdi
    call pk_load
    pop rdi
    call tokenize
    mov dword [tok_index], 0
    call parse_program
    mov [ast_root], rax
    cmp dword [cg_mode], 0
    jne .cg
    call dump_ast
    ret
.cg:
    call cg_program
    ret
