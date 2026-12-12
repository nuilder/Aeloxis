/* aeloxis-setup  -  installer for Linux with a window (Xlib, no other library) and a text mode.
 *
 *   ./aeloxis-setup                 window (needs DISPLAY); falls back to text mode when there is no display
 *   ./aeloxis-setup --text          text mode, asks questions        --yes  = no questions
 *   ./aeloxis-setup --prefix DIR    install folder (default ~/.local/share/aeloxis)
 *   ./aeloxis-setup --no-ide --no-links --no-desktop     leave a part out
 *   ./aeloxis-setup --uninstall     remove what a previous setup installed (also: <install folder>/aeloxis-uninstall)
 *
 * It installs the package that sits next to it (linux/ include/ inc/ examples/ docs/ LICENSE).  Nothing needs root.
 * The install is built in a staging folder first and moved into place at the end; any error or Cancel removes the staging
 * folder and leaves the old install as it was.  An existing folder is only replaced when it carries the marker file
 * .aeloxis-install (written by this setup) - a folder of yours without it is refused, never deleted.
 *
 * Build:  gcc -O2 -o aeloxis-setup c/linux/aeloxis-setup.c -lX11        (c/linux/build.sh does it)
 */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <errno.h>
#include <dirent.h>
#include <fcntl.h>
#include <limits.h>
#include <signal.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/keysym.h>

#define VERSION "1.0.2"
#define MARKER ".aeloxis-install"
#define MANIFEST ".aeloxis-links"

/* ------------------------------------------------------------------ options */
static char PREFIX[PATH_MAX], SRC[PATH_MAX], HOMEDIR[PATH_MAX];
static int OPT_IDE = 1, OPT_LINKS = 1, OPT_DESKTOP = 1, HAVE_IDE = 0;
static int ABORT = 0;                                   /* set by Cancel / Esc while copying */
static char ERRMSG[600];
static void (*PROGRESS)(int pct, const char *what) = 0;

static void seterr(const char *fmt, const char *a, const char *b) { snprintf(ERRMSG, sizeof ERRMSG, fmt, a ? a : "", b ? b : strerror(errno)); }
static int is_dir(const char *p) { struct stat s; return stat(p, &s) == 0 && S_ISDIR(s.st_mode); }
static int exists(const char *p) { struct stat s; return lstat(p, &s) == 0; }
static int mkdirs(const char *p, mode_t m) {
    char t[PATH_MAX]; size_t i; snprintf(t, sizeof t, "%s", p);
    for (i = 1; t[i]; i++) if (t[i] == '/') { t[i] = 0; if (mkdir(t, m) != 0 && errno != EEXIST) return -1; t[i] = '/'; }
    if (mkdir(t, m) != 0 && errno != EEXIST) return -1;
    return 0;
}

/* ------------------------------------------------------------------ copy */
static long COUNT_TOTAL, COUNT_DONE;
static void walk_count(const char *p) {
    struct stat s; DIR *d; struct dirent *e; char c[PATH_MAX];
    if (lstat(p, &s) != 0) return;
    if (!S_ISDIR(s.st_mode)) { COUNT_TOTAL++; return; }
    if (!(d = opendir(p))) return;
    while ((e = readdir(d))) { if (!strcmp(e->d_name, ".") || !strcmp(e->d_name, "..")) continue; snprintf(c, sizeof c, "%s/%s", p, e->d_name); walk_count(c); }
    closedir(d);
}
static int copy_file(const char *from, const char *to, mode_t mode) {
    int a = open(from, O_RDONLY), b; char buf[65536]; ssize_t n;
    if (a < 0) { seterr("cannot read %s: %s", from, 0); return -1; }
    b = open(to, O_WRONLY | O_CREAT | O_TRUNC, mode & 0777);
    if (b < 0) { seterr("cannot write %s: %s", to, 0); close(a); return -1; }
    while ((n = read(a, buf, sizeof buf)) > 0) if (write(b, buf, (size_t)n) != n) { seterr("write failed on %s: %s", to, 0); close(a); close(b); return -1; }
    close(a); if (close(b) != 0) { seterr("write failed on %s: %s", to, 0); return -1; }
    chmod(to, mode & 0777);
    return n < 0 ? -1 : 0;
}
static int copy_tree(const char *from, const char *to) {
    struct stat s; DIR *d; struct dirent *e; char f[PATH_MAX], t[PATH_MAX];
    if (ABORT) { snprintf(ERRMSG, sizeof ERRMSG, "cancelled"); return -1; }
    if (lstat(from, &s) != 0) { seterr("cannot read %s: %s", from, 0); return -1; }
    if (S_ISLNK(s.st_mode)) {
        char l[PATH_MAX]; ssize_t n = readlink(from, l, sizeof l - 1); if (n < 0) return -1; l[n] = 0;
        if (symlink(l, to) != 0) { seterr("cannot link %s: %s", to, 0); return -1; }
    } else if (S_ISDIR(s.st_mode)) {
        if (mkdir(to, 0755) != 0 && errno != EEXIST) { seterr("cannot create %s: %s", to, 0); return -1; }
        if (!(d = opendir(from))) { seterr("cannot read %s: %s", from, 0); return -1; }
        while ((e = readdir(d))) {
            if (!strcmp(e->d_name, ".") || !strcmp(e->d_name, "..")) continue;
            snprintf(f, sizeof f, "%s/%s", from, e->d_name); snprintf(t, sizeof t, "%s/%s", to, e->d_name);
            if (copy_tree(f, t) != 0) { closedir(d); return -1; }
        }
        closedir(d); return 0;
    } else {
        if (copy_file(from, to, s.st_mode) != 0) return -1;
    }
    COUNT_DONE++;
    if (PROGRESS) PROGRESS((int)(COUNT_TOTAL ? COUNT_DONE * 90 / COUNT_TOTAL : 90), from);
    return 0;
}
static void rm_tree(const char *p) {
    struct stat s; DIR *d; struct dirent *e; char c[PATH_MAX];
    if (lstat(p, &s) != 0) return;
    if (S_ISDIR(s.st_mode)) {
        if ((d = opendir(p))) { while ((e = readdir(d))) { if (!strcmp(e->d_name, ".") || !strcmp(e->d_name, "..")) continue; snprintf(c, sizeof c, "%s/%s", p, e->d_name); rm_tree(c); } closedir(d); }
        rmdir(p);
    } else unlink(p);
}

/* ------------------------------------------------------------------ install / uninstall */
static void self_exe(char *out, size_t n) { ssize_t k = readlink("/proc/self/exe", out, n - 1); if (k < 0) k = 0; out[k] = 0; }
static void find_source(void) {
    char exe[PATH_MAX], *s; self_exe(exe, sizeof exe); if ((s = strrchr(exe, '/'))) *s = 0;
    snprintf(SRC, sizeof SRC, "%s", exe);                           /* the setup sits in the package folder (or in its linux/) */
    { char t[PATH_MAX + 20]; snprintf(t, sizeof t, "%s/linux/fasmg", SRC);
      if (!exists(t)) { snprintf(SRC, sizeof SRC, "%s/..", exe); snprintf(t, sizeof t, "%s/linux/fasmg", SRC); if (!exists(t)) SRC[0] = 0; } }
    if (SRC[0]) { char *r = realpath(SRC, 0); if (r) { snprintf(SRC, sizeof SRC, "%s", r); free(r); } }
    { char t[PATH_MAX + 30]; snprintf(t, sizeof t, "%s/linux/aeloxis-ide", SRC); HAVE_IDE = SRC[0] && exists(t); }
}
static void path_join(char *o, size_t n, const char *a, const char *b) { snprintf(o, n, "%s/%s", a, b); }
static void make_link(const char *target, const char *link, FILE *manifest) {
    unlink(link);
    if (symlink(target, link) == 0 && manifest) fprintf(manifest, "%s\n", link);
}
static int stage_and_install(void) {
    char stage[PATH_MAX + 40], old[PATH_MAX + 40], t[PATH_MAX + 64], f[PATH_MAX + 64], parent[PATH_MAX], *s;
    static const char *const ITEMS[] = { "linux", "include", "inc", "examples", "docs", "LICENSE" };
    unsigned i; int had_old = 0;
    ERRMSG[0] = 0;
    if (!SRC[0]) { snprintf(ERRMSG, sizeof ERRMSG, "this setup must sit next to the Aeloxis package (the linux/ folder with fasmg was not found)"); return -1; }
    if (!PREFIX[0] || PREFIX[0] != '/') { snprintf(ERRMSG, sizeof ERRMSG, "the install folder must be a full path (starting with /)"); return -1; }
    if (!strcmp(PREFIX, "/") || !strcmp(PREFIX, HOMEDIR)) { snprintf(ERRMSG, sizeof ERRMSG, "refusing to install into %s itself - choose a folder of its own", PREFIX); return -1; }
    if (!strncmp(PREFIX, SRC, strlen(SRC)) && (PREFIX[strlen(SRC)] == 0 || PREFIX[strlen(SRC)] == '/')) { snprintf(ERRMSG, sizeof ERRMSG, "the install folder cannot be inside the package folder"); return -1; }
    snprintf(parent, sizeof parent, "%s", PREFIX); if ((s = strrchr(parent, '/')) && s != parent) *s = 0; else strcpy(parent, "/");
    if (exists(PREFIX)) {
        path_join(t, sizeof t, PREFIX, MARKER);
        if (!is_dir(PREFIX)) { snprintf(ERRMSG, sizeof ERRMSG, "%s exists and is not a folder", PREFIX); return -1; }
        if (!exists(t)) {                                                       /* not ours: only an empty folder may be used */
            DIR *d = opendir(PREFIX); struct dirent *e; int n = 0;
            if (d) { while ((e = readdir(d))) if (strcmp(e->d_name, ".") && strcmp(e->d_name, "..")) n++; closedir(d); }
            if (n) { snprintf(ERRMSG, sizeof ERRMSG, "%s already has files that are not an Aeloxis install - setup will not touch it. Choose another folder.", PREFIX); return -1; }
        } else had_old = 1;
    }
    if (mkdirs(parent, 0755) != 0) { seterr("cannot create %s: %s", parent, 0); return -1; }
    snprintf(stage, sizeof stage, "%s.new.%d", PREFIX, (int)getpid()); rm_tree(stage);
    if (mkdir(stage, 0755) != 0) { seterr("cannot create %s: %s", stage, 0); return -1; }
    COUNT_TOTAL = 1; COUNT_DONE = 0;
    for (i = 0; i < sizeof ITEMS / sizeof *ITEMS; i++) { path_join(f, sizeof f, SRC, ITEMS[i]); walk_count(f); }
    for (i = 0; i < sizeof ITEMS / sizeof *ITEMS; i++) {
        path_join(f, sizeof f, SRC, ITEMS[i]); if (!exists(f)) continue;
        path_join(t, sizeof t, stage, ITEMS[i]);
        if (copy_tree(f, t) != 0) { rm_tree(stage); return -1; }
    }
    if (!OPT_IDE) { path_join(t, sizeof t, stage, "linux/aeloxis-ide"); unlink(t); }
    /* the same program is the uninstaller (it has no payload, it only reads the manifest) */
    { char exe[PATH_MAX]; self_exe(exe, sizeof exe); path_join(t, sizeof t, stage, "aeloxis-uninstall");
      if (copy_file(exe, t, 0755) != 0) { rm_tree(stage); return -1; } }
    path_join(t, sizeof t, stage, MARKER);
    { FILE *m = fopen(t, "w"); if (!m) { seterr("cannot write %s: %s", t, 0); rm_tree(stage); return -1; } fprintf(m, "Aeloxis %s\n", VERSION); fclose(m); }
    if (PROGRESS) PROGRESS(92, "moving into place");
    if (ABORT) { snprintf(ERRMSG, sizeof ERRMSG, "cancelled"); rm_tree(stage); return -1; }
    if (had_old) {                                                              /* old install -> .old, new -> place, delete .old */
        snprintf(old, sizeof old, "%s.old.%d", PREFIX, (int)getpid());
        if (rename(PREFIX, old) != 0) { seterr("cannot replace %s: %s", PREFIX, 0); rm_tree(stage); return -1; }
        if (rename(stage, PREFIX) != 0) { seterr("cannot move the new install into place: %s%s", 0, 0); rename(old, PREFIX); rm_tree(stage); return -1; }
        rm_tree(old);
    } else {
        if (exists(PREFIX)) rmdir(PREFIX);
        if (rename(stage, PREFIX) != 0) { seterr("cannot move the new install into place: %s%s", 0, 0); rm_tree(stage); return -1; }
    }
    /* links + launcher (after the move, so a failure before it leaves the old install and old links alone) */
    if (PROGRESS) PROGRESS(96, "links");
    path_join(t, sizeof t, PREFIX, MANIFEST);
    {
        FILE *m = fopen(t, "w"); char bin[PATH_MAX], tg[PATH_MAX + 40], ln[PATH_MAX + 40];
        snprintf(bin, sizeof bin, "%s/.local/bin", HOMEDIR);
        if (OPT_LINKS) {
            mkdirs(bin, 0755);
            snprintf(tg, sizeof tg, "%s/linux/build.sh", PREFIX); snprintf(ln, sizeof ln, "%s/aeloxis-build", bin); make_link(tg, ln, m);
            snprintf(tg, sizeof tg, "%s/linux/aeloxisc", PREFIX); snprintf(ln, sizeof ln, "%s/aeloxisc", bin); make_link(tg, ln, m);
            if (OPT_IDE && HAVE_IDE) { snprintf(tg, sizeof tg, "%s/linux/aeloxis-ide", PREFIX); snprintf(ln, sizeof ln, "%s/aeloxis-ide", bin); make_link(tg, ln, m); }
            snprintf(tg, sizeof tg, "%s/aeloxis-uninstall", PREFIX); snprintf(ln, sizeof ln, "%s/aeloxis-uninstall", bin); make_link(tg, ln, m);
        }
        if (OPT_DESKTOP && OPT_IDE && HAVE_IDE) {
            char apps[PATH_MAX]; FILE *dsk; snprintf(apps, sizeof apps, "%s/.local/share/applications", HOMEDIR); mkdirs(apps, 0755);
            snprintf(ln, sizeof ln, "%s/aeloxis-ide.desktop", apps);
            if ((dsk = fopen(ln, "w"))) {
                fprintf(dsk, "[Desktop Entry]\nType=Application\nName=Aeloxis IDE\nComment=Aeloxis editor (terminal) - build and run .axis programs\nExec=%s/linux/aeloxis-ide\nTerminal=true\nCategories=Development;IDE;\n", PREFIX);
                fclose(dsk); if (m) fprintf(m, "%s\n", ln);
            }
        }
        if (m) fclose(m);
    }
    if (PROGRESS) PROGRESS(100, "done");
    return 0;
}
static int uninstall(const char *prefix, char *report, size_t rn) {
    char t[PATH_MAX + 64], line[PATH_MAX + 8]; FILE *m; int n = 0;
    path_join(t, sizeof t, prefix, MARKER);
    if (!exists(t)) { snprintf(report, rn, "%s is not an Aeloxis install made by this setup (no %s file) - nothing was removed.", prefix, MARKER); return -1; }
    path_join(t, sizeof t, prefix, MANIFEST);
    if ((m = fopen(t, "r"))) {
        while (fgets(line, sizeof line, m)) {
            size_t l = strlen(line); char target[PATH_MAX]; ssize_t k;
            while (l && (line[l - 1] == '\n' || line[l - 1] == '\r')) line[--l] = 0;
            if (!l) continue;
            k = readlink(line, target, sizeof target - 1);
            if (k >= 0) { target[k] = 0; if (strncmp(target, prefix, strlen(prefix)) == 0) { unlink(line); n++; } }       /* only links that still point into the install */
            else if (strstr(line, ".desktop")) { FILE *d = fopen(line, "r"); char b[1024]; int mine = 0; if (d) { while (fgets(b, sizeof b, d)) if (!strncmp(b, "Exec=", 5) && strstr(b, prefix)) mine = 1; fclose(d); } if (mine) { unlink(line); n++; } }
        }
        fclose(m);
    }
    rm_tree(prefix);
    snprintf(report, rn, "Aeloxis was removed from %s (%d link/launcher entries removed).", prefix, n);
    return 0;
}

/* ------------------------------------------------------------------ text mode */
static void text_progress(int pct, const char *what) { (void)what; static int last = -10; if (pct - last >= 10 || pct == 100) { printf("  %3d%%\n", pct); fflush(stdout); last = pct; } }
static int yesno(const char *q, int def, int yes) {
    char b[16]; if (yes) return def;
    printf("%s [%c] ", q, def ? 'Y' : 'N'); fflush(stdout);
    if (!fgets(b, sizeof b, stdin)) return def;
    return b[0] == 'y' || b[0] == 'Y' ? 1 : (b[0] == 'n' || b[0] == 'N') ? 0 : def;
}
static int run_text(int yes) {
    printf("Aeloxis %s setup\n", VERSION);
    if (!yes) {
        char b[PATH_MAX]; printf("Install folder [%s]: ", PREFIX); fflush(stdout);
        if (fgets(b, sizeof b, stdin)) { size_t l = strlen(b); while (l && (b[l - 1] == '\n' || b[l - 1] == '\r')) b[--l] = 0; if (l) snprintf(PREFIX, sizeof PREFIX, "%s", b); }
        if (HAVE_IDE) OPT_IDE = yesno("Install the terminal IDE (aeloxis-ide)?", OPT_IDE, yes);
        OPT_LINKS = yesno("Put aeloxis-build / aeloxisc / aeloxis-ide in ~/.local/bin?", OPT_LINKS, yes);
        if (OPT_IDE && HAVE_IDE) OPT_DESKTOP = yesno("Add an 'Aeloxis IDE' entry to the applications menu?", OPT_DESKTOP, yes);
    }
    PROGRESS = text_progress;
    if (stage_and_install() != 0) { fprintf(stderr, "Setup failed: %s\nNothing was changed.\n", ERRMSG); return 1; }
    printf("Installed to %s\n", PREFIX);
    if (OPT_LINKS) { const char *p = getenv("PATH"); char bin[PATH_MAX]; snprintf(bin, sizeof bin, "%s/.local/bin", HOMEDIR); if (!p || !strstr(p, bin)) printf("Add %s to your PATH to use the commands.\n", bin); }
    printf("Remove it again with:  %s/aeloxis-uninstall\n", PREFIX);
    return 0;
}

/* ------------------------------------------------------------------ window */
#define WIN_W 560
#define WIN_H 392
/* layout (also used by test/linux_setup_test.py) */
#define FIELD_X 24
#define FIELD_Y 176
#define FIELD_W 512
#define FIELD_H 28
#define CB_X 24
#define CB_Y0 224
#define CB_DY 28
#define BTN_W 110
#define BTN_H 32
#define BTN_Y 340
#define BTN1_X (WIN_W - 24 - BTN_W)                /* Install / Close */
#define BTN2_X (BTN1_X - 14 - BTN_W)               /* Cancel / Open IDE */

static Display *DPY; static Window WIN; static GC GCX; static XFontStruct *F_N, *F_B, *F_T;
static unsigned long C_BG, C_HEAD, C_HEADTX, C_TX, C_DIM, C_FIELD, C_LINE, C_ACC, C_ACCTX, C_BTN, C_BAR, C_ERR, C_OK;
static int PAGE = 0, FOCUS = 0, CURSOR, PCT = 0, DONE_OK = 0;
static char PROG_TEXT[200], FIELD[PATH_MAX];
static Atom WM_DELETE;

static unsigned long col(const char *n) { XColor c, e; if (XAllocNamedColor(DPY, DefaultColormap(DPY, DefaultScreen(DPY)), n, &c, &e)) return c.pixel; return BlackPixel(DPY, DefaultScreen(DPY)); }
static XFontStruct *font(const char *const *names) { int i; for (i = 0; names[i]; i++) { XFontStruct *f = XLoadQueryFont(DPY, names[i]); if (f) return f; } return 0; }
static void txt(int x, int y, XFontStruct *f, unsigned long c, const char *s) { XSetFont(DPY, GCX, f->fid); XSetForeground(DPY, GCX, c); XDrawString(DPY, WIN, GCX, x, y, s, (int)strlen(s)); }
static void rect(int x, int y, int w, int h, unsigned long fill, unsigned long line) {
    if (fill != (unsigned long)-1) { XSetForeground(DPY, GCX, fill); XFillRectangle(DPY, WIN, GCX, x, y, (unsigned)w, (unsigned)h); }
    if (line != (unsigned long)-1) { XSetForeground(DPY, GCX, line); XDrawRectangle(DPY, WIN, GCX, x, y, (unsigned)w - 1, (unsigned)h - 1); }
}
static void button(int x, const char *label, int primary, int focused) {
    int w = XTextWidth(F_B, label, (int)strlen(label));
    rect(x, BTN_Y, BTN_W, BTN_H, primary ? C_ACC : C_BTN, focused ? C_TX : C_LINE);
    txt(x + (BTN_W - w) / 2, BTN_Y + 21, F_B, primary ? C_ACCTX : C_TX, label);
}
static void checkbox(int i, const char *label, int on, int enabled, int focused) {
    int y = CB_Y0 + i * CB_DY;
    rect(CB_X, y, 18, 18, C_FIELD, focused ? C_TX : C_LINE);
    if (on && enabled) { XSetForeground(DPY, GCX, C_ACC); XFillRectangle(DPY, WIN, GCX, CB_X + 4, y + 4, 10, 10); }
    txt(CB_X + 28, y + 14, F_N, enabled ? C_TX : C_DIM, label);
}
static void draw(void) {
    char b[300]; int y;
    rect(0, 0, WIN_W, WIN_H, C_BG, (unsigned long)-1);
    rect(0, 0, WIN_W, 64, C_HEAD, (unsigned long)-1);
    txt(24, 30, F_T, C_HEADTX, "Aeloxis " VERSION);
    txt(24, 51, F_N, C_HEADTX, PAGE == 2 ? (DONE_OK ? "Setup finished" : "Setup stopped") : PAGE == 1 ? "Installing..." : "Setup for Linux");
    if (PAGE == 0) {
        txt(24, 92, F_N, C_TX, "Installs the Aeloxis compiler (assembly core), the assembler fasmg, the");
        txt(24, 110, F_N, C_TX, "package libraries, examples, the manual and the terminal IDE.");
        txt(24, 134, F_N, C_DIM, "No root needed. An old install in the same folder is replaced; a folder that");
        txt(24, 152, F_N, C_DIM, "is not an Aeloxis install is never touched.");
        rect(FIELD_X, FIELD_Y, FIELD_W, FIELD_H, C_FIELD, FOCUS == 0 ? C_TX : C_LINE);
        txt(FIELD_X, FIELD_Y - 6, F_N, C_DIM, "Install folder");
        txt(FIELD_X + 6, FIELD_Y + 19, F_N, C_TX, FIELD);
        if (FOCUS == 0) { int cx = FIELD_X + 6 + XTextWidth(F_N, FIELD, CURSOR); XSetForeground(DPY, GCX, C_TX); XDrawLine(DPY, WIN, GCX, cx, FIELD_Y + 5, cx, FIELD_Y + FIELD_H - 6); }
        checkbox(0, "Terminal IDE (aeloxis-ide)", OPT_IDE, HAVE_IDE, FOCUS == 1);
        checkbox(1, "Commands in ~/.local/bin (aeloxis-build, aeloxisc, aeloxis-ide)", OPT_LINKS, 1, FOCUS == 2);
        checkbox(2, "Entry in the applications menu", OPT_DESKTOP, HAVE_IDE && OPT_IDE, FOCUS == 3);
        if (!HAVE_IDE) txt(24, CB_Y0 + 3 * CB_DY + 14, F_N, C_DIM, "(this package has no IDE binary - build it with c/linux/build.sh)");
        button(BTN2_X, "Cancel", 0, FOCUS == 5);
        button(BTN1_X, "Install", 1, FOCUS == 4);
    } else if (PAGE == 1) {
        txt(24, 110, F_N, C_TX, "Copying files. Esc or Cancel stops and removes what was copied.");
        rect(24, 150, 512, 22, C_FIELD, C_LINE);
        XSetForeground(DPY, GCX, C_BAR); XFillRectangle(DPY, WIN, GCX, 25, 151, (unsigned)(510 * PCT / 100), 20);
        snprintf(b, sizeof b, "%d%%", PCT); txt(24, 196, F_B, C_TX, b);
        { int n = (int)strlen(PROG_TEXT), off = n > 70 ? n - 70 : 0; txt(24, 220, F_N, C_DIM, PROG_TEXT + off); }
        button(BTN1_X, "Cancel", 0, 1);
    } else {
        y = 100;
        if (DONE_OK) {
            const char *p = getenv("PATH"); char bin[PATH_MAX];
            snprintf(b, sizeof b, "Installed to %s", PREFIX); txt(24, y, F_B, C_OK, b); y += 28;
            if (OPT_LINKS) {
                snprintf(bin, sizeof bin, "%s/.local/bin", HOMEDIR);
                txt(24, y, F_N, C_TX, "Commands: aeloxis-build file.axis    aeloxis-ide file.axis"); y += 20;
                if (!p || !strstr(p, bin)) { snprintf(b, sizeof b, "Add %s to your PATH to use them.", bin); txt(24, y, F_N, C_ERR, b); y += 20; }
            }
            txt(24, y, F_N, C_DIM, "Uninstall:  aeloxis-uninstall"); y += 20;
            if (OPT_IDE && HAVE_IDE) { txt(24, y + 8, F_N, C_TX, "F5 builds and runs inside the IDE, F1 shows all keys."); }
            if (OPT_IDE && HAVE_IDE) button(BTN2_X, "Open IDE", 0, 0);
        } else {
            char *s = ERRMSG; txt(24, y, F_B, C_ERR, "Nothing was changed."); y += 28;
            while (*s) { int k = 0, last = -1; char ln[90]; while (s[k] && k < 80) { if (s[k] == ' ') last = k; k++; }
                if (s[k] && last > 0) k = last; memcpy(ln, s, (size_t)k); ln[k] = 0; txt(24, y, F_N, C_TX, ln); y += 18; s += k; while (*s == ' ') s++; }
        }
        button(BTN1_X, "Close", 1, 1);
    }
    XFlush(DPY);
}
static void ui_progress(int pct, const char *what) {
    XEvent ev;
    PCT = pct; snprintf(PROG_TEXT, sizeof PROG_TEXT, "%s", what);
    while (XPending(DPY)) {                                                     /* keep the window alive; Esc / Cancel stop the copy */
        XNextEvent(DPY, &ev);
        if (ev.type == KeyPress && XLookupKeysym(&ev.xkey, 0) == XK_Escape) ABORT = 1;
        else if (ev.type == ButtonPress && ev.xbutton.x >= BTN1_X && ev.xbutton.x < BTN1_X + BTN_W && ev.xbutton.y >= BTN_Y && ev.xbutton.y < BTN_Y + BTN_H) ABORT = 1;
        else if (ev.type == ClientMessage && (Atom)ev.xclient.data.l[0] == WM_DELETE) ABORT = 1;
    }
    draw();
}
static void launch_ide(void) {
    static const char *const T[] = { "x-terminal-emulator", "gnome-terminal", "konsole", "xfce4-terminal", "kitty", "alacritty", "xterm", 0 };
    char ide[PATH_MAX + 40]; int i; snprintf(ide, sizeof ide, "%s/linux/aeloxis-ide", PREFIX);
    for (i = 0; T[i]; i++) {
        pid_t p = fork();
        if (p == 0) {
            setsid(); close(0); close(1); close(2);
            if (!strcmp(T[i], "gnome-terminal")) execlp(T[i], T[i], "--", ide, (char *)0);
            else execlp(T[i], T[i], "-e", ide, (char *)0);
            _exit(127);
        }
        if (p > 0) { int st; usleep(300000); if (waitpid(p, &st, WNOHANG) == 0 || (WIFEXITED(st) && WEXITSTATUS(st) != 127)) return; }
    }
}
static void insert_char(char c) { size_t l = strlen(FIELD); if (l + 2 >= sizeof FIELD || c < 32) return; memmove(FIELD + CURSOR + 1, FIELD + CURSOR, l - (size_t)CURSOR + 1); FIELD[CURSOR++] = c; }
static void start_install(void) {
    PAGE = 1; PCT = 0; PROG_TEXT[0] = 0; ABORT = 0; PROGRESS = ui_progress; snprintf(PREFIX, sizeof PREFIX, "%s", FIELD);
    draw();
    DONE_OK = stage_and_install() == 0;
    PAGE = 2; FOCUS = 0; draw();
}
static void hit(int x, int y, int *quit) {
    int i;
    if (PAGE == 0) {
        if (x >= FIELD_X && x < FIELD_X + FIELD_W && y >= FIELD_Y && y < FIELD_Y + FIELD_H) { int k = 0; FOCUS = 0; x -= FIELD_X + 6; while (FIELD[k] && XTextWidth(F_N, FIELD, k + 1) - 3 < x) k++; CURSOR = k; }
        for (i = 0; i < 3; i++) if (x >= CB_X && x < CB_X + 400 && y >= CB_Y0 + i * CB_DY && y < CB_Y0 + i * CB_DY + 20) {
            FOCUS = i + 1;
            if (i == 0 && HAVE_IDE) OPT_IDE = !OPT_IDE; else if (i == 1) OPT_LINKS = !OPT_LINKS; else if (i == 2 && HAVE_IDE && OPT_IDE) OPT_DESKTOP = !OPT_DESKTOP;
        }
        if (y >= BTN_Y && y < BTN_Y + BTN_H) { if (x >= BTN1_X && x < BTN1_X + BTN_W) start_install(); else if (x >= BTN2_X && x < BTN2_X + BTN_W) *quit = 1; }
    } else if (PAGE == 2 && y >= BTN_Y && y < BTN_Y + BTN_H) {
        if (x >= BTN1_X && x < BTN1_X + BTN_W) *quit = 1;
        else if (DONE_OK && OPT_IDE && HAVE_IDE && x >= BTN2_X && x < BTN2_X + BTN_W) { launch_ide(); *quit = 1; }
    }
}
static int run_gui(void) {
    int scr, quit = 0; XEvent ev; XSizeHints sh; static const char *const NF[] = { "-*-helvetica-medium-r-normal--13-*-*-*-*-*-iso8859-1", "-*-lucida-medium-r-normal-sans-13-*", "-*-*-medium-r-normal--13-*-*-*-*-*-iso8859-1", "9x15", "fixed", 0 };
    static const char *const BF[] = { "-*-helvetica-bold-r-normal--13-*-*-*-*-*-iso8859-1", "-*-lucida-bold-r-normal-sans-13-*", "-*-*-bold-r-normal--13-*-*-*-*-*-iso8859-1", "9x15bold", "9x15", "fixed", 0 };
    static const char *const TF[] = { "-*-helvetica-bold-r-normal--20-*-*-*-*-*-iso8859-1", "-*-*-bold-r-normal--20-*-*-*-*-*-iso8859-1", "-*-helvetica-bold-r-normal--17-*-*-*-*-*-iso8859-1", "9x15bold", "fixed", 0 };
    DPY = XOpenDisplay(0); if (!DPY) return -1;
    scr = DefaultScreen(DPY);
    F_N = font(NF); F_B = font(BF); F_T = font(TF);
    if (!F_N) { XCloseDisplay(DPY); return -1; } if (!F_B) F_B = F_N; if (!F_T) F_T = F_B;
    C_BG = col("#f4f4f2"); C_HEAD = col("#1f2937"); C_HEADTX = col("#f9fafb"); C_TX = col("#111827"); C_DIM = col("#6b7280"); C_FIELD = col("#ffffff");
    C_LINE = col("#9ca3af"); C_ACC = col("#2563eb"); C_ACCTX = col("#ffffff"); C_BTN = col("#e5e7eb"); C_BAR = col("#2563eb"); C_ERR = col("#b91c1c"); C_OK = col("#15803d");
    WIN = XCreateSimpleWindow(DPY, RootWindow(DPY, scr), 100, 100, WIN_W, WIN_H, 0, 0, C_BG);
    XStoreName(DPY, WIN, "Aeloxis setup"); XSetIconName(DPY, WIN, "Aeloxis setup");
    memset(&sh, 0, sizeof sh); sh.flags = PMinSize | PMaxSize; sh.min_width = sh.max_width = WIN_W; sh.min_height = sh.max_height = WIN_H; XSetWMNormalHints(DPY, WIN, &sh);
    { XClassHint ch; ch.res_name = "aeloxis-setup"; ch.res_class = "AeloxisSetup"; XSetClassHint(DPY, WIN, &ch); }
    WM_DELETE = XInternAtom(DPY, "WM_DELETE_WINDOW", False); XSetWMProtocols(DPY, WIN, &WM_DELETE, 1);
    GCX = XCreateGC(DPY, WIN, 0, 0);
    XSelectInput(DPY, WIN, ExposureMask | KeyPressMask | ButtonPressMask | StructureNotifyMask);
    XMapWindow(DPY, WIN);
    snprintf(FIELD, sizeof FIELD, "%s", PREFIX); CURSOR = (int)strlen(FIELD);
    while (!quit) {
        XNextEvent(DPY, &ev);
        if (ev.type == Expose && ev.xexpose.count == 0) draw();
        else if (ev.type == ClientMessage && (Atom)ev.xclient.data.l[0] == WM_DELETE) quit = 1;
        else if (ev.type == ButtonPress && ev.xbutton.button == Button1) { hit(ev.xbutton.x, ev.xbutton.y, &quit); if (!quit) draw(); }
        else if (ev.type == KeyPress) {
            char b[16]; KeySym k; int n = XLookupString(&ev.xkey, b, sizeof b, &k, 0), i;
            if (PAGE == 0) {
                if (k == XK_Escape) quit = 1;
                else if (k == XK_Tab || k == XK_ISO_Left_Tab) { FOCUS = (FOCUS + ((ev.xkey.state & ShiftMask) ? 5 : 1)) % 6; }
                else if (k == XK_Return || k == XK_KP_Enter) { if (FOCUS == 5) quit = 1; else if (FOCUS >= 1 && FOCUS <= 3) goto toggle; else start_install(); }
                else if (FOCUS == 0) {
                    if (k == XK_BackSpace) { if (CURSOR > 0) { memmove(FIELD + CURSOR - 1, FIELD + CURSOR, strlen(FIELD + CURSOR) + 1); CURSOR--; } }
                    else if (k == XK_Delete) { if (FIELD[CURSOR]) memmove(FIELD + CURSOR, FIELD + CURSOR + 1, strlen(FIELD + CURSOR)); }
                    else if (k == XK_Left) { if (CURSOR > 0) CURSOR--; } else if (k == XK_Right) { if (FIELD[CURSOR]) CURSOR++; }
                    else if (k == XK_Home) CURSOR = 0; else if (k == XK_End) CURSOR = (int)strlen(FIELD);
                    else if ((ev.xkey.state & ControlMask) && (k == XK_u || k == XK_U)) { FIELD[0] = 0; CURSOR = 0; }
                    else for (i = 0; i < n; i++) insert_char(b[i]);
                } else if (k == ' ') {
                toggle:
                    if (FOCUS == 1 && HAVE_IDE) OPT_IDE = !OPT_IDE; else if (FOCUS == 2) OPT_LINKS = !OPT_LINKS; else if (FOCUS == 3 && HAVE_IDE && OPT_IDE) OPT_DESKTOP = !OPT_DESKTOP;
                }
                if (!quit) draw();
            } else if (PAGE == 2 && (k == XK_Return || k == XK_Escape || k == XK_KP_Enter)) quit = 1;
        }
    }
    XFreeGC(DPY, GCX); XCloseDisplay(DPY);
    return 0;
}

int main(int argc, char **argv) {
    int i, text = 0, gui = 0, yes = 0, un = 0; const char *h = getenv("HOME");
    snprintf(HOMEDIR, sizeof HOMEDIR, "%s", h && *h ? h : "/tmp");
    snprintf(PREFIX, sizeof PREFIX, "%s/.local/share/aeloxis", HOMEDIR);
    { char exe[PATH_MAX]; self_exe(exe, sizeof exe); { char *s = strrchr(exe, '/'); if (s && !strcmp(s + 1, "aeloxis-uninstall")) { un = 1; *s = 0; snprintf(PREFIX, sizeof PREFIX, "%s", exe); } } }
    for (i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--text")) text = 1; else if (!strcmp(argv[i], "--gui")) gui = 1; else if (!strcmp(argv[i], "--yes") || !strcmp(argv[i], "-y")) { yes = 1; text = 1; }
        else if (!strcmp(argv[i], "--uninstall")) un = 1;
        else if (!strcmp(argv[i], "--prefix") && i + 1 < argc) snprintf(PREFIX, sizeof PREFIX, "%s", argv[++i]);
        else if (!strcmp(argv[i], "--no-ide")) OPT_IDE = 0; else if (!strcmp(argv[i], "--no-links")) OPT_LINKS = 0; else if (!strcmp(argv[i], "--no-desktop")) OPT_DESKTOP = 0;
        else { fprintf(stderr, "usage: aeloxis-setup [--text] [--yes] [--prefix DIR] [--no-ide] [--no-links] [--no-desktop] [--uninstall]\n"); return 2; }
    }
    if (un) {
        char rep[PATH_MAX + 200]; int r;
        if (PREFIX[0] != '/') { fprintf(stderr, "the folder must be a full path\n"); return 2; }
        if (!yes && !gui && isatty(0)) { if (!yesno("Remove Aeloxis from this folder?", 0, 0)) return 1; printf("%s\n", PREFIX); }
        r = uninstall(PREFIX, rep, sizeof rep); printf("%s\n", rep); return r == 0 ? 0 : 1;
    }
    find_source();
    if (text || (!gui && !getenv("DISPLAY"))) return run_text(yes);
    if (run_gui() != 0) { fprintf(stderr, "no window could be opened (DISPLAY=%s) - text mode\n", getenv("DISPLAY") ? getenv("DISPLAY") : "");
        return run_text(yes); }
    return 0;
}
