/* axcolor.h - ตัวแบ่งสีข้อความ (ฝั่ง IDE เท่านั้น ไม่มีผลกับตัวแปล) : สแกนข้อความ UTF-16 ตรง ๆ ไม่พึ่ง token ของตัวตรวจ
   ส่งช่วงที่ต้องลงสีผ่าน callback  cb(start, len, cls, line0)  (ตัดช่วงที่ข้ามบรรทัดและช่วงที่มี tab ออกเป็นท่อน ๆ ให้แล้ว) */
#ifndef AX_COLOR_H
#define AX_COLOR_H
enum { CL_NONE, CL_COMMENT, CL_STRING, CL_NUMBER, CL_KEYWORD, CL_BUILTIN, CL_MODULE, CL_MCODE, CL_ASMOP, CL_REG, CL_VAR, CL_LABEL, CL_N };

static const char *const ax_kw_list[] = { "scr","pub","con","ghost","nldel","purge","If","if","elif","else","for","while","function","return","break","continue",
    "goto","label","do","wait","protect","true","false","nl","and","or","not","xor","int","byte","word","dword","qword","float","bool","str","ptr","arr","mcode",
    "asm64x","asm86x", 0 };
static const char *const ax_cmd_list[] = { "print","send","sendregisters","in", 0 };

static int axc_isid(unsigned c) { return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_'; }
static int axc_isids(unsigned c) { return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'; }
static int axc_eq(const u16 *t, int s, int len, const char *w, int ci) {
    int k = 0;
    while (w[k] && k < len) { unsigned c = t[s + k]; if (ci && c >= 'A' && c <= 'Z') c += 32; if (c != (unsigned char)w[k]) return 0; k++; }
    return w[k] == 0 && k == len;
}
static int axc_in_list(const u16 *t, int s, int len, const char *const *l, int ci) {
    int k; for (k = 0; l[k]; k++) if (axc_eq(t, s, len, l[k], ci)) return 1; return 0;
}

typedef void (*AxColorCb)(int start, int len, int cls, int line0);

/* ตัดช่วง [s,e) ตามบรรทัด/tab แล้วส่ง ; ถ้ามีตัวอักษรนอก ASCII ให้ข้าม (ฟอนต์สำรองกว้างไม่เท่ากัน จะวาดทับไม่เนียน) */
static void axc_emit(const u16 *t, int s, int e, int cls, int line0, AxColorCb cb) {
    int a = s, i, ln = line0;
    for (i = s; i <= e; i++) {
        int brk = (i == e) || t[i] == '\n' || t[i] == '\r' || t[i] == '\t';
        if (!brk) continue;
        if (i > a) { int k, ascii = 1; for (k = a; k < i; k++) if (t[k] > 0x7E) { ascii = 0; break; } if (ascii) cb(a, i - a, cls, ln); }
        if (i < e && t[i] == '\n') ln++;
        a = i + 1;
    }
}

/* สแกนทั้งข้อความ ; หยุดเมื่อพ้นบรรทัด last_line0 */
static void ax_color_scan(const u16 *t, int n, int last_line0, AxColorCb cb) {
    int i = 0, line = 0, pending = 0, inasm = 0, depth = 0; unsigned char act[AX_PK_MAX]; int any = 0, q;
    for (q = 0; q < AX_PK_MAX; q++) act[q] = 0;
    while (i < n) {
        unsigned c = t[i];
        if (line > last_line0) return;
        if (c == '\n') { line++; i++; continue; }
        if (c == '#') {                                         /* คอมเมนต์ # ... หรือ #[ ... ] */
            int s = i, l0 = line;
            if (i + 1 < n && t[i + 1] == '[') { i += 2; while (i < n && t[i] != ']') { if (t[i] == '\n') line++; i++; } if (i < n) i++; }
            else while (i < n && t[i] != '\n') i++;
            axc_emit(t, s, i, CL_COMMENT, l0, cb); continue;
        }
        if (c == '"' || c == '\'') {
            int s = i; i++;
            while (i < n && t[i] != c && t[i] != '\n') { if (c == '"' && t[i] == '\\' && i + 1 < n && t[i + 1] != '\n') i++; i++; }
            if (i < n && t[i] == c) i++;
            axc_emit(t, s, i, CL_STRING, line, cb); continue;
        }
        if (c == '|' && !inasm) {
            int s = i; i++; while (i < n && t[i] != '|' && t[i] != '\n') i++; if (i < n && t[i] == '|') i++;
            axc_emit(t, s, i, CL_MCODE, line, cb); continue;
        }
        if (c == '[' && i + 1 < n && t[i + 1] == '{' && !inasm) {
            int s = i, l0 = line; i += 2;
            while (i + 1 < n && !(t[i] == '}' && t[i + 1] == ']')) { if (t[i] == '\n') line++; i++; }
            i += 2; if (i > n) i = n;
            axc_emit(t, s, i, CL_STRING, l0, cb); continue;
        }
        if (inasm && c == '$' && i + 1 < n && axc_isids(t[i + 1])) {
            int s = i; i++; while (i < n && axc_isid(t[i])) i++;
            axc_emit(t, s, i, CL_VAR, line, cb); continue;
        }
        if (c >= '0' && c <= '9') {
            int s = i; i++;
            while (i < n && (axc_isid(t[i]) || t[i] == '.')) i++;
            axc_emit(t, s, i, CL_NUMBER, line, cb); continue;
        }
        if (axc_isids(c) || (inasm && (c == '.' || c == '@'))) {
            int s = i, len, cls = CL_NONE;
            i++; while (i < n && (axc_isid(t[i]) || (inasm && (t[i] == '.' || t[i] == '@')))) i++;
            len = i - s;
            if (inasm) {
                int k;
                for (k = 0; ax_asm_items[k].name; k++) if (axc_eq(t, s, len, ax_asm_items[k].name, 1)) { cls = CL_ASMOP; break; }
                if (!cls) for (k = 0; ax_asm_regs[k]; k++) if (axc_eq(t, s, len, ax_asm_regs[k], 1)) { cls = CL_REG; break; }
                if (!cls && i < n && t[i] == ':') cls = CL_LABEL;
            } else if (axc_eq(t, s, len, "in", 0) && i + 1 < n && (t[i] == ':' || t[i] == '.') && axc_isids(t[i + 1])) {
                int e = i + 1; while (e < n && axc_isid(t[e])) e++;         /* in:xxx ทั้งก้อน */
                { char nm[32]; int z, pk, q2; for (z = 0; z < 31 && i + 1 + z < e; z++) nm[z] = (char)t[i + 1 + z]; nm[z] = 0;
                  pk = ax_pk_find(nm, (unsigned)z);
                  if (pk >= 0) for (q2 = 0; q2 < ax_nal; q2++) if (ax_al[q2].pk == pk) { act[pk] = 1; any = 1; break; } }
                axc_emit(t, s, e, CL_MODULE, line, cb); i = e; continue;
            } else if (axc_in_list(t, s, len, ax_kw_list, 0)) {
                cls = CL_KEYWORD;
                if (axc_eq(t, s, len, "asm64x", 0)) pending = 1;
            } else {
                int k;
                if (any) for (k = 0; k < ax_nal; k++) if (act[ax_al[k].pk] && axc_eq(t, s, len, ax_al[k].from, 0)) {   /* คำของธีม (in:helloween ...) : สีเหมือนคำที่มันแทน */
                    int j, kw = 0; for (j = 0; ax_kw_list[j]; j++) { const char *a = ax_al[k].to, *b = ax_kw_list[j]; while (*a && *a == *b) { a++; b++; } if (!*a && !*b) { kw = 1; break; } }
                    cls = kw ? CL_KEYWORD : CL_BUILTIN; break; }
                if (cls) { }
                else if (axc_in_list(t, s, len, ax_cmd_list, 0)) cls = CL_BUILTIN;
                else for (k = 0; ax_builtins[k].name; k++) if (axc_eq(t, s, len, ax_builtins[k].name, 0)) { cls = CL_BUILTIN; break; }
            }
            if (cls) axc_emit(t, s, i, cls, line, cb);
            continue;
        }
        if (pending) {
            if (c == '{') { inasm = 1; depth = 1; pending = 0; i++; continue; }
            if (c != ':' && c != ' ' && c != '\t' && c != '\r') pending = 0;
        }
        if (inasm) { if (c == '{') depth++; else if (c == '}') { depth--; if (depth == 0) inasm = 0; } }
        i++;
    }
}
#endif
