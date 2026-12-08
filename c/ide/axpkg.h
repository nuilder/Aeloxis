/* axpkg.h - แพ็กเกจ inc ฝั่ง IDE : in:NAME -> inc/NAME.bin (.bin: ส่วนหัวเปิดอ่านได้ + โค้ดเข้ารหัส) ; อ่านข้อความส่วนหัว แล้วรู้ว่า
   เป็นไลบรารีไหม (kind: lib), มีคำสั่งอะไร (cmd ...) และคำอธิบาย (doc ...) สำหรับตรวจโค้ด + ตัวช่วยพิมพ์
   core (aeloxisc) เป็นตัวที่อ่านแพ็กเกจจริงตอนแปล ; ที่นี่แค่ให้ IDE เห็นตรงกัน ไม่แตะ OS (host ส่งตัวอ่านไฟล์มาให้) */
#ifndef AX_PKG_H
#define AX_PKG_H
#define AX_PK_MAX 24
#define AX_PKC_MAX 512
typedef struct { char name[32]; int lib; char desc[200]; char hint[260]; } AxPkg;
typedef struct { char name[32]; int nargs, needs, pk; char insert[100]; char help[240]; } AxPkgCmd;
static AxPkg ax_pk[AX_PK_MAX]; static int ax_npk;
static AxPkgCmd ax_pkc[AX_PKC_MAX]; static int ax_npkc;
static unsigned char ax_pk_active[AX_PK_MAX];
#define AX_OPT_MAX 512
typedef struct { char cmd[32], word[32]; int pk, range, rmin, rmax; } AxOpt;           /* บรรทัด "opt COMMAND WORD VALUE" : ค่าในเครื่องหมาย ' ' ของคำสั่ง */
static AxOpt ax_opt[AX_OPT_MAX]; static int ax_nopt;
#define AX_AL_MAX 512
typedef struct { char from[32], to[32]; int pk; } AxAlias;          /* ธีม: alias ชื่อธีม ชื่อจริง */
static AxAlias ax_al[AX_AL_MAX]; static int ax_nal;
static int ax_pk_miss[8]; static int ax_npmiss;               /* token ของ in:ชื่อ ที่หาแพ็กเกจไม่เจอ */
/* host ใส่ฟังก์ชันอ่านไฟล์ inc/NAME.bin : คืนจำนวนไบต์ หรือ -1 */
static int (*ax_pk_read)(const char *name, unsigned char *buf, unsigned cap);
/* host ใส่ฟังก์ชันรายชื่อแพ็กเกจที่ติดตั้ง : เรียก add(name) ทีละชื่อ */
static void (*ax_pk_list)(void (*add)(const char *name));
static unsigned char ax_pk_buf[131072];
#define AX_PK_IS_WS(c) ((c) == ' ' || (c) == '\t')

static unsigned ax_pk_u32(const unsigned char *p) { return (unsigned)p[0] | ((unsigned)p[1] << 8) | ((unsigned)p[2] << 16) | ((unsigned)p[3] << 24); }
static unsigned ax_pk_u16(const unsigned char *p) { return (unsigned)p[0] | ((unsigned)p[1] << 8); }
static void ax_pk_copy(char *d, unsigned cap, const char *s, unsigned n) {
    unsigned i; if (!cap) return;
    for (i = 0; i < n && i + 1 < cap; i++) d[i] = s[i];
    d[i] = 0;
}
static int ax_pk_cmd_of(int pk, const char *nm, unsigned nl) {      /* หาคำสั่งชื่อนี้ในแพ็กเกจ pk (หรือเปล่า -> -1) */
    int i; unsigned k;
    for (i = 0; i < ax_npkc; i++) {
        if (ax_pkc[i].pk != pk) continue;
        for (k = 0; k < nl && ax_pkc[i].name[k] == nm[k]; k++) { }
        if (k == nl && ax_pkc[i].name[nl] == 0) return i;
    }
    return -1;
}
static void ax_pk_parse(int pk, const char *t, unsigned n) {
    unsigned p = 0; const char *a; unsigned al;
    while (p < n) {
        unsigned s = p, e, q; const char *l;
        while (p < n && t[p] != '\n') p++;
        e = p; if (p < n) p++;
        while (e > s && (t[e-1] == '\r' || AX_PK_IS_WS(t[e-1]))) e--;
        if (e == s || t[s] == '#' || AX_PK_IS_WS(t[s])) continue;
        l = t + s; al = e - s; a = l;
        if (al > 5 && a[0] == 'k' && a[1] == 'i' && a[2] == 'n' && a[3] == 'd' && a[4] == ':') {
            q = 5; while (q < al && AX_PK_IS_WS(a[q])) q++;
            if (al - q == 3 && a[q] == 'l' && a[q+1] == 'i' && a[q+2] == 'b') ax_pk[pk].lib = 1;
        } else if (al > 5 && a[0] == 'd' && a[1] == 'e' && a[2] == 's' && a[3] == 'c' && a[4] == ':') {
            q = 5; while (q < al && AX_PK_IS_WS(a[q])) q++; ax_pk_copy(ax_pk[pk].desc, sizeof ax_pk[pk].desc, a + q, al - q);
        } else if (al > 5 && a[0] == 'h' && a[1] == 'i' && a[2] == 'n' && a[3] == 't' && a[4] == ':') {
            q = 5; while (q < al && AX_PK_IS_WS(a[q])) q++; ax_pk_copy(ax_pk[pk].hint, sizeof ax_pk[pk].hint, a + q, al - q);
        } else if (al > 6 && a[0] == 'a' && a[1] == 'l' && a[2] == 'i' && a[3] == 'a' && a[4] == 's' && a[5] == ' ') {
            unsigned f0, f1, t0, t1;
            q = 6; while (q < al && AX_PK_IS_WS(a[q])) q++;
            f0 = q; while (q < al && !AX_PK_IS_WS(a[q])) q++; f1 = q;
            while (q < al && AX_PK_IS_WS(a[q])) q++;
            t0 = q; while (q < al && !AX_PK_IS_WS(a[q])) q++; t1 = q;
            if (f1 > f0 && t1 > t0 && f1 - f0 < 32 && t1 - t0 < 32 && ax_nal < AX_AL_MAX) {
                ax_al[ax_nal].pk = pk; ax_pk_copy(ax_al[ax_nal].from, 32, a + f0, f1 - f0); ax_pk_copy(ax_al[ax_nal].to, 32, a + t0, t1 - t0); ax_nal++;
            }
        } else if (al > 4 && a[0] == 'o' && a[1] == 'p' && a[2] == 't' && a[3] == ' ') {
            unsigned c0, c1, w0, w1;
            q = 4; while (q < al && AX_PK_IS_WS(a[q])) q++;
            c0 = q; while (q < al && !AX_PK_IS_WS(a[q])) q++; c1 = q;
            while (q < al && AX_PK_IS_WS(a[q])) q++;
            w0 = q; while (q < al && !AX_PK_IS_WS(a[q])) q++; w1 = q;
            if (c1 > c0 && w1 > w0 && c1 - c0 < 32 && w1 - w0 < 32 && ax_nopt < AX_OPT_MAX) {
                ax_opt[ax_nopt].pk = pk; ax_opt[ax_nopt].range = 0; ax_pk_copy(ax_opt[ax_nopt].cmd, 32, a + c0, c1 - c0); ax_pk_copy(ax_opt[ax_nopt].word, 32, a + w0, w1 - w0); ax_nopt++;
            }
        } else if (al > 5 && a[0] == 'o' && a[1] == 'p' && a[2] == 't' && a[3] == 'n' && a[4] == ' ') {
            unsigned c0, c1, w0, w1; int mn = 0, mx = 0;
            q = 5; while (q < al && AX_PK_IS_WS(a[q])) q++;
            c0 = q; while (q < al && !AX_PK_IS_WS(a[q])) q++; c1 = q;
            while (q < al && AX_PK_IS_WS(a[q])) q++;
            w0 = q; while (q < al && !AX_PK_IS_WS(a[q])) q++; w1 = q;
            while (q < al && AX_PK_IS_WS(a[q])) q++;
            while (q < al && a[q] >= '0' && a[q] <= '9') mn = mn * 10 + (a[q++] - '0');
            while (q < al && AX_PK_IS_WS(a[q])) q++;
            while (q < al && a[q] >= '0' && a[q] <= '9') mx = mx * 10 + (a[q++] - '0');
            if (c1 > c0 && w1 > w0 && c1 - c0 < 32 && w1 - w0 < 32 && ax_nopt < AX_OPT_MAX) {
                ax_opt[ax_nopt].pk = pk; ax_opt[ax_nopt].range = 1; ax_opt[ax_nopt].rmin = mn; ax_opt[ax_nopt].rmax = mx;
                ax_pk_copy(ax_opt[ax_nopt].cmd, 32, a + c0, c1 - c0); ax_pk_copy(ax_opt[ax_nopt].word, 32, a + w0, w1 - w0); ax_nopt++;
            }
        } else if (al > 4 && a[0] == 'c' && a[1] == 'm' && a[2] == 'd' && a[3] == ' ') {
            unsigned ns, ne; int c, nargs, needs = 0;
            q = 4; while (q < al && AX_PK_IS_WS(a[q])) q++;
            ns = q; while (q < al && !AX_PK_IS_WS(a[q])) q++; ne = q;
            while (q < al && AX_PK_IS_WS(a[q])) q++;
            if (ne == ns || q >= al || a[q] < '0' || a[q] > '4') continue;
            nargs = a[q] - '0'; q++;
            while (q < al && AX_PK_IS_WS(a[q])) q++;
            if (al - q == 3 && a[q] == 'c') needs = 1;
            else if (al - q == 3 && a[q] == 'm') needs = 4;                /* in:mem */
            else if (al - q == 4 && a[q] == 't') needs = 2;
            else if (al - q == 2 && a[q] == 'o') needs = 3;
            c = ax_pk_cmd_of(pk, a + ns, ne - ns);
            if (c < 0) {
                if (ax_npkc >= AX_PKC_MAX || ne - ns >= sizeof ax_pkc[0].name) continue;
                c = ax_npkc++; ax_pkc[c].pk = pk; ax_pk_copy(ax_pkc[c].name, sizeof ax_pkc[c].name, a + ns, ne - ns);
                ax_pkc[c].insert[0] = 0; ax_pkc[c].help[0] = 0;
            }
            ax_pkc[c].nargs = nargs; ax_pkc[c].needs = needs;
            if (!ax_pkc[c].insert[0]) {                                       /* ไม่มี doc -> สร้างรูปแบบ name(,,) จากจำนวนอาร์ก */
                char *d = ax_pkc[c].insert; unsigned o = 0; int i2;
                for (q = 0; q < ne - ns && o + 1 < sizeof ax_pkc[c].insert; q++) d[o++] = a[ns + q];
                d[o++] = '(';
                for (i2 = 0; i2 < nargs && o + 4 < sizeof ax_pkc[c].insert; i2++) { if (i2) { d[o++] = ','; d[o++] = ' '; } d[o++] = (char)('a' + i2); }
                d[o++] = ')'; d[o] = 0;
            }
        } else if (al > 4 && a[0] == 'd' && a[1] == 'o' && a[2] == 'c' && a[3] == ' ') {
            unsigned ns, ne, ss, se, hs; int c;
            q = 4; while (q < al && AX_PK_IS_WS(a[q])) q++;
            ss = q; ns = q;
            while (q < al && a[q] != '(' && !AX_PK_IS_WS(a[q])) q++;
            ne = q;
            while (q < al && !(AX_PK_IS_WS(a[q]) && q + 1 < al && AX_PK_IS_WS(a[q+1]))) q++;      /* ลายเซ็นจบที่ช่องว่างสองตัว */
            se = q;
            while (q < al && AX_PK_IS_WS(a[q])) q++;
            hs = q;
            if (ne == ns) continue;
            c = ax_pk_cmd_of(pk, a + ns, ne - ns);
            if (c < 0) {
                if (ax_npkc >= AX_PKC_MAX || ne - ns >= sizeof ax_pkc[0].name) continue;
                c = ax_npkc++; ax_pkc[c].pk = pk; ax_pkc[c].nargs = -1; ax_pkc[c].needs = 0;
                ax_pk_copy(ax_pkc[c].name, sizeof ax_pkc[c].name, a + ns, ne - ns);
            }
            ax_pk_copy(ax_pkc[c].insert, sizeof ax_pkc[c].insert, a + ss, se - ss);
            ax_pk_copy(ax_pkc[c].help, sizeof ax_pkc[c].help, a + hs, al - hs);
        }
    }
}
/* หา inc.txt ใน zip (stored) แล้ว parse */
static void ax_pk_load_zip(int pk, const unsigned char *z, unsigned n) {     /* .bin (AXLB) : ส่วนหัวข้อความเปิดอ่านได้ (name/desc/hint/doc/cmd) ; โค้ด asm เข้ารหัส IDE ไม่ต้องใช้ */
    unsigned pl;
    if (n < 36 || z[0] != 'A' || z[1] != 'X' || z[2] != 'L' || (z[3] != 'B' && z[3] != 'D') || z[4] != 1) return;
    pl = ax_pk_u32(z + 8);
    if ((unsigned long long)28 + pl > n) return;
    ax_pk_parse(pk, (const char *)z + 28, pl);
}
static int ax_pk_valid_name(const char *s, unsigned n) {
    unsigned i;
    if (!n || n > 24) return 0;
    for (i = 0; i < n; i++) if (!((s[i] >= 'a' && s[i] <= 'z') || (s[i] >= '0' && s[i] <= '9') || s[i] == '_')) return 0;
    return 1;
}
/* หา/โหลดแพ็กเกจชื่อ s (n ตัวอักษร) -> index หรือ -1 (ไม่มีไฟล์) ; ผลที่โหลดแล้วอยู่ใน cache ตลอดการทำงานของ IDE */
static int ax_pk_find(const char *s, unsigned n) {
    int i, r; unsigned k; char nm[32];
    if (!ax_pk_valid_name(s, n)) return -1;
    for (i = 0; i < ax_npk; i++) {
        for (k = 0; k < n && ax_pk[i].name[k] == s[k]; k++) { }
        if (k == n && ax_pk[i].name[n] == 0) return i;
    }
    if (!ax_pk_read || ax_npk >= AX_PK_MAX) return -1;
    ax_pk_copy(nm, sizeof nm, s, n);
    r = ax_pk_read(nm, ax_pk_buf, sizeof ax_pk_buf);
    if (r <= 0) return -1;
    i = ax_npk++;
    ax_pk[i].lib = 0; ax_pk[i].desc[0] = 0; ax_pk[i].hint[0] = 0; ax_pk_copy(ax_pk[i].name, sizeof ax_pk[i].name, s, n);
    ax_pk_load_zip(i, ax_pk_buf, (unsigned)r);
    return i;
}
static void ax_pk_reset(void) { int i; for (i = 0; i < AX_PK_MAX; i++) ax_pk_active[i] = 0; ax_npmiss = 0; }
/* ชื่อคำสั่ง (token) -> คำสั่งในแพ็กเกจที่เปิดใช้อยู่ หรือ -1 */
static int ax_pkcmd_find(const char *s, unsigned n) {
    int i;
    for (i = 0; i < ax_npkc; i++) {
        unsigned k;
        if (ax_pkc[i].nargs < 0 || !ax_pk_active[ax_pkc[i].pk]) continue;
        for (k = 0; k < n && ax_pkc[i].name[k] == s[k]; k++) { }
        if (k == n && ax_pkc[i].name[n] == 0) return i;
    }
    return -1;
}
/* ค่า 'ชื่อ' ของคำสั่ง cmd (n ตัวอักษร) : มีรายการ opt อยู่ไหม / ชื่อนี้ถูกไหม (เฉพาะแพ็กเกจที่เปิดใช้) */
static int ax_opt_count(const char *cmd, unsigned n) {
    int i, c = 0; unsigned k;
    for (i = 0; i < ax_nopt; i++) {
        if (!ax_pk_active[ax_opt[i].pk]) continue;
        for (k = 0; k < n && ax_opt[i].cmd[k] == cmd[k]; k++) { }
        if (k == n && ax_opt[i].cmd[n] == 0) c++;
    }
    return c;
}
static int ax_opt_valid(const char *cmd, unsigned n, const char *w, unsigned wl) {
    int i; unsigned k;
    for (i = 0; i < ax_nopt; i++) {
        if (!ax_pk_active[ax_opt[i].pk] || ax_opt[i].range) continue;
        for (k = 0; k < n && ax_opt[i].cmd[k] == cmd[k]; k++) { }
        if (k != n || ax_opt[i].cmd[n] != 0) continue;
        for (k = 0; k < wl && ax_opt[i].word[k] == w[k]; k++) { }
        if (k == wl && ax_opt[i].word[wl] == 0) return 1;
    }
    return 0;
}
/* ช่วง 'x:0-255' ของอาร์กิวเมนต์ลำดับที่ k (นับจาก 0) ของคำสั่ง : index ใน ax_opt หรือ -1 */
static int ax_opt_nth_range(const char *cmd, unsigned n, int k) {
    int i, c = 0; unsigned j;
    for (i = 0; i < ax_nopt; i++) {
        if (!ax_pk_active[ax_opt[i].pk] || !ax_opt[i].range) continue;
        for (j = 0; j < n && ax_opt[i].cmd[j] == cmd[j]; j++) { }
        if (j != n || ax_opt[i].cmd[n] != 0) continue;
        if (c == k) return i;
        c++;
    }
    return -1;
}
/* บรรทัด l (len n) ถึงตำแหน่ง caret : ถ้า caret อยู่ใน '...' ที่ยังไม่ปิด และอยู่ในวงเล็บของคำสั่ง -> คืน 1
   cs/cl = ตำแหน่ง+ความยาวชื่อคำสั่ง, ws = ตำแหน่งเริ่มคำที่พิมพ์ค้างในเครื่องหมาย ' */
static int ax_opt_ctx(const char *l, unsigned n, unsigned *cs, unsigned *cl, unsigned *ws, int *ai) {
    unsigned i, q = 0, qpos = 0; int cm[33] = {0}, aq = 0; int inq = 0, depth_at_q = 0; int par[32], np = 0; unsigned pstart[32];
    int instr = 0;
    for (i = 0; i < n; i++) {
        char c = l[i];
        if (inq) { if (c == '\'') inq = 0; continue; }
        if (instr) { if (c == '"') instr = 0; continue; }
        if (c == '#') return 0;
        if (c == '"') { instr = 1; continue; }
        if (c == '\'') { inq = 1; qpos = i + 1; depth_at_q = np; aq = np > 0 ? cm[np-1] : 0; continue; }
        if (c == '(') { if (np < 32) { unsigned e = i, b; while (e > 0 && AX_PK_IS_WS(l[e-1])) e--; b = e; while (b > 0 && ((l[b-1] >= 'a' && l[b-1] <= 'z') || (l[b-1] >= 'A' && l[b-1] <= 'Z') || (l[b-1] >= '0' && l[b-1] <= '9') || l[b-1] == '_')) b--; par[np] = (int)(e - b); pstart[np] = b; cm[np] = 0; np++; } }
        else if (c == ')') { if (np > 0) np--; }
        else if (c == ',') { if (np > 0) cm[np-1]++; }
    }
    (void)q;
    if (!inq || depth_at_q <= 0) return 0;
    if (par[depth_at_q - 1] <= 0) return 0;
    *cs = pstart[depth_at_q - 1]; *cl = (unsigned)par[depth_at_q - 1]; *ws = qpos; if (ai) *ai = aq;
    return 1;
}
#endif
