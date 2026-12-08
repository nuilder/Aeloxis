/* ตัวตรวจแบบ command line (ไว้ทดสอบ axlex/axparse/axsema บน Linux)  axcheck file.axis [caret_line]  */
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include "axsema.h"
static char buf[2000000];
static int pk_read_file(const char *name, unsigned char *b, unsigned cap) {          /* inc/NAME.bin ใต้โฟลเดอร์ $AX_INC (ค่าเริ่มต้น ./inc) */
    char p[400]; FILE *f; size_t n; const char *d = getenv("AX_INC");
    snprintf(p, sizeof p, "%s/%s.bin", d ? d : "inc", name);
    f = fopen(p, "rb"); if (!f) return -1; n = fread(b, 1, cap, f); fclose(f); return (int)n;
}
static char ld_dir[400];
static int ld_read_file(const char *rel, char *b, unsigned cap) {          /* load("path") : สัมพันธ์กับโฟลเดอร์ของไฟล์ที่ตรวจ */
    char p[800]; FILE *f; size_t n; int i;
    (void)i;
    snprintf(p, sizeof p, "%s%s", (rel[0] == '/' || rel[0] == '\\\\' || rel[1] == ':') ? "" : ld_dir, rel);
    f = fopen(p, "rb"); if (!f) return -1; n = fread(b, 1, cap, f); fclose(f); return (int)n;
}
int main(int argc, char **argv) {
    ax_pk_read = pk_read_file; FILE *f; size_t n; int i, line = argc > 2 ? atoi(argv[2]) : 100000000;
    if (argc == 3 && !strcmp(argv[1], "--mainctx")) {          /* axcheck --mainctx "line" : ทดสอบ popup ของ main:pre:... */
        char rel[200]; unsigned ws; int inp;
        if (!ax_main_ctx(argv[2], (unsigned)strlen(argv[2]), rel, sizeof rel, &ws, &inp)) { printf("none\n"); return 0; }
        printf("rel=%s word=%s inparen=%d\n", rel, argv[2] + ws, inp); return 0;
    }
    if (argc == 4 && !strcmp(argv[1], "--optctx")) {          /* axcheck --optctx PKG "line" : ทดสอบ popup ของค่า ' ' */
        unsigned cs, cl, ws, k; int ai = 0, j = ax_pk_find(argv[2], (unsigned)strlen(argv[2]));
        if (j >= 0) ax_pk_active[j] = 1;
        if (!ax_opt_ctx(argv[3], (unsigned)strlen(argv[3]), &cs, &cl, &ws, &ai)) { printf("none\n"); return 0; }
        printf("cmd=%.*s arg=%d word=%s opts:", (int)cl, argv[3] + cs, ai, argv[3] + ws);
        for (k = 0; k < (unsigned)ax_nopt; k++) if (!ax_opt[k].range && !strncmp(ax_opt[k].cmd, argv[3] + cs, cl) && !ax_opt[k].cmd[cl]) printf(" %s", ax_opt[k].word);
        printf("\n"); return 0;
    }
    if (argc < 2 || !(f = fopen(argv[1], "rb"))) { fprintf(stderr, "usage: axcheck file [caret_line]\n"); return 2; }
    n = fread(buf, 1, sizeof buf - 1, f); fclose(f); buf[n] = 0;
    { const char *a = argv[1]; int k, last = 0; for (k = 0; a[k] && k < 390; k++) if (a[k] == '/' || a[k] == '\\') last = k + 1; memcpy(ld_dir, a, last); ld_dir[last] = 0; ax_ld_read = ld_read_file; }
    int errs = ax_run(buf, (unsigned)n, line);
    for (i = 0; i < ax_ndiag; i++) printf("%s line %d: %s\n", ax_diag[i].severity ? "warning" : "error", ax_diag[i].line, ax_diag[i].msg);
    if (argc > 2) for (i = 0; i < ax_nvars; i++) {
        char nm[64]; unsigned l = ax_tok[ax_vars[i].tok].len; memcpy(nm, ax_src + ax_tok[ax_vars[i].tok].start, l); nm[l] = 0;
        printf("var %s flags=%d state=%d\n", nm, ax_vars[i].flags, ax_vars[i].state);
    }
    return errs ? 1 : 0;
}
