/* axlex.h - ตัวแยก token ของ Aeloxis ฝั่ง IDE (เขียนด้วย C)
   ใช้เพื่อ "ตรวจ/ช่วยเขียน" เท่านั้น  ตัวแปลจริงคือ core (fasm2) ใน src/lexer
   กติกาตรงกับ src/lexer/lexer_code.inc.asm เสมอ (มีเทสต์เทียบ core) */
#ifndef AX_LEX_H
#define AX_LEX_H
#include "../logic.h"

enum { T_NUMBER, T_STRING, T_CMDLIT, T_RAWSTRING, T_IDENT, T_KEYWORD, T_EQ, T_COLON, T_DOT, T_COMMA, T_SEMI,
       T_LBRACE, T_RBRACE, T_LPAREN, T_RPAREN, T_LBRACKET, T_RBRACKET, T_PLUS, T_MINUS, T_STAR, T_SLASH,
       T_PERCENT, T_PLUSPLUS, T_MINUSMINUS, T_EQEQ, T_NEQ, T_GT, T_LT, T_GE, T_LE, T_EOF, T_MCODE };

#define AX_MAX_TOK 1048576        /* เท่ากับ MAX_TOKENS ของ core */
#define AX_MAX_DIAG 64

typedef struct { u8 kind; u32 line, start, len; } AxTok;
typedef struct { int line; int severity; /* 0 = error, 1 = warning */ char msg[120]; } AxDiag;

static AxTok  ax_tok[AX_MAX_TOK + 2];
static int    ax_ntok;
static AxDiag ax_diag[AX_MAX_DIAG];
static int    ax_ndiag;
static const char *ax_src;
static unsigned    ax_srclen;

/* คีย์เวิร์ดทั้งหมดของ core (ตรงกับ kw_table) - ใช้ในตัวช่วยเขียนด้วย */
static const char *const ax_keywords[] = {
    "scr","pub","con","ghost","nldel","purge","If","if","elif","else","for","while","function","return","break","continue",
    "do","wait","protect","assert","type","Size","In","and","or","not","xor","true","false","nl","raw",
    "asm64x","asm86x","int","byte","word","dword","qword","float","bool","ptr","arr","mcode","str", 0 };

static int ax_is_keyword(const char *s, unsigned n) {
    int i;
    for (i = 0; ax_keywords[i]; i++) {
        const char *k = ax_keywords[i]; unsigned j = 0;
        while (j < n && k[j] && k[j] == s[j]) j++;
        if (j == n && !k[j]) return 1;
    }
    return 0;
}

static void ax_diag_add(int line, int sev, const char *m) {
    int i;
    if (ax_ndiag >= AX_MAX_DIAG) return;
    for (i = 0; i < ax_ndiag; i++) if (ax_diag[i].line == line && ax_diag[i].severity == sev && ael_len(m) == ael_len(ax_diag[i].msg)) {
        unsigned k = 0; while (m[k] && m[k] == ax_diag[i].msg[k]) k++;
        if (!m[k]) return;                                  /* ข้อความซ้ำบรรทัดเดียวกัน ไม่เก็บซ้ำ */
    }
    ax_diag[ax_ndiag].line = line; ax_diag[ax_ndiag].severity = sev;
    ax_diag[ax_ndiag].msg[0] = 0; ael_cat(ax_diag[ax_ndiag].msg, sizeof ax_diag[0].msg, m);
    ax_ndiag++;
}

static int ax_isalpha(char c) { return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'; }

/* ตรวจว่าตัวเลข/บิตที่เขียนในโค้ดพอดี 64 บิตไหม (ไม่พอดี -> assembler จะปฏิเสธ ; IDE บอกให้เข้าใจง่ายก่อน) */
static int ax_fits64_dec(const char *s, unsigned n) {
    static const char mx[] = "18446744073709551615"; unsigned i = 0, k;
    while (i + 1 < n && s[i] == '0') i++;
    n -= i; s += i;
    if (n < 20) return 1;
    if (n > 20) return 0;
    for (k = 0; k < 20; k++) { if (s[k] < mx[k]) return 1; if (s[k] > mx[k]) return 0; }
    return 1;
}
static int ax_fits64_hex(const char *s, unsigned n) {
    unsigned i = 0;
    while (i < n && s[i] == '0') i++;
    return n - i <= 16;
}
static int ax_isdigit(char c) { return c >= '0' && c <= '9'; }

static void ax_add(int kind, unsigned line, unsigned start, unsigned len) {
    if (ax_ntok >= AX_MAX_TOK) return;
    ax_tok[ax_ntok].kind = (u8)kind; ax_tok[ax_ntok].line = line; ax_tok[ax_ntok].start = start; ax_tok[ax_ntok].len = len;
    ax_ntok++;
}

/* แยก token ทั้งไฟล์; ใส่ T_EOF ท้ายเสมอ  (diagnostics ใส่ใน ax_diag) */
static void ax_lex(const char *s, unsigned n) {
    unsigned i = 0, line = 1;
    ax_src = s; ax_srclen = n; ax_ntok = 0; ax_ndiag = 0;
    while (i < n) {
        char c = s[i], d = (i + 1 < n) ? s[i + 1] : 0;
        if (c == 0) break;                                   /* core หยุดที่ NUL */
        if (c == '\n') { line++; i++; continue; }
        if (c == ' ' || c == '\t' || c == '\r') { i++; continue; }
        if (c == '#') {
            if (d == '[') {
                unsigned st = line; i += 2;
                while (i < n && s[i] != ']') { if (s[i] == '\n') line++; i++; }
                if (i >= n) ax_diag_add((int)st, 0, "unterminated block comment #[ ... ]"); else i++;
            } else while (i < n && s[i] != '\n') i++;
            continue;
        }
        if (c == '|') {
            unsigned st = line, b = i + 1, q = i + 1; int hex = 0; i++;
            while (q < n && (s[q] == ' ' || s[q] == '\t')) q++;
            if (q + 1 < n && s[q] == '0' && (s[q+1] == 'x' || s[q+1] == 'X')) hex = 1;   /* |0x48 FF C0| = ฐาน 16 */
            while (i < n && s[i] != '|') {
                char ch = s[i];
                if (ch == '\n') line++;
                else if (hex ? !((ch >= '0' && ch <= '9') || ((ch | 32) >= 'a' && (ch | 32) <= 'f') || ch == 'x' || ch == 'X' || ch == ' ' || ch == '\t' || ch == '\r')
                             : (ch != '0' && ch != '1' && ch != ' ' && ch != '\t' && ch != '\r'))
                    ax_diag_add((int)line, 1, hex ? "|0x...| normally contains only hex digits and spaces" : "|...| normally contains only 0, 1 and spaces (use |0x..| for hex)");
                i++;
            }
            if (i >= n) ax_diag_add((int)st, 0, "unterminated |...| literal");
            {   /* |...| ต้องไม่เกิน 64 บิต (ตัดศูนย์นำหน้า) */
                unsigned z = b, e = i, bits = 0, started = 0;
                if (hex) { while (z < e && s[z] != 'x' && s[z] != 'X') z++; z++; }
                for (; z < e; z++) {
                    char ch = s[z];
                    if (hex) { if ((ch >= '0' && ch <= '9') || ((ch | 32) >= 'a' && (ch | 32) <= 'f')) { if (ch != '0') started = 1; if (started) bits += 4; } }
                    else if (ch == '0' || ch == '1') { if (ch == '1') started = 1; if (started) bits++; }
                }
                if (bits > 64 && !(0)) ax_diag_add((int)st, 0, "|...| value does not fit in 64 bits");
            }
            ax_add(T_MCODE, st, b, i - b);
            if (i < n) i++;
            continue;
        }
        if (c == '[' && d == '{') {
            unsigned st = line, b = i + 2; i += 2;
            while (i + 1 < n && !(s[i] == '}' && s[i + 1] == ']')) { if (s[i] == '\n') line++; i++; }
            if (i + 1 >= n) { ax_diag_add((int)st, 0, "unterminated raw string [{ ... }]"); ax_add(T_RAWSTRING, st, b, n - b); i = n; }
            else { ax_add(T_RAWSTRING, st, b, i - b); i += 2; }
            continue;
        }
        if (c == '"') {
            unsigned st = i + 1, ln = line; i++;
            while (i < n && s[i] != '"') {
                if (s[i] == '\n') { ax_diag_add((int)ln, 0, "unterminated string \"...\""); break; }
                if (s[i] == '\\' && i + 1 < n) i++;
                i++;
            }
            if (i >= n) ax_diag_add((int)ln, 0, "unterminated string \"...\"");
            ax_add(T_STRING, ln, st, (i < n ? i : n) - st);
            if (i < n && s[i] == '"') i++;
            continue;
        }
        if (c == '\'') {
            unsigned st = i + 1, ln = line; i++;
            while (i < n && s[i] != '\'') {
                if (s[i] == '\n') { ax_diag_add((int)ln, 0, "unterminated '...' literal"); break; }
                i++;
            }
            if (i >= n) ax_diag_add((int)ln, 0, "unterminated '...' literal");
            ax_add(T_CMDLIT, ln, st, (i < n ? i : n) - st);
            if (i < n && s[i] == '\'') i++;
            continue;
        }
        if (ax_isdigit(c)) {
            unsigned st = i; int dot = 0;
            if (c == '0' && i + 1 < n && (s[i+1] == 'x' || s[i+1] == 'X')) {      /* เลขฐาน 16 */
                i += 2;
                while (i < n && ((s[i] >= '0' && s[i] <= '9') || ((s[i] | 32) >= 'a' && (s[i] | 32) <= 'f'))) i++;
                if (!ax_fits64_hex(s + st + 2, i - st - 2)) ax_diag_add((int)line, 0, "number does not fit in 64 bits");
                ax_add(T_NUMBER, line, st, i - st);
                continue;
            }
            for (;;) {
                if (i < n && s[i] == '.') { if (dot) break; dot = 1; i++; continue; }
                if (i < n && ax_isdigit(s[i])) { i++; continue; }
                if (i < n && (s[i] == 'e' || s[i] == 'E')) {      /* 1.5e-3 , 2e10 : เลขยกกำลังสิบ (ต้องมีตัวเลขตามหลัง) */
                    unsigned q = i + 1;
                    if (q < n && (s[q] == '+' || s[q] == '-')) q++;
                    if (q < n && ax_isdigit(s[q])) { i = q; while (i < n && ax_isdigit(s[i])) i++; dot = 1; }
                }
                break;
            }
            if (!dot && !ax_fits64_dec(s + st, i - st)) ax_diag_add((int)line, 0, "number does not fit in 64 bits");
            ax_add(T_NUMBER, line, st, i - st);
            continue;
        }
        if (ax_isalpha(c)) {
            unsigned st = i;
            for (;;) {
                while (i < n && (ax_isalpha(s[i]) || ax_isdigit(s[i]))) i++;
                /* กลุ่มตัวแปร group.field = ชื่อเดียว (ติดกัน ไม่มีช่องว่าง) ; ยกเว้น in.os / in.py ... (ตรงกับ core) */
                if (i + 1 < n && s[i] == '.' && ax_isalpha(s[i + 1]) && !(i - st == 2 && s[st] == 'i' && s[st + 1] == 'n')) { i++; continue; }
                if (i + 1 < n && s[i] == '|' && ax_isalpha(s[i + 1])) {      /* you|method (แบบ Lua  you:method) : ชื่อเดียว ; |0101| / |0x..| ไม่โดน */
                    unsigned q; int bar = 0;
                    for (q = st; q < i; q++) if (s[q] == '|') bar = 1;
                    if (!bar) { i++; continue; }
                }
                break;
            }
            ax_add(ax_is_keyword(s + st, i - st) ? T_KEYWORD : T_IDENT, line, st, i - st);
            continue;
        }
        {   /* ตัวดำเนินการ/เครื่องหมาย */
            int k = -1, len = 1;
            if (c == '=' && d == '=') { k = T_EQEQ; len = 2; }
            else if (c == '!' && d == '=') { k = T_NEQ; len = 2; }
            else if (c == '>' && d == '=') { k = T_GE; len = 2; }
            else if (c == '<' && d == '=') { k = T_LE; len = 2; }
            else if (c == '+' && d == '+') { k = T_PLUSPLUS; len = 2; }
            else if (c == '-' && d == '-') { k = T_MINUSMINUS; len = 2; }
            else switch (c) {
                case '=': k = T_EQ; break;      case ':': k = T_COLON; break;   case '.': k = T_DOT; break;
                case ',': k = T_COMMA; break;   case ';': k = T_SEMI; break;    case '{': k = T_LBRACE; break;
                case '}': k = T_RBRACE; break;  case '(': k = T_LPAREN; break;  case ')': k = T_RPAREN; break;
                case '[': k = T_LBRACKET; break; case ']': k = T_RBRACKET; break; case '+': k = T_PLUS; break;
                case '-': k = T_MINUS; break;   case '*': k = T_STAR; break;    case '/': k = T_SLASH; break;
                case '%': k = T_PERCENT; break; case '>': k = T_GT; break;      case '<': k = T_LT; break;
            }
            if (k < 0 && (c == '$' || c == '@')) { i++; continue; }   /* $name และ @@ ใช้ในบล็อก asm64x */
            if (k < 0) { ax_diag_add((int)line, 1, "unexpected character ignored"); i++; continue; }
            ax_add(k, line, i, (unsigned)len); i += (unsigned)len;
        }
    }
    ax_tok[ax_ntok].kind = T_EOF; ax_tok[ax_ntok].line = line; ax_tok[ax_ntok].start = n; ax_tok[ax_ntok].len = 0;
    ax_ntok++;
    if (ax_ntok > AX_MAX_TOK) ax_diag_add((int)line, 0, "program too large (more than 1048574 tokens)");
}

static int ax_tok_is_kw(int t, const char *k) {
    unsigned n = ael_len(k), j = 0;
    if (ax_tok[t].kind != T_KEYWORD || ax_tok[t].len != n) return 0;
    while (j < n && ax_src[ax_tok[t].start + j] == k[j]) j++;
    return j == n;
}
static int ax_tok_eq(int a, int b) {           /* ข้อความ token สองตัวเท่ากัน */
    unsigned j;
    if (ax_tok[a].len != ax_tok[b].len) return 0;
    for (j = 0; j < ax_tok[a].len; j++) if (ax_src[ax_tok[a].start + j] != ax_src[ax_tok[b].start + j]) return 0;
    return 1;
}
#endif
