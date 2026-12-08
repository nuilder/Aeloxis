/* axparse.h - ตัวตรวจไวยากรณ์ (parser) ฝั่ง IDE เขียนด้วย C : tokens -> AST
   กติกาตรงกับ src/parser/parser_code.inc.asm (ใช้เฉพาะตรวจ/ช่วยเขียน; ตัวแปลจริงคือ core)
   เจอ syntax error แล้วหยุดที่ error แรก (เหมือน core) แต่ AST ส่วนที่ผ่านแล้วยังใช้ทำตัวช่วยได้ */
#ifndef AX_PARSE_H
#define AX_PARSE_H
#include "axlex.h"
#include "axpkg.h"

enum { N_NONE, N_NUM, N_STR, N_IDENT, N_BINOP, N_UNARY, N_MEMREF, N_INDEX, N_CALL, N_VARDECL, N_INCDEC, N_IF, N_ELIF,
       N_WHILE, N_FOR, N_FUNCDECL, N_PARAM, N_RETURN, N_BREAK, N_CONTINUE, N_MNEMONIC, N_ASMBLOCK, N_RAWLINE,
       N_EXPRSTMT, N_ARRAY, N_MCODE, N_CMDLIT, N_PROTECT, N_EMPTY, N_NLDEL, N_PURGE, N_INOS, N_LABEL, N_GOTO, N_PAR };
enum { OP_ADD = 1, OP_SUB, OP_EQEQ, OP_NEQ, OP_GT, OP_LT, OP_GE, OP_LE, OP_NEG, OP_MUL, OP_DIV, OP_MOD, OP_AND, OP_OR, OP_XOR, OP_NOT };
enum { VF_CONST = 1, VF_GHOST = 2, VF_SCR = 4, VF_PUB = 8, VF_GROUP = 16 };

#define AX_MAX_NODE 1048576
typedef struct {
    u8 kind, op; u16 flags; u32 line, end_line;
    int tok;                  /* token ชื่อ (ตัวแปร/ฟังก์ชัน/พารามิเตอร์) */
    int a, b;                 /* ลูก: นิพจน์ */
    int body, body2;          /* บล็อกคำสั่ง (if/else/while/for/function) */
    int list;                 /* รายการ: อาร์กิวเมนต์ / ชื่อเพิ่ม / พารามิเตอร์ / elif */
    int next;                 /* ตัวถัดไปในรายการ */
    u32 bl, be, bl2, be2;     /* บรรทัดของ { และ } ของ body / body2 (ใช้หาตัวแปรที่มองเห็น ณ ตำแหน่ง caret) */
} AxNode;

static AxNode ax_node[AX_MAX_NODE + 2];
static int ax_nnode, ax_root, ax_perr, ax_pos;
static u32 ax_last_bl, ax_last_be;

static void ax_fail_at(int line, const char *m) {
    if (ax_perr) return;
    ax_perr = 1;
    ax_diag_add(line, 0, m);
    ax_pos = ax_ntok - 1;                       /* ดัน cursor ไป EOF ให้ทุกอย่างจบเร็ว */
}
static int  ax_cur(void) { return ax_tok[ax_pos].kind; }
static int  ax_curline(void) { return (int)ax_tok[ax_pos].line; }
static void ax_adv(void) { if (ax_pos < ax_ntok - 1) ax_pos++; }
static int  ax_is(int k) { return ax_tok[ax_pos].kind == k; }
static int ax_os_only;                          /* 0 = ทุก OS, 2 = in:linux, 3 = in:windows */
static int ax_uses_cpu;                          /* พบ in:cpu */
static int ax_uses_lib;                          /* พบ in:py / in:lua / in:c / in:lib : ไลบรารีให้ภาษาอื่นเรียก */
static int ax_uses_time;                         /* พบ in:time */
static int ax_uses_os;                           /* พบบรรทัด  in:os  ในโปรแกรม */
static int ax_uses_hw;                           /* พบ in:hw */
static int ax_uses_par;                          /* พบ hardware:cpu:core:do.all */
static int ax_tok_word(int t, const char *w) {   /* token เป็นตัวระบุที่มีข้อความตรงกับ w */
    unsigned i = 0;
    if (t >= ax_ntok || ax_tok[t].kind != T_IDENT) return 0;
    while (w[i] && i < ax_tok[t].len && ax_src[ax_tok[t].start + i] == w[i]) i++;
    return w[i] == 0 && i == ax_tok[t].len;
}

/* คำที่ห้ามอยู่ใน asm64x (ต้องตรงกับ asm_deny_tab ใน core) */
static const char *const ax_asm_deny[] = { "include","format","section","segment","org","entry","macro","calminstruction","virtual","load","store",
    "restore","purge","define","namespace","repeat","iterate","rept","irp","irps","match","rawmatch","postpone","struc","restruc","local",
    "element","file","eval","esc","if","else","end","assert","err","display","irpv","rmatch", 0 };
static int ax_asm_denied(int t) {
    int k; unsigned i;
    if (t >= ax_ntok || (ax_tok[t].kind != T_IDENT && ax_tok[t].kind != T_KEYWORD)) return 0;
    for (k = 0; ax_asm_deny[k]; k++) {
        const char *w = ax_asm_deny[k];
        for (i = 0; w[i] && i < ax_tok[t].len && ael_lower(ax_src[ax_tok[t].start + i]) == w[i]; i++) { }
        if (w[i] == 0 && i == ax_tok[t].len) return 1;
    }
    return 0;
}
static int  ax_iskw(const char *k) { return ax_tok_is_kw(ax_pos, k); }
static int  ax_prevline(void) { return ax_pos > 0 ? (int)ax_tok[ax_pos - 1].line : 1; }

static int ax_new(int kind, int line) {
    if (ax_nnode >= AX_MAX_NODE) { ax_fail_at(line, "program too large (more than 1048575 nodes)"); return 0; }
    memset(&ax_node[ax_nnode], 0, sizeof ax_node[ax_nnode]);   /* ต้องล้างเสมอ: ไม่งั้นค่าเก่าจากการวิเคราะห์ครั้งก่อน (next/list/body) รั่วเข้ามา = IDE เห็นคำสั่งที่ลบไปแล้ว */
    ax_node[ax_nnode].kind = (u8)kind; ax_node[ax_nnode].line = (u32)line; ax_node[ax_nnode].end_line = (u32)line;
    return ax_nnode++;
}
static int ax_expect(int k, const char *m) {
    if (ax_is(k)) { ax_adv(); return 1; }
    ax_fail_at(ax_curline(), m);
    return 0;
}

static int ax_parse_expr(void);
static int ax_parse_block(void);
static int ax_parse_stmt(void);
static int ax_parse_primary_impl(void);
static int ax_parse_unary_impl(void);
static int ax_parse_block_impl(void);
static int ax_parse_stmt_impl(void);
static int ax_parse_primary(void);
static int ax_parse_unary(void);

/* กันซ้อนลึกจน stack ของ IDE หมด (ตัวแปลฝั่ง core มีตัวป้องกันของตัวเองอยู่แล้ว) */
#define AX_MAX_DEPTH 4000
static int ax_depth;
static int ax_parse_primary(void) {
    int r;
    if (ax_depth >= AX_MAX_DEPTH) { ax_fail_at(ax_curline(), "nesting is too deep (too many nested parentheses, blocks or operators)"); return 0; }
    ax_depth++; r = ax_parse_primary_impl(); ax_depth--; return r;
}
static int ax_parse_unary(void) {
    int r;
    if (ax_depth >= AX_MAX_DEPTH) { ax_fail_at(ax_curline(), "nesting is too deep (too many nested parentheses, blocks or operators)"); return 0; }
    ax_depth++; r = ax_parse_unary_impl(); ax_depth--; return r;
}
static int ax_parse_block(void) {
    int r;
    if (ax_depth >= AX_MAX_DEPTH) { ax_fail_at(ax_curline(), "nesting is too deep (too many nested parentheses, blocks or operators)"); return 0; }
    ax_depth++; r = ax_parse_block_impl(); ax_depth--; return r;
}
static int ax_pend_head, ax_pend_tail;     /* methods written inside a group { } : they follow the group's declaration */
static int ax_parse_stmt(void) {
    int r;
    if (ax_depth >= AX_MAX_DEPTH) { ax_fail_at(ax_curline(), "nesting is too deep (too many nested parentheses, blocks or operators)"); return 0; }
    ax_depth++; r = ax_parse_stmt_impl(); ax_depth--;
    if (r && ax_pend_head) { ax_node[r].next = ax_pend_head; ax_pend_head = ax_pend_tail = 0; }
    return r;
}

static int ax_parse_primary_impl(void) {
    int n, t = ax_pos, line = ax_curline();
    switch (ax_cur()) {
    case T_NUMBER:  n = ax_new(N_NUM, line);    ax_node[n].tok = t; ax_adv(); return n;
    case T_STRING:  n = ax_new(N_STR, line);    ax_node[n].tok = t; ax_adv(); return n;
    case T_CMDLIT:  n = ax_new(N_CMDLIT, line); ax_node[n].tok = t; ax_adv(); return n;
    case T_MCODE:   n = ax_new(N_MCODE, line);  ax_node[n].tok = t; ax_adv(); return n;
    case T_LPAREN: {
        int e;
        ax_adv(); e = ax_parse_expr();
        if (!ax_expect(T_RPAREN, "expected ')'")) return 0;
        return e;
    }
    case T_KEYWORD:
        if (ax_iskw("true") || ax_iskw("false") || ax_iskw("nl")) { n = ax_new(N_NUM, line); ax_node[n].tok = t; ax_adv(); return n; }
        if (ax_iskw("nldel")) { n = ax_new(N_NLDEL, line); ax_adv(); return n; }
        if (ax_iskw("protect")) {
            ax_adv();
            if (!ax_expect(T_LPAREN, "expected '(' after protect")) return 0;
            n = ax_new(N_PROTECT, line);
            ax_node[n].body = ax_parse_block();
            if (!ax_expect(T_RPAREN, "expected ')' after protect block")) return 0;
            return n;
        }
        break;
    case T_IDENT: {
        ax_adv();
        if (!ax_is(T_LPAREN)) { n = ax_new(N_IDENT, line); ax_node[n].tok = t; return n; }
        ax_adv();
        n = ax_new(N_CALL, line); ax_node[n].tok = t;
        if (!ax_is(T_RPAREN)) {
            int last = 0;
            for (;;) {
                int arg;
                if (ax_is(T_COMMA)) arg = ax_new(N_EMPTY, ax_curline());   /* send(, data) : ปลายทางว่าง */
                else arg = ax_parse_expr();
                if (ax_perr) return n;
                if (last) ax_node[last].next = arg; else ax_node[n].list = arg;
                last = arg;
                if (!ax_is(T_COMMA)) break;
                ax_adv();
            }
        }
        if (!ax_expect(T_RPAREN, "expected ')' to close the call")) return n;
        return n;
    }
    default: break;
    }
    if (ax_cur() == T_EOF) ax_fail_at(ax_curline() > ax_prevline() ? ax_prevline() : ax_curline(), "expected an expression (unexpected end of file)");
    else if (ax_cur() == T_RBRACE) ax_fail_at(line, "'}' without a matching '{'");
    else if (ax_cur() == T_KEYWORD) {
        char m[120]; unsigned k, l = ax_tok[ax_pos].len; m[0] = 0; ael_cat(m, sizeof m, "'");
        for (k = 0; k < l && k < 30; k++) { char c[2]; c[0] = ax_src[ax_tok[ax_pos].start + k]; c[1] = 0; ael_cat(m, sizeof m, c); }
        ael_cat(m, sizeof m, "' cannot be used here (expected an expression)");
        ax_fail_at(line, m);
    } else ax_fail_at(line, "expected an expression");
    return 0;
}

static int ax_parse_postfix(void) {
    int e = ax_parse_primary();
    while (!ax_perr) {
        int idx, n, line = ax_curline();
        if (ax_is(T_LBRACKET)) ax_adv();
        else if (ax_node[e].kind == N_IDENT && ax_is(T_COLON) && ax_pos + 1 < ax_ntok && ax_tok[ax_pos + 1].kind == T_LBRACKET) { ax_adv(); ax_adv(); }   /* name:[i] */
        else break;
        idx = ax_parse_expr();
        if (!ax_expect(T_RBRACKET, "expected ']'")) return e;
        n = ax_new(N_INDEX, line); ax_node[n].a = e; ax_node[n].b = idx; e = n;
    }
    return e;
}

static int ax_parse_unary_impl(void) {
    int line = ax_curline(), n, e;
    if (ax_is(T_MINUS)) { ax_adv(); e = ax_parse_unary(); n = ax_new(N_UNARY, line); ax_node[n].op = OP_NEG; ax_node[n].a = e; return n; }
    if (ax_iskw("not")) { ax_adv(); e = ax_parse_unary(); n = ax_new(N_UNARY, line); ax_node[n].op = OP_NOT; ax_node[n].a = e; return n; }
    if (ax_is(T_LBRACKET)) {
        ax_adv(); e = ax_parse_expr();
        if (!ax_expect(T_RBRACKET, "expected ']'")) return 0;
        n = ax_new(N_MEMREF, line); ax_node[n].a = e; return n;
    }
    return ax_parse_postfix();
}

static int ax_binop(void) {
    switch (ax_cur()) {
    case T_PLUS: return OP_ADD; case T_MINUS: return OP_SUB; case T_EQEQ: return OP_EQEQ; case T_NEQ: return OP_NEQ;
    case T_GT: return OP_GT; case T_LT: return OP_LT; case T_GE: return OP_GE; case T_LE: return OP_LE;
    case T_STAR: return OP_MUL; case T_SLASH: return OP_DIV; case T_PERCENT: return OP_MOD;
    case T_KEYWORD: if (ax_iskw("and")) return OP_AND; if (ax_iskw("or")) return OP_OR; if (ax_iskw("xor")) return OP_XOR; return 0;
    }
    return 0;
}

static int ax_parse_expr(void) {        /* ซ้ายไปขวา ไม่มีลำดับความสำคัญ (ตรงกับ core) */
    int e = ax_parse_unary();
    while (!ax_perr) {
        int op = ax_binop(), line, r, n;
        if (!op) break;
        line = ax_curline(); ax_adv();
        r = ax_parse_unary();
        n = ax_new(N_BINOP, line); ax_node[n].op = (u8)op; ax_node[n].a = e; ax_node[n].b = r; e = n;
    }
    return e;
}

static int ax_colon_opt(const char *m) {      /* ก่อนบล็อก { } จะมี ":" หรือไม่ก็ได้ : function f(x): { }  =  function f(x) { } */
    if (ax_is(T_COLON)) { ax_adv(); return 1; }
    if (ax_is(T_LBRACE)) return 1;
    ax_fail_at(ax_curline(), m); return 0;
}
static int ax_parse_block_impl(void) {       /* { stmt* } -> รายการคำสั่ง */
    int head = 0, last = 0;
    if (!ax_expect(T_LBRACE, "expected '{' to start a block")) return 0;
    ax_last_bl = ax_tok[ax_pos - 1].line;
    while (!ax_is(T_RBRACE) && !ax_is(T_EOF) && !ax_perr) {
        int s = ax_parse_stmt();
        if (ax_perr || !s) break;
        if (last) ax_node[last].next = s; else head = s;
        last = s; while (ax_node[last].next) last = ax_node[last].next;
    }
    if (!ax_perr && ax_is(T_EOF)) { ax_fail_at(ax_prevline(), "'}' is missing - the block is never closed"); return head; }
    ax_last_be = (u32)ax_curline();
    if (!ax_perr) ax_adv();
    return head;
}
#define AX_BODY(n) do { ax_node[n].body = ax_parse_block(); ax_node[n].bl = ax_last_bl; ax_node[n].be = ax_last_be; } while (0)

/* pub g = {a, b, c} : กลุ่มตัวแปร  g.a  g.b  g.c  (สมาชิกเก็บใน body, b = 1) */
static void ax_group_members(int n) {
    int last = 0;
    ax_node[n].b = 1; ax_adv();                  /* ข้าม { */
    if (ax_is(T_RBRACE)) { ax_adv(); return; }   /* pub g = {} : empty group */
    for (;;) {
        int id;
        if (ax_iskw("function")) {                  /* Java style: a method written inside the group (the IDE renamed it  group|name  already) */
            int sp = ax_pend_head, st = ax_pend_tail, f;
            ax_pend_head = ax_pend_tail = 0;
            f = ax_parse_stmt();
            ax_pend_head = sp; ax_pend_tail = st;
            if (ax_perr || !f) return;
            if (ax_pend_head) ax_node[ax_pend_tail].next = f; else ax_pend_head = f;
            ax_pend_tail = f;
            if (ax_is(T_COMMA)) ax_adv();
            if (ax_is(T_RBRACE)) break;
            continue;
        }
        if (ax_iskw("pub") || ax_iskw("scr") || ax_iskw("con")) ax_adv();       /* pub / scr / con in front of a member */
        if (!ax_is(T_IDENT)) { ax_fail_at(ax_curline(), "this is not a declaration - a loaded file (or a group { }) can only contain pub / scr / con / function declarations (put print, calls, return, if, while in the main file)"); return; }
        id = ax_new(N_IDENT, ax_curline()); ax_node[id].tok = ax_pos; ax_adv();
        if (last) ax_node[last].next = id; else ax_node[n].body = id;
        last = id;
        if (ax_is(T_EQ)) { ax_adv(); if (ax_is(T_LBRACE) && ax_pos + 1 < ax_ntok && ax_tok[ax_pos + 1].kind == T_RBRACE) { ax_adv(); ax_adv(); } else ax_node[id].a = ax_parse_expr(); if (ax_perr) return; }       /* name = value  /  name = {} (empty list) */
        if (ax_is(T_COMMA)) { ax_adv(); if (ax_is(T_RBRACE)) break; continue; }
        if ((ax_is(T_IDENT) || ax_iskw("pub") || ax_iskw("scr") || ax_iskw("con") || ax_iskw("function")) && ax_curline() > ax_tok[ax_pos - 1].line) continue;                  /* a new line + a name = the next member (like a Lua table) */
        break;
    }
    ax_expect(T_RBRACE, "this line is not a declaration - a loaded file (or a group { }) can only contain pub / scr / con / function declarations: no print(), calls like main(), return, if, while (put those in the main file)");
}
static int ax_is_mnemonic(int t) {
    static const char *const m[] = { "mov","add","sub","cmp","test","shl","shr","lea","inc","dec","push","pop","jmp","je","jne","jz","jnz","call","ret", 0 };
    int i;
    if (ax_tok[t].kind != T_IDENT) return 0;
    for (i = 0; m[i]; i++) {
        unsigned j = 0, l = ael_len(m[i]);
        if (l != ax_tok[t].len) continue;
        while (j < l && ax_src[ax_tok[t].start + j] == m[i][j]) j++;
        if (j == l) return 1;
    }
    return 0;
}

static int ax_type_kw(void) {
    static const char *const t[] = { "int","byte","word","dword","qword","float","bool","str","ptr","arr","mcode", 0 };
    int i;
    for (i = 0; t[i]; i++) if (ax_iskw(t[i])) { ax_adv(); return i + 1; }
    return 0;
}

static void ax_end(int n) { if (n && ax_pos > 0) ax_node[n].end_line = ax_tok[ax_pos - 1].line; }

static int ax_parse_stmt_impl(void) {
    int line = ax_curline(), n, t = ax_pos;
    if (ax_iskw("If") || ax_iskw("if")) {
        int cond, last = 0;
        ax_adv(); cond = ax_parse_expr();
        if (!ax_colon_opt("expected ':' or '{' after the If condition")) return 0;
        n = ax_new(N_IF, line); ax_node[n].a = cond; AX_BODY(n);
        while (!ax_perr && ax_iskw("elif")) {
            int e = ax_new(N_ELIF, ax_curline());
            ax_adv(); ax_node[e].a = ax_parse_expr();
            if (!ax_colon_opt("expected ':' or '{' after the elif condition")) return n;
            AX_BODY(e);
            if (last) ax_node[last].next = e; else ax_node[n].list = e;
            last = e;
        }
        if (!ax_perr && ax_iskw("else")) {
            ax_adv();
            if (!ax_colon_opt("expected ':' or '{' after else")) return n;
            ax_node[n].body2 = ax_parse_block(); ax_node[n].bl2 = ax_last_bl; ax_node[n].be2 = ax_last_be;
        }
        ax_end(n); return n;
    }
    if (ax_iskw("while")) {
        int cond; ax_adv(); cond = ax_parse_expr();
        if (!ax_colon_opt("expected ':' or '{' after the while condition")) return 0;
        n = ax_new(N_WHILE, line); ax_node[n].a = cond; AX_BODY(n); ax_end(n); return n;
    }
    if (ax_iskw("for")) {                        /* for (i:start,end,i++): { } */
        int v, s, e, step = 0;
        ax_adv();
        if (!ax_expect(T_LPAREN, "expected '(' after for")) return 0;
        if (!ax_is(T_IDENT)) { ax_fail_at(ax_curline(), "expected the loop variable name"); return 0; }
        v = ax_pos; ax_adv();
        if (!ax_expect(T_COLON, "expected ':' after the loop variable")) return 0;
        s = ax_parse_expr();
        if (!ax_expect(T_COMMA, "expected ',' after the start value")) return 0;
        e = ax_parse_expr();
        if (!ax_expect(T_COMMA, "expected ',' after the end value")) return 0;
        if (!ax_is(T_IDENT)) { ax_fail_at(ax_curline(), "expected the loop variable again (i++ or i--)"); return 0; }
        ax_adv();
        if (ax_is(T_PLUSPLUS)) step = 1; else if (ax_is(T_MINUSMINUS)) step = 2;
        else { ax_fail_at(ax_curline(), "expected ++ or -- as the loop step"); return 0; }
        ax_adv();
        if (!ax_expect(T_RPAREN, "expected ')' to close the for header")) return 0;
        if (!ax_colon_opt("expected ':' or '{' after the for header")) return 0;
        n = ax_new(N_FOR, line); ax_node[n].tok = v; ax_node[n].a = s; ax_node[n].b = e; ax_node[n].op = (u8)step;
        AX_BODY(n); ax_end(n); return n;
    }
    if (ax_iskw("function")) {
        int last = 0;
        ax_adv();
        if (!ax_is(T_IDENT)) { ax_fail_at(ax_curline(), "expected a function name"); return 0; }
        n = ax_new(N_FUNCDECL, line); ax_node[n].tok = ax_pos; ax_adv();
        if (!ax_expect(T_LPAREN, "expected '(' after the function name")) return n;
        if (!ax_is(T_RPAREN)) {
            for (;;) {
                int p;
                if (!ax_is(T_IDENT)) { ax_fail_at(ax_curline(), "expected a parameter name"); return n; }
                p = ax_new(N_PARAM, ax_curline()); ax_node[p].tok = ax_pos; ax_adv();
                if (ax_iskw("float")) ax_adv();              /* name float : a float parameter */
                if (last) ax_node[last].next = p; else ax_node[n].list = p;
                last = p;
                if (!ax_is(T_COMMA)) break;
                ax_adv();
            }
        }
        if (!ax_expect(T_RPAREN, "expected ')' after the parameters")) return n;
        if (ax_iskw("float")) ax_adv();                      /* ) float : the function gives a float back */
        if (!ax_colon_opt("expected ':' or '{' after the function header")) return n;
        AX_BODY(n); ax_end(n); return n;
    }
    if (ax_tok_word(ax_pos, "hardware") && ax_pos + 7 < ax_ntok && ax_tok[ax_pos + 1].kind == T_COLON && ax_tok_word(ax_pos + 2, "cpu") &&
        ax_tok[ax_pos + 3].kind == T_COLON && ax_tok_word(ax_pos + 4, "core") && ax_tok[ax_pos + 5].kind == T_COLON && (ax_tok_word(ax_pos + 6, "do.all") || (ax_tok[ax_pos + 6].kind == T_NUMBER && !(ax_tok[ax_pos + 6].len > 1 && ax_src[ax_tok[ax_pos + 6].start + 1] == 'x')))) {
        int k;                                   /* hardware:cpu:core:do.all: { ... } : ทุก core รันบล็อกนี้ */
        for (k = 0; k < 7; k++) ax_adv();
        if (!ax_colon_opt("expected ':' or '{' after hardware:cpu:core:do.all")) return 0;
        n = ax_new(N_PAR, line); ax_uses_par = 1; AX_BODY(n); ax_end(n); return n;
    }
    if (ax_iskw("return")) {
        ax_adv(); n = ax_new(N_RETURN, line);
        if (!ax_is(T_RBRACE)) ax_node[n].a = ax_parse_expr();
        ax_end(n); return n;
    }
    if (ax_iskw("break"))    { ax_adv(); n = ax_new(N_BREAK, line); return n; }
    if (ax_iskw("continue")) { ax_adv(); n = ax_new(N_CONTINUE, line); return n; }
    if (ax_tok_word(ax_pos, "in") && ax_pos + 2 < ax_ntok && (ax_tok[ax_pos + 1].kind == T_COLON || ax_tok[ax_pos + 1].kind == T_DOT) &&
        ax_tok[ax_pos + 2].kind == T_IDENT && !ax_tok_word(ax_pos + 2, "os") && !ax_tok_word(ax_pos + 2, "linux") && !ax_tok_word(ax_pos + 2, "windows")) {
        if (ax_tok_word(ax_pos + 2, "hw")) ax_uses_hw = 1;
        if (ax_tok_word(ax_pos + 2, "cpu")) ax_uses_cpu = 1;
        else if (ax_tok_word(ax_pos + 2, "time")) { ax_uses_time = 1; ax_uses_os = 1; }
        else if (ax_tok_word(ax_pos + 2, "mem") || ax_tok_word(ax_pos + 2, "noopt") || ax_tok_word(ax_pos + 2, "checked") || ax_tok_word(ax_pos + 2, "file")) { }
        else {                                   /* โมดูลนอก = แพ็กเกจ inc/ชื่อ.inc */
            int pk = ax_pk_find(ax_src + ax_tok[ax_pos + 2].start, ax_tok[ax_pos + 2].len);
            if (pk < 0) { if (ax_npmiss < 8) ax_pk_miss[ax_npmiss++] = ax_pos + 2; }
            else { ax_pk_active[pk] = 1; if (ax_pk[pk].lib) ax_uses_lib = 1; }
        }
        ax_adv(); ax_adv(); ax_adv();            /* in:cpu = คำสั่งระดับ CPU (ไม่พึ่ง OS) ; in:time = เวลา (ใช้ OS) */
        n = ax_new(N_INOS, line); return n;
    }
    if (ax_tok_word(ax_pos, "in") && ax_pos + 2 < ax_ntok && (ax_tok[ax_pos + 1].kind == T_COLON || ax_tok[ax_pos + 1].kind == T_DOT) &&
        (ax_tok_word(ax_pos + 2, "os") || ax_tok_word(ax_pos + 2, "linux") || ax_tok_word(ax_pos + 2, "windows"))) {
        if (ax_tok_word(ax_pos + 2, "linux")) ax_os_only = 2; else if (ax_tok_word(ax_pos + 2, "windows")) ax_os_only = 3;
        ax_adv(); ax_adv(); ax_adv();            /* in:os / in:linux / in:windows = โปรแกรมนี้ใช้ OS */
        ax_uses_os = 1; n = ax_new(N_INOS, line); return n;
    }
    if (ax_tok_word(ax_pos, "goto") && ax_pos + 1 < ax_ntok && ax_tok[ax_pos + 1].kind == T_IDENT) {
        ax_adv(); n = ax_new(N_GOTO, line); ax_node[n].tok = ax_pos; ax_adv(); return n;        /* goto ชื่อ */
    }
    if (ax_tok_word(ax_pos, "label") && ax_pos + 2 < ax_ntok && ax_tok[ax_pos + 1].kind == T_IDENT && ax_tok[ax_pos + 2].kind == T_COLON) {
        ax_adv(); n = ax_new(N_LABEL, line); ax_node[n].tok = ax_pos; ax_adv(); ax_adv(); return n;   /* label ชื่อ: */
    }
    if (ax_iskw("purge")) {                      /* purge [a, b] : ชื่ออยู่บรรทัดเดียวกับ purge */
        int last = 0;
        ax_adv(); n = ax_new(N_PURGE, line);
        while (ax_is(T_IDENT) && ax_curline() == line) {
            int id = ax_new(N_IDENT, line); ax_node[id].tok = ax_pos; ax_adv();
            if (last) ax_node[last].next = id; else ax_node[n].list = id;
            last = id;
            if (!ax_is(T_COMMA)) break;
            ax_adv();
        }
        ax_end(n); return n;
    }
    if (ax_iskw("scr") || ax_iskw("pub") || ax_iskw("con") || ax_iskw("ghost")) {
        int fl = 0, nm, last = 0, e;
        for (;;) {
            if (ax_iskw("scr")) fl |= VF_SCR; else if (ax_iskw("pub")) fl |= VF_PUB;
            else if (ax_iskw("con")) fl |= VF_CONST; else if (ax_iskw("ghost")) fl |= VF_GHOST; else break;
            ax_adv();
        }
        if (!ax_is(T_IDENT)) { ax_fail_at(ax_curline(), "expected a variable name after pub/scr/con"); return 0; }
        nm = ax_pos; ax_adv();
        n = ax_new(N_VARDECL, line); ax_node[n].tok = nm; ax_node[n].flags = (u16)fl;
        while (ax_is(T_COMMA)) {
            int id;
            ax_adv();
            if (!ax_is(T_IDENT)) { ax_fail_at(ax_curline(), "expected another variable name after ','"); return n; }
            id = ax_new(N_IDENT, ax_curline()); ax_node[id].tok = ax_pos; ax_adv();
            if (last) ax_node[last].next = id; else ax_node[n].list = id;
            last = id;
        }
        ax_type_kw();
        if (ax_is(T_EQ) || ax_is(T_COLON)) ax_adv();
        else { ax_end(n); return n; }                    /* pub i2   /   pub a, b   /   pub x int : no value = starts at 0 */
        if (ax_is(T_LBRACE)) { ax_group_members(n); ax_end(n); return n; }
        e = ax_parse_expr(); ax_node[n].a = e; ax_end(n);
        return n;
    }
    if (ax_iskw("asm64x") || ax_iskw("asm86x")) {
        int depth = 1, is86 = ax_iskw("asm86x");
        ax_adv();
        if (!ax_expect(T_COLON, "expected ':' after asm64x")) return 0;
        if (!ax_expect(T_LBRACE, "expected '{' after asm64x:")) return 0;
        while (depth > 0 && !ax_is(T_EOF)) {
            if (ax_is(T_LBRACE)) depth++; else if (ax_is(T_RBRACE)) depth--;
            else if (!is86 && ax_tok[ax_pos].kind == T_EQ) { ax_fail_at((int)ax_tok[ax_pos].line, "'=' is not allowed inside asm64x (it would change how the whole file is assembled)"); return 0; }
            else if (!is86 && ax_asm_denied(ax_pos)) { ax_fail_at((int)ax_tok[ax_pos].line, "this word is not allowed inside asm64x (it would change how the whole file is assembled)"); return 0; }
            ax_adv();
        }
        if (depth > 0) { ax_fail_at(ax_prevline(), "'}' is missing - the asm block is never closed"); return 0; }
        n = ax_new(N_ASMBLOCK, line); ax_node[n].b = is86; ax_end(n); return n;
    }
    if (ax_is(T_IDENT)) {
        int nt = ax_pos + 1 < ax_ntok ? ax_tok[ax_pos + 1].kind : T_EOF;
        if (ax_is_mnemonic(t)) {
            int last = 0;
            ax_adv(); n = ax_new(N_MNEMONIC, line); ax_node[n].tok = t;
            for (;;) {
                int e = ax_parse_expr();
                if (ax_perr) return n;
                if (last) ax_node[last].next = e; else ax_node[n].list = e;
                last = e;
                if (!ax_is(T_COMMA)) break;
                ax_adv();
            }
            ax_end(n); return n;
        }
        if (nt != T_LPAREN && nt != T_LBRACKET && nt != T_DOT && !(nt == T_COLON && ax_pos + 2 < ax_ntok && ax_tok[ax_pos + 2].kind == T_LBRACKET)) {
            ax_adv();
            if (ax_is(T_PLUSPLUS) || ax_is(T_MINUSMINUS)) {
                n = ax_new(N_INCDEC, line); ax_node[n].tok = t; ax_node[n].op = ax_is(T_MINUSMINUS) ? 2 : 1; ax_adv(); return n;
            }
            if (ax_is(T_EQ) || ax_is(T_COLON)) {
                int e;
                ax_adv();
                if (ax_is(T_LBRACE)) { ax_fail_at(line, "a group needs a declaration word: write  pub name = { ... }  (or scr / con)"); return 0; }
                e = ax_parse_expr();
                n = ax_new(N_VARDECL, line); ax_node[n].tok = t; ax_node[n].a = e; ax_end(n); return n;
            }
            ax_fail_at(ax_curline(), "expected '=' , '++' or '--' after the name (or use pub/scr to declare)");
            return 0;
        }
    }
    {   /* คำสั่งที่เป็นนิพจน์ เช่น send(...) , f(x) */
        int e = ax_parse_expr();
        n = ax_new(N_EXPRSTMT, line); ax_node[n].a = e;
        if (!ax_perr && e && ax_node[e].kind == N_INDEX && (ax_is(T_EQ) || ax_is(T_COLON))) { ax_adv(); ax_node[n].b = ax_parse_expr(); }   /* x[i] = v   x:[i] = v */
        ax_end(n); return n;
    }
}

/* แยกทั้งไฟล์: เรียก ax_lex ก่อน แล้วเรียกฟังก์ชันนี้  -> ax_root = รายการคำสั่งระดับบนสุด, ax_perr = 1 ถ้ามี syntax error */
static void ax_parse(void) {
    int last = 0;
    ax_nnode = 1; ax_root = 0; ax_perr = 0; ax_pend_head = ax_pend_tail = 0; ax_pos = 0; ax_uses_os = 0; ax_uses_hw = 0; ax_uses_par = 0; ax_uses_cpu = 0; ax_uses_time = 0; ax_uses_lib = 0; ax_os_only = 0; ax_depth = 0; ax_pk_reset();
    while (!ax_is(T_EOF) && !ax_perr) {
        int s = ax_parse_stmt();
        if (ax_perr || !s) break;
        if (last) ax_node[last].next = s; else ax_root = s;
        last = s; while (ax_node[last].next) last = ax_node[last].next;
    }
    if (ax_is(T_RBRACE) && !ax_perr) ax_fail_at(ax_curline(), "'}' without a matching '{'");
}
#endif
