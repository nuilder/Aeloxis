/* axasm.h - คำแนะนำสำหรับในบล็อก asm64x: { ... } (ฝั่ง IDE เท่านั้น ไม่มีผลกับตัวแปล) */
#ifndef AX_ASM_H
#define AX_ASM_H
typedef struct { const char *name; const char *help; } AxAsmItem;
static const AxAsmItem ax_asm_items[] = {
    { "mov", "mov dst, src   copy" }, { "movzx", "movzx r, r/m8|16   copy and zero-extend" }, { "movsx", "movsx r, r/m8|16   copy and sign-extend" },
    { "movsxd", "movsxd r64, r/m32   sign-extend 32 -> 64" }, { "lea", "lea r, [addr]   load an address (no memory access)" },
    { "xchg", "xchg a, b   swap" }, { "push", "push r/imm   put on the stack" }, { "pop", "pop r   take from the stack" },
    { "add", "add dst, src" }, { "sub", "sub dst, src" }, { "adc", "adc dst, src   add with carry" }, { "sbb", "sbb dst, src   subtract with borrow" },
    { "inc", "inc dst" }, { "dec", "dec dst" }, { "neg", "neg dst   two's complement" }, { "not", "not dst   flip every bit" },
    { "mul", "mul src   rdx:rax = rax * src (unsigned)" }, { "imul", "imul dst, src[, imm]   signed multiply" },
    { "div", "div src   unsigned rdx:rax / src (src = 0 crashes!)" }, { "idiv", "idiv src   signed rdx:rax / src" },
    { "cqo", "cqo   sign-extend rax into rdx (before idiv)" }, { "cdq", "cdq   sign-extend eax into edx" },
    { "and", "and dst, src" }, { "or", "or dst, src" }, { "xor", "xor dst, src   (xor eax, eax = 0)" }, { "test", "test a, b   and, flags only" },
    { "shl", "shl dst, n|cl" }, { "shr", "shr dst, n|cl   logical" }, { "sar", "sar dst, n|cl   arithmetic" },
    { "rol", "rol dst, n|cl" }, { "ror", "ror dst, n|cl" }, { "shld", "shld a, b, n" }, { "shrd", "shrd a, b, n" },
    { "bt", "bt a, bit   test a bit" }, { "bts", "bts a, bit   test and set" }, { "btr", "btr a, bit   test and clear" }, { "btc", "btc a, bit   test and flip" },
    { "bsf", "bsf r, src   lowest set bit" }, { "bsr", "bsr r, src   highest set bit" }, { "popcnt", "popcnt r, src   count set bits" },
    { "lzcnt", "lzcnt r, src   leading zeros" }, { "tzcnt", "tzcnt r, src   trailing zeros" }, { "bswap", "bswap r   reverse byte order" },
    { "cmp", "cmp a, b   subtract, flags only" },
    { "jmp", "jmp label" }, { "je", "je label   jump if equal" }, { "jz", "jz label   jump if zero" }, { "jne", "jne label   jump if not equal" },
    { "jnz", "jnz label   jump if not zero" }, { "jg", "jg label   signed >" }, { "jge", "jge label   signed >=" }, { "jl", "jl label   signed <" },
    { "jle", "jle label   signed <=" }, { "ja", "ja label   unsigned >" }, { "jae", "jae label   unsigned >=" }, { "jb", "jb label   unsigned <" },
    { "jbe", "jbe label   unsigned <=" }, { "js", "js label   jump if negative" }, { "jns", "jns label   jump if not negative" },
    { "jo", "jo label   jump on overflow" }, { "jno", "jno label" }, { "jc", "jc label   jump on carry" }, { "jnc", "jnc label" },
    { "loop", "loop label   dec rcx, jump if not zero" }, { "call", "call label|reg" }, { "ret", "ret   return" },
    { "cmove", "cmove r, src   move if equal" }, { "cmovne", "cmovne r, src" }, { "cmovg", "cmovg r, src" }, { "cmovl", "cmovl r, src" },
    { "cmova", "cmova r, src" }, { "cmovb", "cmovb r, src" },
    { "sete", "sete r8   set 1 if equal" }, { "setne", "setne r8" }, { "setg", "setg r8" }, { "setl", "setl r8" }, { "seta", "seta r8" }, { "setb", "setb r8" },
    { "movsb", "movsb   copy byte [rsi] -> [rdi]" }, { "movsq", "movsq   copy 8 bytes [rsi] -> [rdi]" }, { "stosb", "stosb   [rdi] = al" },
    { "stosq", "stosq   [rdi] = rax" }, { "lodsb", "lodsb   al = [rsi]" }, { "scasb", "scasb   compare al with [rdi]" },
    { "rep", "rep   repeat the string instruction rcx times" }, { "repe", "repe   repeat while equal" }, { "repne", "repne   repeat while not equal" },
    { "cld", "cld   direction flag = up" }, { "std", "std   direction flag = down" }, { "lock", "lock   make the next instruction atomic" },
    { "xadd", "xadd dst, src   exchange and add" }, { "cmpxchg", "cmpxchg dst, src   compare and swap" },
    { "mfence", "mfence   memory barrier" }, { "lfence", "lfence   load barrier" }, { "sfence", "sfence   store barrier" },
    { "prefetcht0", "prefetcht0 [addr]   cache hint" }, { "clflush", "clflush [addr]   flush a cache line" },
    { "cpuid", "cpuid   eax = leaf; fills eax ebx ecx edx" }, { "rdtsc", "rdtsc   time-stamp counter -> edx:eax" }, { "rdrand", "rdrand r   hardware random (CF = ok)" },
    { "rdseed", "rdseed r   hardware seed (CF = ok)" }, { "pause", "pause   spin-wait hint" }, { "nop", "nop   do nothing" }, { "hlt", "hlt   stop the CPU (privileged)" },
    { "syscall", "syscall   call the kernel (Linux: rax = number)" }, { "int3", "int3   breakpoint" }, { "ud2", "ud2   invalid opcode (crash on purpose)" },
    { "cli", "cli   disable interrupts (privileged)" }, { "sti", "sti   enable interrupts (privileged)" },
    { "in", "in al, dx   read an I/O port (privileged)" }, { "out", "out dx, al   write an I/O port (privileged)" },
    { "lgdt", "lgdt [m]   load GDT (privileged)" }, { "lidt", "lidt [m]   load IDT (privileged)" },
    { "movq", "movq xmm, r/m64   SSE move 64 bits" }, { "movd", "movd xmm, r/m32" }, { "movaps", "movaps xmm, m128   aligned 128-bit move" },
    { "movups", "movups xmm, m128   unaligned 128-bit move" }, { "addsd", "addsd xmm, xmm/m64   float add" }, { "subsd", "subsd xmm, xmm/m64" },
    { "mulsd", "mulsd xmm, xmm/m64" }, { "divsd", "divsd xmm, xmm/m64" }, { "sqrtsd", "sqrtsd xmm, xmm/m64" },
    { "cvtsi2sd", "cvtsi2sd xmm, r/m64   int -> double" }, { "cvttsd2si", "cvttsd2si r64, xmm/m64   double -> int" },
    { "pxor", "pxor xmm, xmm   (pxor x, x = 0)" }, { "paddq", "paddq xmm, xmm" }, { "pshufd", "pshufd xmm, xmm, imm8" },
    { "db", "db 1, 2, 'text'   raw bytes" }, { "dw", "dw 1, 2   raw 16-bit words" }, { "dd", "dd 1, 2   raw 32-bit" }, { "dq", "dq 1, 2   raw 64-bit" },
    { "align", "align 16   pad to a multiple of 16" }, { "times", "times n db 0   repeat" },
    { 0, 0 } };
static const char *const ax_asm_regs[] = {
    "rax","rbx","rcx","rdx","rsi","rdi","rbp","rsp","r8","r9","r10","r11","r12","r13","r14","r15",
    "eax","ebx","ecx","edx","esi","edi","ebp","esp","r8d","r9d","r10d","r11d","r12d","r13d","r14d","r15d",
    "ax","bx","cx","dx","si","di","bp","sp","al","bl","cl","dl","ah","bh","ch","dh","sil","dil",
    "xmm0","xmm1","xmm2","xmm3","xmm4","xmm5","xmm6","xmm7","xmm8","xmm9","xmm10","xmm11","xmm12","xmm13","xmm14","xmm15",
    "cr0","cr2","cr3","cr4","rip","byte","word","dword","qword","ptr", 0 };

/* caret อยู่ในบล็อก asm64x: { ... } หรือไม่ (นับจากต้นไฟล์ถึง caret ; ข้ามคอมเมนต์ # และข้อความ "...") */
static int ax_in_asm_block(const char *b, unsigned caret) {
    unsigned i = 0; int pending = 0, inasm = 0, depth = 0;
    while (i < caret) {
        char c = b[i];
        if (c == '#') { while (i < caret && b[i] != '\n') i++; continue; }
        if (c == '"' && !inasm) { i++; while (i < caret && b[i] != '"' && b[i] != '\n') i++; i++; continue; }
        if (!inasm && (c == 'a') && i + 6 <= caret && b[i+1] == 's' && b[i+2] == 'm' && b[i+3] == '6' && b[i+4] == '4' && b[i+5] == 'x' &&
            (i == 0 || !((b[i-1] >= 'a' && b[i-1] <= 'z') || (b[i-1] >= 'A' && b[i-1] <= 'Z') || (b[i-1] >= '0' && b[i-1] <= '9') || b[i-1] == '_'))) { pending = 1; i += 6; continue; }
        if (pending && c == '{') { inasm = 1; depth = 1; pending = 0; i++; continue; }
        if (pending && c != ' ' && c != '\t' && c != ':' && c != '\n' && c != '\r') pending = 0;
        if (inasm) { if (c == '{') depth++; else if (c == '}') { depth--; if (depth == 0) inasm = 0; } }
        i++;
    }
    return inasm;
}
#endif
