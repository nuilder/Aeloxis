/* axsema.h - ตัวหาตัวแปร/ตรวจกติกาตัวแปร ฝั่ง IDE (เขียนด้วย C)
   ทำตามกติกาของ core (src/codegen) ทุกข้อ: pub / scr (หายเมื่อจบบล็อก) / con (แก้ไม่ได้) / nldel / purge
   ใช้ 2 อย่าง: 1) แจ้ง error ก่อนส่งให้ core   2) บอกว่า ณ บรรทัดที่ caret อยู่มีตัวแปรอะไรใช้ได้บ้าง */
#ifndef AX_SEMA_H
#define AX_SEMA_H
#include "axparse.h"
#include "axload.h"

#define AX_MAX_SYM 65536
enum { ST_ALIVE = 0, ST_NLDEL = 1, ST_PURGED = 2 };
typedef struct { int tok; int flags; int scope; int dup; int state; int bits; int seen; int grp; } AxSym;   /* bits: 1=มองเห็น 2=ประกาศแล้ว */
typedef struct { int tok; int flags; int state; } AxVar;

static AxSym ax_sym[AX_MAX_SYM];
static int   ax_nsym, ax_scope, ax_cur_line, ax_quiet;
static int   ax_funcs[1024], ax_nfuncs;
static AxVar ax_vars[256];
static int   ax_nvars, ax_snap_line;

static void an_err(const char *tail, int tok) {
    char m[160]; unsigned k, l = ax_tok[tok].len;
    if (ax_quiet) return;
    m[0] = 0; ael_cat(m, sizeof m, "'");
    for (k = 0; k < l && k < 40; k++) { char c[2]; c[0] = ax_src[ax_tok[tok].start + k]; c[1] = 0; ael_cat(m, sizeof m, c); }
    ael_cat(m, sizeof m, "' "); ael_cat(m, sizeof m, tail);
    ax_diag_add(ax_cur_line, 0, m);
}

static int an_self_tok = -1;                      /* ชื่อของ function กลุ่ม|วิธี ที่กำลังตรวจอยู่ (self.x = กลุ่ม.x) */
static int an_group_member(int tok);
static int an_find_global(int tok) {
    int i;
    for (i = 0; i < ax_nsym; i++) if (!(ax_sym[i].flags & VF_SCR) && ax_tok_eq(ax_sym[i].tok, tok)) return i;
    return an_group_member(tok);
}
static int an_is_name(int tok, const char *nm);
static int an_lookup(int tok) {                 /* ตัวในสุดที่มองเห็นอยู่ */
    int i;
    for (i = ax_nsym - 1; i >= 0; i--) if ((ax_sym[i].bits & 1) && ax_tok_eq(ax_sym[i].tok, tok)) return i;
    return an_group_member(tok);
}
/* group.field : ชื่อเดียวติดกัน ; ใช้ได้เมื่อ group ถูกประกาศ  pub group = {field, ...}  และมี field นั้นอยู่ในรายการ */
static int an_group_member(int tok) {
    unsigned l = ax_tok[tok].len, p = 0, k; const char *t = ax_src + ax_tok[tok].start; int i, m;
    while (p < l && t[p] != '.') p++;
    if (p == 0 || p + 1 >= l) return -1;
    const char *gt = t; unsigned gp = p;
    if (p == 4 && t[0] == 's' && t[1] == 'e' && t[2] == 'l' && t[3] == 'f') {     /* self.x -> กลุ่มของวิธีที่กำลังเขียน */
        unsigned q = 0;
        if (an_self_tok < 0) return -1;
        gt = ax_src + ax_tok[an_self_tok].start;
        while (q < ax_tok[an_self_tok].len && gt[q] != '|') q++;                         /* only g|f has self (g.f is a plain function) */
        if (q == 0 || q >= ax_tok[an_self_tok].len) {               /* plain function with self.x : a file meant for load(...) -> self.x = the file's own top-level x */
            unsigned ml = l - p - 1;
            for (i = ax_nsym - 1; i >= 0; i--) {
                if (!(ax_sym[i].bits & 1) || ax_tok[ax_sym[i].tok].len != ml) continue;
                for (k = 0; k < ml && ax_src[ax_tok[ax_sym[i].tok].start + k] == t[p + 1 + k]; k++) { }
                if (k == ml) return i;
            }
            return -1;
        }
        gp = q;
    }
    for (i = ax_nsym - 1; i >= 0; i--) {
        int g = ax_sym[i].tok;
        if (!(ax_sym[i].flags & VF_GROUP) || !(ax_sym[i].bits & 1) || ax_tok[g].len != gp) continue;
        for (k = 0; k < gp && ax_src[ax_tok[g].start + k] == gt[k]; k++) { }
        if (k != gp) continue;
        for (m = ax_node[ax_sym[i].grp].body; m; m = ax_node[m].next) {
            int mt = ax_node[m].tok;
            if (ax_tok[mt].len != l - p - 1) continue;
            for (k = 0; k < l - p - 1 && ax_src[ax_tok[mt].start + k] == t[p + 1 + k]; k++) { }
            if (k == l - p - 1) return i;
        }
    }
    if (gt != t) {                                    /* self.x  where  pub g.x  was declared on its own (e.g. after  pub g = {}) */
        unsigned ml = l - p - 1;
        for (i = ax_nsym - 1; i >= 0; i--) {
            int st = ax_sym[i].tok;
            if (!(ax_sym[i].bits & 1) || ax_tok[st].len != gp + 1 + ml) continue;
            for (k = 0; k < gp && ax_src[ax_tok[st].start + k] == gt[k]; k++) { }
            if (k != gp || ax_src[ax_tok[st].start + gp] != '.') continue;
            for (k = 0; k < ml && ax_src[ax_tok[st].start + gp + 1 + k] == t[p + 1 + k]; k++) { }
            if (k == ml) return i;
        }
    }
    return -1;
}
static void an_declare_ex(int tok, int flags, int declbit) {   /* ช่วง collect: global เท่านั้น */
    if (an_find_global(tok) >= 0 || ax_nsym >= AX_MAX_SYM) return;
    ax_sym[ax_nsym].tok = tok; ax_sym[ax_nsym].flags = flags; ax_sym[ax_nsym].scope = 0; ax_sym[ax_nsym].dup = 0;
    ax_sym[ax_nsym].state = ST_ALIVE; ax_sym[ax_nsym].bits = 1 | declbit; ax_sym[ax_nsym].seen = 0; ax_sym[ax_nsym].grp = 0; ax_nsym++;
}

/* mode 0 = อ่าน, 1 = เขียน, 2 = ภายใน (ไม่ตรวจ) */
static int an_ref(int tok, int mode) {
    int i = (mode == 2) ? an_find_global(tok) : an_lookup(tok);
    if (i < 0) { an_err(an_is_name(tok, "main") ? "is not complete: write  pub name = main:pre:file('axis')  (main = this file's folder, pre = one folder back; needs in:file)" : an_is_name(tok, "load") ? "is not complete: write  pub name = load(\"folder/file.axis\")  (needs in:file at the top)" : "is not declared (use pub/scr first)", tok); return -1; }
    if (mode == 2) return i;
    if (ax_sym[i].state == ST_PURGED) { an_err("was deleted by purge - declare it again with pub/scr", tok); return i; }
    if (mode == 1) {
        if (ax_sym[i].flags & VF_CONST) { an_err("is a constant and cannot be changed", tok); return i; }
        ax_sym[i].state = ST_ALIVE;
    }
    return i;
}

static int an_scr_add(int tok, int cflag) {
    int i, same = 0;
    for (i = 0; i < ax_nsym; i++) {
        if (!ax_tok_eq(ax_sym[i].tok, tok)) continue;
        same++;
        if ((ax_sym[i].bits & 1) && (ax_sym[i].flags & VF_SCR) && ax_sym[i].scope == ax_scope) {
            if (ax_sym[i].state == ST_ALIVE) { an_err("is already declared", tok); return i; }
            ax_sym[i].state = ST_ALIVE; ax_sym[i].flags = cflag | VF_SCR; ax_sym[i].seen = 1; return i;
        }
    }
    if (ax_nsym >= AX_MAX_SYM) { if (!ax_quiet) ax_diag_add(ax_cur_line, 0, "too many variables (limit is 65536)"); return -1; }
    ax_sym[ax_nsym].tok = tok; ax_sym[ax_nsym].flags = cflag | VF_SCR; ax_sym[ax_nsym].scope = ax_scope; ax_sym[ax_nsym].dup = same;
    ax_sym[ax_nsym].state = ST_ALIVE; ax_sym[ax_nsym].bits = 3; ax_sym[ax_nsym].seen = 1; ax_sym[ax_nsym].grp = 0;
    return ax_nsym++;
}

static void an_collect(int s) {
    for (; s; s = ax_node[s].next) {
        AxNode *n = &ax_node[s];
        switch (n->kind) {
        case N_VARDECL:
            if (n->flags && !(n->flags & VF_SCR)) {
                int x;
                an_declare_ex(n->tok, n->flags & VF_CONST, 0);
                if (n->b == 1) { int g = an_find_global(n->tok); if (g >= 0) { ax_sym[g].flags |= VF_GROUP; ax_sym[g].grp = s; } }
                for (x = n->list; x; x = ax_node[x].next) an_declare_ex(ax_node[x].tok, n->flags & VF_CONST, 0);
            }
            break;
        case N_FOR: an_declare_ex(n->tok, 0, 2); an_collect(n->body); break;
        case N_IF: { int e; an_collect(n->body); for (e = n->list; e; e = ax_node[e].next) an_collect(ax_node[e].body); an_collect(n->body2); break; }
        case N_WHILE: case N_PAR: an_collect(n->body); break;
        case N_FUNCDECL: { int p; for (p = n->list; p; p = ax_node[p].next) an_declare_ex(ax_node[p].tok, 0, 2); an_collect(n->body); break; }
        case N_EXPRSTMT: {
            int c = n->a;
            if (c && ax_node[c].kind == N_CALL && ax_tok_is_kw(ax_node[c].tok, "send") == 0) {
                /* "send" เป็น IDENT ไม่ใช่ keyword: เทียบชื่อตรง ๆ */
            }
            if (c && ax_node[c].kind == N_CALL) {
                static const char sn[] = "send"; unsigned j = 0; int t = ax_node[c].tok;
                if (ax_tok[t].len == 4) { while (j < 4 && ax_src[ax_tok[t].start + j] == sn[j]) j++; }
                if (j == 4 && ax_node[c].list && ax_node[ax_node[c].list].kind == N_IDENT) an_declare_ex(ax_node[ax_node[c].list].tok, 0, 2);
            }
            break; }
        }
    }
}

static int an_is_send(int tok) {
    static const char sn[] = "send"; unsigned j = 0;
    if (ax_tok[tok].len != 4) return 0;
    while (j < 4 && ax_src[ax_tok[tok].start + j] == sn[j]) j++;
    return j == 4;
}
static int an_find_func(int tok) {
    int i;
    for (i = 0; i < ax_nfuncs; i++) if (ax_tok_eq(ax_node[ax_funcs[i]].tok, tok)) return ax_funcs[i];
    return 0;
}

static void an_value(int e);
static void an_stmts(int first, u32 bl, u32 be);


static int an_is_name(int tok, const char *nm) {
    unsigned j = 0, l = ax_tok[tok].len;
    while (nm[j]) j++;
    if (l != j) return 0;
    for (j = 0; j < l; j++) if (ax_src[ax_tok[tok].start + j] != nm[j]) return 0;
    return 1;
}

/* sendregisters('name:lo-hi,...', ค่า...) : กติกาเดียวกับ core (cg_sendreg) */
static void an_sendreg(int c) {
    int a = ax_node[c].list, v, nf = 0, i, sumw = 0, nvals = 0, mode1 = 0;
    unsigned p, e;
    int lo[32], hi[32];
    if (!a || (ax_node[a].kind != N_STR && ax_node[a].kind != N_CMDLIT)) { an_err("sendregisters: first argument must be a format like 'op:12-15,r1:8-11,r2:0-7'", ax_node[c].tok); return; }
    p = ax_tok[ax_node[a].tok].start; e = p + ax_tok[ax_node[a].tok].len;
    /* ข้อความใน node ถูกเก็บเป็น token เดียวกัน: ใช้ช่วงของ literal (ไม่รวมเครื่องหมายคำพูด) */
    if (e > p + 1 && (ax_src[p] == '\'' || ax_src[p] == '"')) { p++; e--; }
    while (p < e) {
        int x, y, d;
        if (ax_src[p] != ':') { p++; continue; }
        p++;
        while (p < e && ax_src[p] == ' ') p++;
        if (p >= e) goto badfmt;
        x = 0; d = 0; while (p < e && ax_src[p] >= '0' && ax_src[p] <= '9') { x = x * 10 + (ax_src[p] - '0'); p++; d++; }
        if (!d) goto badfmt;
        y = x;
        if (p < e && ax_src[p] == '-') {
            p++; y = 0; d = 0;
            while (p < e && ax_src[p] >= '0' && ax_src[p] <= '9') { y = y * 10 + (ax_src[p] - '0'); p++; d++; }
            if (!d) goto badfmt;
        }
        if (y < x || y > 63 || nf >= 32) goto badfmt;
        lo[nf] = x; hi[nf] = y; nf++;
    }
    if (!nf) goto badfmt;
    v = ax_node[a].next;
    if (!v) { an_err("sendregisters: the number of values does not match the number of fields", ax_node[c].tok); return; }
    if (ax_node[v].kind == N_MCODE && !ax_node[v].next) mode1 = 1;
    if (mode1) {
        unsigned q, qe = ax_tok[ax_node[v].tok].start + ax_tok[ax_node[v].tok].len; int nb = 0;
        q = ax_tok[ax_node[v].tok].start;
        { unsigned z = q; while (z < qe && (ax_src[z] == ' ' || ax_src[z] == '\t' || ax_src[z] == '|')) z++;
          if (z + 1 < qe && ax_src[z] == '0' && (ax_src[z+1] | 32) == 'x') {            /* ฐาน 16: 4 บิตต่อตัว */
              for (q = z + 2; q < qe; q++) { char h = ax_src[q]; if ((h >= '0' && h <= '9') || ((h | 32) >= 'a' && (h | 32) <= 'f')) nb += 4; }
              q = qe;
          } }
        for (; q < qe; q++) if (ax_src[q] == '0' || ax_src[q] == '1') nb++;
        for (i = 0; i < nf; i++) sumw += hi[i] - lo[i] + 1;
        if (nb > 64 || nb != sumw) an_err("sendregisters: the number of bits in |...| does not match the total width of the fields", ax_node[c].tok);
        return;
    }
    for (; v; v = ax_node[v].next) {
        if (ax_node[v].kind != N_NUM && ax_node[v].kind != N_MCODE) { an_err("sendregisters: values must be numbers or |bits| constants", ax_node[c].tok); return; }
        nvals++;
    }
    if (nvals != nf) an_err("sendregisters: the number of values does not match the number of fields", ax_node[c].tok);
    return;
badfmt:
    an_err("sendregisters: first argument must be a format like 'op:12-15,r1:8-11,r2:0-7'", ax_node[c].tok);
}

/* คำสั่งสำเร็จรูป (ต้องตรงกับ bi_table ใน core): ชื่อ + จำนวนอาร์กิวเมนต์ */
typedef struct { const char *name; int nargs; int needs; } AxBuiltin;   /* needs: 0 = -, 1 = in:cpu, 2 = in:time */
static const AxBuiltin ax_builtins[] = {
    {"abs",1,0},{"sign",1,0},{"min",2,0},{"max",2,0},{"clamp",3,0},{"band",2,0},{"bor",2,0},{"bxor",2,0},{"bnot",1,0},
    {"shl",2,0},{"shr",2,0},{"sar",2,0},{"rol",2,0},{"ror",2,0},{"odd",1,0},{"even",1,0},{"swap",2,0},
    {"safe_add",2,0},{"safe_sub",2,0},{"safe_mul",2,0},{"ensure",1,0},{"check",2,0},{"inrange",3,0},{"pow2",1,0},{"wipe",1,0},{"exit",1,0},{"random",0,0},{"alloc",1,0},{"mark",0,0},{"release",1,0},{"peek",2,0},{"poke",3,0},{"peekq",2,0},{"pokeq",3,0},{"memleft",0,0},{"strlen",1,0},{"streq",2,0},{"strat",2,0},{"stoi",1,0},{"prints",1,3},{"strcat",2,0},{"substr",3,0},{"itos",1,0},{"strdup",1,0},{"cycles",0,1},{"pause",0,1},{"cpuid",2,1},{"popcount",1,1},{"clz",1,1},{"ctz",1,1},{"bswap64",1,1},{"bitget",2,1},{"bitset",2,1},{"bitclr",2,1},{"bitflip",2,1},{"mulhi",2,1},{"ult",2,1},{"crc32",2,1},{"rdtscp",0,1},{"cpuidx",3,1},{"cpuhas",3,1},{"seed",0,1},{"spin",1,1},{"mfence",0,1},{"lfence",0,1},{"sfence",0,1},{"prefetch",1,1},{"flush",1,1},{"rflags",0,1},{"sp",0,1},{"ip",0,1},{"int3",0,1},{"ud2",0,1},{"cli",0,1},{"sti",0,1},{"hlt",0,1},{"inb",1,1},{"inw",1,1},{"ind",1,1},{"outb",2,1},{"outw",2,1},{"outd",2,1},{"rdmsr",1,1},{"wrmsr",2,1},{"cr0",0,1},{"cr2",0,1},{"cr3",0,1},{"cr4",0,1},{"setcr0",1,1},{"setcr3",1,1},{"setcr4",1,1},{"lgdt",1,1},{"lidt",1,1},{"invlpg",1,1},{"wbinvd",0,1},{"cpubrand",0,1},{"cpuvendor",0,1},{"now_ms",0,2},{"sleep",1,2},{"bswap32",1,1},{"rotl32",2,1},{"rotr32",2,1},{"parity",1,1},{"sext8",1,1},{"sext16",1,1},{"sext32",1,1},{"zext8",1,1},{"zext16",1,1},{"zext32",1,1},{"pext",2,1},{"pdep",2,1},{"xgetbv",1,1},{"rdpmc",1,1},{"rdfsbase",0,1},{"rdgsbase",0,1},{"wrfsbase",1,1},{"wrgsbase",1,1},{"cr8",0,1},{"setcr8",1,1},{"swapgs",0,1},{"sgdt",1,1},{"sidt",1,1},{"lldt",1,1},{"ltr",1,1},{"xchg",2,1},{"xadd",2,1},{"cas",3,1},{"atomic_add",2,1},{"movnti",2,1},{"monitor",1,1},{"mwait",0,1},{"core_id",0,4},{"core_count",0,4},{"list_new",1,0},{"list_len",1,0},{"list_get",2,0},{"list_set",3,0},{"list_put",3,0},{"list_has",2,0},{"list_cap",1,0},{"list_push",2,0},{"list_pop",1,0},{"list_clear",1,0},{0,0,0} };
static int ax_builtin_find(int t) {
    int i;
    for (i = 0; ax_builtins[i].name; i++) { if (an_is_name(t, ax_builtins[i].name)) return i; }
    return -1;
}

/* ---- เดาคำสั่งที่พิมพ์ผิด (ระยะแก้ไข <= 2) ---- */
static int ax_edit_dist(const char *a, unsigned la, const char *b, unsigned lb) {
    int d[2][48]; unsigned i, j; int cur = 0;
    if (la > 40 || lb > 40) return 99;
    for (j = 0; j <= lb; j++) d[0][j] = (int)j;
    for (i = 1; i <= la; i++) {
        cur = (int)(i & 1); d[cur][0] = (int)i;
        for (j = 1; j <= lb; j++) {
            int c = (ael_lower(a[i-1]) == ael_lower(b[j-1])) ? 0 : 1, x = d[cur^1][j] + 1, y = d[cur][j-1] + 1, z = d[cur^1][j-1] + c;
            if (y < x) x = y; if (z < x) x = z; d[cur][j] = x;
        }
    }
    return d[cur][lb];
}
static const char *ax_suggest(int tok) {
    static const char *const extra[] = { "print", "send", "sendregisters", 0 };
    static char fn[48]; const char *best = 0; int i; unsigned l = ax_tok[tok].len; int bd = l <= 4 ? 2 : 3;
    const char *w = ax_src + ax_tok[tok].start;
    for (i = 0; ax_builtins[i].name; i++) { int d = ax_edit_dist(w, l, ax_builtins[i].name, ael_len(ax_builtins[i].name)); if (d < bd) { bd = d; best = ax_builtins[i].name; } }
    for (i = 0; extra[i]; i++) { int d = ax_edit_dist(w, l, extra[i], ael_len(extra[i])); if (d < bd) { bd = d; best = extra[i]; } }
    for (i = 0; i < ax_nfuncs; i++) {
        int t = ax_node[ax_funcs[i]].tok; unsigned fl = ax_tok[t].len; int d;
        if (fl >= sizeof fn) continue;
        d = ax_edit_dist(w, l, ax_src + ax_tok[t].start, fl);
        if (d < bd) { unsigned k; for (k = 0; k < fl; k++) fn[k] = ax_src[ax_tok[t].start + k]; fn[fl] = 0; bd = d; best = fn; }
    }
    return best;
}
static void put_num_ax(char *m, int v) { char t[12]; int n = 0; if (v == 0) t[n++] = '0'; while (v > 0 && n < 11) { t[n++] = (char)('0' + v % 10); v /= 10; } { char o[12]; int j; for (j = 0; j < n; j++) o[j] = t[n-1-j]; o[n] = 0; ael_cat(m, 300, o); } }
static unsigned strlen_ax(const char *s) { unsigned n = 0; while (s[n]) n++; return n; }
/* 'ชื่อ' ในคำสั่งที่มี opt : ต้องเป็นหนึ่งในค่าของคำสั่ง (หรือชื่อ enum ที่ผู้ใช้ประกาศ -> core ใช้ enum ก่อน option) */
static void an_opt_check(int c, int x, int pc) {
    const char *w = ax_src + ax_tok[ax_node[x].tok].start; unsigned wl = ax_tok[ax_node[x].tok].len, k; int i, ai = 0, r, y;
    static char m[300];
    unsigned cl = strlen_ax(ax_pkc[pc].name);
    if (ax_opt_valid(ax_pkc[pc].name, cl, w, wl)) return;
    for (y = ax_node[c].list; y && y != x; y = ax_node[y].next) ai++;
    r = ax_opt_nth_range(ax_pkc[pc].name, cl, ai);
    if (r >= 0) {                                                                 /* 'x:120' : prefix + เลขในช่วง */
        unsigned pl = strlen_ax(ax_opt[r].word); long v = 0; int okd = wl > pl;
        for (k = 0; k < pl && k < wl && w[k] == ax_opt[r].word[k]; k++) { }
        if (k == pl) {
            for (k = pl; k < wl; k++) { if (w[k] < '0' || w[k] > '9') { okd = 0; break; } v = v * 10 + (w[k] - '0'); if (v > 1000000) { okd = 0; break; } }
            if (okd && v >= ax_opt[r].rmin && v <= ax_opt[r].rmax) return;
            m[0] = 0; ael_cat(m, sizeof m, "needs a whole number "); put_num_ax(m, ax_opt[r].rmin); ael_cat(m, sizeof m, ".."); put_num_ax(m, ax_opt[r].rmax);
            ael_cat(m, sizeof m, " after "); ael_cat(m, sizeof m, ax_opt[r].word);
            an_err(m, ax_node[x].tok); return;
        }
        m[0] = 0; ael_cat(m, sizeof m, "argument "); put_num_ax(m, ai + 1); ael_cat(m, sizeof m, " of "); ael_cat(m, sizeof m, ax_pkc[pc].name);
        ael_cat(m, sizeof m, " is written "); ael_cat(m, sizeof m, ax_opt[r].word); ael_cat(m, sizeof m, "NUMBER");
        an_err(m, ax_node[x].tok); return;
    }
    for (k = 0; k < wl; k++) if (w[k] == '.' || w[k] == ':') return;
    for (i = 0; i < ax_ntok; i++) {
        if (ax_tok[i].kind != T_IDENT || ax_tok[i].len != wl) continue;
        for (k = 0; k < wl && ax_src[ax_tok[i].start + k] == w[k]; k++) { }
        if (k == wl) return;
    }
    m[0] = 0; ael_cat(m, sizeof m, "is not a value of "); ael_cat(m, sizeof m, ax_pkc[pc].name); ael_cat(m, sizeof m, ", try:");
    for (i = 0; i < ax_nopt; i++) {
        unsigned q; int same = 1;
        if (!ax_pk_active[ax_opt[i].pk] || ax_opt[i].range) continue;
        for (q = 0; ax_pkc[pc].name[q] || ax_opt[i].cmd[q]; q++) if (ax_pkc[pc].name[q] != ax_opt[i].cmd[q]) { same = 0; break; }
        if (!same) continue;
        ael_cat(m, sizeof m, " "); ael_cat(m, sizeof m, ax_opt[i].word);
    }
    an_err(m, ax_node[x].tok);
}
static void an_call(int c) {
    int f, a, p, first;
    if (an_is_name(ax_node[c].tok, "sendregisters")) { an_sendreg(c); return; }
    if (an_is_name(ax_node[c].tok, "print")) {
        int d;
        if (!ax_uses_os) an_err("print needs the line  in:os  at the top (programs without it never touch an OS)", ax_node[c].tok);
        for (d = ax_node[c].list; d; d = ax_node[d].next) an_value(d);
        return;
    }
    if (an_is_send(ax_node[c].tok)) {
        first = ax_node[c].list;
        if (!first) return;
        if (ax_node[first].kind == N_INDEX) {                            /* send(name:[i], v) = list_put */
            int d; an_value(first); for (d = ax_node[first].next; d; d = ax_node[d].next) an_value(d);
            return;
        }
        if (ax_node[first].kind != N_IDENT) {                            /* ปลายทางว่าง = ส่งออก stream (ไม่มีตัวแปร): รับเฉพาะเลข/ข้อความธรรมดา */
            int d;
            for (d = ax_node[first].next; d; d = ax_node[d].next)
                if (ax_node[d].kind != N_NUM && ax_node[d].kind != N_STR) {
                    an_err("send(, ...) only takes plain numbers and \"text\" (it puts bytes in the file); to show a value while the program runs use print(...) with in:os", ax_node[d].tok);
                    break;
                }
            return;
        }
        { int d, cnt = 0;
          for (d = ax_node[first].next; d; d = ax_node[d].next) {
              an_value(d);
              if (cnt == 8) an_err("can hold at most 8 values (64 bytes) - send fewer values or use several variables", ax_node[first].tok);
              cnt++;
              an_ref(ax_node[first].tok, 1);
          } }
        { int sid = an_find_global(ax_node[first].tok); (void)sid; }
        return;
    }
    f = an_find_func(ax_node[c].tok);
    if (!f) {                                                           /* ไม่ใช่ฟังก์ชันของผู้ใช้ -> คำสั่งสำเร็จรูป? (ผู้ใช้ประกาศชื่อเดียวกันเองได้ ของผู้ใช้มาก่อน) */
        int bi = ax_builtin_find(ax_node[c].tok), pc = ax_pkcmd_find(ax_src + ax_tok[ax_node[c].tok].start, ax_tok[ax_node[c].tok].len);
        if (bi < 0 && pc >= 0) {                                         /* คำสั่งจากแพ็กเกจ inc */
            int cnt = 0, x;
            for (x = ax_node[c].list; x; x = ax_node[x].next) cnt++;
            if (ax_pkc[pc].needs == 1 && !ax_uses_cpu) { an_err("this command needs the line  in:cpu  at the top", ax_node[c].tok); return; }
            if (ax_pkc[pc].needs == 3 && !ax_uses_os) { an_err("this command needs the line  in:os  at the top", ax_node[c].tok); return; }
            if (ax_pkc[pc].needs == 2 && !ax_uses_time) { an_err("this command needs the line  in:time  at the top", ax_node[c].tok); return; }
            if (cnt != ax_pkc[pc].nargs) { an_err("wrong number of arguments for this command (see the package's doc lines)", ax_node[c].tok); return; }
            if (ax_opt_count(ax_pkc[pc].name, strlen_ax(ax_pkc[pc].name)) > 0)
                for (x = ax_node[c].list; x; x = ax_node[x].next) if (ax_node[x].kind == N_CMDLIT) an_opt_check(c, x, pc);
            for (x = ax_node[c].list; x; x = ax_node[x].next) an_value(x);
            return;
        }
        if (bi >= 0) {
            int cnt = 0, x;
            for (x = ax_node[c].list; x; x = ax_node[x].next) cnt++;
            if (ax_builtins[bi].needs == 1 && !ax_uses_cpu) { an_err("this command needs the line  in:cpu  at the top", ax_node[c].tok); return; }
            if (ax_builtins[bi].needs == 4 && !(ax_uses_os && ax_uses_cpu && ax_uses_hw)) { an_err("needs the lines  in:os  in:cpu  in:hw  at the top", ax_node[c].tok); return; }
            if (ax_builtins[bi].needs == 3 && !ax_uses_os) { an_err("this command needs the line  in:os  at the top", ax_node[c].tok); return; }
            if (ax_builtins[bi].needs == 2 && !ax_uses_time) { an_err("this command needs the line  in:time  at the top", ax_node[c].tok); return; }
            if (cnt != ax_builtins[bi].nargs) { an_err("wrong number of arguments for this built-in command (see docs: LANGUAGE.txt)", ax_node[c].tok); return; }
            if (ax_builtins[bi].nargs == 2 && ax_builtins[bi].name[0] == 's' && ax_builtins[bi].name[1] == 'w') {      /* swap */
                int a1 = ax_node[c].list, b1 = ax_node[a1].next;
                if (ax_node[a1].kind != N_IDENT || ax_node[b1].kind != N_IDENT) { an_err("swap needs exactly two variable names, e.g. swap(a, b)", ax_node[c].tok); return; }
                an_ref(ax_node[a1].tok, 0); an_ref(ax_node[b1].tok, 0); an_ref(ax_node[a1].tok, 1); an_ref(ax_node[b1].tok, 1);
                return;
            }
            if (an_is_name(ax_node[c].tok, "wipe")) {
                int a1 = ax_node[c].list;
                if (ax_node[a1].kind != N_IDENT) { an_err("wipe needs one variable name, e.g. wipe(secret)", ax_node[c].tok); return; }
                an_ref(ax_node[a1].tok, 0); an_ref(ax_node[a1].tok, 1);
                return;
            }
            if (an_is_name(ax_node[c].tok, "exit") && !ax_uses_os) { an_err("exit needs the line  in:os  at the top (programs without it never touch an OS)", ax_node[c].tok); return; }
            for (x = ax_node[c].list; x; x = ax_node[x].next) an_value(x);
        } else {                                                        /* ไม่รู้จักเลย: แจ้ง + เดาว่าหมายถึงอะไร */
            static char m[200]; const char *g = ax_suggest(ax_node[c].tok);
            m[0] = 0; ael_cat(m, sizeof m, an_is_name(ax_node[c].tok, "load") ? "needs a path in double quotes:  pub name = load(\"folder/file.axis\")  (and the line  in:file  at the top)" : "is not a known command or function");
            if (g && !an_is_name(ax_node[c].tok, "load")) { ael_cat(m, sizeof m, " - did you mean '"); ael_cat(m, sizeof m, g); ael_cat(m, sizeof m, "'?"); }
            an_err(m, ax_node[c].tok);
        }
        return;
    }
    for (a = ax_node[c].list, p = ax_node[f].list; a && p; a = ax_node[a].next, p = ax_node[p].next) an_value(a);
}

static int an_depth;                            /* กัน stack ของ IDE หมดเมื่อสายนิพจน์ยาวมาก ๆ (a + a + a + ... หมื่นตัว) */
static void an_value(int e) {
    if (!e) return;
    if (an_depth >= 10000) { if (an_depth == 10000 && !ax_quiet) { an_depth++; ax_diag_add(ax_cur_line, 0, "nesting is too deep (expression is too long)"); an_depth--; } return; }
    an_depth++;
    switch (ax_node[e].kind) {
    case N_IDENT: an_ref(ax_node[e].tok, 0); break;
    case N_BINOP: an_value(ax_node[e].a); an_value(ax_node[e].b); break;
    case N_UNARY: an_value(ax_node[e].a); break;
    case N_CALL: an_call(e); break;
    case N_INDEX: an_value(ax_node[e].a); an_value(ax_node[e].b); break;
    default: break;
    }
    an_depth--;
}

static void an_snap(void) {
    int i, j;
    ax_nvars = 0;
    for (i = ax_nsym - 1; i >= 0 && ax_nvars < 256; i--) {
        if (!(ax_sym[i].bits & 1) || !ax_sym[i].seen || ax_sym[i].state == ST_PURGED) continue;
        for (j = 0; j < ax_nvars; j++) if (ax_tok_eq(ax_vars[j].tok, ax_sym[i].tok)) break;   /* ตัวในสุดบังตัวนอก */
        if (j < ax_nvars) continue;
        ax_vars[ax_nvars].tok = ax_sym[i].tok; ax_vars[ax_nvars].flags = ax_sym[i].flags; ax_vars[ax_nvars].state = ax_sym[i].state;
        ax_nvars++;
    }
}

static void an_purge_node(int s) {
    int x = ax_node[s].list, i;
    if (!x) {
        for (i = 0; i < ax_nsym; i++) if ((ax_sym[i].bits & 1) && ax_sym[i].state == ST_NLDEL) ax_sym[i].state = ST_PURGED;
        return;
    }
    for (; x; x = ax_node[x].next) {
        i = an_lookup(ax_node[x].tok);
        if (i < 0) { an_err("is not declared (use pub/scr first)", ax_node[x].tok); continue; }
        if (ax_sym[i].state != ST_NLDEL) { an_err("does not hold nldel, so purge cannot delete it", ax_node[x].tok); continue; }
        ax_sym[i].state = ST_PURGED;
    }
}

static void an_stmt(int s) {
    AxNode *n = &ax_node[s];
    ax_cur_line = (int)n->line;
    switch (n->kind) {
    case N_VARDECL: {
        int isnl = n->a && ax_node[n->a].kind == N_NLDEL;
        if (!n->flags) {                                              /* name = expr */
            int i;
            an_value(n->a);
            an_ref(n->tok, 1);
            if (isnl) { i = an_lookup(n->tok); if (i >= 0) ax_sym[i].state = ST_NLDEL; }
            break;
        }
        {
            int i, x;
            an_value(n->a);
            if (n->flags & VF_SCR) i = an_scr_add(n->tok, n->flags & VF_CONST);
            else {
                i = an_find_global(n->tok);
                if (i < 0) { an_err("is not declared (use pub/scr first)", n->tok); }
                else {
                    if ((ax_sym[i].bits & 2) && ax_sym[i].state == ST_ALIVE) an_err("is already declared", n->tok);
                    ax_sym[i].bits |= 2; ax_sym[i].state = ST_ALIVE; ax_sym[i].flags = n->flags & VF_CONST; ax_sym[i].seen = 1;
                }
            }
            if (i >= 0 && n->b == 1) { ax_sym[i].flags |= VF_GROUP; ax_sym[i].grp = s; }
            if (n->b == 1) { int m; for (m = n->body; m; m = ax_node[m].next) if (ax_node[m].a) an_value(ax_node[m].a); }     /* pub g = { a = expr, ... } */
            if (i >= 0 && isnl) ax_sym[i].state = ST_NLDEL;
            for (x = n->list; x; x = ax_node[x].next) {
                if (n->flags & VF_SCR) an_scr_add(ax_node[x].tok, n->flags & VF_CONST);
                else { int g = an_find_global(ax_node[x].tok); if (g >= 0) { ax_sym[g].bits |= 2; ax_sym[g].seen = 1; } }
            }
        }
        break; }
    case N_INCDEC: an_ref(n->tok, 1); break;
    case N_PURGE: an_purge_node(s); break;
    case N_ASMBLOCK:
        if (n->b) ax_diag_add(ax_cur_line, 0, "asm86x blocks are not supported yet (only asm64x with in:cpu)");
        else if (!ax_uses_cpu) ax_diag_add(ax_cur_line, 0, "asm64x needs the line  in:cpu  at the top");
        break;
    case N_EXPRSTMT: if (n->a && ax_node[n->a].kind == N_INDEX) { an_value(n->a); an_value(n->b); } else if (n->a && ax_node[n->a].kind == N_CALL) {
            an_call(n->a);
            if (an_is_send(ax_node[n->a].tok) && ax_node[n->a].list && ax_node[ax_node[n->a].list].kind == N_IDENT) {
                int g = an_find_global(ax_node[ax_node[n->a].list].tok); if (g >= 0) ax_sym[g].seen = 1;
            }
        } break;
    case N_RETURN: an_value(n->a); break;
    case N_IF: {
        int e;
        an_value(n->a); an_stmts(n->body, n->bl, n->be);
        for (e = n->list; e; e = ax_node[e].next) { ax_cur_line = (int)ax_node[e].line; an_value(ax_node[e].a); an_stmts(ax_node[e].body, ax_node[e].bl, ax_node[e].be); }
        an_stmts(n->body2, n->bl2, n->be2);
        break; }
    case N_WHILE: an_value(n->a); an_stmts(n->body, n->bl, n->be); break;
    case N_PAR:
        if (!ax_uses_os || !ax_uses_cpu || !ax_uses_hw) ax_diag_add(ax_cur_line, 0, "hardware:cpu:core:do.all needs the lines  in:os  in:cpu  in:hw  at the top");
        an_stmts(n->body, n->bl, n->be); break;
    case N_FOR: {
        int g;
        an_value(n->a);
        an_ref(n->tok, 1);
        an_value(n->b);
        g = an_find_global(n->tok); if (g >= 0) ax_sym[g].seen = 1;
        an_stmts(n->body, n->bl, n->be);
        break; }
    case N_FUNCDECL: {
        int p, np = 0;
        for (p = n->list; p; p = ax_node[p].next) np++;
        if (ax_uses_lib && np > 4) { ax_cur_line = n->line; an_err("is exported to other languages, so it can take at most 4 parameters", n->tok); }
        for (p = n->list; p; p = ax_node[p].next) { int g = an_find_global(ax_node[p].tok); if (g >= 0) ax_sym[g].seen = 1; }
        an_self_tok = n->tok; an_stmts(n->body, n->bl, n->be); an_self_tok = -1;
        break; }
    default: break;
    }
}

static void an_stmts(int first, u32 bl, u32 be) {
    int s;
    ax_scope++;
    if ((int)bl < ax_snap_line && ax_snap_line <= (int)be) an_snap();
    for (s = first; s; s = ax_node[s].next) {
        an_stmt(s);
        if ((int)ax_node[s].line <= ax_snap_line && (int)ax_node[s].end_line < ax_snap_line) an_snap();
    }
    { int i; for (i = 0; i < ax_nsym; i++) if ((ax_sym[i].flags & VF_SCR) && ax_sym[i].scope == ax_scope) ax_sym[i].bits &= ~1; }
    ax_scope--;
}


/* ---- label / goto (ต้องตรงกับ core): ป้ายอยู่ใน scope เดียวกัน (main หรือฟังก์ชันเดียวกัน) ; ห้ามกระโดดเข้ากลาง for/while จากข้างนอก ---- */
typedef struct { int tok, loop, scope; } AxLbl;
static AxLbl ax_lbls[512];
static int   ax_nlbl, ax_lbl_scopes;
static void an_lbl_msg(int s, const char *m) { if (!ax_quiet) ax_diag_add((int)ax_node[s].line, 0, m); }
static int an_lbl_find(int tok, int scope) {
    int i;
    for (i = 0; i < ax_nlbl; i++) if (ax_lbls[i].scope == scope && ax_tok_eq(ax_lbls[i].tok, tok)) return i;
    return -1;
}
static void an_lbl_collect(int first, int loop, int scope) {
    int s, e;
    for (s = first; s; s = ax_node[s].next) {
        int k = ax_node[s].kind;
        if (k == N_LABEL) {
            if (an_lbl_find(ax_node[s].tok, scope) >= 0) an_lbl_msg(s, "label is defined twice in the same function (every label name must be unique there)");
            else if (ax_nlbl < 512) { ax_lbls[ax_nlbl].tok = ax_node[s].tok; ax_lbls[ax_nlbl].loop = loop; ax_lbls[ax_nlbl].scope = scope; ax_nlbl++; }
        } else if (k == N_IF) {
            an_lbl_collect(ax_node[s].body, loop, scope);
            for (e = ax_node[s].list; e; e = ax_node[e].next) an_lbl_collect(ax_node[e].body, loop, scope);
            an_lbl_collect(ax_node[s].body2, loop, scope);
        } else if (k == N_WHILE || k == N_FOR || k == N_PAR) an_lbl_collect(ax_node[s].body, s, scope);
        else if (k == N_FUNCDECL) an_lbl_collect(ax_node[s].body, 0, ++ax_lbl_scopes);
    }
}
static void an_lbl_check(int first, int *stk, int depth, int scope) {
    int s, e, i;
    for (s = first; s; s = ax_node[s].next) {
        int k = ax_node[s].kind;
        if (k == N_GOTO) {
            int l = an_lbl_find(ax_node[s].tok, scope);
            if (l < 0) an_lbl_msg(s, "goto: there is no label with this name in this function (write  label name:  somewhere in it)");
            else if (ax_lbls[l].loop) {
                for (i = 0; i < depth; i++) if (stk[i] == ax_lbls[l].loop) break;
                if (i == depth) an_lbl_msg(s, "goto cannot jump into a for/while loop from outside it (the label is inside a loop this goto is not in)");
            }
        } else if (k == N_IF) {
            an_lbl_check(ax_node[s].body, stk, depth, scope);
            for (e = ax_node[s].list; e; e = ax_node[e].next) an_lbl_check(ax_node[e].body, stk, depth, scope);
            an_lbl_check(ax_node[s].body2, stk, depth, scope);
        } else if ((k == N_WHILE || k == N_FOR || k == N_PAR) && depth < 64) { stk[depth] = s; an_lbl_check(ax_node[s].body, stk, depth + 1, scope); }
        else if (k == N_FUNCDECL) { int st2[64]; an_lbl_check(ax_node[s].body, st2, 0, ++ax_lbl_scopes); }
    }
}
static void an_labels(void) {
    int stk[64];
    ax_nlbl = 0; ax_lbl_scopes = 0; an_lbl_collect(ax_root, 0, 0);
    ax_lbl_scopes = 0; an_lbl_check(ax_root, stk, 0, 0);
}

/* วิเคราะห์ทั้งโปรแกรม (ต้อง ax_lex + ax_parse ก่อน) ; snap_line = บรรทัดของ caret (หาตัวแปรที่มองเห็น) ; quiet = ไม่รายงาน error */
static void ax_analyze(int snap_line, int quiet) {
    int s;
    an_depth = 0; ax_nsym = 0; ax_scope = 0; ax_nfuncs = 0; ax_nvars = 0; ax_snap_line = snap_line; ax_quiet = quiet; ax_cur_line = 1;
    for (s = ax_root; s; s = ax_node[s].next) if (ax_node[s].kind == N_FUNCDECL && ax_nfuncs < 1024) {
        int k;
        for (k = 0; k < ax_nfuncs; k++) if (ax_tok_eq(ax_node[ax_funcs[k]].tok, ax_node[s].tok)) { ax_cur_line = ax_node[s].line; an_err("is already declared as a function (each function needs its own name)", ax_node[s].tok); break; }
        if (k == ax_nfuncs) ax_funcs[ax_nfuncs++] = s;
    }
    an_collect(ax_root);
    an_labels();
    an_stmts(ax_root, 0, 0x7fffffff);
}

/* ธีม (in:helloween ...): คำธีมหลังบรรทัด in:ชื่อ ถูกแทนด้วยคำจริงในสำเนาซอร์ส (ขึ้นบรรทัดใหม่ไม่เพิ่ม -> เลขบรรทัดเท่าเดิม) แล้ว lex ใหม่ ; เหมือนที่ core ทำกับ token */
static char ax_theme_buf[1 << 20];
static int ax_theme_expand(const char *src, unsigned n) {
    int t, k, hits = 0; unsigned o = 0, last = 0;
    static unsigned char act[AX_PK_MAX]; int any = 0;
    for (t = 0; t < AX_PK_MAX; t++) act[t] = 0;
    if (n >= sizeof ax_theme_buf / 2) return 0;
    for (t = 0; t + 2 < ax_ntok; t++) {
        const AxTok *x = &ax_tok[t];
        if (ax_tok_word(t, "in") && (ax_tok[t + 1].kind == T_COLON || ax_tok[t + 1].kind == T_DOT) && ax_tok[t + 2].kind == T_IDENT) {
            int pk = ax_pk_find(src + ax_tok[t + 2].start, ax_tok[t + 2].len);
            if (pk >= 0) for (k = 0; k < ax_nal; k++) if (ax_al[k].pk == pk) { act[pk] = 1; any = 1; break; }
            t += 2; continue;
        }
        if (!any || x->kind != T_IDENT) continue;
        for (k = 0; k < ax_nal; k++) {
            unsigned fl = ael_len(ax_al[k].from), tl = ael_len(ax_al[k].to), j;
            if (!act[ax_al[k].pk] || fl != x->len) continue;
            for (j = 0; j < fl && src[x->start + j] == ax_al[k].from[j]; j++) { }
            if (j != fl) continue;
            if (o + (x->start - last) + tl + 2 > sizeof ax_theme_buf) return 0;
            for (j = last; j < x->start; j++) ax_theme_buf[o++] = src[j];
            for (j = 0; j < tl; j++) ax_theme_buf[o++] = ax_al[k].to[j];
            last = x->start + x->len; hits++; break;
        }
    }
    if (!hits) return 0;
    if (o + (n - last) + 1 > sizeof ax_theme_buf) return 0;
    { unsigned j; for (j = last; j < n; j++) ax_theme_buf[o++] = src[j]; }
    ax_theme_buf[o] = 0; return (int)o;
}


/* function dentro de { } de un grupo (Java style): renombrar a  grupo|nombre  en una copia del fuente (las lineas no cambian) y lex de nuevo */
static int axf_word(int t, const char *w) { unsigned i = 0; if (t < 0 || t >= ax_ntok) return 0; while (w[i] && i < ax_tok[t].len && ax_src[ax_tok[t].start + i] == w[i]) i++; return w[i] == 0 && i == ax_tok[t].len; }
static char ax_fn_buf[1 << 20];
static int ax_fn_expand(const char *src, unsigned n) {
    int t, depth = 0, hits = 0, sp = 0; unsigned o = 0, last = 0, j;
    int gd[16], gt[16];
    if (n >= sizeof ax_fn_buf / 2) return 0;
    for (t = 0; t < ax_ntok; t++) {
        int k = ax_tok[t].kind;
        if (k == T_LBRACE) {
            depth++;
            if (t >= 2 && (ax_tok[t - 1].kind == T_EQ || ax_tok[t - 1].kind == T_COLON) && ax_tok[t - 2].kind == T_IDENT && t >= 3 &&
                (axf_word(t - 3, "pub") || axf_word(t - 3, "scr") || axf_word(t - 3, "con") || axf_word(t - 3, "ghost")) && sp < 16) { gd[sp] = depth; gt[sp] = t - 2; sp++; }
            continue;
        }
        if (k == T_RBRACE) { if (sp && gd[sp - 1] == depth) sp--; depth--; continue; }
        if (sp && depth == gd[sp - 1] && axf_word(t, "function") && t + 1 < ax_ntok && ax_tok[t + 1].kind == T_IDENT) {
            const AxTok *nm = &ax_tok[t + 1], *g = &ax_tok[gt[sp - 1]];
            if (o + (nm->start - last) + g->len + 2 > sizeof ax_fn_buf) return 0;
            for (j = last; j < nm->start; j++) ax_fn_buf[o++] = src[j];
            for (j = 0; j < g->len; j++) ax_fn_buf[o++] = src[g->start + j];
            ax_fn_buf[o++] = '|';
            last = nm->start; hits++;
        }
    }
    if (!hits) return 0;
    if (o + (n - last) + 1 > sizeof ax_fn_buf) return 0;
    for (j = last; j < n; j++) ax_fn_buf[o++] = src[j];
    ax_fn_buf[o] = 0; return (int)o;
}

/* ทำทุกอย่างในครั้งเดียว: lex -> parse -> วิเคราะห์ ; คืนจำนวน error (warning ไม่นับ) */
static int ax_run(const char *src, unsigned n, int caret_line) {
    int i, errs = 0, merged = 0;
    { int m = ax_ld_expand(src, n); if (m > 0) { src = ax_ld_buf; n = (unsigned)m; merged = 1; caret_line = ax_ld_main2merged(caret_line); } }
    ax_lex(src, n);
    { const char *cs = src; unsigned cn = n; int m = ax_theme_expand(src, n); if (m > 0) { ax_lex(ax_theme_buf, (unsigned)m); cs = ax_theme_buf; cn = (unsigned)m; }
      { int m2 = ax_fn_expand(cs, cn); if (m2 > 0) ax_lex(ax_fn_buf, (unsigned)m2); } }
    ax_parse();
    ax_analyze(caret_line, ax_perr || ax_ndiag > 0);
    { int k; for (k = 0; k < ax_npmiss; k++) { ax_cur_line = ax_tok[ax_pk_miss[k]].line; an_err("is not an installed module: its package file inc/<name>.inc was not found next to aeloxisc", ax_pk_miss[k]); } }     /* ถ้า syntax พังแล้ว ไม่ต้องรายงาน error ตัวแปร (จะมั่ว) */
    if (ax_ld_err[0]) ax_diag_add(ax_ld_err_line, 0, ax_ld_err);
    if (merged) for (i = 0; i < ax_ndiag; i++) {          /* เลขบรรทัดรวม -> (ไฟล์, บรรทัด) */
        int fl = 0, f = ax_ld_map(ax_diag[i].line, &fl);
        if (f >= 0) {
            char t[160]; int o = 0, k; const char *nm = ax_ld_ex[f].path;
            t[o++] = '['; for (k = 0; nm[k] && o < 60; k++) t[o++] = nm[k]; t[o++] = ':';
            { char d[12]; int dn = 0, v = fl; if (!v) d[dn++] = '0'; while (v > 0) { d[dn++] = (char)('0' + v % 10); v /= 10; } while (dn) t[o++] = d[--dn]; }
            t[o++] = ']'; t[o++] = ' ';
            for (k = 0; ax_diag[i].msg[k] && o < 159; k++) t[o++] = ax_diag[i].msg[k];
            t[o] = 0; for (k = 0; t[k] && k < 119; k++) ax_diag[i].msg[k] = t[k]; ax_diag[i].msg[k] = 0;
            ax_diag[i].line = ax_ld_ex[f].orig_line;          /* ชี้ที่บรรทัด load ในไฟล์หลัก */
        } else ax_diag[i].line = fl;
    }
    for (i = 0; i < ax_ndiag; i++) if (ax_diag[i].severity == 0) errs++;
    return errs;
}
#endif
