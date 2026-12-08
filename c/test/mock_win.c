/* ตัวจำลอง Win32 บน Linux: ไฟล์ -> $SANDBOX/C/..., registry -> ในหน่วยความจำ (พิมพ์ตอนจบ) */
#ifndef AEL_NATIVE_TEST
#define AEL_NATIVE_TEST
#endif
#include "../winapi.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <dirent.h>
#include <sys/stat.h>
#include <stdint.h>

static const char *SB(void){ return getenv("SANDBOX"); }
static void mp(const char *w, char *out){  /* windows path -> sandbox path */
    char t[1200]; unsigned i,o=0; snprintf(t,sizeof t,"%s/",SB());
    o=strlen(t);
    for(i=0;w[i]&&o<1190;i++){ char c=w[i]; if(c==':'&&i==1) continue; t[o++]= (c=='\\')?'/':c; }
    t[o]=0; strcpy(out,t);
}
static int locked(const char*p){ const char*l=getenv("LOCKED"); return l&&*l&&strstr(p,l); }

DWORD GetModuleFileNameA(HANDLE h,char*b,DWORD n){ snprintf(b,n,"%s",getenv("SELF")); return strlen(b); }
HANDLE CreateFileA(const char*p,DWORD acc,DWORD sh,void*sa,DWORD disp,DWORD fl,HANDLE t){
    char q[1300]; mp(p,q);
    if(acc==0x00010000){ if(locked(q)) return INVALID_HANDLE; int fd=open(q,O_RDONLY); return fd<0?INVALID_HANDLE:(HANDLE)(intptr_t)(fd+1); }
    int f = (acc&GENERIC_WRITE)? (O_WRONLY|(disp==CREATE_ALWAYS?O_CREAT|O_TRUNC:0)) : O_RDONLY;
    if((acc&GENERIC_WRITE)&&getenv("FAILWRITE")&&strstr(q,getenv("FAILWRITE"))) return INVALID_HANDLE;
    int fd=open(q,f,0644); return fd<0?INVALID_HANDLE:(HANDLE)(intptr_t)(fd+1);
}
BOOL ReadFile(HANDLE h,void*b,DWORD n,DWORD*r,void*o){ ssize_t k=read((int)(intptr_t)h-1,b,n); if(k<0)return 0; *r=k; return 1; }
BOOL WriteFile(HANDLE h,const void*b,DWORD n,DWORD*w,void*o){ ssize_t k=write((int)(intptr_t)h-1,b,n); if(k<0)return 0; *w=k; return 1; }
BOOL CloseHandle(HANDLE h){ close((int)(intptr_t)h-1); return 1; }
DWORD GetFileSize(HANDLE h,DWORD*hi){ struct stat s; fstat((int)(intptr_t)h-1,&s); return s.st_size; }
static DWORD attrs(const char*q){ struct stat s,l; if(lstat(q,&l)) return INVALID_ATTR; DWORD a=0;
    if(S_ISLNK(l.st_mode)){ a|=ATTR_REPARSE; if(!stat(q,&s)&&S_ISDIR(s.st_mode)) a|=ATTR_DIR; return a; }
    if(S_ISDIR(l.st_mode)) a|=ATTR_DIR; else if(!(l.st_mode&0200)) a|=ATTR_RO; if(!a)a=0x80; return a; }
DWORD GetFileAttributesA(const char*p){ char q[1300]; mp(p,q); return attrs(q); }
BOOL CreateDirectoryA(const char*p,void*s){ char q[1300]; mp(p,q); return mkdir(q,0755)==0; }
BOOL RemoveDirectoryA(const char*p){ char q[1300]; mp(p,q); struct stat l; if(lstat(q,&l)) return 0; if(S_ISLNK(l.st_mode)) return unlink(q)==0; return rmdir(q)==0; }
BOOL DeleteFileA(const char*p){ char q[1300]; mp(p,q); if(locked(q)) return 0; return unlink(q)==0; }
BOOL SetFileAttributesA(const char*p,DWORD a){ char q[1300]; mp(p,q); chmod(q,0644); return 1; }
typedef struct { DIR*d; char dir[1300]; } FH;
HANDLE FindFirstFileA(const char*pat,WIN32_FIND_DATAA*fd){
    char q[1300]; mp(pat,q); unsigned n=strlen(q); if(n<2||q[n-1]!='*') return INVALID_HANDLE; q[n-1]=0;
    DIR*d=opendir(q); if(!d) return INVALID_HANDLE; FH*h=malloc(sizeof*h); h->d=d; strcpy(h->dir,q);
    if(!FindNextFileA(h,fd)){ closedir(d); free(h); return INVALID_HANDLE; } return h; }
BOOL FindNextFileA(HANDLE hh,WIN32_FIND_DATAA*fd){ FH*h=hh; struct dirent*e=readdir(h->d); if(!e) return 0;
    char q[1500]; snprintf(q,sizeof q,"%s%s",h->dir,e->d_name); fd->attr=attrs(q); snprintf(fd->name,260,"%s",e->d_name); return 1; }
BOOL FindClose(HANDLE hh){ FH*h=hh; closedir(h->d); free(h); return 1; }
BOOL CopyFileA(const char*a,const char*b,BOOL f){ char qa[1300],qb[1300]; mp(b,qb); if(getenv("FAILCOPY")&&strstr(qb,getenv("FAILCOPY"))) return 0; snprintf(qa,sizeof qa,"%s",a);
    FILE*i=fopen(strchr(a,'\\')?(mp(a,qa),qa):a,"rb"); if(!i) return 0; FILE*o=fopen(qb,"wb"); if(!o){fclose(i);return 0;} int c; while((c=fgetc(i))!=EOF) fputc(c,o); fclose(i); fclose(o); return 1; }
BOOL MoveFileA(const char*a,const char*b){ char qa[1300],qb[1300]; mp(a,qa); mp(b,qb); if(getenv("FAILMOVE")&&strstr(qb,getenv("FAILMOVE"))) return 0; return rename(qa,qb)==0; }
DWORD GetTempPathA(DWORD n,char*b){ snprintf(b,n,"C:\\Temp\\"); char q[300]; mp("C:\\Temp",q); mkdir(q,0755); return strlen(b); }
void*VirtualAlloc(void*a,u64 n,DWORD t,DWORD p){ return calloc(1,n); }
HANDLE GetModuleHandleA(const char*n){ return (HANDLE)1; }
void*GetProcAddress(HANDLE h,const char*n){ return (getenv("WINEHOST")&&n&&!strcmp(n,"wine_get_version"))?(void*)1:0; }
char*GetCommandLineA(void){ return getenv("CMDLINE")?getenv("CMDLINE"):"setup.exe"; }
void ExitProcess(DWORD c){ fflush(stdout); exit(c); }
BOOL CreateProcessA(const char*a,char*cmd,void*b,void*c,BOOL d,DWORD e,void*f,const char*g,STARTUPINFOA*s,PROCESS_INFORMATION*pi){ printf("SPAWN: %s\n",cmd); pi->hThread=pi->hProcess=(HANDLE)1; return 1; }
void Sleep(DWORD ms){}
int MultiByteToWideChar(DWORD a,DWORD b,const char*s,int n,u16*o,int m){ return 0; }

/* ---- registry (เก็บเป็นลิสต์ key\name=value) ---- */
typedef struct { char k[300]; char n[80]; DWORD type; u8 v[34000]; DWORD len; int is_key; } RV;
static RV *R[400]; static int nr=0;
static const char* hn(HKEY h){ return (u64)h==0xFFFFFFFF80000002ull?"HKLM":"HKCU"; }
static void full(HKEY h,const char*k,char*o){ snprintf(o,300,"%s\\%s",hn(h),k); }
typedef struct { char p[300]; } K;
static RV*findv(const char*k,const char*n){ for(int i=0;i<nr;i++) if(!R[i]->is_key&&!strcasecmp(R[i]->k,k)&&!strcasecmp(R[i]->n,n)) return R[i]; return 0; }
static RV*findk(const char*k){ for(int i=0;i<nr;i++) if(R[i]->is_key&&!strcasecmp(R[i]->k,k)) return R[i]; return 0; }
static void mkkey(const char*k){ if(findk(k)) return; RV*r=calloc(1,sizeof*r); strcpy(r->k,k); r->is_key=1; R[nr++]=r; }
void reg_seed(const char*k,const char*n,DWORD type,const void*v,DWORD len){ mkkey(k); RV*r=calloc(1,sizeof*r); strcpy(r->k,k); strcpy(r->n,n); r->type=type; memcpy(r->v,v,len); r->len=len; R[nr++]=r; }
LONG_ RegCreateKeyExA(HKEY h,const char*k,DWORD a,char*b,DWORD c,DWORD d,void*e,HKEY*o,DWORD*disp){ char f[300]; full(h,k,f);
    /* สร้างทุกระดับ */ for(char*p=f;*p;p++) if(*p=='\\'&&p>f+4){ *p=0; mkkey(f); *p='\\'; } mkkey(f); RV*kk=findk(f); *o=kk; return 0; }
LONG_ RegOpenKeyExA(HKEY h,const char*k,DWORD a,DWORD b,HKEY*o){ char f[300]; full(h,k,f); RV*kk=findk(f); if(!kk) return 2; *o=kk; return 0; }
LONG_ RegQueryValueExA(HKEY h,const char*n,DWORD*r,DWORD*t,u8*d,DWORD*cb){ RV*k=h; RV*v=findv(k->k,n?n:""); if(!v) return 2;
    if(t)*t=v->type; if(!d){ *cb=v->len; return 0; } if(*cb<v->len){ *cb=v->len; return 234; } memcpy(d,v->v,v->len); *cb=v->len; return 0; }
LONG_ RegSetValueExA(HKEY h,const char*n,DWORD r,DWORD t,const u8*d,DWORD len){ RV*k=h; static int failed_once=0; if(!failed_once&&getenv("FAILREG")&&n&&!strcmp(n,getenv("FAILREG"))){ failed_once=1; return 5; } RV*v=findv(k->k,n?n:""); if(!v){ v=calloc(1,sizeof*v); strcpy(v->k,k->k); strcpy(v->n,n?n:""); R[nr++]=v; }
    if(len>sizeof v->v) return 234; v->type=t; memcpy(v->v,d,len); v->len=len; return 0; }
LONG_ RegDeleteValueA(HKEY h,const char*n){ RV*k=h; for(int i=0;i<nr;i++) if(!R[i]->is_key&&!strcasecmp(R[i]->k,k->k)&&!strcasecmp(R[i]->n,n)){ R[i]=R[--nr]; return 0; } return 2; }
LONG_ RegDeleteKeyA(HKEY h,const char*k){ char f[300]; full(h,k,f); RV*kk=findk(f); if(!kk) return 2;
    unsigned n=strlen(f); for(int i=0;i<nr;i++) if(R[i]->is_key&&R[i]!=kk&&!strncasecmp(R[i]->k,f,n)&&R[i]->k[n]=='\\'){ printf("REG-ERR: delete %s with subkeys\n",f); return 5; }
    for(int i=0;i<nr;){ if(!strcasecmp(R[i]->k,f)) R[i]=R[--nr]; else i++; } return 0; }
LONG_ RegCloseKey(HKEY h){ return 0; }
void reg_dump(void){ for(int i=0;i<nr;i++){ RV*r=R[i]; if(r->is_key) printf("KEY %s\n",r->k); else printf("  %s : %s [type %u] = %s\n",r->k,r->n[0]?r->n:"(default)",r->type,r->type==4?"<dword>":(char*)r->v); } }

int MessageBoxA(HWND h,const char*t,const char*c,DWORD f){ printf("MSGBOX[%x]: %.600s\n",f,t); const char*a=getenv("NOSHORTCUT"); if((f&4)&&a&&strstr(t,"shortcut")) return 7; if((f&4)&&getenv("NOKIT")&&strstr(t,"axlib")) return 7; if((f&4)&&getenv("NOCONFIRM")) return 7; return 6; }
HWND FindWindowA(const char*a,const char*b){ return 0; }
BOOL PostMessageA(HWND a,DWORD b,u64 c,long long d){ return 1; }
long long SendMessageTimeoutA(HWND a,DWORD b,u64 c,long long d,DWORD e,DWORD f,u64*g){ return 1; }
LONG_ SHGetFolderPathA(HWND h,int c,HANDLE t,DWORD f,char*o){ snprintf(o,260,c==0x19?"C:\\Public\\Desktop":"C:\\Users\\u\\Desktop"); return 0; }
void SHChangeNotify(LONG_ a,u32 b,const void*c,const void*d){ printf("SHChangeNotify\n"); }
LONG_ CoInitialize(void*a){ return 0; } void CoUninitialize(void){}
LONG_ CoCreateInstance(const GUID_*a,void*b,DWORD c,const GUID_*d,void**e){ return 0x80004005; }

void setup_main(void);
int main(void){ atexit(reg_dump);
    if(getenv("SEEDPATH")){ reg_seed("HKLM\\SYSTEM\\CurrentControlSet\\Control\\Session Manager\\Environment","Path",2,getenv("SEEDPATH"),strlen(getenv("SEEDPATH"))+1); }
    if(getenv("SEEDKEYS")){ mkkey("HKLM\\SYSTEM\\CurrentControlSet\\Control\\Session Manager\\Environment"); mkkey("HKCU\\Environment"); }
    if(getenv("SEEDAXIS")){ const char*o=getenv("SEEDAXIS"); reg_seed("HKLM\\Software\\Classes\\.axis","",1,o,strlen(o)+1); }
    if(getenv("SEEDINSTALLED")){
        const char*E="HKLM\\SYSTEM\\CurrentControlSet\\Control\\Session Manager\\Environment";
        reg_seed(E,"AELOXIS_HOME",1,"C:\\Aeloxis",11); reg_seed(E,"AeloxisPathBackup",2,"C:\\Windows",11);
        reg_seed("HKLM\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\Aeloxis","DisplayName",1,"Aeloxis",8);
        reg_seed("HKLM\\Software\\Classes\\.axis","",1,"AeloxisSource",14);
        reg_seed("HKLM\\Software\\Classes\\AeloxisSource","",1,"Aeloxis Source File",20);
        reg_seed("HKLM\\Software\\Classes\\AeloxisSource\\DefaultIcon","",1,"x",2);
        reg_seed("HKLM\\Software\\Classes\\AeloxisSource\\shell\\open\\command","",1,"x",2);
    }
    setup_main(); return 0; }
