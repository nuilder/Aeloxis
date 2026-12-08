/* ทดสอบ core เปล่า ๆ (aeloxis_core.o) ที่เรียกเป็นฟังก์ชัน C   gcc -fsanitize=address
   apitest sysv|ms OUTDIR file...   : แปลทีละไฟล์ไปข้างหน้า แล้วย้อนหลัง (ทดสอบเรียกซ้ำ) เขียนผลของรอบย้อนหลังไว้ OUTDIR/<i>.{out,err,rc}
   apitest selftest                 : ทดสอบบัฟเฟอร์เล็ก/ซอร์สไม่มี 0 ปิดท้าย/ผนังป้องกันท้ายบัฟเฟอร์ */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "../include/aeloxis_core.h"
extern int aeloxis_compile(AeloxisBlock *);
extern int aeloxis_compile_ms(AeloxisBlock *);
typedef int (*fn_t)(AeloxisBlock *);
typedef int __attribute__((ms_abi)) (*msfn_t)(AeloxisBlock *);
static fn_t sysv = aeloxis_compile;
static msfn_t ms = (msfn_t)aeloxis_compile_ms;
static int use_ms;
static int call(AeloxisBlock *b) { return use_ms ? ms(b) : sysv(b); }

#define OUTCAP (1 << 26)
#define ERRCAP 4096
#define GUARD 64
static unsigned char *outb, *errb;
static char *slurp(const char *p, size_t *n) {
    FILE *f = fopen(p, "rb"); char *s; if (!f) return 0;
    fseek(f, 0, SEEK_END); *n = (size_t)ftell(f); fseek(f, 0, SEEK_SET);
    s = malloc(*n ? *n : 1); if (*n && fread(s, 1, *n, f) != *n) { fclose(f); return 0; } fclose(f); return s;   /* ไม่มี '\0' ปิดท้ายโดยตั้งใจ */
}
static int run1(const char *src, size_t n, size_t outcap, size_t errcap, AeloxisBlock *b) {
    memset(outb + outcap, 0xA5, GUARD); memset(errb + errcap, 0xA5, GUARD);       /* ผนังหลังบัฟเฟอร์ */
    memset(b, 0, sizeof *b);
    b->src = src; b->src_len = n; b->out = outb; b->out_cap = outcap; b->err = errb; b->err_cap = errcap; b->mode = 1;
    int st = call(b);
    static unsigned char *pk; static size_t pkn;                                  /* status 3 = ต้องการแพ็กเกจ inc/NAME.bin : โหลดแล้วเรียกใหม่ */
    for (int round = 0; st == 3 && round < 32; round++) {
        char nm[64], path[128]; size_t zn; char *z;
        snprintf(nm, sizeof nm, "%.40s", (char *)errb + 9); nm[strcspn(nm, "\n")] = 0;
        snprintf(path, sizeof path, "inc/%s.bin", nm); z = slurp(path, &zn); if (!z) { fprintf(stderr, "package %s missing\n", nm); exit(9); }
        pk = realloc(pk, pkn + 8 + zn); *(unsigned long long *)(pk + pkn) = zn; memcpy(pk + pkn + 8, z, zn); pkn += 8 + zn; free(z);
        b->inc = pk; b->inc_len = pkn; b->err_len = 0; st = call(b);
    }
    pkn = 0;
    for (int i = 0; i < GUARD; i++) if (outb[outcap + i] != 0xA5 || errb[errcap + i] != 0xA5) { fprintf(stderr, "GUARD OVERWRITTEN\n"); exit(9); }
    return st;
}
int main(int argc, char **argv) {
    outb = malloc(OUTCAP + GUARD); errb = malloc(ERRCAP + GUARD);
    if (argc >= 2 && !strcmp(argv[1], "selftest")) {
        AeloxisBlock b; int bad = 0, st; const char *ok = "pub a = 1\npub b = a + 2\n";
        for (int m = 0; m < 2; m++) {
            use_ms = m;
            st = run1(ok, strlen(ok), OUTCAP, ERRCAP, &b); if (st != 0 || b.out_len < 50 || b.err_len != 0) { printf("FAIL ok-run abi=%d st=%d\n", m, st); bad++; }
            size_t full = b.out_len;
            for (size_t cap = 0; cap < full; cap += (cap < 64 ? 1 : 37)) {                 /* ทุกขนาดบัฟเฟอร์เล็กกว่าผลลัพธ์ต้องจบด้วย status 2 ไม่ทะลุ */
                st = run1(ok, strlen(ok), cap, ERRCAP, &b);
                if (st != 2 || strstr((char *)errb, "output too large") == 0 || b.out_len > cap) { printf("FAIL small-out cap=%zu st=%d\n", cap, st); bad++; break; }
            }
            st = run1("pub a = 1\npub a = 2\n", 20, OUTCAP, ERRCAP, &b);
            if (st != 1 || !strstr((char *)errb, "already declared") || errb[b.err_len] != 0) { printf("FAIL error-run\n"); bad++; }
            for (size_t cap = 0; cap < 80; cap++) {                                         /* บัฟเฟอร์ error เล็ก: ตัดข้อความ ไม่ทะลุ ปิดท้าย 0 */
                st = run1("pub a = 1\npub a = 2\n", 20, OUTCAP, cap, &b);
                if (st != 1 || (cap && b.err_len > cap - 1) || (cap && errb[b.err_len] != 0)) { printf("FAIL small-err cap=%zu\n", cap); bad++; break; }
            }
            st = run1("", 0, OUTCAP, ERRCAP, &b); if (st != 0) { printf("FAIL empty src st=%d\n", st); bad++; }
            { char *big = malloc(5000000); memset(big, '\n', 5000000);                       /* ซอร์สเกิน 4 MB */
              st = run1(big, 5000000, OUTCAP, ERRCAP, &b); free(big);
              if (st != 2 || !strstr((char *)errb, "too large")) { printf("FAIL huge src st=%d\n", st); bad++; } }
            { char *ex = malloc(strlen(ok)); memcpy(ex, ok, strlen(ok));                     /* ซอร์สพอดีขนาด ไม่มี 0 ปิดท้าย (ASAN จับถ้าอ่านเกิน) */
              st = run1(ex, strlen(ok), OUTCAP, ERRCAP, &b); free(ex); if (st != 0) { printf("FAIL exact src st=%d\n", st); bad++; } }
        }
        printf("selftest failures: %d\n", bad); return bad != 0;
    }
    if (argc < 4) return 2;
    use_ms = !strcmp(argv[1], "ms");
    int nf = argc - 3; char **srcs = calloc(nf, sizeof *srcs); size_t *lens = calloc(nf, sizeof *lens);
    for (int i = 0; i < nf; i++) { srcs[i] = slurp(argv[3 + i], &lens[i]); if (!srcs[i]) { fprintf(stderr, "cannot read %s\n", argv[3 + i]); return 2; } }
    AeloxisBlock b; int mismatch = 0;
    static unsigned char *firstout; static int *firstst; firstout = malloc((size_t)nf * 1); firstst = calloc(nf, sizeof(int));
    unsigned long long *firstlen = calloc(nf, sizeof(unsigned long long));
    for (int i = 0; i < nf; i++) { firstst[i] = run1(srcs[i], lens[i], OUTCAP, ERRCAP, &b); firstlen[i] = b.out_len; }
    for (int i = nf - 1; i >= 0; i--) {
        char path[512]; FILE *f;
        int st = run1(srcs[i], lens[i], OUTCAP, ERRCAP, &b);
        if (st != firstst[i] || b.out_len != firstlen[i]) { mismatch++; fprintf(stderr, "REENTRANCY MISMATCH on file %d\n", i); }
        snprintf(path, sizeof path, "%s/%d.out", argv[2], i); f = fopen(path, "wb"); fwrite(outb, 1, b.out_len, f); fclose(f);
        snprintf(path, sizeof path, "%s/%d.err", argv[2], i); f = fopen(path, "wb"); fwrite(errb, 1, b.err_len, f); fclose(f);
        snprintf(path, sizeof path, "%s/%d.rc", argv[2], i); f = fopen(path, "wb"); fprintf(f, "%d", st ? 1 : 0); fclose(f);
    }
    return mismatch != 0;
}
