#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "../c/ide/axsema.h"
static char buf[200000];
int main(int argc,char**argv){ int k,i; for(k=1;k<argc;k++){ FILE*f=fopen(argv[k],"rb"); size_t n=fread(buf,1,sizeof buf-1,f); fclose(f); buf[n]=0;
  int line=(k%3==0)?3:100000000; int e=ax_run(buf,n,line); printf("%s errs=%d nd=%d",argv[k],e,ax_ndiag); for(i=0;i<ax_ndiag;i++) printf(" [%d:%s]",ax_diag[i].line,ax_diag[i].msg); printf("\n"); } return 0; }
