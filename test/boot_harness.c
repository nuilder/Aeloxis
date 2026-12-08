// runs the KERNEL part of a "boot" image in user space: maps it at 1 MiB, fakes the VGA text memory and the BIOS boot info,
// stops at the first privileged instruction (hlt / in / out) and dumps the 80x25 screen.
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <signal.h>
#include <setjmp.h>
#include <sys/mman.h>
#include <ucontext.h>
static sigjmp_buf jb; static unsigned char *vga;
static void h(int s, siginfo_t *i, void *c){ ucontext_t *u=c; siglongjmp(jb, 1+((u->uc_mcontext.gregs[REG_ERR])&0)); }
int main(int argc,char**argv){
  FILE*f=fopen(argv[1],"rb"); fseek(f,0,SEEK_END); long n=ftell(f); fseek(f,0,SEEK_SET);
  unsigned char*img=malloc(n); fread(img,1,n,f); fclose(f);
  int s2=atoi(argv[2]);
  unsigned char*k=mmap((void*)0x100000,4<<20,PROT_READ|PROT_WRITE|PROT_EXEC,MAP_PRIVATE|MAP_ANONYMOUS|MAP_FIXED,-1,0);
  if(k==MAP_FAILED){perror("kernel map");return 2;}
  memcpy(k,img+512*(1+s2),n-512*(1+s2));
  vga=mmap((void*)0xB8000,8192,PROT_READ|PROT_WRITE,MAP_PRIVATE|MAP_ANONYMOUS|MAP_FIXED,-1,0);
  if(vga==MAP_FAILED){perror("vga map");return 2;}
  unsigned char*low=mmap((void*)0x10000,0x1000,PROT_READ|PROT_WRITE,MAP_PRIVATE|MAP_ANONYMOUS|MAP_FIXED,-1,0); (void)low;
  // boot info lives at 0x500 : below mmap_min_addr, so try page 0 (needs root / low mmap_min_addr)
  unsigned char*bi=mmap((void*)0,0x1000,PROT_READ|PROT_WRITE,MAP_PRIVATE|MAP_ANONYMOUS|MAP_FIXED,-1,0);
  if(bi==MAP_FAILED){perror("boot info page 0");return 3;}
  memcpy(bi+0x500,"AXBT",4); bi[0x504]=0x80; *(unsigned short*)(bi+0x508)=3;
  struct{unsigned long b,l;unsigned t,a;}e[3]={{0,0x9FC00,1,0},{0xF0000,0x10000,2,0},{0x100000,0x7EE00000,1,0}};
  memcpy(bi+0x510,e,sizeof e);
  struct sigaction sa; memset(&sa,0,sizeof sa); sa.sa_sigaction=h; sa.sa_flags=SA_SIGINFO|SA_NODEFER;
  sigaction(SIGSEGV,&sa,0); sigaction(SIGILL,&sa,0);
  static unsigned char stack[65536];
  if(!sigsetjmp(jb,1)){
    __asm__ volatile("mov %0,%%rsp\n\tjmp *%1"::"r"(stack+sizeof stack-64),"r"(k):"memory");
  }
  for(int r=0;r<25;r++){ char line[81]; for(int c=0;c<80;c++){ unsigned char ch=vga[(r*80+c)*2]; line[c]=ch?ch:' '; } line[80]=0; int e2=79; while(e2>=0&&line[e2]==' ')e2--; line[e2+1]=0; if(e2>=0)printf("%02d|%s\n",r,line); }
  return 0;
}
