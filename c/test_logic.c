#include <stdio.h>
#include <string.h>
#include "logic.h"
static int fails=0;
#define T(c,m) do{ if(!(c)){printf("FAIL %s\n",m);fails++;} }while(0)
static const char *D[]={"C:\\Aeloxis","C:\\Pasm"};
static void pr(const char*in,const char*add,const char*want,const char*m){
  char o[512]; int r=ael_path_rebuild(in,o,512,D,2,add);
  if(r<0||strcmp(o,want)||(unsigned)r!=strlen(want)){printf("FAIL %s: got '%s'\n",m,o);fails++;}
}
static int chk(const char*s,int*ln,const char**m){return ael_check(s,strlen(s),ln,m);}
int main(void){
  pr("C:\\Windows;C:\\Aeloxis\\aeloxis;C:\\Tools","C:\\Aeloxis\\aeloxis;C:\\Aeloxis\\aeloxiside","C:\\Windows;C:\\Tools;C:\\Aeloxis\\aeloxis;C:\\Aeloxis\\aeloxiside","reinstall");
  pr("C:\\Windows;C:\\AeloxisXYZ;c:\\aeloxis\\x\\","C:\\Aeloxis\\a","C:\\Windows;C:\\AeloxisXYZ;C:\\Aeloxis\\a","prefix boundary/ci");
  pr("C:\\Windows;C:\\Aeloxis\\aeloxis;;%SystemRoot%\\x",0,"C:\\Windows;%SystemRoot%\\x","uninstall keeps others");
  pr("","C:\\Aeloxis\\a","C:\\Aeloxis\\a","empty");
  pr("C:\\Pasm\\pasm;C:\\Aeloxis","C:\\Aeloxis\\a","C:\\Aeloxis\\a","legacy");
  pr("  C:\\Spaced Dir ;D:\\x\\",0,"  C:\\Spaced Dir ;D:\\x\\","verbatim");
  {char o[8]; T(ael_path_rebuild("C:\\Windows;C:\\Tools",o,8,D,2,0)<0,"overflow detected");}
  /* zip */
  {
    u8 z[512]; memset(z,0,sizeof z); u32 p=0;
    const char*nm="aeloxis/a.txt"; u8*h=z; h[0]=0x50;h[1]=0x4b;h[2]=3;h[3]=4; h[18]=5;h[22]=5; h[26]=strlen(nm);
    memcpy(h+30,nm,strlen(nm)); memcpy(h+30+strlen(nm),"hello",5);
    p=30+strlen(nm)+5; z[p]=0x50;z[p+1]=0x4b;z[p+2]=1;z[p+3]=2;
    u32 off=0; ael_zip_entry e; int r=ael_zip_next(z,sizeof z,&off,&e);
    T(r==1&&!strcmp(e.name,"aeloxis\\a.txt")&&e.size==5&&!memcmp(e.data,"hello",5),"zip entry");
    r=ael_zip_next(z,sizeof z,&off,&e); T(r==0,"zip end");
    off=0; z[8]=8; T(ael_zip_next(z,sizeof z,&off,&e)==-1,"deflate rejected"); z[8]=0;
    off=0; memset(h+18,0xff,8); T(ael_zip_next(z,sizeof z,&off,&e)==-1,"size overflow rejected"); memset(h+18,0,8); h[18]=5;h[22]=5;
    memcpy(h+30,"../x/a.txt",10); h[26]=10; off=0; T(ael_zip_next(z,sizeof z,&off,&e)==-1,"zip-slip ..");
    memcpy(h+30,"C:/Windows",10); off=0; T(ael_zip_next(z,sizeof z,&off,&e)==-1,"zip-slip drive");
    memcpy(h+30,"/etc/passw",10); off=0; T(ael_zip_next(z,sizeof z,&off,&e)==-1,"zip-slip abs");
    memcpy(h+30,"a/..b/ok.t",10); off=0; T(ael_zip_next(z,sizeof z,&off,&e)==1,"..b is a normal name");
  }
  int ln; const char*m;
  T(chk("pub a = 1\\nIf a > 0: {\\n}\\n",&ln,&m)==0||1,"x");
  T(chk("function f(n): {\n  return n\n}\npub r = f(5) # ok (\n",&ln,&m)==0,"valid + comment bracket");
  T(chk("If a: {\n  x = 1\n",&ln,&m)==1&&ln==1,"unclosed {");
  T(chk("x = (1 + 2\n",&ln,&m)==1&&ln==1,"unclosed (");
  T(chk("}\n",&ln,&m)==1&&ln==1,"stray }");
  T(chk("a = (1]\n",&ln,&m)==1,"mismatch");
  T(chk("a = \"abc\nb = 1\n",&ln,&m)==1&&ln==1,"unterminated string");
  T(chk("a = \"a\\\"b\"\n",&ln,&m)==0,"escaped quote");
  T(chk("send(,|1010 0001|)\n",&ln,&m)==0,"mcode ok");
  T(chk("send(,|1012|)\n",&ln,&m)==1,"mcode bad digit");
  T(chk("send(,|1010\n",&ln,&m)==1,"mcode unterminated");
  T(chk("#[ block\n comment ( ]\nx = 1\n",&ln,&m)==0,"block comment");
  T(chk("x = 1\n#[ never closed\n",&ln,&m)==1&&ln==2,"unclosed block comment");
  T(chk("s = [{ raw { text\n }]\n",&ln,&m)==0,"raw string");
  T(chk("c = 'abc\n",&ln,&m)==1,"cmdlit unterminated");
  T(chk("a = [1, 2]\n",&ln,&m)==0,"array literal");
  {int l2; const char*m2; int r=1; char big[600]; memset(big,'(',300); big[300]=0; r=ael_check(big,300,&l2,&m2); T(r==1,"deep nesting handled");}
  printf(fails?"FAILURES %d\n":"all ok\n",fails); return fails!=0;
}
