#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#ifndef W
#error W
#endif
static long fib(long n){ return n<2?n:fib(n-1)+fib(n-2); }
int main(void){
#if W==0
 long t=0; for(long i=1;i<=200000000;i++) t+=(i*3)%7; printf("%ld\n",t);
#elif W==1
 printf("%ld\n",fib(38));
#elif W==2
 long n=20000000; unsigned char*p=calloc(n+1,1); long c=0; for(long i=2;i<=n;i++) if(!p[i]){c++; for(long j=i*i;j<=n;j+=i)p[j]=1;} printf("%ld\n",c);
#elif W==3
 long best=0,bn=0; for(long n=1;n<=2000000;n++){ long x=n,s=0; while(x!=1){ if(x%2==0)x/=2; else x=x*3+1; s++;} if(s>best){best=s;bn=n;} } printf("%ld\n%ld\n",bn,best);
#elif W==4
 double s=0; for(long i=1;i<=200000000;i++) s+=1.0/i; printf("%.6f\n",s);
#elif W==5
 long in=0; for(long py=0;py<=599;py++) for(long px=0;px<=799;px++){ double cr=(px*3.5)/800.0-2.5, ci=(py*2.0)/600.0-1.0, zr=0,zi=0; long k=0; while(k<200&&zr*zr+zi*zi<4.0){ double t=zr*zr-zi*zi+cr; zi=2.0*zr*zi+ci; zr=t; k++; } if(k==200)in++; } printf("%ld\n",in);
#elif W==6
 long n=300; long*a=malloc(n*n*8),*b=malloc(n*n*8),*c=malloc(n*n*8); for(long i=0;i<n;i++)for(long j=0;j<n;j++){a[i*n+j]=i+j;b[i*n+j]=i-j;} for(long i=0;i<n;i++)for(long j=0;j<n;j++){ long s=0; for(long k=0;k<n;k++) s+=a[i*n+k]*b[k*n+j]; c[i*n+j]=s;} printf("%ld\n",c[123*n+45]);
#endif
 return 0; }
