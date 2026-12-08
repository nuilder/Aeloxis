/* axload.h - in:file : บรรทัด  pub NAME = load("path")  -> pub NAME = { <เนื้อไฟล์> }  (ทำเหมือน core_load.asm)
   IDE ตรวจโค้ดจากข้อความที่รวมแล้ว แล้วแปลงเลขบรรทัดของ error กลับเป็น (ไฟล์, บรรทัด) ; host ใส่ ax_ld_read */
#ifndef AX_LOAD_H
#define AX_LOAD_H
#define AX_LD_MAX 32
#define AX_LD_BUF 2097152
typedef struct { int orig_line, hdr_line, nl; char path[96]; } AxLdEx;
static AxLdEx ax_ld_ex[AX_LD_MAX]; static int ax_ld_n;
static char ax_ld_buf[AX_LD_BUF];
static char ax_ld_tmp[262144];
static int (*ax_ld_read)(const char *rel, char *buf, unsigned cap);       /* คืนจำนวนไบต์ หรือ -1 */
static char ax_ld_err[160]; static int ax_ld_err_line;                    /* error ของ load เอง (ไม่พบไฟล์ ...) */

static int axl_ws(char c) { return c == ' ' || c == '\t'; }
static int axl_word(char c) { return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_'; }
/* main:pre:folder:file('axis') -> ../folder/file.axis   (p ชี้ที่ ':' ตัวแรกหลัง main) */
static int axl_main_path(const char *p, const char *e, char *path, int pcap) {
    int o = 0, i;
    for (;;) {
        const char *w; int wl;
        if (p >= e || *p != ':') return 0;
        p++; w = p; while (p < e && axl_word(*p)) p++; wl = (int)(p - w);
        if (!wl || wl > 60 || o + wl + 20 >= pcap) return 0;
        if (p < e && *p == ':') {
            if (wl == 3 && w[0] == 'p' && w[1] == 'r' && w[2] == 'e') { path[o++] = '.'; path[o++] = '.'; }
            else for (i = 0; i < wl; i++) path[o++] = w[i];
            path[o++] = '/'; continue;
        }
        if (wl == 3 && w[0] == 'p' && w[1] == 'r' && w[2] == 'e') return 0;          /* pre เป็นชื่อไฟล์ไม่ได้ */
        for (i = 0; i < wl; i++) path[o++] = w[i];
        path[o++] = '.';
        while (p < e && axl_ws(*p)) p++;
        if (p < e && *p == '(') {
            p++; while (p < e && axl_ws(*p)) p++;
            if (p >= e || *p != '\'') return 0;
            p++; w = p; while (p < e && axl_word(*p)) p++; wl = (int)(p - w);
            if (!wl || wl > 12 || p >= e || *p != '\'') return 0;
            for (i = 0; i < wl; i++) path[o++] = w[i];
            p++; while (p < e && axl_ws(*p)) p++;
            if (p >= e || *p != ')') return 0;
            p++;
        } else { path[o++] = 'a'; path[o++] = 'x'; path[o++] = 'i'; path[o++] = 's'; }
        path[o] = 0;
        while (p < e && axl_ws(*p)) p++;
        return p >= e || *p == '#' || *p == '\r';
    }
}
/* บรรทัดถึง caret อยู่ในรูป  [kw] NAME = main:a:b:partial  หรือ  ...file(partial ? -> 1
   rel = โฟลเดอร์ที่ต้องดู (สัมพันธ์กับไฟล์นี้ เช่น "../sub/") , ws = ตำแหน่งเริ่มคำที่พิมพ์ค้าง , inparen = อยู่ในวงเล็บของนามสกุล */
static int ax_main_ctx(const char *l, unsigned n, char *rel, unsigned cap, unsigned *ws, int *inparen) {
    unsigned p = 0, o = 0, w0, w1;
    *inparen = 0; rel[0] = 0;
    while (p < n && axl_ws(l[p])) p++;
    w0 = p; while (p < n && axl_word(l[p])) p++; w1 = p;
    if (w1 == w0) return 0;
    while (p < n && axl_ws(l[p])) p++;
    if (p < n && l[p] != '=') {
        if (w1 - w0 != 3) return 0;
        w0 = p; while (p < n && axl_word(l[p])) p++;
        if (p == w0) return 0;
        while (p < n && axl_ws(l[p])) p++;
    }
    if (p >= n || l[p] != '=') return 0;
    p++; while (p < n && axl_ws(l[p])) p++;
    if (n - p < 5 || l[p] != 'm' || l[p+1] != 'a' || l[p+2] != 'i' || l[p+3] != 'n' || l[p+4] != ':') return 0;
    p += 4;
    for (;;) {
        unsigned a;
        if (p >= n || l[p] != ':') return 0;
        p++; a = p; while (p < n && axl_word(l[p])) p++;
        if (p < n && l[p] == ':') {
            if (p - a == 3 && l[a] == 'p' && l[a+1] == 'r' && l[a+2] == 'e') { if (o + 4 >= cap) return 0; rel[o++] = '.'; rel[o++] = '.'; rel[o++] = '/'; }
            else { unsigned k; if (o + (p - a) + 2 >= cap) return 0; for (k = a; k < p; k++) rel[o++] = l[k]; rel[o++] = '/'; }
            rel[o] = 0; continue;
        }
        if (p == n) { *ws = a; return 1; }                                  /* คำที่พิมพ์ค้าง */
        while (p < n && axl_ws(l[p])) p++;
        if (p < n && l[p] == '(') {
            p++; while (p < n && axl_ws(l[p])) p++;
            if (p < n && l[p] == '\'') p++;
            { unsigned b = p; while (p < n && axl_word(l[p])) p++; if (p == n) { *inparen = 1; *ws = b; return 1; } }
        }
        return 0;
    }
}
/* บรรทัด [s,e) เป็น [kw] NAME = load("path") [# ...] ? */
static int axl_match_named(const char *s, const char *e, const char **kw, int *kwl, const char **id, int *idl, char *path, int pcap) {
    const char *p = s, *w1, *w2 = 0; int l1, l2 = 0, i;
    while (p < e && axl_ws(*p)) p++;
    w1 = p; while (p < e && axl_word(*p)) p++; l1 = (int)(p - w1);
    if (!l1) return 0;
    while (p < e && axl_ws(*p)) p++;
    *kw = 0; *kwl = 0;
    if (p < e && *p != '=') {
        if (l1 != 3) return 0;
        *kw = w1; *kwl = 3;
        w2 = p; while (p < e && axl_word(*p)) p++; l2 = (int)(p - w2);
        if (!l2) return 0;
        while (p < e && axl_ws(*p)) p++;
        *id = w2; *idl = l2;
    } else { *id = w1; *idl = l1; }
    if (p >= e || *p != '=') return 0;
    p++; while (p < e && axl_ws(*p)) p++;
    if (e - p >= 5 && p[0] == 'm' && p[1] == 'a' && p[2] == 'i' && p[3] == 'n' && p[4] == ':') return axl_main_path(p + 4, e, path, pcap);
    if (e - p < 5 || p[0] != 'l' || p[1] != 'o' || p[2] != 'a' || p[3] != 'd') return 0;
    p += 4; while (p < e && axl_ws(*p)) p++;
    if (p >= e || *p != '(') return 0;
    p++; while (p < e && axl_ws(*p)) p++;
    if (p >= e || *p != '"') return 0;
    p++; i = 0;
    while (p < e && *p != '"') { if (i + 1 < pcap) path[i++] = *p; p++; }
    if (p >= e || !i) return 0;
    path[i] = 0; p++;
    while (p < e && axl_ws(*p)) p++;
    if (p >= e || *p != ')') return 0;
    p++; while (p < e && axl_ws(*p)) p++;
    return p >= e || *p == '#' || *p == '\r';
}
/* plain include (no name):   load("path")   or   main:dir:file('axis')   -> the file's lines are put right here */
static int axl_match_inc(const char *s, const char *e, char *path, int pcap) {
    const char *p = s; int i;
    while (p < e && axl_ws(*p)) p++;
    if (e - p >= 5 && p[0] == 'm' && p[1] == 'a' && p[2] == 'i' && p[3] == 'n' && p[4] == ':') return axl_main_path(p + 4, e, path, pcap);
    if (e - p < 5 || p[0] != 'l' || p[1] != 'o' || p[2] != 'a' || p[3] != 'd') return 0;
    p += 4; while (p < e && axl_ws(*p)) p++;
    if (p >= e || *p != '(') return 0;
    p++; while (p < e && axl_ws(*p)) p++;
    if (p >= e || *p != '"') return 0;
    p++; i = 0;
    while (p < e && *p != '"') { if (i + 1 < pcap) path[i++] = *p; p++; }
    if (p >= e || !i) return 0;
    path[i] = 0; p++;
    while (p < e && axl_ws(*p)) p++;
    if (p >= e || *p != ')') return 0;
    p++; while (p < e && axl_ws(*p)) p++;
    return p >= e || *p == '#' || *p == '\r';
}
static int axl_match(const char *s, const char *e, const char **kw, int *kwl, const char **id, int *idl, char *path, int pcap) {
    if (axl_match_named(s, e, kw, kwl, id, idl, path, pcap)) return 1;
    if (axl_match_inc(s, e, path, pcap)) { *kw = 0; *kwl = 0; *id = ""; *idl = 0; return 1; }
    return 0;
}
static int axl_has_file(const char *s, unsigned n) {
    unsigned i;
    for (i = 0; i + 7 <= n; i++)
        if (s[i] == 'i' && s[i+1] == 'n' && (s[i+2] == ':' || s[i+2] == '.') && s[i+3] == 'f' && s[i+4] == 'i' && s[i+5] == 'l' && s[i+6] == 'e') return 1;
    return 0;
}
static void axl_err(int line, const char *m) { unsigned i = 0; ax_ld_err_line = line; while (m[i] && i < sizeof ax_ld_err - 1) { ax_ld_err[i] = m[i]; i++; } ax_ld_err[i] = 0; }
/* คืนความยาวข้อความรวม (ใน ax_ld_buf) หรือ 0 = ไม่มี load ให้ขยาย */
static int ax_ld_expand(const char *src, unsigned n) {
    unsigned i = 0, o = 0; int line = 1, hdr_line = 1, extra = 0;
    ax_ld_n = 0; ax_ld_err[0] = 0; ax_ld_err_line = 0;
    if (!ax_ld_read) return 0;
    if (!axl_has_file(src, n)) {
        unsigned a = 0; int ln = 1;
        while (a < n) { unsigned b = a; const char *k1, *i1; int kl1, il1; char p1[96]; while (b < n && src[b] != '\n') b++;
            if (axl_match(src + a, src + b, &k1, &kl1, &i1, &il1, p1, sizeof p1)) { axl_err(ln, "load(...) needs the line  in:file  at the top"); break; }
            a = b + 1; ln++; }
        return 0;
    }
    while (i < n) {
        unsigned ls = i, le = i; const char *kw, *id; int kwl, idl; char path[96];
        while (le < n && src[le] != '\n') le++;
        if (ax_ld_n < AX_LD_MAX && axl_match(src + ls, src + le, &kw, &kwl, &id, &idl, path, sizeof path)) {
            int got = ax_ld_read(path, ax_ld_tmp, sizeof ax_ld_tmp - 1), k, nl = 0; unsigned a = 0;
            if (got < 0) { axl_err(line, "load: cannot open that file (a relative path starts at the folder of this file; a full path like C:/dir/file.axis also works)"); got = 0; }
            if (o + (unsigned)got + 200 + (unsigned)idl >= AX_LD_BUF) { axl_err(line, "load: files are too large for the editor check"); got = 0; }
            ax_ld_tmp[got] = 0;
            if (!idl) { ax_ld_buf[o++] = '#'; ax_ld_buf[o++] = ' '; ax_ld_buf[o++] = 'i'; ax_ld_buf[o++] = 'n'; ax_ld_buf[o++] = 'c'; ax_ld_buf[o++] = '\n'; }      /* plain include: a comment line instead of  pub NAME = { */
            else {
            { const char *k2 = kw ? kw : "pub"; int kl = kw ? kwl : 3; for (k = 0; k < kl; k++) ax_ld_buf[o++] = k2[k]; }
            ax_ld_buf[o++] = ' '; for (k = 0; k < idl; k++) ax_ld_buf[o++] = id[k];
            ax_ld_buf[o++] = ' '; ax_ld_buf[o++] = '='; ax_ld_buf[o++] = ' '; ax_ld_buf[o++] = '{'; ax_ld_buf[o++] = '\n'; }
            while ((int)a < got) {                                  /* ทีละบรรทัด : in:... -> คอมเมนต์ ; load ซ้อนไม่รองรับ */
                unsigned b = a, c; const char *k3, *i3; int kl3, il3; char p3[96];
                while ((int)b < got && ax_ld_tmp[b] != '\n') b++;
                c = a; while (c < b && axl_ws(ax_ld_tmp[c])) c++;
                if (b - c >= 3 && ax_ld_tmp[c] == 'i' && ax_ld_tmp[c+1] == 'n' && (ax_ld_tmp[c+2] == ':' || ax_ld_tmp[c+2] == '.')) ax_ld_tmp[c] = '#';
                else if (axl_match(ax_ld_tmp + a, ax_ld_tmp + b, &k3, &kl3, &i3, &il3, p3, sizeof p3)) axl_err(line, "a loaded file cannot use load(...) itself - load every file from the main file");
                for (k = (int)a; k < (int)b; k++) ax_ld_buf[o++] = ax_ld_tmp[k];
                ax_ld_buf[o++] = '\n'; nl++;
                a = b + 1;
            }
            ax_ld_buf[o++] = idl ? '}' : '#';
            { AxLdEx *x = &ax_ld_ex[ax_ld_n++]; x->orig_line = line; x->hdr_line = line + extra; x->nl = nl; for (k = 0; path[k] && k < 95; k++) x->path[k] = path[k]; x->path[k] = 0; }
            extra += nl + 1; hdr_line = line;
        } else {
            while (ls < le) ax_ld_buf[o++] = src[ls++];
        }
        if (le < n) { ax_ld_buf[o++] = '\n'; line++; }
        i = le + 1;
        if (o + 4096 >= AX_LD_BUF) break;
    }
    (void)hdr_line;
    ax_ld_buf[o] = 0;
    return ax_ld_n ? (int)o : 0;
}
/* เลขบรรทัดในข้อความรวม -> ไฟล์ (-1 = ไฟล์หลัก ; อื่น = index ของ ax_ld_ex) และบรรทัดในไฟล์นั้น */
static int ax_ld_map(int ml, int *fline) {
    int k;
    for (k = 0; k < ax_ld_n; k++) {
        int h = ax_ld_ex[k].hdr_line;
        if (ml < h) break;
        if (ml == h) { *fline = ax_ld_ex[k].orig_line; return -1; }
        if (ml <= h + ax_ld_ex[k].nl) { *fline = ml - h; return k; }
        if (ml == h + ax_ld_ex[k].nl + 1) { *fline = ax_ld_ex[k].orig_line; return -1; }
    }
    {   int sh = 0, j; for (j = 0; j < ax_ld_n; j++) if (ax_ld_ex[j].hdr_line + ax_ld_ex[j].nl + 1 <= ml) sh += ax_ld_ex[j].nl + 1; *fline = ml - sh; }
    return -1;
}
/* บรรทัดของไฟล์หลัก -> บรรทัดในข้อความรวม */
static int ax_ld_main2merged(int l) {
    int k, sh = 0;
    for (k = 0; k < ax_ld_n; k++) if (ax_ld_ex[k].orig_line < l) sh += ax_ld_ex[k].nl + 1;
    return l + sh;
}
#endif
