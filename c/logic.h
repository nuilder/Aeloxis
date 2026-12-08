/* logic.h - ตรรกะล้วน ๆ (ไม่เรียก OS) ใช้ร่วมกันใน setup.c / ide.c และทดสอบบน Linux ได้
   ไม่พึ่ง libc: ใช้ได้ทั้ง freestanding Windows และ gcc ปกติ */
#ifndef AEL_LOGIC_H
#define AEL_LOGIC_H

typedef unsigned char      u8;
typedef unsigned short     u16;
typedef unsigned int       u32;
typedef unsigned long long u64;

static unsigned ael_len(const char *s) { unsigned n = 0; while (s[n]) n++; return n; }

static char ael_lower(char c) { return (c >= 'A' && c <= 'Z') ? (char)(c + 32) : c; }

/* คัดลอก s ต่อท้าย d (cap = ขนาด buffer) คืน 0 ถ้าสำเร็จ, -1 ถ้าล้น (d ยังปิดด้วย 0 เสมอ) */
static int ael_cat(char *d, unsigned cap, const char *s) {
    unsigned n = ael_len(d), i = 0;
    if (n >= cap) return -1;
    while (s[i]) {
        if (n + 1 >= cap) { d[n] = 0; return -1; }
        d[n++] = s[i++];
    }
    d[n] = 0;
    return 0;
}

static int ael_eq_ci(const char *a, const char *b) {
    while (*a && *b) { if (ael_lower(*a) != ael_lower(*b)) return 0; a++; b++; }
    return *a == *b;
}

/* token (ช่วง s[0..n)) ขึ้นต้นด้วย prefix แบบไม่สนตัวพิมพ์ และตามด้วย '\' หรือจบ token
   -> กัน C:\AeloxisXYZ ถูกนับเป็นของเรา; ตัด '\' ท้าย token ก่อนเทียบ (C:\Aeloxis\ ก็นับ) */
static int ael_token_under(const char *s, unsigned n, const char *prefix) {
    unsigned pl = ael_len(prefix), i;
    while (n && (s[n-1] == '\\' || s[n-1] == '/')) n--;
    if (n < pl) return 0;
    for (i = 0; i < pl; i++) if (ael_lower(s[i]) != ael_lower(prefix[i])) return 0;
    return n == pl || s[pl] == '\\' || s[pl] == '/';
}

/* ---- แก้ค่า Path ทีละ entry ----
   in      : ค่าเดิม (ปิด 0)
   drop[]  : prefix ที่ต้องตัดออก (ของ Aeloxis / pasm เก่า)
   add     : entry ที่จะเติมท้าย (NULL = ไม่เติม  เช่นตอนถอนการติดตั้ง)
   คืนความยาวผลลัพธ์ (ไม่รวม 0) หรือ -1 ถ้าล้น cap -> ผู้เรียกต้องไม่เขียนค่ากลับ
   entry ของโปรแกรมอื่นถูกคัดลอกตามเดิมทุกไบต์ (ไม่ตัดช่องว่าง ไม่ unique) */
static int ael_path_rebuild(const char *in, char *out, unsigned cap,
                            const char *const *drop, int ndrop, const char *add) {
    unsigned o = 0, i = 0;
    if (cap < 2) return -1;
    out[0] = 0;
    for (;;) {
        unsigned st = i, k, l;
        int skip = 0;
        while (in[i] && in[i] != ';') i++;
        l = i - st;
        if (l) {
            for (k = 0; k < (unsigned)ndrop; k++)
                if (ael_token_under(in + st, l, drop[k])) { skip = 1; break; }
            if (!skip) {
                if (o + (o ? 1u : 0u) + l + 1 > cap) return -1;
                if (o) out[o++] = ';';
                for (k = 0; k < l; k++) out[o + k] = in[st + k];
                o += l; out[o] = 0;
            }
        }
        if (!in[i]) break;
        i++;
    }
    if (add && add[0]) {
        unsigned l = ael_len(add);
        if (o + (o ? 1u : 0u) + l + 1 > cap) return -1;
        if (o) out[o++] = ';';
        for (i = 0; i < l; i++) out[o + i] = add[i];
        o += l; out[o] = 0;
    }
    return (int)o;
}

/* ---- zip (เฉพาะ STORED) ---- */
typedef struct {
    const u8 *data; u32 size;
    char name[260];
    int  is_dir;
} ael_zip_entry;

static u32 ael_rd32(const u8 *p) { return p[0] | (p[1] << 8) | (p[2] << 16) | ((u32)p[3] << 24); }
static u32 ael_rd16(const u8 *p) { return p[0] | (p[1] << 8); }

/* ชื่อใน zip ต้องไม่หลุดออกนอกโฟลเดอร์ติดตั้ง (zip-slip): ห้าม '..', ห้าม path absolute, ห้าม ':' */
static int ael_zip_name_safe(const char *n) {
    unsigned i = 0, seg = 0;
    if (!n[0]) return 0;
    if (n[0] == '\\' || n[0] == '/') return 0;
    for (i = 0;; i++) {
        char c = n[i];
        if (c == ':') return 0;
        if (c == '/' || c == '\\' || c == 0) {
            if (seg == 2 && n[i-1] == '.' && n[i-2] == '.') return 0;
            if (seg == 1 && n[i-1] == '.') return 0;
            seg = 0;
            if (!c) break;
        } else seg++;
    }
    return 1;
}

/* คืน 1 = ได้ entry, 0 = จบ (เจอ central directory), -1 = zip เสีย/ไม่ใช่ STORED/ชื่ออันตราย */
static int ael_zip_next(const u8 *base, u32 size, u32 *off, ael_zip_entry *e) {
    u32 o = *off, nlen, xlen, csz, usz, i;
    if (o + 4 > size || ael_rd32(base + o) != 0x04034b50u) return 0;
    if (o + 30 > size) return -1;
    if (ael_rd16(base + o + 6) & 8) return -1;          /* data descriptor: ขนาดไม่อยู่ใน header */
    if (ael_rd16(base + o + 8) != 0) return -1;        /* ต้อง STORED */
    csz = ael_rd32(base + o + 18); usz = ael_rd32(base + o + 22);
    if (csz != usz) return -1;
    nlen = ael_rd16(base + o + 26); xlen = ael_rd16(base + o + 28);
    if (nlen == 0 || nlen >= sizeof(e->name)) return -1;
    if ((u64)o + 30 + nlen + xlen + csz > size) return -1;
    for (i = 0; i < nlen; i++) { char c = (char)base[o + 30 + i]; e->name[i] = (c == '/') ? '\\' : c; }
    e->name[nlen] = 0;
    e->is_dir = nlen && (e->name[nlen-1] == '\\');
    if (!ael_zip_name_safe(e->name)) return -1;
    e->data = base + o + 30 + nlen + xlen;
    e->size = csz;
    *off = o + 30 + nlen + xlen + csz;
    return 1;
}

/* ---- ตัวตรวจไวยากรณ์ Aeloxis (ตรวจแค่โครงสร้าง; การแปลจริงเป็นหน้าที่ core fasm) ----
   กติกาตรงกับ lexer: #[ ... ] / # ... / "..." (escape \) / '...' / |...| / [{ ... }]
   คืน 0 = ผ่าน, 1 = พบปัญหา (line, msg) */
static int ael_check(const char *s, unsigned n, int *line_out, const char **msg_out) {
    char stack[256]; int sl[256]; int sp = 0, line = 1; unsigned i = 0;
#define FAIL(L, M) do { *line_out = (L); *msg_out = (M); return 1; } while (0)
    while (i < n) {
        char c = s[i];
        if (c == '\n') { line++; i++; continue; }
        if (c == '#') {
            if (i + 1 < n && s[i+1] == '[') {
                int start = line; i += 2;
                while (i < n && s[i] != ']') { if (s[i] == '\n') line++; i++; }
                if (i >= n) FAIL(start, "unterminated block comment #[ ... ]");
                i++; continue;
            }
            while (i < n && s[i] != '\n') i++;
            continue;
        }
        if (c == '"') {
            int start = line; i++;
            while (i < n && s[i] != '"') {
                if (s[i] == '\n') FAIL(start, "unterminated string \"...\"");
                if (s[i] == '\\' && i + 1 < n) i++;
                i++;
            }
            if (i >= n) FAIL(start, "unterminated string \"...\"");
            i++; continue;
        }
        if (c == '\'') {
            int start = line; i++;
            while (i < n && s[i] != '\'') {
                if (s[i] == '\n') FAIL(start, "unterminated '...' literal");
                i++;
            }
            if (i >= n) FAIL(start, "unterminated '...' literal");
            i++; continue;
        }
        if (c == '|') {
            int start = line; i++;
            while (i < n && s[i] != '|') {
                if (s[i] == '\n') line++;
                else if (s[i] != '0' && s[i] != '1' && s[i] != ' ' && s[i] != '\t' && s[i] != '\r')
                    FAIL(line, "|...| may contain only 0, 1 and spaces");
                i++;
            }
            if (i >= n) FAIL(start, "unterminated |...| literal");
            i++; continue;
        }
        if (c == '[' && i + 1 < n && s[i+1] == '{') {
            int start = line; i += 2;
            while (i + 1 < n && !(s[i] == '}' && s[i+1] == ']')) { if (s[i] == '\n') line++; i++; }
            if (i + 1 >= n) FAIL(start, "unterminated raw string [{ ... }]");
            i += 2; continue;
        }
        if (c == '(' || c == '{' || c == '[') {
            if (sp >= 256) FAIL(line, "nesting too deep");
            stack[sp] = c; sl[sp] = line; sp++; i++; continue;
        }
        if (c == ')' || c == '}' || c == ']') {
            char want = (c == ')') ? '(' : (c == '}') ? '{' : '[';
            if (sp == 0) FAIL(line, c == '}' ? "'}' without matching '{'" :
                                     c == ')' ? "')' without matching '('" : "']' without matching '['");
            if (stack[sp-1] != want) FAIL(line, "mismatched brackets");
            sp--; i++; continue;
        }
        i++;
    }
    if (sp > 0) {
        *line_out = sl[sp-1];
        *msg_out = (stack[sp-1] == '{') ? "'{' is never closed" :
                   (stack[sp-1] == '(') ? "'(' is never closed" : "'[' is never closed";
        return 1;
    }
    return 0;
#undef FAIL
}

#endif
